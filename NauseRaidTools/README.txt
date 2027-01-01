Nause Raid Tools v1.1.3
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
- Raid leaders: For a practice run, open Settings > Advanced > Test Modes >
  Loot Council Test. Try it solo or as the group leader. In the
  test, open Loot and queue the sample drops to start responses.
- Raid leaders: Open Loot Council to review the Master Looter, tick council
  members, edit loot rules and paste Copy Raid Setup for NRT. Review and
  start the raid to open the assignment board with Pre-Pull Check.

CURRENT RELEASE
- NRT combines Loot Council, Soft Reserve, loot tracking, assignments and
  ready checks, with personal tier goals and role-based consumable checks.
- Updated rounded metallic UI, simultaneous automatic award routes, quest/key
  collection without tracking, clickable announcements and distribution prompt.
- Consistent Loot Council item quality colours and late item-data refresh.
- Tier tokens compare the corresponding currently equipped armour slot.
- Hover over Votes to see council voters when names are revealed. Existing
  setups can enable Settings > Council > Voting Rules > Show Voter Names.
- Loot History retains class and response colours for new awards. Older
  winners use reliable available class information where possible.
- Shared rounded title bars fit window corners and join the body cleanly.
- SoftRes setup includes Hard Reserves: choose an item and raid member.
  Every copy remains reserved for the entire session. Fresh collected copies
  are awarded directly after reservations lock, without spending a soft reserve.
  If a recipient leaves, their copies wait rather than entering rolls.
  Existing timed copies without fresh pickup evidence require explicit review.
- Hard reserves are visible in the reservation browser and item tooltips.
  Delivery and trade confirmation use the existing SoftRes workflow.
- All SoftRes addon users must update together; players without the addon can
  still use the existing chat reservation and roll workflow.
- All raid members should use v1.1.3 (protocol 25). Update between raids,
  not during an active session. Existing SavedVariables are retained.

Manual Master Loot pauses automatic corpse routing until the loot window closes.

SETTINGS NAVIGATION
- Session > Raid Profiles stores and loads the raid setup.
- Session > Before the Raid > Check Addons opens the role-appropriate addon
  check. /nrt version still runs a version-only compatibility check.
- Session > Recovery & Sync resumes or resynchronises loot sessions.
- Council > Loot Roles contains the Master Looter and backup raid assistant.
- Loot Rules > Trade Alerts controls trade popups, sounds and thresholds.
- Raid Tools > Raid Check includes the /rc option and buff requirements.
- Advanced > Test Modes: Loot Council, SoftRes and Assignments practice.
- Advanced > Help & Diagnostics: member guide and local performance reports.

See CHANGELOG.txt for release notes.

REPORTING ISSUES
When reporting a problem, include the addon version, whether you were solo
or grouped, what you were trying to do, and any error text you saw.

OPTIONAL PERFORMANCE DIAGNOSTICS
- /nrt profile start before a raid (or Start Recording in Diagnostics).
- /nrt profile stop afterward, then /nrt diag to open the report.
- Copy the report before reloading/logging out. Recordings are login-local.
- Timing spans are inclusive and nested calls overlap. Memory is sampled
  only when quiet, using native APIs where available. Nothing is uploaded.
- Leave recording off for ordinary play; profiling has overhead.

See LICENSE.txt for the public distribution notice.

AUTOMATIC ARCHIVING
- Settings > Loot Rules > Collection > Automatic Archiving (enabled by default).
- Confirmed deliveries are archived after two minutes, or after 15 seconds near capacity (35 active items or 70 tracked copies). Pending and uncertain deliveries stay active.
- Archived awards are read-only. Disable automatic archiving if you need more correction time. Manual Archive Completed Loot remains available.
- History retains its existing latest-500 limit, and the session archive journal is bounded. Diagnostics reports an archive that cannot be safely recorded; its loot stays active.
- This release uses protocol 25; update every raid member together.

Network optimisation: known loot readings use stable tracked-copy IDs when
confirmed by the host's session capability. The countdown still runs locally;
new loot and status changes are prioritised, and stale timers remain unknown.
Diagnostics lists compact readings and skipped duplicates.
