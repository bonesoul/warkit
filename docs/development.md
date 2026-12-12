# Development

## Reward data

The window reads `Warkit/Data.lua`, a generated file that is committed to the repository and
shipped in the zip. Nothing is fetched while you play.

- Honor and mark costs and the battleground quests come from
  [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings) (MIT License, Copyright (c) AllTheThings WoW
  Addon). So do the vendor items no client table lists, with their battleground: items without an appearance,
  such as rings, trinkets and consumables.
- The item list starts from the client tables: the pieces of the Premier sets and everything the vendor tables
  of the appearance collection say a PvP vendor sells. An item's battleground is that of its vendor, or of the
  faction it needs standing with. AllTheThings is compared, and each difference is reported.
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
  `GlobalStrings` table lists the titles of each side. Where the tables say nothing, AllTheThings' word stands:
  about fifty battleground vendor items without an appearance, a faction or a telling name, such as
  consumables and rings. Where both speak, the builder reports each difference and uses the tables.
- Which vendor sells an item comes from the same vendor tables. For an item they do not list, `rules.go`
  decides: a battleground item is sold by the supply officer of its battleground and side, a mount by the
  hall's mount vendor, an accessory of a rank by the hall's officer accessory vendor. AllTheThings is compared.
- An item sold to both sides has a vendor on each side and needs standing with that side's faction. The data
  file writes both (`npcs` and `factions`, keyed `H` and `A`) and the window reads the character's own.
- The client has no row for a vendor creature, so `rules.go` lists the PvP vendors by name, side and
  battleground. The builder checks the list against the reputation each vendor's stock needs and against
  AllTheThings. Where a vendor stands comes from the client too: the vendor tables carry a world position, and
  `UiMapAssignment` turns it into a place on the zone's map. A vendor the tables do not place keeps
  AllTheThings' position.
- Items that exist only as a server hotfix have no row in the client's item table. Their facts are read from
  the item feed of [Wowhead's WoW Forever database](https://www.wowhead.com/forever), one request per item.
  With `-check` the builder also reads the rank in each Wowhead tooltip and reports where it differs from the
  client's table.
- `tools/builddata/rules.go` holds the few facts no source has in a readable place: the PvP vendors, the
  rewards of the Gurubashi Arena, the two battle tabard quests and the consumables that are left out.

What no client table holds is a vendor's stock with its honor and mark prices: the game server sends that
when the vendor's window opens. The client's cost table has the price rows, but nothing in the client says
which item uses which row, so the item-to-price link is the part that still comes from AllTheThings.

A source that cannot be reached stops the run with an error, and the data file stays as it is.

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
