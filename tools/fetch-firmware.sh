#!/usr/bin/env bash
# Fetch the firmware blobs the PS4 kernel needs at run time.
#
# The PS4 GPU is an AMD "Liverpool" APU. Its firmware is not in the upstream
# linux-firmware package, and it is not redistributed inside this repository.
# The public PS4 kernel tree publishes the blobs with their licences, so the
# build downloads them here. Nothing is invented and nothing is committed.
#
# Output: build/firmware/  (ready to copy into an initramfs or /lib/firmware)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
OUT="$ROOT/build/firmware"
BASE="https://gitlab.com/api/v4/projects/rmuxnet%2Flinux/repository/files"
REF="${FIRMWARE_REF:-ps4%2F7.3.8}"

mkdir -p "$OUT/amdgpu" "$OUT/mrvl" "$OUT/mediatek"

fetch() {
    local remote="$1" local_path="$2"
    if [ -s "$OUT/$local_path" ]; then
        return 0
    fi
    if ! curl -fsSL --retry 3 -o "$OUT/$local_path.tmp" "$BASE/$remote/raw?ref=$REF"; then
        rm -f "$OUT/$local_path.tmp"
        echo "FAILED: $local_path" >&2
        return 1
    fi
    if [ ! -s "$OUT/$local_path.tmp" ]; then
        rm -f "$OUT/$local_path.tmp"
        echo "FAILED (empty): $local_path" >&2
        return 1
    fi
    mv "$OUT/$local_path.tmp" "$OUT/$local_path"
    echo "  $local_path ($(stat -c%s "$OUT/$local_path") bytes)"
}

echo "== firmware (GPU, Wi-Fi, Bluetooth) =="
fail=0
for blob in ce me mec mec2 pfp rlc sdma sdma1 refresh_uvd vce; do
    fetch "extra_firmware%2Famdgpu%2Fliverpool_${blob}.bin" "amdgpu/liverpool_${blob}.bin" || fail=1
done
# liverpool_uvd.bin does not exist in the tree; liverpool_refresh_uvd.bin is the
# UVD blob that ships with it. Try it, but do not fail when it is absent.
fetch "extra_firmware%2Famdgpu%2Fliverpool_uvd.bin" "amdgpu/liverpool_uvd.bin" || \
    echo "  no liverpool_uvd.bin in the tree (expected)"
fetch "extra_firmware%2Fmrvl%2Fsd8797_uapsta.bin" "mrvl/sd8797_uapsta.bin" || fail=1
fetch "extra_firmware%2Fmediatek%2Fmt7668pr2h.bin" "mediatek/mt7668pr2h.bin" || fail=1
for blob in EEPROM_MT7668.bin EEPROM_MT7668_e1.bin TxPwrLimit_MT76x8.dat \
            WIFI_RAM_CODE_MT7668.bin WIFI_RAM_CODE2_SDIO_MT7668.bin \
            WIFI_RAM_CODE2_USB_MT7668.bin; do
    fetch "extra_firmware%2F${blob}" "$blob" || true
done

for lic in LICENCE.Marvell LICENCE.mediatek README.license; do
    fetch "extra_firmware%2F${lic}" "$lic" || true
done

if [ "$fail" -ne 0 ]; then
    echo "One or more GPU firmware files could not be downloaded." >&2
    echo "The kernel will build, but the GPU may not start without them." >&2
    exit 1
fi

echo "firmware ready: $OUT"
du -sh "$OUT"
