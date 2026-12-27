"""Read lighting-relevant BSP metadata without changing the map or installation."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import struct


def inspect(path):
    raw = path.read_bytes()
    if raw[:4] != b"VBSP":
        raise ValueError("Not a Source VBSP file")
    version = struct.unpack_from("<i", raw, 4)[0]
    lumps = [struct.unpack_from("<4i", raw, 8 + i * 16) for i in range(64)]
    offset, size, _, fourcc = lumps[0]
    entity_data = raw[offset:offset + size]
    if fourcc or entity_data.startswith(b"LZMA"):
        raise ValueError("Compressed entity lump is outside this inspector's scope")
    entities = [dict(re.findall(r'"([^"\n]*)"\s*"([^"\n]*)"', body))
                for body in re.findall(r"\{([^{}]*)\}", entity_data.decode("ascii"))]
    classes = Counter(entity.get("classname", "") for entity in entities)
    relevant = {"worldspawn", "light_environment", "env_sun", "env_skypaint",
                "shadow_control", "env_fog_controller", "env_tonemap_controller"}
    faces = {}
    for name, index in [("FACES", 7), ("FACES_HDR", 58)]:
        face_offset, face_length, face_version, face_fourcc = lumps[index]
        if face_fourcc or face_length % 56:
            faces[name] = {"error": "Unexpected or compressed dface_t layout"}
            continue
        style_counts = Counter()
        for start in range(face_offset, face_offset + face_length, 56):
            if struct.unpack_from("<i", raw, start + 20)[0] < 0:
                continue
            style_counts.update(style for style in raw[start + 16:start + 20] if style != 255)
        faces[name] = {"version": face_version, "faces": face_length // 56,
                       "lit_face_style_counts": dict(sorted(style_counts.items()))}
    return {
        "path": str(path.resolve()),
        "size_bytes": len(raw),
        "sha256": hashlib.sha256(raw).hexdigest(),
        "bsp_version": version,
        "map_revision": struct.unpack_from("<i", raw, 1032)[0],
        "entities": len(entities),
        "relevant_entities": [entity for entity in entities
                              if entity.get("classname") in relevant],
        "light_class_counts": {key: value for key, value in sorted(classes.items())
                               if "light" in key or key in relevant},
        "faces": faces,
        "lighting_lumps": {name: {"length": lumps[index][1], "version": lumps[index][2]}
                           for name, index in [("LIGHTING", 8), ("WORLDLIGHTS", 15),
                                               ("LIGHTING_HDR", 53), ("WORLDLIGHTS_HDR", 54)]},
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bsp", type=Path)
    args = parser.parse_args()
    print(json.dumps(inspect(args.bsp), ensure_ascii=False, indent=2))
