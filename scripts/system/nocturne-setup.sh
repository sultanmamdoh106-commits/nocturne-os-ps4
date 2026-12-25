#!/bin/sh
# nocturne-setup — first-login setup. Runs alone, asks nothing.
#
#   1. Mounts the USB drive and moves /home to it (nocturne-usb-space).
#   2. Grows the root filesystem to /etc/nocturne/grow-gib GiB (default 250),
#      using the free space of the USB drive. resize2fs works online.
#   3. Turns on zram swap (one third of RAM, 512 MiB to 3 GiB).
#   4. Sets the desktop to 60 frames per second.
#
# No keyboard input, so a 60% keyboard with no arrow keys is fine.
# Prints one line per step. Safe to run again: it skips what is already done.
set -u

FLAG=/etc/nocturne/setup-done
MNT=/mnt/usb
GIB=$((1024 * 1024))
TARGET_GIB=$(cat /etc/nocturne/grow-gib 2>/dev/null || echo 250)
case "$TARGET_GIB" in ''|*[!0-9]*) TARGET_GIB=250 ;; esac

say() { echo "[nocturne] $*"; }

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }

# --- /home on the USB drive -------------------------------------------------
/usr/local/bin/nocturne-usb-space 2>&1 | sed 's/^/[nocturne] /' || true

# --- grow the root filesystem ----------------------------------------------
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
            for name in nocturne-root.ext4 rootfs.ext4 nocturne-root.img; do
                [ -e "$MNT/$name" ] && return 0
            done
            umount "$MNT" 2>/dev/null || true
        done
    done
    return 1
}

find_loop() {
    for name in nocturne-root.ext4 rootfs.ext4 nocturne-root.img; do
        [ -e "$MNT/$name" ] || continue
        dev=$(losetup -a 2>/dev/null | grep "/$name" | head -1 | cut -d: -f1)
        [ -n "$dev" ] || continue
        LOOP=$dev; IMAGE="$MNT/$name"; return 0
    done
    return 1
}

if mount_usb && find_loop; then
    now_g=$(( $(blockdev --getsize64 "$LOOP") / 1073741824 ))
    if [ "$now_g" -lt "$TARGET_GIB" ]; then
        free_kb=$(df -k "$MNT" 2>/dev/null | awk 'NR==2{print $4}')
        free_kb=${free_kb:-0}
        free_kb=$((free_kb - 262144))          # keep 256 MiB on the drive
        want_kb=$(( (TARGET_GIB - now_g) * 1048576 ))
        [ "$want_kb" -gt "$free_kb" ] && want_kb=$free_kb
        if [ "$want_kb" -gt 262144 ]; then
            add_g=$((want_kb / 1048576))
            say "growing the system file by ${add_g} GiB (this takes a minute)..."
            cur_kb=$(( $(blockdev --getsize64 "$LOOP") / 1024 ))
            if truncate -s "$((cur_kb + want_kb))K" "$IMAGE" \
               && losetup -c "$LOOP" \
               && resize2fs "$LOOP" >/dev/null 2>&1; then
                say "root filesystem is now $(( $(blockdev --getsize64 "$LOOP") / 1073741824 )) GiB"
            else
                say "could not grow the filesystem; free space stays as it is"
            fi
        else
            say "not enough free space to grow the system file"
        fi
    else
        say "root filesystem already ${now_g} GiB"
    fi
else
    say "no USB data partition found; /home stays on the system file"
fi

# --- zram swap --------------------------------------------------------------
mem_mb=$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo)
zram_mb=$((mem_mb / 3))
[ "$zram_mb" -lt 512 ] && zram_mb=512
[ "$zram_mb" -gt 3072 ] && zram_mb=3072
if [ -e /sys/block/zram0/disksize ]; then
    swapoff /dev/zram0 2>/dev/null || true
    echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null || true
    if echo "${zram_mb}M" > /sys/block/zram0/disksize 2>/dev/null; then
        mkswap /dev/zram0 >/dev/null 2>&1 || true
        swapon -p 100 /dev/zram0 2>/dev/null && say "swap: ${zram_mb} MiB in RAM"
    fi
    echo "$zram_mb" > /etc/nocturne/zram-mb 2>/dev/null || true
fi

# --- 60 frames per second ---------------------------------------------------
sed -i 's/^MaxFPS=.*/MaxFPS=60/' /etc/xdg/kwinrc 2>/dev/null || true

mkdir -p /etc/nocturne
date -u '+%Y-%m-%dT%H:%M:%SZ' > "$FLAG"
say "setup is done. Free space on /:"
df -h / 2>/dev/null | tail -1
say "start the desktop with: startx"
exit 0
