"""Generate synthetic stored RAR fixtures with real PNG pixels, using stdlib only.

Original fixture generator and pixels, under the repository license. No RAR
compression code, proprietary tools, external images or fonts are used.
RAR5 block layout: https://www.rarlab.com/technote.htm
RAR4 uses the same stored-header layout as sample-rar4.rar in this directory.
"""

import hashlib
from pathlib import Path
import struct
import zlib


def crc(data):
    return struct.pack("<I", zlib.crc32(data))


def png(width, height, rgb):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    pixels = (b"\0" + bytes(rgb) * width) * height
    return (b"\x89PNG\r\n\x1a\n" +
            chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)) +
            chunk(b"IDAT", zlib.compress(pixels)) + chunk(b"IEND", b""))


def vint(number):
    output = bytearray()
    while number >= 128:
        output.append((number & 127) | 128)
        number >>= 7
    output.append(number)
    return bytes(output)


def rar4(files):
    def header(kind, flags, fields):
        data = struct.pack("<BHH", kind, flags, 7 + len(fields)) + fields
        return crc(data)[:2] + data

    archive = b"Rar!\x1a\x07\0" + header(0x73, 0, b"\0" * 6)
    for name, data in files:
        encoded = name.encode("ascii")
        fields = (struct.pack("<IIB", len(data), len(data), 2) + crc(data) +
                  struct.pack("<IBBHI", 0, 20, 0x30, len(encoded), 0x20) + encoded)
        archive += header(0x74, 0x8000, fields) + data
    return archive + header(0x7B, 0, b"")


def rar5(files):
    def header(data):
        sized = vint(len(data)) + data
        return crc(sized) + sized

    archive = b"Rar!\x1a\x07\x01\0" + header(b"\x01\0\0")
    for name, data in files:
        encoded = name.encode("ascii")
        # File block with data, CRC32, store method, Windows host, UTF-8 name.
        fields = (b"\x02\x02" + vint(len(data)) + b"\x04" + vint(len(data)) +
                  b"\0" + crc(data) + b"\0\0" + vint(len(encoded)) + encoded)
        archive += header(fields) + data
    return archive + header(b"\x05\x04\0")


if __name__ == "__main__":
    files = [
        ("10.png", png(8, 10, (0, 0, 255))),
        ("2.png", png(6, 8, (0, 255, 0))),
        ("1.png", png(4, 6, (255, 0, 0))),
    ]
    root = Path(__file__).parent
    for version, build in ((4, rar4), (5, rar5)):
        target = root / f"image-rar{version}.rar"
        target.write_bytes(build(files))
        print(target.name, hashlib.sha256(target.read_bytes()).hexdigest())
    for name, data in files:
        print(name, hashlib.sha256(data).hexdigest())
