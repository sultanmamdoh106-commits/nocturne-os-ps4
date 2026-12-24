# Hardware: PlayStation 4 Slim

## What the machine is

| Part | Detail |
|---|---|
| APU | AMD "Liverpool": 8 Jaguar x86-64 cores at 1.6 GHz, GCN 1.0 GPU with 18 compute units |
| Memory | 8 GiB GDDR5, shared by CPU and GPU (one pool, not two) |
| Storage | One internal 2.5" SATA drive, USB 3.0 ports on the front (2x) |
| Display | HDMI 1.4 only, no DisplayPort, no VGA |
| Network | Gigabit Ethernet; Wi-Fi and Bluetooth from a soldered combo chip |
| Audio | HDMI audio, no optical output on the Slim |
| Input | USB and Bluetooth; DualShock 4 is a standard HID gamepad |
| Firmware | OrbisOS; this project targets 9.00 |

## This console (confirmed)

Read from Settings → System Information on the target machine:

| Field | Value |
|---|---|
| System software | 9.00, running a HEN |
| Homebrew enabler | GoldHEN 2.4b18.6 |
| Southbridge | **Belize B0 (0x20200)** |
| Network | LAN 192.168.100.10 reachable (WebKit payload and FTP possible) |

Consequence: use the **Belize** kernel branch (`aeolia-belize/7.0.8-Stable`),
not the Baikal branch. `config/nocturne.conf` is already set that way.

## Revisions you must identify

Slim covers three model families, and they are **not** identical for Linux:

* `CUH-2000` — first Slim.
* `CUH-2100` — minor board revision.
* `CUH-2200` — later revision, `CUH-2215B`/`CUH-2216A` are common in the field.

The deciding part is the **southbridge**:

| Southbridge | Linux kernel support | Notes |
|---|---|---|
| Baikal | good on 7.x PS4 trees, also 5.4 LTS | best supported today; most Slims |
| Belize | good | appears on some `CUH-2216A` units |
| Aeolia | good but older | Phat only, not a Slim |

Check the console itself: **Settings → System Information**. The southbridge is
listed there. Do not guess from the model number alone — the community console
tables show both Baikal and Belize on Slim boards.

The Wi-Fi/BT chip also differs: MediaTek MT7668 on Baikal boards, Marvell
88W8897 on some Belize boards. A kernel built for one will not drive the other.

## Consequences for Nocturne OS

* `config/kernel/ps4-slim.fragment` is shared by both southbridges. The
  difference is the kernel **branch**: this console reports Belize B0, so the
  build uses `aeolia-belize/7.0.8-Stable`. A Baikal console would use
  `baikal/7.0.8-Stable`. The build script lists every fragment symbol the tree
  rejects.
* Unified memory means `vram.txt` decides the split. 1024 MiB VRAM leaves about
  6.9 GiB for Linux and the desktop. That is enough for a browser, a terminal
  and a compiler; it is not enough for a modern Electron application.
* The internal drive is where OrbisOS lives. Writing the root filesystem there
  destroys the console's own data. External USB is the safe default.
