#!/usr/bin/env python3
"""Build galaga.rom (43,008 bytes, Midway Set 1) from YOUR OWN MAME files. No ROM data is in this repository.

  python3 make_galaga_rom.py [-o galaga.rom] SOURCE [SOURCE ...]

SOURCE is a zip, a folder or a single ROM file; give as many as you need, for example
  python3 make_galaga_rom.py galaga.zip namco51.zip namco54.zip

Files are found by CRC32, never by name, because MAME's names and folders change between versions.
The finished image must have the MD5 of the MiSTer MRA "Galaga (Midway, Set 1)"; otherwise nothing is written.
"""
import argparse, hashlib, os, sys, tempfile, zipfile, zlib

MD5 = "3b0a45f542babfaa58e4298cab488fb6"
# (offset, size, CRC32, usual name, what it is, zip it usually comes in)
PARTS = [
    (0x0000, 4096, 0x3EF0B053, "3200a.bin", "CPU 1", "galaga.zip (merged) or galagamw.zip"),
    (0x1000, 4096, 0x1B280831, "3300b.bin", "CPU 1", "galaga.zip (merged) or galagamw.zip"),
    (0x2000, 4096, 0x16233D33, "3400c.bin", "CPU 1", "galaga.zip (merged) or galagamw.zip"),
    (0x3000, 4096, 0x0AAF5C23, "3500d.bin", "CPU 1", "galaga.zip (merged) or galagamw.zip"),
    (0x4000, 4096, 0xBC556E76, "3600e.bin", "CPU 2", "galaga.zip (merged) or galagamw.zip"),
    (0x5000, 4096, 0xB07F0AA4, "3700g.bin", "CPU 3", "galaga.zip (merged) or galagamw.zip"),
    (0x6000, 4096, 0xAD447C80, "2800l.bin / gg1_11.4d", "sprites", "galaga.zip"),
    (0x7000, 4096, 0xDD6F1AFC, "2700k.bin / gg1_10.4f", "sprites", "galaga.zip"),
    (0x8000, 4096, 0x58B2F47C, "2600j.bin / gg1_9.4l", "characters", "galaga.zip"),
    (0x9000, 4096, 0x58B2F47C, "2600j.bin / gg1_9.4l", "characters", "galaga.zip"),
    (0xA000, 1024, 0xC2F57EF8, "51xx.bin", "coins and controls MCU", "namco51.zip"),
    (0xA400, 1024, 0xEE7357E0, "54xx.bin", "explosion sound MCU", "namco54.zip"),
]
SIZE = PARTS[-1][0] + PARTS[-1][1]
WANTED = {(size, crc) for _, size, crc, *_ in PARTS}
SIZES = {size for size, _ in WANTED}


def files_of(source):
    """Yield (data) of every file in SOURCE that has a size we want."""
    if os.path.isdir(source):
        for folder, _, names in sorted(os.walk(source)):
            for name in sorted(names):
                yield from files_of(os.path.join(folder, name))
    elif zipfile.is_zipfile(source):
        with zipfile.ZipFile(source) as z:
            for info in z.infolist():
                if (info.file_size, info.CRC) in WANTED:
                    yield z.read(info)      # read() checks the CRC of the unpacked data
    elif os.path.getsize(source) in SIZES:
        with open(source, "rb") as f:
            yield f.read()


def collect(sources):
    found = {}
    for source in sources:
        for data in files_of(source):
            found.setdefault((len(data), zlib.crc32(data)), data)
    return found


def missing_parts(found):
    seen, out = set(), []
    for part in PARTS:
        key = (part[1], part[2])
        if key not in found and key not in seen:
            seen.add(key)
            out.append(part)
    return out


def build(found, fill_missing=False):
    img = bytearray(b"\0" * SIZE)
    for offset, size, crc, *_ in PARTS:
        data = found.get((size, crc))
        if data is None:
            if fill_missing:
                continue
            raise KeyError(f"{crc:08x}")
        img[offset:offset + size] = data
    return bytes(img)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("sources", nargs="+", metavar="SOURCE")
    ap.add_argument("-o", "--output", default="galaga.rom")
    ap.add_argument("--incomplete-for-simulation", action="store_true",
                    help="write zeros for missing files; NOT usable on the machine")
    a = ap.parse_args(argv)

    for s in a.sources:
        if not os.path.exists(s):
            sys.exit(f"make_galaga_rom: {s} does not exist")
    try:
        found = collect(a.sources)
    except (zipfile.BadZipFile, RuntimeError, NotImplementedError, zlib.error) as e:
        sys.exit(f"make_galaga_rom: cannot read a zip: {e}")

    missing = missing_parts(found)
    if missing:
        print("make_galaga_rom: these files are not in what you gave me:", file=sys.stderr)
        for _, size, crc, name, use, where in missing:
            print(f"  {name:24} CRC32 {crc:08x}  {size} bytes  {use}; usually in {where}", file=sys.stderr)
        if not a.incomplete_for_simulation:
            sys.exit("No file written. Add the zips that hold them to the command and run it again.")

    img = build(found, fill_missing=a.incomplete_for_simulation)
    md5 = hashlib.md5(img).hexdigest()
    if not missing and md5 != MD5:
        sys.exit(f"make_galaga_rom: the image's MD5 is {md5}, expected {MD5}. No file written.")

    folder = os.path.dirname(os.path.abspath(a.output))
    fd, tmp = tempfile.mkstemp(dir=folder)
    with os.fdopen(fd, "wb") as f:
        f.write(img)
    os.chmod(tmp, 0o644)       # mkstemp makes it private
    os.replace(tmp, a.output)
    print(f"make_galaga_rom: {a.output}, {len(img)} bytes, MD5 {md5}" +
          (" -- INCOMPLETE, for simulation only" if missing else " (matches the MRA)"))


if __name__ == "__main__":
    main()
