# Nause Raid Tools 0.12.0-alpha.124

One-addon testing build for Loot Council, SoftRes, assignments and raid tools; protocol 19.

Changes since the last GitHub update (alpha.108) include assignment setup and announcement improvements, consistent Settings sections and layout controls, text-size options, minimap/addon-compartment access, SoftRes import/search/favourites improvements, bag shift-click support and plain item-name announcements with award reasons. Recent performance fixes remove repeated storage/history cleanup, idle Auto Invite polling, stationary buff-reminder checks, hidden Settings redraws and the Overview's one-second table rebuild.

SoftRes Overview now updates on reservation, lock, roster, connection, item-data and consumed-slot changes. Its navigation follows Overview > Reservations > Loot > Rolls > Awards > Timer. Status labels use consistent capitalization, and Settings distinguishes a saved invite keyword from a draft.

Validation: all 46 automated suites passed against the extracted installer. Focused solo and buff/invite checks have been reported in game; shared SR roster/connection changes, real delivery/recovery and full-raid performance still need native testing. See [TESTING.md](../TESTING.md).

Installer: [NauseRaidTools-0.12.0-alpha.124-install.zip](../dist/NauseRaidTools-0.12.0-alpha.124-install.zip). Replace the existing NauseRaidTools folder in Interface/AddOns and keep SavedVariables. Use matching builds across the group.

SHA256: 237b15b8eccf051f16a3fa4cd7bb0ee7d2a276b260c5ee3c68002fbf0c7300ed
