---
name: Warkit gear planner
description: Use when the user asks what PvP gear they can buy, how close they are to the next PvP item, where to farm honor/marks/reputation, or to build or update their PvP gearing page from the Warkit addon. Manual, on request.
---

# Warkit gear planner

Turns the **Warkit** addon's saved data into a PvP gearing Page: what the character can buy now, every PvP item they could work toward, what each one still needs, and where to farm it fastest.

## 0. Before the first run
Ask the user only for what you can't find yourself:
- Which character (name) to plan for, if the file holds several.
- Where their WoW install is, if you can't find the SavedVariables file (step 1).
Remember the character, the file path and the Page URL for later runs. Update the same Page each time; never make a second one.

## 1. Get the data
The addon writes `WTF\Account\<ACCOUNT>\SavedVariables\Warkit.lua` inside the WoW folder (macOS: `WTF/Account/<ACCOUNT>/SavedVariables/`). It only refreshes on `/reload` or logout, so if the timestamp is old, ask the user to `/reload` and wait.
- **Registered computer:** locate the file with a search under the WoW folder. If copying it to your box fails (some drives or synced folders can't be copied directly), first copy it with a Shell command on that computer into a plain folder in the user's home directory, then copy that to your box.
- **No registered computer:** ask the user to attach the file in chat.
- Optional: if the user also runs a gear/bag export addon, use it for equipped items. Otherwise use the equipped data in this addon's file if present, or ask the user for a screenshot of their character panel.

## 2. Parse it
- The file is a Lua table assignment. Parse it with a small script (convert to JSON). **Inspect the structure first**: the top level is keyed by character, and the layout can change between addon versions, so iterate entries instead of hard-coding keys.
- Read per character: name, class, level, faction, the update time, honor (current points, cap, kills), marks of honor per battleground (bags + bank), reputations (name, standing, bar values), currencies, PvP rank if the game version has ranks, and the `api_available` flags, which show what this client supports.
- If a field is missing because the client doesn't support it, say so on the Page; never guess it.

## 3. Build the PvP gear catalogue
Data sources, in the order to try them:
- **The addon's own reward list**: `Interface\AddOns\Warkit\Data.lua` next to the addon (also `Warkit/Data.lua` in https://github.com/bonesoul/warkit). It is a Lua table, `WarkitData`, with `items` (name, quality, item level, inventory type, classes, armor, side, source, honor, marks, gold in copper, PvP rank, faction and standing), `vendors` (name, side, map position) and `quests`. Its header comment explains every field. Start here: it already covers honor vendors, battleground reputation vendors and battleground quest rewards for both sides.
- **The saved file** (step 1) for what the character holds and wears. The in-game panel (`/warkit show`) shows the same plan, so a screenshot of it is a quick cross-check.
- **AllTheThings** (https://github.com/ATTWoWAddon/AllTheThings, MIT): item lists, sides, classes, honor and mark costs, quests. The addon's list is built from it.
- **The game client tables on wago.tools** (https://wago.tools/db2, the WoW Forever build): item facts, stats, gold prices, required standings, icons.
- **A database site for the user's game version** for anything still missing, such as stats text and farming notes.

Rules:
- Use the addon's list as given; items marked `mirrored` or `unchecked` there have a price that was not confirmed, so say so. If a site the user can't open is blocked in their country, don't link it.
- Cover every PvP vendor source for the character's class and faction: honor gear, battleground reputation rewards, and mark-cost items, across all slots the class can use.
- Record each item's name, id, slot, armor type, item level, key stats, full cost (honor, marks by type, gold), requirements (reputation standing, rank), vendor, and icon.
- Mark anything you couldn't confirm for this game version as **unverified**. Never invent costs, stats or requirements.
- Save it as a JSON file on your box and reuse it next time, refreshing only when asked or when it looks out of date.

## 4. Work out progress
- For each item: can the character buy it now (every cost and requirement met)? If not, list exactly what is missing and show the progress.
- Compare each item to what is equipped in that slot: the item-level change plus a short stat note weighted for the class and spec. Say the score is your own heuristic.
- Recommend the next purchase and a saving plan: total honor still needed, marks needed per battleground, and reputation needed.

## 5. Where to farm
Research for the user's game version and region specifically, and cite each source:
- Which battleground pays best right now, including weekly bonus or "Call to Arms" rotations with their dates (convert to the user's time zone), daily/weekly PvP quests, and holiday events.
- Marks per win and per loss, mark turn-in quests, and reputation gain per source.
- Give numbers only where a source states them, and label estimates as estimates.
- End with a short ordered routine that matches the saving plan (for example, "this week farm X for honor, next week Y for marks").

## 6. The Page
Build it as a Canvas (load the canvas skill first). Sections:
- **Header:** character, honor with a bar to the cap, marks per battleground, PvP reputation bars, and data timestamps in the user's time zone.
- **Buy now:** affordable items ranked by upgrade. If nothing is affordable, say so and show the closest items.
- **Next purchase and saving plan.**
- **Best place to farm.**
- **Gear by slot:** equipped item next to the best PvP option for each slot.
- **All PvP gear:** a table the user can sort and filter by slot, source, affordability and verification, with what is missing for each item.
- **Sources and caveats.**
Style: every item, currency (honor, marks, gold/silver/copper) and faction shows its icon inline at about 1.05em, vertically centered with the text. A Page holds a limited number of uploaded images, so pack icons into one sprite sheet. Keep table columns aligned, and put sub-details on their own lines.

## 7. Report
Each run, tell the user what changed since last time: new honor and mark totals, items that became affordable, reputation gains, and the recommended next buy. Then link the Page.
