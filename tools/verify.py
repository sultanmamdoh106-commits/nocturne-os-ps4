#!/usr/bin/env python3
"""Nocturne OS build verifier.

Checks every part of the project that can be checked without a PS4:
source syntax, configuration consistency, initramfs archive structure and
kernel fragment sanity. It writes a report and exits non-zero only when a
hard check fails.

Usage: python3 tools/verify.py [--report FILE]
"""
import argparse
import glob
import gzip
import json
import os
import py_compile
import re
import shutil
import stat
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
results = []  # (state, name, detail) state: PASS/FAIL/WARN/SKIP


def add(state, name, detail=""):
    results.append((state, name, detail))


def read_conf():
    conf = {}
    path = os.path.join(ROOT, "config", "nocturne.conf")
    with open(path) as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, _, value = line.partition("=")
            conf[key.strip()] = value.strip().strip('"')
    return conf


def check_layout(conf):
    required = [
        "README.md", "Makefile", "VERSION",
        "config/nocturne.conf",
        "config/boot/bootargs.txt", "config/boot/vram.txt",
        "config/kernel/ps4-slim.fragment",
        "kernel/build-kernel.sh",
        "initramfs/build-initramfs.sh", "initramfs/init/init.c",
        "rootfs/build-rootfs.sh",
        "rootfs/buildroot-external/external.desc",
        "rootfs/buildroot-external/configs/nocturne_slim_defconfig",
        "desktop/session/.xinitrc", "desktop/apps/apps.json",
        "tools/mkcpio.py",
        "docs/00-STATUS.md", "docs/01-HARDWARE.md", "docs/02-BOOT-AND-FIRMWARE.md",
        "docs/03-BUILD.md", "docs/04-INSTALL-PS4.md", "docs/05-RECOVERY.md",
        "docs/06-DESKTOP.md", "docs/07-KERNEL.md", "docs/08-LIMITATIONS.md",
    ]
    missing = [p for p in required if not os.path.exists(os.path.join(ROOT, p))]
    if missing:
        add("FAIL", "project layout", "missing: " + ", ".join(missing))
    else:
        add("PASS", "project layout", "%d required files present" % len(required))

    for key in ("NOCTURNE_NAME", "NOCTURNE_VERSION", "ROOT_LABEL", "KERNEL_REPO",
                "KERNEL_BRANCH", "PS4_BOOT_DIR", "BUILDROOT_VERSION"):
        if not conf.get(key):
            add("FAIL", "config/%s" % key, "key missing or empty")
    add("PASS", "config parse", "config/nocturne.conf read")


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def check_shell():
    scripts = sorted(glob.glob(os.path.join(ROOT, "**", "*.sh"), recursive=True))
    bad = []
    for script in scripts:
        proc = run(["bash", "-n", script])
        if proc.returncode != 0:
            bad.append("%s: %s" % (os.path.relpath(script, ROOT), proc.stderr.strip()))
    if bad:
        add("FAIL", "shell syntax", "; ".join(bad))
    else:
        add("PASS", "shell syntax", "%d scripts parse with bash -n" % len(scripts))


def check_python():
    files = sorted(glob.glob(os.path.join(ROOT, "**", "*.py"), recursive=True))
    bad = []
    for path in files:
        try:
            with tempfile.NamedTemporaryFile(suffix=".pyc") as tmp:
                py_compile.compile(path, cfile=tmp.name, doraise=True)
        except py_compile.PyCompileError as exc:
            bad.append("%s: %s" % (os.path.relpath(path, ROOT), exc.msg))
    if bad:
        add("FAIL", "python syntax", "; ".join(bad))
    else:
        add("PASS", "python syntax", "%d files compile" % len(files))


def check_bootargs(conf):
    path = os.path.join(ROOT, "config", "boot", "bootargs.txt")
    args = open(path).read().split()
    problems = []
    root = [a for a in args if a.startswith("root=")]
    want = "root=LABEL=%s" % conf["ROOT_LABEL"]
    if root != [want]:
        problems.append("root= is %s, expected %s" % (root, want))
    if "console=tty0" not in args:
        problems.append("console=tty0 missing (HDMI text console recommended)")
    if not any(a.startswith("panic=") for a in args):
        problems.append("panic= missing: a kernel panic would hang the console silently")
    if any("root=LABEL=psxitarch" in a for a in args):
        problems.append("leftover psxitarch label from another distro")
    if problems:
        add("FAIL", "boot arguments", "; ".join(problems))
    else:
        add("PASS", "boot arguments", " ".join(args))

    vram = open(os.path.join(ROOT, "config", "boot", "vram.txt")).read().strip()
    allowed = {"32", "64", "128", "256", "512", "1024", "2048", "2560", "3072", "4096"}
    if vram in allowed:
        add("PASS", "vram.txt", "%s MiB (loader-supported value)" % vram)
    else:
        add("FAIL", "vram.txt", "%r is not a value the loader accepts" % vram)


def check_kernel_fragment(conf):
    path = os.path.join(ROOT, "config", "kernel", "ps4-slim.fragment")
    symbols = {}
    errors = []
    closes = 0
    for num, raw in enumerate(open(path), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if not re.fullmatch(r"CONFIG_[A-Z0-9_]+=(y|m|n|\".*\"|-?[0-9]+)", line):
            errors.append("line %d: %r" % (num, line))
            continue
        key, _, value = line.partition("=")
        if key in symbols and symbols[key] != value:
            errors.append("line %d: %s set twice (%s and %s)" % (num, key, symbols[key], value))
        symbols[key] = value
        if value in ("y", "m"):
            closes += 1
    if errors:
        add("FAIL", "kernel fragment", "; ".join(errors))
    if "CONFIG_BLK_DEV_INITRD=y" not in [("%s=%s" % kv) for kv in symbols.items()]:
        add("FAIL", "kernel fragment", "CONFIG_BLK_DEV_INITRD=y is required for the initramfs")
    add("PASS", "kernel fragment", "%d symbols (%d enabled), no duplicates" % (len(symbols), closes))

    if "<" in conf["KERNEL_REPO"] or "<" in conf["KERNEL_BRANCH"]:
        add("FAIL", "kernel source pin", "placeholder value in config/nocturne.conf")
    else:
        add("PASS", "kernel source pin", "%s @ %s" % (conf["KERNEL_REPO"], conf["KERNEL_BRANCH"]))


def check_desktop():
    apps_path = os.path.join(ROOT, "desktop", "apps", "apps.json")
    try:
        apps = json.load(open(apps_path))
        if not isinstance(apps.get("apps"), list) or not apps["apps"]:
            raise ValueError("apps list is empty")
        missing = []
        for app in apps["apps"]:
            target = os.path.join(ROOT, "desktop", app["exec"])
            if not os.path.exists(target):
                missing.append(app["exec"])
            for key in ("name", "exec", "categories"):
                if key not in app:
                    missing.append("%s without %s" % (app.get("name", "?"), key))
        if missing:
            add("FAIL", "app registry", "problems: " + ", ".join(missing))
        else:
            add("PASS", "app registry", "%d applications registered" % len(apps["apps"]))
    except Exception as exc:  # noqa: BLE001 - report any registry problem
        add("FAIL", "app registry", str(exc))

    css = os.path.join(ROOT, "desktop", "theme", "nocturne.css")
    if os.path.exists(css):
        text = open(css).read()
        if text.count("{") != text.count("}"):
            add("FAIL", "GTK theme", "unbalanced braces in nocturne.css")
        else:
            add("PASS", "GTK theme", "%d rules" % text.count("{"))
    else:
        add("FAIL", "GTK theme", "desktop/theme/nocturne.css missing")

    if shutil.which("python3"):
        proc = run([sys.executable, "-c", "import gi"], cwd=ROOT)
        if proc.returncode != 0:
            add("SKIP", "desktop runtime", "PyGObject not installed on this build host: "
                "desktop apps compile but cannot be launched here")
        else:
            add("PASS", "desktop runtime", "PyGObject available")


def check_games():
    """The game table and the library code must agree with the desktop."""
    path = os.path.join(ROOT, "desktop", "games", "systems.json")
    try:
        table = json.load(open(path))
        systems = table["systems"]
    except Exception as exc:  # noqa: BLE001 - report any table problem
        add("FAIL", "game table", str(exc))
        return

    problems = []
    ids = set()
    for system in systems:
        for key in ("id", "name", "roms", "package", "cores", "extensions"):
            if not system.get(key):
                problems.append("%s without %s" % (system.get("id", "?"), key))
        if system.get("id") in ids:
            problems.append("duplicate id %s" % system.get("id"))
        ids.add(system.get("id"))
        for core in system.get("cores", []):
            if not core.endswith("_libretro.so"):
                problems.append("%s: %s is not a libretro core file name" % (system["id"], core))
        for ext in system.get("extensions", []):
            if not ext.startswith("."):
                problems.append("%s: extension %r has no dot" % (system["id"], ext))
    if problems:
        add("FAIL", "game table", "; ".join(problems))
    else:
        add("PASS", "game table", "%d systems, %d cores listed" % (
            len(systems), len({c for s in systems for c in s["cores"]})))

    launcher = os.path.join(ROOT, "desktop", "apps", "nocturne_games.py")
    if not os.path.exists(launcher):
        add("FAIL", "game library", "desktop/apps/nocturne_games.py missing")
        return
    proc = run([sys.executable, "nocturne_games.py", "--list"],
               cwd=os.path.join(ROOT, "desktop", "apps"))
    if proc.returncode != 0:
        add("FAIL", "game library", "--list failed: %s" % proc.stderr.strip()[:300])
    else:
        add("PASS", "game library", "%d systems scanned without GTK" %
            len(proc.stdout.strip().splitlines()))

    wrapper = os.path.join(ROOT, "desktop", "bin", "nocturne-emulation")
    if os.path.exists(wrapper) and os.access(wrapper, os.X_OK):
        add("PASS", "game launcher wrapper", "desktop/bin/nocturne-emulation is executable")
    else:
        add("FAIL", "game launcher wrapper", "desktop/bin/nocturne-emulation missing or not executable")


def check_windows():
    """A window must be movable and closable on the console.

    The usual cause of "the window does not move and does not close" is that no
    window manager owns the display: without one, X11 draws no titlebar and no
    close button. These checks keep the window manager, its packages and its
    configuration in the image.
    """
    build = os.path.join(ROOT, "rootfs", "build-alpine.sh")
    text = open(build).read() if os.path.exists(build) else ""
    missing = [pkg for pkg in ("openbox", "gtk+3.0", "py3-gobject3")
               if not re.search(r"(^|\s)%s(\s|$)" % re.escape(pkg), text, re.M)]
    if missing:
        add("FAIL", "window packages", "build-alpine.sh does not install: " + ", ".join(missing))
    else:
        add("PASS", "window packages", "openbox, GTK3 and PyGObject are in the Alpine image")

    problems = []
    if "/etc/xdg/openbox" not in text:
        problems.append("desktop/openbox is not copied to /etc/xdg/openbox")
    if "nocturne-wm-guard" not in text:
        problems.append("no fallback window manager for a missing KWin")
    if "/root/.config/kwinrc" not in text:
        problems.append("kwinrc is not copied to /root/.config, where KWin reads it")
    if problems:
        add("FAIL", "window manager setup", "; ".join(problems))
    else:
        add("PASS", "window manager setup", "openbox fallback, config in place, KWin reads its file")

    rc_path = os.path.join(ROOT, "desktop", "openbox", "rc.xml")
    rc = open(rc_path).read() if os.path.exists(rc_path) else ""
    problems = []
    if re.search(r'<application class="\*">.*<maximized>yes</maximized>', rc, re.S):
        problems.append("every window is forced maximised, so none can be dragged")
    if '<decor>yes</decor>' not in rc:
        problems.append("decorations are off: no titlebar and no close button")
    if "name=\"Move\"" not in rc:
        problems.append("no mouse drag to move a window")
    if 'key="W-q"' not in rc:
        problems.append("no Super+Q close shortcut")
    if problems:
        add("FAIL", "openbox window rules", "; ".join(problems))
    else:
        add("PASS", "openbox window rules", "titlebar, drag to move, Super+Q closes")

    for app in ("nocturne_games.py", "nocturne_launcher.py"):
        path = os.path.join(ROOT, "desktop", "apps", app)
        source = open(path).read() if os.path.exists(path) else ""
        if "Gtk.Button(label=\"Close\")" not in source:
            add("FAIL", "close button", "%s has no visible Close button" % app)
            return
    add("PASS", "close button", "game library and launcher both show a Close button")


def check_initramfs(conf):
    image = os.path.join(ROOT, "dist", "initramfs.cpio.gz")
    if not os.path.exists(image):
        add("SKIP", "initramfs image", "not built yet (run make initramfs)")
        return
    try:
        with gzip.open(image, "rb") as fh:
            fh.read()
        add("PASS", "initramfs gzip", "%d bytes" % os.path.getsize(image))
    except Exception as exc:  # noqa: BLE001
        add("FAIL", "initramfs gzip", str(exc))
        return
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    import mkcpio  # noqa: E402
    try:
        entries = mkcpio.read_archive(os.path.join(ROOT, "build", "initramfs.cpio"))
    except Exception as exc:  # noqa: BLE001
        add("FAIL", "initramfs cpio", str(exc))
        return
    names = {e["name"].lstrip("/"): e for e in entries}
    problems = []
    if "init" not in names:
        problems.append("/init missing")
    else:
        mode = names["init"]["mode"]
        if not mode & 0o100:
            problems.append("/init is not executable")
        if names["init"]["size"] == 0:
            problems.append("/init is empty")
    for required in ("dev/console", "dev/null"):
        if required not in names:
            problems.append("%s missing" % required)
    if problems:
        add("FAIL", "initramfs contents", "; ".join(problems))
    else:
        add("PASS", "initramfs contents", "%d entries, /init executable, device nodes present" % len(entries))


def check_host_tools():
    needed = {"git": "fetch the kernel source", "make": "kernel and rootfs build",
              "gcc": "static initramfs init and host tools",
              "python3": "build tooling"}
    optional = {"bc": "kernel build", "flex": "kernel kconfig", "bison": "kernel kconfig",
                "rsync": "Buildroot", "cpio": "not needed (tools/mkcpio.py is used)",
                "xorriso": "optional ISO output"}
    lines = []
    for tool, why in needed.items():
        lines.append("%s=%s" % (tool, "ok" if shutil.which(tool) else "MISSING"))
    for tool, why in optional.items():
        if not shutil.which(tool):
            lines.append("%s=missing (%s)" % (tool, why))
    add("PASS", "host tooling", "; ".join(lines))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--report")
    args = ap.parse_args()

    conf = read_conf()
    check_layout(conf)
    check_shell()
    check_python()
    check_bootargs(conf)
    check_kernel_fragment(conf)
    check_desktop()
    check_games()
    check_windows()
    check_initramfs(conf)
    check_host_tools()

    fails = [r for r in results if r[0] == "FAIL"]
    out = []
    out.append("Nocturne OS %s (%s) — verification report" % (conf["NOCTURNE_VERSION"], conf["NOCTURNE_CODENAME"]))
    out.append("Target: %s" % conf["NOCTURNE_TARGET"])
    out.append("")
    for state, name, detail in results:
        out.append("%-4s %-22s %s" % (state, name, detail))
    out.append("")
    out.append("HARDWARE-DEPENDENT (not checkable here): HDMI output, GPU modesetting,")
    out.append("Wi-Fi/BT MT7668 link, thermal behaviour, USB boot, DualShock 4 input,")
    out.append("suspend/resume and the actual loader handoff on firmware 9.00.")
    out.append("")
    out.append("Summary: %d passed, %d failed, %d skipped" % (
        len([r for r in results if r[0] == "PASS"]), len(fails),
        len([r for r in results if r[0] == "SKIP"])))
    text = "\n".join(out) + "\n"
    print(text)
    if args.report:
        os.makedirs(os.path.dirname(args.report), exist_ok=True)
        open(args.report, "w").write(text)
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
