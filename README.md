# forever-pvp-tracker

ForeverPvPTracker is a small World of Warcraft addon for WoW Forever. It saves a character's honor, PvP rank,
reputation and PvP tokens to SavedVariables so a script can read them outside the game. It does not save gear,
bags or quests (WFA_Armory_Exporter covers those).

## Install

1. Copy the `ForeverPvPTracker` folder into `Interface\AddOns` in the game folder.
2. Type `/reload` in game (or restart the game if it was running before the copy, so it sees the new addon).

## Commands

- `/fpt` prints a short summary: rank, honor this week, battleground reputations, marks.
- `/fpt dump` saves now, without waiting for the next event.

The addon also saves by itself on login, on honor, rank, reputation and bag changes, when the bank opens and on
logout, at most once every 5 seconds.

## Where the data is

```
<game folder>\Account\<ACCOUNT NAME>\SavedVariables\ForeverPvPTracker.lua
```

On a client with the usual layout the same path starts with `WTF\Account\`. The game writes this file only on
`/reload`, logout or exit, so run `/reload` after `/fpt dump` to get fresh data on disk.

## Format

```lua
ForeverPvPTrackerDB = {
  ["Nitro Omar"] = {
    updated_at = 1765500000, updated_at_text = "2026-12-12 01:20:00",
    name = "Nitro", surname = "Omar", full_name = "Nitro Omar", guid = "Player-...",
    class = "Rogue", class_token = "ROGUE", level = 60, faction = "Horde",
    honor = { rank_id, rank_name, rank_number, rank_progress, this_week_hk, this_week_honor, ... },
    honor_raw = { GetPVPThisWeekStats = { 12, 3456 }, ... },
    api_available = { GetPVPThisWeekStats = true, GetHonorCurrency = false, ... },
    reputation = { { name, faction_id, standing_id, standing, barMin, barMax, barValue, isHeader, header }, ... },
    reputation_api = "GetFactionInfo",
    marks = { { item_id, name, bags, bank, api_count, api_count_with_bank }, ... },
    marks_bank_updated_at = 1765500000, marks_bank_updated_at_text = "...",
    currencies = { { name, quantity, isHeader, ... }, ... },
    currencies_api = "C_CurrencyInfo.GetCurrencyListInfo",
    events_registered = "PLAYER_LOGIN,...", errors = nil,
  },
}
```

- `honor` gives names to the returns assuming the Classic Era meaning of each call. `honor_raw` holds every
  return untouched, in order, with a missing value written as the string `"nil"`. Trust `honor_raw` if the
  server's honor system differs.
- WoW Forever has no rank or weekly standing calls. Honor is a currency there, so `honor.honor_points` and
  `honor.honor_points_max` are copied from the "Honor Points" entry (currency 1792) in `currencies`.
- Records are keyed by the character's full name. Characters on WoW Forever have a name and a surname
  (`name`, `surname`, `full_name`). There is no realm in the file: this client reports an empty realm name.
  A file written by version 0.1.0 (keyed by realm, then name) is converted on the first save.
- `reputation` lists every line of the reputation window in order, headers included. `header` is the header a
  faction sits under. Collapsed headers are opened for the read and closed again.
- `marks` always has items 20558, 20559 and 20560, plus any item whose name contains "Mark of Honor". `bank` is
  read only while the bank window is open; until the first visit it is missing, and afterwards it keeps the last
  value seen (`marks_bank_updated_at` says when). `api_count` and `api_count_with_bank` are the client's own
  item counter, as a cross-check.
- `errors` is set when one part failed to read; that part then keeps its previous data.
