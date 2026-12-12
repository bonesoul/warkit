# Changelog

What changed in each version of Warkit, newest first. The same list is shown in game on the window's Changelog
tab: `Warkit/Changelog.lua` is written from this file by `tools/buildchangelog`.

## 1.5.0 - 2026-12-13

### New

- The Paths list has a "Ready to buy" entry on top: every reward you have the rank, the standing, the honor,
  the marks and the gold for right now, each with its vendor. Gear is listed only when it beats what you wear;
  tabards, mounts and battle standards are listed until you own them.
- The Paths list has a "Gurubashi Arena" entry beside the four battlegrounds: what the arena's treasure chest
  holds and what its quest gives, with the steps to each. Arena Master, Arena Grand Master and the four arena
  bracers are new in the reward data.
- More rank rewards, each under its rank on the Paths tab with its vendor and price: the two tabards of each
  side (rank 1 and rank 6), the Greater Insignia (rank 2), the Battle Standard (rank 7) and the four mounts
  of each side (rank 11).
- The battle tabards of the Darkspear Islands, Darkspear Battle Tabard and Theramore Battle Tabard, with the
  quest that gives them.
- More Darkspear Islands rewards. Many of them had only a name in the reward data, so they never showed as an
  upgrade; they now have their price, standing and item level. Three Alliance rewards are new: Theramore
  Signet, Militant's Band and Seal of the Expedition.
- The Horde hunter's rare helm, Premier Chain Headguard, was missing. It is listed now, and its epic upgrade
  names it as the piece to hold.

### Changed

- A gear slot on the Paths tab shows every upgrade. It used to show the six with the highest item level and
  count the rest as "smaller upgrades left out".
- "Ready to buy" in the bottom line of the window and on the Overview tab counts every reward you can buy
  now. It used to count one per gear slot, so a tabard or a mount was never counted.
- The Paths list has four parts: Buy Now, Gear Slots, Battlegrounds & Arena, and Ranks & Rewards.
- A tabard reads "Tabard" and a mount reads "Mount" where an item level stood.
- A rank reward that an officer's vendor sells names the vendor: the rank 3 cloaks, the rank 4 neck pieces
  and the new rank rewards.
- A vendor's map pin is where the game's own data puts the vendor, so it can be a little off from where it
  was.

### Fixed

- A battleground reward sold to both sides showed one side's vendor and asked for that side's standing, so a
  Horde character could be sent to the Alliance's supply officer. Each side now sees its own vendor and its
  own faction.

## 1.4.0 - 2026-12-12

### New

- Paths tab: pick a gear slot on the left and see its upgrades as a tree on the right. What you wear is on top,
  each reward hangs under it, and under each reward are the steps to it in order: the rank or standing it needs,
  the pieces to hold, the honor and marks to save, and where to buy it or which quest gives it. The step that
  buys the reward shows its gold price. A step is
  green when done, orange when started, blue for a quest and grey when still to do. Hover a step for the
  details. The list also has the 14 ranks, each with its badge: pick one to see the rewards it unlocks for you,
  each with its steps. A click on a rank step opens that rank.
- The step to take now has a white frame in every column of a Paths tree: the first step not done yet, or the
  vendor when everything is ready.
- Right-click a reward on the Paths tab when you are not interested in it. It fades, moves to the end, shows
  "Skipped" and is no longer a slot's reward to go for. Right-click it again to bring it back.
- Click a battleground vendor's card on the Paths tab to close the window and open the world map at the vendor,
  with the game's own pin on the spot.
- The Paths list can be shown as a grid of icons (the two small buttons above it), and each of its three
  parts folds with a click on its title. A slot nothing can better, a rank you have reached and a battleground
  you are Exalted with get a tick.
- Under the title of a Paths tree there is a sentence about it, such as how many upgrades the slot has and
  which one is closest, and a zoom slider: down to half the size so more of the tree fits, up to three times
  the size to follow a single path. The mouse wheel over the tree zooms too, around the spot under the mouse;
  hold Shift to scroll with it. Zoomed in, the tree keeps its layout: drag it to move around in it.
- A reward's item level on the Paths tab reads "ilvl 65", with in green how far it is above what you wear. The
  number is coloured by how it stands to your own level: grey far under it, white under it, green at it, blue
  a little above it and purple well above it.
- The share of a reward's price you hold, such as "30%", has the vendor's bag before it on the Paths tab.
- Honor and marks on the Paths cards read as "5,206 / 11,650 Honor" with what is still to go under it, the
  honor or mark icon after the amount.
- A vendor's tooltip on the Paths tab has a line each for the zone, the coordinates and the price.
- The rewards on the Paths tab can be shown as a list instead of a tree (the two small buttons under the
  title): one row per reward with its item level or slot, its status, a progress bar and the step to take next.
- The Paths list has the four battlegrounds too: pick one to see the gear its vendor sells and its quests give
  that your character can use, each with its steps. On top is your standing with the battleground's faction.
  A vendor sells the same piece for several level ranges; only the best one you can use is shown.
- Every card of the Paths tab has a thin progress bar under its text: how much of the honor or marks you
  hold, how far you are to the rank or the standing, and for a reward the share of its whole price. The bar is
  red, then orange, then yellow as it fills, and green when that step is done.
- Opening the window, with `/warkit` or the minimap button, saves your data, so the saved file is as fresh as
  what the window shows.
- The window can be resized: drag the grip in its bottom right corner to any width and height. A larger window
  shows more of each list; a smaller one is scaled down as a whole. The size is remembered, and a right-click on
  the grip brings back the usual size. The usual size is larger than the window used to be.

- Quest rewards know whether you already did the quest, as the game itself tells it. On the Paths tab a quest
  card says "Completed" in green, "In your quest log" in orange, or stays blue when you have not started it.
  A reward whose quest you already completed is shown as done, in green with "Quest done", and is no longer
  counted as a quest reward waiting for you, since a quest gives its reward only once.

### Changed

- The window has five tabs: Overview, Paths, Changelog, About and Settings. The Gear, All Gear, Honor & Rank
  and Reputation tabs are gone: Overview and Paths do their job.
- The window opens on the new Overview tab. It has what was on the left of Honor & Rank (your rank and Rank
  Points, the next rank's rewards, your progress and Marks of Honor), and beside it your standing with the four
  battleground factions and your gear in short. A click on a battleground opens its rewards on the Paths tab.
- The Guide tab is now the About tab: the addon's version, author and source, the guild it comes from with its
  website, the commands, the sources of the data in a list with their icons (AllTheThings, wago.tools and
  wowtrack.gg), and how assistants such as GrokBot, Claude Duet and ChatGPT
  dots can use your saved data, which Warkit also saves on its own when your progress changes or the window
  opens. An address can
  be copied: click it and press Ctrl+C.
- The Settings tab no longer has a button for the window's position.
- A button beside the window's close button maximises it: the window fills the screen, and a second click
  gives it back the size and place it had. A window left maximised opens maximised.
- The line under the window's top art shows your class and side with their icons.
- Your Marks of Honor are in the bottom line of the window, next to your honor, on every tab.
- `/warkit` on its own now opens the window; `/warkit show` still works. The summary in chat moved to
  `/warkit summary`.
- Prices and what you still need show the game's icons in place of words: honor, each battleground's Mark of
  Honor, gold and silver coins, the badge of a required rank, and a quest marker for quest rewards.
- The bottom line of the window shows the same icons next to its numbers.
- Every reward row has a progress bar under its text, as wide as the share of the price you hold: red, then
  orange, then yellow as you get closer, green when it is ready to buy and blue for a quest reward.

### Fixed

- The art along the top of the window no longer smears between its ends and the medallion: the rails are
  plain at every width.
- The names over other characters' heads no longer show through the window. The window still steps behind the
  game's own prompts, such as a battleground invitation or a ready check, and behind the world map.

## 1.3.0 - 2026-12-12

### New

- Honor & Rank tab: your rank and Rank Points, the rewards of the next rank, your Marks of Honor, and the ladder
  of all 14 ranks with what each rank gives and how many of your gear pieces need it.
- Reputation tab: your standing with the four battleground factions, and how many rewards each standing opens.
- Settings tab: the minimap button, saving your data now, and putting the window back in the middle of the
  screen.
- Changelog tab: this list, in game.
- Guide tab: what the statuses mean, where rewards come from, and the commands.

### Changed

- The window is rebuilt as one framed panel with tabs on its right edge, in place of the main panel, the
  next-upgrade card and the sub-windows.
- The Gear tab shows honor, the four Marks of Honor and your rank in tiles on top, every gear slot with its best
  PvP reward, the next upgrade, and the closest upgrade of every slot.
- The All Gear tab shows the full reward list next to what you wear in the chosen slot and that slot's other
  rewards.
- A crown in both factions' colors runs along the top of the window.
- The Minimap Button and Save Data buttons moved from the top of the window to the Settings tab.
- Your character's full name is shown, both parts.

## 1.2.0 - 2026-12-12

### New

- The in-game window, `/warkit show`: slot by slot, every PvP reward your character can use that beats what you
  wear, with its price and what you still need (honor, Marks of Honor, gold, PvP rank or reputation standing).
- Reward data that comes with the addon: honor vendor, battleground vendor and battleground quest rewards with
  their prices and requirements.
- A minimap button and an addon icon.
- Your PvP rank and Rank Points are saved to the file.
- A quest reward that both factions can earn lists the quest of your own faction.
- Quest rewards have their own Quest status.

### Changed

- The addon is now called Warkit: `/warkit` and `/wk` are its chat commands, and `Warkit.lua` is its saved file.
- Rewards whose required standing is not known are ranked last.

### Fixed

- Escape closes an open sub-window first and keeps the main window open.

## 1.1.0 - 2026-12-12

### New

- Equipped gear is saved: the item in every slot, with item level, quality and enchant and gem data.
- Bag contents are saved: every item with its count, plus total and free slots.

## 1.0.0 - 2026-12-12

### New

- First release. Saves your honor, reputation, Marks of Honor and currencies to a file that tools outside the
  game can read.
