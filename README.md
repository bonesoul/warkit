# Warkit

Your PvP gear plan for **WoW Forever**, in game. `/warkit` lists, slot by slot, every honor vendor,
battleground reputation and battleground quest reward your character can use that beats what you have equipped,
with its price and what you still need: honor, Marks of Honor, gold, PvP rank or reputation standing.

It also saves your character's PvP progress to a file, so tools outside the game can read it and plan with it.

It saves what you spend to get PvP gear, and what you already have:

- **Honor**: Honor Points, honorable kills (session, yesterday, lifetime) and everything else the client's
  honor calls return.
- **Reputation**: every faction, including the battleground factions (Frostwolf Clan, The Defilers, Warsong
  Outriders, Darkspear Raiders) and WoW Forever's own factions.
- **Marks of Honor**: counts in your bags and bank.
- **Currencies**: every entry of the currency window.
- **Equipped gear**: the item in every slot, with item level, quality and enchant/gem data.
- **Bag contents**: every item in your bags, with counts, plus total and free slots.

## Screenshots

The window has five tabs, and its bottom line shows your honor, Marks of Honor and rank on every one of them.
These are taken in game on a level 60 Horde rogue.

**Overview**: your rank and Rank Points with the rewards of the next rank, your honor and Marks of Honor, your
standing with the four battleground factions, and your gear in short.

![The Overview tab](assets/screenshots/overview.jpg)

**Paths**: pick a gear slot and see its upgrades as a tree. What you wear is on top, each reward hangs under it,
and under each reward are the steps to it: the rank or standing, the honor and marks, and the vendor with the
gold price, or the quest. Green is done, orange is started, and the step to take now has a white frame.

![The Paths tab with the tree of a gear slot](assets/screenshots/paths.jpg)

Hover a step for the details. A vendor's tooltip has the zone, the coordinates and the price.

![A vendor's tooltip on the Paths tab](assets/screenshots/paths-tooltip.jpg)

Click a battleground vendor to close the window and open the world map with a pin on the vendor.

![The world map with a pin on the vendor](assets/screenshots/paths-map.jpg)

The mouse wheel or the slider zooms the tree, up to three times its size. A zoomed-in tree is dragged to move
around in it, so a single path fills the view.

![A zoomed-in Paths tree](assets/screenshots/paths-zoom.jpg)

Right-click a reward you are not interested in. It fades, shows "Skipped" and is no longer a reward to go for.

![A skipped reward on the Paths tab](assets/screenshots/paths-skipped.jpg)

The rewards can be shown as a list in place of the tree: one row each, with the step to take next.

![The Paths tab with the rewards as a list](assets/screenshots/paths-list.jpg)

Pick a rank to see the rewards it unlocks for you. The list on the left is shown here as a grid of icons.

![The rewards of a rank on the Paths tab](assets/screenshots/paths-rank.jpg)

Pick a battleground to see the gear its vendor sells and its quests give.

![The rewards of a battleground on the Paths tab](assets/screenshots/paths-battleground.jpg)

**Changelog**: what changed in each version.

![The Changelog tab](assets/screenshots/changelog.jpg)

**About**: the version, author and source, the commands, where the data comes from, and how to use your saved
data with an assistant.

![The About tab](assets/screenshots/about.jpg)

**Settings**: the minimap button and saving your data.

![The Settings tab](assets/screenshots/settings.jpg)

## The saved file and assistants

The saved file was first written for GrokBot, the author's assistant bot. GrokBot reads it and builds a PvP
gearing page from it:

- what you can buy right now, ranked by how big an upgrade it is;
- the next purchase and a saving plan: the honor, marks per battleground and reputation still missing;
- where to farm it fastest;
- your equipped item next to the best PvP option for each slot, and a sortable table of all PvP gear.

Warkit changes nothing in the game. It reads your character's data, shows it in its own window and saves the
file; it never buys, equips or moves anything.

## Use it with your own assistant

The instructions GrokBot follows are in this repository:
[skills/warkit-gear-planner/SKILL.md](skills/warkit-gear-planner/SKILL.md). Hand that file to your own
GrokBot, or to any assistant that takes skill files, and ask it for your PvP gearing page. It finds the saved
file, works out your progress and builds the page; on later runs it updates the same page and tells you what
changed.

The skill is written for the usual `WTF\Account\...` layout. On WoW Forever the file is under `Account\...`
(see below), which the assistant finds by searching the game folder. Equipped gear comes from the same file.

Any other script can read the file too: it is plain, flat Lua.

## Install

1. Copy the `Warkit` folder into `Interface\AddOns` in the game folder.
2. Restart the game (a `/reload` does not pick up a newly added addon).

## Commands

- `/warkit` opens the window. Drag the grip in its bottom right corner to resize it; a right-click on the grip
  brings back the usual size. The button beside the close button maximises the window, and gives it back its
  size on a second click. The tabs on its right edge switch pages:
  - **Overview**: your rank and Rank Points with the rewards of the next rank, your honor and Marks of Honor,
    your standing with the four battleground factions, and your gear in short.
  - **Paths**: every gear slot with the status of its best PvP reward (Ready, Quest, the share of the price you
    hold, or Best when nothing beats what you wear). Pick a slot and see its upgrades as a tree: what you wear on
    top, each reward under it, and under each reward the steps to it (rank, standing, honor, marks, and the
    vendor with the gold price, or the quest), each with a progress bar and coloured by how far you are. Pick a
    battleground or a rank in the same list to see the gear that battleground's vendor and quests give, or the rewards that rank unlocks. The step
    to take now has a white frame. Right-click a reward you are not interested in; click a vendor to pin it on
    the world map. The list can be rows or a grid of icons, and its parts fold. A slider or the mouse wheel zooms
    the tree in and out, and a zoomed-in tree is dragged to move around in it. The rewards can also be shown as
    a plain list, one row each with its next step.
  - **Changelog**: what changed in each version.
  - **About**: the addon's version, author and source, the guild it comes from, the commands, where the data
    comes from, and how to use your saved data with an assistant.
  - **Settings**: the minimap button and saving your data.
- `/warkit minimap` shows or hides the minimap button. Clicking the button opens the window; drag it to move it
  around the minimap.
- `/warkit summary` prints a short summary in chat: title, Honor Points, kills, battleground reputations, marks,
  gear and bags.
- `/warkit dump` saves now, without waiting for the next event.

`/wk` works in place of `/warkit`.

The addon also saves by itself on login, when its window opens, on honor, reputation, gear and bag changes, when
the bank opens and on logout, at most once every 5 seconds.

## Where the data is

```
<game folder>\Account\<ACCOUNT NAME>\SavedVariables\Warkit.lua
```

On a client with the usual layout the same path starts with `WTF\Account\`. The game writes this file only on
`/reload`, logout or exit, so run `/reload` after `/warkit dump` to get fresh data on disk.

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

## Reward data

The window reads `Warkit/Data.lua`, a generated file that is committed to the repository and
shipped in the zip. Nothing is fetched while you play.

- Which items the honor and battleground vendors sell, for which side and class, their honor and mark costs
  and the battleground quests come from [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings) (MIT
  License, Copyright (c) AllTheThings WoW Addon).
- Item facts, gold prices and required standings come from the WoW Forever client tables, read through
  [wago.tools](https://wago.tools). The game client is never downloaded.
- PvP ranks are a short hand-kept table in `tools/builddata/rules.go`.

AllTheThings has the honor vendor prices for one side only; the other side's pieces take the price of their
counterpart in the same slot and are marked `mirrored`. Every price is checked against the client's own cost
table. Prices can change with a game update, so the vendor is the final word.

To regenerate the file (Go 1.22 or later):

```
cd tools/builddata
go run . -report
```

`-cache <folder>` keeps the downloads for later runs. The "Update data" workflow does the same every week, or
when started by hand, and commits the file to `develop` only when it changed. To test a change, copy the addon
folder into `Interface\AddOns` and `/reload`; no release is needed.

## Repository layout

- `Warkit/`: the addon, the folder that goes into `Interface\AddOns`: the `.toc`, the scanner that saves your data
  (`Warkit.lua`), the reward data (`Data.lua`), the list of changes (`Changelog.lua`) and the window (`UI.lua`).
- `CHANGELOG.md`: what changed in each version.
- `assets/screenshots/`: the pictures of the window shown in this file.
- `tools/builddata/`: the Go program that writes `Data.lua`.
- `tools/buildchangelog/`: the Go program that writes `Changelog.lua` from `CHANGELOG.md`.
- `skills/warkit-gear-planner/SKILL.md`: the assistant skill that turns the saved file into a gearing page.
- `.github/workflows/release.yml`: the release build.
- `.github/workflows/update-data.yml`: regenerates the reward data.

## Releasing

Releases are built by GitHub Actions (`.github/workflows/release.yml`) on every push to `master`:

1. Bump `## Version:` in `Warkit/Warkit.toc` (and `VERSION` in the `.lua`) on
   `develop`.
2. In `CHANGELOG.md`, rename `## Unreleased` to `## <version> - <date>`, then run `go run .` in
   `tools/buildchangelog` and commit the new `Warkit/Changelog.lua`.
3. Merge `develop` into `master` and push.
4. CI builds the zip, creates the `v<version>` GitHub release with the zip attached and that version's part of
   `CHANGELOG.md` as its notes, and uploads the same file to CurseForge (needs the `CF_API_TOKEN` repository
   secret and `## X-Curse-Project-ID:` in the `.toc`).

## Changelog

`CHANGELOG.md` lists what changed in each version, newest first. Add a line under `## Unreleased` with every
change a player can notice, then run `go run .` in `tools/buildchangelog`: it writes `Warkit/Changelog.lua`,
which the window's Changelog tab shows.

If the version tag already exists, the run is skipped. No zip is committed to the repository.

The zip holds only the addon folder. The skill file stays in the repository.
