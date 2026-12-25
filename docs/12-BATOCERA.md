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
| `batocera_ps4linux_40.tar.xz` | Batocera 40 for PS4 | About 2–4 GiB. This is the system itself. |

Use the same `bzImage` that already boots Nocturne OS if you know it works.
Do not mix an Aeolia or Baikal kernel into a Slim: the screen stays black.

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

## 6. Limits

* Not tested by this project. The community says Batocera 40 works on 9.00,
  including the Slim. Bluetooth is reported broken in Batocera 40; Wi-Fi works
  with the MT7668 kernel.
* No internal-drive install. External USB only.
* The graphics stack on the PS4 is the older Mesa 22.1.7 build, so 2D systems
  and light 3D run; heavy 3D systems do not.
* The Nocturne OS image (250 GiB system file) and Batocera cannot share one
  drive after Batocera's installer runs. A community multi-boot initramfs
  exists, but it is untested here.
