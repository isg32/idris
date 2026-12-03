"""Fails if anything in the app needs a newer macOS than it supports.

Reads the minimum macOS of every Intel (x86_64) program and library in the
app (LC_BUILD_VERSION or LC_VERSION_MIN_MACOSX), which is what decides
whether an older macOS will load it. Used by macos/build_dmg.sh.

Usage: python3 check_min_macos.py Idris.app [max, default 12.0]
"""
import os
import struct
import sys

X86_64 = 0x01000007


def version(v):
    return (v >> 16, (v >> 8) & 0xFF)


def minimum(data, off):
    """The x86_64 slice's minimum macOS at [off], or None if there's none."""
    if struct.unpack_from("<I", data, off)[0] != 0xFEEDFACF:
        return None
    cpu, _, _, ncmds = struct.unpack_from("<IIII", data, off + 4)
    if cpu != X86_64:
        return None
    p = off + 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, p)
        if cmd == 0x32:  # LC_BUILD_VERSION: platform, minos
            return version(struct.unpack_from("<I", data, p + 12)[0])
        if cmd == 0x24:  # LC_VERSION_MIN_MACOSX: version
            return version(struct.unpack_from("<I", data, p + 8)[0])
        p += size
    return None


def slices(data):
    magic = struct.unpack_from(">I", data, 0)[0] if len(data) >= 8 else 0
    if magic == 0xCAFEBABE:  # universal
        n = struct.unpack_from(">I", data, 4)[0]
        return [struct.unpack_from(">IIIII", data, 8 + 20 * i)[2] for i in range(n)]
    return [0]


def main():
    app = sys.argv[1]
    limit = tuple(int(x) for x in (sys.argv[2] if len(sys.argv) > 2 else "12.0").split("."))
    checked, intel, bad = 0, 0, []
    for root, _, files in os.walk(app):
        for name in files:
            path = os.path.join(root, name)
            if os.path.islink(path):
                continue
            with open(path, "rb") as f:
                head = f.read(4)
                if head not in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe"):
                    continue
                data = head + f.read()
            checked += 1
            found = [m for m in (minimum(data, o) for o in slices(data)) if m]
            if not found:
                bad.append((path, "no Intel code"))
                continue
            intel += 1
            for m in found:
                if m > limit:
                    bad.append((path, "needs macOS %d.%d" % m))
    for path, why in bad:
        print("%s: %s" % (os.path.relpath(path, app), why))
    print("%d programs and libraries, %d with Intel code, all for macOS %d.%d or older: %s"
          % (checked, intel, limit[0], limit[1], "no" if bad else "yes"))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
