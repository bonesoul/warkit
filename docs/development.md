# Development

## Reward data

The window reads `Warkit/Data.lua`, a generated file that is committed to the repository and
shipped in the zip. Nothing is fetched while you play.

- The battleground quests and their rewards come from
  [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings) (MIT License, Copyright (c) AllTheThings WoW
  Addon). So do the vendor items no client table lists: twenty battleground items sold to both sides, such as
  consumables and runes, and the five open items below. For everything else AllTheThings is the check: the
  builder reports each place where it differs from the client tables or lacks what they have.
- The item list starts from the client tables: the pieces of the Premier sets, everything the vendor tables
  of the appearance collection say a PvP vendor sells, the seals, insignias and battle standards by their
  names, the mounts for one side's races at the PvP mounts' level and price, rare and epic gear with a gold
  price that needs standing with a battleground's faction, and the battleground items that come in a form for
  each side (see sides below).
- An item's battleground is that of its vendor, of the faction it needs standing with, or of its twin. Failing
  those, it is the battleground the item's spell is tied to: a spell can require an area, and when the only
  area a used item's spell allows is a battleground, the item belongs there. A spell allowed in a list of
  areas says nothing. The same link is a check on every item that has one, quest rewards included.
- Honor and mark prices come from a rule in `rules.go`: the price follows an item's quality, item level and
  slot, and a seal's follows the slot it upgrades. The client's item table marks what is bought for honor
  (a flag), and its cost table has every price as a row, but no table ties an item to its row, so the rule is
  kept by hand. A price of the rule that is no row of the cost table is reported and not used. AllTheThings
  records the price of one side's items: each is compared with the rule, and a difference is reported. An item
  whose price AllTheThings does not record is marked `mirrored` in the data file.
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
- Which vendor sells an item comes from the same vendor tables. For an item they do not list, the vendor is
  worked out, not read: an item that needs standing with a battleground's faction is given that faction's
  supply officer, and failing that `rules.go` decides: a battleground item is sold by the supply officer of
  its battleground and side, a mount by the hall's mount vendor, an accessory of a rank by the hall's officer
  accessory vendor. The report counts the three kinds apart. AllTheThings is compared.
- An item sold to both sides has a vendor on each side and needs standing with that side's faction. The data
  file writes both (`npcs` and `factions`, keyed `H` and `A`) and the window reads the character's own. When
  the item's own row gives a standing and no faction, the factions are the two of its battleground; the
  builder does not wait for AllTheThings to name one.
- The client has no row for a vendor creature, so `rules.go` lists the PvP vendors by name, side and
  battleground. The builder checks the list against the reputation each vendor's stock needs and against
  AllTheThings. Where a vendor stands comes from the client too: the vendor tables carry a world position, and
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
- `tools/builddata/rules.go` holds the few facts no source has in a readable place: the PvP vendors, the
  honor prices, the rewards of the Gurubashi Arena, the two battle tabard quests and the consumables that
  are left out.

What no client table holds is a vendor's stock with its honor and mark prices: the game server sends that
when the vendor's window opens. The price rule of `rules.go` was fitted to the prices known for this build,
so a game update can outdate it: the vendor is the final word. The builder's report shows when a price of
the rule leaves the client's cost table and when AllTheThings records a different one.

A source that cannot be reached stops the run with an error, and the data file stays as it is. The hotfix
file is the exception, as said above.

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

A problem stops the run, and the data file stays as it is until a person has looked, so the weekly workflow
commits nothing. These are problems:

- A row of the client's cost table that `honorCostRows` of `rules.go` lists and that changed: another price,
  more than honor and marks, or no honor any more. No table says which item uses which cost row, so the
  prices have to be looked at again, and the list in `rules.go` updated. The message names the items the price
  rule gives the row's old price, the upgrades that need one of them as their seal, and the other listed rows
  with that price: any of those items may be the ones. A row that is new or gone is a warning.
- An honor price of `rules.go` that an item needs and that is no row of the cost table.
- An item the client flags as bought for honor that no price rule fits, such as an item of a new item level.
  A price AllTheThings records for it may be the old one, so it is not used.
- An item of an honor vendor with no price at all.
- An item that loses a part of what it is got for in the data file being replaced: its honor, its gold, one
  kind of mark, or the piece or seal of an upgrade. The message gives the old and the new price whole, and says
  whether the item is got another way, paid for otherwise, asks for less or has no price left. When that is
  right, run once with `-allow-lost` and the item's id (several with commas). An amount that changes is a
  warning with both prices.
- A data file to replace that is there and cannot be read, or whose items table holds a line this program
  cannot read whole (an item on several lines, a price that is no number, a field written twice), or that ends
  before its items table is closed, as a file cut off while it was written would. Blanks may
  be written in any way. The report says how many items of the old file were read, how many have a price and
  how many are upgrades. With no file there, the run goes on and says that no price was compared.
- An epic piece without its rare piece or its seal.
- A battleground item that needs a standing and names no faction, or not its battleground's faction for each
  side it is sold to (the window would ask for the wrong standing or none), or an item that names a vendor or
  a quest the data does not hold.

`go test` in `tools/builddata` checks the reader of the hotfix file, the reader of AllTheThings' vendor lines,
the comparison of the cost rows and the reader of the old data file.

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
