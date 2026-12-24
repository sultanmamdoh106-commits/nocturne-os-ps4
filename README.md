# Nocturne OS 0.9.0 "Belize"

A Linux operating system project for the **Sony PlayStation 4 Slim, firmware
9.00, southbridge Belize B0 (0x20200)**. Own branding, own initramfs, own kernel configuration, own desktop, own
build system. The console is started into Linux by the existing PS4 Linux
loader, because the PS4 has no BIOS or UEFI to boot from.

**This delivery was built without a console.** Read [docs/00-STATUS.md](docs/00-STATUS.md)
and [docs/08-LIMITATIONS.md](docs/08-LIMITATIONS.md) before you build or install
anything. Hardware compatibility is a target, not a result.

## What is here

```
config/        central configuration, boot arguments, kernel fragment
kernel/        kernel fetch + configure + build script
initramfs/     PID 1 in C, and the image builder
rootfs/        Buildroot external tree and root filesystem build
desktop/       panel, launcher, settings, monitor, theme, openbox config
boot/          collects the four files the PS4 loader reads
tools/         cpio writer, verifier, archive
docs/          hardware, boot chain, build, install, recovery, limits
dist/          built artifacts and the verification report
```

## Quick start (on a Linux PC)

```sh
make validate      # static checks on the whole project, no root needed
make initramfs     # dist/initramfs.cpio.gz  (compiled and checked here)
make kernel        # dist/bzImage            (needs bc flex bison libssl-dev)
make rootfs        # dist/rootfs/rootfs.ext4 (Buildroot, hours)
make bootfiles     # dist/boot-files/        (the four files for the console)
make dist          # archive of source plus built artifacts
```

## How it boots on the console

1. OrbisOS runs; a 9.00 homebrew enabler loads.
2. The `ps4-linux-loader` payload is started (third-party, not in this archive).
3. The loader reads `bzImage`, `initramfs.cpio.gz`, `bootargs.txt` and `vram.txt`
   from the USB drive or `/data/linux/boot/`.
4. Our initramfs mounts the ext4 filesystem labelled `nocturne-root` and hands
   over to the system. The desktop starts on tty1.

Details: [docs/02-BOOT-AND-FIRMWARE.md](docs/02-BOOT-AND-FIRMWARE.md),
[docs/04-INSTALL-PS4.md](docs/04-INSTALL-PS4.md).

## What was actually verified here

* Initramfs `init` compiles to a static binary and the archive validates as
  gzip + cpio with an executable `/init` and the required device nodes.
* Every build script passes `bash -n`; every desktop app passes `py_compile`.
* Boot arguments, `vram.txt`, the kernel fragment, the app registry and the GTK
  theme are cross-checked by `tools/verify.py`.
* **Not verified:** compilation of the kernel, the root filesystem build, any
  display, any device driver, any boot on a console.

## Honest scope

There is no ISO (the console cannot boot one), no fake firmware, no invented
loader and no claim of working hardware. The parts that need a physical console
are named in `docs/00-STATUS.md`; the parts that need a bigger build host are
named in `docs/03-BUILD.md`.
