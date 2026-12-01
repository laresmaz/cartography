#!/usr/bin/env python3
# Depth wallpaper: a transparent full-screen layer under every window, with the clock drawn below the animated character.
# The animated background is mpvpaper's job; this layer sits between it and the windows, like iOS's depth effect.

import argparse
import json
import os
import socket
import threading
from datetime import datetime
from pathlib import Path

import cairo
import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("Gtk4LayerShell", "1.0")
from gi.repository import Gdk, Gio, GLib, Gtk, Pango  # noqa: E402
from gi.repository import Gtk4LayerShell as LayerShell  # noqa: E402

from pixel_cat import make_cat  # noqa: E402
from desktop_data import (  # noqa: E402
    DAY_NAMES,
    cpu_busy,
    cpu_temperature,
    day_label,
    fetch_agenda,
    fetch_tasks,
    fetch_weather,
    memory_used,
)

# How often the battery state is applied again, in case mpvpaper restarted and lost its pause.
POWER_RECHECK_SECONDS = 30
# How often the system meters refresh; each refresh redraws only the widget.
METERS_SECONDS = 2
# How often the weather is fetched again; wttr.in updates about every quarter hour.
WEATHER_SECONDS = 15 * 60
# How often the agenda is fetched again, and how many days ahead it looks.
AGENDA_SECONDS = 10 * 60
AGENDA_DAYS = 7
# How often the to-do list is fetched again, and how many tasks it shows before "+N more".
TODO_SECONDS = 5 * 60
TODO_TASKS = 6
# Nerd Font weather glyphs for desktop_data.sky's groups.
SKY_ICONS = {
    "sunny": "\ue30d",
    "partly": "\ue302",
    "cloudy": "\ue312",
    "fog": "\ue313",
    "rain": "\ue318",
    "snow": "\ue31a",
    "storm": "\ue31d",
}

# The sprite pack's 32 px frames, drawn this many times bigger.
CAT_SCALE = 3
# Widget columns: distance from the screen's side and top edges, and their width, in pixels.
COLUMN_SIDE = 60
COLUMN_TOP = 90
COLUMN_WIDTH = 360
# Hyprland events after which the visible workspace may have gained or lost a fullscreen window.
FULLSCREEN_EVENTS = {
    b"fullscreen",
    b"workspace",
    b"workspacev2",
    b"activewindow",
    b"focusedmon",
    b"openwindow",
    b"closewindow",
    b"movewindow",
    b"movewindowv2",
}


# Starts the app; GTK calls build_window once it is ready.
def main():
    args = parse_args()
    app = Gtk.Application(application_id="dev.cartography.DepthWallpaper")
    # GTK hands a second launch to the running instance as another activate; build the window only the first time.
    app.connect("activate", lambda app: app.get_windows() or build_window(app, args))
    app.run([])


# Reads the stylesheet (clock typography) and the optional character video with its position on screen.
def parse_args():
    parser = argparse.ArgumentParser(
        description="Clock behind an animated character, under all windows."
    )
    parser.add_argument(
        "--css", required=True, help="stylesheet for the window and the .clock label"
    )
    parser.add_argument(
        "--character", help="looping video with transparency, drawn above the clock"
    )
    parser.add_argument(
        "--character-x",
        type=int,
        default=0,
        help="left edge of the character, in screen pixels",
    )
    parser.add_argument(
        "--character-y",
        type=int,
        default=0,
        help="top edge of the character, in screen pixels",
    )
    parser.add_argument(
        "--google-token",
        help="file with the JSON from google-login; shows the agenda and the to-do list when given",
    )
    parser.add_argument(
        "--cat", help="folder of pixel cat animation strips, shown beside the weather"
    )
    parser.add_argument(
        "--pause-on-battery",
        action="store_true",
        help="pause the character and the sky while the laptop runs on battery; the clock keeps going",
    )
    parser.add_argument(
        "--pause-below",
        type=float,
        default=100,
        help="on battery, keep animating until the charge drops below this percentage (default: always pause)",
    )
    parser.add_argument(
        "--pause-when-fullscreen",
        action="store_true",
        help="pause the character and the sky while a fullscreen window hides them",
    )
    parser.add_argument(
        "--sky-socket",
        help="mpv control socket of the mpvpaper sky, to pause it along with the character",
    )
    return parser.parse_args()


# Stacks the clock and, above it, the character in one window, so their order never depends on the compositor.
def build_window(app, args):
    window = Gtk.ApplicationWindow(application=app)
    place_on_desktop_layer(window)
    load_css(args.css)

    overlay = Gtk.Overlay()
    overlay.set_child(make_clock())
    cat = make_cat(args.cat, CAT_SCALE) if args.cat else None
    todo = [make_todo(args.google_token)] if args.google_token else []
    overlay.add_overlay(make_column(Gtk.Align.START, [make_weather(cat), *todo]))
    agenda = [make_agenda(args.google_token)] if args.google_token else []
    overlay.add_overlay(make_column(Gtk.Align.END, [*agenda, make_meters()]))
    players = [cat] if cat else []
    if args.character:
        picture, media = make_character(
            args.character, args.character_x, args.character_y
        )
        overlay.add_overlay(picture)
        players.append(media)
    # Paused while any reason holds: low battery, or a fullscreen window hiding the wallpaper.
    reasons = {}

    def pause_for(reason, active):
        reasons[reason] = active
        set_animation_paused(players, args.sky_socket, any(reasons.values()))

    if args.pause_on_battery:
        follow_power(lambda low: pause_for("battery", low), args.pause_below)
    if args.pause_when_fullscreen:
        follow_fullscreen(lambda hidden: pause_for("fullscreen", hidden))

    window.set_child(overlay)
    window.connect("realize", make_click_through)
    window.present()


# Pins the window to the whole screen in the layer just above the background, without reserving space.
def place_on_desktop_layer(window):
    LayerShell.init_for_window(window)
    LayerShell.set_namespace(window, "depth-wallpaper")
    LayerShell.set_layer(window, LayerShell.Layer.BOTTOM)
    for edge in (
        LayerShell.Edge.TOP,
        LayerShell.Edge.BOTTOM,
        LayerShell.Edge.LEFT,
        LayerShell.Edge.RIGHT,
    ):
        LayerShell.set_anchor(window, edge, True)
    # -1 also ignores Waybar's reserved strip, so screen pixels line up with the background video's pixels.
    LayerShell.set_exclusive_zone(window, -1)
    LayerShell.set_keyboard_mode(window, LayerShell.KeyboardMode.NONE)


# Applies the stylesheet that sets the clock's font, size, weight, colour and position.
def load_css(path):
    provider = Gtk.CssProvider()
    provider.load_from_path(path)
    Gtk.StyleContext.add_provider_for_display(
        Gdk.Display.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_USER
    )


# Builds the date line and, below it, the clock, refreshed every second; GTK has set the locale, so the date follows it.
def make_clock():
    box = Gtk.Box(
        orientation=Gtk.Orientation.VERTICAL,
        halign=Gtk.Align.CENTER,
        valign=Gtk.Align.START,
    )
    box.add_css_class("time")
    date = Gtk.Label()
    date.add_css_class("date")
    clock = Gtk.Label()
    clock.add_css_class("clock")
    box.append(date)
    box.append(clock)

    def tick():
        now = datetime.now()
        date.set_text(now.strftime("%A %-d %B").capitalize())
        clock.set_text(now.strftime("%H:%M"))
        return GLib.SOURCE_CONTINUE

    tick()
    GLib.timeout_add_seconds(1, tick)
    return box


# A column of widgets pinned to one side of the screen, clear of the character in the middle.
def make_column(side, widgets):
    column = Gtk.Box(
        orientation=Gtk.Orientation.VERTICAL,
        halign=side,
        valign=Gtk.Align.START,
        margin_start=COLUMN_SIDE,
        margin_end=COLUMN_SIDE,
        margin_top=COLUMN_TOP,
        width_request=COLUMN_WIDTH,
    )
    column.add_css_class("column")
    for widget in widgets:
        column.append(widget)
    return column


# A widget: a small heading over its content.
def make_widget(title, content):
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    box.add_css_class("widget")
    heading = Gtk.Label(label=title.upper(), xalign=0)
    heading.add_css_class("heading")
    box.append(heading)
    box.append(content)
    return box


# The next week's events from Google Calendar, grouped under Today, Tomorrow and weekdays; hidden until the first
# fetch works, and kept as is when one fails.
def make_agenda(token_path):
    rows = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    widget = make_widget("Agenda", rows)
    widget.set_visible(False)

    def show(events):
        clear(rows)
        today = datetime.now().date()
        last_day = None
        for when, title in events:
            # Events already under way (a holiday that began Saturday) count as today's.
            day = max(
                when.astimezone().date() if isinstance(when, datetime) else when, today
            )
            if day != last_day:
                label = Gtk.Label(label=day_label(day, today), xalign=0)
                label.add_css_class("dim")
                rows.append(label)
                last_day = day
            time = (
                when.astimezone().strftime("%H:%M")
                if isinstance(when, datetime)
                else "All day"
            )
            rows.append(
                Gtk.Label(
                    label=f"{time}   {title}",
                    xalign=0,
                    ellipsize=Pango.EllipsizeMode.END,
                )
            )
        if not events:
            rows.append(Gtk.Label(label="Nothing planned this week", xalign=0))
        widget.set_visible(True)

    poll(
        lambda: fetch_agenda(
            read_token(token_path), datetime.now().astimezone(), AGENDA_DAYS
        ),
        show,
        AGENDA_SECONDS,
    )
    return widget


# Open Google Tasks, each with a ring and its due day; hidden until the first fetch works, and kept as is when one fails.
def make_todo(token_path):
    rows = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    widget = make_widget("To do", rows)
    widget.set_visible(False)

    def show(tasks):
        clear(rows)
        today = datetime.now().date()
        for title, due in tasks[:TODO_TASKS]:
            row = Gtk.Box(spacing=8)
            row.append(Gtk.Label(label="\u25cb"))  # an empty ring, like an unticked task
            row.append(
                Gtk.Label(
                    label=title,
                    xalign=0,
                    ellipsize=Pango.EllipsizeMode.END,
                    hexpand=True,
                )
            )
            if due:
                label = Gtk.Label(
                    label=day_label(due, today) if due >= today else "Overdue"
                )
                label.add_css_class("dim")
                row.append(label)
            rows.append(row)
        hidden = len(tasks) - TODO_TASKS
        if hidden > 0:
            more = Gtk.Label(label=f"+{hidden} more", xalign=0)
            more.add_css_class("dim")
            rows.append(more)
        if not tasks:
            rows.append(Gtk.Label(label="All done", xalign=0))
        widget.set_visible(True)

    poll(lambda: fetch_tasks(read_token(token_path)), show, TODO_SECONDS)
    return widget


# Empties a box before a widget refills it with fresh rows.
def clear(box):
    while child := box.get_first_child():
        box.remove(child)


# Reads google-login's JSON on every fetch, so a new sign-in takes effect without a restart.
def read_token(path):
    return json.loads(Path(path).read_text())


# Runs fetch every few seconds off the GTK thread, since urllib blocks, and hands each result to show on the GTK
# thread; a failed fetch (offline, Google down) is skipped and the widget keeps what it had.
def poll(fetch, show, seconds):
    def run():
        try:
            result = fetch()
        except (OSError, ValueError, KeyError):
            return
        GLib.idle_add(show, result)

    def refresh():
        threading.Thread(target=run, daemon=True).start()
        return GLib.SOURCE_CONTINUE

    refresh()
    GLib.timeout_add_seconds(seconds, refresh)


# CPU, memory, disk and temperature as bars with their values, refreshed every few seconds.
def make_meters():
    grid = Gtk.Grid(column_spacing=8)
    rows = {}
    for row, name in enumerate(("CPU", "RAM", "Disk", "Temp")):
        bar = Gtk.ProgressBar(hexpand=True, valign=Gtk.Align.CENTER)
        value = Gtk.Label(xalign=1)
        grid.attach(Gtk.Label(label=name, xalign=0), 0, row, 1, 1)
        grid.attach(bar, 1, row, 1, 1)
        grid.attach(value, 2, row, 1, 1)
        rows[name] = (bar, value)
    last_cpu = Path("/proc/stat").read_text().splitlines()[0]

    def show(name, fraction, text):
        bar, value = rows[name]
        bar.set_fraction(max(0, min(1, fraction)))
        value.set_text(text)

    def refresh():
        nonlocal last_cpu
        cpu = Path("/proc/stat").read_text().splitlines()[0]
        busy = cpu_busy(last_cpu, cpu)
        last_cpu = cpu
        show("CPU", busy / 100, f"{busy} %")
        used, total = memory_used(Path("/proc/meminfo").read_text())
        show("RAM", used / total, f"{used} / {total:.0f} GB")
        disk = os.statvfs("/")
        disk_used = 1 - disk.f_bavail / disk.f_blocks
        show("Disk", disk_used, f"{disk_used:.0%}")
        celsius = cpu_temperature()
        if celsius is not None:
            show("Temp", celsius / 100, f"{celsius:.0f} °C")
        return GLib.SOURCE_CONTINUE

    refresh()
    GLib.timeout_add_seconds(METERS_SECONDS, refresh)
    return make_widget("System", grid)


# Temperature, sky and the next days' highs, lows and skies, with the cat beside them; hidden until the first fetch
# works, and kept as is when one fails.
def make_weather(cat):
    temp = Gtk.Label(xalign=0)
    temp.add_css_class("weather-temp")
    description = Gtk.Label(xalign=0, ellipsize=Pango.EllipsizeMode.END)
    details = Gtk.Label(xalign=0)
    details.add_css_class("dim")
    now = Gtk.Box(spacing=14)
    now.append(temp)
    text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, valign=Gtk.Align.CENTER)
    text.append(description)
    text.append(details)
    now.append(text)
    days = Gtk.Box(spacing=24, margin_top=8)
    forecast = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, hexpand=True)
    forecast.append(now)
    forecast.append(days)
    content = Gtk.Box()
    content.append(forecast)
    if cat:
        content.append(cat)
    widget = make_widget("Weather", content)
    widget.set_visible(False)
    heading = widget.get_first_child()

    def show(weather):
        heading.set_text(f"WEATHER · {weather['place'].upper()}")
        temp.set_text(f"{weather['temp']}°")
        description.set_text(f"{SKY_ICONS[weather['sky']]}  {weather['description']}")
        details.set_text(f"Feels {weather['feels']}° · Humidity {weather['humidity']}%")
        clear(days)
        for day, high, low, sky in weather["days"]:
            name = DAY_NAMES[day.weekday()]
            label = Gtk.Label(
                label=f"{name}  {SKY_ICONS[sky]}\n{high}° / {low}°", xalign=0
            )
            days.append(label)
        widget.set_visible(True)

    poll(fetch_weather, show, WEATHER_SECONDS)
    return widget


# Plays the character video on a muted loop at its screen position.
def make_character(path, x, y):
    media = Gtk.MediaFile.new_for_filename(path)
    media.set_loop(True)
    media.set_muted(True)
    picture = Gtk.Picture.new_for_paintable(media)
    picture.set_can_shrink(False)
    picture.set_halign(Gtk.Align.START)
    picture.set_valign(Gtk.Align.START)
    picture.set_margin_start(x)
    picture.set_margin_top(y)
    media.play()
    return picture, media


# Reports whether the laptop is on battery below the given charge, as UPower says, and again now and then.
def follow_power(on_change, pause_below):
    upower = upower_proxy("/org/freedesktop/UPower", "org.freedesktop.UPower")
    # The combined charge of all batteries, as the panel shows it.
    battery = upower_proxy(
        "/org/freedesktop/UPower/devices/DisplayDevice", "org.freedesktop.UPower.Device"
    )

    def apply(*_):
        on_battery = upower.get_cached_property("OnBattery")
        charge = battery.get_cached_property("Percentage")
        on_change(
            bool(on_battery and on_battery.unpack())
            and charge is not None
            and charge.unpack() < pause_below
        )
        return GLib.SOURCE_CONTINUE

    upower.connect("g-properties-changed", apply)
    battery.connect("g-properties-changed", apply)
    apply()
    GLib.timeout_add_seconds(POWER_RECHECK_SECONDS, apply)


# A proxy for one UPower object on the system bus, which keeps its properties cached and signals their changes.
def upower_proxy(path, interface):
    return Gio.DBusProxy.new_for_bus_sync(
        Gio.BusType.SYSTEM,
        Gio.DBusProxyFlags.NONE,
        None,
        "org.freedesktop.UPower",
        path,
        interface,
        None,
    )


# Reports whether the visible workspace has a fullscreen window, rechecking on Hyprland's events. Off Hyprland it never
# fires; mpvpaper's own --auto-pause did nothing here, so this replaces it.
def follow_fullscreen(on_change):
    hypr = (
        Path(os.environ.get("XDG_RUNTIME_DIR", ""))
        / "hypr"
        / os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    )
    events = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        events.connect(str(hypr / ".socket2.sock"))
    except OSError:
        return
    pending = b""

    def check():
        on_change(workspace_has_fullscreen(hypr / ".socket.sock"))

    def read(_fd, _condition):
        nonlocal pending
        data = events.recv(4096)
        if not data:
            return GLib.SOURCE_REMOVE
        *lines, pending = (pending + data).split(b"\n")
        if any(line.split(b">>", 1)[0] in FULLSCREEN_EVENTS for line in lines):
            check()
        return GLib.SOURCE_CONTINUE

    GLib.io_add_watch(events.fileno(), GLib.PRIORITY_DEFAULT, GLib.IO_IN, read)
    check()


# Asks Hyprland whether the focused monitor's workspace has a fullscreen window; False if Hyprland does not answer.
def workspace_has_fullscreen(request_socket):
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as hypr:
            hypr.settimeout(1)
            hypr.connect(str(request_socket))
            hypr.sendall(b"j/activeworkspace")
            reply = b"".join(iter(lambda: hypr.recv(4096), b""))
        return bool(json.loads(reply)["hasfullscreen"])
    except (OSError, ValueError, KeyError):
        return False


# Pauses or resumes the character video, the cat and, through its control socket, the mpvpaper sky.
def set_animation_paused(players, sky_socket, paused):
    for player in players:
        player.pause() if paused else player.play()
    if sky_socket:
        tell_sky(sky_socket, {"command": ["set_property", "pause", paused]})


# Sends one JSON command to mpv's control socket; quietly skipped if mpvpaper is not up yet (the recheck retries).
def tell_sky(path, command):
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sky:
            sky.settimeout(1)
            sky.connect(path)
            sky.sendall((json.dumps(command) + "\n").encode())
    except OSError:
        pass


# Empties the input region, so clicks fall through to whatever is below.
def make_click_through(window):
    window.get_surface().set_input_region(cairo.Region())


main()
