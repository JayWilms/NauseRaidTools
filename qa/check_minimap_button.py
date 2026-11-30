from pathlib import Path
from lupa.lua54 import LuaRuntime
from lupa.lua51 import LuaRuntime as ClientLua
root=Path(__file__).resolve().parent.parent
ClientLua().execute('assert(loadstring(...))',(root/'NauseRaidTools/MinimapButton.lua').read_text(encoding='utf-8'))
p=root/'qa/minimap_button.lua'
LuaRuntime(unpack_returned_tuples=True).execute(p.read_text(encoding='utf-8'),root.as_posix(),name='@'+p.as_posix())

toc=(root/'NauseRaidTools/NauseRaidTools.toc').read_text(encoding='utf-8')
for field,callback in {
    'AddonCompartmentFunc':'NauseRaidTools_OnAddonCompartmentClick',
    'AddonCompartmentFuncOnEnter':'NauseRaidTools_OnAddonCompartmentEnter',
    'AddonCompartmentFuncOnLeave':'NauseRaidTools_OnAddonCompartmentLeave',
}.items():
    assert toc.count('## '+field+': '+callback)==1, field
icon=next(line.split(': ',1)[1] for line in toc.splitlines() if line.startswith('## IconTexture: '))
assert (root/'NauseRaidTools'/Path(*icon.split(chr(92))[3:])).is_file(), icon
