#!/usr/bin/env python3
"""Does what other apps and the user do on an emulator of Android while the integration test runs there:

    python3 tool/android_user.py <device>

The test writes into the log of the device what it wants, such as "rooklab-test: share a picture", and then waits for what
that leads to. See integration_test/pictures.dart. This goes on until somebody ends it.
"""
import pathlib
import re
import signal
import subprocess
import sys
import time
import xml.etree.ElementTree as ElementTree

PICTURE = pathlib.Path(__file__).parent.parent / "site/img/board-0-412.webp"
ON_DEVICE = "/sdcard/Pictures/rooklab-test.webp"
IMAGES = "content://media/external/images/media"
CAMERA = "com.android.camera2"
DEVICE = sys.argv[1]


def adb(*arguments, seconds=60):
    """What adb says. An emulator that is busy can take very long to answer, and then this is empty."""
    try:
        run = subprocess.run(
            ["adb", "-s", DEVICE, *arguments], capture_output=True, text=True, errors="replace", timeout=seconds
        )
    except subprocess.TimeoutExpired:
        say(f"No answer to {arguments}")
        return ""
    return run.stdout + run.stderr


def shell(command, **options):
    return adb("shell", command, **options)


def say(text):
    print(f"android_user: {text}", flush=True)


def put_picture():
    """Puts a picture among the photos, where the app may not read it by itself. Returns its address."""
    # This begins while the app is still being built, which keeps the emulator busy for minutes.
    while True:
        say(adb("push", str(PICTURE), ON_DEVICE).strip())
        for _ in range(10):
            rows = shell(f"content query --uri {IMAGES} --projection _id:_display_name", seconds=30)
            found = re.search(r"_id=(\d+), _display_name=rooklab-test.webp", rows)
            if found:
                return f"{IMAGES}/{found[1]}"
            time.sleep(2)
        say(f"The picture is not among the photos yet: {rows.strip()}")
        shell(f"am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://{ON_DEVICE}", seconds=30)


def share(extra, more=""):
    say(
        shell(
            "am start -n app.rooklab/.ReceiveActivity -a android.intent.action.SEND -t image/webp"
            f" {extra} {more}"
        ).strip()
    )


def on_screen():
    """All that is on the screen: what it says or is called, and where its middle is."""
    answer = shell("rm -f /sdcard/screen.xml; uiautomator dump /sdcard/screen.xml")
    try:
        screen = ElementTree.fromstring(shell("cat /sdcard/screen.xml"))
    except ElementTree.ParseError:
        say(f"The screen cannot be read: {answer.strip()}")
        return []
    found = []
    for node in screen.iter("node"):
        words = " | ".join(filter(None, (node.get(it) for it in ("text", "content-desc", "resource-id"))))
        edges = [int(it) for it in re.findall(r"\d+", node.get("bounds", ""))]
        if words and len(edges) == 4:
            found.append((words, (edges[0] + edges[2]) // 2, (edges[1] + edges[3]) // 2))
    return found


def in_front():
    """The activity that the user sees."""
    found = re.search(r"topResumedActivity=.*? ([\w.]+/[\w.$]+)", shell("dumpsys activity activities"))
    return found[1] if found else ""


def tap_until_back(patterns, seconds=75):
    """Taps the first of the patterns that is on the screen, again and again, until RookLab is in front again."""
    end = time.time() + seconds
    was_away = False
    while time.time() < end:
        app = in_front()
        if app.startswith("app.rooklab/"):
            if was_away:
                return say("RookLab is back")
            time.sleep(0.5)
            continue
        # Between two apps, none is in front for a moment.
        was_away = was_away or app != ""
        screen = on_screen()
        for pattern in patterns:
            match = next((it for it in screen if re.search(pattern, it[0])), None)
            if match:
                words, x, y = match
                say(f"{app}: taps {words!r}")
                shell(f"input tap {x} {y}")
                was_away = True
                break
        else:
            say(f"{app}: nothing to tap among {[it[0] for it in screen]}")
        time.sleep(1.5)
    say("RookLab did not come back")


def close_apps():
    for _ in range(40):
        app = in_front()
        if app and not app.startswith("app.rooklab/"):
            say(f"closes {app}")
            shell("input keyevent KEYCODE_BACK")
            time.sleep(1)
            if in_front().startswith("app.rooklab/"):
                return
        time.sleep(0.5)
    say("No list of apps was there")


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit())
    adb("logcat", "-c")
    address = put_picture()
    say(f"The picture is {address}")
    for permission in ("CAMERA", "RECORD_AUDIO", "ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION"):
        shell(f"pm grant {CAMERA} android.permission.{permission}")
    stream = f"--eu android.intent.extra.STREAM {address}"
    wishes = {
        "share a picture": lambda: share(stream, f"-d {address} --grant-read-uri-permission"),
        "share a picture that it may not read": lambda: share(stream),
        "share no picture": lambda: share(""),
        "share a text instead": lambda: share("--es android.intent.extra.STREAM hello"),
        "choose the picture": lambda: tap_until_back(
            [r"^Add\b|^Done\b", r"rooklab-test", r"Photo taken|Media item", r"icon_thumbnail", r"Recent|Images|Photos"]
        ),
        "take a photo": lambda: tap_until_back(
            [r"done_button|\bDone\b", r"(?i)while using the app", r"confirm_button|\bNEXT\b", r"shutter_button|Shutter"]
        ),
        "close the list of apps": close_apps,
    }
    only_new = []
    while True:
        log = subprocess.Popen(
            ["adb", "-s", DEVICE, "logcat", *only_new, "-s", "flutter:I"],
            stdout=subprocess.PIPE,
            text=True,
            errors="replace",
        )
        try:
            for line in log.stdout:
                _, mark, wish = line.partition("rooklab-test: ")
                if mark:
                    say(wish.strip())
                    wishes[wish.strip()]()
        finally:
            log.kill()
        # The connection can end, and then this begins again.
        only_new = ["-T", "1"]
        time.sleep(2)


if __name__ == "__main__":
    main()
