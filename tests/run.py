"""Run pure Lua 5.1 regression tests and compile every first-party Lua file."""
from pathlib import Path
from lupa.lua51 import LuaRuntime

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
