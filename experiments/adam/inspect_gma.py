"""Read a local GMA and optionally extract only Lua files for API research.

No game files are modified. Models, sounds, materials and other payloads are
never extracted. Extracted third-party sources are local research artifacts.
"""

import argparse
import json
from pathlib import Path
import struct
import zlib


def read_exact(stream, length):
    value = stream.read(length)
    if len(value) != length:
        raise ValueError("Truncated GMA")
    return value


def read_string(stream):
    value = bytearray()
    while True:
        byte = read_exact(stream, 1)
        if byte == b"\0":
            return value.decode("utf-8", errors="replace")
        value.extend(byte)


def inspect(source, destination=None, includes=()):
    with source.open("rb") as stream:
        if read_exact(stream, 4) != b"GMAD":
            raise ValueError("Expected GMAD archive")
        version = read_exact(stream, 1)[0]
        steam_id, timestamp = struct.unpack("<QQ", read_exact(stream, 16))
        required = []
        if version > 1:
            while True:
                item = read_string(stream)
                if not item:
                    break
                required.append(item)
        metadata = {
            "source": str(source),
            "version": version,
            "steam_id": str(steam_id),
            "timestamp": timestamp,
            "required": required,
            "title": read_string(stream),
            "description": read_string(stream),
            "author": read_string(stream),
            "addon_version": struct.unpack("<I", read_exact(stream, 4))[0],
        }
        entries = []
        while True:
            index = struct.unpack("<I", read_exact(stream, 4))[0]
            if not index:
                break
            name = read_string(stream)
            size, crc = struct.unpack("<QI", read_exact(stream, 12))
            entries.append({"index": index, "name": name, "size": size, "crc32": crc})
        offset = stream.tell()
        lua_entries = []
        for entry in entries:
            if entry["name"].lower().endswith(".lua"):
                lua_entries.append(entry)
                if destination and entry["name"] in includes:
                    target = (destination / entry["name"]).resolve()
                    target.relative_to(destination.resolve())
                    stream.seek(offset)
                    content = read_exact(stream, entry["size"])
                    if zlib.crc32(content) != entry["crc32"]:
                        raise ValueError("CRC mismatch: " + entry["name"])
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(content)
            offset += entry["size"]
        metadata["entry_count"] = len(entries)
        metadata["lua_entries"] = lua_entries
        metadata["extracted_lua"] = [entry["name"] for entry in lua_entries if entry["name"] in includes]
        if destination:
            destination.mkdir(parents=True, exist_ok=True)
            (destination / "gma_metadata.json").write_text(
                json.dumps(metadata, ensure_ascii=False, indent=2), encoding="utf-8"
            )
        return metadata


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--extract-lua", type=Path)
    parser.add_argument("--include", action="append", default=[], help="Exact Lua archive path to extract; repeat as needed")
    args = parser.parse_args()
    if args.extract_lua and not args.include:
        parser.error("--extract-lua requires explicit --include paths")
    print(json.dumps(inspect(args.archive, args.extract_lua, args.include), ensure_ascii=False, indent=2))
