# Readers behind the depth wallpaper's desktop widgets, kept free of GTK so the tests run without a display.
# Each takes the raw text or folder it reads, so the tests can feed it samples.

import json
import urllib.parse
import urllib.request
from datetime import date, datetime, time, timedelta
from pathlib import Path

# hwmon driver names of the processor's own sensor: AMD, then Intel.
CPU_SENSORS = ("k10temp", "coretemp")
# wttr.in finds the place from the IP address, as Waybar's weather did.
WEATHER_URL = "https://wttr.in/?format=j1"
# Google's OAuth token endpoint, the account's calendar list and one calendar's events.
TOKEN_URL = "https://oauth2.googleapis.com/token"
CALENDARS_URL = "https://www.googleapis.com/calendar/v3/users/me/calendarList"
EVENTS_URL = "https://www.googleapis.com/calendar/v3/calendars/{calendar}/events"
AGENDA_EVENTS = 7
# Google Tasks: the account's lists, and one list's open tasks.
TASK_LISTS_URL = "https://tasks.googleapis.com/tasks/v1/users/@me/lists?maxResults=100"
TASKS_URL = "https://tasks.googleapis.com/tasks/v1/lists/{list}/tasks?showCompleted=false&maxResults=100"
# Fixed English day names, since strftime would follow the Spanish locale GTK sets.
DAY_NAMES = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
# wttr.in's weather codes (WorldWeatherOnline's), grouped by the icon they get.
SKIES = {
    "sunny": {"113"},
    "partly": {"116"},
    "fog": {"143", "248", "260"},
    "storm": {"200", "386", "389", "392", "395"},
    "rain": set("176 263 266 281 284 293 296 299 302 305 308 311 314 353 356 359".split()),
    "snow": set("179 182 185 227 230 317 320 323 326 329 332 335 338 350 362 365 368 371 374 377".split()),
}


# Percentage of time the processors were busy between two first lines of /proc/stat.
def cpu_busy(before, after):
    def totals(line):
        ticks = [int(n) for n in line.split()[1:]]
        return sum(ticks), ticks[3] + ticks[4]  # idle plus waiting on disk

    total_before, idle_before = totals(before)
    total_after, idle_after = totals(after)
    elapsed = total_after - total_before
    if elapsed <= 0:
        return 0
    return round(100 * (1 - (idle_after - idle_before) / elapsed))


# Used and total memory in GiB from /proc/meminfo; available memory counts as free, as `free` reports it.
def memory_used(meminfo):
    fields = {line.split(":")[0]: int(line.split()[1]) for line in meminfo.splitlines()}
    gib = 1024 * 1024  # kB per GiB
    total = fields["MemTotal"] / gib
    return round(total - fields["MemAvailable"] / gib, 1), round(total, 1)


# The processor's temperature in °C from the hwmon folders, or None on a machine without a known sensor.
def cpu_temperature(hwmon_root=Path("/sys/class/hwmon")):
    for sensor in sorted(Path(hwmon_root).iterdir()):
        try:
            if (sensor / "name").read_text().strip() in CPU_SENSORS:
                return int((sensor / "temp1_input").read_text()) / 1000
        except (OSError, ValueError):
            continue
    return None


# Fetches the weather from wttr.in; raises OSError or ValueError when offline or the reply is broken.
def fetch_weather():
    with urllib.request.urlopen(WEATHER_URL, timeout=10) as reply:
        return parse_weather(reply.read())


# Current temperature, feel, humidity, sky and place, plus each forecast day's high, low and midday sky, from a j1 reply.
def parse_weather(text):
    reply = json.loads(text)
    now = reply["current_condition"][0]
    return {
        "temp": int(now["temp_C"]),
        "feels": int(now["FeelsLikeC"]),
        "humidity": int(now["humidity"]),
        "description": now["weatherDesc"][0]["value"].strip(),
        "sky": sky(now["weatherCode"]),
        "place": reply["nearest_area"][0]["areaName"][0]["value"],
        "days": [
            (
                date.fromisoformat(day["date"]),
                int(day["maxtempC"]),
                int(day["mintempC"]),
                # 12:00, the fifth of the eight three-hourly forecasts.
                sky(day["hourly"][4]["weatherCode"]),
            )
            for day in reply["weather"]
        ],
    }


# Groups wttr.in's weather code into the few skies the icons show; anything unknown counts as cloudy.
def sky(code):
    return next((name for name, codes in SKIES.items() if code in codes), "cloudy")


# The next few events, from now to `days` ahead, of every calendar ticked in Google Calendar, merged in time order;
# repeating events come expanded.
def fetch_agenda(token, now, days):
    headers = {"Authorization": f"Bearer {google_access_token(token)}"}
    query = urllib.parse.urlencode(
        {
            "timeMin": now.isoformat(),
            "timeMax": (now + timedelta(days=days)).isoformat(),
            "singleEvents": "true",
            "orderBy": "startTime",
            "maxResults": AGENDA_EVENTS,
        }
    )
    events = []
    for calendar in google_get(CALENDARS_URL, headers)["items"]:
        if calendar.get("selected"):
            url = EVENTS_URL.format(calendar=urllib.parse.quote(calendar["id"]))
            events += parse_events(json.dumps(google_get(f"{url}?{query}", headers)))

    # All-day events sort as starting at midnight, local time.
    def start(event):
        when = event[0]
        return (
            when
            if isinstance(when, datetime)
            else datetime.combine(when, time(), now.tzinfo)
        )

    return sorted(events, key=start)[:AGENDA_EVENTS]


# The open tasks of every Google Tasks list, in the lists' own order, with their due days; subtasks stay folded
# under their parent, as the Tasks app shows them collapsed.
def fetch_tasks(token):
    headers = {"Authorization": f"Bearer {google_access_token(token)}"}
    tasks = []
    for task_list in google_get(TASK_LISTS_URL, headers).get("items", []):
        url = TASKS_URL.format(list=urllib.parse.quote(task_list["id"]))
        for task in google_get(url, headers).get("items", []):
            if "parent" not in task:
                # Tasks keeps only the day, so the time part is always midnight.
                due = date.fromisoformat(task["due"][:10]) if "due" in task else None
                tasks.append((task["title"], due))
    return tasks


# One authorised GET to a Google API, as parsed JSON.
def google_get(url, headers):
    with urllib.request.urlopen(
        urllib.request.Request(url, headers=headers), timeout=10
    ) as reply:
        return json.loads(reply.read())


# Trades the long-lived refresh token from google-login for a short-lived access token.
def google_access_token(token):
    form = urllib.parse.urlencode({**token, "grant_type": "refresh_token"}).encode()
    request = urllib.request.Request(TOKEN_URL, data=form)
    with urllib.request.urlopen(request, timeout=10) as reply:
        return json.loads(reply.read())["access_token"]


# Each event's start (a datetime, or a date for all-day ones) and title, from an events.list reply.
def parse_events(text):
    events = []
    for item in json.loads(text).get("items", []):
        start = item["start"]
        when = (
            datetime.fromisoformat(start["dateTime"])
            if "dateTime" in start
            else date.fromisoformat(start["date"])
        )
        events.append((when, item.get("summary", "(No title)")))
    return events


# "Today", "Tomorrow" or the short weekday, for grouping the agenda.
def day_label(day, today):
    return {0: "Today", 1: "Tomorrow"}.get((day - today).days, DAY_NAMES[day.weekday()])
