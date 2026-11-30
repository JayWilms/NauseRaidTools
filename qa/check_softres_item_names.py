from pathlib import Path
from lupa.lua54 import LuaRuntime
from lupa.lua51 import LuaRuntime as ClientLua
root=Path(__file__).resolve().parent.parent
syntax=ClientLua()
for name in ['UIComponents','SharedLootUI','SharedLoot','SharedTimer','Catalogue','TestMode']:
    syntax.execute('assert(loadstring(...))',(root/'NauseRaidTools/SoftRes'/f'{name}.lua').read_text(encoding='utf-8'))
p=root/'qa/softres_item_names.lua'
LuaRuntime(unpack_returned_tuples=True).execute(p.read_text(encoding='utf-8'),root.as_posix(),name='@'+p.as_posix())
