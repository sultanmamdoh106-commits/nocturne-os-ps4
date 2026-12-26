#!/usr/bin/env python3
"""Nocturne OS settings: display, audio, network and system information.

All pages call the standard command line tools that the root filesystem ships
(xrandr, amixer, nmcli, /sys). Nothing is simulated: when a tool is missing the
page says so.
"""
import sys

import nocturne_common as nc


class Settings:
    def __init__(self):
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
        self.Gtk = Gtk
        nc.load_theme()

        self.window = Gtk.Window(title="Nocturne Settings")
        self.window.set_default_size(1100, 720)
        self.window.connect("key-press-event", self._on_key)
        self.window.connect("destroy", Gtk.main_quit)

        outer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        self.window.add(outer)

        sidebar = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        sidebar.get_style_context().add_class("sidebar")
        sidebar.set_size_request(240, -1)
        outer.pack_start(sidebar, False, False, 0)

        self.stack = Gtk.Stack()
        self.stack.set_hexpand(True)
        outer.pack_start(self.stack, True, True, 0)

        first = None
        for name, builder in (("Display", self._display_page),
                              ("Audio", self._audio_page),
                              ("Network", self._network_page),
                              ("Time", self._time_page),
                              ("About", self._about_page)):
            button = Gtk.ToggleButton(label=name)
            button.connect("clicked", self._show, name)
            sidebar.pack_start(button, False, False, 0)
            self.stack.add_named(builder(), name)
            if first is None:
                first = button
                button.set_active(True)
        self.window.show_all()

    def _on_key(self, _widget, event):
        from gi.repository import Gdk
        if event.keyval in (Gdk.KEY_Escape, Gdk.KEY_BackSpace):
            self.Gtk.main_quit()
            return True
        return False

    def _show(self, button, name):
        self.stack.set_visible_child_name(name)
        for sibling in button.get_parent().get_children():
            if isinstance(sibling, self.Gtk.ToggleButton) and sibling is not button:
                sibling.set_active(False)

    def _card(self, title):
        Gtk = self.Gtk
        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        card.get_style_context().add_class("card")
        label = Gtk.Label(label=title)
        label.set_xalign(0)
        label.get_style_context().add_class("value")
        card.pack_start(label, False, False, 0)
        return card

    def _page(self, *widgets):
        Gtk = self.Gtk
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        box.set_border_width(24)
        for widget in widgets:
            box.pack_start(widget, False, False, 0)
        return box

    # --- pages -------------------------------------------------------------
    def _display_page(self):
        Gtk = self.Gtk
        card = self._card("Outputs")
        ok, out = nc.run(["xrandr", "--query"])
        if ok:
            for line in out.splitlines():
                if " connected" in line:
                    label = Gtk.Label(label=line.split()[0] + "  " + line.split(" connected")[1])
                    label.set_xalign(0)
                    card.pack_start(label, False, False, 0)
        else:
            card.pack_start(Gtk.Label(label="xrandr is not available."), False, False, 0)

        note = Gtk.Label(label="Mode changes are applied by the AMD driver at boot. "
                               "Use xrandr to change them for this session only.")
        note.set_line_wrap(True)
        note.set_xalign(0)
        note.get_style_context().add_class("dim")
        card.pack_start(note, False, False, 0)
        return self._page(card)

    def _audio_page(self):
        Gtk = self.Gtk
        card = self._card("Volume")
        scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 5)
        scale.set_draw_value(True)
        ok, out = nc.run(["amixer", "get", "Master"])
        card.pack_start(scale, False, False, 0)
        if ok:
            card.pack_start(Gtk.Label(label=out.splitlines()[-1] if out else ""), False, False, 0)
        scale.connect("value-changed",
                      lambda s: nc.run(["amixer", "-q", "sset", "Master", "%d%%" % int(s.get_value())]))

        devices = self._card("Playback devices")
        ok, out = nc.run(["aplay", "-l"])
        text = out if ok else "aplay is not available."
        label = Gtk.Label(label="\n".join(text.splitlines()[:8]))
        label.set_xalign(0)
        devices.pack_start(label, False, False, 0)
        return self._page(card, devices)

    def _network_page(self):
        Gtk = self.Gtk
        iface, up, address = nc.net_state()
        card = self._card("Connection")
        card.pack_start(Gtk.Label(label="interface: %s" % (iface or "none")), False, False, 0)
        card.pack_start(Gtk.Label(label="state: %s" % ("up" if up else "down")), False, False, 0)
        card.pack_start(Gtk.Label(label="address: %s" % (address or "-")), False, False, 0)

        listing = self._card("NetworkManager")
        ok, out = nc.run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"])
        label = Gtk.Label(label=out if ok else "nmcli is not available.")
        label.set_xalign(0)
        listing.pack_start(label, False, False, 0)

        hint = Gtk.Label(label="Wi-Fi from the terminal: nocturne-wifi list\n"
                               "nocturne-wifi connect \"SSID\" \"password\"\n"
                               "USB Ethernet/tethering is picked up by NetworkManager.")
        hint.set_line_wrap(True)
        hint.set_xalign(0)
        hint.get_style_context().add_class("dim")
        listing.pack_start(hint, False, False, 0)
        return self._page(card, listing)

    def _time_page(self):
        Gtk = self.Gtk
        card = self._card("Current time")
        self.time_label = Gtk.Label(label="")
        self.time_label.set_xalign(0)
        self.time_label.get_style_context().add_class("value")
        card.pack_start(self.time_label, False, False, 0)

        sync = Gtk.Button(label="Sync now (NTP)")
        sync.connect("clicked", self._sync_time)
        card.pack_start(sync, False, False, 0)

        note = Gtk.Label(label="If the console has no internet, set the time from the "
                               "phone over the console terminal: date -s 'YYYY-MM-DD HH:MM' "
                               "then run: nocturne-time. The time is saved for the next boot.")
        note.set_line_wrap(True)
        note.set_xalign(0)
        note.get_style_context().add_class("dim")
        card.pack_start(note, False, False, 0)

        self._refresh_time()
        return self._page(card)

    def _refresh_time(self):
        ok, out = nc.run(["date", "+%Y-%m-%d %I:%M %p"], timeout=2)
        self.time_label.set_text(out if ok else "date is not available")

    def _sync_time(self, _button):
        nc.run(["nocturne-time"], timeout=80)
        self._refresh_time()

    def _about_page(self):
        Gtk = self.Gtk
        info = nc.os_release()
        card = self._card(info.get("PRETTY_NAME", "Nocturne OS"))
        rows = [
            ("Kernel", nc.read("/proc/sys/kernel/osrelease")),
            ("Build", nc.read("/proc/sys/kernel/version")),
            ("Processor", [l.split(":", 1)[1].strip()
                           for l in nc.read("/proc/cpuinfo").splitlines()
                           if l.startswith("model name")][:1]),
            ("Memory", "%d MiB" % (nc.meminfo().get("MemTotal", 0) // 1024)),
            ("Temperature", ("%.0f C" % nc.cpu_temp()) if nc.cpu_temp() else "not reported"),
            ("Target", "PlayStation 4 Slim, firmware 9.00"),
        ]
        for key, value in rows:
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            name = Gtk.Label(label=key)
            name.set_xalign(0)
            name.set_size_request(200, -1)
            name.get_style_context().add_class("dim")
            val = Gtk.Label(label=str(value))
            val.set_xalign(0)
            val.set_selectable(True)
            val.set_line_wrap(True)
            row.pack_start(name, False, False, 0)
            row.pack_start(val, True, True, 0)
            card.pack_start(row, False, False, 0)

        warning = Gtk.Label(
            label="Hardware support depends on the PS4 kernel build and has not been "
                  "verified on a physical console by this project.")
        warning.set_line_wrap(True)
        warning.set_xalign(0)
        warning.get_style_context().add_class("dim")
        card.pack_start(warning, False, False, 0)
        return self._page(card)


def main():
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
    except (ImportError, ValueError):
        print("nocturne_settings: PyGObject/GTK3 is not available", file=sys.stderr)
        return 1
    Settings()
    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
