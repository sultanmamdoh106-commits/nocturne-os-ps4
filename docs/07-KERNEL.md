# Kernel

## Why a patched tree

Upstream Linux has no support for the PS4 platform: the southbridge glue
(Aeolia/Belize/Baikal), the Liverpool GPU power and memory setup, the fan and
thermal tables, and the MT7668 Wi-Fi/BT wiring are all out of tree. Nocturne OS
therefore builds from a maintained PS4 tree (`config/nocturne.conf` holds the
repository and branch) instead of pretending `defconfig` works.

Trees referenced by this project:

* `feeRnt/ps4-linux-12xx` — public, builds with gcc, ships a ready kernel
  configuration in its root `config` file. This console reports Belize B0 with
  MT7668, and the maintainer lists branch **`5.15.15-belize`** for that board.
  Fallback branch: `6.18.8-aeolia-belize`. A Baikal Slim would use a 5.4.247
  branch instead.
* `rmuxnet` (GitLab) — newer 7.3.8 tree, but it needs clang, LTO and a
  proprietary SD8797 firmware blob at build time, so it is not used here.
* `ps4-linux/ps4-linux-loader` — the loader that starts this kernel.

Pin a commit, not a branch tip, for a release build. `dist/kernel-build-info.txt`
records what the build actually used.

## What the fragment sets, and why

| Group | Options | Reason |
|---|---|---|
| CPU | `CONFIG_MCORE2`, `CONFIG_HZ_250`, `CONFIG_PREEMPT_VOLUNTARY`, `CONFIG_X86_5LEVEL=n` | Jaguar is Core2-class with no 5-level paging; 250 Hz balances latency and overhead |
| Platform | `CONFIG_ACPI=n`, `CONFIG_EFI=n` | the console has neither; the patched tree supplies platform data |
| Memory | `CONFIG_ZRAM`, `CONFIG_ZSWAP`, `CONFIG_TRANSPARENT_HUGEPAGE` | 6.9 GiB usable RAM makes compressed swap useful |
| Graphics | `CONFIG_DRM_AMDGPU=y`, `DRM_AMDGPU_SI=y`, `DRM_AMD_DC=y`, `DRM_RADEON=n` | GCN 1.0 is Southern Islands; amdgpu with SI support is the driver the PS4 trees use; radeon must stay off to avoid a second driver binding the GPU |
| Storage | `SATA_AHCI`, `BLK_DEV_SD`, `USB_STORAGE`, `USB_UAS`, ext4/exFAT/NTFS3/SquashFS/overlayfs | internal SATA, USB root, and the filesystem types a user will plug in |
| USB | `USB_XHCI_HCD`, `USB_EHCI_HCD`, `USB_OHCI_HCD` | front USB 3.0 ports plus the internal hubs |
| Input | `HID_SONY`, `SONY_FF`, `INPUT_JOYDEV`, `INPUT_UINPUT` | DualShock 4, rumble, joystick API, remapping |
| Audio | `SND_HDA_INTEL`, `SND_HDA_CODEC_HDMI`, `SND_USB_AUDIO` | HDMI audio and USB headsets |
| Network | `CFG80211`, `MAC80211`, `MT7668`, `BT_HCIBTUSB` | Slim's Wi-Fi/BT chip; Ethernet comes from the platform glue |
| Thermal | `THERMAL`, `CPU_THERMAL`, `SENSORS_K10TEMP` | fan and die temperature reporting |
| Features | `USER_NS`, `CGROUPS`, `MEMCG`, `SECCOMP`, `OVERLAY_FS` | Flatpak and container support |
| Size | `DEBUG_INFO=n`, `DEBUG_KERNEL=n` | a smaller image and a faster build; enable for a debugging session |

## Applying and checking the fragment

`kernel/build-kernel.sh` copies the tree's own proven `config` file to
`.config`, enables a short extra list (zram, exFAT, NTFS3, HID_SONY, mwifiex),
and runs `olddefconfig`. It does **not** overwrite the tested configuration with
Nocturne's fragment. The fragment is a checklist: every `=y`/`=m` line in it is
compared with the final `.config`, and anything missing is written to
`dist/kernel-rejected-symbols.txt`.

Treat that file as a to-do list, not as noise. A rejected `CONFIG_MT7668` means
no Wi-Fi; a rejected `CONFIG_DRM_AMDGPU_SI` means no display.

## Size and time

A full PS4 kernel with amdgpu is roughly 12–20 MiB of `bzImage` and takes about
40–90 minutes on two cores. `JOBS=1 make kernel` is the safe choice on a small
host.

## Not done here

No kernel was built in this delivery: the build host has no `bc`, `flex`, `bison`
or OpenSSL headers. The fragment is syntactically checked and free of duplicate
symbols, and nothing more is claimed.
