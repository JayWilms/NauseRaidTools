# Alpha.124 testing checklist

## Automated verification

- All 46 suites passed against the extracted alpha.124 installer.
- The ZIP contains one NauseRaidTools folder, 93 files, complete manifest entries and protocol 19.
- Simulations cover LC/SR sessions and recovery, host catalogue transfer, assignments, buff reminders, invitations, history, rendering and paced transport. They do not establish native-client performance or compatibility.

## Reported in-game checks

During alpha.121-alpha.123 testing, the tester confirmed:

- Solo Loot Council and SoftRes flows work as intended.
- Auto Invite works, including automatic raid conversion at five party members when enabled.
- Saved settings and unsaved keyword drafts behave correctly when Settings is closed and reopened; tab navigation offers Save, Discard or Keep Editing.
- Assigned buff reminders appear, support clickable buff targets, hide in combat and recheck afterwards.
- Solo SoftRes Overview checks passed following the event-driven refresh change.

Alpha.124 adds capitalization of Overview status labels. Treat these reports as focused checks, not completion of every live raid scenario.

## Next shared SoftRes checks (party or raid)

- [ ] All participants install alpha.124. End other tests, then the group leader starts SoftRes Test in Settings > Advanced.
- [ ] A member submits and changes reservations. Overview updates without closing it or choosing Sync.
- [ ] Lock/unlock reservations; button labels and session status remain current.
- [ ] A member leaves and rejoins; roster rows, missing counts and retained reservations remain correct.
- [ ] A member disconnects/reconnects; Offline filtering and status update automatically.
- [ ] Switch away from Overview while changes occur, then reopen it; the list is current.
- [ ] Award an SR item; its consumed slot still counts as used and is not falsely listed as missing.

## Live loot and recovery checks still required

- [ ] Normal raid LC: responses, votes, awards, correction and plain-name award-reason announcements.
- [ ] Normal raid SoftRes: stacked reserves, ties, rerolls, MS/OS priority and invalid/repeated rolls.
- [ ] Real eligible trades: exact item-copy offering, cancellation/failure, delayed bags and confirmed native delivery evidence.
- [ ] Duplicate item copies retain independent awards and deliveries.
- [ ] Reload/reconnect during active reservations, rolling, voting and pending delivery.
- [ ] Resume/recover the correct session; verify role changes and council backup takeover.
- [ ] Full-raid scrolling, long names, font sizes, window movement and catalogue-loading responsiveness.
- [ ] While Auto Invite is disabled or idle, verify no invitations occur; with pending requests, verify pacing, permissions, guild filter and conversion confirmation. Leave auto-convert off for dungeon parties.

Current shortcuts are listed in [README.md](README.md). Historical checklists remain under docs; their old names and commands may differ.
