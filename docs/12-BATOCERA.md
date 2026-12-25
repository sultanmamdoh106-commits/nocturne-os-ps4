# Running Batocera (the gaming system) on this console

Batocera is a different operating system: a console-style front end with
emulators. It is not part of Nocturne OS, and Nocturne OS cannot be turned into
it. The two systems use the same boot path, so one console can run either one,
but each needs its own USB drive for the first install.

The Batocera port for the PlayStation 4 is made by the PS4Linux community
(Noob404 and others), not by this project. This page only records the steps and
the known limits. It was not tested on your console.

## 1. What you need

All files come from <https://ps4linux.com/downloads>.

| File | Which one | Notes |
|---|---|---|
| `bzImage` | Belize 5.15.15 (by codedwrench, or by Noob404 for the MT7668 Wi-Fi) | Your console is a Slim with the Belize southbridge. The file may download as `bzImageBelize`; rename it to `bzImage`. |
| `initramfs.cpio.gz` | "Initram for Batocera" | Installs Batocera by itself, asks only one question. |
| `batocera_ps4linux_40.tar.xz` | Batocera 40 for PS4 | 2–4 GiB. This is the system itself. |

Use the same `bzImage` that already boots Nocturne OS if you know it works.
Do not mix an Aeolia or Baikal kernel into a Slim: the screen stays black.

### 1.1 Direct links (checked 2026-12-25)

These go straight to the file page, with no short-link page in between. Mega
files need a browser; the CDN file downloads over plain HTTP.

* Batocera 40 system: <https://mega.nz/file/5jl1QIoA#K2wYgFMurOwTRZ6AZFbk7Ewt8tzXil92X8HyWq_RgI8>
* Batocera initramfs (easy installer): <https://mega.nz/file/1uMEGBqL#p7K4rkr5Z1SQexyPYalHfQ-q-1y2Hm4xackC7J68SjQ>
* Multi-boot initramfs, by Noob404: <https://www.mediafire.com/file/4s7720kl1d5zrcn/initramfs.cpio.gz/file>
* Kernel 5.15.15 Belize with the MT7668 Wi-Fi fix, by Noob404: <https://mega.nz/file/n75XCZYS#WNetJo-E3JqWyqzmBUE5h9u7rJ0vDPvDGc2N8TdbFPY>
* Kernel 5.3.18 Belize, by ps4boot (HTTP, 6.8 MB): <https://github.com/ps4boot/ps4-linux/releases/download/v1/bzImage>
* Kernel 4.14.93 Belize, by Nazky (HTTP): <https://github.com/Nazky/ps4-linux/releases/download/4.19.93-belize/bzImage>
* Batocera v1 (older build) over CDN, 2.08 GB: <http://cdn.terracraft.us/ps4/linux/batocera_ps4linux_v1.tar.xz>

## 2. Make the drive

The installer wipes the drive. Use a separate USB drive or external SSD
(12 GiB or more; USB 3.0 is much better than a small flash drive).

1. Format the whole drive as one FAT32 partition. On Windows use the "FAT32
   Format" tool from the downloads page; on Linux:
   `sudo mkfs.vfat -F32 -n BATOCERA /dev/sdX1`
2. Copy the three files above to the top level of the FAT32 partition. No
   folder, three files.

## 3. Install and boot

1. Plug the drive into the console.
2. Start GoldHEN, then run the Linux payload with **1 GiB VRAM**. The installer
   needs that split.
3. The installer asks one question: "Do you wish to use WiFi? [y/n]". Answer
   `y`, then Enter, and give the network name and password when asked.
4. It then copies the files, finds the drive, and makes the system and games
   partitions. This takes a while. It boots Batocera by itself at the end.
5. Later boots: any VRAM payload works. 1–2 GiB is a good start on a Slim.

## 4. After the first boot

* Login: user `root`, password `linux` (SSH as `root@batocera`).
* Games: put ROM files in `/userdata/roms/<system>/`. Over the network, open
  `\\BATOCERA` (Windows) or `smb://batocera` (Linux, phones).
* Wireless controllers: pair them from the Batocera menu. Some need extra
  kernel drivers; that means another kernel build.
* Desktop: press `F1` for the file manager, `Esc` to go back to the menu.

## 5. Back to OrbisOS or Nocturne OS

Power off, remove the Batocera drive, start the console normally.
OrbisOS is never touched. To run Nocturne OS again, use its own drive with
`bzImage`, `initramfs.cpio.gz`, `bootargs.txt`, `vram.txt` and
`nocturne-root.ext4` (see `04-INSTALL-PS4.md`).

## 6. Two systems on one drive (multi-boot)

The community multi-boot `initramfs.cpio.gz` boots up to three distros from one
drive. At boot it asks for a number; type `1`, `2` or `3`, then Enter. The
easy Batocera installer does not work with this initramfs, so install by hand.

1. Partition the whole drive as `msdos`. Make four primary partitions:
   * 50 MiB, `fat32` — the kernel and the initramfs go here
   * ext4, label `ps4linux1` — 15 GiB or more, for Batocera
   * ext4, label `ps4linux2` — the second system, if you want one
   * ext4, label `GAMES` — all the rest, for ROMs
2. Copy `bzImage` and the multi-boot `initramfs.cpio.gz` to the FAT32 partition.
   Keep the names exactly as they are.
3. Unpack Batocera into the first system partition, as root:
   `sudo tar -xvJpf batocera_ps4linux_40.tar.xz -C /media/$USER/ps4linux1 --numeric-owner`
4. Put the UUID of the `GAMES` partition in Batocera's boot file
   (`ps4linux1/boot/batocera-boot.conf`):
   `sharedevice=DEV <UUID>` (get the UUID with `sudo blkid`).
5. Plug the drive into the console, start GoldHEN, run the Linux payload, then
   type the number of the system you want.

Limits: MBR allows only four primary partitions, so three systems is the top.
Noob404 lists Ubuntu as the safe host for unpacking; an Arch or Fedora host can
produce a system that does not boot. This project did not test multi-boot.

## 7. Limits

* Not tested by this project. The community says Batocera 40 works on 9.00,
  including the Slim. Bluetooth is reported broken in Batocera 40; Wi-Fi works
  with the MT7668 kernel.
* No internal-drive install. External USB only.
* The graphics stack on the PS4 is the older Mesa 22.1.7 build, so 2D systems
  and light 3D run; heavy 3D systems do not.
* The Nocturne OS image (250 GiB system file) and Batocera cannot share one
  drive after Batocera's installer runs. A community multi-boot initramfs
  exists, but it is untested here.
