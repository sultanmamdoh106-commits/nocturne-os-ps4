#!/usr/bin/env bash
# Build a Nocturne OS root filesystem from prebuilt Alpine Linux packages.
#
# Why this exists: rootfs/build-rootfs.sh compiles the whole system with
# Buildroot (gcc, mesa, LLVM) and takes hours. The PS4 is x86_64, and Alpine
# publishes ready x86_64 packages, so this path finishes in minutes.
#
# Needs root: it installs packages in a chroot. Run it in GitHub Actions.
#
# Result (dist/alpine/):
#   rootfs.ext4.gz   ext4 image, label nocturne-root, 8192 MiB uncompressed
#   SHA256SUMS       hashes of the files above
#   build.log        full log
#   missing-packages.txt  packages this Alpine release does not offer (if any)
#
# What the image keeps: the programming tools (gcc, g++, make, binutils, git,
# python3, mc, vim, nano), Xorg with the amdgpu driver, mesa, and XFCE.
set -euo pipefail

ALPINE_VER="${ALPINE_VER:-3.21.8}"
ALPINE_BRANCH="${ALPINE_BRANCH:-v3.21}"
IMAGE_SIZE="${IMAGE_SIZE:-8192M}"
ROOT_PASSWORD="${ROOT_PASSWORD:-nocturne}"

HERE="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$(cd "$HERE/.." && pwd)"
OUT="$PROJECT/dist/alpine"
R="$OUT/root"
LOG="$OUT/build.log"
MIRROR="https://dl-cdn.alpinelinux.org/alpine/$ALPINE_BRANCH"

SUDO=""
[ "$(id -u)" -ne 0 ] && SUDO="sudo"

PACKAGES=(
    alpine-base bash bash-completion coreutils util-linux
    e2fsprogs e2fsprogs-extra dosfstools exfatprogs ntfs-3g
    busybox-static
    gcc g++ make binutils musl-dev linux-headers git python3 py3-pip
    nano vim mc htop file tar xz curl wget unzip less rsync jq dialog
    pciutils usbutils kmod procps
    tzdata ca-certificates
    chrony musl-locales
    font-noto noto-fonts
    mesa-dri-gallium mesa-egl mesa-gl mesa-utils
    xorg-server xf86-input-evdev xf86-input-libinput xinit xrandr xprop
    # openbox is the fallback window manager: if KWin is not running, windows
    # still get a titlebar, so they can be moved and closed.
    openbox gtk+3.0 py3-gobject3 adwaita-icon-theme
    eudev eudev-openrc udev-init-scripts udev-init-scripts-openrc hwids
    firefox
    plasma-desktop plasma-workspace plasma-workspace-x11 sddm
    konsole dolphin kate
    plasma-nm plasma-pa kscreen powerdevil
    kwin kdecoration breeze breeze-icons papirus-icon-theme kvantum breeze-gtk
    elogind polkit-elogind dbus dbus-x11 udisks2 gvfs
    font-dejavu
    alsa-utils
    networkmanager dbus wpa_supplicant dhcpcd
    iwd iw wireless-tools xdotool wmctrl
    linux-firmware-mediatek linux-firmware-mwifiex
    qt6-qttools openrc
    wine
    # Games: RetroArch plus every emulator core Alpine v3.21 packages.
    # The library screen (desktop/apps/nocturne_games.py) uses whatever is here.
    retroarch retroarch-joypad-autoconfig libretro-core-info
    libretro-nestopia libretro-fceumm libretro-quicknes
    libretro-beetle-bsnes libretro-gambatte libretro-sameboy
    libretro-mgba libretro-vba-next libretro-melonds libretro-desmume
    libretro-mupen64plus libretro-beetle-psx libretro-beetle-psx-hw
    libretro-stella2014 libretro-prosystem libretro-beetle-lynx
    libretro-beetle-ngp libretro-beetle-wswan libretro-beetle-vb libretro-vecx
)

say() { echo "== $*" | tee -a "$LOG"; }

mkdir -p "$OUT" "$R"
: > "$LOG"
say "Alpine root filesystem for Nocturne OS"
say "Alpine $ALPINE_VER, image $IMAGE_SIZE, output $OUT"

if [ ! -f "$OUT/minirootfs.tar.gz" ]; then
    say "downloading alpine-minirootfs-$ALPINE_VER-x86_64"
    curl -fsSL -o "$OUT/minirootfs.tar.gz" \
        "$MIRROR/releases/x86_64/alpine-minirootfs-$ALPINE_VER-x86_64.tar.gz"
fi

say "unpacking the base system"
$SUDO rm -rf "$R"
$SUDO mkdir -p "$R"
$SUDO tar -xzf "$OUT/minirootfs.tar.gz" -C "$R" 2>>"$LOG"

printf '%s\n' "$MIRROR/main" "$MIRROR/community" | $SUDO tee "$R/etc/apk/repositories" >/dev/null
$SUDO cp /etc/resolv.conf "$R/etc/resolv.conf"

say "entering the chroot"
cleanup() {
    $SUDO umount "$R/dev" 2>/dev/null || true
    $SUDO umount "$R/proc" 2>/dev/null || true
    $SUDO umount "$R/sys" 2>/dev/null || true
}
trap cleanup EXIT
$SUDO mount --bind /dev "$R/dev"
$SUDO mount -t proc proc "$R/proc"
$SUDO mount -t sysfs sys "$R/sys"

say "apk update"
$SUDO chroot "$R" /sbin/apk update 2>&1 | tee -a "$LOG"

say "apk add (one transaction, fast)"
if ! $SUDO chroot "$R" /sbin/apk add --no-progress "${PACKAGES[@]}" 2>&1 | tee -a "$LOG"; then
    say "the transaction failed; installing one package at a time and skipping the ones this release does not have"
    : > "$OUT/missing-packages.txt"
    for pkg in "${PACKAGES[@]}"; do
        if ! $SUDO chroot "$R" /sbin/apk add --no-progress "$pkg" >>"$LOG" 2>&1; then
            echo "$pkg" >> "$OUT/missing-packages.txt"
        fi
    done
    say "packages not installed: $(wc -l < "$OUT/missing-packages.txt") (see missing-packages.txt)"
fi

say "configuring the image"
$SUDO tee "$R/etc/hostname" >/dev/null <<<"nocturne"
# Wine asks the resolver for its own host name at startup. Without this line it
# prints "err:winediag:getaddrinfo Failed to resolve your host name IP" and can
# stall. Keep the host name resolvable offline.
$SUDO tee "$R/etc/hosts" >/dev/null <<'EOF'
127.0.0.1 localhost localhost.localdomain nocturne
::1 localhost nocturne
EOF
# Saudi time zone (UTC+3), 24h system clock; desktop shows 12h.
$SUDO mkdir -p "$R/etc"
$SUDO ln -sf /usr/share/zoneinfo/Asia/Riyadh "$R/etc/localtime"
echo "Asia/Riyadh" | $SUDO tee "$R/etc/timezone" >/dev/null
# Performance tuning for PS4 (shared memory).
$SUDO mkdir -p "$R/etc/sysctl.d"
$SUDO tee "$R/etc/sysctl.d/99-nocturne.conf" >/dev/null <<'EOF'
vm.swappiness=10
vm.vfs_cache_pressure=50
EOF
$SUDO tee "$R/etc/network/interfaces" >/dev/null <<'EOF'
auto lo
iface lo inet loopback

# NetworkManager handles the PS4 Ethernet/Wi-Fi interfaces.
EOF
$SUDO mkdir -p "$R/etc/X11/xorg.conf.d"
$SUDO tee "$R/etc/X11/xorg.conf.d/10-input.conf" >/dev/null <<'EOF'
Section "InputClass"
    Identifier "libinput pointer"
    MatchIsPointer "on"
    Driver "libinput"
EndSection

Section "InputClass"
    Identifier "libinput keyboard"
    MatchIsKeyboard "on"
    Driver "libinput"
EndSection
EOF
$SUDO tee "$R/etc/X11/xorg.conf.d/20-graphics.conf" >/dev/null <<'EOF'
Section "Device"
    Identifier "AMD"
    Driver     "modesetting"
    Option     "SWcursor" "on"
EndSection
EOF
$SUDO mkdir -p "$R/usr/share/themes" "$R/usr/share/backgrounds" "$R/etc/nocturne" "$R/usr/local/bin"
# Default wallpaper.
$SUDO cp "$HERE/assets/nocturne-wallpaper.jpg" "$R/usr/share/backgrounds/nocturne-wallpaper.jpg"
# JSON config that the user can edit.
$SUDO tee "$R/etc/nocturne/config.json" >/dev/null <<'EOF'
{
  "theme": "breeze",
  "kde_theme": "breeze",
  "icon_theme": "Papirus-Dark",
  "wallpaper": "/usr/share/backgrounds/nocturne-wallpaper.jpg",
  "compositor": true,
  "smooth": true
}
EOF
# Apply the JSON config when the KDE Plasma session starts.
$SUDO tee "$R/usr/local/bin/nocturne-apply" >/dev/null <<'EOF'
#!/bin/sh
# nocturne-apply — put the Nocturne Windows 11 look on the running Plasma session.
for i in $(seq 1 40); do
  pgrep -x plasmashell >/dev/null 2>&1 && break
  sleep 1
done
sleep 2
ICON=$(jq -r .icon_theme /etc/nocturne/config.json 2>/dev/null)
WALL=$(jq -r .wallpaper /etc/nocturne/config.json 2>/dev/null)
THEME=$(jq -r '.kde_theme // empty' /etc/nocturne/config.json 2>/dev/null)

[ -n "$ICON" ] && kwriteconfig6 --file kdeglobals --group Icons --key Theme "$ICON" 2>/dev/null
[ -n "$THEME" ] && plasma-apply-desktoptheme "$THEME" 2>/dev/null
plasma-apply-colorscheme NocturneWin11 2>/dev/null
[ -n "$WALL" ] && plasma-apply-wallpaperimage "$WALL" 2>/dev/null
# 12-hour clock, so the panel reads like the console menu.
kwriteconfig6 --file plasma-localerc --group Formats --key TimeFormat "%I:%M %p" 2>/dev/null || true

# Windows 11 panel: Start at the left, icons in the middle, tray at the right.
if [ -f /etc/nocturne/nocturne-win11-layout.js ]; then
  SCRIPT=$(cat /etc/nocturne/nocturne-win11-layout.js)
  qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$SCRIPT" >/dev/null 2>&1 \
    || qdbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$SCRIPT" >/dev/null 2>&1 \
    || echo "nocturne: could not apply the panel layout" >&2
fi
exit 0
EOF
$SUDO chmod 755 "$R/usr/local/bin/nocturne-apply"
# Force software GL for Firefox and KWin (avoids black lines on PS4).
$SUDO tee "$R/etc/profile.d/nocturne.sh" >/dev/null <<'EOF'
export LIBGL_ALWAYS_SOFTWARE=1
export KWIN_COMPOSE=X
export LANG=ar_SA.UTF-8
export LC_TIME=ar_SA.UTF-8
EOF
$SUDO chmod 644 "$R/etc/profile.d/nocturne.sh"
# Performance tuning at every boot (sysctl + zram swap for the shared 5 GB RAM).
$SUDO mkdir -p "$R/etc/local.d"
$SUDO tee "$R/etc/local.d/nocturne-perf.start" >/dev/null <<'EOF'
#!/bin/sh
/usr/local/bin/nocturne-perf >/dev/null 2>&1 &
exit 0
EOF
$SUDO chmod 755 "$R/etc/local.d/nocturne-perf.start"
# Clock and USB space at every boot.
$SUDO tee "$R/etc/local.d/nocturne-time.start" >/dev/null <<'EOF'
#!/bin/sh
# Restore the saved time, try NTP, and keep trying in the background.
/usr/local/bin/nocturne-time >/dev/null 2>&1 &
exit 0
EOF
$SUDO chmod 755 "$R/etc/local.d/nocturne-time.start"
# Save the clock on shutdown, so a reboot does not fall back to 1970.
$SUDO tee "$R/etc/local.d/nocturne-time.stop" >/dev/null <<'EOF'
#!/bin/sh
date +%s > /etc/nocturne/last-time 2>/dev/null || true
exit 0
EOF
$SUDO chmod 755 "$R/etc/local.d/nocturne-time.stop"
$SUDO tee "$R/etc/local.d/nocturne-usb-space.start" >/dev/null <<'EOF'
#!/bin/sh
/usr/local/bin/nocturne-usb-space >/dev/null 2>&1 &
exit 0
EOF
$SUDO chmod 755 "$R/etc/local.d/nocturne-usb-space.start"
$SUDO tee "$R/usr/local/bin/nocturne-perf" >/dev/null <<'EOF'
#!/bin/sh
# nocturne-perf — PS4 performance tuning. Safe to run again.
sysctl -w vm.swappiness=10 >/dev/null 2>&1 || true
sysctl -w vm.vfs_cache_pressure=50 >/dev/null 2>&1 || true
# zram: compressed swap in RAM, so heavy apps do not touch the USB disk.
if [ -e /sys/block/zram0/disksize ]; then
  # Size chosen by nocturne-setup; 1024 MiB until the user picks one.
  ZRAM=$(cat /etc/nocturne/zram-mb 2>/dev/null || echo 1024)
  [ "$ZRAM" = "0" ] && ZRAM=""
  [ "$(cat /sys/block/zram0/disksize 2>/dev/null)" = "0" ] && [ -n "$ZRAM" ] && {
    modprobe zram 2>/dev/null || true
    echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null || true
    echo "${ZRAM}M" > /sys/block/zram0/disksize 2>/dev/null || true
    mkswap /dev/zram0 >/dev/null 2>&1 && swapon -p 100 /dev/zram0 2>/dev/null || true
  }
fi
# Keep the disk quiet: no atime writes on the USB root.
mount -o remount,noatime / 2>/dev/null || true
# Off by default: desktop indexer and unused services.
for s in baloo_file baloo_file_extractor akonadi bluetooth cups; do
  pkill -x "$s" 2>/dev/null || true
done
exit 0
EOF
$SUDO chmod 755 "$R/usr/local/bin/nocturne-perf"
$SUDO tee "$R/root/.xinitrc" >/dev/null <<'EOF'
#!/bin/sh
export LIBGL_ALWAYS_SOFTWARE=1
export KWIN_COMPOSE=X
export LANG=ar_SA.UTF-8
export LC_TIME=ar_SA.UTF-8
/usr/local/bin/nocturne-apply &
# If KWin does not come up, openbox takes over so windows keep a titlebar and
# can be moved and closed.
/usr/local/bin/nocturne-wm-guard &
exec startplasma-x11
EOF
# Window manager guard: watches for KWin for 30 seconds, then starts openbox
# with the Nocturne configuration when no window manager is running.
$SUDO tee "$R/usr/local/bin/nocturne-wm-guard" >/dev/null <<'EOF'
#!/bin/sh
# nocturne-wm-guard — keep a window manager running on the X display.
i=0
while [ "$i" -lt 30 ]; do
    i=$((i + 1))
    if pgrep -x kwin_x11 >/dev/null 2>&1; then
        exit 0
    fi
    sleep 1
done
pgrep -x openbox >/dev/null 2>&1 && exit 0
if command -v xprop >/dev/null 2>&1; then
    xprop -root _NET_SUPPORTING_WM_CHECK 2>/dev/null | grep -q window && exit 0
fi
exec openbox --config-file /etc/xdg/openbox/rc.xml
EOF
$SUDO chmod 755 "$R/usr/local/bin/nocturne-wm-guard"
$SUDO chmod 755 "$R/root/.xinitrc"
# Windows 11 look: colour scheme + panel layout shipped in configs/kde.
$SUDO mkdir -p "$R/usr/share/color-schemes" "$R/etc/nocturne" "$R/root/.config"
$SUDO cp "$PROJECT/configs/kde/NocturneWin11.colors" "$R/usr/share/color-schemes/" 2>/dev/null || true
$SUDO cp "$PROJECT/configs/kde/nocturne-win11-layout.js" "$R/etc/nocturne/" 2>/dev/null || true
# Less drawing work on the PS4 software renderer: no blur, no slide effects.
$SUDO mkdir -p "$R/etc/xdg"
$SUDO tee "$R/etc/xdg/kwinrc" >/dev/null <<'EOF'
[Plugins]
blurEnabled=false
contrastEnabled=false
backgroundcontrastEnabled=false
slideEnabled=false
zoomEnabled=false
wobblywindowsEnabled=false
[Compositing]
MaxFPS=60
LatencyPolicy=ForceLowest
# Every window gets a titlebar with minimize, maximize and close on the right,
# and KWin moves the window when the titlebar is dragged with the mouse.
[org.kde.kdecoration2]
library=org.kde.breeze
theme=Breeze
BorderSize=Normal
BorderSizeAuto=false
ButtonsOnLeft=
ButtonsOnRight=IAX
CloseOnDoubleClickOnMenu=false
# Hold Alt and drag anywhere to move a window; hold Alt and right-drag to resize.
[MouseBindings]
CommandAllKey=Alt
CommandAll1=Move
CommandAll2=Resize
CommandAll3=ShowMenu
[Windows]
FocusPolicy=ClickToFocus
Placement=Smart
EOF
# KWin reads the user file first and the /etc/xdg file second. Ship both, so
# the decoration and Alt+drag settings apply on the first login too.
$SUDO cp "$R/etc/xdg/kwinrc" "$R/root/.config/kwinrc"
# 12-hour clock, Riyadh time.
$SUDO tee "$R/etc/xdg/plasma-localerc" >/dev/null <<'EOF'
[Formats]
TimeFormat=%I:%M %p
EOF
# NTP: the console clock steps once at start, then chronyd keeps it correct.
# The PS4 has no saved RTC on the Linux side after a cold boot, so boot with a
# safe saved time, step to the real time when the net is up, and save it again.
$SUDO mkdir -p "$R/etc/chrony" "$R/var/lib/chrony"
$SUDO tee "$R/etc/chrony/chrony.conf" >/dev/null <<'EOF'
pool pool.ntp.org iburst
driftfile /var/lib/chrony/chrony.drift
makestep 1.0 3
leapsectz right/UTC
logdir /var/log/chrony
EOF
# First boot (and every boot before net time): do not start in the year 1970.
$SUDO tee "$R/var/lib/chrony/last-time" >/dev/null <<'EOF'
2026-01-01 00:00:00
EOF
# No file indexer: it eats CPU and RAM on the console.
$SUDO tee "$R/etc/xdg/baloofilerc" >/dev/null <<'EOF'
[Basic Settings]
Indexing-Enabled=false
EOF
# Wine keeps its C: drive here. Wine can not create this path itself when the
# parent does not exist, so ship it ready.
# Compressed swap size in MiB; nocturne-setup changes it.
$SUDO printf '1024\n' > "$R/etc/nocturne/zram-mb"
# First-login setup grows the system file to this many GiB without asking.
$SUDO printf '250\n' > "$R/etc/nocturne/grow-gib"
$SUDO mkdir -p "$R/opt/nocturne/prefixes/default"
$SUDO chmod 755 "$R/opt/nocturne" "$R/opt/nocturne/prefixes"
# Bundle helper scripts and configs into the image.
$SUDO mkdir -p "$R/usr/share/nocturne"
$SUDO cp -r "$PROJECT/scripts" "$R/usr/share/nocturne/" 2>/dev/null || true
$SUDO cp -r "$PROJECT/configs" "$R/usr/share/nocturne/" 2>/dev/null || true
$SUDO chmod -R 755 "$R/usr/share/nocturne/scripts" 2>/dev/null || true
# The desktop session: panel, launcher, settings, system monitor and the game
# library. /opt/nocturne/bin holds the wrappers, apps/ the Python code.
$SUDO mkdir -p "$R/opt/nocturne"
$SUDO cp -a "$PROJECT/desktop/apps" "$PROJECT/desktop/theme" "$PROJECT/desktop/bin" \
    "$PROJECT/desktop/games" "$PROJECT/desktop/openbox" "$R/opt/nocturne/"
$SUDO cp -a "$PROJECT/desktop/session/.xinitrc" "$R/opt/nocturne/xinitrc"
# openbox reads its configuration from /etc/xdg/openbox. Without this copy the
# settings in desktop/openbox never reach the console.
$SUDO mkdir -p "$R/etc/xdg/openbox"
$SUDO cp -a "$PROJECT/desktop/openbox/rc.xml" "$PROJECT/desktop/openbox/menu.xml" \
    "$R/etc/xdg/openbox/"
$SUDO chmod +x "$R"/opt/nocturne/bin/* "$R"/opt/nocturne/apps/*.py
for entry in "$R"/opt/nocturne/bin/*; do
    $SUDO ln -sf "/opt/nocturne/bin/$(basename "$entry")" "$R/usr/bin/$(basename "$entry")"
done
# Game folders on the system disk, plus the place for BIOS files and saves.
for sysdir in nes snes gb gba n64 nds ps1 atari2600 atari7800 lynx ngp wonderswan virtualboy vectrex; do
    $SUDO mkdir -p "$R/opt/nocturne/roms/$sysdir"
done
$SUDO mkdir -p "$R/opt/nocturne/saves" "$R/opt/nocturne/bios" "$R/opt/nocturne/screenshots"
# RetroArch settings: software GL, built-in menu (no asset download needed),
# fullscreen, and never rewrite this file on exit.
$SUDO tee "$R/etc/nocturne/retroarch.cfg" >/dev/null <<'EOF'
video_driver = "gl"
menu_driver = "rgui"
audio_driver = "alsathread"
input_joypad_driver = "udev"
video_fullscreen = "true"
video_threaded = "true"
video_vsync = "true"
config_save_on_exit = "false"
libretro_directory = "/usr/lib/libretro"
libretro_info_path = "/usr/share/libretro/info"
joypad_autoconfig_dir = "/usr/share/libretro/autoconfig"
savefile_directory = "/opt/nocturne/saves"
savestate_directory = "/opt/nocturne/saves"
screenshot_directory = "/opt/nocturne/screenshots"
system_directory = "/opt/nocturne/bios"
assets_directory = ""
EOF
$SUDO ln -sf /usr/share/nocturne/scripts/exe/nocturne-run-exe.sh "$R/usr/local/bin/nocturne-run-exe"
$SUDO ln -sf /usr/share/nocturne/scripts/exe/nocturne-exe-doctor.sh "$R/usr/local/bin/nocturne-exe-doctor"
$SUDO ln -sf /usr/share/nocturne/scripts/exe/nocturne-wine-fix.sh "$R/usr/local/bin/nocturne-wine-fix"
$SUDO ln -sf /usr/share/nocturne/scripts/workspaces/manage-workspaces.sh "$R/usr/local/bin/nocturne-workspaces"
$SUDO ln -sf /usr/share/nocturne/scripts/browsers/install-browser.sh "$R/usr/local/bin/nocturne-browser"
$SUDO ln -sf /usr/share/nocturne/scripts/system/nocturne-time.sh "$R/usr/local/bin/nocturne-time"
$SUDO ln -sf /usr/share/nocturne/scripts/system/nocturne-wifi.sh "$R/usr/local/bin/nocturne-wifi"
$SUDO ln -sf /usr/share/nocturne/scripts/storage/nocturne-usb-space.sh "$R/usr/local/bin/nocturne-usb-space"
$SUDO ln -sf /usr/share/nocturne/scripts/system/nocturne-setup.sh "$R/usr/local/bin/nocturne-setup"
# First boot: ask about space, RAM and frames before the desktop starts.
$SUDO tee "$R/etc/profile.d/nocturne-setup.sh" >/dev/null <<'EOF'
if [ -z "${NOCTURNE_SETUP:-}" ] && [ -t 0 ] && [ "$(id -u)" = 0 ] \
   && [ ! -f /etc/nocturne/setup-done ] && [ -x /usr/local/bin/nocturne-setup ]; then
    NOCTURNE_SETUP=1 /usr/local/bin/nocturne-setup
    clear
fi
EOF
$SUDO chmod 644 "$R/etc/profile.d/nocturne-setup.sh"
$SUDO ln -sf /usr/share/nocturne/scripts/performance/tune-ps4.sh "$R/usr/local/bin/nocturne-tune"
# Wine entry in the app menu.
$SUDO mkdir -p "$R/usr/share/applications"
$SUDO tee "$R/usr/share/applications/nocturne-wine.desktop" >/dev/null <<'EOF'
[Desktop Entry]
Name=Wine (Nocturne)
Comment=Run Windows exe
Exec=/usr/local/bin/nocturne-run-exe %f
Type=Application
MimeType=application/x-ms-dos-executable;application/x-msdownload;
Icon=wine
Categories=System;
EOF
# Menu entries for the Nocturne applications, built from the app registry, so
# the game library and the other apps start from the Plasma menu too.
if command -v python3 >/dev/null 2>&1; then
    DESKTOPS=$(mktemp -d)
    python3 - "$PROJECT/desktop/apps/apps.json" "$DESKTOPS" <<'PY'
import json
import os
import sys

apps = json.load(open(sys.argv[1]))["apps"]
for app in apps:
    command = os.path.basename(app["exec"])
    lines = [
        "[Desktop Entry]",
        "Type=Application",
        "Name=%s" % app["name"],
        "Comment=%s" % app.get("comment", ""),
        "Exec=%s" % command,
        "Icon=%s" % app.get("icon", "application-x-executable"),
        "Categories=%s;Nocturne;" % ";".join(app.get("categories", [])),
        "Terminal=false",
    ]
    with open(os.path.join(sys.argv[2], "%s.desktop" % command), "w") as fh:
        fh.write("\n".join(lines) + "\n")
PY
    $SUDO cp "$DESKTOPS"/*.desktop "$R/usr/share/applications/"
    rm -rf "$DESKTOPS"
fi
$SUDO tee "$R/etc/motd" >/dev/null <<'EOF'
Nocturne OS — Alpine base
Start the desktop with:  startx
Login as root. The password was set by the build (default: nocturne).
EOF
$SUDO chroot "$R" /bin/sh -c "echo 'root:$ROOT_PASSWORD' | chpasswd" >>"$LOG" 2>&1 || true

say "enabling udev and dbus for Xorg input"
$SUDO chroot "$R" /bin/sh -c '
rc-update delete mdev sysinit 2>/dev/null || true
rc-update add udev sysinit
rc-update add udev-trigger sysinit
rc-update add udev-settle sysinit
rc-update add udev-postmount default
rc-update add dbus default
rc-update add elogind default
# NetworkManager owns DHCP and Wi-Fi; dhcpcd stays installed for manual use.
rc-update del dhcpcd default 2>/dev/null || true
rc-update add networkmanager default
rc-update add chronyd default
rc-update add local default
addgroup root input 2>/dev/null || true
addgroup root video 2>/dev/null || true
' >>"$LOG" 2>&1 || true

for bin in startx gcc git python3 wine kwin_x11 konsole dolphin qdbus6 startplasma-x11 retroarch openbox; do
    if $SUDO chroot "$R" /bin/sh -c "command -v $bin" >>"$LOG" 2>&1; then
        say "ok: $bin"
    else
        say "WARNING: $bin is missing from the image"
    fi
done

say "making /sbin/init a static binary"
# /sbin/init is normally a symlink to the dynamic busybox. On the PS4 the
# first exec of that link can fail with ENOENT, so ship a real static copy.
$SUDO rm -f "$R/sbin/init"
$SUDO cp "$R/bin/busybox.static" "$R/sbin/init"
$SUDO chmod 755 "$R/sbin/init"

say "creating the ext4 image"
# mkfs.ext4 -d copies the directory tree as it is. The bind mounts of /proc,
# /sys and /dev must be gone first: they hold links like /proc/auxv that
# cannot be copied and make mkfs stop.
cleanup
trap - EXIT
$SUDO mkdir -p "$R/proc" "$R/sys" "$R/dev" "$R/tmp" "$R/run"
$SUDO rm -rf "$R/proc"/* "$R/sys"/* "$R/dev"/* "$R/tmp"/* "$R/run"/* 2>/dev/null || true
$SUDO chmod 1777 "$R/tmp"
$SUDO rm -f "$OUT/rootfs.ext4"
truncate -s "$IMAGE_SIZE" "$OUT/rootfs.ext4"
$SUDO mkfs.ext4 -F -q -L nocturne-root -O ^metadata_csum,^metadata_csum_seed -d "$R" "$OUT/rootfs.ext4" 2>>"$LOG"
$SUDO dumpe2fs -h "$OUT/rootfs.ext4" 2>/dev/null | grep -i 'volume name' | tee -a "$LOG"

say "verifying the filesystem"
$SUDO e2fsck -fn "$OUT/rootfs.ext4" 2>&1 | tail -3 | tee -a "$LOG" || true

say "compressing"
gzip -6 -f "$OUT/rootfs.ext4"
( cd "$OUT" && sha256sum rootfs.ext4.gz > SHA256SUMS )
say "done"
ls -l "$OUT" | tee -a "$LOG"
echo "Copy rootfs.ext4.gz to the PS4 USB drive as nocturne-root.ext4 (docs/04-INSTALL-PS4.md)."
echo "Nothing here was tested on a console."
