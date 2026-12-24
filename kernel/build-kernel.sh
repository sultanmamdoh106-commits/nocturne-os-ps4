#!/usr/bin/env bash
# Build the Nocturne OS kernel from the PS4-patched tree.
#
# The PS4 hardware support (Baikal southbridge, Liverpool GPU, MT7668 Wi-Fi/BT)
# is not upstream, so this uses a maintained PS4 tree. The script records the
# exact commit, merges config/kernel/ps4-slim.fragment onto the tree default
# configuration and reports every fragment symbol the tree rejected.
#
# It stops with a clear message when the host lacks build prerequisites. It
# never reports success unless arch/x86/boot/bzImage exists afterwards.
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
echo "tree   : $KERNEL_REPO"
echo "branch : $KERNEL_BRANCH"

missing=()
for tool in git make gcc ld python3 perl; do
    command -v "$tool" >/dev/null || missing+=("$tool")
done
if ((${#missing[@]})); then
    echo "STOP: missing host build tools: ${missing[*]}" >&2
    exit 2
fi
# kconfig needs these; they are build-time only, not shipped.
for tool in bc flex bison; do
    command -v "$tool" >/dev/null || echo "NOTE: '$tool' is missing. Configure it before building kconfig."
done
[ -e /usr/include/openssl/opensslv.h ] || echo "NOTE: OpenSSL headers not found (needed for module signing)."

if [ ! -d "$SRC/.git" ]; then
    echo "cloning kernel tree (depth 1)…"
    if ! git clone --depth 1 --branch "$KERNEL_BRANCH" "$KERNEL_REPO" "$SRC"; then
        echo "branch $KERNEL_BRANCH unavailable, trying fallback $KERNEL_BRANCH_FALLBACK" >&2
        rm -rf "$SRC"
        git clone --depth 1 --branch "$KERNEL_BRANCH_FALLBACK" "$KERNEL_REPO" "$SRC"
    fi
fi

COMMIT="$(git -C "$SRC" rev-parse HEAD)"
VERSION_LINE="$(make -s -C "$SRC" kernelversion 2>/dev/null || echo unknown)"
echo "commit : $COMMIT"
echo "version: $VERSION_LINE"

# Start from the tree's own console configuration, then merge the fragment.
echo "--- base configuration"
make -s -C "$SRC" x86_64_defconfig

echo "--- merging config/kernel/ps4-slim.fragment"
# Appending is enough: olddefconfig resolves dependencies. Symbols the tree does
# not know are dropped by kconfig, so check them afterwards instead of trusting.
cat "$ROOT/config/kernel/ps4-slim.fragment" >> "$SRC/.config"
make -s -C "$SRC" olddefconfig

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
    echo "--- fragment symbols not accepted by this tree (dropped by kconfig):"
    printf '    %s\n' "${REJECTED[@]}"
    printf '%s\n' "${REJECTED[@]}" > "$OUT/kernel-rejected-symbols.txt"
    echo "    see $OUT/kernel-rejected-symbols.txt"
fi

mkdir -p "$OUT"
grep -E '^CONFIG_(DRM_AMDGPU|DRM_AMDGPU_SI|ATA|SATA_AHCI|MT7668|USB_XHCI_HCD|HID_SONY|BLK_DEV_INITRD)=' \
    "$SRC/.config" | sort | tee "$OUT/kernel-key-options.txt"

echo "--- compiling (-j$JOBS)"
make -C "$SRC" -j"$JOBS" bzImage

if [ ! -s "$SRC/arch/x86/boot/bzImage" ]; then
    echo "ERROR: bzImage was not produced" >&2
    exit 1
fi
cp "$SRC/arch/x86/boot/bzImage" "$OUT/bzImage"
cat > "$OUT/kernel-build-info.txt" <<EOF
Nocturne OS kernel build
tree        : $KERNEL_REPO
branch      : $KERNEL_BRANCH
commit      : $COMMIT
version     : $VERSION_LINE
built       : $(date -u +%Y-%m-%dT%H:%M:%SZ)
jobs        : $JOBS
config      : config/kernel/ps4-slim.fragment merged onto x86_64_defconfig
bzImage     : $(sha256sum "$OUT/bzImage" | cut -d' ' -f1)
EOF
sha256sum "$OUT/bzImage" | tee "$OUT/bzImage.sha256"
ls -l "$OUT/bzImage"
echo "done: $OUT/bzImage (unverified on hardware)"
