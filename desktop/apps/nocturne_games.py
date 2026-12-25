#!/usr/bin/env python3
"""Nocturne Games — the game library of Nocturne OS.

Two parts:

  * a library screen: one column of systems, one list of games. ROM files are
    read from the ROM root (/opt/nocturne/roms by default, one folder per
    system) and from any mounted drive that has a `roms` folder.
  * a launcher: it starts RetroArch with the first installed libretro core of
    that system and the chosen game.

The screen works with a mouse, a keyboard and a television: big rows, no
animation. Keys: Tab moves between the two columns, Up/Down (or n/p) moves the
selection, Enter starts a game, F5 rescans the folders, Esc closes the screen.

Nothing here downloads files. A system whose core is not installed is shown as
"not installed" with the package name to add, so a launch never fails silently.
"""
import json
import os
import shlex
import subprocess
import sys

import nocturne_common as nc

HERE = os.path.dirname(os.path.abspath(__file__))
TABLE_CANDIDATES = (
    "/opt/nocturne/games/systems.json",
    os.path.join(HERE, "..", "games", "systems.json"),
)
RA_CONFIG = "/etc/nocturne/retroarch.cfg"
ROM_FOLDER = "roms"

# Where a plugged drive can appear with automount helpers.
MOUNT_ROOTS = ("/media", "/run/media", "/mnt")


def load_table():
    """Return the game table as a dict. Raises on purpose: a broken table is a bug."""
    for path in TABLE_CANDIDATES:
        if os.path.exists(path):
            with open(path) as fh:
                return json.load(fh)
    raise OSError("no systems.json found in %s" % (TABLE_CANDIDATES,))


def installed_cores(table):
    """Set of core file names that exist in the core directory."""
    core_dir = table.get("core_dir", "/usr/lib/libretro")
    try:
        return set(os.listdir(core_dir))
    except OSError:
        return set()


def pick_core(system, cores_installed):
    """First preferred core of a system that is installed, or None."""
    for name in system.get("cores", []):
        if name in cores_installed:
            return name
    return None


def rom_roots(table):
    """Every folder that can hold the per-system ROM folders."""
    roots = []
    env = os.environ.get("NOCTURNE_ROMS")
    if env:
        roots.append(env)
    roots.append(table.get("rom_root", "/opt/nocturne/roms"))
    for base in MOUNT_ROOTS:
        try:
            entries = sorted(os.listdir(base))
        except OSError:
            continue
        for entry in entries:
            for candidate in (os.path.join(base, entry), os.path.join(base, entry, entry)):
                if os.path.isdir(os.path.join(candidate, ROM_FOLDER)):
                    roots.append(os.path.join(candidate, ROM_FOLDER))
    seen = []
    for root in roots:
        real = os.path.realpath(root)
        if real not in seen and os.path.isdir(root):
            seen.append(real)
    return seen


def scan_games(table):
    """{system_id: [(title, path), ...]} for every ROM found on every root."""
    found = {s["id"]: [] for s in table.get("systems", [])}
    for system in table.get("systems", []):
        wanted = tuple(ext.lower() for ext in system.get("extensions", []))
        for root in rom_roots(table):
            folder = os.path.join(root, system.get("roms", system["id"]))
            try:
                names = sorted(os.listdir(folder))
            except OSError:
                continue
            for name in names:
                path = os.path.join(folder, name)
                if not os.path.isfile(path):
                    continue
                if wanted and not name.lower().endswith(wanted):
                    continue
                title = os.path.splitext(name)[0].replace("_", " ")
                found[system["id"]].append((title, path))
    for system_id in found:
        found[system_id].sort(key=lambda item: item[0].lower())
    return found


def system_for_path(table, path):
    """The system a ROM file belongs to, from its extension, or None."""
    ext = os.path.splitext(path)[1].lower()
    for system in table.get("systems", []):
        if ext in [e.lower() for e in system.get("extensions", [])]:
            return system
    return None


def retroarch_command(core, rom):
    """The command line that starts one game."""
    cmd = ["retroarch", "-f", "-L", os.path.join("/usr/lib/libretro", core), rom]
    if os.path.exists(RA_CONFIG):
        cmd[1:1] = ["--config", RA_CONFIG]
    return cmd


class Games:
    """The library screen. GTK is imported here so the helpers above stay testable."""

    def __init__(self):
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
        self.Gtk = Gtk

        self.table = load_table()
        self.cores = installed_cores(self.table)
        self.games = scan_games(self.table)
        self.current = None

        nc.load_theme()
        self.window = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
        self.window.set_title("Nocturne Games")
        self.window.set_decorated(False)
        self.window.fullscreen()
        self.window.connect("key-press-event", self._on_key)
        self.window.connect("destroy", Gtk.main_quit)

        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        outer.set_border_width(36)
        self.window.add(outer)

        title = Gtk.Label(label="Games")
        title.set_xalign(0)
        title.get_style_context().add_class("h1")
        outer.pack_start(title, False, False, 0)

        body = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=18)
        outer.pack_start(body, True, True, 0)

        self.sidebar = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        self.sidebar.get_style_context().add_class("sidebar")
        self.sidebar.set_size_request(340, -1)
        side_scroll = Gtk.ScrolledWindow()
        side_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        side_scroll.add(self.sidebar)
        body.pack_start(side_scroll, False, False, 0)

        right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        self.heading = Gtk.Label(label="")
        self.heading.set_xalign(0)
        self.heading.get_style_context().add_class("value")
        right.pack_start(self.heading, False, False, 0)

        self.listbox = Gtk.ListBox()
        self.listbox.set_activate_on_single_click(False)
        self.listbox.connect("row-activated", self._on_row)
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.add(self.listbox)
        right.pack_start(scroll, True, True, 0)

        self.status = Gtk.Label(label="")
        self.status.set_xalign(0)
        self.status.set_line_wrap(True)
        self.status.get_style_context().add_class("dim")
        right.pack_start(self.status, False, False, 0)
        body.pack_start(right, True, True, 0)

        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        hint = Gtk.Label(
            label="Enter starts a game. Tab changes column. F5 scans again. "
                  "Esc or Backspace closes."
        )
        hint.set_xalign(0)
        hint.get_style_context().add_class("dim")
        footer.pack_start(hint, True, True, 0)
        close = Gtk.Button(label="Close")
        close.connect("clicked", lambda *_: Gtk.main_quit())
        footer.pack_start(close, False, False, 0)
        outer.pack_start(footer, False, False, 0)

        self._fill_sidebar()
        self.window.show_all()

    # ----- data -----------------------------------------------------------

    def _rescan(self):
        self.cores = installed_cores(self.table)
        self.games = scan_games(self.table)
        for child in self.sidebar.get_children():
            self.sidebar.remove(child)
        self._fill_sidebar()

    def _systems(self):
        """Systems in table order; ones with games first, then the rest."""
        systems = self.table.get("systems", [])
        with_games = [s for s in systems if self.games.get(s["id"])]
        without = [s for s in systems if not self.games.get(s["id"])]
        return with_games + without

    def _fill_sidebar(self):
        Gtk = self.Gtk
        group = None
        first = None
        for system in self._systems():
            has_games = bool(self.games.get(system["id"]))
            if not has_games and group is None:
                group = Gtk.RadioButton.new_with_label_from_widget(None, "No games found")
                group.set_sensitive(False)
                group.get_style_context().add_class("dim")
                self.sidebar.pack_start(group, False, False, 6)
            core = pick_core(system, self.cores)
            count = len(self.games.get(system["id"], []))
            if count:
                label = "%s  (%d)" % (system["name"], count)
            elif core is None:
                label = "%s  — core not installed" % system["name"]
            else:
                label = "%s  — no games" % system["name"]
            if group is None:
                button = Gtk.RadioButton.new_with_label_from_widget(None, label)
                group = button
            else:
                button = Gtk.RadioButton.new_with_label_from_widget(group, label)
            button.set_xalign(0)
            button.set_sensitive(bool(count) and core is not None)
            button.connect("toggled", self._on_system, system)
            self.sidebar.pack_start(button, False, False, 0)
            if first is None and button.get_sensitive():
                first = button
        self.sidebar.show_all()
        if first is not None:
            first.set_active(True)
        else:
            self.heading.set_text("Game library")
            self._show_hint()

    def _show_hint(self):
        root = self.table.get("rom_root", "/opt/nocturne/roms")
        self.status.set_text(
            "No ROM files found. Copy your game files to %s/<system>/ on the "
            "console or on a USB drive that has a roms folder, then press F5. "
            "For example: %s/nes/game.nes" % (root, root)
        )

    def _clear_list(self):
        for row in self.listbox.get_children():
            self.listbox.remove(row)

    def _on_system(self, button, system):
        if not button.get_active():
            return
        self.current = system
        self.heading.set_text(system["name"])
        self._clear_list()
        core = pick_core(system, self.cores)
        games = self.games.get(system["id"], [])
        if core is None:
            package = system.get("package", "the libretro core")
            self.status.set_text(
                "This system has no emulator on the console yet. Add it with: "
                "apk add %s" % package
            )
            return
        if not games:
            self.status.set_text("Put games in %s/%s/ and press F5."
                                 % (self.table.get("rom_root"), system.get("roms")))
            return
        for title, path in games:
            row = self.Gtk.ListBoxRow()
            label = self.Gtk.Label(label=title)
            label.set_xalign(0)
            label.set_ellipsize(3)  # Pango.EllipsizeMode.END
            row.add(label)
            row.game = (title, path)
            self.listbox.add(row)
        self.listbox.show_all()
        self.listbox.select_row(self.listbox.get_row_at_index(0))
        self.status.set_text("%d game(s) in %s/%s/ — core %s"
                             % (len(games), self.table.get("rom_root"),
                                system.get("roms"), core))

    # ----- actions --------------------------------------------------------

    def _on_row(self, _box, row):
        if row is not None:
            self._start(row.game[1])

    def _start(self, rom):
        if self.current is None:
            return
        core = pick_core(self.current, self.cores)
        if core is None:
            return
        self.window.iconify()
        try:
            subprocess.run(retroarch_command(core, rom), check=False)
        except OSError as exc:
            self.window.deiconify()
            self.status.set_text("Could not start RetroArch: %s" % exc)
            return
        self.window.deiconify()
        self._rescan()

    def _on_key(self, _widget, event):
        from gi.repository import Gdk
        key = event.keyval
        if key in (Gdk.KEY_Escape, Gdk.KEY_BackSpace):
            self.Gtk.main_quit()
            return True
        if key == Gdk.KEY_F5:
            self._rescan()
            return True
        if key in (Gdk.KEY_Tab, Gdk.KEY_ISO_Left_Tab):
            target = self.sidebar if key == Gdk.KEY_Tab else self.listbox
            if key == Gdk.KEY_Tab and self.sidebar.get_children():
                self.sidebar.get_children()[0].grab_focus()
            else:
                row = self.listbox.get_row_at_index(0)
                if row is not None:
                    self.listbox.select_row(row)
                    row.grab_focus()
            return True
        if key in (Gdk.KEY_n, Gdk.KEY_p):
            self._step(1 if key == Gdk.KEY_n else -1)
            return True
        return False

    def _step(self, direction):
        row = self.listbox.get_selected_row()
        rows = self.listbox.get_children()
        if not rows:
            return
        index = rows.index(row) if row in rows else 0
        self.listbox.select_row(rows[(index + direction) % len(rows)])


def main(argv):
    table = load_table()
    if "--list" in argv:
        # Text mode: useful over ssh and for checks.
        cores = installed_cores(table)
        games = scan_games(table)
        for system in table.get("systems", []):
            core = pick_core(system, cores) or "-"
            print("%-14s %-24s core=%-32s games=%d"
                  % (system["id"], system["name"], core, len(games[system["id"]])))
        return 0
    if "--play" in argv:
        path = argv[argv.index("--play") + 1]
        system = system_for_path(table, path)
        if system is None:
            print("nocturne_games: %s is not a ROM type in the table" % path, file=sys.stderr)
            return 2
        core = pick_core(system, installed_cores(table))
        if core is None:
            print("nocturne_games: no core installed for %s (try: apk add %s)"
                  % (system["name"], system.get("package")), file=sys.stderr)
            return 1
        return subprocess.run(retroarch_command(core, path), check=False).returncode
    if "--core-for" in argv:
        wanted = argv[argv.index("--core-for") + 1]
        for system in table.get("systems", []):
            if system["id"] == wanted:
                core = pick_core(system, installed_cores(table))
                print(core or "")
                return 0 if core else 1
        return 2

    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
    except (ImportError, ValueError):
        print("nocturne_games: PyGObject/GTK3 is not available", file=sys.stderr)
        return 1
    Games()
    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
