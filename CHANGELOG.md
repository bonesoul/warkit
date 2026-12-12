# Changelog

What changed in each version of Warkit, newest first. The same list is shown in game on the window's Changelog
tab: `Warkit/Changelog.lua` is written from this file by `tools/buildchangelog`.

## 1.3.0 - 2026-12-12

### New

- Honor & Rank tab: your rank and Rank Points, the rewards of the next rank, your Marks of Honor, and the ladder
  of all 14 ranks with what each rank gives and how many of your gear pieces need it.
- Reputation tab: your standing with the four battleground factions, and how many rewards each standing opens.
- Settings tab: the minimap button, saving your data now, and putting the window back in the middle of the
  screen.
- Changelog tab: this list, in game.
- Guide tab: what the statuses mean, where rewards come from, and the commands.
- `/warkit side alliance`, `/warkit side horde` and `/warkit side off` show the window as the other faction sees
  it. The choice is never saved.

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
