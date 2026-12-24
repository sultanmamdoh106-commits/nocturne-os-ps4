#!/usr/bin/env python3
"""Shared helpers for the Nocturne OS desktop applications.

Everything here is read-only host inspection plus theme loading. GTK is
imported lazily so that the helper functions can be tested on a build host
without X11 or PyGObject.
"""
import os
import subprocess

THEME = "/etc/gtk-3.0/nocturne.css"
VERSION_FILE = "/etc/os-release"


def read(path, default=""):
    try:
        with open(path) as fh:
            return fh.read().strip()
    except OSError:
        return default


def run(args, timeout=4):
    """Run a command and return (ok, output). Never raises."""
    try:
        proc = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return proc.returncode == 0, (proc.stdout or proc.stderr).strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return False, str(exc)


def os_release():
    info = {}
    for line in read(VERSION_FILE).splitlines():
        if "=" in line:
            key, _, value = line.partition("=")
            info[key.strip()] = value.strip().strip('"')
    return info


def cpu_temp():
    """CPU temperature in degrees Celsius, or None.

    The PS4 exposes its sensors through the platform driver in the patched
    kernel tree. Zone order differs between southbridges, so the hottest
    readable zone is reported and labelled as an approximation.
    """
    values = []
    base = "/sys/class/thermal"
    try:
        zones = [z for z in os.listdir(base) if z.startswith("thermal_zone")]
    except OSError:
        return None
    for zone in zones:
        try:
            with open(os.path.join(base, zone, "temp")) as fh:
                milli = int(fh.read().strip())
        except (OSError, ValueError):
            continue
        if milli > 0:
            values.append(milli / 1000.0)
    return max(values) if values else None


def meminfo():
    info = {}
    for line in read("/proc/meminfo").splitlines():
        key, _, rest = line.partition(":")
        parts = rest.split()
        if parts:
            try:
                info[key] = int(parts[0])  # KiB
            except ValueError:
                continue
    return info


def net_state():
    """(interface, up, address) for the default IPv4 interface."""
    ok, out = run(["ip", "-4", "route", "get", "1.1.1.1"])
    iface = ""
    if ok:
        parts = out.split()
        if "dev" in parts:
            iface = parts[parts.index("dev") + 1]
    if not iface:
        for name in sorted(os.listdir("/sys/class/net")):
            if name != "lo":
                iface = name
                break
    if not iface:
        return "", False, ""
    carrier = read("/sys/class/net/%s/operstate" % iface) == "up"
    address = ""
    ok, out = run(["ip", "-4", "-o", "addr", "show", "dev", iface])
    if ok and "inet " in out:
        address = out.split("inet ")[1].split()[0]
    return iface, carrier, address


def load_theme():
    """Apply the Nocturne CSS to the default screen. Returns True on success."""
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gdk, Gtk
    except (ImportError, ValueError):
        return False
    if not os.path.exists(THEME):
        return False
    provider = Gtk.CssProvider()
    try:
        provider.load_from_path(THEME)
    except Exception:  # noqa: BLE001 - a broken theme must not stop the session
        return False
    Gtk.StyleContext.add_provider_for_screen(
        Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
    )
    return True


def launch(executable):
    """Start a desktop application without blocking the caller."""
    try:
        subprocess.Popen([executable], start_new_session=True)
        return True
    except OSError:
        return False
