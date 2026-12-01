# Tests for desktop_data.py, the readers behind the desktop widgets, on sample /proc text and fake sensor folders.
# Run with: nix build .#checks.x86_64-linux.build-wallpaper

import io
import json
from datetime import date, datetime, timedelta, timezone

import desktop_data
from desktop_data import (
    cpu_busy,
    cpu_temperature,
    day_label,
    fetch_agenda,
    fetch_tasks,
    memory_used,
    parse_events,
    parse_weather,
    sky,
)

CET = timezone(timedelta(hours=1))
# A trimmed Calendar API events.list reply: a timed event and an all-day one.
EVENTS_REPLY = json.dumps(
    {
        "items": [
            {
                "summary": "Maths class",
                "start": {"dateTime": "2026-11-29T19:30:00+01:00"},
            },
            {"summary": "Holiday", "start": {"date": "2026-11-30"}},
            {"start": {"dateTime": "2026-12-01T09:00:00+01:00"}},
        ]
    }
)


def midday(code):
    """Eight three-hourly forecasts with the given weather code at noon."""
    return (
        [{"weatherCode": "113"}] * 4
        + [{"weatherCode": code}]
        + [{"weatherCode": "113"}] * 3
    )


# A trimmed wttr.in ?format=j1 reply; hourly[4] is midday.
WTTR_REPLY = json.dumps(
    {
        "current_condition": [
            {
                "temp_C": "15",
                "FeelsLikeC": "14",
                "humidity": "70",
                "weatherCode": "122",
                "weatherDesc": [{"value": "Overcast "}],
            }
        ],
        "nearest_area": [{"areaName": [{"value": "Lisbon"}]}],
        "weather": [
            {
                "date": "2026-11-29",
                "maxtempC": "15",
                "mintempC": "8",
                "hourly": midday("119"),
            },
            {
                "date": "2026-11-30",
                "maxtempC": "17",
                "mintempC": "8",
                "hourly": midday("113"),
            },
            {
                "date": "2026-12-01",
                "maxtempC": "13",
                "mintempC": "9",
                "hourly": midday("296"),
            },
        ],
    }
)


def test_cpu_busy_is_the_share_of_time_not_spent_idle_between_two_samples():
    # Arrange: 100 ticks pass, 25 of them idle or waiting on disk
    before = "cpu  100 0 100 700 100 0 0 0 0 0"
    after = "cpu  150 0 125 715 110 0 0 0 0 0"

    # Act
    busy = cpu_busy(before, after)

    # Assert
    assert busy == 75


def test_cpu_busy_is_zero_when_no_time_passed():
    # Arrange
    sample = "cpu  100 0 100 700 100 0 0 0 0 0"

    # Act
    busy = cpu_busy(sample, sample)

    # Assert
    assert busy == 0


def test_memory_used_counts_what_is_not_available_in_gib():
    # Arrange
    meminfo = "MemTotal:       16777216 kB\nMemFree:         1048576 kB\nMemAvailable:    4194304 kB\n"

    # Act
    used, total = memory_used(meminfo)

    # Assert
    assert (used, total) == (12, 16)


def test_cpu_temperature_reads_the_processor_sensor_not_the_others(tmp_path):
    # Arrange
    for folder, name, millidegrees in [
        ("hwmon0", "nvme", 40850),
        ("hwmon1", "amdgpu", 45000),
        ("hwmon2", "k10temp", 46875),
    ]:
        (tmp_path / folder).mkdir()
        (tmp_path / folder / "name").write_text(name + "\n")
        (tmp_path / folder / "temp1_input").write_text(f"{millidegrees}\n")

    # Act
    celsius = cpu_temperature(tmp_path)

    # Assert
    assert celsius == 46.875


def test_cpu_temperature_is_none_without_a_processor_sensor(tmp_path):
    # Arrange
    (tmp_path / "hwmon0").mkdir()
    (tmp_path / "hwmon0" / "name").write_text("nvme\n")

    # Act
    celsius = cpu_temperature(tmp_path)

    # Assert
    assert celsius is None


def test_weather_reads_now_and_each_days_high_low_and_midday_sky():
    # Arrange
    reply = WTTR_REPLY

    # Act
    weather = parse_weather(reply)

    # Assert
    assert weather == {
        "temp": 15,
        "feels": 14,
        "humidity": 70,
        "description": "Overcast",
        "sky": "cloudy",
        "place": "Lisbon",
        "days": [
            (date(2026, 11, 29), 15, 8, "cloudy"),
            (date(2026, 11, 30), 17, 8, "sunny"),
            (date(2026, 12, 1), 13, 9, "rain"),
        ],
    }


def test_weather_codes_group_into_the_skies_the_icons_show():
    # Arrange
    codes = {
        "113": "sunny",
        "116": "partly",
        "248": "fog",
        "353": "rain",
        "338": "snow",
        "389": "storm",
        "999": "cloudy",
    }

    # Act
    skies = {code: sky(code) for code in codes}

    # Assert
    assert skies == codes


def test_events_read_timed_and_all_day_starts_and_name_untitled_ones():
    # Arrange
    reply = EVENTS_REPLY

    # Act
    events = parse_events(reply)

    # Assert
    assert events == [
        (datetime(2026, 11, 29, 19, 30, tzinfo=CET), "Maths class"),
        (date(2026, 11, 30), "Holiday"),
        (datetime(2026, 12, 1, 9, 0, tzinfo=CET), "(No title)"),
    ]


def test_day_labels_say_today_and_tomorrow_then_the_weekday():
    # Arrange
    today = date(2026, 11, 29)  # a Sunday

    # Act
    labels = [day_label(today + timedelta(days=n), today) for n in range(3)]

    # Assert
    assert labels == ["Today", "Tomorrow", "Tue"]


def test_agenda_merges_every_calendar_ticked_in_google_calendar_in_time_order(
    monkeypatch,
):
    # Arrange: Google's token, calendar list and events endpoints, faked
    calendars = {
        "items": [
            {"id": "me@example.com", "selected": True},
            {"id": "family@group.calendar.google.com", "selected": True},
            {"id": "hidden@group.calendar.google.com"},
        ]
    }
    family = {
        "items": [
            {
                "summary": "Family dinner",
                "start": {"dateTime": "2026-11-29T18:30:00+01:00"},
            }
        ]
    }
    requests = []

    def fake_urlopen(request, timeout):
        requests.append(request)
        url = request.full_url
        if url.startswith(desktop_data.TOKEN_URL):
            reply = {"access_token": "fresh"}
        elif url.startswith(desktop_data.CALENDARS_URL):
            reply = calendars
        else:
            reply = family if "family" in url else json.loads(EVENTS_REPLY)
        return io.BytesIO(json.dumps(reply).encode())

    monkeypatch.setattr(desktop_data.urllib.request, "urlopen", fake_urlopen)
    token = {"client_id": "id", "client_secret": "secret", "refresh_token": "refresh"}
    now = datetime(2026, 11, 29, 18, 0, tzinfo=CET)

    # Act
    events = fetch_agenda(token, now, days=7)

    # Assert
    refresh, *calls = requests
    assert (
        b"grant_type=refresh_token" in refresh.data
        and b"refresh_token=refresh" in refresh.data
    )
    assert all(call.get_header("Authorization") == "Bearer fresh" for call in calls)
    event_urls = [call.full_url for call in calls[1:]]
    assert len(event_urls) == 2 and not any("hidden" in url for url in event_urls)
    assert all(
        "singleEvents=true" in url and "timeMax=2026-12-06T18" in url
        for url in event_urls
    )
    assert [title for _, title in events] == [
        "Family dinner",
        "Maths class",
        "Holiday",
        "(No title)",
    ]


def test_tasks_list_the_open_top_level_tasks_of_every_list_with_their_due_days(
    monkeypatch,
):
    # Arrange: Google's token, task lists and tasks endpoints, faked
    replies = {
        "lists?": {"items": [{"id": "home"}, {"id": "work"}]},
        "lists/home/": {
            "items": [
                {"id": "1", "title": "Buy milk"},
                {"id": "2", "title": "Whole milk", "parent": "1"},
            ]
        },
        "lists/work/": {
            "items": [
                {"id": "3", "title": "Send report", "due": "2026-11-30T00:00:00.000Z"}
            ]
        },
    }
    urls = []

    def fake_urlopen(request, timeout):
        url = request.full_url
        urls.append(url)
        if url.startswith(desktop_data.TOKEN_URL):
            return io.BytesIO(json.dumps({"access_token": "fresh"}).encode())
        reply = next(body for part, body in replies.items() if part in url)
        return io.BytesIO(json.dumps(reply).encode())

    monkeypatch.setattr(desktop_data.urllib.request, "urlopen", fake_urlopen)
    token = {"client_id": "id", "client_secret": "secret", "refresh_token": "refresh"}

    # Act
    tasks = fetch_tasks(token)

    # Assert
    assert tasks == [("Buy milk", None), ("Send report", date(2026, 11, 30))]
    assert all("showCompleted=false" in url for url in urls if "/tasks?" in url)
