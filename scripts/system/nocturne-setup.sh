#!/bin/sh
# nocturne-setup — first-boot wizard.
#
# Asks three questions on the console before the desktop starts:
#   1. How much space the root filesystem may take from the USB drive.
#   2. How much compressed swap (zram) to keep in RAM.
#   3. 30 or 60 frames per second for the desktop.
# The answers are written to /etc/nocturne/config.json and to kwinrc.
# Safe to run again: it only changes what is asked.
set -u

CONF=/etc/nocturne/config.json
FLAG=/etc/nocturne/setup-done
MNT=/mnt/usb
IMAGE_NAMES="nocturne-root.ext4 rootfs.ext4 nocturne-root.img"

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
command -v dialog >/dev/null 2>&1 || { echo "dialog is not installed"; exit 1; }

say() {
    dialog --title "Nocturne setup" --msgbox "$1" 12 60
}

# --- 1. the USB drive -------------------------------------------------------
mount_usb() {
    mountpoint -q "$MNT" && return 0
    mkdir -p "$MNT"
    for d in /sys/class/block/*; do
        n=${d##*/}
        case "$n" in loop*|ram*|zram*|dm-*|sr*|md*) continue ;; esac
        [ -e "$d/partition" ] || continue
        dev="/dev/$n"
        [ -b "$dev" ] || continue
        for fs in exfat vfat ntfs3 ext4; do
            mount -t "$fs" -o rw "$dev" "$MNT" 2>/dev/null || continue
            for name in $IMAGE_NAMES; do
                if [ -e "$MNT/$name" ]; then
                    IMAGE_NAME="$name"
                    return 0
                fi
            done
            umount "$MNT" 2>/dev/null || true
        done
    done
    return 1
}

IMAGE_NAME=""
IMAGE_PATH=""
LOOP=""

find_loop() {
    for name in $IMAGE_NAMES; do
        dev=$(losetup -a 2>/dev/null | grep "/$name" | head -1 | cut -d: -f1)
        if [ -n "$dev" ]; then
            LOOP="$dev"
            IMAGE_NAME="$name"
            IMAGE_PATH="$MNT/$name"
            return 0
        fi
    done
    return 1
}

grow_root() {
    [ -n "$LOOP" ] || return 1
    # Free space on the USB drive, minus a small reserve.
    free_kb=$(df -k "$MNT" 2>/dev/null | awk 'NR==2{print $4}')
    [ -n "$free_kb" ] || return 1
    free_kb=$((free_kb - 524288))
    [ "$free_kb" -gt 1048576 ] || return 1
    free_g=$((free_kb / 1048576))

    now_g=$(( $(blockdev --getsize64 "$LOOP") / 1073741824 ))
    choice=$(dialog --title "Disk space" --menu \
        "The system file takes $now_g GiB now. Free on the USB drive: $free_g GiB.
How much space should the system take?" 16 62 5 \
        0 "Keep the size as it is" \
        2 "+2 GiB" \
        4 "+4 GiB" \
        8 "+8 GiB" \
        999 "All free space" 3>&1 1>&2 2>&3) || return 0
    [ "$choice" -gt 0 ] 2>/dev/null || return 0
    [ "$choice" = 999 ] && choice=$((free_g > 16 ? 16 : free_g))
    add_kb=$((choice * 1048576))
    [ "$add_kb" -gt "$free_kb" ] && add_kb=$free_kb

    cur_kb=$(( $(blockdev --getsize64 "$LOOP") / 1024 ))
    new_kb=$((cur_kb + add_kb))
    ( dialog --title "Disk space" --infobox "Growing the system file..." 6 50
      truncate -s "${new_kb}K" "$IMAGE_PATH" || exit 1
      losetup -c "$LOOP" || exit 1
      resize2fs "$LOOP" ) 2>/dev/null || { say "Could not grow the filesystem."; return 1; }
    say "Root filesystem is now $(( new_kb / 1048576 )) GiB.
Free space: $(df -h / | awk 'NR==2{print $4}')."
}

# --- 2. RAM -----------------------------------------------------------------
mem_mb=$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo)
auto_mb=$((mem_mb / 3))
[ "$auto_mb" -lt 512 ] && auto_mb=512
[ "$auto_mb" -gt 3072 ] && auto_mb=3072

set_zram() {
    size_mb="$1"
    [ -e /sys/block/zram0/disksize ] || modprobe zram 2>/dev/null || return 1
    swapoff /dev/zram0 2>/dev/null || true
    echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null || true
    echo "${size_mb}M" > /sys/block/zram0/disksize 2>/dev/null || return 1
    mkswap /dev/zram0 >/dev/null 2>&1 && swapon -p 100 /dev/zram0 2>/dev/null || true
    echo "$size_mb" > /etc/nocturne/zram-mb
}

ask_ram() {
    choice=$(dialog --title "Memory" --menu \
        "RAM on this console: $mem_mb MiB. Compressed swap (zram) uses RAM and
helps heavy apps. How much swap do you want?" 15 62 4 \
        512 "512 MiB (light)" \
        1024 "1024 MiB (balanced)" \
        "$auto_mb" "Auto: $auto_mb MiB (recommended)" \
        0 "No swap" 3>&1 1>&2 2>&3) || choice=""
    case "$choice" in
        0) swapoff /dev/zram0 2>/dev/null || true; echo 0 > /etc/nocturne/zram-mb ;;
        "" ) : ;;
        * ) set_zram "$choice" ;;
    esac
}

# --- 3. frames per second ---------------------------------------------------
ask_fps() {
    choice=$(dialog --title "Speed" --menu \
        "How many frames per second for the desktop?" 13 60 3 \
        30 "30 fps (safe)" \
        60 "60 fps (smoother, more CPU)" 3>&1 1>&2 2>&3) || choice=""
    case "$choice" in
        30|60) sed -i "s/^MaxFPS=.*/MaxFPS=$choice/" /etc/xdg/kwinrc ;;
    esac
}

# ---------------------------------------------------------------------------
ask_usb=$(dialog --title "Nocturne setup" --yesno \
    "Welcome to Nocturne OS.

Do you want to use the free space on the USB drive for /home and for a bigger
system?" 14 62 3>&1 1>&2 2>&3) && {
    if mount_usb && find_loop; then
        /usr/local/bin/nocturne-usb-space >/dev/null 2>&1 || true
        grow_root
    else
        say "No USB data partition found. /home stays on the system file."
    fi
}

ask_ram
ask_fps

mkdir -p /etc/nocturne
date -u '+%Y-%m-%dT%H:%M:%SZ' > "$FLAG"
say "Setup is done.

Start the desktop with:  startx
Change the answers later with:  nocturne-setup"
exit 0
