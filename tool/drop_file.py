#!/usr/bin/env python3
"""Drops a file on the window of RookLab, as somebody does with a mouse. For the integration test on Linux:

    python3 tool/drop_file.py <file>

It opens a small window and drags the file from there, so it needs X11, `xdotool`, and GTK for Python.
"""
import pathlib
import subprocess
import sys

import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GLib, Gtk  # noqa: E402

SIZE = 80
was_taken = False


def xdotool(*arguments):
    return subprocess.run(["xdotool", *map(str, arguments)], check=True, capture_output=True, text=True).stdout


def main(path):
    window = Gtk.Window(type=Gtk.WindowType.POPUP)
    window.set_default_size(SIZE, SIZE)
    box = Gtk.EventBox()
    window.add(box)
    box.drag_source_set(Gdk.ModifierType.BUTTON1_MASK, [], Gdk.DragAction.COPY)
    box.drag_source_add_uri_targets()
    uri = pathlib.Path(path).resolve().as_uri()
    box.connect("drag-data-get", lambda _, __, data, *___: data.set_uris([uri]))

    def end(_, context):
        global was_taken
        was_taken = Gdk.drag_drop_succeeded(context)
        Gtk.main_quit()

    box.connect("drag-end", end)
    window.move(0, 0)
    window.show_all()

    places = [(SIZE + 20 * i, SIZE + 20 * i) for i in range(1, 12)]
    steps = [
        lambda: xdotool("mousemove", SIZE // 2, SIZE // 2),
        lambda: xdotool("mousedown", 1),
        *[lambda x=x, y=y: xdotool("mousemove", x, y) for x, y in places],
        lambda: xdotool("mouseup", 1),
    ]

    def step():
        if steps:
            steps.pop(0)()
        return bool(steps)

    GLib.timeout_add(1000, lambda: GLib.timeout_add(150, step) and False)
    GLib.timeout_add_seconds(20, Gtk.main_quit)
    Gtk.main()
    if not was_taken:
        sys.exit("Nobody has taken the file")


if __name__ == "__main__":
    main(sys.argv[1])
