#!/usr/bin/env python3
"""Nocturne OS panel: taskbar for the television desktop.

Bottom bar with a launcher button, the application registry, network and
thermal indicators, a volume slider and a clock. Losing the panel ends the
session (it is the last process .xinitrc starts).
"""
import json
import os
import signal
import sys

import nocturne_common as nc

APPS = "/opt/nocturne/apps/apps.json"
PANEL_HEIGHT = 64


class Panel:
    def __init__(self):
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gdk, GLib, Gtk
        self.Gtk = Gtk
        self.GLib = GLib

        nc.load_theme()

        self.window = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
        self.window.set_title("Nocturne panel")
        self.window.set_decorated(False)
        self.window.set_resizable(False)
        self.window.set_skip_taskbar_hint(True)
        self.window.set_keep_above(True)
        self.window.set_type_hint(Gdk.WindowTypeHint.DOCK)
        self.window.get_style_context().add_class("panel")
        self.window.connect("destroy", Gtk.main_quit)

        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        box.set_border_width(4)
        self.window.add(box)

        launcher = Gtk.Button(label="\u25c8 Apps")
        launcher.connect("clicked", lambda *_: nc.launch("nocturne-launcher"))
        box.pack_start(launcher, False, False, 0)

        self.apps_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=2)
        box.pack_start(self.apps_box, False, False, 4)
        self._load_apps()

        box.pack_start(Gtk.Box(), True, True, 0)

        self.net_label = Gtk.Label(label="net --")
        self.net_label.get_style_context().add_class("dim")
        box.pack_start(self.net_label, False, False, 8)

        self.temp_label = Gtk.Label(label="temp --")
        self.temp_label.get_style_context().add_class("dim")
        box.pack_start(self.temp_label, False, False, 8)

        volume = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 5)
        volume.set_size_request(180, -1)
        volume.set_draw_value(False)
        volume.set_value(70)
        volume.connect("value-changed", self._on_volume)
        box.pack_start(volume, False, False, 8)

        self.clock = Gtk.Label()
        self.clock.get_style_context().add_class("value")
        box.pack_start(self.clock, False, False, 12)

        power = Gtk.Button(label="\u23fb")
        power.set_tooltip_text("Session menu")
        power.connect("clicked", self._on_power)
        box.pack_start(power, False, False, 4)

        self.window.connect("realize", self._place)
        self.window.show_all()
        GLib.timeout_add_seconds(2, self._tick)
        self._tick()

    def _load_apps(self):
        Gtk = self.Gtk
        try:
            with open(APPS) as fh:
                apps = json.load(fh)["apps"]
        except (OSError, ValueError, KeyError) as exc:
            apps = []
            print("panel: cannot read the app registry: %s" % exc, file=sys.stderr)
        for app in apps:
            button = Gtk.Button(label=app["name"])
            button.connect("clicked", self._on_app, app)
            self.apps_box.pack_start(button, False, False, 0)

    def _place(self, window, *_):
        display = window.get_display()
        monitor = display.get_primary_monitor() or display.get_monitor(0)
        geo = monitor.get_geometry()
        window.resize(geo.width, PANEL_HEIGHT)
        window.move(geo.x, geo.y + geo.height - PANEL_HEIGHT)

    def _on_app(self, _button, app):
        target = os.path.join("/opt/nocturne", app["exec"])
        nc.launch(target if os.path.exists(target) else app["exec"])

    def _on_volume(self, scale):
        nc.run(["amixer", "-q", "sset", "Master", "%d%%" % int(scale.get_value())])

    def _on_power(self):
        """Small session menu: lock the screen, restart or power off."""
        Gtk = self.Gtk
        menu = Gtk.Menu()
        for label, command in (("Restart session", ["systemctl", "restart", "nocturne"]),
                               ("Reboot", ["reboot"]),
                               ("Power off", ["poweroff"])):
            item = Gtk.MenuItem(label=label)
            item.connect("activate", lambda _i, c=command: nc.run(c, timeout=2))
            menu.append(item)
        menu.show_all()
        menu.popup_at_pointer(None)

    def _tick(self):
        Gtk = self.GLib
        iface, up, address = nc.net_state()
        self.net_label.set_text("%s %s" % (iface or "net", address or ("up" if up else "down")))
        temp = nc.cpu_temp()
        self.temp_label.set_text("temp %s" % ("%d C" % round(temp) if temp else "--"))
        self.clock.set_text(nc.run(["date", "+%H:%M"])[1] or "")
        return True


def main():
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
    except (ImportError, ValueError):
        print("nocturne_panel: PyGObject/GTK3 is not available", file=sys.stderr)
        return 1
    Panel()
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: Gtk.main_quit())
    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
