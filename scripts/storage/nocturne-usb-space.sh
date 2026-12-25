#!/bin/sh
# nocturne-usb-space — use the free space on the USB drive for the big folders.
#
# The root filesystem is one file (nocturne-root.ext4) on the USB drive, and
# the drive is usually much bigger than that file. This mounts the same drive
# again at /mnt/usb and puts /home and the package cache on it.
#
# Limits: exFAT keeps no Unix permissions and no symlinks. Files that need them
# (executables, git hooks) can behave differently there. Wine prefixes stay on
# the root filesystem for that reason. Safe to run again.
set -u

MNT=/mnt/usb
DATA="$MNT/nocturne-data"

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }

mkdir -p "$MNT"

if ! mountpoint -q "$MNT"; then
    found=""
    for d in /sys/class/block/*; do
        n=${d##*/}
        case "$n" in
            loop*|ram*|zram*|dm-*|sr*|md*) continue ;;
        esac
        [ -e "$d/partition" ] || continue
        dev="/dev/$n"
        [ -b "$dev" ] || continue
        for fs in exfat vfat ntfs3 ext4; do
            mount -t "$fs" -o rw "$dev" "$MNT" 2>/dev/null || continue
            if [ -e "$MNT/nocturne-root.ext4" ] || [ -e "$MNT/rootfs.ext4" ] \
               || [ -e "$MNT/nocturne-data" ]; then
                found="$dev"
                break 2
            fi
            umount "$MNT" 2>/dev/null || true
        done
    done
    if [ -z "$found" ]; then
        echo "no USB data partition found"
        exit 1
    fi
    echo "USB partition: $found"
fi

mkdir -p "$DATA/home" "$DATA/downloads" "$DATA/apk-cache"
chmod 1777 "$DATA/apk-cache" 2>/dev/null || true

bind_dir() {
    src="$1"
    dst="$2"
    if mountpoint -q "$src"; then
        echo "already on USB: $src"
        return 0
    fi
    mkdir -p "$src" "$dst"
    # Copy what is already there, so nothing looks lost after the move.
    if [ -n "$(ls -A "$src" 2>/dev/null)" ]; then
        cp -a "$src"/. "$dst"/ 2>/dev/null || true
    fi
    if mount --bind "$dst" "$src"; then
        echo "on USB now: $src"
    else
        echo "could not move: $src"
    fi
}

bind_dir /home "$DATA/home"
bind_dir /root/Downloads "$DATA/downloads"
bind_dir /var/cache/apk "$DATA/apk-cache"

df -h / /home "$DATA" 2>/dev/null
echo "Free space is now shared with the USB drive."
exit 0
