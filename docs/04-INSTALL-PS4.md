# Installing on the PlayStation 4 Slim

Read `08-LIMITATIONS.md` first. This procedure is written from the loader
contract and community documentation. It was not executed on a console by this
project.

## 0. Risks you accept

* Installing Linux can make the console unreachable if the internal drive is
  modified. Keep OrbisOS intact and boot from USB for the first attempts.
* Jailbreaking and running homebrew can get the console banned from PlayStation
  Network and voids the warranty.
* Opening the case or flashing anything can brick the console.

## 1. Prepare the console

1. Check **Settings → System Information** and write down the **system software
   version** and the **southbridge**.
2. Keep the console on firmware **9.00**.
3. Get a working homebrew enabler for 9.00 (GoldHEN 2.4b18 or newer) and confirm
   it loads.
4. Get `ps4-linux-loader` from its project release page. Confirm it lists 9.00.
   Keep the `.elf` payload (preferred over `.bin`).

## 2. Prepare the USB drive (recommended: two partitions)

Use a USB 3.0 drive, 32 GiB or more.

| Partition | Size | Format | Label | Contents |
|---|---|---|---|---|
| 1 | 1 GiB | FAT32 | `NOCTURNE` | `bzImage`, `initramfs.cpio.gz`, `bootargs.txt`, `vram.txt`, loader payload |
| 2 | rest | ext4 | `nocturne-root` | the Nocturne root filesystem |

```sh
# Example device: /dev/sdX — check with lsblk first, this erases the drive.
sudo parted /dev/sdX --script mklabel gpt
sudo parted /dev/sdX --script mkpart boot fat32 1MiB 1025MiB
sudo parted /dev/sdX --script mkpart root ext4 1025MiB 100%

sudo mkfs.vfat -F32 -n NOCTURNE /dev/sdX1

# Write the image built by "make rootfs" (it carries the label already):
sudo dd if=dist/rootfs/rootfs.ext4 of=/dev/sdX2 bs=4M status=progress conv=fsync
sudo e2label /dev/sdX2 nocturne-root     # must print nothing; verify with blkid
sudo blkid /dev/sdX2                     # LABEL="nocturne-root" TYPE="ext4"
```

Then copy from `dist/boot-files/`: `bzImage`, `initramfs.cpio.gz`, `bootargs.txt`,
`vram.txt` to the FAT32 partition.

Without a built image, you can create the filesystem by hand and unpack
`distro.tar.xz` into it:

```sh
sudo mkfs.ext4 -L nocturne-root /dev/sdX2
sudo mount /dev/sdX2 /mnt
sudo tar -xJf dist/rootfs/distro.tar.xz -C /mnt
sudo umount /mnt
```

## 3. Boot

1. Plug the drive into the console.
2. Start GoldHEN, then launch the Linux loader payload (PayLoader / LaunchPad, or
   a cached payload host).
3. The loader reads `bzImage` and `initramfs.cpio.gz` from the USB drive first.
4. The kernel prints to HDMI. The initramfs then finds the ext4 filesystem
   labelled `nocturne-root` and hands over to the system.

First boot creates nothing on the console; the root filesystem runs from the USB
drive. Expect the desktop after roughly 20–40 seconds from the loader.

## 4. Internal install (optional, riskier)

Community documentation reports this working on 9.00: copy the four boot files
to `/data/linux/boot/` on the console's own drive over FTP, and put
`distro.tar.xz` in `/user/system/boot/`. The loader then boots without a USB
drive. The root filesystem still lives on the external drive unless the distro
archive is unpacked to the internal one.

Do this only after the USB method works. Back up anything you care about first;
`/user/` is shared with OrbisOS data.

## 5. First steps in Nocturne OS

* Log in as `nocturne`, password `nocturne`, then change it (`passwd`).
* `sudo` is passwordless for `nocturne` by default — change that if the console
  is not in a trusted room.
* Check the display: `xrandr --query`, and the sensors: `cat /sys/class/thermal/thermal_zone*/temp`.
* Update nothing blindly: the kernel must stay the PS4-patched one.

## 5.1 Want a gaming system instead?

Batocera (consoles and emulators) is a separate system with the same boot path.
See `12-BATOCERA.md`.

## 6. Getting back to OrbisOS

Power off, remove the USB drive, start the console normally. The Linux session
never writes to the OrbisOS partitions.

## Files on the console, at a glance

```
/data/linux/boot/bzImage
/data/linux/boot/initramfs.cpio.gz
/data/linux/boot/bootargs.txt
/data/linux/boot/vram.txt
/user/system/boot/distro.tar.xz     (internal install only)
```
