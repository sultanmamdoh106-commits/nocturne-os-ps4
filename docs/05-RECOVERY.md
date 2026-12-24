# Recovery

## Symptom → first action

| Symptom | Likely cause | Action |
|---|---|---|
| Console stays in OrbisOS after the payload | payload did not run | load the correct 9.00 loader; check HEN |
| Loader reports it cannot find `bzImage` | wrong folder or wrong name | files must be in `/mnt/usb0/`, `/mnt/usb1/`, `/data/linux/boot/` or `/user/system/boot/`, names exactly `bzImage` and `initramfs.cpio.gz` |
| Kernel messages stop after "looking for filesystem label" | label mismatch or no drive | check `blkid`; the label is case-sensitive |
| Kernel panics immediately | wrong kernel for the southbridge | rebuild with the branch that matches your console |
| Black screen after "Handing over" | GPU or X failure | switch to tty2 (`Ctrl+Alt+F2`) and read `/var/log/nocturne-session.log` |
| Endless boot loop | `panic=10` plus a failing root mount | boot with `nocturne.debug=1` to see the mount error |

## Rescue shell

The initramfs can hold a shell if it was built with busybox:

```sh
BUSYBOX=/usr/bin/busybox make initramfs
```

Copy the new `initramfs.cpio.gz` to the console and add `nocturne.rescue=1` to
`bootargs.txt`. The shell starts with `/dev`, `/proc`, `/sys`, `/run` mounted and
the root filesystem (if it was found) available at `/sysroot`.

Useful inside the rescue shell:

```sh
cat /proc/cmdline
cat /proc/partitions
blkid
mount -t ext4 /dev/sda2 /sysroot
e2label /dev/sda2 nocturne-root        # fix a wrong label
fsck.ext4 -f /dev/sda2                 # only on an unmounted filesystem
cat /sysroot/var/log/nocturne-session.log
```

## Repair the root filesystem from a PC

```sh
sudo e2fsck -f /dev/sdX2
sudo e2label /dev/sdX2 nocturne-root
sudo mount /dev/sdX2 /mnt && sudo tar -xJf dist/rootfs/distro.tar.xz -C /mnt
```

Unpacking the archive over a mounted filesystem restores the system files and
keeps `/home` if you extract with `--keep-old-files` for that directory.

## Recovery of a broken session only

The desktop can be stopped and started without touching the kernel:

```sh
sudo /etc/init.d/S90nocturne stop
sudo /etc/init.d/S90nocturne start
```

If X never starts, the text console on tty2 (`Ctrl+Alt+F2`, or `Alt+F2` from the
OrbisOS side before handover) still works because the getty is configured in
`/etc/inittab.d/nocturne.conf`.

## Verify what you are about to boot

```sh
sha256sum -c dist/boot-files/SHA256SUMS      # on the PC
sha256sum /mnt/usb0/bzImage /mnt/usb0/initramfs.cpio.gz   # if you have a shell
```

## What recovery cannot do

* It cannot undo a firmware update.
* It cannot restore OrbisOS data that was overwritten on the internal drive.
* It cannot fix a kernel that was built for the wrong southbridge; only a rebuild
  can.
