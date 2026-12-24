#!/usr/bin/env bash
# Collect the files the PS4 Linux loader reads from /data/linux/boot.
#
# The loader itself (ps4-linux-loader, "linux.elf"/payload) is third-party,
# firmware-specific and NOT included here: it is not our binary to ship and a
# fake one would brick the boot attempt. Download it from the loader project
# release that matches firmware 9.00 (docs/02-BOOT-AND-FIRMWARE.md).
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
. "$ROOT/config/nocturne.conf"

OUT="$ROOT/dist/boot-files"
KERNEL="$ROOT/dist/bzImage"
INITRAMFS="$ROOT/dist/initramfs.cpio.gz"

need=0
[ -s "$KERNEL" ] || { echo "MISSING: $KERNEL (run make kernel)" >&2; need=1; }
[ -s "$INITRAMFS" ] || { echo "MISSING: $INITRAMFS (run make initramfs)" >&2; need=1; }
[ "$need" -eq 0 ] || { echo "Boot files cannot be staged without these two files." >&2; exit 1; }

mkdir -p "$OUT"
cp "$KERNEL" "$OUT/bzImage"
cp "$INITRAMFS" "$OUT/initramfs.cpio.gz"
cp "$ROOT/config/boot/bootargs.txt" "$OUT/bootargs.txt"
cp "$ROOT/config/boot/vram.txt" "$OUT/vram.txt"

cat > "$OUT/INSTALL-ON-PS4.txt" <<EOF
Nocturne OS $NOCTURNE_VERSION ($NOCTURNE_CODENAME) — boot files
Target: $NOCTURNE_TARGET, firmware $NOCTURNE_TARGET_FW

Copy these four files to the console, into $PS4_BOOT_DIR (or $PS4_BOOT_DIR_ALT):
  bzImage              kernel
  initramfs.cpio.gz    initramfs (finds and mounts the root filesystem)
  bootargs.txt         kernel command line (root=LABEL=$ROOT_LABEL)
  vram.txt             unified memory split, MB

The root filesystem must be on a partition with label "$ROOT_LABEL"
(see dist/rootfs/ from "make rootfs", and docs/04-INSTALL-PS4.md).

Run the Linux loader payload that matches firmware $NOCTURNE_TARGET_FW.
Full steps, recovery and known limits: docs/04-INSTALL-PS4.md,
docs/05-RECOVERY.md, docs/08-LIMITATIONS.md.
EOF

cd "$OUT"
sha256sum bzImage initramfs.cpio.gz bootargs.txt vram.txt > SHA256SUMS
cat SHA256SUMS
echo "staged: $OUT"
