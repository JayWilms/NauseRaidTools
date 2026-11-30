from pathlib import Path
from lupa.lua54 import LuaRuntime
root = Path(__file__).resolve().parent.parent
p = root/'qa/window_refresh_idle.lua'
LuaRuntime(unpack_returned_tuples=True).execute(p.read_text(encoding='utf-8'), root.as_posix(), name='@'+p.as_posix())
