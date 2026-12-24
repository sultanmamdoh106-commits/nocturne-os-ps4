#!/usr/bin/env bash
# Build the Nocturne OS kernel from the PS4-patched tree.
#
# Source tree: feeRnt/ps4-linux-12xx, branch 5.15.15-belize. The PS4 hardware
# support (Belize southbridge, Liverpool GPU, MT7668 Wi-Fi/BT) is not upstream,
# so a patched tree is required. That branch is the one its maintainer lists for
# a Slim console with a Belize board and MT7668.
#
# The tree ships a ready kernel configuration in the file "config". This script
# uses it as the base, applies a few safe extras, adds Nocturne's own fragment
# as a checklist, and reports every option the tree did not accept. It never
# claims success unless arch/x86/boot/bzImage exists.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
. "$ROOT/config/nocturne.conf"

SRC="$ROOT/build/linux"
OUT="$ROOT/dist"
JOBS="${JOBS:-$(nproc)}"
mkdir -p "$OUT" "$ROOT/build"

echo "== Nocturne OS kernel build =="
echo "target : $NOCTURNE_TARGET"
echo "board  : $DETECTED_SOUTHBRIDGE"
echo "tree   : $KERNEL_REPO"
echo "branch : $KERNEL_BRANCH"

missing=()
for tool in git make ld python3 perl bison flex bc; do
    command -v "$tool" >/dev/null || missing+=("$tool")
done

# Kernel 5.15 does not compile with the newest GCC: newer compilers treat a
# use-after-free warning inside tools/objtool/libsubcmd as an error. Prefer
# gcc-12 when it is installed; honour an explicit CC otherwise.
CC_BIN="${CC:-}"
if [ -z "$CC_BIN" ]; then
    if command -v gcc-12 >/dev/null; then CC_BIN=gcc-12; else CC_BIN=gcc; fi
fi
command -v "$CC_BIN" >/dev/null || missing+=("$CC_BIN")
echo "compiler: $CC_BIN ($("$CC_BIN" -dumpversion 2>/dev/null || echo unknown))"
if ((${#missing[@]})); then
    echo "STOP: missing host build tools: ${missing[*]}" >&2
    echo "Install them (Debian/Ubuntu: build-essential bc flex bison libssl-dev libelf-dev)." >&2
    exit 2
fi

if [ ! -d "$SRC/.git" ]; then
    echo "cloning kernel tree (depth 1)…"
    if ! git clone --depth 1 --branch "$KERNEL_BRANCH" "$KERNEL_REPO" "$SRC"; then
        echo "branch $KERNEL_BRANCH unavailable, trying $KERNEL_BRANCH_FALLBACK" >&2
        rm -rf "$SRC"
        git clone --depth 1 --branch "$KERNEL_BRANCH_FALLBACK" "$KERNEL_REPO" "$SRC"
    fi
fi

COMMIT="$(git -C "$SRC" rev-parse HEAD)"
echo "commit : $COMMIT"

if [ ! -f "$SRC/config" ]; then
    echo "STOP: this tree has no 'config' file; it is not the expected PS4 tree." >&2
    exit 1
fi

echo "--- base configuration (tree file 'config')"
cp "$SRC/config" "$SRC/.config"

# Safe extras. Each symbol is enabled only if the tree knows it; unknown names
# are skipped by scripts/config without stopping the build.
# The tree's config builds Wi-Fi/BT firmware into the kernel image
# (CONFIG_EXTRA_FIRMWARE). That needs the vendor blobs at build time on the
# build host. Nocturne loads firmware at run time from /lib/firmware instead,
# which the initramfs and the root filesystem provide.
echo "--- firmware: load at run time"
"$SRC/scripts/config" --file "$SRC/.config" --disable CONFIG_EXTRA_FIRMWARE 2>/dev/null \
    && echo "    built-in firmware disabled (runtime loading)" \
    || echo "    note: could not disable CONFIG_EXTRA_FIRMWARE"

for opt in CONFIG_ZRAM CONFIG_ZSWAP CONFIG_EXFAT_FS CONFIG_NTFS3_FS \
           CONFIG_HID_SONY CONFIG_SONY_FF CONFIG_MWIFIEX CONFIG_MWIFIEX_SDIO \
           CONFIG_INPUT_UINPUT CONFIG_USER_NS CONFIG_OVERLAY_FS; do
    if "$SRC/scripts/config" --file "$SRC/.config" --enable "$opt" 2>/dev/null; then
        echo "    enabled: $opt"
    else
        echo "    skipped (unknown to this tree): $opt"
    fi
done

# Newer GCC (12 and later) adds -Wuse-after-free. The libsubcmd copy inside
# tools/objtool trips it, and this tree builds that helper with -Werror, so the
# whole build stops before the kernel starts. Silence that one warning in that
# one header; nothing in the kernel itself is touched.
SUBCMD_H="$SRC/tools/lib/subcmd/subcmd-util.h"
if [ -f "$SUBCMD_H" ] && ! grep -q 'nocturne: newer GCC' "$SUBCMD_H"; then
    {
        echo '/* nocturne: newer GCC treats -Wuse-after-free as an error here */'
        echo '#if defined(__GNUC__) && __GNUC__ >= 12'
        echo '#pragma GCC diagnostic ignored "-Wuse-after-free"'
        echo '#endif'
        cat "$SUBCMD_H"
    } > "$SUBCMD_H.new"
    mv "$SUBCMD_H.new" "$SUBCMD_H"
    echo "patched: tools/lib/subcmd/subcmd-util.h (one warning silenced)"
fi

make -s -C "$SRC" CC="$CC_BIN" HOSTCC="$CC_BIN" olddefconfig

# Checklist: compare every enabled symbol of the Nocturne fragment with the
# configuration the tree really produced.
REJECTED=()
while read -r line; do
    case "$line" in
        CONFIG_*=y|CONFIG_*=m)
            sym="${line%%=*}"
            if ! grep -qx "$line" "$SRC/.config"; then
                REJECTED+=("$sym")
            fi
            ;;
    esac
done < "$ROOT/config/kernel/ps4-slim.fragment"

if ((${#REJECTED[@]})); then
    echo "--- fragment options not enabled in the final .config:"
    printf '    %s\n' "${REJECTED[@]}"
    printf '%s\n' "${REJECTED[@]}" > "$OUT/kernel-rejected-symbols.txt"
    echo "    list: $OUT/kernel-rejected-symbols.txt"
else
    echo "--- every fragment option is in the final .config"
    rm -f "$OUT/kernel-rejected-symbols.txt"
fi

grep -E '^CONFIG_(DRM_AMDGPU|DRM_AMDGPU_SI|ATA|SATA_AHCI|MT7668|USB_XHCI_HCD|HID_SONY|BLK_DEV_INITRD|EXTRA_FIRMWARE)=' \
    "$SRC/.config" | sort | tee "$OUT/kernel-key-options.txt" || true

echo "--- compiling (-j$JOBS, CC=$CC_BIN)"
make -C "$SRC" -j"$JOBS" CC="$CC_BIN" HOSTCC="$CC_BIN" WERROR=0 bzImage

if [ ! -s "$SRC/arch/x86/boot/bzImage" ]; then
    echo "ERROR: bzImage was not produced" >&2
    exit 1
fi
cp "$SRC/arch/x86/boot/bzImage" "$OUT/bzImage"
{
    echo "Nocturne OS kernel build"
    echo "tree        : $KERNEL_REPO"
    echo "branch      : $KERNEL_BRANCH"
    echo "commit      : $COMMIT"
    echo "version     : $(make -s -C "$SRC" CC="$CC_BIN" kernelversion)"
    echo "built       : $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "jobs        : $JOBS"
    echo "compiler    : $CC_BIN $("$CC_BIN" -dumpversion 2>/dev/null)"
    echo "base config : the tree's own 'config' file + Nocturne extras"
    echo "workaround  : -Wuse-after-free silenced in tools/lib/subcmd (host tool only)"
    echo "bzImage     : $(sha256sum "$OUT/bzImage" | cut -d' ' -f1)"
} | tee "$OUT/kernel-build-info.txt"
sha256sum "$OUT/bzImage" | tee "$OUT/bzImage.sha256"
ls -l "$OUT/bzImage"
echo "done: $OUT/bzImage (compiled, not tested on hardware)"
