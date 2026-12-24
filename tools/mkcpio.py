#!/usr/bin/env python3
"""Create or inspect a POSIX cpio "newc" archive (initramfs format).

This is a dependency-free replacement for `cpio`, which is not installed on
every build machine. Modes:
  mkcpio.py create --root DIR --out FILE [--node SPEC ...]
  mkcpio.py list FILE
A node spec is "PATH,TYPE,MAJOR,MINOR,MODE" with TYPE one of c (char), b (block)
or p (fifo), for device nodes that cannot exist on some build hosts.
"""
import argparse
import os
import stat
import struct
import sys

TRAILER = "TRAILER!!!"


def _pad4(n):
    return (4 - (n % 4)) % 4


def _header(name, ino, mode, uid, gid, nlink, mtime, size, devmajor, devminor, rmajor, rminor):
    namesize = len(name) + 1
    fields = (
        "070701",
        "%08X" % ino,
        "%08X" % mode,
        "%08X" % uid,
        "%08X" % gid,
        "%08X" % nlink,
        "%08X" % mtime,
        "%08X" % size,
        "%08X" % devmajor,
        "%08X" % devminor,
        "%08X" % rmajor,
        "%08X" % rminor,
        "%08X" % namesize,
        "%08X" % 0,
    )
    hdr = "".join(fields).encode("ascii") + name.encode("utf-8") + b"\0"
    return hdr + b"\0" * _pad4(len(hdr))


def _entry(out, path_in_archive, st, data=b"", rmajor=0, rminor=0):
    out.write(_header(path_in_archive, st["ino"], st["mode"], 0, 0, st["nlink"],
                      st["mtime"], len(data), 0, 0, rmajor, rminor))
    out.write(data)
    out.write(b"\0" * _pad4(len(data)))


def create(root, out_path, nodes):
    root = os.path.abspath(root)
    if not os.path.isdir(root):
        sys.exit("mkcpio: root directory not found: %s" % root)
    ino = 300000
    mtime = 1700000000
    with open(out_path, "wb") as out:
        def walk(directory):
            nonlocal ino
            entries = sorted(os.scandir(directory), key=lambda e: e.name)
            # Directory entries first so that parents exist in the image.
            for entry in entries:
                if entry.is_symlink():
                    continue
                if entry.is_dir():
                    ino += 1
                    st = {"ino": ino, "mode": stat.S_IFDIR | 0o755, "nlink": 2, "mtime": mtime}
                    rel = os.path.relpath(entry.path, root).replace(os.sep, "/")
                    _entry(out, "." if rel == "." else rel, st)
            for entry in entries:
                rel = os.path.relpath(entry.path, root).replace(os.sep, "/")
                if entry.is_symlink():
                    ino += 1
                    target = os.readlink(entry.path).encode()
                    st = {"ino": ino, "mode": stat.S_IFLNK | 0o777, "nlink": 1, "mtime": mtime}
                    _entry(out, rel, st, target)
                elif entry.is_dir():
                    walk(entry.path)
                elif entry.is_file():
                    ino += 1
                    info = entry.stat()
                    mode = stat.S_IFREG | (stat.S_IMODE(info.st_mode) & 0o777)
                    st = {"ino": ino, "mode": mode, "nlink": 1, "mtime": mtime}
                    with open(entry.path, "rb") as fh:
                        data = fh.read()
                    _entry(out, rel, st, data)
        walk(root)
        for spec in nodes:
            parts = spec.split(",")
            if len(parts) != 5:
                sys.exit("mkcpio: bad node spec %r (want PATH,TYPE,MAJOR,MINOR,MODE)" % spec)
            path, kind, major, minor, mode = parts
            kind_flag = {"c": stat.S_IFCHR, "b": stat.S_IFBLK, "p": stat.S_IFIFO}[kind]
            if kind_flag == stat.S_IFIFO:
                major = minor = "0"
            ino += 1
            st = {"ino": ino, "mode": kind_flag | int(mode, 8), "nlink": 1, "mtime": mtime}
            _entry(out, path.lstrip("/"), st, b"", int(major), int(minor))
        ino += 1
        st = {"ino": ino, "mode": 0, "nlink": 1, "mtime": mtime}
        _entry(out, TRAILER, st)
        out.write(b"\0" * 512)
    return out_path


def read_archive(path):
    raw = open(path, "rb").read()
    off = 0
    entries = []
    while True:
        if raw[off:off + 6] not in (b"070701", b"070702"):
            raise ValueError("bad cpio magic at offset %d" % off)
        head = raw[off:off + 110].decode("ascii")
        namesize = int(head[94:102], 16)
        size = int(head[54:62], 16)
        mode = int(head[14:22], 16)
        name = raw[off + 110:off + 110 + namesize - 1].decode("utf-8", "replace")
        data_off = off + 110 + namesize
        data_off += _pad4(namesize + 110)
        entries.append({"name": name, "mode": mode, "size": size,
                        "data": raw[data_off:data_off + size]})
        off = data_off + size
        off += _pad4(size)
        if name == TRAILER:
            break
    return entries


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("create")
    c.add_argument("--root", required=True)
    c.add_argument("--out", required=True)
    c.add_argument("--node", action="append", default=[])
    l = sub.add_parser("list")
    l.add_argument("archive")
    args = ap.parse_args()

    if args.cmd == "create":
        create(args.root, args.out, args.node)
        print("mkcpio: wrote %s" % args.out)
    else:
        for entry in read_archive(args.archive):
            kind = stat.S_IFMT(entry["mode"])
            label = {stat.S_IFDIR: "dir", stat.S_IFREG: "file", stat.S_IFLNK: "link",
                     stat.S_IFCHR: "char", stat.S_IFBLK: "block", stat.S_IFIFO: "fifo"}.get(kind, "?")
            print("%-6s %7d  %s" % (label, entry["size"], entry["name"]))
        return 0


if __name__ == "__main__":
    sys.exit(main() or 0)
