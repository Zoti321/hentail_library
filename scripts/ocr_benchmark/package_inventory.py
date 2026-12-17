"""Export local package/native size and ELF alignment facts without extracting files."""

import argparse
import hashlib
import json
from pathlib import Path
import struct
import zipfile


def elf_segments(data):
    if data[:4] != b"\x7fELF":
        return None
    bits, order = data[4], data[5]
    if bits not in (1, 2) or order not in (1, 2):
        raise ValueError("Unsupported ELF encoding")
    endian = "<" if order == 1 else ">"
    if bits == 2:
        offset = struct.unpack_from(endian + "Q", data, 32)[0]
        size, count = struct.unpack_from(endian + "HH", data, 54)
        layout = endian + "IIQQQQQQ"
    else:
        offset = struct.unpack_from(endian + "I", data, 28)[0]
        size, count = struct.unpack_from(endian + "HH", data, 42)
        layout = endian + "IIIIIIII"
    required = struct.calcsize(layout)
    if size < required or offset + size * count > len(data):
        raise ValueError("Truncated ELF program headers")
    segments = []
    for index in range(count):
        values = struct.unpack_from(layout, data, offset + index * size)
        if values[0] != 1:  # PT_LOAD
            continue
        file_offset, address, alignment = (
            (values[2], values[3], values[7])
            if bits == 2 else (values[1], values[2], values[7])
        )
        segments.append({
            "offset": file_offset, "virtual_address": address,
            "alignment": alignment,
            "compatible_16k": alignment >= 16384
            and alignment & (alignment - 1) == 0
            and (address - file_offset) % 16384 == 0,
        })
    return segments


def describe(name, data, compressed_bytes=None, payload_offset=None):
    segments = elf_segments(data)
    return {
        "path": name, "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "compressed_bytes": compressed_bytes,
        "zip_payload_offset": payload_offset,
        "zip_payload_aligned_16k": None if payload_offset is None
        else payload_offset % 16384 == 0,
        "elf_load_segments": segments,
        "elf_compatible_16k": None if segments is None
        else bool(segments) and all(s["compatible_16k"] for s in segments),
    }


def inventory(path):
    path = Path(path).resolve(strict=True)
    if path.is_dir():
        files = [describe(str(p.relative_to(path)), p.read_bytes())
                 for p in sorted(path.rglob("*")) if p.is_file()]
        return {"kind": "directory", "bytes": sum(f["bytes"] for f in files),
                "files": files}
    data = path.read_bytes()
    result = describe(path.name, data)
    if zipfile.is_zipfile(path):
        native = []
        with zipfile.ZipFile(path) as archive:
            for entry in archive.infolist():
                if entry.is_dir() or not entry.filename.endswith((".so", ".dll", ".dylib")):
                    continue
                start = entry.header_offset
                if data[start:start + 4] != b"PK\x03\x04":
                    raise ValueError("Invalid ZIP local header")
                name_size, extra_size = struct.unpack_from("<HH", data, start + 26)
                # Compressed libraries are extracted at installation: ZIP page
                # alignment is relevant only to stored (directly mapped) entries.
                payload = start + 30 + name_size + extra_size
                native.append(describe(
                    entry.filename, archive.read(entry), entry.compress_size,
                    payload if entry.compress_type == zipfile.ZIP_STORED else None,
                ))
        result.update(kind="archive", native_libraries=native,
                      native_uncompressed_bytes=sum(f["bytes"] for f in native))
    else:
        result["kind"] = "file"
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", nargs="+", type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    result = {
        "schema_version": 1,
        "scope": "File bytes, archive native entries and ELF PT_LOAD facts; not installed size or runtime acceptance",
        "artifacts": [inventory(path) for path in args.inputs],
    }
    # Refuse to replace earlier measurements; no inputs are modified/extracted.
    with args.output.open("x", encoding="utf-8") as target:
        json.dump(result, target, ensure_ascii=False, indent=2)
        target.write("\n")


if __name__ == "__main__":
    main()
