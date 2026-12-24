# Building with only a phone

You do not need a Linux PC. GitHub-hosted runners build the kernel and the root
filesystem, and you download the results to the phone.

## 1. Start a build

1. Open the repository on github.com.
2. Tap **Actions**.
3. Choose **Build kernel** → **Run workflow** → green **Run workflow**.
4. Wait. The kernel build takes about 60–120 minutes.
5. When it turns green, open the run and download the artifact
   **nocturne-kernel**. It contains `bzImage` and `kernel-build-info.txt`.

Then run **Build root filesystem** the same way. It needs 2–5 hours. Its
artifact **nocturne-rootfs** contains `distro.tar.xz`; a second artifact
**nocturne-rootfs-ext4** contains `rootfs.ext4` when it fits GitHub's limit.

Artifacts are ZIP files. On Android, use a file manager that can open ZIP, or
the GitHub mobile app's run page.

## 2. Check what you downloaded

```text
bzImage                 the kernel
initramfs.cpio.gz       the initramfs
bootargs.txt            kernel command line (root=LABEL=nocturne-root)
vram.txt                VRAM split in MB
rootfs.ext4             optional: ready ext4 image with the right label
distro.tar.xz           optional: same tree as an archive
```

`SHA256SUMS` files list the checksums. Compare them if a download fails.

## 3. Make the USB drive from a phone

You need a USB drive, a USB-C/Lightning OTG adapter, and an Android app that
writes a raw image to a USB drive — for example **EtchDroid** (open source,
no root). Write `rootfs.ext4` to the drive. The image already carries the ext4
label `nocturne-root`, so no formatting step is needed.

Then copy the four boot files to the FAT32 side of the drive. If the drive has
one partition only, the loader can still read the files from the console's own
`/data/linux/boot/` folder over FTP (Settings → enable FTP in GoldHEN, then use
any FTP app).

## 4. Limits of the cloud build

* The runner has a public IP and normal internet. It does not touch the console.
* Nothing is tested on hardware. The build only proves that the code compiles.
* Long jobs can hit the 350-minute workflow timeout. Rerun if that happens.
* Artifacts expire after 30 days. Download them to the phone or a drive.
