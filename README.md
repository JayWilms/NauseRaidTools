# Nause Raid Tools

Loot Council, SoftRes, loot tracking, trade timers, raid checks and assignments for WoW: Forever.

**Current official release: 1.1.3**, Loot Council protocol 25. SoftRes transport has changed; update all raid members between raids, not during an active session.

## Download and install

[Download v1.1.3](https://github.com/JayWilms/NauseRaidTools/raw/refs/heads/main/dist/NauseRaidTools-1.1.3.zip) · [CurseForge](https://www.curseforge.com/wow/addons/nause-raid-tools) · [Build archive](dist)

1. Exit World of Warcraft.
2. Remove the old `NauseRaidTools` and `NauseSoftReserve` addon folders. Keep your SavedVariables files.
3. Extract **only `NauseRaidTools`** into `Interface/AddOns`. Its `.toc` file must be directly inside that folder.
4. Enable Nause Raid Tools. Everyone participating should use the same build.

SoftRes includes raid loot catalogues for Barrow Deeps, Hyjal Summit and Onyxia’s Lair, plus Ragefire Chasm for testing. The host shares the selected catalogue with members.

LC settings remain in NauseRaidToolsDB. SoftRes retains NauseSoftReserveDB and its data format. WoW does not automatically transfer the old companion's SavedVariables file; retain it if historical data needs a one-time manual transfer.

## Patch notes

### 1.1.2–1.1.3 — Voting, window polish and Hard Reserves

- Tier tokens display the player's currently equipped item in the matching armour slot.
- Hover over vote counts to see council voters, subject to voting visibility settings.
- Loot History shows winner class colours and configured response colours.
- Improved rounded title bar alignment, including the Selected Loot and Player Loot History panels.
- SoftRes raid setup now accepts hard-reserved items and a raid member recipient. Every copy remains reserved throughout the run; fresh collected copies are awarded directly after reservations lock, without using a soft reserve.
- Hard reserves appear in item tooltips and the reservation browser. Awards are recorded as Hard Reserve, with existing trade and delivery tracking.
- If the recipient leaves, the item remains protected rather than opening for rolling. Duplicate-copy protection and reload recovery are included.
- All 31 automated test suites passed, including simulated three-hour 20- and 40-player raids. In-game testing remains necessary.

### 1.1.1 — Loot quality colours

- Standardised item quality colours across Loot Council windows, including Loot History, Player Loot History, Loot Management, Change Winner and Award Audit.
- Trade Timer colours refresh when native item data becomes available, without additional bag scans or addon communication.
- All 27 automated test suites passed, including both simulated raids. Live in-game visual verification is still needed. Protocol 25 remains unchanged.

### 1.1.0 — Performance, stability and settings overhaul

- Major performance overhaul across Loot Council and SoftRes: faster loot responses, voting and synchronisation, fewer redundant messages and background tasks, more responsive windows and lower memory usage during long raids.
- Improved reload and disconnect recovery, delayed-message handling, ongoing-session catch-up and duplicate loot safeguards.
- Reorganised Settings into eight categories, with clearer descriptions, a single role-aware Check Addons button and simpler test controls.
- Added optional performance recording under Advanced > Help & Diagnostics. Disabled by default.
- All 26 automated test suites passed, including simulated three-hour 20- and 40-player raids. Live Forever raid validation remains necessary.
- Protocol 25: update all members together between raids.

### 1.0.10 — Raid stability and loot improvements

Combined highlights for v1.0.1 through v1.0.10.

- Improved native Master Loot compatibility, automatic collection, council loot filtering and automatic profession recipe recognition.
- Quest items and key fragments remain collectible without entering council loot workflows. Automated grey, white and green awards remain silent.
- Improved trade confirmation, recovery and automatic archiving of confirmed deliveries.
- Eligible council loot pickups post clickable item links in Raid Chat; awards post clickable item links and the recipient in Raid Warning, with a Raid Chat fallback.
- Reduced redundant network messages, UI updates and background processing; improved reload and disconnect recovery.
- Twelve automated regression suites passed. Live WoW: Forever raid verification remains necessary. All raid members should update together (protocol 24).

### 1.0.0 — First official release

- Refined charcoal and gold UI with rounded windows, buttons and loot cards, thin outlines, and compatible permission tooltips.
- Simultaneous Guild Bank, Disenchant and Other automatic award routes in Quality Rules; equipment and materials are routed separately.
- Eligible quest items and key fragments are automatically collected without entering NRT loot tracking or council voting.
- Distribute Now / Distribute Later prompt for confirmed council loot from bosses and trash; clickable item announcements with fallback.
- Existing raid tools, tier goals, consumable checks, SoftRes, and all previous fixes included. Protocol 23; update between raids.

### 0.12.0-beta.43

Combined highlights for Beta 36 through Beta 43.

- Raid Check combines six raid buff icons, Flask, Consumables and Food into one compact window. Hover icons for durations; no inline countdowns.
- Suggested consumables follow role/spec profiles, with manual profile overrides via right-click on a player's name. Alternative items fill their corresponding slots.
- Offensive consumables appear before defensive effects and regeneration. Dragonbreath Chili appears under Food; short-duration combat consumables are excluded.
- Added optional health and mana regeneration suggestions. Inactive suggestions are dimmed, alternatives have amber borders and expiring buffs have red borders. Missing food remains dimmed while requirement checks still apply.
- Uses native item icons and local aura data; Stock and Pull is not required and the tracking adds no addon network messages.

### 0.12.0-beta.35

Combined highlights for Beta 12 through Beta 35.

- Personal Tier Goals prompt on first entry to a recognised tier raid, with per-character/per-tier saved body slots, Postpone and Settings editing. Voting combines equipped and NRT-awarded wanted slots without counting overlaps twice.
- Queue All reuses tracked loot records and cached settings; prioritised loot responses and votes, compact equipment snapshots and hardened session recovery.
- Item Exceptions support exact names, IDs and links; automatic disenchant awards are restricted to armour and weapons.
- Improvements to trade receipt detection, assignment session scoping, Settings tabs, My Assignments sizing and the Review & Start Raid response timer.
- Fixed repeated trade warning, incomplete UI/SoftRes, buff reminder, auto-invite and Tier Goals dropdown errors.
- Protocol 22 requires all raid members to update between sessions.

See the [complete bundled changelog](NauseRaidTools/CHANGELOG.txt) for the individual builds and detailed changes.

### 0.12.0-beta.11

Combined notes for Beta 10 and Beta 11.

- Voting gives Equipped more room by narrowing Response. Tier Progress shows projected gains with a readable arrow, such as `0 -> 1`.
- Use the square icon beside the padlock to switch Voting and Trade Timer between Full and Compact.
- Voting and Trade Timer remember a separate position for each layout, including after a reload. Trade Timer also remembers each layout’s size.
- The Trade Timer list has more room, and Open Loot sits below it in both layouts.

### 0.12.0-beta.9

- Voting, Loot and Trade Timer use the same item-card styling as Loot Responses. Trade Timer now has its Full/Compact switch in the window.
- The **Tier Progress** column in Voting shows recorded slots, projected gains and duplicates for supported Forever Tier 1 armor and tokens. Hover to see the award history. It uses existing NRT loot history with no gear scanning or extra addon messages.

### 0.12.0-beta.8

Combined notes for Beta 2 through Beta 8.

- Loot responses use one scrollable card per item, with a countdown, response buttons and an optional note. Answered cards collapse to show your choice. You can change it while responses are open.
- Responses default to 180 seconds per player, including solo and group tests. Saved raid timers and profiles keep their values.
- Hover over an item icon for automatic equipped-gear comparison. Use **Show Tooltip** or **Hide Tooltip** in Loot Responses to toggle the right-hand panel.
- Fixed a tooltip stack overflow involving item-load callbacks, including while using Auctionator.
- Pick an automatic award recipient from the current raid roster, or choose **Current Master Looter**. The picker verifies that the recipient is still in the raid when you save.

The [full patch notes](https://nauseraidtools.gg/patch-notes) and the changelog in the ZIP cover other builds.

### 0.12.0-alpha.129

- Added Paladin Judgement assignments for Wisdom, Light and the Crusader.
- Boss Judgements inherit Raid-Wide assignments and can be overridden for individual encounters.

## Commands

| Command | Opens |
|---|---|
| `/nrt` | Main menu |
| `/nrt settings` | Settings |
| `/nrt assignments` | My Assignments |
| `/nrt raidcheck` | Raid Check |
| `/nrt responses` | Loot responses |
| `/nrt loot` | Loot window |
| `/nrt timer` | Trade timers |
| `/nrt softres` | SoftRes window |
| `/nrt history` | Loot history |
| `/nrt tiergoals` | Tier Goals |
| `/nrt version` | Version check |
| `/nrt profile start` | Start optional performance recording |
| `/nrt profile stop` | Stop performance recording |
| `/nrt diag` | Diagnostics |
| `/nrt help` | Command help |

Session actions use buttons in their windows. Tests and diagnostics are in Settings > Advanced; Recovery & Sync is in Session settings or SoftRes setup. Check Addons is under Session > Before the Raid. Leaders open the assignment editor from My Assignments > Assignments or Settings > Raid Tools > Assignments.

Old aliases and slash action subcommands have been removed. SoftRes reservation chat messages remain `!sr`, `!mysr` and `!removesr`. Item names, links and IDs are supported; repeat items or use `x2`. SR/MS uses `/roll 100`; OS uses `/roll 99`.

## Features and testing

Alpha.125 adds the New Raid, Import Roster and Test Raid launcher, a character checklist for imported rosters, website assignment plan import, and a Reassign Assignments button on the board. The roster and assignment import checks passed locally. The full Discord-to-WoW walkthrough is pending.

Loot and Response/Voting item lists use scrollbars. My Assignments has compact icon-and-text rows, tank names for healers, grouped target markers and boss overrides. Assigned buff reminders show class-coloured names with out-of-combat click-to-buff. Buffing remains raid-wide.

Tests are available through Settings > Advanced. Solo tests use simulated loot and players; group tests share with real members. Assignment Test Raid uses the ten Molten Core bosses. Test activity is isolated from live loot/history.

In alpha.124, all **46 automated suites passed**, including unified addon loading, simplified commands, shared LC/SR sessions, catalogue sync, assignments, recovery and buff reminders. The installation ZIP was extracted and checked separately. Native in-game testing remains necessary, especially real trades, recovery and click-to-buff.

Recent builds reduce repeated storage/history cleanup, let Auto Invite sleep when idle, avoid stationary buff-reminder and hidden Settings redraws, and refresh SoftRes Overview on data changes. The saved invite keyword is shown separately from an unsaved draft. SoftRes navigation follows Overview > Reservations > Loot > Rolls > Awards > Timer.

Group changes, native trade evidence and full-raid load still require in-game testing; a passing simulation is not a native client compatibility claim.

## Development

The source snapshot in this repository is the official v1.1.3 release. The `dist` directory contains the official release and historical packaged builds, including their addon Lua source and changelogs.

```text
python -m pip install -r qa/requirements.txt
python qa/run_checks.py
```

`python tools/build_install.py` creates the one-addon install ZIP under `outputs/`. Build only when requested.

[Addon notes](NauseRaidTools/README.txt) · [SoftRes guide](NauseRaidTools/SoftRes/README.txt) · [Licence](NauseRaidTools/LICENSE.txt). Bundled libraries retain their licences. Historical installers remain in `dist`.

## Developer testing note

The beta.43 package reorganises addon modules into feature folders. The historical `qa/` scripts and testing instructions are retained for reference; some still use the old flat paths and need migration before running against this build. Native WoW: Forever client validation remains necessary.
