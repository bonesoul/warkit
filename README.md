<p align="center">
  <img src="assets/logo.png" width="160" alt="Warkit logo">
</p>

<h1 align="center">Warkit</h1>

<p align="center">
  <b>Know your next PvP upgrade, and every step to it, without leaving the game.</b><br>
  A PvP gear planner for WoW Forever, made for you and for your AI assistant:<br>
  <img src="assets/icons/grokbot.png" width="18" height="18" align="absmiddle" alt="GrokBot icon"> GrokBot, <img src="assets/icons/claude.png" width="18" height="18" align="absmiddle" alt="Claude icon"> Claude Duet, <img src="assets/icons/chatgpt.png" width="18" height="18" align="absmiddle" alt="ChatGPT icon"> ChatGPT dots and others read what it saves and plan your gearing.
</p>

<p align="center">
  <a href="https://www.curseforge.com/wow/addons/warkit-forever"><img src="https://img.shields.io/curseforge/dt/1868602?label=CurseForge%20downloads&color=f16436" alt="CurseForge downloads"></a>
  <a href="https://github.com/bonesoul/warkit/releases/latest"><img src="https://img.shields.io/github/v/release/bonesoul/warkit?label=latest%20release&color=d9a520" alt="Latest release"></a>
</p>

<p align="center">
  Brought to you by <a href="https://wowtrack.gg/"><b>wowtrack.gg</b></a>
</p>

<p align="center">
  <a href="https://www.curseforge.com/wow/addons/warkit-forever"><b>Get it on CurseForge</b></a> ·
  <a href="https://github.com/bonesoul/warkit/releases/latest">Download the zip</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#install">Install</a> ·
  <a href="#commands">Commands</a> ·
  <a href="#use-it-with-your-ai-assistant">Assistants</a> ·
  <a href="#questions">Questions</a>
</p>

![The Paths tab: the upgrades of a gear slot as a tree, each reward with the steps to it](assets/screenshots/paths.jpg)

## Why Warkit

PvP gear in WoW Forever comes from honor vendors, battleground reputation vendors and battleground quests. Every
reward has its own price: honor, Marks of Honor, gold, a PvP rank or a reputation standing. Working out what to
go for next takes a spreadsheet or a row of browser tabs.

Warkit does it inside the game. Type `/warkit` and it answers three questions for the character you are on:

- **What is my next upgrade?** Every reward that beats what you wear, slot by slot.
- **What does it take?** The steps to each reward in order, with how far you are on every one of them.
- **Where do I go?** The vendor's zone and coordinates, and a pin on your map.

**It is made for AI assistants too.** Warkit saves your PvP progress, gear and bags to a plain file. Assistants
such as <img src="assets/icons/grokbot.png" width="18" height="18" align="absmiddle" alt="GrokBot icon"> **GrokBot**, <img src="assets/icons/claude.png" width="18" height="18" align="absmiddle" alt="Claude icon"> **Claude Duet** and <img src="assets/icons/chatgpt.png" width="18" height="18" align="absmiddle" alt="ChatGPT icon"> **ChatGPT dots** read it and make your gearing plan: what to
buy now, what to save for and where to farm it. The skill file that tells them how is in this repository; see
[Use it with your AI assistant](#use-it-with-your-ai-assistant).

## Features

- **Every upgrade as a path.** Pick a gear slot and see its upgrades as a tree: what you wear on top, each reward
  under it, and under each reward the steps to it. Green is done, orange is started, and the step to take now has
  a white frame.
- **The whole price, not just the honor.** Rank, standing, honor, Marks of Honor and gold, each with a progress
  bar. A reward shows its item level, how far it is above what you wear, and the share of its price you hold.
- **Vendors on your map.** A vendor's tooltip has the zone, the coordinates and the price. A click puts a pin on
  the world map.
- **Only what you can use.** Gear for your class, armor type and faction, and only when it beats what you have
  equipped. Both factions and every class are covered.
- **Plan by battleground or by rank.** See what a battleground's vendor and quests give, what the Gurubashi
  Arena gives, or what the next rank unlocks.
- **See what you can buy now.** One list of every reward you already have the rank, standing, honor, marks and
  gold for.
- **Your PvP progress on one page.** Rank and Rank Points, honor, Marks of Honor and your standing with the four
  battleground factions.
- **Ready for your AI assistant.** Your progress, gear and bags are saved to a plain file on their own, and a
  ready-made skill file tells GrokBot, Claude Duet, ChatGPT dots or any other assistant how to turn it into a
  gearing plan.
- **Made to be read.** Zoom the tree up to three times its size and drag it around, switch to a plain list, skip
  the rewards you do not want, resize or maximise the window.
- **Safe and light.** Warkit only reads. It never buys, equips or moves anything, and it fetches nothing while
  you play: the reward list ships inside the addon.

## Screenshots

Taken in game on a level 60 Horde rogue. Click a picture to see it in full size.

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="assets/screenshots/overview.jpg" alt="The Overview tab"><br>
      <b>Overview.</b> Your rank with the rewards of the next one, honor, marks, battleground standings and
      your gear in short.
    </td>
    <td width="50%" valign="top">
      <img src="assets/screenshots/paths-tooltip.jpg" alt="A vendor's tooltip on the Paths tab"><br>
      <b>Step details.</b> Hover a step. A vendor's tooltip has the zone, the coordinates and the price.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <img src="assets/screenshots/paths-map.jpg" alt="The world map with a pin on the vendor"><br>
      <b>Map pin.</b> Click a battleground vendor to open the world map with a pin on the vendor.
    </td>
    <td valign="top">
      <img src="assets/screenshots/paths-zoom.jpg" alt="A zoomed-in Paths tree"><br>
      <b>Zoom.</b> Up to three times the size, dragged to move around, so a single path fills the view.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <img src="assets/screenshots/paths-rank.jpg" alt="The rewards of a rank on the Paths tab"><br>
      <b>By rank.</b> Pick a rank to see the rewards it unlocks for you.
    </td>
    <td valign="top">
      <img src="assets/screenshots/paths-battleground.jpg" alt="The rewards of a battleground on the Paths tab"><br>
      <b>By battleground.</b> The gear a battleground's vendor sells and its quests give.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <img src="assets/screenshots/paths-list.jpg" alt="The Paths tab with the rewards as a list"><br>
      <b>List view.</b> The rewards as a list in place of the tree: one row each, with the step to take next.
    </td>
    <td valign="top">
      <img src="assets/screenshots/paths-skipped.jpg" alt="A skipped reward on the Paths tab"><br>
      <b>Skip a reward.</b> Right-click a reward you are not interested in. It fades and is no longer a reward
      to go for.
    </td>
  </tr>
</table>

<details>
<summary>The Changelog, About and Settings tabs</summary>
<br>

![The Changelog tab](assets/screenshots/changelog.jpg)

![The About tab](assets/screenshots/about.jpg)

![The Settings tab](assets/screenshots/settings.jpg)

</details>

## Install

With the CurseForge app: install [Warkit](https://www.curseforge.com/wow/addons/warkit-forever), restart the game
and type `/warkit`.

By hand:

1. Download `Warkit-<version>.zip` from the [latest release](https://github.com/bonesoul/warkit/releases/latest).
2. Unzip it and copy the `Warkit` folder into `Interface\AddOns` in the game folder.
3. Restart the game. A `/reload` does not pick up a newly added addon.
4. Type `/warkit`, or click the Warkit button on the minimap.

There is nothing to set up. Warkit reads your character when you log in.

## Commands

| Command | What it does |
| --- | --- |
| `/warkit` | Opens the window. The minimap button does the same. |
| `/warkit summary` | Prints a short summary in chat: Honor Points, kills, battleground reputations, marks, gear and bags. |
| `/warkit minimap` | Shows or hides the minimap button. Drag the button to move it around the minimap. |
| `/warkit dump` | Saves your data now. |

`/wk` works in place of `/warkit`.

In the window, drag the grip in the bottom right corner to resize it, and right-click the grip for the usual
size. The button beside the close button maximises the window. On the Paths tab, the mouse wheel or the slider
zooms the tree.

## Questions

**Does it change anything in the game?**
No. Warkit reads your character's data, shows it in its own window and saves a file. It never buys, equips or
moves anything.

**Does it work for my class and faction?**
Yes. It covers Horde and Alliance and every class, and lists only gear your character can use.

**What gear does it know?**
The honor vendor gear (the rare Premier sets, the epic upgrades with their Emboldened Seals, rank 14 weapons,
cloaks and insignia), the reputation rewards of Warsong Gulch, Arathi Basin, Alterac Valley and Darkspear
Islands, and the battleground quest rewards.

**Where do the prices come from?**
The reward list ships inside the addon. Item lists and honor and mark costs come from
[AllTheThings](https://github.com/ATTWoWAddon/AllTheThings); item facts, gold prices, required standings and
required PvP ranks come from the WoW Forever client tables. Prices can change with a game update, so the vendor is
the final word.

**Does it go online?**
No. Nothing is fetched while you play.

## Use it with your AI assistant

Warkit is made to be used with an AI assistant as much as on its own. It saves your PvP progress to a plain
file: honor, PvP rank, every reputation, Marks of Honor, currencies, equipped gear and bag contents. It updates
the data by itself when you log in or out, when you open the window, and a moment after your honor, rank,
reputation, bags or gear change.

Assistants such as <img src="assets/icons/grokbot.png" width="18" height="18" align="absmiddle" alt="GrokBot icon"> **GrokBot**, <img src="assets/icons/claude.png" width="18" height="18" align="absmiddle" alt="Claude icon"> **Claude Duet** and <img src="assets/icons/chatgpt.png" width="18" height="18" align="absmiddle" alt="ChatGPT icon"> **ChatGPT dots** read that file and make your PvP
gearing plan:

- what you can buy right now, ranked by how big an upgrade it is;
- the next purchase and a saving plan: the honor, marks and reputation still missing;
- where to farm it fastest.

To set it up:

1. Hand [skills/warkit-gear-planner/SKILL.md](skills/warkit-gear-planner/SKILL.md) to your assistant. It is the
   skill file that tells the assistant where the saved file is and how to read it.
2. Ask it for your PvP gearing page.
3. Ask again after you have played. It updates the same page and tells you what changed.

The file was first written for GrokBot, the author's assistant bot. Any other script can read it too: it is
plain, flat Lua. Where the file is and what is in it: [docs/saved-file.md](docs/saved-file.md).

## Feedback

Found a wrong price or a missing reward? [Open an issue](https://github.com/bonesoul/warkit/issues).

If Warkit saved you a spreadsheet, a star on this repository helps other players find it.

## Brought to you by wowtrack.gg

Warkit is brought to you by [wowtrack.gg](https://wowtrack.gg/), the author's PvP and PvE tracker, tools and
guides.

## Credits

- Item lists, sides, classes, honor and mark costs and battleground quests:
  [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings), MIT License, Copyright (c) AllTheThings WoW Addon.
- Item facts, gold prices, required standings and PvP ranks: the WoW Forever client tables, read through
  [wago.tools](https://wago.tools).
- The facts of items the client tables have no row for:
  [Wowhead's WoW Forever database](https://www.wowhead.com/forever).

## For developers

How the reward data is generated, the repository layout and the release steps:
[docs/development.md](docs/development.md).
