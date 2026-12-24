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
| Registry | `apps/apps.json` | the one list the panel and the launcher both read |
| Theme | `theme/nocturne.css` | dark and light palettes, 15 pt base font, 10-foot contrast |
| Window manager | `openbox/rc.xml`, `openbox/menu.xml` | 2 desktops, `Super` menu, maximised windows, 64 px bottom margin for the panel |

Applications from the root filesystem: pcmanfm (files), xterm (terminal),
nano (editor), mpv (media, `--hwdec=auto`), NetSurf (browser), RetroArch
(emulation).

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
