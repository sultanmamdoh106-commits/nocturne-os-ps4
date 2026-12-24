#!/usr/bin/env bash
# Build the Nocturne OS root filesystem with Buildroot 2024.02 LTS.
#
# Result (dist/rootfs/):
#   rootfs.ext4      ext4 image, label nocturne-root, ready for a USB drive
#   distro.tar.xz    the same tree as an archive (internal-install method)
#   build.log        full build log
#
# This is a long build (hours on two cores). The script checks host
# prerequisites first and refuses to start if they are missing.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
. "$ROOT/config/nocturne.conf"

BR="$ROOT/build/buildroot-$BUILDROOT_VERSION"
OUT="$ROOT/dist/rootfs"
JOBS="${JOBS:-$(nproc)}"

echo "== Nocturne OS root filesystem =="
missing=()
for tool in git make gcc g++ python3 perl rsync wget cpio unzip bc file \
            sed awk tar gzip bzip2 xz patch; do
    command -v "$tool" >/dev/null || missing+=("$tool")
done
((${#missing[@]} == 0)) || { echo "STOP: missing host tools: ${missing[*]}" >&2; exit 2; }
[ -w /usr/include ] || echo "NOTE: some Buildroot packages want the host 32-bit/static libs; failures are logged."

mkdir -p "$ROOT/build" "$OUT"
if [ ! -d "$BR" ]; then
    echo "downloading Buildroot $BUILDROOT_VERSION"
    wget -q -O "$ROOT/build/buildroot.tar.gz" \
        "https://buildroot.org/downloads/buildroot-$BUILDROOT_VERSION.tar.gz"
    mkdir -p "$BR"
    tar -xzf "$ROOT/build/buildroot.tar.gz" -C "$ROOT/build"
    [ -d "$BR" ] || { echo "unexpected archive layout" >&2; exit 1; }
fi

echo "checking the defconfig against this Buildroot release"
UNKNOWN=()
while read -r sym; do
    case "$sym" in
        BR2_*)
            if ! grep -rq --include='Config.in*' -m1 "^[[:space:]]*config ${sym}\$" "$BR" \
                2>/dev/null && ! grep -rq "^config ${sym}\$" "$BR" 2>/dev/null; then
                UNKNOWN+=("$sym")
            fi
            ;;
    esac
done < <(grep -E '^(BR2_[A-Z0-9_]+)=' \
            "$ROOT/rootfs/buildroot-external/configs/nocturne_slim_defconfig" | cut -d= -f1)
if ((${#UNKNOWN[@]})); then
    echo "WARNING: symbols in the defconfig this Buildroot release does not define:"
    printf '  %s\n' "${UNKNOWN[@]}" | tee "$OUT/unknown-buildroot-symbols.txt"
    echo "Remove or adapt them before expecting a clean build."
fi

echo "building (log: $OUT/build.log) — this takes a long time"
set +e
make -C "$BR" \
    O="$ROOT/build/br-output" \
    BR2_EXTERNAL="$ROOT/rootfs/buildroot-external" \
    nocturne_slim_defconfig > "$OUT/build.log" 2>&1
rc=$?
if [ $rc -eq 0 ]; then
    make -C "$BR" O="$ROOT/build/br-output" -j"$JOBS" >> "$OUT/build.log" 2>&1
    rc=$?
fi
set -e

if [ $rc -ne 0 ]; then
    echo "BUILD FAILED (exit $rc). Last 40 log lines:" >&2
    tail -40 "$OUT/build.log" >&2
    echo "No image was produced. This is a real failure, not a warning." >&2
    exit $rc
fi

IMAGES="$ROOT/build/br-output/images"
cp "$IMAGES/rootfs.ext4" "$OUT/rootfs.ext4"
if [ -f "$IMAGES/rootfs.tar.xz" ]; then
    cp "$IMAGES/rootfs.tar.xz" "$OUT/distro.tar.xz"
else
    tar -C "$IMAGES/rootfs" -cJf "$OUT/distro.tar.xz" .
fi
echo "compressing rootfs.ext4 (the raw image is 4 GiB, too big to download)"
gzip -9 -f "$OUT/rootfs.ext4"
( cd "$OUT" && sha256sum rootfs.ext4.gz distro.tar.xz > SHA256SUMS )
echo "done:"
ls -l "$OUT"
echo "Write rootfs.ext4.gz to a USB drive (docs/04-INSTALL-PS4.md). Nothing here was tested on a console."
