from pathlib import Path
from lupa.lua51 import LuaRuntime as ClientLua
from lupa.lua54 import LuaRuntime
root=Path(__file__).resolve().parent.parent
for name in ['AssignmentAutoFill','AssignmentReplacements','BulkBlessings','KickRotations','PrePullCheck','RaidHelperImport']:
    ClientLua().execute('assert(loadstring(...))',(root/'NauseRaidTools'/f'{name}.lua').read_text(encoding='utf-8'))
for name in ['raid_helper_import','assignment_roster','kick_rotations','assignment_auto_fill','bulk_blessings','pre_pull_check']:
    p=root/'qa'/f'{name}.lua'
    LuaRuntime(unpack_returned_tuples=True).execute(p.read_text(encoding='utf-8'),root.as_posix(),name='@'+p.as_posix())
