# Boot chain on firmware 9.00

The PS4 has no BIOS and no UEFI. There is no bootloader partition you can edit
and no boot order to change. Linux is started from inside OrbisOS by a
**payload**: a small program that runs after the console's own security has been
bypassed, asks the hypervisor for the hardware, and kexecs a Linux `bzImage`.

## This console

Firmware 9.00 with GoldHEN 2.4b18.6 already running, southbridge Belize B0
(0x20200). That is inside the loader's supported range and inside the
`aeolia-belize` kernel branch. The next step is only the payload and the files.

## The chain, in order

1. **OrbisOS boots normally.** The console is a normal PS4 until a payload runs.
2. **Userland exploit.** Firmware 9.00 is exploited through the console browser
   or the save-file/USB entry point, then a homebrew enabler (GoldHEN 2.4b18 or
   newer) is loaded. Without a working HEN there is no path to Linux at all.
3. **Linux loader payload.** `ps4-linux-loader` (ps4boot / ArabPixel / rmuxnet
   lineage) is firmware-agnostic from v24 on and detects the southbridge and the
   Pro model at run time. Firmware 9.00 is in its supported list. Run it from
   GoldHEN's PayLoader/LaunchPad, or from a cached payload host.
4. **The loader reads four files, in this priority order** (per file, USB first):
   `/mnt/usb0/…`, `/mnt/usb1/…`, `/data/linux/boot/…`, `/user/system/boot/…`
   * `bzImage` — required, our kernel
   * `initramfs.cpio.gz` — required, exact name
   * `bootargs.txt` — optional kernel command line; without it the loader uses a
     default that has no `root=`, so our initramfs cannot find the root filesystem
   * `vram.txt` — optional, VRAM in **MB**: 32, 64, 128, 256, 512, 1024, 2048,
     2560, 3072 or 4096. Default 1024.
5. **kexec into Linux.** The loader hands over the console; OrbisOS is gone until
   the next power cycle.
6. **Our initramfs runs** (`initramfs/init/init.c`), mounts the root filesystem
   found by label, and executes `/sbin/init` from it.

## The loader is not ours

`ps4-linux-loader` is third-party software under its own licence and it is tied
to specific firmware offsets. This project does **not** ship it and does not
build a fake one. Get the release that states firmware 9.00 support, verify its
own checksum, and keep a copy on the USB drive.

## Firmware rules

* Do not update past 9.00 before the exploit for the new version is public, or
  the console loses the ability to run any payload.
* 9.03/9.04, 9.50–9.60, 10.00–14.02 are also listed as supported by current
  loader releases, but this project was written for 9.00 and the kernel tree
  must still match your southbridge.
* Block automatic updates while Linux is in use: OrbisOS is not running, so the
  console cannot update itself during a Linux session, but it will try on the
  next OrbisOS boot.

## Kernel command line

`config/boot/bootargs.txt`:

```
root=LABEL=nocturne-root rw rootfstype=ext4 rootwait console=tty0 loglevel=5 panic=10 init=/sbin/init
```

* `root=LABEL=nocturne-root` — the initramfs looks up that ext4 label itself, so
  the drive can move between USB ports.
* `console=tty0` — kernel messages on HDMI.
* `panic=10` — reboot after ten seconds instead of hanging with a black screen.
* Add `nocturne.debug=1` to see every mount attempt; add `nocturne.rescue=1` to
  land in the initramfs rescue shell (needs a busybox build, see `05-RECOVERY.md`).
* UART, if you have the pads: Baikal is `console=uart8250,mmio32,0xC890E000`.
  Recent kernels reportedly do not bring this up reliably; treat it as a
  diagnostic extra, not a supported console.
