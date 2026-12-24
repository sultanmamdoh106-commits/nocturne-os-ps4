# Building Nocturne OS

## Host prerequisites

| Need | For | Debian/Ubuntu package |
|---|---|---|
| gcc, make, git, python3, perl | everything | `build-essential git python3 perl` |
| bc, flex, bison, libssl-dev, libelf-dev | kernel build | `bc flex bison libssl-dev libelf-dev` |
| rsync, cpio, unzip, wget, file, patch, bc | Buildroot | `rsync cpio unzip wget file patch bc` |
| ~30 GiB free disk, 4 GiB RAM, 8 h on two cores | full rootfs build | — |
| optional: static busybox | initramfs rescue shell | `busybox-static` |

`cpio` is optional: the initramfs is written by `tools/mkcpio.py`.

## Steps

```sh
cd nocturne-os
make validate                     # static checks, writes dist/VALIDATION.txt
make initramfs                    # compiles init, writes dist/initramfs.cpio.gz
BUSYBOX=/usr/bin/busybox make initramfs   # optional rescue shell
make kernel                       # clones the PS4 tree, merges the fragment, builds dist/bzImage
make rootfs                       # Buildroot: dist/rootfs/rootfs.ext4 + distro.tar.xz
make bootfiles                    # collects dist/boot-files/ for the console
make dist                         # archives the project and what was built
```

`make validate` never needs root and never needs a PS4. It checks shell and
Python syntax, configuration consistency, the boot arguments, the kernel
fragment, the app registry, the theme, and the internal structure of the
initramfs image.

## What the kernel build does

1. Clones `KERNEL_REPO` at `KERNEL_BRANCH` (depth 1). Falls back to
   `KERNEL_BRANCH_FALLBACK` if the branch is gone.
2. Records the exact commit in `dist/kernel-build-info.txt`.
3. Copies the tree's own `config` file to `.config` and enables the Nocturne
   extras (zram, exFAT, NTFS3, HID_SONY, mwifiex), then runs `olddefconfig`.
4. Compares every enabled symbol in `config/kernel/ps4-slim.fragment` with the
   final `.config` and writes the missing ones to
   `dist/kernel-rejected-symbols.txt`. Missing symbols are reported, never hidden.
5. Builds `bzImage` and fails loudly if the file is missing.

The 5.15 tree builds with gcc. A newer 7.3.8 tree exists but needs clang, LTO
and a proprietary firmware blob at build time, so it is not used here.

## What the rootfs build does

Buildroot 2024.02 LTS with the external tree in `rootfs/buildroot-external`:
Xorg + AMD driver + Mesa radeonsi, GTK3, Python 3, git, gcc, make, NetworkManager,
PulseAudio, mpv, RetroArch, NetSurf, pcmanfm. Before building, the script checks
each `BR2_*` symbol in the defconfig against the Buildroot release and lists the
ones it cannot find, because package symbols move between releases.

The image is ext4 with the label `nocturne-root`, which is what the initramfs and
`bootargs.txt` expect. `distro.tar.xz` is the same tree for the internal-install
method.

## Reproducibility

* Kernel source: pinned to a commit that is recorded at build time, not to a
  moving branch tip.
* Buildroot: pinned release tarball.
* Initramfs: built from this tree only, `gzip -n` so the timestamp is not stored.
* Not yet reproducible bit-for-bit: Buildroot and the kernel embed build paths and
  timestamps. `SOURCE_DATE_EPOCH` support exists in both, but no two independent
  builds were compared in this delivery.

## Cross compiling

Everything here is native x86-64. The PS4 runs the same architecture, so no
cross toolchain is needed; the only difference is the kernel patches and the
Jaguar CPU selection (`BR2_x86_jaguar`, `CONFIG_MCORE2`).
