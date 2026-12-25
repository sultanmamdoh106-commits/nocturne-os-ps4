# Desktop

## Shape of the session

```
/sbin/init (sysvinit, Buildroot)
  └── /etc/init.d/S90nocturne        starts X as user nocturne on tty1
        └── startx /opt/nocturne/xinitrc
              ├── xset, xrandr         no blanking, native HDMI mode
              ├── openbox              window manager, TV-sized decorations
              └── nocturne_panel.py    taskbar; when it exits, the session ends
```

`/opt/nocturne/bin/` holds small wrappers; `/opt/nocturne/apps/` holds the
Python code; `/etc/gtk-3.0/nocturne.css` is the theme, copied to the user's
`gtk.css` so every GTK application inherits it.

## Components

| Piece | File | What it does |
|---|---|---|
| Panel | `apps/nocturne_panel.py` | bottom bar 64 px: launcher, app shortcuts, network, temperature, volume, clock, session menu |
| Launcher | `apps/nocturne_launcher.py` | full-screen app grid, arrow keys / Tab / Enter / Esc |
| Settings | `apps/nocturne_settings.py` | Display (`xrandr`), Audio (`amixer`, `aplay`), Network (`nmcli`, `/sys/class/net`), About |
| System monitor | `apps/nocturne_sysmon.py` | CPU load graph, memory, thermal sensors, VRAM carve-out |
| Shared helpers | `apps/nocturne_common.py` | theme loading, `/proc` and `/sys` reads, command runner |
| Games | `apps/nocturne_games.py`, `games/systems.json` | game library: systems, installed cores, ROM scan, start a game |
| Registry | `apps/apps.json` | the one list the panel and the launcher both read |
| Theme | `theme/nocturne.css` | dark and light palettes, 15 pt base font, 10-foot contrast |
| Window manager | `openbox/rc.xml`, `openbox/menu.xml` | 2 desktops, `Super` menu, drag the titlebar to move, titlebar buttons or `Super+Q` to close, 64 px bottom margin for the panel |

Applications from the root filesystem: pcmanfm (files), xterm (terminal),
nano (editor), mpv (media, `--hwdec=auto`), NetSurf (browser), RetroArch
(emulation).

## Games

The tile **Games and Emulation** opens the Nocturne game library
(`nocturne-emulation`). It is a front end for RetroArch, not a second emulator.

* Left column: one row per system, with the number of games found. A system
  whose emulator core is not installed shows "core not installed" and the
  package name to add.
* Right column: the games of the chosen system. **Enter** starts the game with
  RetroArch fullscreen. When the game exits, the library comes back.
* **F5** scans the folders again, **Tab** changes column, **Esc** closes.
  There is no arrow-key requirement: `n` and `p` also move the selection.

ROM folders, one per system, from the table in `desktop/games/systems.json`:

```
/opt/nocturne/roms/nes/            *.nes .fds .unf .unif
/opt/nocturne/roms/snes/           *.sfc .smc .fig .swc
/opt/nocturne/roms/gb/             *.gb .gbc
/opt/nocturne/roms/gba/            *.gba
/opt/nocturne/roms/n64/            *.z64 .n64 .v64
/opt/nocturne/roms/nds/            *.nds
/opt/nocturne/roms/ps1/            *.cue .chd .pbp .m3u .iso
/opt/nocturne/roms/atari2600/      *.a26
/opt/nocturne/roms/atari7800/      *.a78
/opt/nocturne/roms/lynx/           *.lnx
/opt/nocturne/roms/ngp/            *.ngp .ngc
/opt/nocturne/roms/wonderswan/     *.ws .wsc
/opt/nocturne/roms/virtualboy/     *.vb
/opt/nocturne/roms/vectrex/        *.vec
```

## Moving and closing a window

Every window needs a window manager to have a titlebar, to move and to close.
On the Alpine image KWin does that job. If KWin does not start, the session runs
`nocturne-wm-guard`: after 30 seconds with no KWin it starts **openbox** with
the configuration in `/etc/xdg/openbox/rc.xml`. The window then has a titlebar
with minimize, maximize and close on the right.

* Move a window: drag its titlebar, or hold **Alt** and drag anywhere in it.
* Close a window: click **X** on its titlebar, or press **Alt+F4** / **Super+Q**
  (Super is the Windows key).
* The game library and the launcher are full-screen on purpose and have no
titlebar; both now show a **Close** button, and **Esc** or **Backspace** also
closes them.

If the mouse pointer moves but windows still do not move or close, run
`pgrep -l kwin_x11 openbox` in a terminal. No line means no window manager is
running; `nocturne-wm-guard` then starts openbox within 30 seconds.

A USB drive also works: mount it and keep a `roms` folder on it with the same
system folders. Every drive under `/media`, `/run/media` and `/mnt` is checked.
Saves and save states go to `/opt/nocturne/saves`, screenshots to
`/opt/nocturne/screenshots`, BIOS files to `/opt/nocturne/bios`.

Installed cores (Alpine v3.21 community): NES (nestopia, fceumm, quicknes),
SNES (beetle-bsnes), GB/GBC (gambatte, sameboy), GBA (mgba, vba-next), NDS
(melonds, desmume), N64 (mupen64plus), PS1 (beetle-psx, beetle-psx-hw), Atari
2600, Atari 7800, Lynx, Neo Geo Pocket, WonderSwan, Virtual Boy, Vectrex.

**Mega Drive, Master System, Game Gear, arcade and Saturn are not in Alpine
v3.21.** The library lists them as missing. Adding a core from Alpine `edge`
on a v3.21 system can break it; that is why none is bundled.

Text check without a desktop, useful over ssh:

```
nocturne-emulation --list          # per system: chosen core and game count
```

RetroArch reads a DualShock 4 directly, and the gamepad profiles from
`retroarch-joypad-autoconfig` are installed, so the RetroArch menu itself needs
no mouse or keyboard.

## Television rules used in the design

* Base font 15 pt, panel 64 px, tiles at least 220 px wide: readable at 3 m.
* No animation, no transparency, no small hit targets.
* Everything usable with arrow keys and Enter, so a keyboard-less setup works.
* Dark palette by default: a bright white screen on a TV is uncomfortable in a
  dark room. The `.light` class in the CSS switches surfaces for daylight use.

## Controller support — honest state

* The kernel enables `CONFIG_HID_SONY`, so a DualShock 4 appears as an HID
  gamepad and as a joystick event device.
* **The desktop itself does not map the controller to pointer or focus moves.**
  That needs a mapping layer (for example `antimicrox`), which is not in the
  root filesystem of this delivery.
* RetroArch reads the controller directly and works without any mapping layer.
  Controller pairing over Bluetooth, including the known pairing quirk on Linux,
  is documented in the community guides and must be verified on your console.

## Changing the desktop

* Add an application: add an entry to `apps.json` and a wrapper in `desktop/bin`.
  `make validate` fails if the wrapper is missing.
* Change colours: edit `desktop/theme/nocturne.css`. Unbalanced braces are
  caught by `make validate`.
* Change the session: `desktop/session/.xinitrc` is installed as
  `/opt/nocturne/xinitrc`.

## Not verified

The desktop code compiles and its data files parse. It has never been drawn on
a PS4 GPU. Font metrics, HDMI overscan and driver-specific rendering are
unknown until the first real boot.
