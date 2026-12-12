-- Warkit: the in-game window (/warkit): one framed window with side
-- tabs for the gear slots, the full gear list, honor and rank, the
-- battleground reputations and a short guide.
--
-- It works out, slot by slot, the PvP rewards from Data.lua that this character can
-- use and that beat what is equipped, with what each still needs: honor,
-- Marks of Honor, gold, PvP rank or reputation standing.
--
-- Plain frames, no libraries. Everything that touches the game API goes
-- through pcall, so a missing function shows less instead of raising an error.

local PREFIX = "|cff33ff99Warkit|r: "
local HONOR_CURRENCY_ID = 1792
local PVP_RANK_CURRENCY_ID = 3473
local PVP_RANK_FACTION_ID = 2800
local MAX_PER_SLOT = 6

local function say(text)
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
    pcall(DEFAULT_CHAT_FRAME.AddMessage, DEFAULT_CHAT_FRAME, PREFIX .. tostring(text))
  end
end

-- Calls space.name(...) or the global name(...). Returns the results, or nil.
local function api(space, name, ...)
  local fn
  if space then
    local t = _G[space]
    fn = type(t) == "table" and t[name] or nil
  else
    fn = _G[name]
  end
  if type(fn) ~= "function" then return nil end
  local results = { pcall(fn, ...) }
  if not results[1] then return nil end
  return unpack(results, 2)
end

------------------------------------------------------------------------------
-- Static tables
------------------------------------------------------------------------------

-- Display order. inv: the inventory types (Data.lua "inv") that go in the
-- slot; equip: the equipment slots compared against.
local SLOTS = {
  { label = "Head", slotName = "HeadSlot", inv = { 1 }, equip = { 1 } },
  { label = "Neck", slotName = "NeckSlot", inv = { 2 }, equip = { 2 } },
  { label = "Shoulder", slotName = "ShoulderSlot", inv = { 3 }, equip = { 3 } },
  { label = "Back", slotName = "BackSlot", inv = { 16 }, equip = { 15 } },
  { label = "Chest", slotName = "ChestSlot", inv = { 5 }, equip = { 5 } },
  { label = "Wrist", slotName = "WristSlot", inv = { 9 }, equip = { 9 } },
  { label = "Hands", slotName = "HandsSlot", inv = { 10 }, equip = { 10 } },
  { label = "Waist", slotName = "WaistSlot", inv = { 6 }, equip = { 6 } },
  { label = "Legs", slotName = "LegsSlot", inv = { 7 }, equip = { 7 } },
  { label = "Feet", slotName = "FeetSlot", inv = { 8 }, equip = { 8 } },
  { label = "Ring", slotName = "Finger0Slot", inv = { 11 }, equip = { 11, 12 } },
  { label = "Trinket", slotName = "Trinket0Slot", inv = { 12 }, equip = { 13, 14 } },
  { label = "Weapon", slotName = "MainHandSlot", inv = { 13, 21, 17 }, equip = { 16 } },
  { label = "Off hand", slotName = "SecondaryHandSlot", inv = { 22, 14, 23 }, equip = { 17 } },
  { label = "Ranged", slotName = "RangedSlot", inv = { 15, 26, 25, 28 }, equip = { 18 } },
}

local ARMOR_SLOT = { [1] = true, [3] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true }

-- The armor type each class gears for at level 60.
local CLASS_ARMOR = {
  WARRIOR = "PLATE", PALADIN = "PLATE", HUNTER = "MAIL", SHAMAN = "MAIL", ROGUE = "LEATHER",
  DRUID = "LEATHER", PRIEST = "CLOTH", MAGE = "CLOTH", WARLOCK = "CLOTH",
}

-- Weapon subclass ids each class can use (0 axe, 1 2h axe, 2 bow, 3 gun,
-- 4 mace, 5 2h mace, 6 polearm, 7 sword, 8 2h sword, 10 staff, 13 fist,
-- 15 dagger, 16 thrown, 18 crossbow, 19 wand).
local function set(...)
  local out = {}
  for i = 1, select("#", ...) do out[select(i, ...)] = true end
  return out
end
local CLASS_WEAPONS = {
  WARRIOR = set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18),
  PALADIN = set(0, 1, 4, 5, 6, 7, 8),
  HUNTER = set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18),
  ROGUE = set(2, 3, 4, 7, 13, 15, 16, 18),
  PRIEST = set(4, 10, 15, 19),
  SHAMAN = set(0, 1, 4, 5, 10, 13, 15),
  MAGE = set(7, 10, 15, 19),
  WARLOCK = set(7, 10, 15, 19),
  DRUID = set(4, 5, 10, 13, 15),
}
local SHIELD_CLASSES = { WARRIOR = true, PALADIN = true, SHAMAN = true }

local STANDING_NAMES = { [1] = "Hated", [2] = "Hostile", [3] = "Unfriendly", [4] = "Neutral", [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted" }
local BG_NAMES = { WSG = "Warsong Gulch", AB = "Arathi Basin", AV = "Alterac Valley", DI = "Darkspear Islands" }
local MARK_ORDER = { "WSG", "AB", "AV", "DI" }
-- Battleground factions by side.
local BG_FACTIONS = {
  H = { AV = 729, AB = 510, WSG = 889, DI = 2798 },
  A = { AV = 730, AB = 509, WSG = 890, DI = 2799 },
}
local QUALITY_COLORS = { [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee", [5] = "ffff8000" }

------------------------------------------------------------------------------
-- What the character has
------------------------------------------------------------------------------

local function readState()
  local state = { marks = {}, standings = {}, equipped = {} }

  local _, classToken = api(nil, "UnitClass", "player")
  state.class = classToken
  local side = api(nil, "UnitFactionGroup", "player")
  state.side = side == "Horde" and "H" or side == "Alliance" and "A" or nil
  state.level = tonumber((api(nil, "UnitLevel", "player"))) or 60
  state.gold = tonumber((api(nil, "GetMoney"))) or 0

  local info = api("C_CurrencyInfo", "GetCurrencyInfo", HONOR_CURRENCY_ID)
  state.honor = type(info) == "table" and tonumber(info.quantity) or 0
  state.honorMax = type(info) == "table" and tonumber(info.maxQuantity) or nil

  info = api("C_CurrencyInfo", "GetCurrencyInfo", PVP_RANK_CURRENCY_ID)
  if type(info) == "table" and tonumber(info.quantity) then state.rank = tonumber(info.quantity) end
  if not state.rank then
    info = api("C_MajorFactions", "GetMajorFactionProgressionInfo", PVP_RANK_FACTION_ID)
      or api("C_MajorFactions", "GetMajorFactionData", PVP_RANK_FACTION_ID)
    if type(info) == "table" and tonumber(info.renownLevel) then state.rank = tonumber(info.renownLevel) end
  end

  local data = WarkitData
  if type(data) == "table" and type(data.marks) == "table" then
    for key, id in pairs(data.marks) do
      state.marks[key] = tonumber((api("C_Item", "GetItemCount", id, true))) or tonumber((api(nil, "GetItemCount", id, true))) or 0
    end
  end

  for slot = 1, 19 do
    local link = api(nil, "GetInventoryItemLink", "player", slot)
    if type(link) == "string" then
      local id = tonumber(string.match(link, "item:(%d+)"))
      local level = tonumber((api("C_Item", "GetDetailedItemLevelInfo", link)))
        or tonumber((api(nil, "GetDetailedItemLevelInfo", link)))
      if not level then
        local _, _, _, itemLevel = api("C_Item", "GetItemInfo", link)
        level = tonumber(itemLevel)
      end
      state.equipped[slot] = { id = id, link = link, ilvl = level or 0 }
    end
  end
  return state
end

-- Standing id (1 Hated ... 8 Exalted) with a faction, or nil when unknown.
local function standingWith(state, faction)
  if state.standings[faction] ~= nil then return state.standings[faction] or nil end
  local value = false
  local info = api("C_Reputation", "GetFactionDataByID", faction)
  if type(info) == "table" and tonumber(info.reaction) then
    value = tonumber(info.reaction)
  else
    local _, _, standing = api(nil, "GetFactionInfoByID", faction)
    if tonumber(standing) then value = tonumber(standing) end
  end
  state.standings[faction] = value
  return value or nil
end

local function owned(id)
  local count = tonumber((api("C_Item", "GetItemCount", id, true))) or tonumber((api(nil, "GetItemCount", id, true))) or 0
  return count > 0
end

------------------------------------------------------------------------------
-- Which rewards to show, and what each still needs
------------------------------------------------------------------------------

local function contains(list, value)
  for i = 1, #list do
    if list[i] == value then return true end
  end
  return false
end

local function usable(item, id, state)
  if item.side and state.side and item.side ~= state.side then return false end
  if item.classes and state.class and not contains(item.classes, state.class) then return false end
  if item.lvl and item.lvl > state.level then return false end
  local inv = item.inv
  if not inv or inv == 0 then return false end
  if ARMOR_SLOT[inv] then
    local want = state.class and CLASS_ARMOR[state.class]
    if item.armor and want and item.armor ~= want then return false end
    return true
  end
  if inv == 14 then return state.class == nil or SHIELD_CLASSES[state.class] == true end
  if inv == 13 or inv == 21 or inv == 22 or inv == 17 or inv == 15 or inv == 26 or inv == 25 then
    local allowed = state.class and CLASS_WEAPONS[state.class]
    if allowed then
      local _, _, _, _, _, classID, subclassID = api("C_Item", "GetItemInfoInstant", id)
      if classID == nil then _, _, _, _, _, classID, subclassID = api(nil, "GetItemInfoInstant", id) end
      if classID == 2 and subclassID ~= nil and not allowed[subclassID] then return false end
    end
  end
  return true
end

local function addCost(total, item)
  if not item then return end
  total.honor = total.honor + (item.honor or 0)
  total.gold = total.gold + (item.gold or 0)
  if item.marks then
    for key, count in pairs(item.marks) do total.marks[key] = (total.marks[key] or 0) + count end
  end
end

local function number(value)
  local text = tostring(math.floor(value + 0.5))
  local out = text
  while true do
    local changed
    out, changed = string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
    if changed == 0 then break end
  end
  return out
end

------------------------------------------------------------------------------
-- Small pictures inside a line of text: the game's own icons for honor, Marks
-- of Honor, coins, Rank Points, rank badges and quests. Where the client has
-- no art for one, a word stands in its place.
------------------------------------------------------------------------------

local TEXT_ICON = 14
local COIN_ART = "Interface\\MoneyFrame\\UI-"

local function hasAtlas(name)
  return type(api("C_Texture", "GetAtlasInfo", name)) == "table"
end

-- An icon file (a path or a file id) as a picture in text, "" without one.
-- trim cuts the dark edge that square item icons carry.
local function picture(file, size, trim)
  if (type(file) ~= "number" or file <= 0) and (type(file) ~= "string" or file == "") then return "" end
  size = size or TEXT_ICON
  return "|T" .. file .. ":" .. size .. ":" .. size .. ":0:0" .. (trim and ":64:64:5:59:5:59" or "") .. "|t"
end

-- A piece of the game's atlas as a picture in text, "" when the client lacks it.
local function atlasPicture(name, height, width)
  if not hasAtlas(name) then return "" end
  height = height or TEXT_ICON
  return "|A:" .. name .. ":" .. height .. ":" .. (width or height) .. "|a"
end

local function currencyIcon(id)
  local info = api("C_CurrencyInfo", "GetCurrencyInfo", id)
  return type(info) == "table" and info.iconFileID or nil
end

local function markIcon(key)
  local data = WarkitData
  local id = type(data) == "table" and type(data.marks) == "table" and data.marks[key] or nil
  if not id then return nil end
  return api("C_Item", "GetItemIconByID", id) or api(nil, "GetItemIcon", id)
end

local function honorPicture(size)
  return picture(currencyIcon(HONOR_CURRENCY_ID), size, true)
end

local function rankPointsPicture(size)
  return picture(currencyIcon(PVP_RANK_CURRENCY_ID), size, true)
end

local function markPicture(key, size)
  return picture(markIcon(key), size, true)
end

-- The badge of a rank, a little taller than wide like the art itself.
local function rankPicture(rank, size)
  size = size or 16
  if not rank or rank < 1 then return "" end
  return atlasPicture("UI-Character-Info-Honor-Icon-" .. rank, size, math.floor(size * 0.86 + 0.5))
end

local function questPicture(size)
  return atlasPicture("QuestNormal", size or 16)
end

-- A picture and the text after it; just the text when there is no picture.
local function withPicture(image, text)
  return image ~= "" and (image .. " " .. text) or text
end

-- "12,000" and the honor icon.
local function honorText(amount)
  local image = honorPicture()
  return number(amount) .. (image ~= "" and (" " .. image) or " honor")
end

-- "20", the mark's icon and the battleground's short name.
local function markText(count, key)
  local image = markPicture(key)
  return count .. " " .. (image ~= "" and (image .. " " .. key) or (key .. " marks"))
end

local function coin(name)
  return "|T" .. COIN_ART .. name .. ":" .. TEXT_ICON .. ":" .. TEXT_ICON .. ":2:0|t"
end

-- Gold and silver with their coins; copper is left out.
local function goldText(copper)
  local gold = math.floor(copper / 10000)
  local silver = math.floor((copper % 10000) / 100)
  if gold > 0 then return number(gold) .. coin("GoldIcon") .. (silver > 0 and (" " .. silver .. coin("SilverIcon")) or "") end
  return silver .. coin("SilverIcon")
end

-- The quest that rewards an item for this character, and its number: some
-- rewards come from one quest per side.
local function questOf(item, data, state)
  local quests = data.quests
  if type(quests) ~= "table" then return nil, item.quest end
  if type(item.quests) == "table" then
    for _, id in ipairs(item.quests) do
      local quest = quests[id]
      if quest and (not quest.side or quest.side == "" or not state.side or quest.side == state.side) then
        return quest, id
      end
    end
  end
  return item.quest and quests[item.quest] or nil, item.quest
end

-- True for a reward the player marked "not interested" with a right-click on
-- the Paths tab; the marks are kept in the saved settings.
local function skipped(id)
  local set = type(WarkitSettings) == "table" and WarkitSettings.skipped or nil
  return type(set) == "table" and set[id] == true
end

-- Where the character is with a quest, as the game tells it: "done" when it
-- is flagged completed, "log" when it is in the quest log, else nil.
local function questState(id)
  if not id then return nil end
  if api("C_QuestLog", "IsQuestFlaggedCompleted", id) == true or api(nil, "IsQuestFlaggedCompleted", id) == true then return "done" end
  if api("C_QuestLog", "IsOnQuest", id) == true then return "log" end
  return nil
end

-- Where an item comes from, as one short line.
local function sourceOf(item, data, state)
  local where = item.bg and BG_NAMES[item.bg] or nil
  if item.src == "quest" then
    local quest = questOf(item, data, state)
    return "Quest: " .. (quest and quest.name or tostring(item.quest)) .. (where and (" (" .. where .. ")") or "")
  elseif item.src == "rep" then
    local vendor = item.npc and type(data.vendors) == "table" and data.vendors[item.npc] or nil
    local name = vendor and vendor.name or nil
    return (name and ("Sold by " .. name) or "Battleground vendor") .. (where and (" (" .. where .. ")") or "")
  elseif item.src == "upgrade" then
    return "Honor vendor: rare piece + Emboldened Seal"
  end
  return "Honor vendor"
end

-- What an item costs and what is still missing. Returns a table:
--   cost      price as text
--   need      what is missing as text, nil when nothing is
--   unknown   true when the required standing is not known
--   ready     true when it can be had now
--   progress  0..1, how much of the price is already in hand
local function assess(item, data, state)
  local total = { honor = 0, gold = 0, marks = {} }
  local needs = {}
  local notes = {}
  local blocked = false

  if item.src == "upgrade" then
    local rare = item.from and data.items[item.from]
    local seal = item.seal and data.items[item.seal]
    if item.from and not owned(item.from) then
      addCost(total, rare)
      if not rare then notes[#notes + 1] = "rare piece price unknown" end
    else
      notes[#notes + 1] = "have the rare piece"
    end
    addCost(total, seal)
  else
    addCost(total, item)
  end

  local parts = {}
  if total.honor > 0 then parts[#parts + 1] = honorText(total.honor) end
  for _, key in ipairs(MARK_ORDER) do
    if total.marks[key] then parts[#parts + 1] = markText(total.marks[key], key) end
  end
  if total.gold > 0 then parts[#parts + 1] = goldText(total.gold) end
  if item.src == "quest" then
    local quest = questOf(item, data, state)
    local image = questPicture()
    parts[#parts + 1] = (image ~= "" and (image .. " ") or "quest: ") .. (quest and quest.name or tostring(item.quest))
  end
  if #parts == 0 then parts[#parts + 1] = "price unknown" end
  if item.src == "rep" or item.src == "quest" then
    if item.bg and BG_NAMES[item.bg] then notes[#notes + 1] = BG_NAMES[item.bg] end
  end

  local fractions = {}
  if total.honor > 0 then
    fractions[#fractions + 1] = math.min(state.honor, total.honor) / total.honor
    if total.honor > state.honor then needs[#needs + 1] = honorText(total.honor - state.honor) end
  end
  for _, key in ipairs(MARK_ORDER) do
    local want = total.marks[key]
    if want and want > 0 then
      local have = state.marks[key] or 0
      fractions[#fractions + 1] = math.min(have, want) / want
      if want > have then needs[#needs + 1] = markText(want - have, key) end
    end
  end
  if total.gold > 0 then
    fractions[#fractions + 1] = math.min(state.gold, total.gold) / total.gold
    if total.gold > state.gold then needs[#needs + 1] = goldText(total.gold - state.gold) end
  end
  if item.rank and item.rank > 0 then
    if not state.rank then
      needs[#needs + 1] = withPicture(rankPicture(item.rank), "rank " .. item.rank)
      blocked = true
    elseif state.rank < item.rank then
      needs[#needs + 1] = withPicture(rankPicture(item.rank), "rank " .. item.rank .. " (you: " .. state.rank .. ")")
      blocked = true
    end
  end
  local faction, standing = item.faction, item.standing
  -- A quest gives its reward once: when it is already completed, the reward
  -- can no longer be had from it.
  local questDone = false
  if item.src == "quest" then
    local quest, questID = questOf(item, data, state)
    if quest and not standing then faction, standing = quest.faction, quest.standing end
    questDone = questState(questID) == "done"
  end
  if faction and standing then
    local have = standingWith(state, faction)
    if not have or have < standing then
      local text = STANDING_NAMES[standing] or ("standing " .. standing)
      if have and STANDING_NAMES[have] then text = text .. " (you: " .. STANDING_NAMES[have] .. ")" end
      needs[#needs + 1] = text
      blocked = true
    end
  end

  -- A battleground vendor item with no standing in the data: neither source
  -- says what it needs, so it is not called ready.
  local unknown = item.src == "rep" and not (faction and standing)

  local progress = 1
  if #fractions > 0 then
    local sum = 0
    for i = 1, #fractions do sum = sum + fractions[i] end
    progress = sum / #fractions
  end
  if blocked then progress = progress * 0.5 end

  local costText = table.concat(parts, " + ")
  if #notes > 0 then costText = costText .. "  (" .. table.concat(notes, ", ") .. ")" end
  return {
    cost = costText,
    need = #needs > 0 and table.concat(needs, ", ") or nil,
    unknown = unknown,
    ready = #needs == 0 and not unknown,
    progress = progress,
    questDone = questDone,
  }
end

-- 1 ready to buy, 2 quest reward, 3 still saving for it, 4 affordable but the
-- required standing is not known, 5 the reward of a quest already completed,
-- 6 a reward the player is not interested in.
local function orderOf(entry)
  local a = entry.a
  if a.skipped then return 6 end
  if a.questDone then return 5 end
  if a.ready then return entry.item.src == "quest" and 2 or 1 end
  if not a.need and a.unknown then return 4 end
  return 3
end

-- One entry per slot of SLOTS:
--   { slot, worst, worn = { {link, ilvl} }, entries = { {id, item, delta, a} }, more, featured }
-- entries are the best MAX_PER_SLOT rewards above the weakest equipped piece;
-- featured is the one to go for first.
local function buildSlots(state)
  local data = WarkitData
  if type(data) ~= "table" or type(data.items) ~= "table" then return nil end

  local byInv = {}
  for id, item in pairs(data.items) do
    if type(item) == "table" and item.src ~= "seal" and item.inv and item.ilvl then
      local ok, show = pcall(usable, item, id, state)
      if ok and show then
        byInv[item.inv] = byInv[item.inv] or {}
        table.insert(byInv[item.inv], id)
      end
    end
  end

  local out = {}
  for _, slot in ipairs(SLOTS) do
    -- Compare against the weakest equipped piece of the slot (rings, trinkets).
    local worst, worn = nil, {}
    for _, equipSlot in ipairs(slot.equip) do
      local piece = state.equipped[equipSlot]
      local level = piece and piece.ilvl or 0
      if worst == nil or level < worst then worst = level end
      if piece then worn[#worn + 1] = piece end
    end
    worst = worst or 0

    local ids = {}
    for _, inv in ipairs(slot.inv) do
      for _, id in ipairs(byInv[inv] or {}) do
        local item = data.items[id]
        local wearing = false
        for _, equipSlot in ipairs(slot.equip) do
          if state.equipped[equipSlot] and state.equipped[equipSlot].id == id then wearing = true end
        end
        if not wearing and item.ilvl > worst then ids[#ids + 1] = id end
      end
    end
    table.sort(ids, function(a, b)
      local x, y = data.items[a], data.items[b]
      if x.ilvl ~= y.ilvl then return x.ilvl > y.ilvl end
      return a < b
    end)

    local entries = {}
    for i = 1, math.min(#ids, MAX_PER_SLOT) do
      local id = ids[i]
      local item = data.items[id]
      local ok, a = pcall(assess, item, data, state)
      if not ok or type(a) ~= "table" then a = { cost = "?", unknown = false, ready = false, progress = 0 } end
      local okSource, source = pcall(sourceOf, item, data, state)
      a.source = okSource and source or ""
      a.skipped = skipped(id)
      entries[#entries + 1] = { id = id, item = item, delta = item.ilvl - worst, a = a, slot = slot }
    end

    -- First what can be bought now, then quest rewards, then what is closest;
    -- rewards whose required standing is not known come last.
    local featured
    for _, entry in ipairs(entries) do
      entry.order = orderOf(entry)
      if not featured or entry.order < featured.order
        or (entry.order == featured.order and entry.order == 3 and entry.a.progress > featured.a.progress) then
        featured = entry
      end
    end

    out[#out + 1] = {
      slot = slot, worst = worst, worn = worn, entries = entries,
      more = math.max(0, #ids - MAX_PER_SLOT), featured = featured,
    }
  end
  return out
end

-- Short status of an entry: its text, the text's colour, how full the bar
-- below the entry's text is (0..1) and the bar's colour. Only the bar is colour
-- coded by progress: blue for a quest reward, green for one that is ready, and
-- from red over orange to yellow as more of the price is held.
local BAR_COLOURS = {
  quest = { 0.2, 0.5, 0.85 }, ready = { 0.2, 0.7, 0.2 }, check = { 0.8, 0.68, 0.1 },
  low = { 0.8, 0.22, 0.15 }, mid = { 0.85, 0.5, 0.1 }, high = { 0.8, 0.7, 0.1 },
}
local function statusOf(entry)
  if not entry then return "Best", 0.5, 0.5, 0.5, 0, nil end
  local a = entry.a
  if a.skipped then return "Skipped", 0.5, 0.5, 0.5, 0, nil end
  if a.questDone then return "Quest done", 0.3, 0.78, 0.3, 1, BAR_COLOURS.ready end
  if a.ready and entry.item.src == "quest" then return "Quest", 0.4, 0.78, 1, 1, BAR_COLOURS.quest end
  if a.ready then return "Ready", 0.25, 1, 0.25, 1, BAR_COLOURS.ready end
  if not a.need and a.unknown then return "Check", 1, 0.82, 0, 1, BAR_COLOURS.check end
  local share = math.max(0, math.min(1, tonumber(a.progress) or 0))
  local text = math.floor(share * 100 + 0.5) .. "%"
  local colour = share < 0.34 and BAR_COLOURS.low or share < 0.67 and BAR_COLOURS.mid or BAR_COLOURS.high
  return text, 1, 0.45, 0.35, share, colour
end

-- The featured entry of every slot, what to go for first on top.
local function buildNext(slots)
  local list = {}
  for _, s in ipairs(slots) do
    if s.featured then list[#list + 1] = s.featured end
  end
  table.sort(list, function(x, y)
    if x.order ~= y.order then return x.order < y.order end
    if x.order == 3 and x.a.progress ~= y.a.progress then return x.a.progress > y.a.progress end
    if x.delta ~= y.delta then return x.delta > y.delta end
    return x.id < y.id
  end)
  return list
end

local function nameOf(item)
  return "|c" .. (QUALITY_COLORS[item.q or 1] or "ffffffff") .. tostring(item.name) .. "|r"
end

-- Returns the lines of the full gear list: { header = text }, { id, text, right, sub, entry }
-- for a reward, or { text } for a remark.
local function buildLines(slots)
  local lines = {}
  if not slots then
    lines[1] = { header = "Reward data is missing (Data.lua did not load)." }
    return lines
  end
  for _, s in ipairs(slots) do
    local names = {}
    for _, piece in ipairs(s.worn) do names[#names + 1] = piece.link .. " (" .. piece.ilvl .. ")" end
    lines[#lines + 1] = { header = s.slot.label .. ":  " .. (#names > 0 and table.concat(names, ", ") or "empty") }
    if #s.entries == 0 then
      lines[#lines + 1] = { text = "|cff808080nothing better from PvP|r" }
    end
    for _, entry in ipairs(s.entries) do
      local a = entry.a
      local left = nameOf(entry.item) .. "  |cffaaaaaa" .. entry.item.ilvl .. " (+" .. entry.delta .. ")|r"
      local status, r, g, b = statusOf(entry)
      local right = string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), status)
      local sub = "|cffbbbbbb" .. tostring(a.cost) .. "|r"
      if a.need then
        sub = sub .. "  |cffff6060need " .. a.need .. (a.unknown and ", standing not known" or "") .. "|r"
      elseif a.unknown then
        sub = sub .. "  |cffffd100standing not known|r"
      end
      lines[#lines + 1] = { id = entry.id, text = left, right = right, sub = sub, entry = entry }
    end
    if s.more > 0 then
      lines[#lines + 1] = { text = "|cff808080... and " .. s.more .. " lower ones|r" }
    end
  end
  return lines
end

------------------------------------------------------------------------------
-- Look: one window in the style of the game's own panels - metal frame, dark
-- wood, bronze section bars, striped rows. It is all art that ships with the
-- game, plus the addon's own icon and wood tile; every piece has a plain
-- fallback for a client that lacks it.
------------------------------------------------------------------------------

local ADDON_ART = "Interface\\AddOns\\Warkit\\"
local ICON = ADDON_ART .. "icon"
local WOOD = ADDON_ART .. "wood"
local QUESTION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local DOT = "  \194\183  "                 -- a middle dot between two facts
local DASH = "\226\128\148"                -- a long dash

local GOLD = { 1, 0.82, 0 }               -- headings and labels
local WHITE = { 0.95, 0.93, 0.9 }         -- values
local DIM = { 0.66, 0.61, 0.53 }          -- hints
local LINE = { 0.44, 0.33, 0.17 }         -- thin lines
local EDGE = { 0.5, 0.39, 0.2 }           -- edges of plain boxes
local CARD = { 0.05, 0.035, 0.02, 0.8 }   -- inside of cards and tiles
local BODY = { 0.075, 0.048, 0.026 }      -- behind the wood

local SIDE_LOOK = {
  H = { name = "Horde", icon = "Interface\\Icons\\INV_BannerPVP_01", bar = { 0.75, 0.12, 0.1 } },
  A = { name = "Alliance", icon = "Interface\\Icons\\INV_BannerPVP_02", bar = { 0.15, 0.4, 0.85 } },
}
local NEUTRAL_LOOK = { name = "", icon = ICON, bar = { 0.7, 0.55, 0.15 } }

-- Rank names, used when the game's own texts are missing.
local RANK_NAMES = {
  H = { "Scout", "Grunt", "Sergeant", "Senior Sergeant", "First Sergeant", "Stone Guard", "Blood Guard",
    "Legionnaire", "Centurion", "Champion", "Lieutenant General", "General", "Warlord", "High Warlord" },
  A = { "Private", "Corporal", "Sergeant", "Master Sergeant", "Sergeant Major", "Knight", "Knight-Lieutenant",
    "Knight-Captain", "Knight-Champion", "Lieutenant Commander", "Commander", "Marshal", "Field Marshal", "Grand Marshal" },
}
-- Rank Points needed in total for ranks 1 to 14 on game build 1.60.1. The game
-- itself reports only the step to the next rank.
local RANK_TOTALS = { 750, 1650, 2700, 3900, 5250, 6750, 8400, 10200, 12150, 14250, 16600, 19100, 21750, 24750 }
local MAX_RANK = 14

local function settings()
  if type(WarkitSettings) ~= "table" then WarkitSettings = {} end
  return WarkitSettings
end

local function fill(texture, r, g, b, a)
  if texture.SetColorTexture then
    texture:SetColorTexture(r, g, b, a or 1)
  else
    texture:SetTexture(r, g, b, a or 1)
  end
end

-- Gives a frame a flat background and a thin edge. Returns the background
-- texture and the four edge textures.
local function box(frame, r, g, b, a, edge, thickness)
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(frame)
  fill(bg, r, g, b, a)
  edge = edge or EDGE
  thickness = thickness or 1
  local edges = {}
  for i = 1, 4 do
    local line = frame:CreateTexture(nil, "OVERLAY")
    fill(line, edge[1], edge[2], edge[3], edge[4] or 1)
    edges[i] = line
  end
  edges[1]:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  edges[1]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  edges[1]:SetHeight(thickness)
  edges[2]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
  edges[2]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
  edges[2]:SetHeight(thickness)
  edges[3]:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  edges[3]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
  edges[3]:SetWidth(thickness)
  edges[4]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  edges[4]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
  edges[4]:SetWidth(thickness)
  return bg, edges
end

-- Shows one of the game's own atlas pieces on a texture. False when this
-- client does not have the piece.
local function setAtlas(texture, name)
  if not hasAtlas(name) or type(texture.SetAtlas) ~= "function" then return false end
  return (pcall(texture.SetAtlas, texture, name, false))
end

-- A new texture showing an atlas piece, or nil when the client lacks it.
local function atlasTexture(parent, name, layer, sublevel)
  local texture = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel or 0)
  if not setAtlas(texture, name) then
    texture:Hide()
    return nil
  end
  return texture
end

-- Like atlasTexture, but with a share of the piece cut off its left and right
-- sides (0..1). Returns the texture and the size of what is left.
local function atlasPiece(parent, name, layer, cutLeft, cutRight)
  local info = api("C_Texture", "GetAtlasInfo", name)
  if type(info) ~= "table" then return nil end
  local file = info.file or info.filename
  local width, height = tonumber(info.width), tonumber(info.height)
  local l, r = tonumber(info.leftTexCoord), tonumber(info.rightTexCoord)
  local top, bottom = tonumber(info.topTexCoord), tonumber(info.bottomTexCoord)
  if not (file and width and height and l and r and top and bottom) or width <= 0 or height <= 0 then return nil end
  local texture = parent:CreateTexture(nil, layer or "ARTWORK")
  texture:SetTexture(file)
  local span = r - l
  texture:SetTexCoord(l + span * cutLeft, r - span * cutRight, top, bottom)
  return texture, width * (1 - cutLeft - cutRight), height
end

-- Text in one of the styles of STYLES: the game's standard font at a set size.
local STYLES = {
  gold = { 14, GOLD }, white = { 14, WHITE }, mid = { 13, WHITE }, goldSmall = { 13, GOLD },
  small = { 12, WHITE }, dim = { 12, DIM }, tiny = { 11, DIM }, strip = { 12, GOLD },
  name = { 16, GOLD }, hero = { 18, WHITE }, big = { 23, WHITE },
}
local function fontSize(fs, size)
  local face = type(_G.STANDARD_TEXT_FONT) == "string" and _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
  pcall(fs.SetFont, fs, face, size, "")
end
local function label(parent, style, text)
  local spec = STYLES[style or "small"] or STYLES.small
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fontSize(fs, spec[1])
  fs:SetTextColor(spec[2][1], spec[2][2], spec[2][3])
  if text then fs:SetText(text) end
  return fs
end

local function oneLine(fs, width)
  if width then fs:SetWidth(width) end
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  if fs.SetMaxLines then fs:SetMaxLines(1) end
end

local function tint(fs, colour)
  fs:SetTextColor(colour[1], colour[2], colour[3])
end

-- Tooltip of a row or button: its item (itemLink or itemID), else its .tip text.
local function showTip(self)
  if not GameTooltip then return end
  if not (self.itemLink or self.itemID or self.tip) then return end
  pcall(function()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.itemLink or self.itemID then
      GameTooltip:SetHyperlink(self.itemLink or ("item:" .. self.itemID))
      if self.tipMore then GameTooltip:AddLine(self.tipMore, 0.66, 0.61, 0.53, true) end
    else
      GameTooltip:AddLine(self.tip)
      if self.tipMore then GameTooltip:AddLine(self.tipMore, 1, 1, 1, true) end
    end
    GameTooltip:Show()
  end)
end

local function hideTip()
  if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end
end

local function itemIcon(id)
  return api("C_Item", "GetItemIconByID", id) or api(nil, "GetItemIcon", id) or QUESTION_ICON
end

-- A section title bar: the character sheet's bronze bar, stretched between
-- its two caps, or a plain plate when the client does not have it.
-- .text is the title, .note a small remark on the right.
local HEADER_HEIGHT = 32
local HEADER_ART = 26
local function headerBar(parent, width, text)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(width, HEADER_HEIGHT)
  local left, leftWidth, leftHeight = atlasPiece(frame, "UI-Character-Info-Title", "BACKGROUND", 0, 0.78)
  local right = atlasPiece(frame, "UI-Character-Info-Title", "BACKGROUND", 0.78, 0)
  local middle = atlasPiece(frame, "UI-Character-Info-Title", "BACKGROUND", 0.3, 0.3)
  if left and right and middle then
    local cap = HEADER_ART * leftWidth / leftHeight
    left:SetSize(cap, HEADER_ART)
    left:SetPoint("LEFT", frame, "LEFT", 0, 0)
    right:SetSize(cap, HEADER_ART)
    right:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
  else
    if left then left:Hide() end
    if right then right:Hide() end
    if middle then middle:Hide() end
    local plate = CreateFrame("Frame", nil, frame)
    plate:SetPoint("LEFT", frame, "LEFT", 0, 0)
    plate:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
    plate:SetHeight(HEADER_ART)
    box(plate, 0.24, 0.17, 0.09, 0.95, EDGE)
  end
  frame.text = label(frame, "white", text)
  frame.text:SetPoint("CENTER", frame, "CENTER", 0, 1)
  frame.note = label(frame, "dim")
  frame.note:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
  return frame
end

-- The band behind every other row of a list. Returns the texture.
local function stripe(row)
  local band = atlasTexture(row, "UI-Character-Info-Line-Bounce", "BACKGROUND")
  if band then
    band:SetAllPoints(row)
    band:SetAlpha(0.75)
  else
    band = row:CreateTexture(nil, "BACKGROUND")
    band:SetAllPoints(row)
    fill(band, 1, 1, 1, 0.045)
  end
  return band
end

-- A thin progress bar along the bottom of a row, below its text: a dark track
-- and a coloured fill as wide as the share it shows. left and bottom place it
-- in the row. Hidden until setBar gives it something to show.
local function rowBar(row, left, width, bottom, height)
  local bar = { width = width }
  bar.track = row:CreateTexture(nil, "ARTWORK", nil, 1)
  fill(bar.track, 0, 0, 0, 0.6)
  bar.track:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", left, bottom)
  bar.track:SetSize(width, height)
  bar.track:Hide()
  bar.fill = row:CreateTexture(nil, "ARTWORK", nil, 2)
  bar.fill:SetTexture(BAR_TEXTURE)
  bar.fill:SetPoint("BOTTOMLEFT", bar.track, "BOTTOMLEFT", 0, 0)
  bar.fill:SetSize(1, height)
  bar.fill:Hide()
  return bar
end

-- share 0..1 and a colour; without a colour the bar is hidden.
local function setBar(bar, share, colour)
  if not colour or not share then
    bar.track:Hide()
    bar.fill:Hide()
    return
  end
  bar.track:Show()
  if share <= 0 then
    bar.fill:Hide()
    return
  end
  bar.fill:SetWidth(math.max(1, bar.width * math.min(1, share)))
  bar.fill:SetVertexColor(colour[1], colour[2], colour[3], 1)
  bar.fill:Show()
end

-- Shows an entry's progress on the bar of its row.
local function showBar(bar, entry)
  local _, _, _, _, share, colour = statusOf(entry)
  setBar(bar, share, colour)
end

-- A row with a gold label on the left and a white value on the right; the
-- value takes the room the label leaves.
local STAT_ROW_HEIGHT = 27
local function statRow(parent, width, index, text)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(width, STAT_ROW_HEIGHT)
  if index % 2 == 1 then stripe(row) end
  row.label = label(row, "gold", text)
  row.label:SetPoint("LEFT", row, "LEFT", 12, 0)
  row.value = label(row, "white")
  row.value:SetPoint("RIGHT", row, "RIGHT", -12, 0)
  row.value:SetPoint("LEFT", row.label, "RIGHT", 10, 0)
  row.value:SetJustifyH("RIGHT")
  oneLine(row.value)
  return row
end

-- A list row that can be clicked: icon, gold label, white value on the right.
-- The label takes the room the value leaves. row.pick marks the chosen row.
local ROW_HEIGHT = 27
local function listRow(parent, width, index, height)
  height = height or ROW_HEIGHT
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(width, height)
  row.band = stripe(row)
  if index % 2 == 0 then row.band:Hide() end
  row.bar = rowBar(row, height + 8, width - height - 20, 1, 3)
  row.pick = row:CreateTexture(nil, "BORDER")
  row.pick:SetAllPoints(row)
  fill(row.pick, 1, 0.82, 0, 0.16)
  row.pick:Hide()
  local glow = row:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints(row)
  fill(glow, 1, 0.82, 0, 0.08)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(height - 6, height - 6)
  row.icon:SetPoint("LEFT", row, "LEFT", 8, 0)
  row.value = label(row, "white")
  row.value:SetPoint("RIGHT", row, "RIGHT", -12, 0)
  row.value:SetJustifyH("RIGHT")
  row.label = label(row, "gold")
  row.label:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
  row.label:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
  row.label:SetJustifyH("LEFT")
  oneLine(row.label)
  row:SetScript("OnEnter", showTip)
  row:SetScript("OnLeave", hideTip)
  return row
end

-- A card: the game's inset frame with a dark inside, or a plain dark box.
local function cardFrame(parent)
  local made, frame = pcall(CreateFrame, "Frame", nil, parent, "InsetFrameTemplate")
  if made and type(frame) == "table" and type(frame.NineSlice) == "table" then
    if type(frame.Bg) == "table" then pcall(fill, frame.Bg, CARD[1], CARD[2], CARD[3], CARD[4]) end
    return frame
  end
  if made and type(frame) == "table" and type(frame.Hide) == "function" then pcall(frame.Hide, frame) end
  frame = CreateFrame("Frame", nil, parent)
  box(frame, CARD[1], CARD[2], CARD[3], CARD[4], EDGE)
  return frame
end

-- A tab on the window's right edge: the game's own side tab when the client
-- has it, else a plain icon button. tab:SetChecked(on) marks the open one.
local function sideTab(parent, icon, title, onClick)
  local tab
  local made, native = pcall(CreateFrame, "Frame", nil, parent, "LargeSideTabButtonTemplate")
  if made and type(native) == "table" and type(native.Icon) == "table"
    and type(native.SetChecked) == "function" and type(native.SetCustomOnMouseUpHandler) == "function" then
    tab = native
    tab.tooltipText = title
    tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
      if button == "LeftButton" and upInside then pcall(onClick) end
    end)
  else
    if made and type(native) == "table" and type(native.Hide) == "function" then pcall(native.Hide, native) end
    tab = CreateFrame("Button", nil, parent)
    tab:SetSize(40, 40)
    local _, edges = box(tab, 0.1, 0.07, 0.04, 0.95, EDGE, 2)
    tab.Icon = tab:CreateTexture(nil, "ARTWORK")
    tab.Icon:SetPoint("TOPLEFT", tab, "TOPLEFT", 4, -4)
    tab.Icon:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -4, 4)
    local glow = tab:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints(tab.Icon)
    fill(glow, 1, 1, 1, 0.12)
    tab.tip = title
    tab:SetScript("OnClick", function() pcall(onClick) end)
    tab:SetScript("OnEnter", showTip)
    tab:SetScript("OnLeave", hideTip)
    tab.SetChecked = function(self, on)
      self.Icon:SetAlpha(on and 1 or 0.55)
      for _, edge in ipairs(edges) do
        if on then fill(edge, GOLD[1], GOLD[2], GOLD[3], 1) else fill(edge, EDGE[1], EDGE[2], EDGE[3], 1) end
      end
    end
  end
  pcall(tab.Icon.SetTexture, tab.Icon, icon)
  return tab
end

-- A progress bar with the game's own bar fill. bar.text is its caption.
local function statusBar(parent, width, height, colour)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetSize(width, height)
  bar:SetStatusBarTexture(BAR_TEXTURE)
  if hasAtlas("UI-HUD-CoolDownManager-Bar") then pcall(bar.SetStatusBarTexture, bar, "UI-HUD-CoolDownManager-Bar") end
  bar:SetStatusBarColor(colour[1], colour[2], colour[3])
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  box(bar, 0, 0, 0, 0.75, { 0.3, 0.23, 0.12, 1 })
  bar.text = label(bar, "small")
  bar.text:SetPoint("CENTER", bar, "CENTER", 0, 0)
  return bar
end

-- The game's red button, or a plain one.
local function redButton(parent, width, text, onClick)
  local made, button = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
  if made and type(button) == "table" and type(button.SetText) == "function" then
    pcall(button.SetText, button, text)
  else
    button = CreateFrame("Button", nil, parent)
    box(button, 0.32, 0.06, 0.04, 0.95, EDGE)
    local glow = button:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints(button)
    fill(glow, 1, 0.82, 0.3, 0.12)
    local caption = label(button, "goldSmall", text)
    caption:SetPoint("CENTER", button, "CENTER", 0, 0)
  end
  button:SetSize(width, 24)
  button:SetScript("OnClick", function(self)
    local ok, err = pcall(onClick, self)
    if not ok then say("that did not work - " .. tostring(err)) end
  end)
  return button
end

-- The round rank emblem of the character sheet: disc, badge and ring.
local function emblem(parent, size)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(size, size)
  frame.disc = frame:CreateTexture(nil, "BACKGROUND")
  frame.disc:SetSize(size * 0.82, size * 0.82)
  frame.disc:SetPoint("CENTER", frame, "CENTER", 0, 0)
  frame.ring = frame:CreateTexture(nil, "OVERLAY")
  frame.ring:SetAllPoints(frame)
  if not setAtlas(frame.ring, "UI-Character-Info-Honor-RewardRing") then frame.ring:Hide() end
  -- The badge goes above the ring, whose middle is not see-through.
  local holder = CreateFrame("Frame", nil, frame)
  holder:SetAllPoints(frame)
  holder:SetFrameLevel(frame:GetFrameLevel() + 3)
  frame.badge = holder:CreateTexture(nil, "ARTWORK")
  frame.badge:SetSize(size * 0.5, size * 0.58)
  frame.badge:SetPoint("CENTER", frame, "CENTER", 0, 0)
  return frame
end

local function showEmblem(frame, side, rank, fallbackIcon)
  local name = side == "A" and "Alliance" or "Horde"
  if not setAtlas(frame.disc, "UI-Character-Info-Honor-Bar-BG-" .. name) then fill(frame.disc, 0.12, 0.08, 0.05, 1) end
  rank = tonumber(rank) or 0
  if rank > 0 and setAtlas(frame.badge, "UI-Character-Info-Honor-Icon-" .. rank) then return end
  if side and setAtlas(frame.badge, "UI-Character-Info-Honor-Icon-" .. name) then return end
  frame.badge:SetTexture(fallbackIcon)
end

-- A scrolling area with the game's thin scroll bar beside it, or the classic
-- scroll frame when the client does not have that bar.
local function scrollPane(parent, name)
  local util = _G.ScrollUtil
  if type(util) == "table" and type(util.InitScrollFrameWithScrollBar) == "function" then
    local madeBar, bar = pcall(CreateFrame, "EventFrame", nil, parent, "MinimalScrollBar")
    if madeBar and type(bar) == "table" then
      local scroll = CreateFrame("ScrollFrame", name, parent)
      bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, -2)
      bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 2)
      if pcall(util.InitScrollFrameWithScrollBar, scroll, bar) then
        if type(bar.SetHideIfUnscrollable) == "function" then pcall(bar.SetHideIfUnscrollable, bar, true) end
        return scroll
      end
      pcall(bar.Hide, bar)
      pcall(scroll.Hide, scroll)
    end
  end
  return CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
end

local function makeMovable(frame)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetClampedToScreen(true)
end

------------------------------------------------------------------------------
-- The window
------------------------------------------------------------------------------

-- The size the tabs are laid out for, and what follows from it. sizing.layout
-- changes these when the window is resized; the tabs are then built again.
local WIDTH, HEIGHT = 1000, 800
local TITLE_HEIGHT, TOP_HEIGHT, FOOT_HEIGHT, PAD = 21, 48, 26, 22
local BODY_WIDTH = WIDTH - 2 * PAD
local BODY_TOP = TITLE_HEIGHT + TOP_HEIGHT + 18
local BODY_HEIGHT = HEIGHT - BODY_TOP - FOOT_HEIGHT - 14
local PANE_WIDTH = 450                     -- room is left beside a pane for a scroll bar
local PANE_RIGHT = BODY_WIDTH / 2 + 12     -- where the right pane starts
local SECTION_GAP = 10

local TAB_ORDER = { "home", "paths", "all", "rank", "rep", "guide", "changes", "settings" }
local TAB_TITLES = { home = "Overview", paths = "Paths", all = "All Gear", rank = "Honor & Rank", rep = "Reputation", guide = "Guide", changes = "Changelog", settings = "Settings" }
local TAB_ICONS = {
  home = "Interface\\Icons\\INV_Misc_Rune_01",
  all = "Interface\\Icons\\INV_Misc_Bag_10",
  paths = "Interface\\Icons\\INV_Misc_Map_01",
  rank = "Interface\\Icons\\INV_BannerPVP_01",
  rep = "Interface\\Icons\\INV_Misc_Note_01",
  guide = "Interface\\Icons\\INV_Misc_Book_09",
  settings = "Interface\\Icons\\INV_Misc_Gear_01",
  changes = "Interface\\Icons\\INV_Misc_Book_09",
}

local window
local ui = { suffix = "" } -- widgets of the frame itself: title, top bar, footer; suffix: see sizing.buildPages
local pages = {}         -- [tab key] = { frame, refresh(state, slots, nextList, summary) }
local tabs = {}          -- the side tabs, by tab key
local currentTab = "home"
local selectedID         -- reward shown in the detail; nil follows the best one
local lastSlots
local refresh, selectTab

local function lookOf(state)
  return state and state.side and SIDE_LOOK[state.side] or NEUTRAL_LOOK
end

-- Rank Points into the current rank, and the points the rank spans.
local function rankPoints()
  local info = api("C_MajorFactions", "GetMajorFactionProgressionInfo", PVP_RANK_FACTION_ID)
  if type(info) ~= "table" or not tonumber(info.renownLevelThreshold) then
    info = api("C_MajorFactions", "GetMajorFactionData", PVP_RANK_FACTION_ID)
  end
  if type(info) ~= "table" then return nil end
  return tonumber(info.renownReputationEarned), tonumber(info.renownLevelThreshold)
end

-- The game's name of a rank for a side ("H" or "A").
local function rankName(rank, side)
  rank = tonumber(rank) or 0
  if rank <= 0 then
    local civilian = _G.PVP_RANK_0_NAME
    return type(civilian) == "string" and civilian ~= "" and civilian or "Civilian"
  end
  local enum = _G.Enum
  local first = type(enum) == "table" and type(enum.PvPRanks) == "table" and tonumber(enum.PvPRanks.Rank_1) or 5
  local text = _G["PVP_RANK_" .. (first + rank - 1) .. "_" .. (side == "A" and 1 or 0)]
  if type(text) == "string" and text ~= "" then return text end
  local names = RANK_NAMES[side or ""]
  return names and names[rank] or ("Rank " .. rank)
end

-- What the game gives for reaching a rank: a list of { icon, text, itemID }.
local function rankRewards(rank)
  local out = {}
  local list = api("C_MajorFactions", "GetRenownRewardsForLevel", PVP_RANK_FACTION_ID, rank)
  if type(list) ~= "table" then return out end
  for _, reward in ipairs(list) do
    if type(reward) == "table" then
      local text = type(reward.description) == "string" and reward.description ~= "" and reward.description
        or type(reward.name) == "string" and reward.name or nil
      if text then out[#out + 1] = { icon = reward.icon, text = text, itemID = tonumber(reward.itemID) } end
    end
  end
  return out
end

-- Name, standing id, points into the standing, points the standing spans.
local function readRep(faction)
  local info = api("C_Reputation", "GetFactionDataByID", faction)
  if type(info) == "table" and info.name then
    local low = tonumber(info.currentReactionThreshold) or 0
    local high = tonumber(info.nextReactionThreshold) or low
    local now = tonumber(info.currentStanding) or low
    return info.name, tonumber(info.reaction), now - low, high - low
  end
  local name, _, standing, low, high, now = api(nil, "GetFactionInfoByID", faction)
  if name then
    low, high, now = tonumber(low) or 0, tonumber(high) or 0, tonumber(now) or 0
    return name, tonumber(standing), now - low, high - low
  end
  return nil
end

-- The reward with this id in the last built slots, and its slot record.
local function findEntry(id)
  if not id then return nil end
  for _, s in ipairs(lastSlots or {}) do
    for _, entry in ipairs(s.entries) do
      if entry.id == id then return entry, s end
    end
  end
  return nil
end

local function selectItem(self)
  if not self.itemID then return end
  selectedID = self.itemID
  pcall(refresh)
end

-- Two panes side by side in a page, from `top` down, with a thin line between.
local function panes(page, top, divider)
  local height = BODY_HEIGHT - top
  local left = CreateFrame("Frame", nil, page)
  left:SetSize(PANE_WIDTH, height)
  left:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -top)
  local right = CreateFrame("Frame", nil, page)
  right:SetSize(PANE_WIDTH, height)
  right:SetPoint("TOPLEFT", page, "TOPLEFT", PANE_RIGHT, -top)
  if divider then
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetWidth(1)
    line:SetPoint("TOP", page, "TOP", 0, -top)
    line:SetPoint("BOTTOM", page, "BOTTOM", 0, 0)
    fill(line, LINE[1], LINE[2], LINE[3], 0.8)
  end
  return left, right, height
end

-- Places a header bar in a pane at depth y. Returns the bar and the depth under it.
local function headerAt(pane, y, text, note)
  local bar = headerBar(pane, PANE_WIDTH, text)
  bar:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -y)
  if note then bar.note:SetText(note) end
  return bar, y + HEADER_HEIGHT + 2
end

-- The detail of one reward: a card with icon and name, price, what is still
-- needed, and a bar for how much of the price is held.
local DETAIL_HEIGHT = 166
local function buildDetail(parent, width)
  local detail = CreateFrame("Frame", nil, parent)
  detail:SetSize(width, DETAIL_HEIGHT)
  local card = cardFrame(detail)
  card:SetSize(width, 82)
  card:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, 0)
  detail.iconButton = CreateFrame("Button", nil, card)
  detail.iconButton:SetSize(46, 46)
  detail.iconButton:SetPoint("LEFT", card, "LEFT", 18, 0)
  detail.icon = detail.iconButton:CreateTexture(nil, "ARTWORK")
  detail.icon:SetAllPoints(detail.iconButton)
  detail.iconButton:SetScript("OnEnter", showTip)
  detail.iconButton:SetScript("OnLeave", hideTip)
  detail.name = label(card, "name")
  detail.name:SetPoint("TOPLEFT", detail.iconButton, "TOPRIGHT", 12, 4)
  detail.name:SetPoint("RIGHT", card, "RIGHT", -10, 0)
  detail.name:SetJustifyH("LEFT")
  oneLine(detail.name)
  detail.level = label(card, "small")
  detail.level:SetPoint("TOPLEFT", detail.name, "BOTTOMLEFT", 0, -3)
  detail.source = label(card, "small")
  detail.source:SetPoint("TOPLEFT", detail.level, "BOTTOMLEFT", 0, -4)
  detail.source:SetPoint("RIGHT", card, "RIGHT", -10, 0)
  detail.source:SetJustifyH("LEFT")
  tint(detail.source, DIM)
  oneLine(detail.source)
  detail.price = statRow(detail, width, 1, "Price")
  detail.price:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, -88)
  detail.need = statRow(detail, width, 2, "Still needed")
  detail.need:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, -115)
  detail.bar = statusBar(detail, width, 18, { 0.85, 0.65, 0.1 })
  detail.bar:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, -148)
  return detail
end

local function showDetail(detail, entry)
  if not entry then
    detail.iconButton.itemID = nil
    detail.icon:SetTexture(ICON)
    detail.name:SetText("|cff40ff40Nothing better from PvP|r")
    detail.level:SetText("Every slot already beats the rewards on offer.")
    detail.source:SetText("")
    detail.price.value:SetText("-")
    detail.need.value:SetText("-")
    detail.bar:SetValue(0)
    detail.bar.text:SetText("")
    return
  end
  local a = entry.a
  local quest = entry.item.src == "quest"
  detail.iconButton.itemID = entry.id
  detail.icon:SetTexture(itemIcon(entry.id))
  detail.name:SetText(nameOf(entry.item))
  detail.level:SetText(entry.slot.label .. DOT .. "Item level " .. entry.item.ilvl .. "  |cff40ff40(+" .. entry.delta .. ")|r")
  detail.source:SetText(tostring(a.source or ""))
  detail.price.value:SetText(tostring(a.cost))
  if a.questDone then
    detail.need.value:SetText("|cff4dc74dnothing - you already completed its quest|r")
  elseif a.need then
    detail.need.value:SetText("|cffff6060" .. a.need .. (a.unknown and ", standing not known" or "") .. "|r")
  elseif a.unknown then
    detail.need.value:SetText("|cffffd100the required standing is not known|r")
  elseif quest then
    detail.need.value:SetText("|cff40ff40nothing - finish the quest|r")
  else
    detail.need.value:SetText("|cff40ff40nothing - ready to get now|r")
  end
  detail.bar:SetValue((a.ready or a.questDone) and 1 or a.progress)
  if a.questDone then
    detail.bar:SetStatusBarColor(0.2, 0.7, 0.2)
    detail.bar.text:SetText("Quest already completed")
  elseif a.ready then
    detail.bar:SetStatusBarColor(0.2, 0.7, 0.2)
    detail.bar.text:SetText(quest and "Quest reward" or "Ready")
  else
    detail.bar:SetStatusBarColor(0.85, 0.65, 0.1)
    detail.bar.text:SetText(math.floor(a.progress * 100 + 0.5) .. "% of the price")
  end
  if a.skipped then detail.bar.text:SetText(detail.bar.text:GetText() .. "  (skipped on the Paths tab)") end
end

local function statusText(entry)
  local text, r, g, b = statusOf(entry)
  return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), text)
end

-- All Gear page -----------------------------------------------------------
-- The full list on the left; the chosen reward, what is worn in its slot and
-- the slot's other rewards on the right.

local BOARD_HEIGHTS = { header = 30, item = 62, plain = 24 }
local BOARD_BAR_HEIGHT = 14

-- Shows an entry's progress on the full bar of its row in the list: the bar's
-- fill, its colour and a caption on it.
local function showBoardBar(bar, entry)
  local text, _, _, _, share, colour = statusOf(entry)
  if not entry or not colour then
    bar:Hide()
    return
  end
  bar:SetStatusBarColor(colour[1], colour[2], colour[3])
  bar:SetValue(share)
  if string.find(text, "%%$") then
    bar.text:SetText(text .. " of the price")
  elseif text == "Quest" then
    bar.text:SetText("Quest reward")
  elseif text == "Quest done" then
    bar.text:SetText("Quest already completed")
  else
    bar.text:SetText(text)
  end
  bar:Show()
end

local function buildAllPage(page)
  local out = {}
  local left, right = panes(page, 0, true)

  local _, y = headerAt(left, 0, "All Gear", "click a reward")
  local scroll = scrollPane(left, "WarkitScroll" .. ui.suffix)
  scroll:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -y)
  scroll:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", 0, 0)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(PANE_WIDTH, 1)
  scroll:SetScrollChild(content)
  local rows = {}

  local function rowAt(index)
    local row = rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, content)
    row:SetWidth(PANE_WIDTH)
    row.band = stripe(row)
    row.bar = statusBar(row, PANE_WIDTH - 60, BOARD_BAR_HEIGHT, BAR_COLOURS.mid)
    row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 48, 5)
    fontSize(row.bar.text, 11)
    row.bar:Hide()
    row.pick = row:CreateTexture(nil, "BORDER")
    row.pick:SetAllPoints(row)
    fill(row.pick, 1, 0.82, 0, 0.16)
    local glow = row:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints(row)
    fill(glow, 1, 0.82, 0, 0.08)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.right = label(row, "white")
    row.right:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -7)
    row.right:SetJustifyH("RIGHT")
    row.left = label(row, "gold")
    row.left:SetJustifyH("LEFT")
    oneLine(row.left)
    row.sub = label(row, "small")
    row.sub:SetJustifyH("LEFT")
    oneLine(row.sub)
    row:SetScript("OnEnter", showTip)
    row:SetScript("OnLeave", hideTip)
    row:SetScript("OnClick", selectItem)
    rows[index] = row
    return row
  end

  y = 0
  out.detailBar, y = headerAt(right, y, "Selected Reward")
  out.detail = buildDetail(right, PANE_WIDTH)
  out.detail:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y)
  y = y + DETAIL_HEIGHT + SECTION_GAP
  out.wornBar, y = headerAt(right, y, "You Wear")
  out.worn = {}
  for index = 1, 2 do
    local row = listRow(right, PANE_WIDTH, index)
    row:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y - (index - 1) * ROW_HEIGHT)
    out.worn[index] = row
  end
  out.wornEmpty = label(right, "dim", "nothing in this slot")
  out.wornEmpty:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -y - 5)
  y = y + 2 * ROW_HEIGHT + SECTION_GAP
  out.othersBar, y = headerAt(right, y, "Rewards for This Slot")
  out.others = {}
  for index = 1, MAX_PER_SLOT do
    local row = listRow(right, PANE_WIDTH, index)
    row:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y - (index - 1) * ROW_HEIGHT)
    oneLine(row.value, 84)               -- room for "Quest done" and "Skipped"
    row.level = label(row, "dim")
    row.level:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
    row.level:SetJustifyH("RIGHT")
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.label:SetPoint("RIGHT", row.level, "LEFT", -6, 0)
    row:SetScript("OnClick", selectItem)
    out.others[index] = row
  end
  out.more = label(right, "dim")
  out.more:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -y - MAX_PER_SLOT * ROW_HEIGHT - 6)

  out.refresh = function(state, slots, nextList)
    local chosen, record = findEntry(selectedID)
    if not chosen and nextList[1] then chosen, record = findEntry(nextList[1].id) end

    -- The list.
    local built, lines = pcall(buildLines, slots)
    if not built or type(lines) ~= "table" then lines = { { header = "Could not build the list: " .. tostring(lines) } } end
    local depth, band = 0, 0
    for index, line in ipairs(lines) do
      local row = rowAt(index)
      local kind = line.header and "header" or line.id and "item" or "plain"
      local rowHeight = BOARD_HEIGHTS[kind]
      row.itemID = line.id
      row:SetHeight(rowHeight)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -depth)
      depth = depth + rowHeight
      row.left:ClearAllPoints()
      row.sub:ClearAllPoints()
      row.pick:Hide()
      showBoardBar(row.bar, line.entry)
      if kind == "header" then
        band = 0
        row.band:Hide()
        row.icon:Hide()
        row.left:SetPoint("LEFT", row, "LEFT", 8, -3)
        row.left:SetPoint("RIGHT", row, "RIGHT", -4, -3)
        row.left:SetText("|cffffd100" .. line.header .. "|r")
        row.right:SetText("")
        row.sub:SetText("")
      elseif kind == "item" then
        band = band + 1
        if band % 2 == 1 then row.band:Show() else row.band:Hide() end
        if chosen and line.id == chosen.id then row.pick:Show() end
        row.icon:SetTexture(itemIcon(line.id))
        row.icon:Show()
        row.left:SetPoint("TOPLEFT", row, "TOPLEFT", 48, -7)
        row.left:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
        row.left:SetText(tostring(line.text or ""))
        row.right:SetText(line.right or "")
        row.sub:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 48, 23)
        row.sub:SetPoint("RIGHT", row, "RIGHT", -12, 0)
        row.sub:SetText(line.sub or "")
      else
        row.band:Hide()
        row.icon:Hide()
        row.left:SetPoint("LEFT", row, "LEFT", 48, 0)
        row.left:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.left:SetText(tostring(line.text or ""))
        row.right:SetText("")
        row.sub:SetText("")
      end
      row:Show()
    end
    for index = #lines + 1, #rows do rows[index]:Hide() end
    content:SetHeight(math.max(1, depth))

    -- The chosen reward and its slot.
    out.detailBar.text:SetText(selectedID and chosen and chosen.id == selectedID and "Selected Reward" or "Next Upgrade")
    showDetail(out.detail, chosen)
    local worn = record and record.worn or {}
    for index, row in ipairs(out.worn) do
      local piece = worn[index]
      if piece then
        row.itemLink = piece.link
        row.icon:SetTexture(piece.id and itemIcon(piece.id) or QUESTION_ICON)
        row.label:SetText(tostring(piece.link))
        row.value:SetText("item level " .. tostring(piece.ilvl))
        row:Show()
      else
        row.itemLink = nil
        row:Hide()
      end
    end
    out.wornBar.text:SetText(record and ("You Wear" .. DOT .. record.slot.label) or "You Wear")
    if record and #worn == 0 then out.wornEmpty:Show() else out.wornEmpty:Hide() end
    local entries = record and record.entries or {}
    for index, row in ipairs(out.others) do
      local entry = entries[index]
      if entry then
        row.itemID = entry.id
        row.icon:SetTexture(itemIcon(entry.id))
        row.label:SetText(nameOf(entry.item))
        row.level:SetText(entry.item.ilvl .. " (+" .. entry.delta .. ")")
        row.value:SetText(statusText(entry))
        showBar(row.bar, entry)
        if chosen and entry.id == chosen.id then row.pick:Show() else row.pick:Hide() end
        row:Show()
      else
        row.itemID = nil
        row:Hide()
      end
    end
    out.more:SetText(record and record.more > 0 and ("... and " .. record.more .. " lower ones") or "")
  end
  return out
end

-- Honor & Rank page -------------------------------------------------------
-- The rank and its progress on the left; the ladder of ranks on the right.

-- How many rewards this character can use need each rank.
local function gearByRank(state)
  local counts = {}
  local data = WarkitData
  if type(data) ~= "table" or type(data.items) ~= "table" then return counts end
  for id, item in pairs(data.items) do
    if type(item) == "table" and item.src ~= "seal" and item.inv and item.ilvl and tonumber(item.rank) and item.rank > 0 then
      local ok, show = pcall(usable, item, id, state)
      if ok and show then counts[item.rank] = (counts[item.rank] or 0) + 1 end
    end
  end
  return counts
end

-- The slot a piece of gear goes in, by its inventory type: place in SLOTS and label.
local SLOT_BY_INV = {}
for index, slot in ipairs(SLOTS) do
  for _, inv in ipairs(slot.inv) do SLOT_BY_INV[inv] = { index = index, label = slot.label } end
end

-- The gear this character can use that needs exactly this rank, in the order of
-- the slots: a list of { id, item, a, slot, worn }.
local function gearOfRank(rank, state)
  local list = {}
  local data = WarkitData
  if type(data) ~= "table" or type(data.items) ~= "table" then return list end
  local worn = {}
  for _, piece in pairs(state.equipped) do
    if piece.id then worn[piece.id] = true end
  end
  for id, item in pairs(data.items) do
    if type(item) == "table" and item.src ~= "seal" and item.inv and item.ilvl and tonumber(item.rank) == rank then
      local ok, show = pcall(usable, item, id, state)
      if ok and show then
        local assessed, a = pcall(assess, item, data, state)
        if not assessed or type(a) ~= "table" then a = { cost = "?", unknown = false, ready = false, progress = 0 } end
        a.skipped = skipped(id)
        list[#list + 1] = { id = id, item = item, a = a, slot = SLOT_BY_INV[item.inv], worn = worn[id] == true }
      end
    end
  end
  table.sort(list, function(x, y)
    local first, second = x.slot and x.slot.index or 99, y.slot and y.slot.index or 99
    if first ~= second then return first < second end
    if x.item.ilvl ~= y.item.ilvl then return x.item.ilvl > y.item.ilvl end
    return x.id < y.id
  end)
  return list
end

local BADGE = "UI-Character-Info-Honor-Icon-"

local function buildRankPage(page)
  local out = {}
  local left, right = panes(page, 0, true)

  -- The ladder, on the left.
  local _, y = headerAt(left, 0, "Ranks & Rewards", "your gear" .. DOT .. "points")
  out.ladder = {}
  local chosenRank          -- the rank clicked in the ladder; nil follows the next rank with gear
  local badges = hasAtlas(BADGE .. 1)
  for rank = 0, MAX_RANK do
    local row = listRow(left, PANE_WIDTH, rank + 1)
    row:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -y - rank * ROW_HEIGHT)
    -- The mark of the rank whose rewards are listed under the ladder.
    row.chosen = row:CreateTexture(nil, "BORDER")
    row.chosen:SetAllPoints(row)
    fill(row.chosen, 1, 1, 1, 0.07)
    row.chosen:Hide()
    row.chosenEdge = row:CreateTexture(nil, "ARTWORK")
    row.chosenEdge:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.chosenEdge:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.chosenEdge:SetWidth(2)
    fill(row.chosenEdge, 1, 0.82, 0, 0.9)
    row.chosenEdge:Hide()
    if rank > 0 then
      row:SetScript("OnClick", function()
        chosenRank = rank
        pcall(refresh)
      end)
    end
    -- The rank's badge between its number and its name, when the client has
    -- the badges.
    row.icon:ClearAllPoints()
    row.icon:SetSize(16, 19)
    row.icon:SetPoint("LEFT", row, "LEFT", 22, 0)
    if not (badges and rank > 0 and setAtlas(row.icon, BADGE .. rank)) then row.icon:Hide() end
    row.number = label(row, "mid", tostring(rank))
    row.number:SetPoint("RIGHT", row, "LEFT", badges and 19 or 26, 0)
    row.number:SetJustifyH("RIGHT")
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", row, "LEFT", badges and 42 or 36, 0)
    row.label:SetWidth(146)
    row.value:SetWidth(50)
    fontSize(row.label, 13)
    fontSize(row.value, 13)
    row.gear = label(row, "small")
    row.gear:SetPoint("RIGHT", row.value, "LEFT", -4, 0)
    row.gear:SetWidth(56)
    oneLine(row.gear)
    row.gear:SetJustifyH("RIGHT")
    row.reward = label(row, "small")
    row.reward:SetPoint("LEFT", row.label, "RIGHT", 4, 0)
    row.reward:SetPoint("RIGHT", row.gear, "LEFT", -4, 0)
    row.reward:SetJustifyH("LEFT")
    tint(row.reward, DIM)
    oneLine(row.reward)
    out.ladder[rank] = row
  end

  -- On the right, the rewards of the rank clicked in the ladder: what the game
  -- gives for the rank, then the gear that needs it. The list scrolls.
  out.itemsBar, y = headerAt(right, 0, "Rank Rewards", "click a rank on the left")
  local itemScroll = scrollPane(right, "WarkitRankScroll" .. ui.suffix)
  itemScroll:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y)
  itemScroll:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, 0)
  local itemContent = CreateFrame("Frame", nil, itemScroll)
  itemContent:SetSize(PANE_WIDTH, 1)
  itemScroll:SetScrollChild(itemContent)
  local itemRows = {}
  local function itemRow(index)
    local row = itemRows[index]
    if row then return row end
    row = listRow(itemContent, PANE_WIDTH, index)
    row:SetPoint("TOPLEFT", itemContent, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    oneLine(row.value, 84)
    row.slot = label(row, "dim")
    row.slot:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
    row.slot:SetJustifyH("RIGHT")
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.label:SetPoint("RIGHT", row.slot, "LEFT", -6, 0)
    -- A click on a piece that is an upgrade opens it on the All Gear tab.
    row:SetScript("OnClick", function(self)
      if self.itemID and findEntry(self.itemID) then
        selectedID = self.itemID
        selectTab("all")
      end
    end)
    itemRows[index] = row
    return row
  end
  out.ladderNote = label(itemContent, "small")
  out.ladderNote:SetWidth(PANE_WIDTH - 16)
  out.ladderNote:SetJustifyH("LEFT")
  tint(out.ladderNote, DIM)
  local shownRank

  -- Fills the list with the rewards of one rank.
  local function showRankItems(state, rank)
    local gear = gearOfRank(rank, state)
    local listed = {}
    for _, entry in ipairs(gear) do listed[entry.id] = true end
    local used = 0
    -- What the game names for the rank: an item of its own always, a plain
    -- line ("Elite Wrist Upgrade") only when no gear stands for it.
    for _, reward in ipairs(rankRewards(rank)) do
      if (reward.itemID and not listed[reward.itemID]) or (not reward.itemID and #gear == 0) then
        used = used + 1
        local row = itemRow(used)
        row.itemID = reward.itemID
        row.icon:SetTexture(reward.icon or (reward.itemID and itemIcon(reward.itemID)) or QUESTION_ICON)
        row.label:SetText("|cfff2ede6" .. reward.text .. "|r")
        row.slot:SetText("")
        row.value:SetText("")
        setBar(row.bar, nil)
        row:Show()
      end
    end
    for _, entry in ipairs(gear) do
      used = used + 1
      local row = itemRow(used)
      row.itemID = entry.id
      row.icon:SetTexture(itemIcon(entry.id))
      row.label:SetText(nameOf(entry.item))
      row.slot:SetText(entry.slot and entry.slot.label or "")
      if entry.worn then
        row.value:SetText("|cff808080Worn|r")
        setBar(row.bar, nil)
      elseif owned(entry.id) then
        row.value:SetText("|cff40ff40Owned|r")
        setBar(row.bar, nil)
      else
        row.value:SetText(statusText(entry))
        showBar(row.bar, entry)
      end
      row:Show()
    end
    for index = used + 1, #itemRows do itemRows[index]:Hide() end

    local note = "A rank unlocks its rewards at the honor vendor. Epic Premier pieces need a rank, the rare piece and an Emboldened Seal."
    if used == 0 then note = "Nothing is listed for this rank.\n" .. note end
    out.ladderNote:ClearAllPoints()
    out.ladderNote:SetPoint("TOPLEFT", itemContent, "TOPLEFT", 8, -used * ROW_HEIGHT - 8)
    out.ladderNote:SetText(note)
    itemContent:SetHeight(used * ROW_HEIGHT + 52)
    if shownRank ~= rank then
      shownRank = rank
      pcall(itemScroll.SetVerticalScroll, itemScroll, 0)
    end
    out.itemsBar.text:SetText("Rewards of Rank " .. rank)
    out.itemsBar.note:SetText(#gear > 0 and (#gear .. (#gear == 1 and " item for you" or " items for you")) or "click a rank on the left")
  end

  out.refresh = function(state)
    local rank = tonumber(state.rank) or 0
    local counts = gearByRank(state)
    -- The next rank that gives something.
    local nextRank
    for step = rank + 1, MAX_RANK do
      if not nextRank and #rankRewards(step) > 0 then nextRank = step end
    end
    for step = 0, MAX_RANK do
      local row = out.ladder[step]
      row.label:SetText(rankName(step, state.side))
      if step == rank and state.rank then row.pick:Show() else row.pick:Hide() end
      if step <= rank and state.rank then
        tint(row.label, GOLD)
        tint(row.number, GOLD)
      else
        row.label:SetTextColor(0.95, 0.93, 0.9)
        row.number:SetTextColor(0.95, 0.93, 0.9)
      end
      local list = step > 0 and rankRewards(step) or {}
      row.reward:SetText(list[1] and list[1].text or "")
      row.gear:SetText(counts[step] and (counts[step] .. (counts[step] == 1 and " item" or " items")) or "")
      row.value:SetText(step > 0 and RANK_TOTALS[step] and number(RANK_TOTALS[step]) or "")
    end

    -- The rank whose rewards are listed: the one clicked, else the next rank
    -- with gear for this character, else the next one that gives anything.
    local chosen = chosenRank
    if not chosen then
      for step = rank + 1, MAX_RANK do
        if counts[step] then
          chosen = step
          break
        end
      end
      chosen = chosen or nextRank or math.max(1, math.min(rank, MAX_RANK))
    end
    for step = 0, MAX_RANK do
      local row = out.ladder[step]
      if step == chosen then
        row.chosen:Show()
        row.chosenEdge:Show()
      else
        row.chosen:Hide()
        row.chosenEdge:Hide()
      end
    end
    pcall(showRankItems, state, chosen)
    -- The name column is as wide as this side's longest rank name; the reward
    -- names get the rest.
    local widest = 0
    for step = 0, MAX_RANK do
      local name = out.ladder[step].label
      local measured, width = pcall(name.GetUnboundedStringWidth or name.GetStringWidth, name)
      if measured and type(width) == "number" and width > widest then widest = width end
    end
    if widest > 0 then
      widest = math.max(100, math.min(160, math.ceil(widest) + 2))
      for step = 0, MAX_RANK do out.ladder[step].label:SetWidth(widest) end
    end
  end
  return out
end

-- Overview page -----------------------------------------------------------
-- The first tab. Left: the rank with its bar, the next rank's rewards, the
-- progress figures and the Marks of Honor. Right: the upgrades to go for
-- next, the standing with the battleground factions, and the gear in short.

local function buildHomePage(page)
  local REWARD_ROWS, REWARD_HEIGHT, NEXT_ROWS = 3, 30, 6
  local out = {}
  local left, right = panes(page, 0, true)
  local data = WarkitData
  local markIDs = type(data) == "table" and type(data.marks) == "table" and data.marks or {}

  -- The rank.
  out.emblem = emblem(left, 124)
  out.emblem:SetPoint("TOPLEFT", left, "TOPLEFT", 30, -26)
  out.name = label(left, "hero")
  out.name:SetPoint("TOPLEFT", out.emblem, "TOPRIGHT", 30, -18)
  out.sub = label(left, "dim")
  out.sub:SetPoint("TOPLEFT", out.name, "BOTTOMLEFT", 0, -5)
  out.points = label(left, "goldSmall")
  out.points:SetPoint("TOPLEFT", out.sub, "BOTTOMLEFT", 0, -18)
  out.bar = statusBar(left, PANE_WIDTH - 124 - 30 - 30 - 12, 18, { 0.2, 0.7, 0.2 })
  out.bar:SetPoint("TOPLEFT", out.points, "BOTTOMLEFT", 0, -6)

  local y = 180
  out.rewardsBar, y = headerAt(left, y, "Next Rewards")
  out.rewards = {}
  for index = 1, REWARD_ROWS do
    local row = listRow(left, PANE_WIDTH, index, REWARD_HEIGHT)
    row:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -y - (index - 1) * REWARD_HEIGHT)
    out.rewards[index] = row
  end
  out.rewardsNote = label(left, "small")
  out.rewardsNote:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -y - REWARD_ROWS * REWARD_HEIGHT - 4)
  out.rewardsNote:SetWidth(PANE_WIDTH - 16)
  out.rewardsNote:SetJustifyH("LEFT")
  tint(out.rewardsNote, DIM)
  y = y + REWARD_ROWS * REWARD_HEIGHT + 34

  local _
  _, y = headerAt(left, y, "Progress")
  out.stats = {}
  for index, spec in ipairs({ { "total", "Rank Points in total" }, { "next", "To the next rank" },
    { "honor", "Honor" }, { "locked", "Gear waiting for a higher rank" } }) do
    local row = statRow(left, PANE_WIDTH, index, spec[2])
    row:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -y - (index - 1) * STAT_ROW_HEIGHT)
    out.stats[spec[1]] = row
  end
  y = y + 4 * STAT_ROW_HEIGHT + SECTION_GAP

  _, y = headerAt(left, y, "Marks of Honor")
  out.marks = {}
  for index, key in ipairs(MARK_ORDER) do
    local row = listRow(left, PANE_WIDTH, index)
    row:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -y - (index - 1) * ROW_HEIGHT)
    row.itemID = markIDs[key]
    row.icon:SetTexture(markIDs[key] and itemIcon(markIDs[key]) or QUESTION_ICON)
    row.label:SetText((BG_NAMES[key] or key) .. " Mark of Honor")
    out.marks[index] = row
  end

  -- The upgrades to go for next: the best one of each slot, closest first.
  y = 0
  _, y = headerAt(right, y, "Next Upgrades", "click one for the All Gear tab")
  out.next = {}
  for index = 1, NEXT_ROWS do
    local row = listRow(right, PANE_WIDTH, index)
    row:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y - (index - 1) * ROW_HEIGHT)
    oneLine(row.value, 84)
    row.slot = label(row, "dim")
    row.slot:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
    row.slot:SetJustifyH("RIGHT")
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.label:SetPoint("RIGHT", row.slot, "LEFT", -6, 0)
    row:SetScript("OnClick", function(self)
      if self.itemID and findEntry(self.itemID) then
        selectedID = self.itemID
        selectTab("all")
      end
    end)
    out.next[index] = row
  end
  out.nextNote = label(right, "small")
  out.nextNote:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -y - 6)
  out.nextNote:SetWidth(PANE_WIDTH - 16)
  out.nextNote:SetJustifyH("LEFT")
  tint(out.nextNote, DIM)
  y = y + NEXT_ROWS * ROW_HEIGHT + SECTION_GAP

  -- The standing with each battleground's faction.
  _, y = headerAt(right, y, "Battleground Reputation", "click one for the Reputation tab")
  out.factions = {}
  for index, key in ipairs(MARK_ORDER) do
    local row = listRow(right, PANE_WIDTH, index)
    row:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y - (index - 1) * ROW_HEIGHT)
    row.icon:SetTexture(markIcon(key) or QUESTION_ICON)
    row.label:SetText(BG_NAMES[key] or key)
    row.tip = BG_NAMES[key] or key
    row:SetScript("OnClick", function() selectTab("rep") end)
    out.factions[index] = row
  end
  y = y + #MARK_ORDER * ROW_HEIGHT + SECTION_GAP

  _, y = headerAt(right, y, "Gear")
  out.gear = {}
  for index, spec in ipairs({ { "slots", "Slots with an upgrade from PvP" }, { "ready", "Ready to buy now" },
    { "quests", "Waiting on a quest" }, { "skipped", "Rewards you are not interested in" } }) do
    local row = statRow(right, PANE_WIDTH, index, spec[2])
    row:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y - (index - 1) * STAT_ROW_HEIGHT)
    out.gear[spec[1]] = row
  end

  out.refresh = function(state, slots, nextList, summary)
    local look = lookOf(state)
    local rank = tonumber(state.rank) or 0
    local earned, needed = summary.earned, summary.needed
    showEmblem(out.emblem, state.side, rank, look.icon)
    out.name:SetText(state.rank and rankName(rank, state.side) or "PvP Rank")
    out.sub:SetText(state.rank and ("Rank " .. rank .. (look.name ~= "" and (DOT .. look.name) or "")) or "The game does not report a rank.")
    if earned and needed and needed > 0 then
      local share = math.max(0, math.min(1, earned / needed))
      out.points:SetText(withPicture(rankPointsPicture(), "Rank Points: |cffffffff" .. number(earned) .. " / " .. number(needed) .. "|r"))
      out.bar:SetValue(share)
      out.bar.text:SetText(math.floor(share * 100) .. "% to Rank " .. (rank + 1))
    else
      out.points:SetText(withPicture(rankPointsPicture(), "Rank Points: |cffffffff-|r"))
      out.bar:SetValue(rank >= MAX_RANK and 1 or 0)
      out.bar.text:SetText(rank >= MAX_RANK and "Highest rank" or "not available")
    end

    -- The next rank that gives something.
    local nextRank, rewards
    for step = rank + 1, MAX_RANK do
      local list = rankRewards(step)
      if #list > 0 then
        nextRank, rewards = step, list
        break
      end
    end
    out.rewardsBar.text:SetText(nextRank and ("Next Rewards at Rank " .. nextRank) or "Next Rewards")
    for index, row in ipairs(out.rewards) do
      local reward = rewards and rewards[index] or nil
      if reward then
        row.itemID = reward.itemID
        row.icon:SetTexture(reward.icon or QUESTION_ICON)
        row.label:SetText(reward.text)
        row:Show()
      else
        row.itemID = nil
        row:Hide()
      end
    end
    local vendor = state.side == "A" and _G.PVP_RANK_REWARDS_VENDOR_ALLIANCE or _G.PVP_RANK_REWARDS_VENDOR_HORDE
    out.rewardsNote:ClearAllPoints()
    out.rewardsNote:SetPoint("TOPLEFT", out.rewards[1], "TOPLEFT", 8, -math.min(rewards and #rewards or 0, REWARD_ROWS) * REWARD_HEIGHT - 6)
    if not rewards then
      out.rewardsNote:SetText(rank >= MAX_RANK and "You hold the highest rank." or "The game lists no rewards for the next ranks.")
    else
      out.rewardsNote:SetText(type(vendor) == "string" and vendor or "")
    end

    local counts = gearByRank(state)
    local locked = 0
    for need, amount in pairs(counts) do
      if need > rank then locked = locked + amount end
    end
    local base = rank == 0 and 0 or RANK_TOTALS[rank]
    local pointsImage, honorImage = rankPointsPicture(), honorPicture()
    out.stats.total.value:SetText(base and earned and (number(base + earned) .. (pointsImage ~= "" and (" " .. pointsImage) or "")) or "-")
    out.stats.next.value:SetText(earned and needed and needed > earned
      and (number(needed - earned) .. (pointsImage ~= "" and (" " .. pointsImage) or " points")) or "-")
    out.stats.honor.value:SetText(number(state.honor or 0)
      .. (state.honorMax and state.honorMax > 0 and (" / " .. number(state.honorMax)) or "")
      .. (honorImage ~= "" and (" " .. honorImage) or ""))
    out.stats.locked.value:SetText(locked .. (locked == 1 and " piece" or " pieces"))
    for index, key in ipairs(MARK_ORDER) do
      out.marks[index].value:SetText(tostring(state.marks[key] or 0))
    end

    -- The upgrades to go for: not the ones whose quest is done or that are
    -- marked not interested.
    local used = 0
    for _, entry in ipairs(nextList or {}) do
      if used < NEXT_ROWS and (entry.order or 9) <= 4 then
        used = used + 1
        local row = out.next[used]
        row.itemID = entry.id
        row.icon:SetTexture(itemIcon(entry.id))
        row.label:SetText(nameOf(entry.item))
        row.slot:SetText(entry.slot and entry.slot.label or "")
        row.value:SetText(statusText(entry))
        showBar(row.bar, entry)
        row:Show()
      end
    end
    for index = used + 1, NEXT_ROWS do out.next[index]:Hide() end
    out.nextNote:SetText(used > 0 and "" or slots and "Nothing from PvP beats what you wear."
      or "Reward data is missing (Data.lua did not load).")

    local factions = BG_FACTIONS[state.side or ""] or {}
    for index, key in ipairs(MARK_ORDER) do
      local row = out.factions[index]
      local name, standing, now, span
      if factions[key] then name, standing, now, span = readRep(factions[key]) end
      row.label:SetText((BG_NAMES[key] or key) .. (name and ("  |cffa89c88" .. name .. "|r") or ""))
      if standing then
        local text = STANDING_NAMES[standing] or ("Standing " .. standing)
        local share = 1
        if span and span > 0 then
          text = text .. "  |cffa89c88" .. number(now) .. " / " .. number(span) .. "|r"
          share = math.max(0, math.min(1, now / span))
        end
        row.value:SetText(text)
        setBar(row.bar, share, look.bar)
        row.tipMore = "You are " .. (STANDING_NAMES[standing] or ("standing " .. standing))
          .. (name and (" with " .. name) or "") .. ". Click for the Reputation tab."
      else
        row.value:SetText("|cff808080not met yet|r")
        setBar(row.bar, nil)
        row.tipMore = "Click for the Reputation tab."
      end
    end

    local upgrades, passed = 0, 0
    for _, s in ipairs(slots or {}) do
      if s.featured and (s.featured.order or 9) <= 4 then upgrades = upgrades + 1 end
    end
    if type(WarkitSettings) == "table" and type(WarkitSettings.skipped) == "table" then
      for _ in pairs(WarkitSettings.skipped) do passed = passed + 1 end
    end
    out.gear.slots.value:SetText(slots and (upgrades .. " of " .. #slots) or "-")
    out.gear.ready.value:SetText(tostring(summary.ready or 0))
    out.gear.quests.value:SetText(tostring(summary.quests or 0))
    out.gear.skipped.value:SetText(tostring(passed))
  end
  return out
end

-- Reputation page ---------------------------------------------------------
-- Standing with the four battleground factions on the left; how many rewards
-- each standing opens on the right.

local function rewardsByStanding(state)
  local out = {}
  local data = WarkitData
  if type(data) ~= "table" or type(data.items) ~= "table" then return out end
  for _, item in pairs(data.items) do
    if type(item) == "table" and item.bg and (item.src == "rep" or item.src == "quest")
      and (not item.side or not state.side or item.side == state.side)
      and (not item.classes or not state.class or contains(item.classes, state.class)) then
      local standing = item.standing
      if item.src == "quest" and not standing then
        local quest = questOf(item, data, state)
        standing = quest and quest.standing or nil
      end
      if tonumber(standing) then
        out[item.bg] = out[item.bg] or {}
        out[item.bg][standing] = (out[item.bg][standing] or 0) + 1
      end
    end
  end
  return out
end

local STANDING_ORDER = { 5, 6, 7, 8 }

local function buildRepPage(page)
  local out = {}
  local left, right = panes(page, 0, true)

  local _, y = headerAt(left, 0, "Battleground Reputation")
  out.factions = {}
  for index, key in ipairs(MARK_ORDER) do
    local card = cardFrame(left)
    card:SetSize(PANE_WIDTH, 84)
    card:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -y - (index - 1) * 92)
    card.title = label(card, "gold", BG_NAMES[key] or key)
    card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -14)
    card.faction = label(card, "small")
    card.faction:SetPoint("LEFT", card.title, "RIGHT", 8, 0)
    tint(card.faction, DIM)
    card.marks = label(card, "small")
    card.marks:SetPoint("TOPRIGHT", card, "TOPRIGHT", -14, -15)
    card.bar = statusBar(card, PANE_WIDTH - 28, 18, { 0.7, 0.55, 0.15 })
    card.bar:SetPoint("BOTTOM", card, "BOTTOM", 0, 14)
    out.factions[index] = card
  end

  y = 0
  out.sections = {}
  for index, key in ipairs(MARK_ORDER) do
    local section = { rows = {} }
    section.bar, y = headerAt(right, y, BG_NAMES[key] or key, "rewards by standing")
    for line, standing in ipairs(STANDING_ORDER) do
      local row = statRow(right, PANE_WIDTH, line, STANDING_NAMES[standing] or tostring(standing))
      row:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y - (line - 1) * STAT_ROW_HEIGHT)
      section.rows[standing] = row
    end
    y = y + #STANDING_ORDER * STAT_ROW_HEIGHT + SECTION_GAP
    out.sections[index] = section
  end

  out.refresh = function(state)
    local look = lookOf(state)
    local factions = BG_FACTIONS[state.side or ""] or {}
    local rewards = rewardsByStanding(state)
    for index, key in ipairs(MARK_ORDER) do
      local card = out.factions[index]
      local faction = factions[key]
      local name, standing, now, span
      if faction then name, standing, now, span = readRep(faction) end
      card.faction:SetText(name or "")
      card.marks:SetText("Marks of Honor  " .. withPicture(markPicture(key, 16), "|cffffd100" .. (state.marks[key] or 0) .. "|r"))
      card.bar:SetStatusBarColor(look.bar[1], look.bar[2], look.bar[3])
      if standing then
        card.bar:SetValue(span and span > 0 and math.max(0, math.min(1, now / span)) or 1)
        local text = STANDING_NAMES[standing] or ("Standing " .. standing)
        if span and span > 0 then text = text .. "  " .. number(now) .. " / " .. number(span) end
        card.bar.text:SetText(text)
      else
        card.bar:SetValue(0)
        card.bar.text:SetText("not met yet")
      end

      local section = out.sections[index]
      local counts = rewards[key] or {}
      for _, need in ipairs(STANDING_ORDER) do
        local amount = counts[need] or 0
        local text = amount .. (amount == 1 and " reward" or " rewards")
        if amount == 0 then
          text = "|cff808080-|r"
        elseif standing and standing >= need then
          text = text .. "  |cff40ff40open|r"
        elseif standing then
          text = text .. "  |cffff6060locked|r"
        end
        section.rows[need].value:SetText(text)
      end
    end
  end
  return out
end

-- Guide page --------------------------------------------------------------

local function paragraph(pane, y, text)
  local fs = label(pane, "small", text)
  fs:SetPoint("TOPLEFT", pane, "TOPLEFT", 8, -y)
  fs:SetWidth(PANE_WIDTH - 16)
  fs:SetJustifyH("LEFT")
  if fs.SetSpacing then fs:SetSpacing(3) end
  return fs
end

local function buildGuidePage(page)
  local left, right = panes(page, 0, true)

  local _, y = headerAt(left, 0, "What the Statuses Mean")
  for index, spec in ipairs({
    { "|cff40ff40Ready|r", "you can buy it now", 1, BAR_COLOURS.ready },
    { "|cff66c7ffQuest|r", "a quest reward", 1, BAR_COLOURS.quest },
    { "|cffff7358A percentage|r", "how much of the price you hold", 0.5, BAR_COLOURS.mid },
    { "|cffffd100Check|r", "affordable, required standing not known", 1, BAR_COLOURS.check },
    { "|cff4dc74dQuest done|r", "you already completed its quest", 1, BAR_COLOURS.ready },
    { "|cff808080Skipped|r", "you marked it not interested" },
    { "|cff808080Best|r", "nothing from PvP beats what you wear" },
  }) do
    local row = statRow(left, PANE_WIDTH, index, spec[1])
    row:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -y - (index - 1) * STAT_ROW_HEIGHT)
    row.value:SetText(spec[2])
    setBar(rowBar(row, 12, PANE_WIDTH - 24, 1, 3), spec[3], spec[4])
  end
  y = y + 7 * STAT_ROW_HEIGHT + SECTION_GAP

  _, y = headerAt(left, y, "The Tabs")
  for index, spec in ipairs({
    { "Overview", "your rank, honor, marks and next upgrades" },
    { "Paths", "a slot's, battleground's or rank's rewards as a tree" },
    { "All Gear", "every reward that beats what you wear" },
    { "Honor & Rank", "the ladder of ranks and each rank's rewards" },
    { "Reputation", "the four battleground factions" },
    { "Changelog", "what changed in each version" },
    { "Settings", "the minimap button and saving your data" },
  }) do
    local row = statRow(left, PANE_WIDTH, index, spec[1])
    row:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -y - (index - 1) * STAT_ROW_HEIGHT)
    row.value:SetText(spec[2])
  end
  y = y + 7 * STAT_ROW_HEIGHT + SECTION_GAP

  _, y = headerAt(left, y, "Picking a Reward")
  paragraph(left, y + 2, "On the Paths tab, pick a slot, a battleground or a rank to see the steps to each of its rewards; "
    .. "the white frame is the step to take now. The buttons under the title switch between the tree and a list. "
    .. "Right-click a reward you are not interested in, and click a vendor to pin it on the map. "
    .. "On the All Gear tab, click a reward to see its price and what you still need.")

  _, y = headerAt(right, 0, "Where Rewards Come From")
  for index, spec in ipairs({
    { "Honor vendors", "rare Premier pieces for honor and marks" },
    { "Epic pieces", "the rare piece, an Emboldened Seal and a rank" },
    { "Battleground vendors", "reputation standing and gold" },
    { "Battleground quests", "finish the quest" },
  }) do
    local row = statRow(right, PANE_WIDTH, index, spec[1])
    row:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y - (index - 1) * STAT_ROW_HEIGHT)
    row.value:SetText(spec[2])
  end
  y = y + 4 * STAT_ROW_HEIGHT + SECTION_GAP

  _, y = headerAt(right, y, "Commands")
  for index, spec in ipairs({
    { "/warkit", "this window" },
    { "/warkit summary", "a summary in chat" },
    { "/warkit minimap", "show or hide the minimap button" },
    { "/warkit dump", "save your data now" },
  }) do
    local row = statRow(right, PANE_WIDTH, index, spec[1])
    row:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y - (index - 1) * STAT_ROW_HEIGHT)
    row.value:SetText(spec[2])
  end
  y = y + 4 * STAT_ROW_HEIGHT + SECTION_GAP

  _, y = headerAt(right, y, "The Data")
  local data = WarkitData
  paragraph(right, y + 2, "Reward lists come from AllTheThings; item facts, gold prices and required standings from the game's own tables"
    .. (type(data) == "table" and data.build and (", build " .. tostring(data.build)) or "")
    .. ". Prices can change with a game update: the vendor is the final word.")

  return { refresh = function() end }
end

-- Changelog page ----------------------------------------------------------

-- The versions of WarkitChangelog (Changelog.lua, written from CHANGELOG.md),
-- newest first. Empty when the file is missing or not as expected.
local function changelog()
  local out = {}
  if type(WarkitChangelog) ~= "table" then return out end
  for _, entry in ipairs(WarkitChangelog) do
    if type(entry) == "table" and type(entry.version) == "string" and type(entry.groups) == "table" then
      out[#out + 1] = entry
    end
  end
  return out
end

-- The game reads "|" as the start of a color or link code.
local function plainText(text)
  return (tostring(text):gsub("|", "||"))
end

local function versionTitle(entry)
  if entry.version == "Unreleased" then return "Next Version", "not released yet" end
  return "Version " .. plainText(entry.version), type(entry.date) == "string" and plainText(entry.date) or nil
end

-- Fills a pane under depth `top` with the entries of the given versions in a
-- scrolling list: a header bar per version (when `titled`), a gold line per
-- group and one wrapped line per entry.
local function changeList(pane, top, name, versions, titled)
  local scroll = scrollPane(pane, name .. ui.suffix)
  scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -top)
  scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(PANE_WIDTH, 1)
  scroll:SetScrollChild(content)

  local textWidth = PANE_WIDTH - 12 - 16 - 12
  local y = 0
  for _, entry in ipairs(versions) do
    if titled then
      if y > 0 then y = y + SECTION_GAP end
      local title, note = versionTitle(entry)
      local bar = headerBar(content, PANE_WIDTH, title)
      bar:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
      if note then bar.note:SetText(note) end
      y = y + HEADER_HEIGHT + 2
    end
    local band = 0
    for _, group in ipairs(entry.groups) do
      if type(group) == "table" and type(group.items) == "table" then
        if type(group.title) == "string" then
          local heading = label(content, "gold", plainText(group.title))
          heading:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -y - 8)
          y = y + 30
        end
        for _, item in ipairs(group.items) do
          if type(item) == "string" then
            band = band + 1
            local row = CreateFrame("Frame", nil, content)
            local text = label(row, "mid", plainText(item))
            text:SetWidth(textWidth)
            text:SetJustifyH("LEFT")
            if text.SetSpacing then text:SetSpacing(3) end
            -- The height the wrapped text takes; a guess from its length
            -- when the client does not say.
            local measured, height = pcall(text.GetStringHeight, text)
            if not measured or type(height) ~= "number" or height < 10 then
              height = math.ceil(#item * 6.6 / textWidth) * 16
            end
            local rowHeight = math.max(STAT_ROW_HEIGHT, math.ceil(height) + 12)
            row:SetSize(PANE_WIDTH, rowHeight)
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
            if band % 2 == 1 then stripe(row) end
            local dot = label(row, "goldSmall", "\226\128\162")
            dot:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
            text:SetPoint("TOPLEFT", row, "TOPLEFT", 28, -6)
            y = y + rowHeight
          end
        end
      end
    end
  end
  content:SetHeight(math.max(1, y + 8))
  return scroll
end

local function buildChangelogPage(page)
  local left, right = panes(page, 0, true)
  local versions = changelog()

  local newest = versions[1]
  local title, note = "Latest Changes", nil
  if newest then title, note = versionTitle(newest) end
  local _, y = headerAt(left, 0, title, note)
  if newest then
    changeList(left, y, "WarkitChangesNew", { newest }, false)
  else
    paragraph(left, y + 2, "The list of changes is missing from this copy of Warkit.")
  end

  local earlier = {}
  for index = 2, #versions do earlier[#earlier + 1] = versions[index] end
  if #earlier > 0 then
    changeList(right, 0, "WarkitChangesEarlier", earlier, true)
  else
    local _, depth = headerAt(right, 0, "Earlier Versions")
    paragraph(right, depth + 2, "There are no earlier versions.")
  end

  return { refresh = function() end }
end

-- Settings page -----------------------------------------------------------

-- The game's check box, or a plain one. box:SetChecked(on) ticks it.
local function checkBox(parent, onClick)
  local made, check = pcall(CreateFrame, "CheckButton", nil, parent, "UICheckButtonTemplate")
  if not (made and type(check) == "table" and type(check.SetChecked) == "function") then
    check = CreateFrame("Button", nil, parent)
    box(check, 0, 0, 0, 0.6, EDGE)
    local tick = check:CreateTexture(nil, "ARTWORK")
    tick:SetPoint("TOPLEFT", check, "TOPLEFT", 5, -5)
    tick:SetPoint("BOTTOMRIGHT", check, "BOTTOMRIGHT", -5, 5)
    fill(tick, GOLD[1], GOLD[2], GOLD[3], 1)
    check.SetChecked = function(_, on)
      if on then tick:Show() else tick:Hide() end
    end
  end
  check:SetSize(26, 26)
  check:SetScript("OnClick", function(self)
    local ok, err = pcall(onClick, self)
    if not ok then say("that did not work - " .. tostring(err)) end
  end)
  return check
end

local SETTING_HEIGHT = 46

local function saveNow()
  local handler = type(SlashCmdList) == "table" and SlashCmdList.WARKIT or nil
  if type(handler) == "function" then handler("dump") end
end

local function buildSettingsPage(page)
  local out = {}
  local left, right = panes(page, 0, true)

  -- A row: what it is on the left, the thing to press on the right, and a
  -- line under it saying what it does.
  local function settingRow(pane, y, index, title, hint)
    local row = CreateFrame("Frame", nil, pane)
    row:SetSize(PANE_WIDTH, SETTING_HEIGHT)
    row:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -y - (index - 1) * SETTING_HEIGHT)
    if index % 2 == 1 then stripe(row) end
    row.title = label(row, "gold", title)
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -7)
    row.hint = label(row, "small", hint)
    row.hint:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
    tint(row.hint, DIM)
    return row
  end

  local _, y = headerAt(left, 0, "Settings")
  local row = settingRow(left, y, 1, "Minimap button", "Show the Warkit button on the minimap.")
  out.minimap = checkBox(row, function() Warkit_ToggleMinimapButton() end)
  out.minimap:SetPoint("RIGHT", row, "RIGHT", -12, 0)
  y = y + SETTING_HEIGHT + SECTION_GAP

  _, y = headerAt(left, y, "Actions")
  row = settingRow(left, y, 1, "Save data", "Write your PvP progress to the saved file now.")
  redButton(row, 110, "Save Now", saveNow):SetPoint("RIGHT", row, "RIGHT", -12, 0)
  row = settingRow(left, y, 2, "Window position", "Put this window back in the middle of the screen.")
  redButton(row, 110, "Reset", function()
    window:ClearAllPoints()
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end):SetPoint("RIGHT", row, "RIGHT", -12, 0)

  local data = WarkitData
  local version = api("C_AddOns", "GetAddOnMetadata", "Warkit", "Version") or api(nil, "GetAddOnMetadata", "Warkit", "Version")
  _, y = headerAt(right, 0, "About")
  for index, spec in ipairs({
    { "Version", version and tostring(version) or "?" },
    { "Reward data", "game build " .. (type(data) == "table" and data.build and tostring(data.build) or "?") },
    { "Open this window", "/warkit" },
  }) do
    local line = statRow(right, PANE_WIDTH, index, spec[1])
    line:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -y - (index - 1) * STAT_ROW_HEIGHT)
    line.value:SetText(spec[2])
  end
  y = y + 3 * STAT_ROW_HEIGHT + SECTION_GAP
  paragraph(right, y, "Warkit changes nothing in the game. It reads your character's data, shows it here and saves it to a file; "
    .. "it never buys, equips or moves anything.")

  out.refresh = function()
    pcall(out.minimap.SetChecked, out.minimap, not settings().minimapHidden)
  end
  return out
end

-- The frame ---------------------------------------------------------------

selectTab = function(key)
  if not pages[key] then key = "home" end
  currentTab = key
  for name, entry in pairs(pages) do
    if name == key then entry.frame:Show() else entry.frame:Hide() end
  end
  for name, tab in pairs(tabs) do pcall(tab.SetChecked, tab, name == key) end
  pcall(refresh)
end

refresh = function()
  if not window or not window:IsShown() then return end
  local ok, state = pcall(readState)
  if not ok or type(state) ~= "table" then return end
  local built, slots = pcall(buildSlots, state)
  if not built then slots = nil end
  local nextList = slots and buildNext(slots) or {}
  lastSlots = slots

  local summary = { ready = 0, quests = 0 }
  for _, entry in ipairs(nextList) do
    if entry.order == 1 then summary.ready = summary.ready + 1 end
    if entry.order == 2 then summary.quests = summary.quests + 1 end
  end
  summary.earned, summary.needed = rankPoints()

  local look = lookOf(state)
  local rank = tonumber(state.rank) or 0
  ui.title:SetText("Warkit " .. DASH .. " " .. (TAB_TITLES[currentTab] or ""))
  ui.tabName:SetText("Warkit " .. DASH .. " " .. (TAB_TITLES[currentTab] or ""))
  ui.sideIcon:SetTexture(look.icon)
  -- A character's name has two parts here: UnitName returns both.
  local name, surname = api(nil, "UnitName", "player")
  local className = api(nil, "UnitClass", "player")
  if type(name) ~= "string" then name = "" end
  if type(surname) == "string" and surname ~= "" then name = name .. " " .. surname end
  ui.who:SetText(name)
  local facts = {}
  if state.level then facts[#facts + 1] = "Level " .. state.level end
  if type(className) == "string" then facts[#facts + 1] = className end
  if look.name ~= "" then facts[#facts + 1] = look.name end
  ui.whoMore:SetText(table.concat(facts, DOT))
  if tabs.rank then pcall(tabs.rank.Icon.SetTexture, tabs.rank.Icon, state.side and look.icon or TAB_ICONS.rank) end

  -- The four Marks of Honor, each as its icon and how many are held.
  local marks = {}
  for _, key in ipairs(MARK_ORDER) do
    local image = markPicture(key)
    marks[#marks + 1] = (image ~= "" and image or key) .. " " .. tostring(state.marks[key] or 0)
  end
  local parts = {
    withPicture(honorPicture(), "|cffffd100Honor|r  ") .. number(state.honor or 0) .. (state.honorMax and state.honorMax > 0 and (" / " .. number(state.honorMax)) or ""),
    "|cffffd100Marks|r  " .. table.concat(marks, "   "),
    withPicture(rankPicture(rank), "|cffffd100Rank|r  ") .. (state.rank and (rank .. " " .. rankName(rank, state.side)) or "?"),
    "|cffffd100Ready to buy|r  " .. summary.ready,
    "|cffffd100From quests|r  " .. summary.quests,
  }
  ui.status:SetText(table.concat(parts, DOT))

  local page = pages[currentTab]
  if page then pcall(page.refresh, state, slots, nextList, summary) end
end

local pending = false
local function refreshSoon()
  if pending or not window or not window:IsShown() then return end
  pending = true
  local timer = _G.C_Timer
  if type(timer) == "table" and type(timer.After) == "function" then
    timer.After(0.5, function()
      pending = false
      pcall(refresh)
    end)
  else
    pending = false
    pcall(refresh)
  end
end

-- The game's metal window frame, or a plain edge. Returns the frame that
-- holds it, which sits above the window's contents.
local function metalFrame(frame)
  local holder = CreateFrame("Frame", nil, frame)
  holder:SetAllPoints(frame)
  holder:SetFrameLevel(frame:GetFrameLevel() + 30)
  local applied = false
  local util = _G.NineSliceUtil
  if type(util) == "table" and type(util.ApplyLayoutByName) == "function" then
    local made, nine = pcall(CreateFrame, "Frame", nil, holder, "NineSlicePanelTemplate")
    if made and type(nine) == "table" then
      nine:SetAllPoints(holder)
      applied = pcall(util.ApplyLayoutByName, nine, "ButtonFrameTemplateNoPortrait")
      if not applied then pcall(nine.Hide, nine) end
    end
  end
  if not applied then
    local strip = frame:CreateTexture(nil, "BORDER")
    strip:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    strip:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, -TITLE_HEIGHT)
    fill(strip, 0.16, 0.11, 0.06, 1)
    for index = 1, 4 do
      local edge = holder:CreateTexture(nil, "OVERLAY")
      fill(edge, EDGE[1], EDGE[2], EDGE[3], 1)
      if index == 1 then
        edge:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
        edge:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
        edge:SetHeight(2)
      elseif index == 2 then
        edge:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
        edge:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
        edge:SetHeight(2)
      elseif index == 3 then
        edge:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
        edge:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
        edge:SetWidth(2)
      else
        edge:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
        edge:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
        edge:SetWidth(2)
      end
    end
  end
  return holder
end

-- The game's Horde-versus-Alliance crown along the top edge: its two ends and
-- its middle at their own size, with the plain rail between them stretched.
-- False when the client does not have the piece.
local CROWN = "perks-theme-hordevsalliance-tp-topbig"
local CROWN_SCALE = 1
local function crownArt(frame)
  local holder = CreateFrame("Frame", nil, frame)
  holder:SetAllPoints(frame)
  holder:SetFrameLevel(505)
  local made = {}
  local function piece(from, to)
    local texture, width, height = atlasPiece(holder, CROWN, "ARTWORK", from, 1 - to)
    if not texture then return nil end
    made[#made + 1] = texture
    return texture, width * CROWN_SCALE, height * CROWN_SCALE
  end
  local left, leftWidth, height = piece(0, 0.3)
  local middle, middleWidth = piece(0.34, 0.66)
  local right, rightWidth = piece(0.74, 1)
  local blue = piece(0.31, 0.33)
  local red = piece(0.69, 0.71)
  if not (left and middle and right and blue and red) then
    for _, texture in ipairs(made) do texture:Hide() end
    holder:Hide()
    return false
  end
  -- A little under half of the piece stands above the window's edge.
  local rise = height * 50 / 108
  left:SetSize(leftWidth, height)
  left:SetPoint("TOPLEFT", frame, "TOPLEFT", -18, rise)
  right:SetSize(rightWidth, height)
  right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 18, rise)
  middle:SetSize(middleWidth, height)
  middle:SetPoint("TOP", frame, "TOP", 0, rise)
  -- The rails run a little way under the pieces they join, so no seam shows.
  for _, texture in ipairs({ left, middle, right }) do texture:SetDrawLayer("ARTWORK", 2) end
  blue:SetPoint("TOPLEFT", left, "TOPRIGHT", -4, 0)
  blue:SetPoint("BOTTOMRIGHT", middle, "BOTTOMLEFT", 14, 0)
  red:SetPoint("TOPLEFT", middle, "TOPRIGHT", -14, 0)
  red:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 4, 0)
  return true
end

-- The window's layer. The names over other characters' heads are drawn above
-- the game's dialog layer, so the window sits one layer higher to cover them.
-- That layer is also above the game's own prompts, so while one of those is up
-- (or the world map is open) the window steps down and the prompt shows over it.
local TOP_LAYER = "FULLSCREEN"
local LOW_LAYER = "HIGH"
local PROMPTS = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4", "PVPReadyDialog", "ReadyCheckFrame",
  "LFGInvitePopup", "LFGDungeonReadyDialog", "LFGDungeonReadyPopup", "LFDRoleCheckPopup", "RolePollPopup",
  "GameMenuFrame", "WorldMapFrame" }
local LAYER_CHECK = 0.2                    -- seconds between two looks at the prompts

local function promptShown()
  for _, name in ipairs(PROMPTS) do
    local frame = _G[name]
    if type(frame) == "table" and type(frame.IsShown) == "function" then
      local asked, shown = pcall(frame.IsShown, frame)
      if asked and shown then return true end
    end
  end
  return false
end

local layerNow
local function setLayer()
  local want = promptShown() and LOW_LAYER or TOP_LAYER
  if want ~= layerNow and pcall(window.SetFrameStrata, window, want) then layerNow = want end
end

-- Paths page ----------------------------------------------------------------
-- The gear slots, the battlegrounds and the ranks on the left, as rows or as a
-- grid of icons. On the right the chosen one as a tree: what is worn (or the
-- battleground, or the rank) on top, one column per reward under it, and under
-- each reward the steps that lead to it, top to bottom. A card and the line
-- into it are green when the step is done, orange when it is started, blue for
-- a quest and grey when it is still to do; the step to take now has a white
-- frame. All of it lives in one table: a file can only have 200 local names of
-- its own.
local paths = {}
do
  -- Sizes and colours, in one table to spare local names.
  local K = {
    LIST_WIDTH = 240, LIST_ROW = 28,
    GAP = 12, STEM = 12, THICK = 4,
    ROOT_HEIGHT = 48, REWARD_HEIGHT = 60, STEP_HEIGHT = 42,
    MIN_CARD = 180, MAX_CARD = 240,
    MARKS = { WSG = "Warsong", AB = "Arathi", AV = "Alterac", DI = "Darkspear" },
    BADGE = "UI-Character-Info-Honor-Icon-",
    SIDE = 14,                         -- room on the left for the line that joins two rows of columns
    TRUNK = { 0.55, 0.45, 0.25 },
    STATES = {
      done = { 0.3, 0.78, 0.3 }, part = { 0.95, 0.6, 0.1 }, open = { 0.3, 0.6, 1 }, todo = { 0.42, 0.42, 0.42 },
    },
    -- The drawings on the view buttons, as { x, y, wide, high } rectangles:
    -- rows with a dot, four squares, a small tree, and plain rows.
    SHAPES = {
      list = { { 6, 4, 2, 2 }, { 10, 4, 10, 2 }, { 6, 9, 2, 2 }, { 10, 9, 10, 2 }, { 6, 14, 2, 2 }, { 10, 14, 10, 2 } },
      grid = { { 7, 4, 5, 5 }, { 14, 4, 5, 5 }, { 7, 11, 5, 5 }, { 14, 11, 5, 5 } },
      tree = { { 10, 3, 6, 4 }, { 12, 7, 2, 2 }, { 6, 9, 14, 2 }, { 6, 11, 2, 2 }, { 18, 11, 2, 2 }, { 4, 13, 6, 4 }, { 16, 13, 6, 4 } },
      rows = { { 5, 4, 16, 3 }, { 5, 9, 16, 3 }, { 5, 14, 16, 3 } },
    },
    VIEW_HEIGHT = 24,                  -- the strip with the two view buttons above the list
    PER_LINE = 5, CELL = 42, CELL_GAP = 5, CELL_HIGH = 58,
    TICK_ART = "Interface\\RaidFrame\\ReadyCheck-Ready",
    TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t ",
    WORLDS = { 947, 1414, 1415 },      -- the world map and its two continents
    ZOOM_MIN = 0.5, ZOOM_WIDTH = 100, STORY_HEIGHT = 22,
    NEXT = { 1, 1, 1 },
    BAG_ICON = "Interface\\Icons\\INV_Misc_Bag_10",
    COIN_ICON = "Interface\\Icons\\INV_Misc_Coin_01",
  }

  -- "THE_BARRENS" -> "The Barrens".
  local function placeName(token)
    if type(token) ~= "string" or token == "" then return nil end
    local text = string.gsub(string.lower(token), "_", " ")
    return (string.gsub(text, "(%a)(%a*)", function(first, rest) return string.upper(first) .. rest end))
  end

  local function sub(kind, detail, colour)
    return "|cff" .. (colour or "ffd100") .. kind .. "|r" .. (detail and detail ~= "" and ("  |cffa89c88" .. detail .. "|r") or "")
  end

  -- How far a count is: done, started or still to do.
  local function reached(have, want)
    if have >= want then return "done" end
    return have > 0 and "part" or "todo"
  end

  -- How much of a count is held, 0..1, for a card's progress bar.
  local function share(have, want)
    if not want or want <= 0 then return 1 end
    return math.max(0, math.min(1, (have or 0) / want))
  end

  -- The colour of a progress bar by how full it is: red, orange, yellow, and
  -- green when it is full.
  local function shade(part)
    if part >= 1 then return BAR_COLOURS.ready end
    return part < 0.34 and BAR_COLOURS.low or part < 0.67 and BAR_COLOURS.mid or BAR_COLOURS.high
  end

  -- How far the character is towards a rank, 0..1: by Rank Points when the
  -- game gives them (state.rankPoints), else by the number of the rank.
  local function rankShare(rank, state)
    local have = tonumber(state.rank)
    if have and have >= rank then return 1 end
    if state.rankPoints and RANK_TOTALS[rank] then return share(state.rankPoints, RANK_TOTALS[rank]) end
    return have and share(have, rank) or 0
  end

  -- The steps that lead to a reward, in the order to take them: a list of
  --   { title, sub, state, share, icon, atlas, itemID, tab, tip, tipMore }
  -- state is done, part (started), open (a quest, or not known) or todo. share
  -- (0..1) fills the card's progress bar; a card without it has no bar. tab
  -- is the tab a click opens; tip and tipMore say the step in full on hover.
  -- skipRank leaves out the rank step, for a tree that has the rank on top.
  -- A battleground vendor's step also has pin, the spot a click shows on the map.
  local function stepsOf(item, data, state, skipRank)
    local steps = {}
    local function add(step) steps[#steps + 1] = step end

    if item.rank and item.rank > 0 and not skipRank then
      local have = tonumber(state.rank)
      add({
        title = rankName(item.rank, state.side), sub = sub("Rank " .. item.rank, have and ("you: " .. have) or "yours is not known"),
        state = have and reached(have, item.rank) or "todo", share = rankShare(item.rank, state),
        atlas = "UI-Character-Info-Honor-Icon-" .. item.rank, icon = TAB_ICONS.rank, tab = "rank",
        tip = "PvP rank " .. item.rank .. ": " .. rankName(item.rank, state.side),
        tipMore = (have and ("You are rank " .. have .. ". ") or "") .. "Click for the Honor & Rank tab.",
      })
    end

    local quest, questID
    if item.src == "quest" then quest, questID = questOf(item, data, state) end
    local faction, standing = item.faction, item.standing
    if quest and not standing then faction, standing = quest.faction, quest.standing end
    if faction and standing then
      local have = standingWith(state, faction)
      local name = readRep(faction)
      local wanted = STANDING_NAMES[standing] or ("Standing " .. standing)
      local mine = have and (STANDING_NAMES[have] or tostring(have)) or nil
      name = type(name) == "string" and name or "Battleground faction"
      add({
        title = name, sub = sub(wanted, mine and ("you: " .. mine) or "yours is not known"),
        state = have and (have >= standing and "done" or "todo") or "open",
        -- Neutral is the start: each standing above it is a step of the way.
        share = have and share(have - 4, standing - 4) or nil,
        icon = TAB_ICONS.rep, tab = "rep",
        tip = wanted .. " with " .. name,
        tipMore = (mine and ("You are " .. mine .. ". ") or "") .. "Click for the Reputation tab.",
      })
    elseif item.src == "rep" then
      add({
        title = "Standing not known", sub = sub("Reputation", "see the vendor"), state = "open", icon = TAB_ICONS.rep, tab = "rep",
        tip = "Standing not known", tipMore = "The reward data does not say which standing this needs. The vendor shows it.",
      })
    end

    -- The price, counted the way the other tabs count it.
    local total = { honor = 0, gold = 0, marks = {} }
    if item.src == "upgrade" then
      local rare = item.from and data.items[item.from] or nil
      local seal = item.seal and data.items[item.seal] or nil
      local haveRare = not item.from or owned(item.from)
      if item.from then
        if not haveRare then addCost(total, rare) end
        add({
          title = rare and nameOf(rare) or "The rare piece", itemID = item.from, icon = itemIcon(item.from),
          sub = sub("Rare piece", haveRare and "you have it" or "price counted below"),
          state = haveRare and "done" or "todo", share = haveRare and 1 or 0,
        })
      end
      addCost(total, seal)
      if item.seal then
        local haveSeal = owned(item.seal)
        add({
          title = seal and nameOf(seal) or "Emboldened Seal", itemID = item.seal, icon = itemIcon(item.seal),
          sub = sub("Seal", haveSeal and "you have it" or "price counted below"),
          state = haveSeal and "done" or "todo", share = haveSeal and 1 or 0,
        })
      end
    else
      addCost(total, item)
    end

    if total.honor > 0 then
      local have = tonumber(state.honor) or 0
      add({
        title = number(have) .. " / " .. number(total.honor) .. " Honor",
        sub = have >= total.honor and sub("Enough", nil, "4dc74d") or sub("To go", number(total.honor - have)),
        state = reached(have, total.honor), share = share(have, total.honor), icon = currencyIcon(HONOR_CURRENCY_ID) or TAB_ICONS.rank,
        tip = number(total.honor) .. " Honor",
        tipMore = "You have " .. number(have) .. (have < total.honor and (", " .. number(total.honor - have) .. " to go.") or "."),
      })
    end
    for _, key in ipairs(MARK_ORDER) do
      local want = total.marks[key]
      if want and want > 0 then
        local have = state.marks[key] or 0
        local id = type(data.marks) == "table" and data.marks[key] or nil
        add({
          title = have .. " / " .. want .. " " .. (K.MARKS[key] or key) .. " Marks",
          sub = have >= want and sub("Enough", nil, "4dc74d") or sub("To go", tostring(want - have)),
          state = reached(have, want), share = share(have, want), icon = id and itemIcon(id) or QUESTION_ICON, itemID = id,
        })
      end
    end
    if total.gold > 0 then
      local have = tonumber(state.gold) or 0
      add({
        title = goldText(total.gold), sub = sub("You have", goldText(have)), state = reached(have, total.gold),
        share = share(have, total.gold), icon = K.COIN_ICON,
        tip = goldText(total.gold), tipMore = "You have " .. goldText(have) .. ".",
      })
    end

    -- Where it is handed over. Done when every step before it is.
    local ready = true
    for _, step in ipairs(steps) do
      if step.state ~= "done" then ready = false end
    end
    local where = item.bg and BG_NAMES[item.bg] or nil
    if item.src == "quest" then
      -- The game tells whether the quest is completed or in the quest log.
      local at = questState(questID)
      add({
        title = quest and quest.name or ("Quest " .. tostring(questID)),
        sub = sub(at == "done" and "Completed" or at == "log" and "In your quest log" or "Quest", where,
          at == "done" and "4dc74d" or at == "log" and "f29919" or nil),
        state = at == "done" and "done" or at == "log" and "part" or "open", share = at == "done" and 1 or 0,
        atlas = at == "done" and "QuestTurnin" or "QuestNormal", icon = TAB_ICONS.guide,
        tip = quest and quest.name or "Quest",
        tipMore = "The reward of a quest" .. (where and (" in " .. where) or "") .. ". "
          .. (at == "done" and "You already completed it: a quest gives its reward only once."
            or at == "log" and "It is in your quest log." or "You have not done it yet."),
      })
    elseif item.src == "rep" then
      local vendor = item.npc and type(data.vendors) == "table" and data.vendors[item.npc] or nil
      local place = vendor and placeName(vendor.map) or where
      local spot
      if vendor and place and tonumber(vendor.x) and tonumber(vendor.y) then
        spot = { who = vendor.name, place = place, x = tonumber(vendor.x), y = tonumber(vendor.y) }
        place = place .. " " .. vendor.x .. ", " .. vendor.y
      end
      add({
        title = vendor and vendor.name or "Battleground vendor", sub = sub("Buy", place),
        state = ready and "done" or "todo", icon = K.BAG_ICON, pin = spot,
        tip = vendor and vendor.name or "Battleground vendor",
        tipMore = (place and ("Sells it at " .. place .. ". ") or "") .. (ready and "You can buy it now." or "Buy it when the steps above are done.")
          .. (spot and " Click: close this window and show it on the map." or ""),
      })
    else
      add({
        title = "Honor vendor", sub = sub("Buy", item.src == "upgrade" and "rare piece + seal" or (ready and "you can buy it now" or nil)),
        state = ready and "done" or "todo", icon = K.BAG_ICON,
        tip = "Honor vendor",
        tipMore = (item.src == "upgrade" and "Trades the rare piece and the seal for it. " or "")
          .. (ready and "You can buy it now." or "Buy it when the steps above are done."),
      })
    end
    return steps
  end

  -- The state of a reward as a whole, from its status on the other tabs.
  local function rewardState(entry)
    local a = entry.a
    if a.skipped then return "todo" end
    if a.questDone then return "done" end
    if a.ready then return entry.item.src == "quest" and "open" or "done" end
    if not a.need and a.unknown then return "open" end
    return (tonumber(a.progress) or 0) > 0 and "part" or "todo"
  end

  -- The gear of a battleground this character can use: what its vendor sells
  -- and what its quests give, in the order of the slots, as a list of
  -- { id, item, a, slot, worn }. A vendor sells the same piece for several level
  -- ranges: only the best one the character can use is listed. Ammunition and
  -- quivers are left out: only what goes in a gear slot, and tabards.
  function paths.gearOf(key, state)
    local list = {}
    local data = WarkitData
    if type(data) ~= "table" or type(data.items) ~= "table" then return list end
    local worn = {}
    for _, piece in pairs(state.equipped) do
      if piece.id then worn[piece.id] = true end
    end
    local best = {}
    for id, item in pairs(data.items) do
      if type(item) == "table" and item.bg == key and (item.src == "rep" or item.src == "quest") and item.ilvl
        and (SLOT_BY_INV[item.inv or 0] or item.inv == 19) then
        local ok, show = pcall(usable, item, id, state)
        if ok and show then
          local name = tostring(item.name) .. ":" .. tostring(item.inv)
          local other = best[name]
          local level = other and data.items[other].ilvl or nil
          if not other or item.ilvl > level or (item.ilvl == level and id < other) then best[name] = id end
        end
      end
    end
    for _, id in pairs(best) do
      local item = data.items[id]
      local assessed, a = pcall(assess, item, data, state)
      if not assessed or type(a) ~= "table" then a = { cost = "?", unknown = false, ready = false, progress = 0 } end
      a.skipped = skipped(id)
      list[#list + 1] = { id = id, item = item, a = a, slot = SLOT_BY_INV[item.inv], worn = worn[id] == true }
    end
    table.sort(list, function(x, y)
      local first, second = x.slot and x.slot.index or 99, y.slot and y.slot.index or 99
      if first ~= second then return first < second end
      if x.item.ilvl ~= y.item.ilvl then return x.item.ilvl > y.item.ilvl end
      return x.id < y.id
    end)
    return list
  end

  -- The character's reputation with a battleground's faction: its name, the
  -- standing, the points in that standing as text, and how far it is from
  -- Neutral to Exalted, 0..1. Nothing when the faction is not known.
  function paths.repOf(key, state)
    local faction = (BG_FACTIONS[state.side or ""] or {})[key]
    if not faction then return nil end
    local name, standing, now, span = readRep(faction)
    standing = tonumber(standing)
    if not standing then return name end
    local inside = tonumber(span) and span > 0 and math.max(0, math.min(1, (tonumber(now) or 0) / span)) or 0
    local part = standing >= 8 and 1 or math.max(0, math.min(1, (standing - 4 + inside) / 4))
    local points = tonumber(span) and span > 0 and standing < 8 and (number(now) .. " / " .. number(span)) or nil
    return name, standing, points, part
  end

  -- The game's own map of a place, by its name ("The Barrens"); nil when the
  -- game has no map of that name. The names are read once, from the world map
  -- down.
  function paths.mapOf(name)
    if type(name) ~= "string" then return nil end
    if not paths.maps then
      paths.maps = {}
      for _, top in ipairs(K.WORLDS) do
        local below = api("C_Map", "GetMapChildrenInfo", top, nil, true)
        for _, info in ipairs(type(below) == "table" and below or {}) do
          if type(info) == "table" and info.name and info.mapID and not paths.maps[info.name] then
            paths.maps[info.name] = info.mapID
          end
        end
      end
    end
    return paths.maps[name]
  end

  -- Opens the world map at a place and puts the game's own pin on a spot of it.
  -- spot is { who, place, x, y }. The window is closed, so the map is not
  -- under it. Says the spot in chat when the game has no map of the place, or
  -- cannot take a pin there.
  function paths.pin(spot)
    local id = paths.mapOf(spot.place)
    local pinned = false
    if id then
      if window then pcall(window.Hide, window) end
      api(nil, "OpenWorldMap", id)
      if api("C_Map", "CanSetUserWaypointOnMap", id) then
        local point = api("UiMapPoint", "CreateFromCoordinates", id, spot.x / 100, spot.y / 100)
        if point then
          api("C_Map", "SetUserWaypoint", point)
          api("C_SuperTrack", "SetSuperTrackedUserWaypoint", true)
          pinned = true
        end
      end
    end
    if not pinned then
      say(tostring(spot.who) .. " is in " .. tostring(spot.place) .. " at " .. tostring(spot.x) .. ", " .. tostring(spot.y) .. ".")
    end
  end

  -- The rewards marked "not interested", by item: a table in the saved settings.
  function paths.skips()
    local set = settings()
    if type(set.skipped) ~= "table" then set.skipped = {} end
    return set.skipped
  end

  function paths.build(page)
    local out = {}
    -- What is shown on the right is kept in the table, so it outlives a resize
    -- of the window: paths.rank is the rank clicked, else paths.ground the
    -- battleground clicked, else paths.chosen the place in SLOTS of the slot
    -- clicked; with none of them it follows the next upgrade.

    -- The list ------------------------------------------------------------
    -- Three sections: the gear slots, the battlegrounds and the ranks. A click
    -- on a section's title folds it. Every entry exists twice: as a row with a
    -- label, and as a cell of the icon grid; the view chosen is shown.
    local listScroll = scrollPane(page, "WarkitPathList" .. ui.suffix)
    listScroll:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -K.VIEW_HEIGHT)
    listScroll:SetSize(K.LIST_WIDTH, BODY_HEIGHT - K.VIEW_HEIGHT)
    local list = CreateFrame("Frame", nil, listScroll)
    listScroll:SetScrollChild(list)
    local sections = {}

    local function folds()
      local set = settings()
      if type(set.pathsFolded) ~= "table" then set.pathsFolded = {} end
      return set.pathsFolded
    end

    -- Places the titles and the entries: rows under each other, or cells five
    -- to a line; nothing of a folded section.
    local function arrange()
      local icons = settings().pathsIcons == true
      local folded = folds()
      local depth = 0
      for _, section in ipairs(sections) do
        local open = not folded[section.key]
        section.head:ClearAllPoints()
        section.head:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -depth)
        section.head.note:SetText(open and "-" or "+")
        depth = depth + HEADER_HEIGHT + 2
        for index, entry in ipairs(section.items) do
          entry.row:Hide()
          entry.cell:Hide()
          if open and icons then
            local across = (index - 1) % K.PER_LINE
            local down = math.floor((index - 1) / K.PER_LINE)
            entry.cell:ClearAllPoints()
            entry.cell:SetPoint("TOPLEFT", list, "TOPLEFT", 3 + across * (K.CELL + K.CELL_GAP), -depth - 4 - down * (K.CELL_HIGH + 6))
            entry.cell:Show()
          elseif open then
            entry.row:ClearAllPoints()
            entry.row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -depth - (index - 1) * K.LIST_ROW)
            entry.row:Show()
          end
        end
        if open and icons then
          depth = depth + 4 + math.ceil(#section.items / K.PER_LINE) * (K.CELL_HIGH + 6)
        elseif open then
          depth = depth + #section.items * K.LIST_ROW
        end
        depth = depth + SECTION_GAP
      end
      list:SetSize(K.LIST_WIDTH, math.max(1, depth))
    end

    local function addSection(key, text)
      local head = headerBar(list, K.LIST_WIDTH, text)
      local hit = CreateFrame("Button", nil, head)
      hit:SetAllPoints(head)
      hit.tip, hit.tipMore = text, "Click to fold or unfold this part of the list."
      hit:SetScript("OnEnter", showTip)
      hit:SetScript("OnLeave", hideTip)
      hit:SetScript("OnClick", function()
        local folded = folds()
        folded[key] = not folded[key] or nil
        arrange()
      end)
      local section = { key = key, head = head, items = {} }
      sections[#sections + 1] = section
      return section
    end

    -- An entry of a section: its row and its cell. caption is the short text
    -- under the cell's icon; badge is true for a rank's badge, which is a
    -- little taller than wide.
    local function addEntry(section, text, caption, badge, onClick)
      local index = #section.items + 1
      local row = listRow(list, K.LIST_WIDTH, index, K.LIST_ROW)
      row.label:SetText(text)
      row:SetScript("OnClick", onClick)
      if badge then row.icon:SetSize(18, 21) end
      if section.key ~= "slots" then
        fontSize(row.label, 13)
        fontSize(row.value, 12)
      end

      local cell = CreateFrame("Button", nil, list)
      cell:SetSize(K.CELL, K.CELL_HIGH)
      cell.pick = cell:CreateTexture(nil, "BACKGROUND")
      cell.pick:SetPoint("TOPLEFT", cell, "TOPLEFT", -2, 2)
      cell.pick:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", 2, -2)
      fill(cell.pick, 1, 0.82, 0, 0.3)
      cell.pick:Hide()
      local glow = cell:CreateTexture(nil, "HIGHLIGHT")
      glow:SetAllPoints(cell)
      fill(glow, 1, 0.82, 0, 0.12)
      cell.icon = cell:CreateTexture(nil, "ARTWORK")
      cell.icon:SetSize(badge and 31 or 36, 36)
      cell.icon:SetPoint("TOP", cell, "TOP", 0, -2)
      cell.tick = cell:CreateTexture(nil, "OVERLAY")
      cell.tick:SetSize(16, 16)
      cell.tick:SetPoint("TOPRIGHT", cell, "TOPRIGHT", 2, 2)
      cell.tick:SetTexture(K.TICK_ART)
      cell.tick:Hide()
      cell.bar = rowBar(cell, 3, K.CELL - 6, 13, 3)
      cell.caption = label(cell, "tiny", caption)
      fontSize(cell.caption, 10)
      cell.caption:SetPoint("BOTTOM", cell, "BOTTOM", 0, 1)
      oneLine(cell.caption, K.CELL + K.CELL_GAP)
      cell.tip = text
      cell:SetScript("OnEnter", showTip)
      cell:SetScript("OnLeave", hideTip)
      cell:SetScript("OnClick", onClick)

      local entry = { row = row, cell = cell }
      section.items[index] = entry
      return entry
    end

    -- Fills an entry, row and cell alike. spec: icon or atlas, label, value,
    -- note (said on hover over the cell), share and colour of the bar, picked,
    -- done (a tick) and gold (the label's colour: true, false or nil to keep).
    local function showEntry(entry, spec)
      local row, cell = entry.row, entry.cell
      for _, icon in ipairs({ row.icon, cell.icon }) do
        if not (spec.atlas and setAtlas(icon, spec.atlas)) then
          icon:SetTexture(spec.icon or QUESTION_ICON)
          pcall(icon.SetTexCoord, icon, 0, 1, 0, 1)
        end
      end
      if spec.label then
        row.label:SetText(spec.label)
        cell.tip = spec.label
      end
      if spec.gold == true then tint(row.label, GOLD) elseif spec.gold == false then row.label:SetTextColor(0.95, 0.93, 0.9) end
      row.value:SetText((spec.done and K.TICK or "") .. (spec.value or ""))
      cell.tipMore = spec.note or spec.value
      setBar(row.bar, spec.share, spec.colour)
      setBar(cell.bar, spec.share, spec.colour)
      if spec.picked then
        row.pick:Show()
        cell.pick:Show()
      else
        row.pick:Hide()
        cell.pick:Hide()
      end
      if spec.done then cell.tick:Show() else cell.tick:Hide() end
    end

    local slotEntries, groundEntries, rankEntries = {}, {}, {}
    local section = addSection("slots", "Gear Slots")
    for index, slot in ipairs(SLOTS) do
      slotEntries[index] = addEntry(section, slot.label, slot.label, false, function()
        paths.chosen, paths.rank, paths.ground = index, nil, nil
        pcall(refresh)
      end)
    end
    section = addSection("grounds", "Battlegrounds")
    for _, key in ipairs(MARK_ORDER) do
      groundEntries[key] = addEntry(section, BG_NAMES[key] or key, key, false, function()
        paths.ground, paths.rank = key, nil
        pcall(refresh)
      end)
    end
    section = addSection("ranks", "Ranks & Rewards")
    for rank = 1, MAX_RANK do
      rankEntries[rank] = addEntry(section, tostring(rank), tostring(rank), true, function()
        paths.rank, paths.ground = rank, nil
        pcall(refresh)
      end)
    end

    -- A small button with a drawing on it, for picking a view. shapes is one
    -- of K.SHAPES. viewLit colours it: gold for the view in use, else grey.
    local function viewButton(parent, x, y, shapes, tip, more, onClick)
      local button = CreateFrame("Button", nil, parent)
      button:SetSize(26, 20)
      button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
      local _, edges = box(button, 0.12, 0.09, 0.06, 0.9, EDGE)
      button.edges = edges
      local glow = button:CreateTexture(nil, "HIGHLIGHT")
      glow:SetAllPoints(button)
      fill(glow, 1, 0.82, 0, 0.1)
      button.marks = {}
      for _, shape in ipairs(shapes) do
        local texture = button:CreateTexture(nil, "ARTWORK")
        texture:SetSize(shape[3], shape[4])
        texture:SetPoint("TOPLEFT", button, "TOPLEFT", shape[1], -shape[2])
        button.marks[#button.marks + 1] = texture
      end
      button.tip, button.tipMore = tip, more
      button:SetScript("OnEnter", showTip)
      button:SetScript("OnLeave", hideTip)
      button:SetScript("OnClick", onClick)
      return button
    end
    local function viewLit(button, on)
      for _, mark in ipairs(button.marks) do
        if on then fill(mark, 1, 0.82, 0, 1) else fill(mark, 0.6, 0.56, 0.5, 1) end
      end
      for _, edge in ipairs(button.edges) do
        if on then fill(edge, 1, 0.82, 0, 0.9) else fill(edge, EDGE[1], EDGE[2], EDGE[3], EDGE[4] or 1) end
      end
    end

    -- The two views of the list, above it: rows with labels, or the icon grid.
    local listButton, gridButton
    local function markViews()
      local icons = settings().pathsIcons == true
      viewLit(listButton, not icons)
      viewLit(gridButton, icons)
    end
    listButton = viewButton(page, 0, 0, K.SHAPES.list, "List view", "Rows with names and statuses.", function()
      settings().pathsIcons = nil
      markViews()
      arrange()
    end)
    gridButton = viewButton(page, 30, 0, K.SHAPES.grid, "Icon view", "A grid of icons; hover one for its name.", function()
      settings().pathsIcons = true
      markViews()
      arrange()
    end)
    markViews()
    arrange()

    local divider = page:CreateTexture(nil, "ARTWORK")
    divider:SetWidth(1)
    divider:SetPoint("TOP", page, "TOPLEFT", K.LIST_WIDTH + 22, 0)
    divider:SetPoint("BOTTOM", page, "BOTTOMLEFT", K.LIST_WIDTH + 22, 0)
    fill(divider, LINE[1], LINE[2], LINE[3], 0.8)

    -- The tree -------------------------------------------------------------
    local width = BODY_WIDTH - K.LIST_WIDTH - 34 - 22
    local right = CreateFrame("Frame", nil, page)
    right:SetSize(width, BODY_HEIGHT)
    right:SetPoint("TOPLEFT", page, "TOPLEFT", K.LIST_WIDTH + 34, 0)
    local title = headerBar(right, width, "Paths")
    title:SetPoint("TOPLEFT", right, "TOPLEFT", 0, 0)
    local legend = "|cffffffffnext|r" .. DOT .. "|cff4dc74ddone|r" .. DOT .. "|cfff29919started|r" .. DOT
      .. "|cff4d99ffquest|r" .. DOT .. "|cff9a9a9ato do|r"

    -- Under the title: the two views of the rewards (a tree with the steps to
    -- each, or a plain list), a sentence about what is shown, and the zoom.
    local story = label(right, "dim")
    story:SetPoint("TOPLEFT", right, "TOPLEFT", 66, -HEADER_HEIGHT - 6)
    story:SetJustifyH("LEFT")
    oneLine(story, math.max(50, width - K.ZOOM_WIDTH - 176))

    local scroll = scrollPane(right, "WarkitPathScroll" .. ui.suffix)
    scroll:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -HEADER_HEIGHT - K.STORY_HEIGHT - 8)
    scroll:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, 0)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content)
    -- The tree is drawn on a canvas inside the scrolled frame. Zooming scales
    -- the canvas, and the tree is laid out in the wider room that leaves.
    local canvas = CreateFrame("Frame", nil, content)
    canvas:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    canvas:SetSize(width, 1)
    local zoom = tonumber(settings().pathsZoom) or 1
    zoom = math.max(K.ZOOM_MIN, math.min(1, zoom))
    canvas:SetScale(zoom)
    local remark = label(canvas, "dim")
    remark:SetJustifyH("LEFT")
    -- The list is on a sheet of its own in the same scrolled frame.
    local sheet = CreateFrame("Frame", nil, content)
    sheet:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    sheet:SetSize(width, 1)
    sheet:Hide()
    local sheetNote = label(sheet, "dim")
    sheetNote:SetJustifyH("LEFT")
    sheetNote:SetWidth(math.max(50, width - 16))

    local zoomText = label(right, "tiny", math.floor(zoom * 100 + 0.5) .. "%")
    zoomText:SetPoint("TOPRIGHT", right, "TOPRIGHT", -4, -HEADER_HEIGHT - 7)
    local zoomParts = { zoomText }       -- shown with the tree only
    local madeSlider, slider = pcall(CreateFrame, "Slider", nil, right)
    if madeSlider and type(slider) == "table" then
      pcall(function()
        slider:SetOrientation("HORIZONTAL")
        slider:SetSize(K.ZOOM_WIDTH, 14)
        slider:SetPoint("TOPRIGHT", right, "TOPRIGHT", -40, -HEADER_HEIGHT - 5)
        local track = slider:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("LEFT", slider, "LEFT", 0, 0)
        track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
        track:SetHeight(4)
        fill(track, 0, 0, 0, 0.7)
        local thumb = slider:CreateTexture(nil, "OVERLAY")
        thumb:SetSize(8, 14)
        fill(thumb, 1, 0.82, 0, 1)
        slider:SetThumbTexture(thumb)
        slider:SetMinMaxValues(K.ZOOM_MIN, 1)
        slider:SetValueStep(0.05)
        if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
        slider:SetValue(zoom)
        local caption = label(right, "tiny", "Zoom")
        caption:SetPoint("RIGHT", slider, "LEFT", -8, 0)
        zoomParts[#zoomParts + 1] = slider
        zoomParts[#zoomParts + 1] = caption
        slider.tip, slider.tipMore = "Zoom", "Drag to make the tree smaller, so more of it fits."
        slider:SetScript("OnEnter", showTip)
        slider:SetScript("OnLeave", hideTip)
        slider:SetScript("OnValueChanged", function(_, value)
          value = math.floor((tonumber(value) or 1) * 20 + 0.5) / 20
          value = math.max(K.ZOOM_MIN, math.min(1, value))
          if value == zoom then return end
          zoom = value
          settings().pathsZoom = value < 1 and value or nil
          canvas:SetScale(zoom)
          zoomText:SetText(math.floor(zoom * 100 + 0.5) .. "%")
          pcall(refresh)
        end)
      end)
    end

    local treeButton, rowsButton
    local function markModes()
      local listed = settings().pathsRows == true
      viewLit(treeButton, not listed)
      viewLit(rowsButton, listed)
      for _, part in ipairs(zoomParts) do
        if listed then part:Hide() else part:Show() end
      end
    end
    treeButton = viewButton(right, 0, HEADER_HEIGHT + 3, K.SHAPES.tree, "Tree view", "Every reward with the steps to it.", function()
      settings().pathsRows = nil
      markModes()
      pcall(scroll.SetVerticalScroll, scroll, 0)
      pcall(refresh)
    end)
    rowsButton = viewButton(right, 30, HEADER_HEIGHT + 3, K.SHAPES.rows, "List view", "One row per reward, with its next step.", function()
      settings().pathsRows = true
      markModes()
      pcall(scroll.SetVerticalScroll, scroll, 0)
      pcall(refresh)
    end)
    markModes()

    -- A click on a card of the tree or a row of the list.
    local function press(self, button)
      if button == "RightButton" then
        -- Not interested in this reward, or interested again.
        if self.skip and self.pickID then
          local skips = paths.skips()
          skips[self.pickID] = not skips[self.pickID] or nil
          hideTip()
          pcall(refresh)
        end
      elseif self.pin then
        pcall(paths.pin, self.pin)
      elseif self.pickID and findEntry(self.pickID) then
        selectedID = self.pickID
        selectTab("all")
      elseif self.tab then
        selectTab(self.tab)
      end
    end

    local lines, cards, rows = {}, {}, {}
    local usedLines, usedCards = 0, 0
    -- The list names each reward's next step when the pane is wide enough.
    local stepWide = width >= 640 and math.min(400, math.floor(width * 0.36)) or 0

    -- A row of the list: icon, name, the next step, the lead (item level or
    -- slot) and the status, with the thin bar under them.
    local function rowAt(index)
      local row = rows[index]
      if row then return row end
      row = listRow(sheet, width, index)
      row:SetPoint("TOPLEFT", sheet, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
      oneLine(row.value, 84)
      row.lead = label(row, "dim")
      row.lead:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
      row.lead:SetJustifyH("RIGHT")
      oneLine(row.lead, 120)
      row.step = label(row, "dim")
      row.step:SetPoint("RIGHT", row.lead, "LEFT", -12, 0)
      row.step:SetJustifyH("LEFT")
      oneLine(row.step, math.max(1, stepWide))
      if stepWide == 0 then row.step:Hide() end
      row.label:ClearAllPoints()
      row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
      row.label:SetPoint("RIGHT", stepWide > 0 and row.step or row.lead, "LEFT", -8, 0)
      pcall(row.RegisterForClicks, row, "LeftButtonUp", "RightButtonUp")
      row:SetScript("OnClick", press)
      rows[index] = row
      return row
    end

    -- Fills a row from a card's spec. A reward's card has lead and status; the
    -- card on top of a tree has neither, and its lower line goes after its name.
    local function showRow(index, spec, stepText)
      local row = rowAt(index)
      row.icon:SetSize(spec.atlas and (ROW_HEIGHT - 9) or (ROW_HEIGHT - 6), ROW_HEIGHT - 6)
      if not (spec.atlas and setAtlas(row.icon, spec.atlas)) then
        row.icon:SetTexture(spec.icon or QUESTION_ICON)
        pcall(row.icon.SetTexCoord, row.icon, 0, 1, 0, 1)
      end
      row.label:SetText(tostring(spec.title or "") .. (not spec.status and spec.sub and ("    " .. spec.sub) or ""))
      row.lead:SetText(spec.lead or "")
      row.value:SetText(spec.status or "")
      row.step:SetText(stepText or "")
      setBar(row.bar, spec.share, spec.share and (spec.shade or shade(spec.share)) or nil)
      pcall(row.SetAlpha, row, spec.dim and 0.45 or 1)
      row.itemID, row.itemLink, row.pickID, row.tab = spec.itemID, spec.itemLink, spec.pickID, spec.tab
      row.tip, row.tipMore = spec.tip, spec.tipMore
      row.pin, row.skip = spec.pin, spec.skip
      row:Show()
    end

    local function line(x, y, wide, high, colour)
      usedLines = usedLines + 1
      local texture = lines[usedLines]
      if not texture then
        texture = canvas:CreateTexture(nil, "BACKGROUND")
        lines[usedLines] = texture
      end
      texture:ClearAllPoints()
      texture:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, -y)
      texture:SetSize(math.max(1, wide), math.max(1, high))
      fill(texture, colour[1], colour[2], colour[3], 1)
      texture:Show()
    end

    -- A card. Besides what a step holds, spec may have: rows (2 for a title of
    -- two lines), next (a white frame: the step to take now), dim (faded: a
    -- reward the player is not interested in), skip (true when a right-click
    -- may mark it so) and pin (a spot a click shows on the map).
    local function card(x, y, wide, high, spec)
      usedCards = usedCards + 1
      local frame = cards[usedCards]
      if not frame then
        frame = CreateFrame("Button", nil, canvas)
        local _, edges = box(frame, 0.07, 0.055, 0.04, 0.95, EDGE, 2)
        frame.edges = edges
        frame.wash = frame:CreateTexture(nil, "BORDER")
        frame.wash:SetAllPoints(frame)
        local glow = frame:CreateTexture(nil, "HIGHLIGHT")
        glow:SetAllPoints(frame)
        fill(glow, 1, 1, 1, 0.08)
        -- The white frame around the step to take now, just outside the card.
        frame.mark = {}
        for side = 1, 4 do
          local edge = frame:CreateTexture(nil, "OVERLAY")
          fill(edge, 1, 1, 1, 0.95)
          frame.mark[side] = edge
        end
        frame.mark[1]:SetPoint("TOPLEFT", frame, "TOPLEFT", -4, 4)
        frame.mark[1]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 4, 4)
        frame.mark[1]:SetHeight(2)
        frame.mark[2]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -4, -4)
        frame.mark[2]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 4, -4)
        frame.mark[2]:SetHeight(2)
        frame.mark[3]:SetPoint("TOPLEFT", frame, "TOPLEFT", -4, 4)
        frame.mark[3]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -4, -4)
        frame.mark[3]:SetWidth(2)
        frame.mark[4]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 4, 4)
        frame.mark[4]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 4, -4)
        frame.mark[4]:SetWidth(2)
        frame.icon = frame:CreateTexture(nil, "ARTWORK")
        frame.icon:SetPoint("LEFT", frame, "LEFT", 7, 0)
        frame.title = label(frame, "small")
        frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", 46, -6)
        frame.title:SetPoint("RIGHT", frame, "RIGHT", -6, 0)
        frame.title:SetJustifyH("LEFT")
        if frame.title.SetJustifyV then frame.title:SetJustifyV("TOP") end
        frame.sub = label(frame, "tiny")
        frame.sub:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 46, 9)
        frame.sub:SetPoint("RIGHT", frame, "RIGHT", -6, 0)
        frame.sub:SetJustifyH("LEFT")
        oneLine(frame.sub)
        -- The thin progress bar along the bottom, under the text.
        frame.bar = rowBar(frame, 5, 100, 4, 3)
        pcall(frame.RegisterForClicks, frame, "LeftButtonUp", "RightButtonUp")
        frame:SetScript("OnEnter", showTip)
        frame:SetScript("OnLeave", hideTip)
        frame:SetScript("OnClick", press)
        cards[usedCards] = frame
      end
      local colour = K.STATES[spec.state] or K.TRUNK
      frame:ClearAllPoints()
      frame:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, -y)
      frame:SetSize(wide, high)
      for _, edge in ipairs(frame.edges) do fill(edge, colour[1], colour[2], colour[3], 1) end
      fill(frame.wash, colour[1], colour[2], colour[3], spec.state == "todo" and 0.05 or 0.16)
      for _, edge in ipairs(frame.mark) do
        if spec.next then edge:Show() else edge:Hide() end
      end
      pcall(frame.SetAlpha, frame, spec.dim and 0.45 or 1)
      local iconSize = math.min(32, high - 12)
      frame.icon:SetSize(iconSize, iconSize)
      -- A reward's name may take two lines; every other title is one line.
      local rows = spec.rows or 1
      if frame.title.SetWordWrap then frame.title:SetWordWrap(rows > 1) end
      if frame.title.SetMaxLines then frame.title:SetMaxLines(rows) end
      if not (spec.atlas and setAtlas(frame.icon, spec.atlas)) then
        frame.icon:SetTexture(spec.icon or QUESTION_ICON)
        pcall(frame.icon.SetTexCoord, frame.icon, 0, 1, 0, 1)
      end
      frame.title:SetText(tostring(spec.title or ""))
      frame.sub:SetText(tostring(spec.sub or ""))
      frame.bar.width = wide - 10
      frame.bar.track:SetWidth(frame.bar.width)
      setBar(frame.bar, spec.share, spec.share and (spec.shade or shade(spec.share)) or nil)
      frame.itemID, frame.itemLink, frame.pickID, frame.tab = spec.itemID, spec.itemLink, spec.pickID, spec.tab
      frame.tip, frame.tipMore = spec.tip, spec.tipMore
      frame.pin, frame.skip = spec.pin, spec.skip
      frame:Show()
    end

    -- Draws a tree: the root card on top, and under it one column per entry of
    -- columns, each { card = its card, steps = the cards under it, finished =
    -- true when nothing is left to do for it }. In every unfinished column the
    -- step to take now gets a white frame: the first one not done, or the last
    -- one (the vendor) when all are. empty is said under the root when there
    -- are no columns, note under the tree, tale in the line under the title.
    -- The place in a column's steps of the step to take now, or nil.
    local function nextOf(column)
      if column.finished then return nil end
      for place, step in ipairs(column.steps) do
        if step.state ~= "done" then return place end
      end
      return #column.steps > 0 and #column.steps or nil
    end

    -- The list view of what draw gets: a row for the card on top, then one
    -- per column, each with its next step.
    local function drawRows(root, columns, empty, note)
      showRow(1, root)
      local used = 1
      for _, column in ipairs(columns) do
        used = used + 1
        local step = column.steps[nextOf(column) or 0]
        showRow(used, column.card, step and ("Next:  |cfff2ede6" .. tostring(step.title) .. "|r"
          .. (step.sub and step.sub ~= "" and ("   " .. step.sub) or "")) or "")
      end
      for index = used + 1, #rows do rows[index]:Hide() end
      if #columns == 0 then note = empty end
      sheetNote:ClearAllPoints()
      sheetNote:SetPoint("TOPLEFT", sheet, "TOPLEFT", 8, -used * ROW_HEIGHT - 8)
      sheetNote:SetText(note or "")
      sheet:SetSize(width, used * ROW_HEIGHT + 52)
      content:SetSize(width, used * ROW_HEIGHT + 52)
    end

    local function draw(root, columns, empty, note, tale)
      story:SetText(tale or "")
      if settings().pathsRows == true then
        canvas:Hide()
        sheet:Show()
        title.note:SetText(#columns .. (#columns == 1 and " reward" or " rewards"))
        drawRows(root, columns, empty, note)
        return
      end
      sheet:Hide()
      canvas:Show()
      title.note:SetText(legend)
      usedLines, usedCards = 0, 0
      local count = #columns
      local room = width / zoom - K.SIDE
      local perRow = math.max(1, math.floor((room + K.GAP) / (K.MIN_CARD + K.GAP)))
      local across = math.max(1, math.min(perRow, count))
      local wide = math.max(K.MIN_CARD, math.min(K.MAX_CARD, math.floor((room - (across - 1) * K.GAP) / across)))
      local span = across * (wide + K.GAP) - K.GAP
      -- The tree sits in the middle of the pane.
      local origin = K.SIDE + math.max(0, math.floor((room - span) / 2))
      local middle = origin + span / 2

      local rootWide = math.min(260, room)
      card(math.max(0, middle - rootWide / 2), 0, rootWide, K.ROOT_HEIGHT, root)
      local y = K.ROOT_HEIGHT
      remark:Hide()

      if count == 0 then
        note = empty
      else
        line(middle - K.THICK / 2, y, K.THICK, K.STEM, K.TRUNK)
        y = y + K.STEM
        local tiers = math.ceil(count / across)
        local firstRail = y
        for tier = 1, tiers do
          local from = (tier - 1) * across + 1
          local to = math.min(count, tier * across)
          local rail = y
          local deepest = rail
          for index = from, to do
            local column = columns[index]
            local x = origin + (index - from) * (wide + K.GAP)
            local centre = x + wide / 2 - K.THICK / 2
            line(centre, rail, K.THICK, K.STEM + K.THICK, K.STATES[column.card.state] or K.TRUNK)
            local bottom = rail + K.THICK + K.STEM
            card(x, bottom, wide, K.REWARD_HEIGHT, column.card)
            bottom = bottom + K.REWARD_HEIGHT
            local now = nextOf(column)
            for place, step in ipairs(column.steps) do
              step.next = place == now
              line(centre, bottom, K.THICK, K.STEM, step.next and K.NEXT or K.STATES[step.state] or K.TRUNK)
              bottom = bottom + K.STEM
              card(x, bottom, wide, K.STEP_HEIGHT, step)
              bottom = bottom + K.STEP_HEIGHT
            end
            if bottom > deepest then deepest = bottom end
          end
          -- The rail the columns hang from. With more than one row of columns
          -- every rail starts at the line down the left side.
          local side = origin - K.SIDE + 4
          local railLeft = tiers > 1 and side or (origin + wide / 2 - K.THICK / 2)
          local railRight = origin + (to - from) * (wide + K.GAP) + wide / 2 + K.THICK / 2
          if tier == 1 then railRight = math.max(railRight, middle + K.THICK / 2) end
          line(railLeft, rail, railRight - railLeft, K.THICK, K.TRUNK)
          if tier > 1 then line(side, firstRail, K.THICK, rail - firstRail, K.TRUNK) end
          y = deepest + 26
        end
        y = y - 26
      end
      if note and note ~= "" then
        remark:ClearAllPoints()
        remark:SetPoint("TOPLEFT", canvas, "TOPLEFT", origin, -y - 14)
        remark:SetWidth(math.max(50, room - K.SIDE))
        remark:SetText(note)
        remark:Show()
        y = y + 40
      end

      for index = usedLines + 1, #lines do lines[index]:Hide() end
      for index = usedCards + 1, #cards do cards[index]:Hide() end
      canvas:SetSize(width / zoom, math.max(1, y + 10))
      content:SetSize(width, math.max(1, (y + 10) * zoom))
    end

    -- The steps of a reward, or none when they cannot be worked out.
    local function steps(item, data, state, skipRank)
      local made, found = pcall(stepsOf, item, data, state, skipRank)
      return made and type(found) == "table" and found or {}
    end

    -- "3 pieces", "1 piece".
    local function amountOf(count, one, many)
      return count .. " " .. (count == 1 and one or many)
    end

    -- The column of a reward: its card and its steps. lead is what the card's
    -- lower line starts with (the slot, the item level). had is "Worn" or
    -- "Owned" for a piece the character already has, which needs no steps.
    local function rewardColumn(entry, lead, data, state, skipRank, had)
      local a = entry.a
      local status, whole = statusText(entry), rewardState(entry)
      local _, _, _, _, part, colour = statusOf(entry)
      if had then
        status, whole, part, colour = (had == "Worn" and "|cff808080" or "|cff40ff40") .. had .. "|r", "done", 1, BAR_COLOURS.ready
      end
      return {
        card = {
          title = nameOf(entry.item), icon = itemIcon(entry.id), itemID = entry.id, pickID = entry.id, state = whole, rows = 2,
          share = part, shade = colour, dim = a.skipped and not had, skip = not had,
          sub = "|cffa89c88" .. lead .. "|r  " .. status, lead = lead, status = status,
          tipMore = not had and (a.skipped and "Right-click: interested again." or "Click: open it on the All Gear tab. Right-click: not interested.")
            or nil,
        },
        steps = had and {} or steps(entry.item, data, state, skipRank),
        finished = had ~= nil or a.questDone == true or a.skipped == true,
        skipped = a.skipped == true and not had,
      }
    end

    -- Rewards the player is not interested in go last.
    local function interestedFirst(columns)
      local sorted = {}
      for _, column in ipairs(columns) do
        if not column.skipped then sorted[#sorted + 1] = column end
      end
      for _, column in ipairs(columns) do
        if column.skipped then sorted[#sorted + 1] = column end
      end
      return sorted
    end

    -- The tree of a gear slot. s is its record from buildSlots.
    local function drawSlot(s, slot, state, data)
      -- What is worn: the weakest piece of the slot.
      local worn
      for _, piece in ipairs(s and s.worn or {}) do
        if not worn or (piece.ilvl or 0) < (worn.ilvl or 0) then worn = piece end
      end
      local texture = api(nil, "GetInventoryItemTexture", "player", slot.equip[1])
      if not texture and slot.slotName then
        local _, empty = api(nil, "GetInventorySlotInfo", slot.slotName)
        texture = empty
      end
      local columns = {}
      for _, entry in ipairs(s and s.entries or {}) do
        columns[#columns + 1] = rewardColumn(entry, entry.item.ilvl .. " (+" .. entry.delta .. ")", data, state)
      end
      -- The sentence under the title: how many upgrades, and the one to go for.
      local tale = ""
      local first = s and s.featured or nil
      if s and #columns == 0 then
        tale = "Nothing from PvP beats what you wear in this slot."
      elseif s then
        tale = amountOf(#columns + (s.more or 0), "upgrade", "upgrades") .. " from PvP."
        local text = first and statusOf(first) or nil
        if text == "Ready" then
          tale = tale .. " Ready to buy: " .. nameOf(first.item) .. "|cffa89c88.|r"
        elseif text == "Quest" then
          tale = tale .. " From a quest: " .. nameOf(first.item) .. "|cffa89c88.|r"
        elseif text and string.find(text, "%%$") then
          tale = tale .. " Closest: " .. nameOf(first.item) .. "|cffa89c88, " .. text .. " of its price.|r"
        end
      end
      title.text:SetText(slot.label .. " Upgrades")
      draw({
        title = worn and worn.link or "Nothing worn", icon = worn and worn.id and itemIcon(worn.id) or texture,
        sub = sub(slot.label, worn and ("you wear item level " .. (worn.ilvl or "?")) or "the slot is empty"),
        itemLink = worn and worn.link or nil,
      }, interestedFirst(columns),
        s and "Nothing from PvP beats what you wear in this slot." or "Reward data is missing (Data.lua did not load).",
        s and s.more and s.more > 0 and ("... and " .. s.more .. " lower ones on the All Gear tab.") or nil, tale)
    end

    -- The column of a piece of gear in the tree of a rank or a battleground.
    local function gearColumn(entry, data, state, skipRank)
      local had = entry.worn and "Worn" or owned(entry.id) and "Owned" or nil
      return rewardColumn(entry, (entry.slot and (entry.slot.label .. "  ") or "") .. entry.item.ilvl, data, state, skipRank, had)
    end

    -- How many of a tree's columns the character already has.
    local function hadOf(columns)
      local count = 0
      for _, column in ipairs(columns) do
        if column.finished and not column.skipped and #column.steps == 0 then count = count + 1 end
      end
      return count
    end

    -- The tree of a battleground: the battleground with the character's
    -- standing on top, then the gear its vendor sells and its quests give.
    local function drawGround(key, gear, state, data)
      local columns = {}
      for _, entry in ipairs(gear) do
        columns[#columns + 1] = gearColumn(entry, data, state)
      end
      local place = BG_NAMES[key] or key
      local name, standing, points, part = paths.repOf(key, state)
      local wanted = standing and (STANDING_NAMES[standing] or ("standing " .. standing)) or nil
      local held = state.marks[key] or 0
      local had = hadOf(columns)
      local tale = amountOf(#columns, "piece", "pieces") .. " your character can use"
        .. (had > 0 and (", " .. had .. " of them yours already") or "") .. "."
        .. (name and wanted and (" You are " .. wanted .. " with " .. name .. ".") or "")
      title.text:SetText(place .. " Rewards")
      draw({
        title = "|cfff2ede6" .. place .. "|r", icon = markIcon(key) or TAB_ICONS.rep, tab = "rep",
        sub = sub(wanted or "Standing not known", points),
        state = not standing and "open" or standing >= 8 and "done" or (part or 0) > 0 and "part" or "todo", share = part,
        tip = place,
        tipMore = (name and wanted and ("You are " .. wanted .. " with " .. name .. ". ") or "")
          .. "You hold " .. held .. (held == 1 and " Mark of Honor" or " Marks of Honor") .. " of this battleground. "
          .. "Click for the Reputation tab.",
      }, interestedFirst(columns), "This battleground has no gear your character can use.", nil, tale)
    end

    -- The tree of a rank: what the game gives for the rank, then the gear that
    -- needs it, each with its steps. The rank itself is the card on top.
    local function drawRank(rank, state, data)
      local have = tonumber(state.rank)
      local gear = gearOfRank(rank, state)
      local listed = {}
      for _, entry in ipairs(gear) do listed[entry.id] = true end
      local columns = {}
      -- An item of the game's own list always; a plain line ("Elite Wrist
      -- Upgrade") only when no gear stands for it.
      for _, reward in ipairs(rankRewards(rank)) do
        if (reward.itemID and not listed[reward.itemID]) or (not reward.itemID and #gear == 0) then
          columns[#columns + 1] = {
            card = {
              title = "|cfff2ede6" .. reward.text .. "|r", rows = 2, itemID = reward.itemID,
              icon = reward.icon or (reward.itemID and itemIcon(reward.itemID)) or QUESTION_ICON,
              sub = sub("Rank reward"), lead = "Rank reward", status = "",
              state = have and have >= rank and "done" or "todo", share = rankShare(rank, state),
              tip = reward.text, tipMore = "The game lists this for reaching rank " .. rank .. ".",
            },
            steps = {}, finished = true,
          }
        end
      end
      for _, entry in ipairs(gear) do
        columns[#columns + 1] = gearColumn(entry, data, state, true)
      end
      local points = RANK_TOTALS[rank]
      local tale = (have and have >= rank) and "You have reached this rank." or ""
      if tale == "" and points then
        tale = "Takes " .. number(points) .. " Rank Points in total"
          .. (state.rankPoints and ("; you have " .. number(state.rankPoints)) or "") .. "."
      end
      tale = tale .. " " .. amountOf(#gear, "piece", "pieces") .. " for your character need it."
      title.text:SetText("Rewards of Rank " .. rank)
      draw({
        title = rankName(rank, state.side), atlas = K.BADGE .. rank, icon = TAB_ICONS.rank, tab = "rank",
        sub = sub("Rank " .. rank, (points and (number(points) .. " points" .. DOT) or "") .. (have and ("you: " .. have) or "yours is not known")),
        state = have and reached(have, rank) or "todo", share = rankShare(rank, state),
        tip = "PvP rank " .. rank .. ": " .. rankName(rank, state.side),
        tipMore = (points and ("Reached at " .. number(points) .. " Rank Points in total. ") or "")
          .. (have and ("You are rank " .. have .. ". ") or "") .. "Click for the Honor & Rank tab.",
      }, interestedFirst(columns), "Nothing is listed for this rank.", nil, tale)
    end

    local shown
    out.refresh = function(state, slots, nextList, summary)
      -- Rank Points in total, for the bars of the ranks.
      local held = tonumber(state.rank) or 0
      local base = held == 0 and 0 or RANK_TOTALS[held]
      local earned = summary and tonumber(summary.earned) or nil
      state.rankPoints = state.rank and base and earned and (base + earned) or nil

      local rank = tonumber(paths.rank)
      local ground = not rank and BG_NAMES[paths.ground or ""] and paths.ground or nil
      local chosen = paths.chosen
      if not rank and not ground and not chosen then
        -- The slot of the reward picked on another tab, else of the next upgrade.
        local picked = findEntry(selectedID) or nextList[1]
        for index, slot in ipairs(SLOTS) do
          if picked and picked.slot == slot then chosen = index end
        end
        chosen = chosen or 1
      end

      -- The gear slots: the status of each slot's reward to go for. A slot
      -- that nothing from PvP can better has a tick.
      for index, entry in ipairs(slotEntries) do
        local s = slots and slots[index] or nil
        local slot = SLOTS[index]
        local texture = api(nil, "GetInventoryItemTexture", "player", slot.equip[1])
        if not texture and slot.slotName then
          local _, empty = api(nil, "GetInventorySlotInfo", slot.slotName)
          texture = empty
        end
        local first = s and s.featured or nil
        local _, _, _, _, part, colour = statusOf(first)
        showEntry(entry, {
          icon = texture, value = statusText(first), share = part, colour = colour,
          note = first and (statusText(first) .. "  " .. nameOf(first.item)) or "Nothing from PvP beats what you wear.",
          picked = not rank and not ground and index == chosen, done = s ~= nil and first == nil,
        })
      end
      -- The battlegrounds: how many pieces each has for the character, and a
      -- bar of the reputation from Neutral to Exalted.
      local grounds = {}
      for _, key in ipairs(MARK_ORDER) do
        local made, gear = pcall(paths.gearOf, key, state)
        grounds[key] = made and type(gear) == "table" and gear or {}
        local amount = #grounds[key]
        local _, standing, _, part = paths.repOf(key, state)
        showEntry(groundEntries[key], {
          icon = markIcon(key), value = amount > 0 and ("|cffa89c88" .. amountOf(amount, "item", "items") .. "|r") or "",
          note = (standing and ((STANDING_NAMES[standing] or "") .. DOT) or "") .. amountOf(amount, "item", "items"),
          share = part or 0, colour = shade(part or 0), picked = key == ground, done = standing ~= nil and standing >= 8,
        })
      end
      -- The ranks: a tick on each one reached.
      local counts = gearByRank(state)
      local mine = tonumber(state.rank) or 0
      for step, entry in ipairs(rankEntries) do
        local amount = counts[step]
        local part = rankShare(step, state)
        local reachedIt = state.rank ~= nil and step <= mine
        showEntry(entry, {
          atlas = K.BADGE .. step, icon = TAB_ICONS.rank, label = step .. "  " .. rankName(step, state.side), gold = reachedIt,
          value = amount and ("|cffa89c88" .. amountOf(amount, "item", "items") .. "|r") or "",
          note = (RANK_TOTALS[step] and (number(RANK_TOTALS[step]) .. " Rank Points") or "")
            .. (amount and (DOT .. amountOf(amount, "item", "items")) or ""),
          share = part, colour = shade(part), picked = step == rank, done = reachedIt,
        })
      end

      if rank then
        drawRank(math.max(1, math.min(MAX_RANK, rank)), state, WarkitData)
      elseif ground then
        drawGround(ground, grounds[ground], state, WarkitData)
      else
        drawSlot(slots and slots[chosen] or nil, SLOTS[chosen], state, WarkitData)
      end
      local key = rank and ("rank" .. rank) or ground and ("ground" .. ground) or ("slot" .. chosen)
      if shown ~= key then
        shown = key
        pcall(scroll.SetVerticalScroll, scroll, 0)
      end
    end
    return out
  end
end

-- Resizing: a grip in the window's bottom right corner is dragged, and the
-- window takes any width and height; its top left corner stays where it is.
-- From the base size up, the tabs are laid out again for the new size. Below
-- it the window is also scaled down as a whole, so nothing is cut off. The
-- size is kept in the settings. All of it lives in one table: a file can only
-- have 200 local names of its own.
local sizing = {}
do
  -- The base size, the smallest scale and the grip's art, in one table to
  -- spare local names.
  local K = { BASE_WIDTH = 1000, BASE_HEIGHT = 800, MIN_SCALE = 0.6, GRIP_ART = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-" }

  -- A number a frame reports about itself (GetLeft, GetEffectiveScale ...), or nil.
  local function measure(frame, method)
    local getter = frame and frame[method]
    if type(getter) ~= "function" then return nil end
    local ok, value = pcall(getter, frame)
    return ok and tonumber(value) or nil
  end

  -- Width and height of the screen in the interface's own units, or nil.
  local function room()
    local wide, high = measure(UIParent, "GetWidth"), measure(UIParent, "GetHeight")
    if not wide or not high or wide <= 0 or high <= 0 then return nil end
    return wide, high
  end

  -- The size on the screen without a saved one: the base size, or smaller on a
  -- screen it would not fit.
  local function usualSize()
    local wide, high = room()
    local scale = 1
    if wide then scale = math.min(1, (wide - 120) / K.BASE_WIDTH, (high - 40) / K.BASE_HEIGHT) end
    return K.BASE_WIDTH * scale, K.BASE_HEIGHT * scale
  end

  -- Turns a wanted size on the screen into what the window gets: its scale,
  -- the width and height its tabs are laid out for, and the wanted size after
  -- it is held between the smallest size and the screen.
  local function fit(wide, high)
    local least = { K.BASE_WIDTH * K.MIN_SCALE, K.BASE_HEIGHT * K.MIN_SCALE }
    local roomWide, roomHigh = room()
    if roomWide then wide, high = math.min(wide, roomWide), math.min(high, roomHigh) end
    wide, high = math.max(least[1], wide), math.max(least[2], high)
    local scale = math.min(1, wide / K.BASE_WIDTH, high / K.BASE_HEIGHT)
    return scale, math.floor(wide / scale + 0.5), math.floor(high / scale + 0.5), wide, high
  end

  -- Sets the size the tabs are laid out for.
  function sizing.layout(wide, high)
    WIDTH, HEIGHT = math.max(K.BASE_WIDTH, wide), math.max(K.BASE_HEIGHT, high)
    BODY_WIDTH = WIDTH - 2 * PAD
    BODY_HEIGHT = HEIGHT - BODY_TOP - FOOT_HEIGHT - 14
    PANE_WIDTH = math.floor(BODY_WIDTH / 2) - 28
    PANE_RIGHT = math.floor(BODY_WIDTH / 2) + 12
  end

  -- Where the window is now: the screen's scale and the window's corners in
  -- screen pixels. nil when the client does not say.
  local function windowPlace()
    local effective, parentScale = measure(window, "GetEffectiveScale"), measure(UIParent, "GetEffectiveScale")
    local left, top = measure(window, "GetLeft"), measure(window, "GetTop")
    local right, bottom = measure(window, "GetRight"), measure(window, "GetBottom")
    if not (effective and parentScale and left and top and right and bottom) then return nil end
    if effective <= 0 or parentScale <= 0 then return nil end
    return {
      parentScale = parentScale,
      left = left * effective, top = top * effective, right = right * effective, bottom = bottom * effective,
    }
  end

  -- Gives the window a scale and a size; with a place, its top left corner
  -- stays at that place on the screen.
  local function apply(scale, wide, high, place)
    pcall(window.SetScale, window, scale)
    pcall(window.SetSize, window, wide, high)
    if not place then return end
    local unit = scale * place.parentScale
    pcall(function()
      window:ClearAllPoints()
      window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", place.left / unit, place.top / unit)
    end)
  end

  -- The size the window opens with: the one it was dragged to, else the usual one.
  function sizing.start()
    local saved = settings()
    local wide, high = tonumber(saved.width), tonumber(saved.height)
    if not (wide and high and wide > 0 and high > 0) then wide, high = usualSize() end
    local scale, layoutWide, layoutHigh = fit(wide, high)
    sizing.layout(layoutWide, layoutHigh)
    apply(scale, WIDTH, HEIGHT)
  end

  -- Builds the pages, one per side tab, for the size of sizing.layout. Pages
  -- of an earlier size are hidden and left behind: a frame cannot be removed.
  -- Their named frames keep their names, so later ones get a number added.
  sizing.built = 0
  function sizing.buildPages()
    for key, page in pairs(pages) do
      if page.frame then pcall(page.frame.Hide, page.frame) end
      pages[key] = nil
    end
    sizing.built = sizing.built + 1
    ui.suffix = sizing.built > 1 and tostring(sizing.built) or ""
    local builders = { home = buildHomePage, paths = paths.build, all = buildAllPage, rank = buildRankPage, rep = buildRepPage,
      guide = buildGuidePage, changes = buildChangelogPage, settings = buildSettingsPage }
    for _, key in ipairs(TAB_ORDER) do
      local frame = CreateFrame("Frame", nil, window)
      frame:SetSize(BODY_WIDTH, BODY_HEIGHT)
      frame:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -BODY_TOP)
      frame:Hide()
      local page = builders[key](frame)
      page.frame = frame
      pages[key] = page
    end
  end

  -- Lays the window out for a wanted size on the screen and shows the tab again.
  local function resize(wide, high, place)
    local scale, layoutWide, layoutHigh = fit(wide, high)
    sizing.layout(layoutWide, layoutHigh)
    apply(scale, WIDTH, HEIGHT, place)
    sizing.buildPages()
    selectTab(currentTab)
  end

  function sizing.grip(parent, level)
    local grip = CreateFrame("Button", nil, parent)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -5, 5)
    grip:SetFrameLevel(level)
    pcall(grip.SetNormalTexture, grip, K.GRIP_ART .. "Up")
    pcall(grip.SetHighlightTexture, grip, K.GRIP_ART .. "Highlight")
    pcall(grip.SetPushedTexture, grip, K.GRIP_ART .. "Down")
    grip.tip = "Resize"
    grip.tipMore = "Drag to change the window's width and height. Right-click for the usual size."
    grip:SetScript("OnEnter", showTip)
    grip:SetScript("OnLeave", hideTip)
    -- The size, shown in the middle of the window while it is dragged.
    local note = label(parent, "name")
    note:SetPoint("CENTER", window, "CENTER", 0, 0)
    note:Hide()

    local drag
    grip:SetScript("OnMouseDown", function(_, button)
      if drag then return end
      if button == "RightButton" then
        -- Back to the usual size.
        local saved = settings()
        saved.width, saved.height, saved.scale = nil, nil, nil
        local wide, high = usualSize()
        resize(wide, high, windowPlace())
        return
      end
      local place = windowPlace()
      local cursorX, cursorY = api(nil, "GetCursorPosition")
      cursorX, cursorY = tonumber(cursorX), tonumber(cursorY)
      if not place or not cursorX or not cursorY then return end
      -- Where the cursor holds the corner, so the corner does not jump to it.
      place.grabX, place.grabY = cursorX - place.right, cursorY - place.bottom
      drag = place
      -- The tab is laid out for the old size: it comes back when the drag ends.
      local page = pages[currentTab]
      if page and page.frame then pcall(page.frame.Hide, page.frame) end
      note:SetText("")
      note:Show()
    end)
    local function stop()
      local done = drag
      if not done then return end
      drag = nil
      note:Hide()
      if done.wide then
        local saved = settings()
        saved.width, saved.height, saved.scale = done.wide, done.high, nil
        resize(done.wide, done.high, done)
      else
        selectTab(currentTab)
      end
    end
    grip:SetScript("OnMouseUp", stop)
    grip:SetScript("OnHide", stop)
    grip:SetScript("OnUpdate", function()
      if not drag then return end
      local cursorX, cursorY = api(nil, "GetCursorPosition")
      cursorX, cursorY = tonumber(cursorX), tonumber(cursorY)
      if not cursorX or not cursorY then return end
      local scale, layoutWide, layoutHigh, wide, high = fit(
        (cursorX - drag.grabX - drag.left) / drag.parentScale,
        (drag.top - (cursorY - drag.grabY)) / drag.parentScale)
      if wide == drag.wide and high == drag.high then return end
      drag.wide, drag.high = wide, high
      apply(scale, layoutWide, layoutHigh, drag)
      note:SetText(math.floor(wide + 0.5) .. " x " .. math.floor(high + 0.5))
    end)
    return grip
  end
end

local function build()
  window = CreateFrame("Frame", "WarkitWindow", UIParent)
  window:SetSize(WIDTH, HEIGHT)
  window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  window:SetFrameStrata(LOW_LAYER)
  layerNow = LOW_LAYER
  setLayer()
  sizing.start()
  makeMovable(window)

  -- Dark wood inside the frame.
  local base = window:CreateTexture(nil, "BACKGROUND", nil, -8)
  base:SetPoint("TOPLEFT", window, "TOPLEFT", 2, -2)
  base:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -2, 2)
  fill(base, BODY[1], BODY[2], BODY[3], 1)
  local wood = window:CreateTexture(nil, "BACKGROUND", nil, -7)
  wood:SetPoint("TOPLEFT", window, "TOPLEFT", 2, -TITLE_HEIGHT)
  wood:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -2, 2)
  local called, loaded = pcall(wood.SetTexture, wood, WOOD, "REPEAT", "REPEAT")
  if called and loaded ~= false then
    if wood.SetHorizTile then pcall(wood.SetHorizTile, wood, true) end
    if wood.SetVertTile then pcall(wood.SetVertTile, wood, true) end
  else
    wood:Hide()
  end

  local chrome = metalFrame(window)
  local crowned = crownArt(window)

  -- Title and close button, above the frame art.
  local top = CreateFrame("Frame", nil, chrome)
  top:SetAllPoints(window)
  top:SetFrameLevel(510)
  ui.title = label(top, "strip", "Warkit")
  ui.title:SetPoint("TOP", window, "TOP", 0, -5)
  -- The crown's medallion covers the middle of the title strip, so the
  -- title goes to the top bar's right side then.
  ui.tabName = label(window, "name")
  ui.tabName:SetPoint("TOPRIGHT", window, "TOPRIGHT", -46, -TITLE_HEIGHT - 16)
  if crowned then ui.title:Hide() else ui.tabName:Hide() end
  local close = CreateFrame("Button", nil, top, "UIPanelCloseButton")
  if crowned then
    -- Under the crown's right end, in the top bar.
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -8, -TITLE_HEIGHT - 12)
  else
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", 1, 0)
  end
  close:SetFrameLevel(511)
  close:SetScript("OnClick", function() window:Hide() end)
  sizing.grip(top, 512)

  -- Top bar: who this is, and the two things to press.
  ui.sideIcon = window:CreateTexture(nil, "ARTWORK")
  ui.sideIcon:SetSize(28, 28)
  ui.sideIcon:SetPoint("TOPLEFT", window, "TOPLEFT", 16, -TITLE_HEIGHT - 10)
  ui.who = label(window, "name")
  ui.who:SetPoint("LEFT", ui.sideIcon, "RIGHT", 8, 0)
  ui.whoMore = label(window, "dim")
  ui.whoMore:SetPoint("LEFT", ui.who, "RIGHT", 12, -1)
  local topShade = window:CreateTexture(nil, "BACKGROUND", nil, -6)
  topShade:SetPoint("TOPLEFT", window, "TOPLEFT", 2, -TITLE_HEIGHT)
  topShade:SetPoint("BOTTOMRIGHT", window, "TOPRIGHT", -2, -TITLE_HEIGHT - TOP_HEIGHT)
  fill(topShade, BODY[1], BODY[2], BODY[3], 1)
  local topLine = window:CreateTexture(nil, "ARTWORK")
  topLine:SetHeight(1)
  topLine:SetPoint("TOPLEFT", window, "TOPLEFT", 4, -TITLE_HEIGHT - TOP_HEIGHT)
  topLine:SetPoint("TOPRIGHT", window, "TOPRIGHT", -4, -TITLE_HEIGHT - TOP_HEIGHT)
  fill(topLine, LINE[1], LINE[2], LINE[3], 1)

  -- Footer: a status line.
  local footLine = window:CreateTexture(nil, "ARTWORK")
  footLine:SetHeight(1)
  footLine:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 4, FOOT_HEIGHT + 2)
  footLine:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -4, FOOT_HEIGHT + 2)
  fill(footLine, LINE[1], LINE[2], LINE[3], 1)
  local footShade = window:CreateTexture(nil, "BACKGROUND", nil, -6)
  footShade:SetPoint("TOPLEFT", footLine, "BOTTOMLEFT", 0, 0)
  footShade:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -4, 4)
  fill(footShade, BODY[1], BODY[2], BODY[3], 1)
  ui.status = label(window, "small")
  ui.status:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 16, 10)
  local data = WarkitData
  local version = api("C_AddOns", "GetAddOnMetadata", "Warkit", "Version") or api(nil, "GetAddOnMetadata", "Warkit", "Version")
  local credit = label(window, "small")
  credit:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -26, 10)
  tint(credit, DIM)
  credit:SetText((version and ("Warkit " .. tostring(version) .. DOT) or "")
    .. "game build " .. (type(data) == "table" and data.build and tostring(data.build) or "?"))

  sizing.buildPages()

  -- Side tabs on the right edge.
  local previous
  for _, key in ipairs(TAB_ORDER) do
    local tab = sideTab(window, TAB_ICONS[key], TAB_TITLES[key], function() selectTab(key) end)
    tab:ClearAllPoints()
    if previous then
      tab:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -2)
    else
      tab:SetPoint("TOPLEFT", window, "TOPRIGHT", 0, -30)
    end
    previous = tab
    tabs[key] = tab
  end

  window:SetScript("OnShow", function()
    setLayer()
    selectTab(currentTab)
  end)
  local sinceCheck = 0
  window:SetScript("OnUpdate", function(_, elapsed)
    sinceCheck = sinceCheck + (tonumber(elapsed) or 0)
    if sinceCheck < LAYER_CHECK then return end
    sinceCheck = 0
    setLayer()
  end)
  window:SetScript("OnEvent", refreshSoon)
  for _, event in ipairs({ "CURRENCY_DISPLAY_UPDATE", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED",
    "UPDATE_FACTION", "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" }) do
    pcall(window.RegisterEvent, window, event)
  end

  -- Escape closes it.
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "WarkitWindow") end
  window:Hide()
end

-- Called by the /warkit command.
function Warkit_ToggleWindow()
  if not window then
    local ok, err = pcall(build)
    if not ok or not window then
      if window then pcall(window.Hide, window) end
      window = nil
      say("could not open the window - " .. tostring(err))
      return
    end
  end
  if window:IsShown() then
    window:Hide()
  else
    window:Show()
  end
end

------------------------------------------------------------------------------
-- Minimap button
------------------------------------------------------------------------------

local minimapButton

local function placeMinimapButton()
  if not minimapButton or not Minimap then return end
  local angle = math.rad(tonumber(settings().minimapAngle) or 215)
  local radius = (Minimap:GetWidth() or 140) / 2 + 6
  minimapButton:ClearAllPoints()
  minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- While dragging, the button follows the cursor around the minimap's edge.
local function followCursor()
  if type(GetCursorPosition) ~= "function" then return end
  local scale = Minimap:GetEffectiveScale() or 1
  local centerX, centerY = Minimap:GetCenter()
  local cursorX, cursorY = GetCursorPosition()
  if not centerX or not cursorX or scale == 0 then return end
  settings().minimapAngle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX))
  placeMinimapButton()
end

local function buildMinimapButton()
  if minimapButton or not Minimap then return end
  local button = CreateFrame("Button", "WarkitMinimapButton", Minimap)
  button:SetSize(32, 32)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")

  local icon = button:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", button, "CENTER", 0, 0)
  icon:SetTexture(ICON)

  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetSize(54, 54)
  border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  button:SetScript("OnClick", function() Warkit_ToggleWindow() end)
  button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", function() pcall(followCursor) end) end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  button:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    pcall(function()
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine("Warkit")
      GameTooltip:AddLine("Click to open your PvP gear plan.", 1, 1, 1)
      GameTooltip:AddLine("Drag to move this button.", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
  end)
  button:SetScript("OnLeave", function()
    if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end
  end)

  minimapButton = button
  placeMinimapButton()
  if settings().minimapHidden then button:Hide() end
end

-- /warkit minimap: shows or hides the minimap button.
function Warkit_ToggleMinimapButton()
  local hidden = not settings().minimapHidden
  settings().minimapHidden = hidden
  if not minimapButton then pcall(buildMinimapButton) end
  if minimapButton then
    if hidden then minimapButton:Hide() else minimapButton:Show() end
  end
  say("minimap button " .. (hidden and "hidden" or "shown") .. ".")
end

-- The addon list's own button (clients that have the addon compartment).
function Warkit_OnAddonCompartmentClick()
  Warkit_ToggleWindow()
end

-- Saved settings are loaded by the time PLAYER_LOGIN fires.
local loader = CreateFrame("Frame")
loader:SetScript("OnEvent", function() pcall(buildMinimapButton) end)
pcall(loader.RegisterEvent, loader, "PLAYER_LOGIN")
