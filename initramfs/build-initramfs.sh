#!/usr/bin/env bash
# Build the Nocturne OS initramfs: initramfs.cpio.gz
#
# Produces a real, gzip-compressed cpio "newc" archive that the PS4 Linux
# loader can hand to the kernel. No cpio binary is needed (tools/mkcpio.py
# writes the archive). busybox is optional: without it the initramfs has no
# rescue shell, but it still finds and mounts the root filesystem.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
. "$ROOT/config/nocturne.conf"

STAGE="$ROOT/build/initramfs"
OUT="$ROOT/dist"
IMG="$OUT/initramfs.cpio.gz"
BUSYBOX="${BUSYBOX:-}"

echo "== Nocturne OS initramfs =="
rm -rf "$STAGE"
mkdir -p "$STAGE"/{dev,proc,sys,run,sysroot,etc,bin,sbin,usr/bin,usr/sbin,tmp}
mkdir -p "$OUT"
chmod 1777 "$STAGE/tmp"

CC="${CC:-gcc}"
echo "compiling static init with $CC"
"$CC" -static -O2 -Wall -Wextra -std=gnu11 \
    -o "$STAGE/init" "$HERE/init/init.c"
file "$STAGE/init"
if file "$STAGE/init" | grep -q "statically linked"; then
    echo "init is static: OK"
else
    echo "ERROR: init is not a static binary; the initramfs would fail to run" >&2
    exit 1
fi

if [ -n "$BUSYBOX" ]; then
    [ -x "$BUSYBOX" ] || { echo "BUSYBOX=$BUSYBOX is not executable" >&2; exit 1; }
    echo "installing busybox from $BUSYBOX"
    cp "$BUSYBOX" "$STAGE/bin/busybox"
    for applet in sh ash mount umount ls cat dmesg poweroff reboot fsck.ext4 \
                  blkid mdev switch_root sleep echo grep mkdir rm vi; do
        [ -e "$STAGE/bin/$applet" ] && continue
        ln -s busybox "$STAGE/bin/$applet"
    done
    ln -sf ../bin/busybox "$STAGE/sbin/init-rescue" 2>/dev/null || true
else
    echo "NOTE: BUSYBOX not set. Building the minimal initramfs (no rescue shell)."
    echo "      For a rescue shell rebuild with BUSYBOX=/path/to/static/busybox."
fi

# Firmware: the GPU needs its blobs before the root filesystem is mounted,
# otherwise the console stays black. tools/fetch-firmware.sh fills build/firmware.
FETCHED_FW="$ROOT/build/firmware"
if [ -d "$FETCHED_FW" ] && [ -n "$(ls -A "$FETCHED_FW" 2>/dev/null)" ]; then
    mkdir -p "$STAGE/lib/firmware"
    cp -a "$FETCHED_FW/." "$STAGE/lib/firmware/"
    echo "firmware included: $(find "$FETCHED_FW" -type f | wc -l) files"
else
    echo "NOTE: build/firmware is empty (run tools/fetch-firmware.sh)."
    echo "      Without the GPU blobs the display may stay off until the root filesystem provides them."
fi

cat > "$STAGE/etc/nocturne-release" <<EOF
NAME="$NOCTURNE_NAME"
VERSION="$NOCTURNE_VERSION"
CODENAME="$NOCTURNE_CODENAME"
TARGET="$NOCTURNE_TARGET"
INITRAMFS_BUILD="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
EOF

python3 "$ROOT/tools/mkcpio.py" create --root "$STAGE" --out "$ROOT/build/initramfs.cpio" \
    --node "/dev/console,c,5,1,600" \
    --node "/dev/null,c,1,3,666" \
    --node "/dev/tty1,c,4,1,600"
gzip -9 -n -c "$ROOT/build/initramfs.cpio" > "$IMG"

echo "verifying archive"
gzip -t "$IMG"
python3 "$ROOT/tools/mkcpio.py" list "$ROOT/build/initramfs.cpio" > "$ROOT/build/initramfs.list"
grep -qE '^file +[1-9][0-9]* +init$' "$ROOT/build/initramfs.list" || {
    echo "ERROR: init missing from archive or empty" >&2
    exit 1
}
echo "entries: $(($(wc -l < "$ROOT/build/initramfs.list") - 1))"

sha256sum "$IMG" | tee "$OUT/initramfs.cpio.gz.sha256"
ls -l "$IMG"
echo "done: $IMG"
