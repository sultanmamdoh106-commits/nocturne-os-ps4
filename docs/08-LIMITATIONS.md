# Known limitations

## Not built in this delivery

* **No `bzImage`.** The kernel needs a full build host, a PS4 tree and about an
  hour. `make kernel` does it; it was not done here.
* **No `rootfs.ext4`, no `distro.tar.xz`.** Buildroot needs a host with a full
  toolchain and several hours.
* **No ISO.** An ISO is meaningless for this target: the console has no optical
  boot path and the loader wants `bzImage` and `initramfs.cpio.gz`. Providing one
  would be a prop, not a component.
* **No loader payload.** `ps4-linux-loader` is third-party, firmware-specific and
  must come from its own project.
* **No emulator cores, browser binaries or firmware blobs in the source tree.**
  The Alpine path (`rootfs/build-alpine.sh`) installs RetroArch and the cores
  from the Alpine package repository; the Buildroot path produces them with
  `make rootfs`. Nothing of that is checked in here.

## Not verified on hardware

Every statement about HDMI output, GPU acceleration, Wi-Fi, Bluetooth, audio,
thermal behaviour, USB reliability, controller input outside RetroArch and
long-run stability is **unverified**. This project had no access to a console.

Specifically unknown:

1. Whether the initramfs label search finds the root filesystem on the real
   loader's device naming (`sd*`, `nvme*` names can differ).
2. Whether amdgpu binds the Liverpool GPU with the chosen branch and options.
3. Whether the MT7668 firmware loads; the blob must be present and licensed for
   redistribution separately.
4. Whether `xrandr --auto` selects a mode the television accepts.
5. Whether the panel layout matches HDMI overscan on your TV.
6. Whether the fan curve keeps the console quiet and cool under a compile load.

## Game limits

* **No Mega Drive, Master System, Game Gear, arcade or Saturn core.** Alpine
  v3.21 does not package them (they exist in `libretro-genesis-plus-gx`,
  `libretro-fbneo` and others on `edge`).
* **PS1, N64 and NDS are heavy for this console.** They need OpenGL, and this
  image asks Mesa for software GL (`LIBGL_ALWAYS_SOFTWARE=1`) because hardware
  GL on the Liverpool GPU is not proven. Expect low frame rates until that is
  settled.
* **No BIOS files are shipped.** Some PS1 and Neo Geo Pocket games need one in
  `/opt/nocturne/bios`. Copy your own dump there.
* **No gamepad navigation in the Nocturne screens.** The library screen uses a
  keyboard or a mouse; RetroArch itself reads the controller.
* **No box art, no scraping, no netplay.** The library reads local files only.

## Design limits

* **Shared memory.** 8 GiB is one pool. Setting `vram.txt` to 1024 gives Linux
  about 6.9 GiB; 2048 leaves 5.9 GiB. A heavy browser plus a compile will swap.
* **No secure boot, no signed modules.** The loader path bypasses the console's
  own verification; nothing here adds a new chain of trust.
* **No suspend/resume.** The platform glue has no reliable S3 on this hardware;
  the desktop does not offer it.
* **No HDR, no 4K on Slim.** HDMI 1.4 and the Slim GPU output limit the display
  path.
* **X11, not Wayland.** The PS4 trees are validated around Xorg and Mesa GLX;
  a wlroots compositor is possible but unproven here.
* **Single-user design.** One desktop user (`nocturne`) with passwordless sudo.

## Legal and account risks

* Jailbreaking and homebrew can end PlayStation Network access for the console.
* The console warranty does not survive this.
* OrbisOS data on the internal drive can be destroyed by an internal install.
* Kernel and loader licences belong to their projects; this tree only supplies
  its own scripts, configuration and desktop code.

## What would count as proof

A boot log from your console with `nocturne.debug=1`, `dmesg` from the running
system, `xrandr --query`, `lsmod`, `ip addr`, `aplay -l` and a thermal reading
under load. Until those exist, this is a buildable, documented project — not a
proven operating system.
