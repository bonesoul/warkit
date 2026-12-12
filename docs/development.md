# Development

## Reward data

The window reads `Warkit/Data.lua`, a generated file that is committed to the repository and
shipped in the zip. Nothing is fetched while you play.

- [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings) (MIT License, Copyright (c) AllTheThings WoW
  Addon) gives what no client table holds. The builder reads its WoW Forever files (`attFiles` in
  `rules.go`) on every run, so nothing of the following is kept by hand:
  - the honor and mark prices (see prices below),
  - the PvP vendors: who they are, their side, and from their title or their file what they sell
    ("Officer Accessories Quartermaster", "Mount Vendor", a battleground's supply officer),
  - the vendor of an item the client's vendor tables do not place,
  - the items no client table lists: the seals, insignias, battle standards and mounts, twenty battleground
    items sold to both sides, and the five open items below,
  - the battleground quests and their rewards,
  - the Gurubashi Arena's treasure chest and the quest for its trinkets, from the file of Stranglethorn Vale,
    of which only what AllTheThings marks as PvP is read. The bag the chest's gear comes in is the one thing
    listed in the chest that is not worn. The data file marks these rewards `arena`, and the window lists
    them under "Gurubashi Arena".

  For everything the client tables do hold, AllTheThings is the check: the builder reports each place where
  it differs from them or lacks what they have.
- The item list starts from the client tables: the pieces of the Premier sets, everything the vendor tables
  of the appearance collection say a PvP vendor sells, rare and epic gear with a gold
  price that needs standing with a battleground's faction, and the battleground items that come in a form for
  each side (see sides below).
- An item's battleground is that of its vendor, of the faction it needs standing with, or of its twin. Failing
  those, it is the battleground the item's spell is tied to: a spell can require an area, and when the only
  area a used item's spell allows is a battleground, the item belongs there. A spell allowed in a list of
  areas says nothing. The same link is a check on every item that has one, quest rewards included.
- Honor and mark prices are the ones AllTheThings records. It records them for one side's items and the
  seals. A price follows an item's quality, item level and slot, not its side or class, so an item
  AllTheThings records no price for takes the price it records for the items of that quality, item level and
  slot, when it records one and the same for all of them; such an item is marked `mirrored` in the data file.
  The client is the check: its item table marks what is bought for honor (a flag), and its cost table has
  every price as a row, though no table ties an item to its row. A wrong price in AllTheThings that is a row
  of the cost table is not caught by the client; it shows as a changed price against the old data file.
- The Premier sets come from the client's `ItemSet` table (`sets.go`). A rare set and the epic set it is
  upgraded to carry the same name behind a rank title of their side ("Champion's Battlegear", "Warlord's
  Battlegear"), and the slot pairs the pieces. A set holds six of a class's eight pieces; the wrist and waist
  pieces are found in the item table by the word a pair's pieces share in their names ("Mortarplate").
- Item facts, gold prices and required standings come from the WoW Forever client tables, read through
  [wago.tools](https://wago.tools) as CSV exports. The game client is never downloaded.
- PvP ranks come from the client's `RenownRewards` table, which lists what each of the 14 ranks unlocks
  ("Rank 8 Rewards": "Elite Wrist Upgrade"). `rules.go` says which items each of those lines stands for.
- To which side an item is sold is asked of the client tables first (`derive.go`). It comes from the faction
  the item needs standing with (the `Faction` table puts each battleground faction under Alliance Forces or
  Horde Forces), from the races it allows, from the vendors that sell it (the vendor tables of the appearance
  collection name every vendor of an item that has an appearance), or from the client's own wording: a set or
  an item named after a rank title only one side has ("Warlord's Battlegear", "Scout's Medallion"), as the
  `GlobalStrings` table lists the titles of each side. Last come the twins: two rows of the item table that
  agree in every column but the id and the name, such as "Legionnaire's Band" and "Protector's Band". The
  first word of such a name that stands for one battleground and side decides, and the pair counts only when
  the two names give opposite sides of the same battleground. A word stands for a battleground and side when
  it opens the names of five or more items at that side's supply officer there and of none elsewhere, or
  opens the name of that side's faction. Where the tables say nothing, AllTheThings' word stands: twenty
  battleground items sold to both sides, such as consumables and runes. Where both speak, the builder reports
  each difference and uses the tables.
- Which vendor sells an item comes from the same vendor tables. An item they do not list that needs standing
  with a battleground's faction is given that faction's supply officer. For any other, the vendor is the one
  AllTheThings lists it under, and failing that the one Wowhead names when it was asked about the item. The
  report counts these apart. Where the client tables decide, AllTheThings is compared.
- An item sold to both sides has a vendor on each side and needs standing with that side's faction. The data
  file writes both (`npcs` and `factions`, keyed `H` and `A`) and the window reads the character's own. When
  the item's own row gives a standing and no faction, the factions are the two of its battleground; the
  builder does not wait for AllTheThings to name one.
- The client has no row for a vendor creature, so the PvP vendors are AllTheThings': name, side and kind. When
  it names no vendor of a kind for a side, the report says so, and that vendor's items may be missing from the data. The builder checks each vendor's side against the
  reputation its stock needs. Where a vendor stands comes from the client: the vendor tables carry a world position, and
  `UiMapAssignment` turns it into a place on the zone's map. A vendor the tables do not place keeps
  AllTheThings' position.
- Items that exist only as a server hotfix have no row in the client's item table. A client keeps the
  hotfixes it was sent in its `DBCache.bin` file; [Raidbots](https://www.raidbots.com/developers) collects
  that file for each build and offers it for anyone to use. `hotfix.go` reads the item rows from it. A hotfix
  row fills in an item the table lacks and stands in place of a row it changes; a change to an item of the
  data is reported. An item whose records in the file are not all valid and alike is left out, and the report
  counts those by kind.
- Five Horde items of the Darkspear Islands, the lowest of their series, have no row in the item table or
  among the hotfixes and no vendor among the appearance sources; nor have the five Alliance items at the same
  place of the Alliance's series, while every other item of both series has both. `rules.go` lists the ten as
  `openItems`. The five Horde items are in the data on Wowhead's word, and whether a vendor sells any of the
  ten is not known. The builder reports when one of them gains a row or a source.
- When the file is missing for a build or cannot be read, the run goes on, and the facts of an item with no row
  are read from the item feed of [Wowhead's WoW Forever database](https://www.wowhead.com/forever), one
  request per item. That is also where the few items come from that have no row in either. With `-check` the
  builder also reads the rank in each Wowhead tooltip and reports where it differs from the client's table.
- Wowhead's feed also names where an item comes from, when it is one place: a vendor, an item it is found in,
  a quest. The builder asks it about a worn item that needs standing with a battleground's faction and that
  neither a client table nor AllTheThings lists, which today are the two battle tabards of the Darkspear
  Islands: a quest makes the item that quest's reward. When Wowhead names no place for such an item, or names one quest for items of both sides, the item is left
  out. With `-check` the place Wowhead names is compared for every item it is asked about.
- `tools/builddata/rules.go` holds no prices, vendors or rewards. What is left there says how to read the
  sources: which AllTheThings files to read, the item ids of the marks and the faction ids of the
  battlegrounds, the words that tell a vendor's kind from its title and a seal's slot from its name, which
  items a line of the client's rank rewards stands for, the areas of the battlegrounds, the ten open items
  it watches, and the two combat potions that are left out.

What no client table holds is a vendor's stock with its honor and mark prices: the game server sends that
when the vendor's window opens. The prices are the ones AllTheThings' contributors recorded at the vendors,
so a game update can outdate them until AllTheThings follows: the vendor is the final word. An item whose
recorded price is no row of the client's cost table is left out (see below), and a price that differs from
the old data file's is written and reported.

A whole source that cannot be reached (the client tables, AllTheThings) ends the run with an error, and the
data file stays as it is; the next run tries again. The hotfix file is the exception, as said above, and so
is Wowhead: an item that needs its answer and gets none is left out.

AllTheThings and Wowhead stay in every run, as the check on what the tables and rules give. A difference is a
warning: the run goes on, and the report lists it. The report ends with what each of the two confirms:

- AllTheThings: how many honor prices it records for the same item, how many vendors it names too, and for
  each place it lists a battleground item, whether it writes the same standing and faction, none or another.
  The standing and faction of a vendor's item are its own row's, with the battleground's faction of the
  buyer's side where the row names none. What AllTheThings writes there is compared and never used in its
  place.
- Wowhead, with `-check`: the rank in its tooltip, and name, quality, levels, gold price, faction and standing,
  for every item with a rank of its own and every item whose facts come from a hotfix row. The weekly workflow
  runs with `-check`, which is about 130 requests more. When Wowhead does not answer for an item, the run goes
  on and the report counts it.

No item stops the run. An item the run cannot vouch for is left out of the data file, and the run goes on.
The report names each one with the reason, and the workflow shows them on the run's page. A later run that
can vouch for the item writes it again. These items are left out:

- An item whose price in AllTheThings is no row of the client's cost table, or has a part that is neither
  honor nor a mark of honor.
- An item the client flags as bought for honor for which AllTheThings records no price, nor one price for
  the items of its quality, item level and slot, such as an item of a new item level; and an item of an honor
  vendor with no price at all.
- An item with no row in the client table that Wowhead gave no answer for, and a battle tabard for which
  Wowhead names no quest, or the quest it names for an item of the other side.
- An epic piece without its rare piece or its seal, and an upgrade whose piece or seal is left out.
- A battleground item that needs a standing and names no faction, or not its battleground's faction for each
  side it is sold to (the window would ask for the wrong standing or none), or an item that names a vendor or
  a quest the data does not hold.

An item that no source lists any more is not in the new file either.

The data file being replaced is read only to report what changes: an item that goes, an item that loses a
part of what it is got for (its honor, its gold, one kind of mark, or the piece or seal of an upgrade), and
an item with another price, each as a warning with the old and the new price. Blanks in the old file may be
written in any way. When it cannot be read, is cut off, or holds lines this program cannot read whole, the
report says so, and what could not be read is not compared.

The workflow does not commit a file that lost more than a fifth of its entries.

`go test` in `tools/builddata` checks the reader of the hotfix file, the reader of AllTheThings' vendor lines,
its reader of a zone's file and of vendor titles, the reader of cost rows, the reader of the old data file
and the reader of Wowhead's sources.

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
- `README.md`: the page for players.
- `CHANGELOG.md`: what changed in each version.
- `docs/`: this file, [saved-file.md](saved-file.md) on the file Warkit saves, and
  [curseforge-description.md](curseforge-description.md), the source of the CurseForge page's description. To
  change that page, replace the whole text in CurseForge's editor with this file: the editor rewrites the centred
  header when it loads the saved text, and saving that would break it.
- `assets/screenshots/`: the pictures of the window shown in the README.
- `assets/icons/`: the assistants' icons shown in the README, made from the addon's own `Warkit/art/` files. The
  GrokBot icon has a thin black rim and the ChatGPT mark a black tile there, so both show on a light page.
- `tools/builddata/`: the Go program that writes `Data.lua`.
- `tools/buildchangelog/`: the Go program that writes `Changelog.lua` from `CHANGELOG.md`.
- `skills/warkit-gear-planner/SKILL.md`: the assistant skill that turns the saved file into a gearing page.
- `.github/workflows/release.yml`: the release build.
- `.github/workflows/update-data.yml`: regenerates the reward data.

## Changelog

`CHANGELOG.md` lists what changed in each version, newest first. Add a line under `## Unreleased` with every
change a player can notice, then run `go run .` in `tools/buildchangelog`: it writes `Warkit/Changelog.lua`,
which the window's Changelog tab shows.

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

If the version tag already exists, the run is skipped. No zip is committed to the repository.

The zip holds only the addon folder, with `README.md` and `CHANGELOG.md` beside its files. The skill file and
`docs/` stay in the repository.
