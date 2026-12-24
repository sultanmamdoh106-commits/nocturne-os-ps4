# Validation

`make validate` runs `tools/verify.py`. Its latest output is written to
`dist/VALIDATION.txt` and is the authoritative record for a given checkout.

## What is checked automatically

| Check | Method | Failure means |
|---|---|---|
| Project layout | required files present | a component is missing from the delivery |
| Shell syntax | `bash -n` on every `*.sh` | a build script cannot start |
| Python syntax | `py_compile` on every `*.py` | a desktop app cannot load |
| Configuration | `config/nocturne.conf` keys parse and are non-empty | a script gets an empty path |
| Boot arguments | `root=LABEL=` matches `ROOT_LABEL`, `console=tty0` present, `panic=` present | the initramfs cannot find the root, or a panic hangs silently |
| `vram.txt` | value is one the loader accepts | the loader ignores the file |
| Kernel fragment | every line matches the Kconfig syntax, no symbol set twice, `BLK_DEV_INITRD=y` present | kconfig misbehaves or the initramfs is not loadable |
| App registry | JSON parses, every `exec` target exists | the panel and launcher have a dead entry |
| Theme | braces balance | GTK throws the CSS away |
| Initramfs | gzip integrity, cpio parses, `/init` executable, device nodes present | the kernel would panic at "no init found" |
| Host tools | reports present/missing tools | a later step will fail early and clearly |

## What it cannot check

* Kernel compilation, because `bc`, `flex`, `bison` and OpenSSL headers are not on
  this host.
* Root filesystem build, because Buildroot needs hours and a full toolchain.
* Anything visual, because there is no GPU, no X server and no PyGObject here.
* Anything on the console.

## Manual checks to run on the console

```sh
uname -a                                    # kernel version and build date
dmesg | grep -Ei 'amdgpu|snd|mt7668|ahci'    # drivers bound
xrandr --query                              # display mode
ip addr; iw dev                             # network
aplay -l                                    # audio devices
cat /sys/class/thermal/thermal_zone*/temp   # sensors
lsusb; ls /dev/input/                       # USB and DualShock 4
```

Send the output back into this project so that `08-LIMITATIONS.md` can shrink.
