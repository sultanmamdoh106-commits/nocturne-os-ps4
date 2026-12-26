#!/usr/bin/env python3
"""Nocturne OS system monitor: CPU load, memory, thermal headroom.

Reads /proc/stat, /proc/meminfo and /sys/class/thermal once per second and
draws a small history with Cairo. The PS4 has one 8 GiB unified memory pool
shared with the GPU, so the memory bar counts the VRAM carve-out as used.
"""
import os
import sys
import time

import nocturne_common as nc

HISTORY = 120
VRAM_FILE = "/etc/nocturne/vram.txt"


def vram_mb():
    try:
        with open(VRAM_FILE) as fh:
            return int(fh.read().strip())
    except (OSError, ValueError):
        return 0


def cpu_sample():
    with open("/proc/stat") as fh:
        fields = fh.readline().split()[1:]
    values = [int(v) for v in fields]
    idle = values[3] + (values[4] if len(values) > 4 else 0)
    return sum(values), idle


class Monitor:
    def __init__(self):
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import GLib, Gtk
        self.Gtk = Gtk
        self.GLib = GLib
        nc.load_theme()

        self.window = Gtk.Window(title="Nocturne System Monitor")
        self.window.set_default_size(1000, 640)
        self.window.connect("key-press-event", self._on_key)
        self.window.connect("destroy", Gtk.main_quit)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        box.set_border_width(22)
        self.window.add(box)

        self.cpu_label = Gtk.Label(label="CPU --")
        self.cpu_label.set_xalign(0)
        self.cpu_label.get_style_context().add_class("h1")
        box.pack_start(self.cpu_label, False, False, 0)

        self.graph = Gtk.DrawingArea()
        self.graph.set_size_request(-1, 220)
        self.graph.connect("draw", self._draw)
        box.pack_start(self.graph, False, False, 0)

        self.mem = Gtk.LevelBar()
        self.mem.set_min_value(0)
        self.mem.set_max_value(100)
        box.pack_start(self.mem, False, False, 0)
        self.mem_label = Gtk.Label(label="Memory --")
        self.mem_label.set_xalign(0)
        box.pack_start(self.mem_label, False, False, 0)

        self.thermal_label = Gtk.Label(label="Thermal --")
        self.thermal_label.set_xalign(0)
        box.pack_start(self.thermal_label, False, False, 0)

        self.vram_label = Gtk.Label(label="")
        self.vram_label.set_xalign(0)
        self.vram_label.get_style_context().add_class("dim")
        box.pack_start(self.vram_label, False, False, 0)

        self.history = []
        self.last = cpu_sample()
        self.window.show_all()
        GLib.timeout_add(1000, self._tick)
        self._tick()

    def _on_key(self, _widget, event):
        from gi.repository import Gdk
        if event.keyval in (Gdk.KEY_Escape, Gdk.KEY_BackSpace, Gdk.KEY_q):
            self.Gtk.main_quit()
            return True
        return False

    def _tick(self):
        total, idle = cpu_sample()
        d_total = max(total - self.last[0], 1)
        d_idle = idle - self.last[1]
        self.last = (total, idle)
        usage = 100.0 * (1.0 - d_idle / d_total)
        self.history.append(usage)
        del self.history[:-HISTORY]

        self.cpu_label.set_text("CPU %.0f%%   %.1f load" % (
            usage, os.getloadavg()[0]))

        info = nc.meminfo()
        total_kb = info.get("MemTotal", 1)
        available = info.get("MemAvailable", info.get("MemFree", 0))
        used_pct = 100.0 * (1.0 - available / total_kb)
        self.mem.set_value(used_pct)
        self.mem_label.set_text("Memory %.1f / %.1f GiB used (%.0f%%)" % (
            (total_kb - available) / 1048576.0, total_kb / 1048576.0, used_pct))

        temp = nc.cpu_temp()
        self.thermal_label.set_text(
            "Thermal %s" % ("%.0f C (hottest readable sensor)" % temp if temp else "not reported"))
        vram = vram_mb()
        self.vram_label.set_text(
            "Unified memory: %d MiB reserved for the GPU (vram.txt)" % vram if vram else "")
        self.graph.queue_draw()
        return True

    def _draw(self, widget, ctx):
        width = widget.get_allocated_width()
        height = widget.get_allocated_height()
        ctx.set_source_rgb(0.06, 0.07, 0.10)
        ctx.rectangle(0, 0, width, height)
        ctx.fill()
        ctx.set_source_rgb(0.17, 0.21, 0.28)
        for step in range(1, 4):
            y = height * step / 4.0
            ctx.move_to(0, y)
            ctx.line_to(width, y)
        ctx.stroke()

        if len(self.history) > 1:
            ctx.set_source_rgb(0.35, 0.66, 1.0)
            ctx.set_line_width(2.0)
            step = width / float(HISTORY - 1)
            for index, value in enumerate(self.history):
                x = index * step
                y = height - (value / 100.0) * height
                if index == 0:
                    ctx.move_to(x, y)
                else:
                    ctx.line_to(x, y)
            ctx.stroke()


def main():
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
    except (ImportError, ValueError):
        print("nocturne_sysmon: PyGObject/GTK3 is not available", file=sys.stderr)
        return 1
    Monitor()
    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
