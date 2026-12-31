Nause Raid Tools v1.0.10
World of Warcraft: Forever (1.60.1)

Built by the Nause guild for our own raids. Nause Raid Tools brings Loot
Council, Soft Reserve, loot tracking, and raid assignments into one addon.

INSTALL
1. Install through the CurseForge app, or extract the NauseRaidTools folder
   into Interface/AddOns inside your WoW: Forever installation.
2. For a manual install, check that NauseRaidTools.toc is at
   Interface/AddOns/NauseRaidTools/NauseRaidTools.toc.
3. Launch the game. Enable Nause Raid Tools in the AddOns menu and type
   /nrt in chat to open it.

GETTING STARTED
- Raiders: Choose a response when the loot popup appears. Use Assignments
  to check your jobs and the Timer window to see remaining trade time.
- Raid leaders: For a practice run, open Settings > Advanced > Loot Council
  Test. Try it solo, or as the group leader with other NRT users. In the
  test, open Loot and queue the sample drops to start responses.
- Raid leaders: Open Loot Council to review the Master Looter, tick council
  members, edit loot rules and paste Copy Raid Setup for NRT. Review and
  start the raid to open the assignment board with Pre-Pull Check.

FIRST OFFICIAL RELEASE
- NRT combines Loot Council, Soft Reserve, loot tracking, assignments and
  ready checks, with personal tier goals and role-based consumable checks.
- Updated rounded metallic UI, simultaneous automatic award routes, quest/key
  collection without tracking, clickable announcements and distribution prompt.
- All raid members should use v1.0.10 (protocol 24). Update between raids,
  not during an active session. Existing SavedVariables are retained.

Manual Master Loot pauses automatic corpse routing until the loot window closes.

See CHANGELOG.txt for release notes.

REPORTING ISSUES
When reporting a problem, include the addon version, whether you were solo
or grouped, what you were trying to do, and any error text you saw.

See LICENSE.txt for the public distribution notice.

AUTOMATIC ARCHIVING
- Settings > Loot Rules > Collection > Automatic Archiving (enabled by default).
- Confirmed deliveries are archived after two minutes, or after 15 seconds near capacity (35 active items or 70 tracked copies). Pending and uncertain deliveries stay active.
- Archived awards are read-only. Disable automatic archiving if you need more correction time. Manual Archive Completed Loot remains available.
- History retains its existing latest-500 limit, and the session archive journal is bounded. Diagnostics reports an archive that cannot be safely recorded; its loot stays active.
- The compact archive delta requires protocol 24; update every raid member together.

Network optimisation: known loot readings use stable tracked-copy IDs when
confirmed by the host's session capability. The countdown still runs locally;
new loot and status changes are prioritised, and stale timers remain unknown.
Diagnostics lists compact readings and skipped duplicates.
