# The saved file

Warkit saves your character's PvP progress to a file, so tools outside the game can read it and plan with it.
It saves what you spend to get PvP gear, and what you already have:

- **Honor**: Honor Points, honorable kills (session, yesterday, lifetime) and everything else the client's
  honor calls return.
- **Reputation**: every faction, including the battleground factions (Frostwolf Clan, The Defilers, Warsong
  Outriders, Darkspear Raiders) and WoW Forever's own factions.
- **Marks of Honor**: counts in your bags and bank.
- **Currencies**: every entry of the currency window.
- **Equipped gear**: the item in every slot, with item level, quality and enchant/gem data.
- **Bag contents**: every item in your bags, with counts, plus total and free slots.

Warkit changes nothing in the game. It reads your character's data, shows it in its own window and saves the
file; it never buys, equips or moves anything.

## Where the file is

```
<game folder>\Account\<ACCOUNT NAME>\SavedVariables\Warkit.lua
```

On a client with the usual layout the same path starts with `WTF\Account\`. The game writes this file only on
`/reload`, logout or exit, so run `/reload` after `/warkit dump` to get fresh data on disk.

The addon saves by itself on login, when its window opens, on honor, reputation, gear and bag changes, when the
bank opens and on logout, at most once every 5 seconds. `/warkit dump` saves now, without waiting for the next
event.

## Use it with an assistant

The saved file was first written for GrokBot, the author's assistant bot. GrokBot reads it and builds a PvP
gearing page from it:

- what you can buy right now, ranked by how big an upgrade it is;
- the next purchase and a saving plan: the honor, marks per battleground and reputation still missing;
- where to farm it fastest;
- your equipped item next to the best PvP option for each slot, and a sortable table of all PvP gear.

The instructions GrokBot follows are in this repository:
[skills/warkit-gear-planner/SKILL.md](../skills/warkit-gear-planner/SKILL.md). Hand that file to your own
GrokBot, or to any assistant that takes skill files, and ask it for your PvP gearing page. It finds the saved
file, works out your progress and builds the page; on later runs it updates the same page and tells you what
changed.

The skill is written for the usual `WTF\Account\...` layout. On WoW Forever the file is under `Account\...`,
which the assistant finds by searching the game folder. Equipped gear comes from the same file.

Any other script can read the file too: it is plain, flat Lua.

## Format

```lua
WarkitDB = {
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
    gear = { { slot, slot_name, item_id, name, quality, item_level, item_string, equip_slot, ... }, ... },
    bags = { { bag, slot, item_id, name, count, quality, item_level, item_string, ... }, ... },
    bag_slots = 80, bag_slots_free = 12,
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
- `gear` has one row per equipped item in slot order (1 Head ... 19 Tabard); empty slots are left out. `bags`
  has one row per filled bag slot. `item_string` is the item link without colour codes (`item:id:enchant:...`),
  which carries enchants and gems. `quality` is the client's number (0 poor ... 4 epic, 5 legendary).
  Details the client has not loaded yet (`item_level`, `item_type`, ...) can be missing right after login and
  appear on a later save. Bank contents are not saved, only the bank's mark counts.
- `errors` is set when one part failed to read; that part then keeps its previous data.
