from pathlib import Path
from lupa.lua54 import LuaRuntime
from lupa.lua51 import LuaRuntime as ClientLua
root=Path(__file__).resolve().parent.parent
source=root/'NauseRaidTools'
client=ClientLua()
for line in (source/'NauseRaidTools.toc').read_text(encoding='utf-8').splitlines():
    if line.endswith('.lua'):
        client.execute('assert(loadstring(...))',(source/line).read_text(encoding='utf-8'))
p=root/'qa/ui_streamlining.lua'
LuaRuntime(unpack_returned_tuples=True).execute(p.read_text(encoding='utf-8'),root.as_posix(),name='@'+p.as_posix())
