from pathlib import Path
from lupa.lua54 import LuaRuntime
from lupa.lua51 import LuaRuntime as ClientLua
root=Path(__file__).resolve().parent.parent
for name in ['SettingsUI','UI','WindowLayouts']:
    ClientLua().execute('assert(loadstring(...))',(root/'NauseRaidTools'/f'{name}.lua').read_text(encoding='utf-8'))
p=root/'qa/settings_save_prompt.lua'
LuaRuntime(unpack_returned_tuples=True).execute(p.read_text(encoding='utf-8'),root.as_posix(),name='@'+p.as_posix())
