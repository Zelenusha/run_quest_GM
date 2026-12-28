"""Run pure Lua 5.1 regression tests and compile every first-party Lua file."""
from pathlib import Path
import json
from lupa.lua51 import LuaRuntime, lua_type

ROOT = Path(__file__).resolve().parents[1]
lua = LuaRuntime(unpack_returned_tuples=True)
compile_lua = lua.eval("function(s,n) local f,e=loadstring(s,n); return f~=nil,e end")
paths = sorted((ROOT / "gamemodes").rglob("*.lua"))
paths += sorted((ROOT / "experiments").rglob("*.lua"))
paths += sorted((ROOT / "tests/integration").rglob("*.lua"))
paths = [p for p in paths if "local_sources" not in p.parts]
for path in paths:
    ok, err = compile_lua(path.read_text(encoding="utf-8-sig"), str(path.relative_to(ROOT)))
    assert ok, err
print(f"Lua 5.1 syntax: {len(paths)} files OK")
lua.globals().read_source = lambda name: (ROOT / name).read_text(encoding="utf-8-sig")
lua.execute((ROOT / "tests/test_round.lua").read_text(encoding="utf-8"))
lua.execute((ROOT / "tests/test_equipment.lua").read_text(encoding="utf-8"))

def from_lua(value):
    if lua_type(value) != "table":
        return value
    keys = list(value.keys())
    if all(isinstance(k, int) for k in keys) and set(keys) == set(range(1, len(keys) + 1)):
        return [from_lua(value[i]) for i in range(1, len(keys) + 1)]
    return {str(k): from_lua(value[k]) for k in keys}

def to_lua(value):
    if isinstance(value, dict):
        return lua.table_from({k: to_lua(v) for k, v in value.items()})
    if isinstance(value, list):
        return lua.table_from([to_lua(v) for v in value])
    return value

def decode_json(value):
    try:
        return to_lua(json.loads(value))
    except (ValueError, TypeError):
        return None

lua.globals().json_encode = lambda value: json.dumps(from_lua(value), ensure_ascii=False)
lua.globals().json_decode = decode_json
lua.execute((ROOT / "tests/test_config.lua").read_text(encoding="utf-8"))
lua.execute((ROOT / "tests/test_runtime.lua").read_text(encoding="utf-8"))
lua.execute((ROOT / "tests/test_lighting.lua").read_text(encoding="utf-8"))
lua.execute((ROOT / "tests/test_monster_catalog.lua").read_text(encoding="utf-8"))
lua.execute((ROOT / "tests/test_monster_runtime.lua").read_text(encoding="utf-8"))
