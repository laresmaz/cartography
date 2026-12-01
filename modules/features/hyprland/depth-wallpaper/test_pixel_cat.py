# Tests for pixel_cat.py's choice of what the cat does next, with short runs so they finish instantly.
# Run with: nix build .#checks.x86_64-linux.build-wallpaper

from itertools import groupby

from pixel_cat import CatScript


def runs(script, ticks):
    """The animations played, one entry per uninterrupted run, with how many ticks each lasted."""
    names = [script.step()[0] for _ in range(ticks)]
    return [(name, len(list(group))) for name, group in groupby(names)]


def test_cat_starts_with_the_first_animation_and_walks_through_its_frames_in_order():
    # Arrange
    script = CatScript({"Sleepy": 4, "Idle": 3}, run_ticks=6)

    # Act
    first = [script.step() for _ in range(4)]

    # Assert
    assert first == [("Idle", 0), ("Idle", 1), ("Idle", 2), ("Idle", 0)]


def test_each_animation_repeats_whole_loops_until_its_run_time_is_up():
    # Arrange: a 5-frame loop needs three loops to reach 12 ticks
    script = CatScript({"Idle": 5, "Sleepy": 4}, run_ticks=12)

    # Act
    played = runs(script, 31)

    # Assert
    assert played == [("Idle", 15), ("Sleepy", 12), ("Idle", 4)]


def test_animations_follow_the_playlist_skip_missing_ones_and_start_over():
    # Arrange: Idle2 and the rest are not in the folder
    script = CatScript({"Eating": 1, "Sleep": 1, "Idle": 1, "Sleepy": 1}, run_ticks=1)

    # Act
    played = [name for name, _ in runs(script, 8)]

    # Assert
    assert played == ["Idle", "Sleepy", "Sleep", "Eating"] * 2
