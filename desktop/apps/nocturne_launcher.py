#!/usr/bin/env python3
"""Nocturne OS application launcher.

Full-screen grid of the registered applications. Arrow keys, Tab, Enter and a
DualShock 4 work the same way: focus moves, Enter starts the focused tile,
Escape closes the launcher.
"""
import json
import os
import sys

import nocturne_common as nc

APPS = "/opt/nocturne/apps/apps.json"
COLUMNS = 4


class Launcher:
    def __init__(self):
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
        self.Gtk = Gtk

        nc.load_theme()
        self.window = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
        self.window.set_title("Nocturne launcher")
        self.window.set_decorated(False)
        self.window.set_keep_above(True)
        self.window.fullscreen()
        self.window.connect("key-press-event", self._on_key)
        self.window.connect("destroy", Gtk.main_quit)

        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        outer.set_border_width(48)
        self.window.add(outer)

        title = Gtk.Label(label="Nocturne OS")
        title.set_xalign(0)
        title.get_style_context().add_class("h1")
        outer.pack_start(title, False, False, 0)

        subtitle = Gtk.Label(label="Choose an application. Enter starts it, Esc closes this screen.")
        subtitle.set_xalign(0)
        subtitle.get_style_context().add_class("dim")
        outer.pack_start(subtitle, False, False, 0)

        grid = Gtk.Grid(column_spacing=18, row_spacing=18)
        grid.set_row_homogeneous(True)
        grid.set_column_homogeneous(True)
        outer.pack_start(grid, True, True, 0)

        self.tiles = []
        for index, app in enumerate(self._apps()):
            tile = self._tile(app)
            grid.attach(tile, index % COLUMNS, index // COLUMNS, 1, 1)
            self.tiles.append(tile)

        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        count = Gtk.Label(label="%d applications" % len(self.tiles))
        count.set_xalign(0)
        count.get_style_context().add_class("dim")
        footer.pack_start(count, True, True, 0)
        close = Gtk.Button(label="Close")
        close.connect("clicked", lambda *_: Gtk.main_quit())
        footer.pack_start(close, False, False, 0)
        outer.pack_start(footer, False, False, 0)

        self.window.show_all()
        if self.tiles:
            self.tiles[0].grab_focus()

    def _apps(self):
        try:
            with open(APPS) as fh:
                return json.load(fh)["apps"]
        except (OSError, ValueError, KeyError) as exc:
            print("launcher: cannot read %s: %s" % (APPS, exc), file=sys.stderr)
            return []

    def _tile(self, app):
        Gtk = self.Gtk
        button = Gtk.Button()
        button.get_style_context().add_class("app-tile")
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        name = Gtk.Label(label=app["name"])
        name.get_style_context().add_class("value")
        comment = Gtk.Label(label=app.get("comment", ""))
        comment.set_line_wrap(True)
        comment.set_max_width_chars(24)
        comment.get_style_context().add_class("dim")
        box.pack_start(name, False, False, 0)
        box.pack_start(comment, True, True, 0)
        button.add(box)
        button.connect("clicked", self._start, app)
        return button

    def _start(self, _widget, app):
        target = os.path.join("/opt/nocturne", app["exec"])
        if not nc.launch(target if os.path.exists(target) else app["exec"]):
            print("launcher: could not start %s" % app["exec"], file=sys.stderr)
            return
        self.Gtk.main_quit()

    def _on_key(self, _widget, event):
        Gtk = self.Gtk
        from gi.repository import Gdk as GdkMod
        key = event.keyval
        if key in (GdkMod.KEY_Escape, GdkMod.KEY_BackSpace):
            Gtk.main_quit()
            return True
        if key in (GdkMod.KEY_Return, GdkMod.KEY_KP_Enter, GdkMod.KEY_space):
            focused = self.window.get_focus()
            if isinstance(focused, Gtk.Button):
                focused.clicked()
            return True
        if key in (GdkMod.KEY_Right, GdkMod.KEY_Down, GdkMod.KEY_Left, GdkMod.KEY_Up,
                   GdkMod.KEY_Tab):
            step = 1 if key in (GdkMod.KEY_Right, GdkMod.KEY_Down, GdkMod.KEY_Tab) else -1
            self._move(step)
            return True
        return False

    def _move(self, step):
        focused = self.window.get_focus()
        index = self.tiles.index(focused) if focused in self.tiles else 0
        target = (index + step) % max(len(self.tiles), 1)
        self.tiles[target].grab_focus()


def main():
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
    except (ImportError, ValueError):
        print("nocturne_launcher: PyGObject/GTK3 is not available", file=sys.stderr)
        return 1
    Launcher()
    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
