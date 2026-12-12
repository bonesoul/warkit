<p style="text-align:center"><img src="https://raw.githubusercontent.com/bonesoul/warkit/master/assets/logo.png" alt="Warkit logo"></p>

<h1 style="text-align:center">Warkit</h1>

<p style="text-align:center"><strong>Know your next PvP upgrade, and every step to it, without leaving the game.</strong><br>A PvP gear planner for WoW Forever, made for you and for your AI assistant:<br><img src="https://raw.githubusercontent.com/bonesoul/warkit/develop/assets/icons/grokbot.png" width="18" height="18" alt="GrokBot icon" style="vertical-align:middle"> GrokBot, <img src="https://raw.githubusercontent.com/bonesoul/warkit/develop/assets/icons/claude.png" width="18" height="18" alt="Claude icon" style="vertical-align:middle"> Claude Duet, <img src="https://raw.githubusercontent.com/bonesoul/warkit/develop/assets/icons/chatgpt.png" width="18" height="18" alt="ChatGPT icon" style="vertical-align:middle"> ChatGPT dots and others read what it saves and plan your gearing.</p>

<p style="text-align:center"><a href="https://github.com/bonesoul/warkit/releases/latest"><img src="https://img.shields.io/github/v/release/bonesoul/warkit?label=latest%20release&color=d9a520" alt="Latest release"></a></p>

<p style="text-align:center">Brought to you by <a href="https://wowtrack.gg/"><strong>wowtrack.gg</strong></a></p>

![The Paths tab: the upgrades of a gear slot as a tree, each reward with the steps to it](https://raw.githubusercontent.com/bonesoul/warkit/master/assets/screenshots/paths.jpg)

## Why Warkit

PvP gear in WoW Forever comes from honor vendors, battleground reputation vendors and battleground quests. Every reward has its own price: honor, Marks of Honor, gold, a PvP rank or a reputation standing. Working out what to go for next takes a spreadsheet or a row of browser tabs.

Warkit does it inside the game. Type `/warkit` and it answers three questions for the character you are on:

* **What is my next upgrade?** Every reward that beats what you wear, slot by slot.
* **What does it take?** The steps to each reward in order, with how far you are on every one of them.
* **Where do I go?** The vendor's zone and coordinates, and a pin on your map.

**It is made for AI assistants too.** Warkit saves your PvP progress, gear and bags to a plain file. Assistants such as <img src="https://raw.githubusercontent.com/bonesoul/warkit/develop/assets/icons/grokbot.png" width="18" height="18" alt="GrokBot icon" style="vertical-align:middle"> **GrokBot**, <img src="https://raw.githubusercontent.com/bonesoul/warkit/develop/assets/icons/claude.png" width="18" height="18" alt="Claude icon" style="vertical-align:middle"> **Claude Duet** and <img src="https://raw.githubusercontent.com/bonesoul/warkit/develop/assets/icons/chatgpt.png" width="18" height="18" alt="ChatGPT icon" style="vertical-align:middle"> **ChatGPT dots** read it and make your gearing plan: what to buy now, what to save for and where to farm it.

## Every upgrade as a path

Pick a gear slot and see its upgrades as a tree: what you wear on top, each reward under it, and under each reward the steps to it. Green is done, orange is started, and the step to take now has a white frame.

A reward shows its item level, how far it is above what you wear, and the share of its price you hold. Hover a step for the details.

![A vendor's tooltip on the Paths tab](https://raw.githubusercontent.com/bonesoul/warkit/master/assets/screenshots/paths-tooltip.jpg)

## Vendors on your map

A vendor's tooltip has the zone, the coordinates and the price. Click a battleground vendor and the world map opens with a pin on the vendor.

![The world map with a pin on the vendor](https://raw.githubusercontent.com/bonesoul/warkit/master/assets/screenshots/paths-map.jpg)

## Plan by rank or by battleground

Pick a rank to see the rewards it unlocks for you.

![The rewards of a rank on the Paths tab](https://raw.githubusercontent.com/bonesoul/warkit/master/assets/screenshots/paths-rank.jpg)

Pick a battleground to see the gear its vendor sells and its quests give.

![The rewards of a battleground on the Paths tab](https://raw.githubusercontent.com/bonesoul/warkit/master/assets/screenshots/paths-battleground.jpg)

## Your PvP progress on one page

Your rank and Rank Points with the rewards of the next rank, your honor and Marks of Honor, and your standing with the four battleground factions.

![The Overview tab](https://raw.githubusercontent.com/bonesoul/warkit/master/assets/screenshots/overview.jpg)

## Made to be read

Zoom the tree up to three times its size and drag it to move around, so a single path fills the view.

![A zoomed-in Paths tree](https://raw.githubusercontent.com/bonesoul/warkit/master/assets/screenshots/paths-zoom.jpg)

Or switch to a plain list: one row for each reward, with the step to take next.

![The Paths tab with the rewards as a list](https://raw.githubusercontent.com/bonesoul/warkit/master/assets/screenshots/paths-list.jpg)

Right-click a reward you are not interested in and it is no longer a reward to go for. The window can be resized and maximised.

## Use it with your AI assistant

Warkit is made to be used with an AI assistant as much as on its own. It saves your PvP progress to a plain file: honor, PvP rank and Rank Points, every reputation, Marks of Honor, currencies, equipped gear and bag contents. It updates the data by itself when you log in or out, when you open the window, and a moment after your honor, rank, reputation, bags or gear change.

Assistants such as <img src="https://raw.githubusercontent.com/bonesoul/warkit/develop/assets/icons/grokbot.png" width="18" height="18" alt="GrokBot icon" style="vertical-align:middle"> **GrokBot**, <img src="https://raw.githubusercontent.com/bonesoul/warkit/develop/assets/icons/claude.png" width="18" height="18" alt="Claude icon" style="vertical-align:middle"> **Claude Duet** and <img src="https://raw.githubusercontent.com/bonesoul/warkit/develop/assets/icons/chatgpt.png" width="18" height="18" alt="ChatGPT icon" style="vertical-align:middle"> **ChatGPT dots** read that file and make your PvP gearing plan:

* what you can buy right now, ranked by how big an upgrade it is;
* the next purchase and a saving plan: the honor, marks and reputation still missing;
* where to farm it fastest.

To set it up, hand the skill file from the [repository](https://github.com/bonesoul/warkit/blob/develop/skills/warkit-gear-planner/SKILL.md) to your assistant and ask it for your PvP gearing page. Ask again after you have played: it updates the same page and tells you what changed.

I use it with my assistant, GrokBot, which builds a gear progression page from it.

The file is `Account/YOUR ACCOUNT/SavedVariables/Warkit.lua` in the game folder. The game writes it on `/reload`, logout or exit.

## Quick start

1. Install Warkit and restart the game.
2. Type `/warkit`, or click the Warkit button on the minimap.
3. Pick a gear slot on the Paths tab and follow the step with the white frame.

There is nothing to set up. Warkit reads your character when you log in.

## Commands

* `/warkit` opens the window. The minimap button does the same.
* `/warkit summary` prints a short summary in chat: Honor Points, kills, battleground reputations, marks, gear and bags.
* `/warkit minimap` shows or hides the minimap button.
* `/warkit dump` saves your data now.

`/wk` works in place of `/warkit`.

## Questions

**Does it change anything in the game?**
No. Warkit reads your character's data, shows it in its own window and saves a file. It never buys, equips or moves anything.

**Does it work for my class and faction?**
Yes. It covers Horde and Alliance and every class, and lists only gear your character can use that beats what you have equipped.

**What gear does it know?**
The honor vendor gear (the rare Premier sets, the epic upgrades with their Emboldened Seals, rank 14 weapons, cloaks and insignia), the reputation rewards of Warsong Gulch, Arathi Basin, Alterac Valley and Darkspear Islands, and the battleground quest rewards.

**Where do the prices come from?**
The reward list ships inside the addon. Prices can change with a game update, so the vendor is the final word. Some Horde honor prices are taken from the Alliance piece in the same slot, and a few Alterac Valley items have no known required standing.

**Does it go online?**
No. Nothing is fetched while you play.

## Credits

* Item lists, sides, classes, honor and mark costs and battleground quests: [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings), MIT License, Copyright (c) AllTheThings WoW Addon.
* Item facts, gold prices and required standings: the WoW Forever client tables, read through wago.tools.
* Required PvP ranks, and the facts of items the client tables have no row for: [Wowhead's WoW Forever database](https://www.wowhead.com/forever).

## Feedback

Found a wrong price or a missing reward? Tell me on GitHub: [github.com/bonesoul/warkit](https://github.com/bonesoul/warkit/issues)

## Brought to you by wowtrack.gg

Warkit is brought to you by [wowtrack.gg](https://wowtrack.gg/), my PvP and PvE tracker, tools and guides.
