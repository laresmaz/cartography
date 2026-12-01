# Tests for build_wallpaper.py's image logic, on small synthetic images so they run in the Nix sandbox in seconds.
# Run with: nix build .#checks.x86_64-linux.build-wallpaper

import numpy as np

from build_wallpaper import (
    detect_stars,
    draw_background,
    draw_character,
    drop_attached_stars,
    float_offset,
    hair_offsets,
    keep_main_shape,
    plan_background,
    plan_character,
)


def dot(image, x, y, radius, value):
    """Paints a soft round dot, like a star in the wallpaper."""
    ys, xs = np.ogrid[: image.shape[0], : image.shape[1]]
    image[np.hypot(xs - x, ys - y) <= radius] = value


def test_stars_are_found_where_the_bright_dots_are():
    # Arrange
    sky = np.full((200, 300, 3), 30, np.uint8)
    dot(sky, 50, 40, 3, 230)
    dot(sky, 250, 150, 4, 200)
    nothing_hidden = np.zeros(sky.shape[:2], bool)

    # Act
    stars = detect_stars(sky, nothing_hidden)

    # Assert
    found = sorted((round(s["x"]), round(s["y"])) for s in stars)
    assert found == [(50, 40), (250, 150)]


def test_stars_behind_the_character_are_ignored():
    # Arrange
    sky = np.full((200, 300, 3), 30, np.uint8)
    dot(sky, 50, 40, 3, 230)
    dot(sky, 250, 150, 4, 200)
    character = np.zeros(sky.shape[:2], bool)
    character[120:180, 220:280] = True

    # Act
    stars = detect_stars(sky, character)

    # Assert
    assert [(round(s["x"]), round(s["y"])) for s in stars] == [(50, 40)]


def test_large_bright_patches_are_not_stars():
    # Arrange
    sky = np.full((200, 300, 3), 30, np.uint8)
    dot(sky, 150, 100, 40, 220)
    nothing_hidden = np.zeros(sky.shape[:2], bool)

    # Act
    stars = detect_stars(sky, nothing_hidden)

    # Assert
    assert stars == []


def test_only_the_largest_shape_is_kept_from_the_cutout():
    # Arrange
    alpha = np.zeros((100, 100), np.uint8)
    alpha[20:80, 20:80] = 255
    alpha[5:8, 90:93] = 255

    # Act
    kept = keep_main_shape(alpha)

    # Assert
    assert kept[50, 50] == 255
    assert kept[6, 91] == 0


def small_sky():
    """A 200x120 sky with two stars, and the star list detect_stars would give for it."""
    sky = np.full((120, 200, 3), 30, np.uint8)
    dot(sky, 40, 30, 3, 230)
    dot(sky, 150, 80, 3, 230)
    stars = [
        {"x": 40.0, "y": 30.0, "radius": 3.0},
        {"x": 150.0, "y": 80.0, "radius": 3.0},
    ]
    return sky, stars


def test_background_loops_back_to_its_first_frame():
    # Arrange
    sky, stars = small_sky()
    scene = plan_background(sky, stars, loop_seconds=4, seed=1)

    # Act
    first = draw_background(scene, 0.0)
    after_one_loop = draw_background(scene, 4.0)

    # Assert
    assert np.array_equal(first, after_one_loop)


def test_stars_twinkle_out_of_step():
    # Arrange
    sky, stars = small_sky()
    scene = plan_background(sky, stars, loop_seconds=4, seed=1)
    times = np.linspace(0, 4, 40, endpoint=False)

    # Act
    frames = [draw_background(scene, t) for t in times]
    first_star = [int(f[30, 40].sum()) for f in frames]
    second_star = [int(f[80, 150].sum()) for f in frames]

    # Assert
    assert len(set(first_star)) > 1
    assert first_star != second_star


def test_shooting_star_crosses_mid_loop_and_is_gone_at_the_seam():
    # Arrange
    sky, stars = small_sky()
    scene = plan_background(sky, stars, loop_seconds=4, seed=1)
    without_meteors = {**scene, "meteors": []}
    meteor = scene["meteors"][0]
    middle = meteor["start"] + meteor["life"] / 2

    # Act
    lit = draw_background(scene, middle).astype(int)
    dark = draw_background(without_meteors, middle).astype(int)
    at_seam = draw_background(scene, 0.0)

    # Assert
    assert (lit - dark).max() > 50
    assert np.array_equal(at_seam, draw_background(without_meteors, 0.0))


def small_character():
    """A 260x160 character: a jacket block holding a heart near its right side, one strand of hair hanging from the
    head at (172, 15), and the still mask (jacket and heart) that must not move."""
    rgba = np.zeros((160, 260, 4), np.uint8)
    rgba[30:140, 20:130] = (40, 140, 130, 255)
    rgba[20:150, 170:175] = (230, 120, 220, 255)
    hair = np.zeros((160, 260), bool)
    hair[20:150, 170:175] = True
    heart = np.zeros((160, 260), bool)
    heart[70:90, 105:125] = True
    rgba[heart] = (180, 255, 250, 255)
    still = (rgba[:, :, 3] > 0) & ~hair
    return rgba, hair, heart, still, (172, 15)


def test_hair_sways_most_at_the_tips():
    # Arrange
    scene = plan_character(*small_character(), loop_seconds=4)
    times = np.linspace(0, 4, 16, endpoint=False)

    # Act
    moves = [np.hypot(*hair_offsets(scene, t)) for t in times]
    tip = max(m[145, 172] for m in moves)
    root = max(m[22, 172] for m in moves)

    # Assert
    assert tip > 5 * root


def test_jacket_and_heart_never_sway():
    # Arrange
    rgba, hair, heart, still, anchor = small_character()
    scene = plan_character(rgba, hair, heart, still, anchor, loop_seconds=4)
    times = np.linspace(0, 4, 16, endpoint=False)

    # Act
    moves = [np.hypot(*hair_offsets(scene, t)) for t in times]

    # Assert
    assert max(m[still].max() for m in moves) == 0


def test_character_loops_back_to_its_first_frame():
    # Arrange
    scene = plan_character(*small_character(), loop_seconds=4)

    # Act
    first = draw_character(scene, 0.0)
    after_one_loop = draw_character(scene, 4.0)

    # Assert
    assert np.array_equal(first, after_one_loop)


def test_heart_glow_pulses_and_spills_past_the_outline():
    # Arrange
    scene = plan_character(*small_character(), loop_seconds=4)
    times = np.linspace(0, 4, 16, endpoint=False)

    # Act
    frames = [draw_character(scene, t) for t in times]
    heart_light = [int(f[80, 115, :3].sum()) for f in frames]
    beside_body = [int(f[80, 135, 3]) for f in frames]

    # Assert
    assert max(heart_light) - min(heart_light) > 20
    assert max(beside_body) > 0


def test_stars_stuck_to_the_cutout_are_dropped_but_strand_tips_stay():
    # Arrange
    alpha = np.zeros((100, 140), np.uint8)
    alpha[20:80, 20:80] = 255
    alpha[45:55, 80:96] = 60
    dot(alpha, 101, 50, 6, 255)
    alpha[16:20, 50:52] = 60
    alpha[0:16, 50:53] = 255

    # Act
    kept = drop_attached_stars(alpha)

    # Assert
    assert kept[50, 101] == 0
    assert kept[50, 50] == 255
    assert kept[8, 51] == 255


def test_whole_character_floats_a_few_pixels_and_is_back_at_the_seam():
    # Arrange
    scene = plan_character(*small_character(), loop_seconds=4)
    times = np.linspace(0, 4, 32, endpoint=False)

    # Act
    heights = [float_offset(scene, t) for t in times]

    # Assert
    assert 2 < max(abs(h) for h in heights) <= 8
    assert float_offset(scene, 0.0) == float_offset(scene, 4.0)


def test_floating_moves_the_jacket_without_bending_it():
    # Arrange
    scene = plan_character(*small_character(), loop_seconds=4)
    times = np.linspace(0, 4, 32, endpoint=False)
    highest = max(times, key=lambda t: abs(float_offset(scene, t)))
    shift = round(float_offset(scene, highest))

    # Act
    frame = draw_character(scene, highest)
    still = draw_character({**scene, "float": 0}, 0.0)

    # Assert
    jacket = (slice(60, 100), slice(30, 60))
    moved = (slice(60 + shift, 100 + shift), slice(30, 60))
    assert np.abs(frame[moved][:, :, 3].astype(int) - still[jacket][:, :, 3]).max() <= 1
