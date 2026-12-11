# PvP Progression Exporter

A small World of Warcraft addon for **WoW Forever** that saves your character's PvP progress to a file, so
tools outside the game can read it and plan your PvP gear progression.

It saves what you spend to get PvP gear:

- **Honor**: Honor Points, honorable kills (session, yesterday, lifetime) and everything else the client's
  honor calls return.
- **Reputation**: every faction, including the battleground factions (Frostwolf Clan, The Defilers, Warsong
  Outriders, Darkspear Raiders) and WoW Forever's custom factions.
- **Marks of Honor**: counts in your bags and bank.
- **Currencies**: every entry of the currency window.

It does not save gear, bags or quests. [WoW Forever Armory Exporter](https://www.curseforge.com/wow/addons/wfa-armory-exporter)
covers those, and the two work side by side.

## Why

The addon was written for GrokBot, the author's assistant bot. GrokBot reads the saved file and builds a PvP
gearing page from it:

- what you can buy right now, ranked by how big an upgrade it is;
- the next purchase and a saving plan: the honor, marks per battleground and reputation still missing;
- where to farm it fastest on your server;
- your equipped item next to the best PvP option for each slot, and a sortable table of all PvP gear.

The addon has no window and changes nothing in the game. It only reads and saves.

## Use it with your own assistant

The instructions GrokBot follows are in this repository:
[skills/pvp-progression-planner/SKILL.md](skills/pvp-progression-planner/SKILL.md). Hand that file to your own
GrokBot, or to any assistant that takes skill files, and ask it for your PvP gearing page. It finds the saved
file, works out your progress and builds the page; on later runs it updates the same page and tells you what
changed.

The skill is written for the usual `WTF\Account\...` layout. On WoW Forever the file is under `Account\...`
(see below), which the assistant finds by searching the game folder. For equipped gear it can use the
Armory Exporter's data or a screenshot of your character panel.

Any other script can read the file too: it is plain, flat Lua.

## Install

1. Copy the `PvPProgressionExporter` folder into `Interface\AddOns` in the game folder.
2. Restart the game (a `/reload` does not pick up a newly added addon).

## Commands

- `/ppe` prints a short summary: title, Honor Points, kills, battleground reputations, marks.
- `/ppe dump` saves now, without waiting for the next event.

`/pvpexport` works in place of `/ppe`.

The addon also saves by itself on login, on honor, reputation and bag changes, when the bank opens and on
logout, at most once every 5 seconds.

## Where the data is

```
<game folder>\Account\<ACCOUNT NAME>\SavedVariables\PvPProgressionExporter.lua
```

On a client with the usual layout the same path starts with `WTF\Account\`. The game writes this file only on
`/reload`, logout or exit, so run `/reload` after `/ppe dump` to get fresh data on disk.

## Format

```lua
PvPProgressionExporterDB = {
  ["Nitro Omar"] = {
    updated_at = 1765500000, updated_at_text = "2026-12-12 01:20:00",
    name = "Nitro", surname = "Omar", full_name = "Nitro Omar", guid = "Player-...",
    class = "Rogue", class_token = "ROGUE", level = 60, faction = "Horde",
    honor = { honor_points, honor_points_max, session_hk, yesterday_hk, lifetime_hk, pvp_name, ... },
    honor_raw = { GetPVPLifetimeStats = { 390, 0 }, ... },
    api_available = { GetPVPLifetimeStats = true, GetHonorCurrency = false, ... },
    reputation = { { name, faction_id, standing_id, standing, barMin, barMax, barValue, isHeader, header }, ... },
    reputation_api = "C_Reputation.GetFactionDataByIndex",
    marks = { { item_id, name, bags, bank, api_count, api_count_with_bank }, ... },
    marks_bank_updated_at = 1765500000, marks_bank_updated_at_text = "...",
    currencies = { { name, currencyID, quantity, maxQuantity, isHeader, ... }, ... },
    currencies_api = "C_CurrencyInfo.GetCurrencyListInfo",
    events_registered = "PLAYER_LOGIN,...", errors = nil,
  },
}
```

- Records are keyed by the character's full name. Characters on WoW Forever have a name and a surname
  (`name`, `surname`, `full_name`). There is no realm in the file: this client reports an empty realm name.
- WoW Forever has no rank or weekly standing calls. Honor is a currency there, so `honor.honor_points` and
  `honor.honor_points_max` are copied from the "Honor Points" entry (currency 1792) in `currencies`.
- `honor` gives names to the returns assuming the Classic Era meaning of each call. `honor_raw` holds every
  return untouched, in order, with a missing value written as the string `"nil"`. Trust `honor_raw` where the
  two disagree.
- `reputation` lists every line of the reputation window in order, headers included. `header` is the header a
  faction sits under. Collapsed headers are opened for the read and closed again.
- `marks` always has items 20558, 20559 and 20560, plus any item whose name contains "Mark of Honor". `bank` is
  read only while the bank window is open; until the first visit it is missing, and afterwards it keeps the last
  value seen (`marks_bank_updated_at` says when). `api_count` and `api_count_with_bank` are the client's own
  item counter, as a cross-check.
- `errors` is set when one part failed to read; that part then keeps its previous data.

## Repository layout

- `PvPProgressionExporter/`: the addon (`.toc` and `.lua`), the folder that goes into `Interface\AddOns`.
- `skills/pvp-progression-planner/SKILL.md`: the assistant skill that turns the saved file into a gearing page.
- `.github/workflows/release.yml`: the release build.

## Releasing

Releases are built by GitHub Actions (`.github/workflows/release.yml`) on every push to `master`:

1. Bump `## Version:` in `PvPProgressionExporter/PvPProgressionExporter.toc` (and `VERSION` in the `.lua`) on
   `develop`.
2. Merge `develop` into `master` and push.
3. CI builds the zip, creates the `v<version>` GitHub release with the zip attached, and uploads the same
   file to CurseForge (needs the `CF_API_TOKEN` repository secret and `## X-Curse-Project-ID:` in the `.toc`).

If the version tag already exists, the run is skipped. No zip is committed to the repository.

The zip holds only the addon folder. The skill file stays in the repository.
