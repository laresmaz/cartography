# The pixel cat beside the weather: plays the sprite pack's animations one after another, two minutes each.
# Each animation is a horizontal strip of square frames, one PNG per animation, named after it.

from pathlib import Path

import cairo
import gi

gi.require_version("Gtk", "4.0")
from gi.repository import GLib, Gtk  # noqa: E402

# The order the cat goes through its day; names missing from the folder are skipped.
PLAYLIST = (
    "Idle",
    "Sleepy",
    "Sleep",
    "Idle2",
    "Eating",
    "LayDown",
    "Waiting",
    "Box1",
    "Box2",
    "Box3",
    "Excited",
    "Surprised",
)
TICK_MS = 150
# How long each animation plays, in ticks: two minutes, rounded up to a whole loop.
RUN_TICKS = 2 * 60 * 1000 // TICK_MS


# Builds the cat from a folder of strips, drawn scale times bigger; the widget has play() and pause() like a video.
def make_cat(sprite_dir, scale):
    strips = {
        png.stem: cairo.ImageSurface.create_from_png(str(png))
        for png in sorted(Path(sprite_dir).glob("*.png"))
        if png.stem in PLAYLIST
    }
    if not strips:
        return None  # an empty or missing folder leaves the weather without a cat rather than crashing the wallpaper
    frame = next(iter(strips.values())).get_height()
    script = CatScript(
        {name: s.get_width() // frame for name, s in strips.items()}, RUN_TICKS
    )
    return PixelCat(strips, frame, scale, script)


# Decides which frame of which animation shows at each tick, going round the playlist.
class CatScript:
    def __init__(self, frame_counts, run_ticks):
        self.frame_counts = frame_counts
        self.run_ticks = run_ticks
        self.order = [name for name in PLAYLIST if name in frame_counts]
        self.position = 0
        self.start()

    # Moves one tick on and returns the animation and frame to draw.
    def step(self):
        if self.ticks >= self.length:
            self.position = (self.position + 1) % len(self.order)
            self.start()
        shown = (self.name, self.ticks % self.frame_counts[self.name])
        self.ticks += 1
        return shown

    # Begins the current playlist entry, in whole loops lasting at least run_ticks.
    def start(self):
        self.name, self.ticks = self.order[self.position], 0
        frames = self.frame_counts[self.name]
        self.length = frames * -(-self.run_ticks // frames)


# Draws the script's current frame with crisp, unsmoothed pixels; pauses with the character.
class PixelCat(Gtk.DrawingArea):
    def __init__(self, strips, frame, scale, script):
        super().__init__(
            content_width=frame * scale,
            content_height=frame * scale,
            valign=Gtk.Align.END,
        )
        self.strips, self.frame, self.scale, self.script = strips, frame, scale, script
        self.shown = script.step()
        self.timer = None
        self.set_draw_func(self.draw)
        self.play()

    def play(self):
        if self.timer is None:
            self.timer = GLib.timeout_add(TICK_MS, self.tick)

    def pause(self):
        if self.timer is not None:
            GLib.source_remove(self.timer)
            self.timer = None

    def tick(self):
        self.shown = self.script.step()
        self.queue_draw()
        return GLib.SOURCE_CONTINUE

    def draw(self, _area, context, _width, _height):
        name, index = self.shown
        context.scale(self.scale, self.scale)
        context.set_source_surface(self.strips[name], -index * self.frame, 0)
        context.get_source().set_filter(cairo.FILTER_NEAREST)
        context.rectangle(0, 0, self.frame, self.frame)
        context.fill()
