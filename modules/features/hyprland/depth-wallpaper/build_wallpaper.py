#!/usr/bin/env python3
# Builds the depth wallpaper's assets from one still image: the character and background layers, their masks and the loops.
# The "separate" stage stops at layers, masks and a preview, so the masks can be checked before anything is animated.

import argparse
import json
import subprocess
from pathlib import Path

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

# rembg's soft edge still carries the character's colours this far out, so it is repainted along with the character.
HALO = 8
# Alpha above this counts as character; rembg's soft edge fades out below it.
ALPHA_FLOOR = 16
# Stars are small dots this much brighter than their surroundings; bigger bright areas are clouds or glow.
# 60 measured on samantha.jpg: the clouds' texture reaches 59, the dimmest real star 63.
STAR_MIN_CONTRAST = 60
STAR_MAX_AREA = 400
# Stars rembg glued to the cutout stand apart once its soft edge is ignored: solid alpha, small and round.
STAR_SOLID_ALPHA = 128
STAR_MIN_ROUNDNESS = 0.85

# The animated loops: length and frame rates. The character is the costly loop to decode (VP9 with transparency has no
# GPU path that stays on the GPU), and its hair moves slowly enough that 20 fps looks the same.
LOOP_SECONDS = 12
SKY_FPS = 30
CHARACTER_FPS = 20
# The character's loop is twice the sky's, so the same whole number of hair waves plays at half speed. The two loops
# repeat independently on screen, so their lengths need not match.
CHARACTER_LOOP_SECONDS = 24
# Floating: how far the whole character drifts up and down, in whole cycles per character loop (8 s each).
FLOAT_PIXELS = 6
FLOAT_CYCLES = 3
# Twinkle speeds as whole cycles per loop, so every star is back where it started at the seam.
TWINKLE_CYCLES = (2, 3, 4, 5, 6, 8)
# Shooting stars: when each starts (fraction of the loop) and where (fraction of the width). They fly through the
# open sky on either side, since the character covers the middle of the screen.
METEOR_PATHS = ({"start": 0.25, "x": (0.86, 0.97)}, {"start": 0.7, "x": (0.2, 0.3)})
METEOR_LIFE = 0.9  # s
METEOR_COLOR = (255, 235, 250)
# Hair sway: how far the farthest tips move, the two waves' whole cycles per loop, and the wave's length along a strand.
SWAY_PIXELS = 18
SWAY_CYCLES = (2, 3)
SWAY_WAVELENGTH = 260  # px
# Distance over which hair slows to a stop next to the parts that never move (jacket, face, hands, heart, legs).
# Measured on samantha.jpg: 40 px squashed and stretched strands to 46-161% of their area, 120 px keeps them in 83-118%.
STILL_FADE = 120  # px
# Heart glow: pulses per character loop (one every 4 s), how far the light spreads (times the heart's radius), its
# strength and colour.
GLOW_CYCLES = 6
GLOW_SPREAD = 2.5
GLOW_STRENGTH = 0.55
GLOW_COLOR = (190, 255, 245)
# Room around the character in its video, for the swaying tips and the glow.
CROP_MARGIN = 48


# Runs the requested stage.
def main():
    args = parse_args()
    if args.stage == "separate":
        args.out.mkdir(parents=True, exist_ok=True)
        separate(args.image, args.out, args.anchor)
    elif args.stage == "background":
        background(args.work, LOOP_SECONDS, SKY_FPS)
    elif args.stage == "character":
        character(args.work, CHARACTER_LOOP_SECONDS, CHARACTER_FPS)


# Reads the stage, the source image, the output folder and the optional head anchor.
def parse_args():
    parser = argparse.ArgumentParser(
        description="Build the depth wallpaper's assets from a still image."
    )
    stages = parser.add_subparsers(dest="stage", required=True)
    separate_stage = stages.add_parser(
        "separate",
        help="split the character from the background and write the masks and a preview",
    )
    separate_stage.add_argument("--image", type=Path, required=True)
    separate_stage.add_argument("--out", type=Path, required=True)
    separate_stage.add_argument(
        "--anchor",
        type=parse_point,
        help="point the hair sways from, as X,Y; estimated from the face when left out",
    )
    background_stage = stages.add_parser(
        "background",
        help="render bg-loop.mp4: twinkling stars and shooting stars over bg.png",
    )
    background_stage.add_argument(
        "--work",
        type=Path,
        required=True,
        help="the folder the separate stage wrote to",
    )
    character_stage = stages.add_parser(
        "character",
        help="render fg-loop.webm: swaying hair and a pulsing heart, with transparency",
    )
    character_stage.add_argument(
        "--work",
        type=Path,
        required=True,
        help="the folder the separate stage wrote to",
    )
    return parser.parse_args()


# Turns "X,Y" into a pair of integers.
def parse_point(text):
    x, y = text.split(",")
    return int(x), int(y)


# Stage: separate


# Writes fg.png, bg.png, the hair, heart and still masks, stars.json, meta.json and preview.png.
def separate(image_path, out, anchor):
    rgb = np.array(Image.open(image_path).convert("RGB"))
    alpha = drop_attached_stars(keep_main_shape(cut_out_character(rgb)))
    character = alpha > ALPHA_FLOOR

    anchor = anchor or head_anchor(rgb, character)
    hair = hair_mask(rgb, character, anchor)
    heart = heart_mask(rgb, character)
    still = still_mask(rgb, character, hair, heart, anchor)
    stars = detect_stars(rgb, grow(character, HALO))
    background = paint_over_character(rgb, character)

    Image.fromarray(np.dstack([rgb, alpha])).save(out / "fg.png")
    Image.fromarray(background).save(out / "bg.png")
    Image.fromarray(hair.astype(np.uint8) * 255).save(out / "mask-hair.png")
    Image.fromarray(heart.astype(np.uint8) * 255).save(out / "mask-heart.png")
    Image.fromarray(still.astype(np.uint8) * 255).save(out / "mask-still.png")
    (out / "stars.json").write_text(json.dumps(stars, indent=1))
    ys, xs = np.nonzero(character)
    meta = {
        "anchor": list(anchor),
        "bbox": [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())],
    }
    (out / "meta.json").write_text(json.dumps(meta, indent=1))
    Image.fromarray(draw_preview(rgb, character, hair, heart, stars, anchor)).save(
        out / "preview.png"
    )
    print(
        f"character bbox {meta['bbox']}, anchor {anchor}, {len(stars)} stars, "
        f"hair {hair.sum()} px, heart {heart.sum()} px -> {out}"
    )


# Asks rembg's anime model for the character's alpha.
def cut_out_character(rgb):
    # Imported here: loading the model is slow, and the tests never need it.
    from rembg import new_session, remove

    cutout = remove(Image.fromarray(rgb), session=new_session("isnet-anime"))
    return np.array(cutout)[:, :, 3]


# Drops the specks rembg keeps around the character, such as nearby stars, keeping shapes at least 5% of the largest.
def keep_main_shape(alpha):
    count, labels, stats, _ = cv2.connectedComponentsWithStats(
        (alpha > ALPHA_FLOOR).astype(np.uint8)
    )
    if count <= 1:
        return alpha
    areas = stats[1:, cv2.CC_STAT_AREA]
    keep = 1 + np.flatnonzero(areas >= 0.05 * areas.max())
    return np.where(np.isin(labels, keep), alpha, 0).astype(np.uint8)


# Hands back to the sky the stars rembg glued onto the cutout, so they twinkle there instead of swaying with the hair.
def drop_attached_stars(alpha):
    solid = (alpha > STAR_SOLID_ALPHA).astype(np.uint8)
    count, labels, stats, _ = cv2.connectedComponentsWithStats(solid)
    if count <= 1:
        return alpha
    largest = 1 + np.argmax(stats[1:, cv2.CC_STAT_AREA])
    main = labels == largest
    dropped = np.zeros_like(main)
    for i in range(1, count):
        if i == largest or stats[i, cv2.CC_STAT_AREA] > STAR_MAX_AREA:
            continue
        piece = labels == i
        if roundness(piece) >= STAR_MIN_ROUNDNESS:
            dropped |= piece
    # The star's soft edge goes too: every soft pixel nearer the star than the character, out to 30 px. A fixed ring left
    # some of it behind, and the background was then repainted there as a blurry grey disc.
    to_star = ndimage.distance_transform_edt(~dropped)
    to_main = ndimage.distance_transform_edt(~main)
    erase = (to_star < to_main) & (to_star <= 30)
    return np.where(erase, 0, alpha).astype(np.uint8)


# Still parts: jacket, the heart, every patch of skin (face, ear, hands), and the legs (non-hair pixels below and right
# of the head). body_mask keeps only its largest shape, which leaves the face out, hence the separate skin term.
def still_mask(rgb, character, hair, heart, anchor):
    skin = ndimage.binary_fill_holes(
        cv2.morphologyEx(
            (skin_mask(rgb) & character).astype(np.uint8), cv2.MORPH_CLOSE, disk(5)
        )
    )
    legs = legs_region(rgb.shape, anchor) & character & ~hair
    return body_mask(rgb, character) | skin | heart | legs


# Hair: clearly pink pixels, extended into the darker reddish tips they connect to, minus the body and the legs.
def hair_mask(rgb, character, anchor):
    h, s, v = hsv(rgb)
    pink = (h >= 135) & (h <= 175) & (s > 50) & (v > 70) & character
    # The strands fade to dark red-brown at the tips, which the strict pink range misses.
    pinkish = ((h >= 125) | (h <= 12)) & (s > 30) & (v > 30) & character
    closed = cv2.morphologyEx(pinkish.astype(np.uint8), cv2.MORPH_CLOSE, disk(9))
    count, labels = cv2.connectedComponents(closed)
    seeded = np.unique(labels[pink & (labels > 0)])
    hair = grow(np.isin(labels, seeded), 4) & character

    # The trousers share the tips' dark red, so over the legs only clearly pink pixels count as hair.
    hair &= ~(legs_region(rgb.shape, anchor) & ~grow(pink, 4))
    return hair & ~body_mask(rgb, character)


# Sweater, hands and heart as one solid shape, so their pink line art never sways with the hair.
def body_mask(rgb, character):
    h, s, v = hsv(rgb)
    teal = (h >= 70) & (h <= 105) & (s > 25) & (v > 40)
    parts = ((teal | skin_mask(rgb)) & character).astype(np.uint8)
    solid = cv2.morphologyEx(parts, cv2.MORPH_CLOSE, disk(15))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(solid)
    if count <= 1:
        return np.zeros_like(character)
    body = labels == 1 + np.argmax(stats[1:, cv2.CC_STAT_AREA])
    return ndimage.binary_fill_holes(body)


# The bright cyan heart she holds, as its largest blob.
def heart_mask(rgb, character):
    h, s, v = hsv(rgb)
    cyan = (h >= 75) & (h <= 105) & (s > 25) & (v > 140) & character
    closed = cv2.morphologyEx(cyan.astype(np.uint8), cv2.MORPH_CLOSE, disk(7))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(closed)
    if count <= 1:
        return np.zeros_like(character)
    return labels == 1 + np.argmax(stats[1:, cv2.CC_STAT_AREA])


# Estimates the head: the top third of the face, its largest skin-coloured blob.
def head_anchor(rgb, character):
    skin = (skin_mask(rgb) & character).astype(np.uint8)
    count, labels, stats, centroids = cv2.connectedComponentsWithStats(skin)
    face = 1 + np.argmax(stats[1:, cv2.CC_STAT_AREA])
    top, height = stats[face, cv2.CC_STAT_TOP], stats[face, cv2.CC_STAT_HEIGHT]
    return int(centroids[face][0]), int(top + height / 3)


# Finds small bright dots outside the hidden area, with their size, brightness and colour.
def detect_stars(rgb, hidden):
    gray = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    # Against the local median, a big bright area stays one big blob instead of breaking into star-sized edge pieces.
    contrast = gray.astype(np.int16) - cv2.medianBlur(gray, 51)
    bright = (contrast > STAR_MIN_CONTRAST) & ~hidden
    count, labels, stats, centroids = cv2.connectedComponentsWithStats(
        bright.astype(np.uint8)
    )
    stars = []
    for i in range(1, count):
        area = stats[i, cv2.CC_STAT_AREA]
        if area > STAR_MAX_AREA:
            continue
        color = [int(ndimage.mean(rgb[:, :, c], labels, i)) for c in range(3)]
        stars.append(
            {
                "x": float(centroids[i][0]),
                "y": float(centroids[i][1]),
                "radius": float(np.sqrt(area / np.pi)),
                "brightness": int(ndimage.maximum(contrast, labels, i)),
                "color": color,
            }
        )
    return stars


# Repaints only the character and its halo; the sky between strands is real and stays as drawn.
def paint_over_character(rgb, character):
    hole = grow(character, HALO).astype(np.uint8) * 255
    return cv2.inpaint(rgb, hole, 9, cv2.INPAINT_TELEA)


# Dims the image and marks hair (pink), heart (cyan), stars (yellow rings) and the anchor (red cross).
def draw_preview(rgb, character, hair, heart, stars, anchor):
    preview = (rgb * 0.45).astype(np.uint8)
    preview[character] = (rgb[character] * 0.8).astype(np.uint8)
    preview[hair] = (0.5 * preview[hair] + [127, 0, 110]).astype(np.uint8)
    preview[heart] = (0.5 * preview[heart] + [0, 120, 127]).astype(np.uint8)
    for star in stars:
        center = (round(star["x"]), round(star["y"]))
        cv2.circle(preview, center, round(star["radius"]) + 6, (255, 220, 0), 1)
    cv2.drawMarker(preview, anchor, (255, 40, 40), cv2.MARKER_CROSS, 40, 3)
    return preview


# Stage: background


# Renders bg-loop.mp4 from bg.png and stars.json, and reports how smooth the seam is.
def background(work, seconds, fps):
    sky = np.array(Image.open(work / "bg.png").convert("RGB"))
    stars = json.loads((work / "stars.json").read_text())
    scene = plan_background(sky, stars, seconds, seed=7)

    frames = (draw_background(scene, i / fps) for i in range(seconds * fps))
    h264 = ["-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p"]
    encode(frames, sky.shape, fps, "rgb24", work / "bg-loop.mp4", h264)

    print(f"bg-loop.mp4: {seam_report(draw_background, scene, seconds, fps)} -> {work}")


# Splits each star's light from the sky under it, picks its twinkle speed and phase, and plans the shooting stars.
def plan_background(sky, stars, loop_seconds, seed):
    rng = np.random.default_rng(seed)
    surroundings = cv2.medianBlur(sky, 51).astype(np.float32)
    base = sky.astype(np.float32)
    twinkles = []
    for star in stars:
        window, light = star_light(base, surroundings, star)
        base[window] -= light
        twinkles.append(
            {
                "window": window,
                "light": light,
                "cycles": int(rng.choice(TWINKLE_CYCLES)),
                "phase": rng.uniform(0, 2 * np.pi),
                "depth": rng.uniform(0.35, 0.7),
            }
        )
    meteors = [plan_meteor(sky.shape, path, loop_seconds, rng) for path in METEOR_PATHS]
    assert all(m["start"] + m["life"] < loop_seconds for m in meteors), (
        "a shooting star would still be flying at the loop's seam"
    )
    return {
        "base": base,
        "twinkles": twinkles,
        "meteors": meteors,
        "loop": loop_seconds,
    }


# The star's own light: how much brighter than its surroundings it is, within a disc around it.
def star_light(sky, surroundings, star):
    reach = int(np.ceil(star["radius"] * 2.5)) + 2
    x, y = round(star["x"]), round(star["y"])
    top, left = max(y - reach, 0), max(x - reach, 0)
    window = (slice(top, y + reach + 1), slice(left, x + reach + 1))
    light = np.clip(sky[window] - surroundings[window], 0, None)
    ys = np.arange(top, top + light.shape[0])[:, None]
    xs = np.arange(left, left + light.shape[1])[None, :]
    light *= (np.hypot(xs - star["x"], ys - star["y"]) <= reach)[..., None]
    return window, light


# A steep diagonal from high up toward the lower left, inside the path's band and scaled to the image's width.
def plan_meteor(shape, path, loop_seconds, rng):
    height, width = shape[:2]
    angle = np.deg2rad(rng.uniform(48, 60))
    return {
        "start": path["start"] * loop_seconds,
        "life": METEOR_LIFE,
        "origin": (rng.uniform(*path["x"]) * width, rng.uniform(0.04, 0.18) * height),
        "direction": (-np.cos(angle), np.sin(angle)),
        "speed": 0.35 * width,  # px/s
        "trail": 0.1 * width,  # px
    }


# One frame of the loop at time t: each star at its twinkle brightness, plus any shooting star in flight.
def draw_background(scene, t):
    frame = scene["base"].copy()
    for star in scene["twinkles"]:
        # The cycle count is whole, so at t = loop this is exactly 0 again, with no rounding drift.
        turn = (star["cycles"] * t / scene["loop"]) % 1
        brightness = 1 + star["depth"] * np.cos(2 * np.pi * turn + star["phase"])
        frame[star["window"]] += star["light"] * brightness
    for meteor in scene["meteors"]:
        age = t - meteor["start"]
        if 0 <= age <= meteor["life"]:
            draw_meteor(frame, meteor, age)
    return np.clip(frame, 0, 255).astype(np.uint8)


# Adds a shooting star's glowing head and fading trail, faded in and out so it never pops.
def draw_meteor(frame, meteor, age):
    progress = age / meteor["life"]
    direction = np.array(meteor["direction"])
    head = np.array(meteor["origin"]) + direction * meteor["speed"] * age
    tail = head - direction * meteor["trail"] * min(1.0, progress * 3)

    glow = np.zeros(frame.shape[:2], np.float32)
    steps = 24
    for i in range(steps):
        start = head + (tail - head) * i / steps
        end = head + (tail - head) * (i + 1) / steps
        cv2.line(glow, as_point(start), as_point(end), 1 - i / steps, 2, cv2.LINE_AA)
    cv2.circle(glow, as_point(head), 2, 1.0, -1, cv2.LINE_AA)
    glow += cv2.GaussianBlur(glow, (0, 0), 3)

    fade = np.sin(np.pi * progress)
    frame += glow[..., None] * np.array(METEOR_COLOR, np.float32) * fade


# Stage: character


# Renders fg-loop.webm, cropped to the character, and character.json with where that crop sits on screen.
def character(work, seconds, fps):
    rgba = np.array(Image.open(work / "fg.png").convert("RGBA"))
    hair = np.array(Image.open(work / "mask-hair.png")) > 127
    heart = np.array(Image.open(work / "mask-heart.png")) > 127
    still = np.array(Image.open(work / "mask-still.png")) > 127
    meta = json.loads((work / "meta.json").read_text())

    crop = crop_window(meta["bbox"], rgba.shape)
    anchor = (meta["anchor"][0] - crop[1].start, meta["anchor"][1] - crop[0].start)
    scene = plan_character(
        rgba[crop], hair[crop], heart[crop], still[crop], anchor, seconds
    )

    frames = (draw_character(scene, i / fps) for i in range(seconds * fps))
    # Transparency in VP9 needs auto-alt-ref off; crf 30 keeps the line art crisp.
    vp9 = ["-c:v", "libvpx-vp9", "-pix_fmt", "yuva420p", "-b:v", "0", "-crf", "30"]
    vp9 += ["-auto-alt-ref", "0", "-row-mt", "1", "-deadline", "good", "-cpu-used", "2"]
    encode(frames, scene["rgba"].shape, fps, "rgba", work / "fg-loop.webm", vp9)

    placement = {"x": crop[1].start, "y": crop[0].start}
    (work / "character.json").write_text(json.dumps(placement, indent=1))
    print(
        f"fg-loop.webm at {placement}: {seam_report(draw_character, scene, seconds, fps)}"
    )


# The character's bounding box plus room to sway, clipped to the image and kept even-sized for the video encoder.
def crop_window(bbox, shape):
    left, top = max(bbox[0] - CROP_MARGIN, 0), max(bbox[1] - CROP_MARGIN, 0)
    right = min(bbox[2] + CROP_MARGIN, shape[1])
    bottom = min(bbox[3] + CROP_MARGIN, shape[0])
    right -= (right - left) % 2
    bottom -= (bottom - top) % 2
    return slice(top, bottom), slice(left, right)


# Precomputes how strongly each pixel sways, its distance along the strands, and the heart's glow.
def plan_character(rgba, hair, heart, still, anchor, loop_seconds):
    height, width = hair.shape
    ys, xs = np.mgrid[:height, :width].astype(np.float32)
    distance = np.hypot(xs - anchor[0], ys - anchor[1])

    # Reaches well past the hair and fades slowly, so tips sway out into empty sky without being clipped, and the
    # field is nearly uniform around each tip: a steep fade there folds the warp and doubles the tip's outline.
    near_hair = cv2.GaussianBlur(
        grow(hair, 3 * SWAY_PIXELS).astype(np.float32), (0, 0), 12
    )
    # The still parts never move; hair eases to a stop over STILL_FADE px before reaching them, since a sharp stop folds
    # the warp. The darkest tip ends are in neither mask, so they sway along with their strand.
    calm = np.clip(ndimage.distance_transform_edt(~still) / STILL_FADE, 0, 1)
    calm = calm * calm * (3 - 2 * calm)
    reach = np.clip(distance / distance[hair].max(), 0, 1) ** 1.6
    sway = SWAY_PIXELS * near_hair * calm * reach

    # Colours premultiplied by alpha, so warping never drags dark fringes in from transparent pixels.
    alpha = rgba[:, :, 3:].astype(np.float32) / 255
    premultiplied = np.dstack([rgba[:, :, :3] * alpha, alpha * 255]).astype(np.float32)

    radius = np.sqrt(heart.sum() / np.pi)
    hy, hx = np.argwhere(heart).mean(axis=0)
    halo = np.exp(-((np.hypot(xs - hx, ys - hy) / (GLOW_SPREAD * radius)) ** 2))
    glow = GLOW_STRENGTH * np.maximum(halo, heart.astype(np.float32))

    return {
        "rgba": premultiplied,
        "sway": sway,
        "distance": distance,
        "glow": glow,
        "grid": (xs, ys),
        "loop": loop_seconds,
        "float": FLOAT_PIXELS,
    }


# How far the whole character has drifted down at time t (negative is up): a slow, even float.
def float_offset(scene, t):
    turn = (FLOAT_CYCLES * t / scene["loop"]) % 1
    return scene["float"] * np.sin(2 * np.pi * turn)


# How far each pixel has moved at time t: a wave travelling from the head down each strand.
def hair_offsets(scene, t):
    main, ripple = (
        2 * np.pi * ((cycles * t / scene["loop"]) % 1)
        - scene["distance"] / SWAY_WAVELENGTH
        for cycles in SWAY_CYCLES
    )
    dx = scene["sway"] * (np.sin(main) + 0.35 * np.sin(ripple + 1.3))
    dy = scene["sway"] * 0.5 * (np.cos(main) + 0.35 * np.cos(ripple))
    return dx, dy


# One frame of the character at time t, with straight (not premultiplied) alpha as the video expects.
def draw_character(scene, t):
    # The glow goes on before warping, so it floats along with the heart.
    turn = (GLOW_CYCLES * t / scene["loop"]) % 1
    light = scene["glow"] * (0.2 + 0.8 * (0.5 - 0.5 * np.cos(2 * np.pi * turn)))
    lit = scene["rgba"].copy()
    lit[:, :, :3] += light[..., None] * np.array(GLOW_COLOR, np.float32)
    lit[:, :, 3] += light * (255 - lit[:, :, 3])

    # Each output pixel takes the colour from where its strand was, plus the even float; OpenCV wants float32 maps.
    dx, dy = hair_offsets(scene, t)
    xs, ys = scene["grid"]
    from_x = (xs - dx).astype(np.float32)
    from_y = (ys - dy - float_offset(scene, t)).astype(np.float32)
    frame = cv2.remap(lit, from_x, from_y, cv2.INTER_LINEAR, borderValue=0)

    alpha = frame[:, :, 3:]
    colour = np.divide(
        frame[:, :, :3] * 255,
        alpha,
        out=np.zeros_like(frame[:, :, :3]),
        where=alpha > 0,
    )
    return np.clip(np.dstack([colour, alpha]), 0, 255).astype(np.uint8)


# Pipes frames into ffmpeg with the given pixel format and codec settings, without audio.
def encode(frames, shape, fps, pixel_format, path, codec):
    height, width = shape[:2]
    command = ["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo"]
    command += ["-pix_fmt", pixel_format, "-s", f"{width}x{height}", "-r", str(fps)]
    command += ["-i", "-", "-an", *codec, "-movflags", "+faststart", str(path)]
    with subprocess.Popen(command, stdin=subprocess.PIPE) as ffmpeg:
        for frame in frames:
            ffmpeg.stdin.write(frame.tobytes())
        ffmpeg.stdin.close()
        if ffmpeg.wait() != 0:
            raise SystemExit(f"ffmpeg failed writing {path}")


# Helpers


# Hue, saturation and value, the channels the colour masks select by.
def hsv(rgb):
    return cv2.split(cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV))


# Skin-coloured pixels: face, ear and hands.
def skin_mask(rgb):
    h, s, v = hsv(rgb)
    return (h >= 5) & (h <= 25) & (s > 40) & (v > 140)


# Below and right of the head, where the legs are.
def legs_region(shape, anchor):
    ys, xs = np.ogrid[: shape[0], : shape[1]]
    return (xs >= anchor[0] + 60) & (ys >= anchor[1] + 110)


# The jump from the last frame back to the first beside an ordinary step; the seam should be no bigger.
def seam_report(draw, scene, seconds, fps):
    last, first, second = (
        draw(scene, t) for t in ((seconds * fps - 1) / fps, 0, 1 / fps)
    )
    return f"seam change {frame_change(last, first):.3f}, ordinary step {frame_change(first, second):.3f}"


# 1 for a perfect disc, lower for elongated or ragged shapes (4π·area / perimeter²).
def roundness(mask):
    contours, _ = cv2.findContours(
        mask.astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE
    )
    perimeter = cv2.arcLength(max(contours, key=cv2.contourArea), True)
    return 4 * np.pi * mask.sum() / max(perimeter, 1) ** 2


# Average per-pixel change between two frames, on a 0-255 scale.
def frame_change(a, b):
    return float(np.abs(a.astype(np.int16) - b.astype(np.int16)).mean())


# Rounds a float position to the integer pixel OpenCV draws at.
def as_point(position):
    return int(round(position[0])), int(round(position[1]))


# A round structuring element of the given radius.
def disk(radius):
    return cv2.getStructuringElement(
        cv2.MORPH_ELLIPSE, (2 * radius + 1, 2 * radius + 1)
    )


# Grows a mask outward by the given number of pixels.
def grow(mask, pixels):
    return cv2.dilate(mask.astype(np.uint8), disk(pixels)).astype(bool)


if __name__ == "__main__":
    main()
