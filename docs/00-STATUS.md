# Project status — Nocturne OS 0.9.0 "Belize"

Target: Sony PlayStation 4 Slim, firmware 9.00 with a HEN (GoldHEN 2.4b18.6),
southbridge Belize B0 (0x20200). Nothing in this project was run
on a physical console. The table below says exactly what exists in this
delivery and what it was checked against.

| Component | In this delivery | Checked how | State |
|---|---|---|---|
| Branding, configuration, documentation | source | read, cross-checked | complete |
| Initramfs `init` (C, PID 1) | source, compiled static | `gcc -static -Wall -Wextra`, archive check | compiled, not run on hardware |
| Initramfs image `dist/initramfs.cpio.gz` | built | gzip integrity, cpio structure, `/init` mode | built, not booted |
| Kernel config fragment | source | symbol parse, duplicate check | complete, not applied to a tree here |
| Kernel `bzImage` | **not built** | — | needs a host with `bc`, `flex`, `bison`, OpenSSL headers and ~1 h |
| Root filesystem | build scripts only | `bash -n`, symbol check logic | **not built** (Buildroot needs a full host toolchain) |
| Desktop session and apps | source | `py_compile`, theme/registry checks | syntax-valid, **not displayed** |
| PS4 loader payload | **not included** | — | third-party, firmware-specific; download it yourself |
| ISO image | **not applicable** | — | PS4 does not boot from an ISO; it boots from `bzImage` + `initramfs.cpio.gz` through the loader |

## What needs the console

Every item below can only be answered on real hardware:

1. Loader handoff on firmware 9.00 with your console's southbridge.
2. HDMI output, resolution and GPU modesetting (`amdgpu` on GCN 1.0).
3. Wi-Fi and Bluetooth (MT7668 or Marvell 88W8897, depending on the revision).
4. Thermal behaviour under sustained load and fan response.
5. USB 3.0 storage reliability and boot from the internal drive.
6. Audio over HDMI and the analogue/USB path.
7. DualShock 4 input outside RetroArch.
8. Any long-run stability claim.

See `08-LIMITATIONS.md` before you install anything.
