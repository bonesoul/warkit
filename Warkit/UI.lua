-- Warkit: the in-game panel (/warkit show): a main panel with every gear slot,
-- a card with the next upgrade, and windows for the full gear list, the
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
local ROW_HEIGHT = 16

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

-- "Horde" or "Alliance" while the panel is previewed as that side
-- (/warkit side); nil otherwise. Never saved.
local previewSide = nil

local function readState()
  local state = { marks = {}, standings = {}, equipped = {} }

  local _, classToken = api(nil, "UnitClass", "player")
  state.class = classToken
  local side = previewSide or api(nil, "UnitFactionGroup", "player")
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

local function goldText(copper)
  local gold = math.floor(copper / 10000)
  local silver = math.floor((copper % 10000) / 100)
  if gold > 0 then return number(gold) .. "g" .. (silver > 0 and (" " .. silver .. "s") or "") end
  return silver .. "s"
end

-- The quest that rewards an item for this character: some rewards come from
-- one quest per side.
local function questOf(item, data, state)
  local quests = data.quests
  if type(quests) ~= "table" then return nil end
  if type(item.quests) == "table" then
    for _, id in ipairs(item.quests) do
      local quest = quests[id]
      if quest and (not quest.side or quest.side == "" or not state.side or quest.side == state.side) then
        return quest
      end
    end
  end
  return item.quest and quests[item.quest] or nil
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
  if total.honor > 0 then parts[#parts + 1] = number(total.honor) .. " honor" end
  for _, key in ipairs(MARK_ORDER) do
    if total.marks[key] then parts[#parts + 1] = total.marks[key] .. " " .. key end
  end
  if total.gold > 0 then parts[#parts + 1] = goldText(total.gold) end
  if item.src == "quest" then
    local quest = questOf(item, data, state)
    parts[#parts + 1] = "quest: " .. (quest and quest.name or tostring(item.quest))
  end
  if #parts == 0 then parts[#parts + 1] = "price unknown" end
  if item.src == "rep" or item.src == "quest" then
    if item.bg and BG_NAMES[item.bg] then notes[#notes + 1] = BG_NAMES[item.bg] end
  end

  local fractions = {}
  if total.honor > 0 then
    fractions[#fractions + 1] = math.min(state.honor, total.honor) / total.honor
    if total.honor > state.honor then needs[#needs + 1] = number(total.honor - state.honor) .. " honor" end
  end
  for _, key in ipairs(MARK_ORDER) do
    local want = total.marks[key]
    if want and want > 0 then
      local have = state.marks[key] or 0
      fractions[#fractions + 1] = math.min(have, want) / want
      if want > have then needs[#needs + 1] = (want - have) .. " " .. key .. " marks" end
    end
  end
  if total.gold > 0 then
    fractions[#fractions + 1] = math.min(state.gold, total.gold) / total.gold
    if total.gold > state.gold then needs[#needs + 1] = goldText(total.gold - state.gold) end
  end
  if item.rank and item.rank > 0 then
    if not state.rank then
      needs[#needs + 1] = "rank " .. item.rank
      blocked = true
    elseif state.rank < item.rank then
      needs[#needs + 1] = "rank " .. item.rank .. " (you: " .. state.rank .. ")"
      blocked = true
    end
  end
  local faction, standing = item.faction, item.standing
  if item.src == "quest" and not standing then
    local quest = questOf(item, data, state)
    if quest then faction, standing = quest.faction, quest.standing end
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
  }
end

-- 1 ready to buy, 2 quest reward, 3 still saving for it, 4 affordable but the
-- required standing is not known.
local function orderOf(entry)
  local a = entry.a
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

-- Short status of an entry: text and its colour.
local function statusOf(entry)
  if not entry then return "Best", 0.5, 0.5, 0.5 end
  local a = entry.a
  if a.ready and entry.item.src == "quest" then return "Quest", 0.4, 0.78, 1 end
  if a.ready then return "Ready", 0.25, 1, 0.25 end
  if not a.need and a.unknown then return "Check", 1, 0.82, 0 end
  return math.floor(a.progress * 100 + 0.5) .. "%", 1, 0.45, 0.35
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

-- Returns the lines of the full gear board: { header = text } or { id, text, right }.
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
      lines[#lines + 1] = { id = entry.id, text = left, right = right, sub = sub }
    end
    if s.more > 0 then
      lines[#lines + 1] = { text = "|cff808080... and " .. s.more .. " lower ones|r" }
    end
  end
  return lines
end

------------------------------------------------------------------------------
-- Look: dark panels, gold edges, faction colours. Only textures and fonts
-- that ship with the game, plus the addon's own icon.
------------------------------------------------------------------------------

local ICON = "Interface\\AddOns\\Warkit\\icon"
local QUESTION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local TITLE_FONT = "Fonts\\MORPHEUS.TTF"
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local GOLD = { 0.5, 0.38, 0.15 }

local SIDE_LOOK = {
  H = { icon = "Interface\\Icons\\INV_BannerPVP_01", text = { 1, 0.27, 0.17 }, dark = { 0.36, 0.05, 0.04 }, bar = { 0.75, 0.12, 0.1 }, cry = "For the Horde!" },
  A = { icon = "Interface\\Icons\\INV_BannerPVP_02", text = { 0.4, 0.65, 1 }, dark = { 0.05, 0.13, 0.36 }, bar = { 0.15, 0.4, 0.85 }, cry = "For the Alliance!" },
}
local NEUTRAL_LOOK = { icon = ICON, text = { 1, 0.82, 0 }, dark = { 0.2, 0.16, 0.08 }, bar = { 0.7, 0.55, 0.15 }, cry = "Warkit" }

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
  edge = edge or GOLD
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

-- Where the addon's own images are.
local ADDON_ART = "Interface\\AddOns\\Warkit\\"

-- A texture showing one of the game's own atlas pieces, or nil when this
-- client does not have it. Returns the texture and the piece's size.
local function atlasTexture(parent, name, layer, sublevel)
  local info = api("C_Texture", "GetAtlasInfo", name)
  if type(info) ~= "table" then return nil end
  local width, height = tonumber(info.width), tonumber(info.height)
  if not width or not height or width <= 0 or height <= 0 then return nil end
  local texture = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel or 0)
  if type(texture.SetAtlas) ~= "function" or not pcall(texture.SetAtlas, texture, name, false) then
    texture:Hide()
    return nil
  end
  return texture, width, height
end

-- Like atlasTexture, but with a share of the piece cut off its left and right
-- sides (0..1). Returns the texture and the size of what is left.
local function atlasPiece(parent, name, layer, cutLeft, cutRight, cutTop, cutBottom)
  cutTop, cutBottom = cutTop or 0, cutBottom or 0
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
  local rise = bottom - top
  texture:SetTexCoord(l + span * cutLeft, r - span * cutRight, top + rise * cutTop, bottom - rise * cutBottom)
  return texture, width * (1 - cutLeft - cutRight), height * (1 - cutTop - cutBottom)
end

local function section(parent, width, height)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(width, height)
  frame.bg, frame.edges = box(frame, 0.05, 0.045, 0.04, 0.85, { 0.4, 0.31, 0.12, 1 })
  return frame
end

local function label(parent, template, text)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if text then fs:SetText(text) end
  return fs
end

local function oneLine(fs, width)
  if width then fs:SetWidth(width) end
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  if fs.SetMaxLines then fs:SetMaxLines(1) end
end

-- The game's decorative title font, when the client has it.
local function titleFont(fs, size)
  local ok = pcall(fs.SetFont, fs, TITLE_FONT, size, "")
  local path = fs.GetFont and fs:GetFont() or nil
  if (not ok or not path) and GameFontNormalLarge then pcall(fs.SetFontObject, fs, GameFontNormalLarge) end
end

local function showItemTip(self)
  if not self.itemID or not GameTooltip then return end
  pcall(function()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. self.itemID)
    GameTooltip:Show()
  end)
end

local function hideTip()
  if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end
end

local function itemIcon(id)
  return api("C_Item", "GetItemIconByID", id) or api(nil, "GetItemIcon", id) or QUESTION_ICON
end

local function hasAtlas(name)
  return type(api("C_Texture", "GetAtlasInfo", name)) == "table"
end

-- A section title bar: the character sheet's bronze bar, stretched between
-- its two caps, or a plain plate when the client does not have it.
-- .text is the title, .note a small remark on the right.
local HEADER_HEIGHT = 22
local function headerBar(parent, width, text)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(width, HEADER_HEIGHT)
  local left, leftWidth, leftHeight = atlasPiece(frame, "UI-Character-Info-Title", "BACKGROUND", 0, 0.78)
  local right = atlasPiece(frame, "UI-Character-Info-Title", "BACKGROUND", 0.78, 0)
  local middle = atlasPiece(frame, "UI-Character-Info-Title", "BACKGROUND", 0.3, 0.3)
  if left and right and middle then
    local cap = HEADER_HEIGHT * leftWidth / leftHeight
    left:SetSize(cap, HEADER_HEIGHT)
    left:SetPoint("LEFT", frame, "LEFT", 0, 0)
    right:SetSize(cap, HEADER_HEIGHT)
    right:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
  else
    if left then left:Hide() end
    if right then right:Hide() end
    if middle then middle:Hide() end
    box(frame, 0.22, 0.16, 0.09, 0.95, { 0.4, 0.31, 0.12, 1 })
  end
  frame.text = label(frame, "GameFontHighlight", text)
  frame.text:SetPoint("CENTER", frame, "CENTER", 0, 0)
  frame.note = label(frame, "GameFontDisableSmall")
  frame.note:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
  return frame
end

-- The faint band behind every other row of a list. Returns the texture.
local function stripe(row)
  local band = atlasTexture(row, "UI-Character-Info-Line-Bounce", "BACKGROUND")
  if band then
    band:SetAllPoints(row)
    band:SetAlpha(0.5)
  else
    band = row:CreateTexture(nil, "BACKGROUND")
    band:SetAllPoints(row)
    fill(band, 1, 1, 1, 0.045)
  end
  return band
end

-- A row with a yellow label on the left and a white value on the right.
local STAT_ROW_HEIGHT = 20
local function statRow(parent, width, index, text)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(width, STAT_ROW_HEIGHT)
  if index % 2 == 1 then stripe(row) end
  row.label = label(row, "GameFontNormal", text)
  row.label:SetPoint("LEFT", row, "LEFT", 8, 0)
  row.value = label(row, "GameFontHighlight")
  row.value:SetPoint("RIGHT", row, "RIGHT", -8, 0)
  row.value:SetJustifyH("RIGHT")
  row.value:SetPoint("LEFT", row.label, "RIGHT", 8, 0)
  if row.value.SetWordWrap then row.value:SetWordWrap(false) end
  return row
end

-- A tile: a small title, a big number and a remark under it.
local function tile(parent, width, height, title)
  local frame = CreateFrame("Button", nil, parent)
  frame:SetSize(width, height)
  box(frame, 0.05, 0.045, 0.04, 0.85, { 0.4, 0.31, 0.12, 1 })
  frame.title = label(frame, "GameFontNormalSmall", title)
  frame.title:SetPoint("TOP", frame, "TOP", 0, -5)
  frame.count = label(frame, "GameFontHighlightLarge", "0")
  frame.count:SetPoint("TOP", frame.title, "BOTTOM", 0, -2)
  frame.remark = label(frame, "GameFontDisableSmall")
  frame.remark:SetPoint("BOTTOM", frame, "BOTTOM", 0, 4)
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
    local _, edges = box(tab, 0.1, 0.08, 0.06, 0.95, GOLD, 2)
    tab.Icon = tab:CreateTexture(nil, "ARTWORK")
    tab.Icon:SetPoint("TOPLEFT", tab, "TOPLEFT", 4, -4)
    tab.Icon:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -4, 4)
    local glow = tab:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints(tab.Icon)
    fill(glow, 1, 1, 1, 0.12)
    tab:SetScript("OnClick", function() pcall(onClick) end)
    tab:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      pcall(function()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title)
        GameTooltip:Show()
      end)
    end)
    tab:SetScript("OnLeave", hideTip)
    tab.SetChecked = function(self, on)
      self.Icon:SetAlpha(on and 1 or 0.55)
      for _, edge in ipairs(edges) do
        if on then fill(edge, 1, 0.82, 0.2, 1) else fill(edge, GOLD[1], GOLD[2], GOLD[3], 1) end
      end
    end
  end
  pcall(tab.Icon.SetTexture, tab.Icon, icon)
  return tab
end

local function statusBar(parent, width, height, colour)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetSize(width, height)
  bar:SetStatusBarTexture(BAR_TEXTURE)
  -- The game's own bar fill, when the client has it.
  if hasAtlas("UI-HUD-CoolDownManager-Bar") then pcall(bar.SetStatusBarTexture, bar, "UI-HUD-CoolDownManager-Bar") end
  bar:SetStatusBarColor(colour[1], colour[2], colour[3])
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  box(bar, 0, 0, 0, 0.7, { 0.4, 0.31, 0.12, 1 })
  bar.text = label(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("CENTER", bar, "CENTER", 0, 0)
  return bar
end

local function menuButton(parent, width, height, text, icon, onClick)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)
  button.bg = box(button, 0.12, 0.1, 0.08, 0.95, { 0.5, 0.39, 0.15, 1 })
  local glow = button:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints(button)
  fill(glow, 1, 0.82, 0.3, 0.12)
  button.label = label(button, "GameFontNormal", text)
  if icon then
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(height - 8, height - 8)
    button.icon:SetPoint("LEFT", button, "LEFT", 6, 0)
    button.icon:SetTexture(icon)
    button.label:SetPoint("CENTER", button, "CENTER", (height - 8) / 2, 0)
  else
    button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
  end
  button:SetScript("OnClick", function(self)
    local ok, err = pcall(onClick, self)
    if not ok then say("that did not work - " .. tostring(err)) end
  end)
  return button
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
-- The windows
------------------------------------------------------------------------------

local MAIN_WIDTH, MAIN_HEIGHT = 440, 620
local PAGE_WIDTH, PAGE_TOP = MAIN_WIDTH - 24, 196
local PAGE_HEIGHT = MAIN_HEIGHT - PAGE_TOP - 36
local CARD_WIDTH = 300
local SLOT_ROW_HEIGHT = 22
local LIST_ROWS = 7

local window, card
local ui = {}            -- widgets of the main panel and the card
local pages = {}         -- the main panel's pages, by tab key
local tabs = {}          -- the side tabs, by tab key
local currentTab = "gear"
local boardRows = {}
local boardContent
local repRows = {}
local selectedID          -- item shown on the card; nil follows the best one
local lastSlots, lastNext, lastState

local function lookOf(state)
  return state and state.side and SIDE_LOOK[state.side] or NEUTRAL_LOOK
end

local function rankPoints()
  local info = api("C_MajorFactions", "GetMajorFactionProgressionInfo", PVP_RANK_FACTION_ID)
  if type(info) ~= "table" or not tonumber(info.renownLevelThreshold) then
    info = api("C_MajorFactions", "GetMajorFactionData", PVP_RANK_FACTION_ID)
  end
  if type(info) ~= "table" then return nil end
  return tonumber(info.renownReputationEarned), tonumber(info.renownLevelThreshold)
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

-- The card ----------------------------------------------------------------

local function showOnCard(entry, state)
  if not card then return end
  if not entry then
    ui.cardSlot:SetText("")
    ui.cardIcon:SetTexture(ICON)
    ui.cardIconButton.itemID = nil
    ui.cardName:SetText("|cff40ff40Nothing better from PvP|r")
    ui.cardLevel:SetText("Every slot already beats the rewards on offer.")
    ui.cardCost:SetText("")
    ui.cardNeed:SetText("")
    ui.cardSource:SetText("")
    ui.cardBar:Hide()
    return
  end
  local a = entry.a
  ui.cardSlot:SetText(entry.slot.label)
  ui.cardIcon:SetTexture(itemIcon(entry.id))
  ui.cardIconButton.itemID = entry.id
  ui.cardName:SetText(nameOf(entry.item))
  ui.cardLevel:SetText("Item level " .. entry.item.ilvl .. "  |cff40ff40(+" .. entry.delta .. ")|r")
  ui.cardCost:SetText(tostring(a.cost))
  if a.need then
    ui.cardNeed:SetText("|cffff6060Need " .. a.need .. (a.unknown and ", standing not known" or "") .. "|r")
  elseif a.unknown then
    ui.cardNeed:SetText("|cffffd100You can afford it. Required standing is not known.|r")
  elseif entry.item.src == "quest" then
    ui.cardNeed:SetText("|cff40ff40Finish the quest to get it.|r")
  else
    ui.cardNeed:SetText("|cff40ff40Ready to get now.|r")
  end
  ui.cardSource:SetText("|cffaaaaaa" .. tostring(a.source or "") .. "|r")
  ui.cardBar:Show()
  ui.cardBar:SetValue(a.ready and 1 or a.progress)
  ui.cardBar.text:SetText(a.ready and (entry.item.src == "quest" and "Quest reward" or "Ready") or (math.floor(a.progress * 100 + 0.5) .. "% of the price"))
end

local function refreshCard(state, nextList)
  if not card or not card:IsShown() then return end
  local look = lookOf(state)
  local shown = ui.cardArt[state.side or ""]
  for _, entry in pairs(ui.cardArt) do
    if entry == shown then entry.frame:Show() else entry.frame:Hide() end
  end
  ui.cardBanner:ClearAllPoints()
  ui.cardBanner:SetPoint("TOP", card, "TOP", 0, shown and shown.bannerTop or -44)
  local ribbon = shown and shown.ribbon or false
  fill(ui.cardBanner.bg, look.dark[1], look.dark[2], look.dark[3], 0.95)
  if ribbon then ui.cardBanner.bg:Hide() else ui.cardBanner.bg:Show() end
  for _, edge in ipairs(ui.cardBanner.edges) do
    if ribbon then edge:Hide() else edge:Show() end
  end
  if shown and shown.header then ui.cardCrestFrame:Hide() else ui.cardCrestFrame:Show() end
  ui.cardCrest:SetTexture(look.icon)

  local chosen
  if selectedID then
    for _, s in ipairs(lastSlots or {}) do
      for _, entry in ipairs(s.entries) do
        if entry.id == selectedID then chosen = entry end
      end
    end
  end
  ui.cardBannerText:SetText(chosen and "Selected Upgrade" or "Next Upgrade")
  chosen = chosen or nextList[1]
  showOnCard(chosen, state)

  for index = 1, LIST_ROWS do
    local row = ui.listRows[index]
    local entry = nextList[index]
    if entry then
      row.itemID = entry.id
      row.icon:SetTexture(itemIcon(entry.id))
      row.name:SetText(nameOf(entry.item))
      local text, r, g, b = statusOf(entry)
      row.status:SetText(text)
      row.status:SetTextColor(r, g, b)
      row:Show()
    else
      row.itemID = nil
      row:Hide()
    end
  end
  if #nextList == 0 then ui.listEmpty:Show() else ui.listEmpty:Hide() end

  local cap = state.honorMax and state.honorMax > 0 and (" / " .. number(state.honorMax)) or ""
  ui.cardHonor:SetText("Honor: |cffffffff" .. number(state.honor or 0) .. cap .. "|r")
end

local function buildCard()
  card = CreateFrame("Frame", "WarkitCard", window)
  card:SetSize(CARD_WIDTH, MAIN_HEIGHT)
  card:SetPoint("TOPRIGHT", window, "TOPLEFT", -4, 0)
  card:EnableMouse(true)
  box(card, 0.13, 0.1, 0.07, 0.97, GOLD, 2)

  ui.cardBanner = section(card, CARD_WIDTH - 32, 46)
  ui.cardBanner:SetPoint("TOP", card, "TOP", 0, -44)
  ui.cardBannerText = label(ui.cardBanner, "GameFontNormalLarge", "Next Upgrade")
  ui.cardBannerText:SetPoint("CENTER", ui.cardBanner, "CENTER", 0, 0)

  local crestFrame = CreateFrame("Frame", nil, card)
  crestFrame:SetSize(40, 40)
  crestFrame:SetPoint("CENTER", card, "TOP", 0, -8)
  crestFrame:SetFrameLevel(card:GetFrameLevel() + 5)
  box(crestFrame, 0, 0, 0, 1, GOLD, 2)
  ui.cardCrest = crestFrame:CreateTexture(nil, "ARTWORK")
  ui.cardCrest:SetPoint("TOPLEFT", crestFrame, "TOPLEFT", 2, -2)
  ui.cardCrest:SetPoint("BOTTOMRIGHT", crestFrame, "BOTTOMRIGHT", -2, 2)

  -- The game's own faction header and title ribbon, when the client has them.
  -- Both sides are built; refreshCard shows the one of the player's side.
  ui.cardCrestFrame = crestFrame
  ui.cardArt = {}
  for _, side in ipairs({ "Horde", "Alliance" }) do
    local art = CreateFrame("Frame", nil, card)
    art:SetAllPoints(card)
    art:SetFrameLevel(card:GetFrameLevel() + 4)
    art:Hide()
    local entry = { frame = art }
    if side == "Horde" then
      -- The game's own spiked header.
      local header, headerWidth, headerHeight = atlasTexture(art, "UI-Frame-Horde-Header", "ARTWORK")
      if header then
        local width = CARD_WIDTH + 50
        local height = width * headerHeight / headerWidth
        header:SetSize(width, height)
        header:SetPoint("CENTER", card, "TOP", 0, height * 0.12)
        entry.header = true
        entry.bannerTop = -44
      end
    else
      -- Warkit's own winged bar (alliance_header.tga, 512 x 128, the card's
      -- edge on row 92), with the lion shield cut out of the game's header.
      local scale = 340 / 480
      local bar = art:CreateTexture(nil, "ARTWORK")
      bar:SetTexture(ADDON_ART .. "alliance_header")
      bar:SetSize(512 * scale, 128 * scale)
      bar:SetPoint("TOP", card, "TOP", 0, 92 * scale)
      entry.header = true
      entry.bannerTop = -56
      local shield, shieldWidth, shieldHeight = atlasPiece(art, "UI-Frame-Alliance-Header", "OVERLAY", 0.365, 0.37, 0, 0.14)
      if shield then
        local height = 86
        shield:SetSize(height * shieldWidth / shieldHeight, height)
        shield:SetPoint("TOP", card, "TOP", 0, height * 0.5)
        -- Keeps the shield's outline only: the cut is a rectangle with a
        -- little of the game piece's wings in its corners.
        local masked = false
        if type(art.CreateMaskTexture) == "function" and type(shield.AddMaskTexture) == "function" then
          masked = pcall(function()
            local mask = art:CreateMaskTexture()
            if type(mask) ~= "table" then return end
            mask:SetTexture(ADDON_ART .. "alliance_shield_mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(shield)
            shield:AddMaskTexture(mask)
          end)
        end
        if not masked then shield:Hide() end
      end
    end
    -- The faction's three-piece title ribbon. Each piece is cut a little at
    -- its joining side, so the pieces meet without a seam.
    local banner = ui.cardBanner
    local left, leftWidth, leftHeight = atlasPiece(art, "UI-Frame-" .. side .. "-TitleLeft", "BORDER", 0, 0.08)
    local right, rightWidth, rightHeight = atlasPiece(art, "UI-Frame-" .. side .. "-TitleRight", "BORDER", 0.08, 0)
    local middle = atlasPiece(art, "_UI-Frame-" .. side .. "-TitleMiddle", "BORDER", 0.2, 0.2)
    if left and right and middle then
      local height = 50
      left:SetSize(height * leftWidth / leftHeight, height)
      left:SetPoint("LEFT", banner, "LEFT", -10, 0)
      right:SetSize(height * rightWidth / rightHeight, height)
      right:SetPoint("RIGHT", banner, "RIGHT", 10, 0)
      middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
      middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
      entry.ribbon = true
    else
      if left then left:Hide() end
      if right then right:Hide() end
      if middle then middle:Hide() end
    end
    ui.cardArt[side == "Horde" and "H" or "A"] = entry
  end
  -- The title stands above the ribbon art.
  local titleLayer = CreateFrame("Frame", nil, card)
  titleLayer:SetAllPoints(ui.cardBanner)
  titleLayer:SetFrameLevel(card:GetFrameLevel() + 6)
  ui.cardBannerText:SetParent(titleLayer)

  ui.cardSlot = label(card, "GameFontNormal")
  ui.cardSlot:SetPoint("TOP", ui.cardBanner, "BOTTOM", 0, -12)

  ui.cardIconButton = CreateFrame("Button", nil, card)
  ui.cardIconButton:SetSize(56, 56)
  ui.cardIconButton:SetPoint("TOP", ui.cardSlot, "BOTTOM", 0, -8)
  box(ui.cardIconButton, 0, 0, 0, 1, GOLD, 2)
  ui.cardIcon = ui.cardIconButton:CreateTexture(nil, "ARTWORK")
  ui.cardIcon:SetPoint("TOPLEFT", ui.cardIconButton, "TOPLEFT", 2, -2)
  ui.cardIcon:SetPoint("BOTTOMRIGHT", ui.cardIconButton, "BOTTOMRIGHT", -2, 2)
  ui.cardIconButton:SetScript("OnEnter", showItemTip)
  ui.cardIconButton:SetScript("OnLeave", hideTip)

  local textWidth = CARD_WIDTH - 36
  ui.cardName = label(card, "GameFontNormalLarge")
  ui.cardName:SetWidth(textWidth)
  ui.cardName:SetPoint("TOP", ui.cardIconButton, "BOTTOM", 0, -10)
  ui.cardLevel = label(card, "GameFontHighlightSmall")
  ui.cardLevel:SetWidth(textWidth)
  ui.cardLevel:SetPoint("TOP", ui.cardName, "BOTTOM", 0, -4)
  ui.cardCost = label(card, "GameFontHighlight")
  ui.cardCost:SetWidth(textWidth)
  ui.cardCost:SetPoint("TOP", ui.cardLevel, "BOTTOM", 0, -10)
  ui.cardNeed = label(card, "GameFontHighlightSmall")
  ui.cardNeed:SetWidth(textWidth)
  ui.cardNeed:SetPoint("TOP", ui.cardCost, "BOTTOM", 0, -6)
  ui.cardSource = label(card, "GameFontHighlightSmall")
  ui.cardSource:SetWidth(textWidth)
  ui.cardSource:SetPoint("TOP", ui.cardNeed, "BOTTOM", 0, -6)

  -- Closest upgrades, anchored to the bottom.
  local list = CreateFrame("Frame", nil, card)
  list:SetSize(CARD_WIDTH - 32, 26 + LIST_ROWS * SLOT_ROW_HEIGHT + 6)
  list:SetPoint("BOTTOM", card, "BOTTOM", 0, 44)
  local listTitle = headerBar(list, CARD_WIDTH - 32, "Closest Upgrades")
  listTitle:SetPoint("TOP", list, "TOP", 0, 0)
  ui.listEmpty = label(list, "GameFontDisableSmall", "nothing better from PvP")
  ui.listEmpty:SetPoint("CENTER", list, "CENTER", 0, -8)
  ui.listRows = {}
  for index = 1, LIST_ROWS do
    local row = CreateFrame("Button", nil, list)
    row:SetSize(CARD_WIDTH - 32, SLOT_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -26 - (index - 1) * SLOT_ROW_HEIGHT)
    if index % 2 == 1 then stripe(row) end
    local glow = row:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints(row)
    fill(glow, 1, 0.82, 0.3, 0.1)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", row, "LEFT", 2, 0)
    row.status = label(row, "GameFontHighlightSmall")
    row.status:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.status:SetWidth(46)
    row.status:SetJustifyH("RIGHT")
    row.name = label(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetJustifyH("LEFT")
    oneLine(row.name, CARD_WIDTH - 44 - 80)
    row:SetScript("OnEnter", showItemTip)
    row:SetScript("OnLeave", hideTip)
    row:SetScript("OnClick", function(self)
      selectedID = self.itemID
      if lastState and lastNext then pcall(refreshCard, lastState, lastNext) end
    end)
    ui.listRows[index] = row
  end

  ui.cardBar = statusBar(card, CARD_WIDTH - 32, 14, { 0.25, 0.7, 0.25 })
  ui.cardBar:SetPoint("BOTTOM", list, "TOP", 0, 10)

  ui.cardHonor = label(card, "GameFontNormal")
  ui.cardHonor:SetPoint("BOTTOM", card, "BOTTOM", 0, 16)
end

-- All Gear page ---------------------------------------------------------------

local BOARD_WIDTH = PAGE_WIDTH - 30
local BOARD_HEIGHTS = { header = 24, item = 32, plain = 18 }

local function boardRowAt(index)
  local row = boardRows[index]
  if row then return row end
  row = CreateFrame("Button", nil, boardContent)
  row:SetWidth(BOARD_WIDTH)
  row.band = stripe(row)
  local glow = row:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints(row)
  fill(glow, 1, 0.82, 0.3, 0.1)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(24, 24)
  row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
  row.right = label(row, "GameFontHighlight")
  row.right:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -3)
  row.right:SetJustifyH("RIGHT")
  row.left = label(row, "GameFontNormal")
  row.left:SetJustifyH("LEFT")
  if row.left.SetWordWrap then row.left:SetWordWrap(false) end
  row.sub = label(row, "GameFontHighlightSmall")
  row.sub:SetJustifyH("LEFT")
  if row.sub.SetWordWrap then row.sub:SetWordWrap(false) end
  row:SetScript("OnEnter", showItemTip)
  row:SetScript("OnLeave", hideTip)
  row:SetScript("OnClick", function(self)
    if not self.itemID then return end
    selectedID = self.itemID
    if settings().cardHidden then
      settings().cardHidden = false
      if card then card:Show() end
    end
    if lastState and lastNext then pcall(refreshCard, lastState, lastNext) end
  end)
  boardRows[index] = row
  return row
end

local function refreshBoard(state, slots)
  local page = pages.all
  if not page or not page:IsShown() then return end
  local built, lines = pcall(buildLines, slots)
  if not built or type(lines) ~= "table" then lines = { { header = "Could not build the list: " .. tostring(lines) } } end
  local y, band = 0, 0
  for index, line in ipairs(lines) do
    local row = boardRowAt(index)
    local kind = line.header and "header" or line.id and "item" or "plain"
    local height = BOARD_HEIGHTS[kind]
    row.itemID = line.id
    row:SetHeight(height)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", boardContent, "TOPLEFT", 0, -y)
    y = y + height
    row.left:ClearAllPoints()
    row.sub:ClearAllPoints()
    if kind == "header" then
      band = 0
      row.band:Hide()
      row.icon:Hide()
      row.left:SetPoint("LEFT", row, "LEFT", 4, -2)
      row.left:SetPoint("RIGHT", row, "RIGHT", -4, -2)
      row.left:SetText("|cffffd100" .. line.header .. "|r")
      row.right:SetText("")
      row.sub:SetText("")
    elseif kind == "item" then
      band = band + 1
      if band % 2 == 1 then row.band:Show() else row.band:Hide() end
      row.icon:SetTexture(itemIcon(line.id))
      row.icon:Show()
      row.left:SetPoint("TOPLEFT", row, "TOPLEFT", 34, -3)
      row.left:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
      row.left:SetText(tostring(line.text or ""))
      row.right:SetText(line.right or "")
      row.sub:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 34, 3)
      row.sub:SetPoint("RIGHT", row, "RIGHT", -6, 0)
      row.sub:SetText(line.sub or "")
    else
      row.band:Hide()
      row.icon:Hide()
      row.left:SetPoint("LEFT", row, "LEFT", 34, 0)
      row.left:SetPoint("RIGHT", row, "RIGHT", -4, 0)
      row.left:SetText(tostring(line.text or ""))
      row.right:SetText("")
      row.sub:SetText("")
    end
    row:Show()
  end
  for index = #lines + 1, #boardRows do boardRows[index]:Hide() end
  boardContent:SetHeight(math.max(1, y))
end

local function buildBoard(page)
  local title = headerBar(page, PAGE_WIDTH, "All Gear")
  title:SetPoint("TOP", page, "TOP", 0, 0)
  title.note:SetText("click a reward to see it")
  local scroll = CreateFrame("ScrollFrame", "WarkitScroll", page, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -(HEADER_HEIGHT + 4))
  scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -26, 0)
  boardContent = CreateFrame("Frame", nil, scroll)
  boardContent:SetSize(BOARD_WIDTH, 1)
  scroll:SetScrollChild(boardContent)
end

-- Reputation page -------------------------------------------------------------

local function refreshRep(state)
  local page = pages.rep
  if not page or not page:IsShown() then return end
  local look = lookOf(state)
  local factions = BG_FACTIONS[state.side or ""] or {}
  for index, key in ipairs(MARK_ORDER) do
    local row = repRows[index]
    local faction = factions[key]
    local name, standing, now, span
    if faction then name, standing, now, span = readRep(faction) end
    row.title:SetText((BG_NAMES[key] or key) .. (name and ("  |cffaaaaaa" .. name .. "|r") or ""))
    row.marks:SetText("Marks  |cffffffff" .. (state.marks[key] or 0) .. "|r")
    row.bar:SetStatusBarColor(look.bar[1], look.bar[2], look.bar[3])
    if standing then
      local value = span and span > 0 and math.max(0, math.min(1, now / span)) or 1
      row.bar:SetValue(value)
      local text = STANDING_NAMES[standing] or ("Standing " .. standing)
      if span and span > 0 then text = text .. "  " .. number(now) .. " / " .. number(span) end
      row.bar.text:SetText(text)
    else
      row.bar:SetValue(0)
      row.bar.text:SetText("not met yet")
    end
  end
end

local function buildRep(page)
  local title = headerBar(page, PAGE_WIDTH, "Battleground Reputation")
  title:SetPoint("TOP", page, "TOP", 0, 0)
  for index = 1, #MARK_ORDER do
    local row = CreateFrame("Frame", nil, page)
    row:SetSize(PAGE_WIDTH, 56)
    row:SetPoint("TOP", page, "TOP", 0, -(HEADER_HEIGHT + 6) - (index - 1) * 60)
    if index % 2 == 1 then stripe(row) end
    row.title = label(row, "GameFontNormal")
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -7)
    row.marks = label(row, "GameFontNormalSmall")
    row.marks:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -8)
    row.bar = statusBar(row, PAGE_WIDTH - 16, 18, { 0.7, 0.55, 0.15 })
    row.bar:SetPoint("BOTTOM", row, "BOTTOM", 0, 8)
    repRows[index] = row
  end
end

-- Guide page ------------------------------------------------------------------

local GUIDE_TEXT = table.concat({
  "|cffffd100Gear Slots|r",
  "Every slot with the best PvP reward for it. Click a slot to see its reward on the card.",
  "  |cff40ff40Ready|r  you can buy it now",
  "  |cff66c7ffQuest|r  a quest reward",
  "  |cffff7358A percentage|r  how much of the price you hold",
  "  |cffffd100Check|r  affordable, but the required standing is not known",
  "  |cff808080Best|r  nothing from PvP beats what you wear",
  "",
  "|cffffd100The card|r",
  "Next Upgrade is the reward to go for first: what is ready, then what is closest. Closest Upgrades lists one reward per slot.",
  "",
  "|cffffd100Where rewards come from|r",
  "Honor vendors: rare Premier pieces for honor and marks. Epic pieces need the rare piece, an Emboldened Seal and a PvP rank.",
  "Battleground vendors: reputation standing and gold.",
  "Battleground quests: finish the quest.",
  "",
  "|cffffd100Commands|r",
  "  /warkit show  this panel",
  "  /warkit  a summary in chat",
  "  /warkit minimap  the minimap button",
  "  /warkit dump  save your data now",
  "",
  "|cffaaaaaaPrices can change; the vendor is the final word.|r",
}, "\n")

local function buildGuide(page)
  local title = headerBar(page, PAGE_WIDTH, "Guide")
  title:SetPoint("TOP", page, "TOP", 0, 0)
  local text = label(page, "GameFontHighlightSmall", GUIDE_TEXT)
  text:SetPoint("TOPLEFT", page, "TOPLEFT", 8, -(HEADER_HEIGHT + 8))
  text:SetWidth(PAGE_WIDTH - 16)
  text:SetJustifyH("LEFT")
  if text.SetSpacing then text:SetSpacing(2) end
end

-- The main panel --------------------------------------------------------------

local refresh

local TAB_TITLES = { gear = "Gear", all = "All Gear", rep = "Reputation", guide = "Guide" }

local function selectTab(key)
  if not pages[key] then key = "gear" end
  currentTab = key
  for name, page in pairs(pages) do
    if name == key then page:Show() else page:Hide() end
  end
  for name, tab in pairs(tabs) do pcall(tab.SetChecked, tab, name == key) end
  pcall(refresh)
end

local function toggleCard()
  local hidden = not settings().cardHidden
  settings().cardHidden = hidden
  if card then
    if hidden then card:Hide() else card:Show() end
  end
  pcall(refresh)
end

local function saveNow()
  local handler = type(SlashCmdList) == "table" and SlashCmdList.WARKIT or nil
  if type(handler) == "function" then handler("dump") end
end

refresh = function()
  if not window or not window:IsShown() then return end
  local ok, state = pcall(readState)
  if not ok or type(state) ~= "table" then return end
  local built, slots = pcall(buildSlots, state)
  if not built then slots = nil end
  local nextList = slots and buildNext(slots) or {}
  lastState, lastSlots, lastNext = state, slots, nextList

  local look = lookOf(state)
  fill(ui.strip, look.bar[1], look.bar[2], look.bar[3], 1)
  ui.crest:SetTexture(look.icon)
  ui.title:SetTextColor(look.text[1], look.text[2], look.text[3])
  ui.cry:SetText(look.cry)

  -- Honor and marks.
  ui.chips[1].count:SetText(number(state.honor or 0))
  ui.chips[1].remark:SetText("of " .. number(state.honorMax or 0))
  for index, key in ipairs(MARK_ORDER) do
    ui.chips[index + 1].count:SetText(tostring(state.marks[key] or 0))
  end

  -- Rank.
  local earned, needed = rankPoints()
  ui.rankBar:SetStatusBarColor(look.bar[1], look.bar[2], look.bar[3])
  ui.rankLabel:SetText("PvP Rank " .. (state.rank and tostring(state.rank) or "?"))
  if earned and needed and needed > 0 then
    ui.rankBar:SetValue(math.max(0, math.min(1, earned / needed)))
    ui.rankBar.text:SetText("Rank Points  " .. number(earned) .. " / " .. number(needed))
  else
    ui.rankBar:SetValue(0)
    ui.rankBar.text:SetText("Rank Points not available")
  end

  -- Slots.
  local ready, quests = 0, 0
  for index, row in ipairs(ui.slotRows) do
    local s = slots and slots[index] or nil
    local slot = SLOTS[index]
    local texture = api(nil, "GetInventoryItemTexture", "player", slot.equip[1])
    if not texture and slot.slotName then
      local _, empty = api(nil, "GetInventorySlotInfo", slot.slotName)
      texture = empty
    end
    row.icon:SetTexture(texture or QUESTION_ICON)
    local entry = s and s.featured or nil
    row.entry = entry
    row.itemID = entry and entry.id or nil
    local text, r, g, b = statusOf(entry)
    row.status:SetText(text)
    row.status:SetTextColor(r, g, b)
    row.name:SetText(slot.label)
    if entry then row.name:SetTextColor(1, 0.82, 0) else row.name:SetTextColor(0.6, 0.6, 0.6) end
    if entry and entry.order == 1 then ready = ready + 1 end
    if entry and entry.order == 2 then quests = quests + 1 end
  end

  -- Progress.
  local stats = ui.stats
  stats.honor.value:SetText(number(state.honor or 0) .. " / " .. number(state.honorMax or 0))
  stats.rank.value:SetText(earned and needed and needed > 0 and (number(earned) .. " / " .. number(needed)) or "-")
  stats.ready.value:SetText("|cff40ff40" .. ready .. "|r"
    .. (quests > 0 and ("   |cff66c7ff+" .. quests .. " from quests|r") or ""))
  if not slots then
    stats.closest.value:SetText("|cffff6060reward data is missing|r")
  elseif #nextList == 0 then
    stats.closest.value:SetText("|cff808080nothing beats what you wear|r")
  else
    local first = nextList[1]
    local text = statusOf(first)
    stats.closest.value:SetText(nameOf(first.item) .. "  " .. text)
  end

  pcall(refreshCard, state, nextList)
  pcall(refreshBoard, state, slots)
  pcall(refreshRep, state)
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

local function build()
  window = CreateFrame("Frame", "WarkitWindow", UIParent)
  window:SetSize(MAIN_WIDTH, MAIN_HEIGHT)
  window:SetPoint("CENTER", UIParent, "CENTER", CARD_WIDTH / 2, 0)
  window:SetFrameStrata("HIGH")
  makeMovable(window)
  box(window, 0.13, 0.1, 0.07, 0.97, GOLD, 2)

  -- Faction strip and crest.
  ui.strip = window:CreateTexture(nil, "ARTWORK")
  ui.strip:SetPoint("TOPLEFT", window, "TOPLEFT", 2, -2)
  ui.strip:SetPoint("TOPRIGHT", window, "TOPRIGHT", -2, -2)
  ui.strip:SetHeight(5)
  fill(ui.strip, 0.7, 0.55, 0.15, 1)

  local crestFrame = CreateFrame("Frame", nil, window)
  crestFrame:SetSize(44, 44)
  crestFrame:SetPoint("CENTER", window, "TOP", 0, -6)
  crestFrame:SetFrameLevel(window:GetFrameLevel() + 5)
  box(crestFrame, 0, 0, 0, 1, GOLD, 2)
  ui.crest = crestFrame:CreateTexture(nil, "ARTWORK")
  ui.crest:SetPoint("TOPLEFT", crestFrame, "TOPLEFT", 2, -2)
  ui.crest:SetPoint("BOTTOMRIGHT", crestFrame, "BOTTOMRIGHT", -2, 2)

  -- The game's Horde-versus-Alliance crown over the top edge, when the client
  -- has it; the plain strip and crest stay otherwise.
  local art = CreateFrame("Frame", nil, window)
  art:SetAllPoints(window)
  art:SetFrameLevel(window:GetFrameLevel() + 4)
  local crown, crownWidth, crownHeight = atlasTexture(art, "perks-theme-hordevsalliance-tp-topbig", "ARTWORK")
  if crown then
    local width = MAIN_WIDTH + 40
    local height = width * crownHeight / crownWidth
    crown:SetSize(width, height)
    -- A little under half of the piece stands above the window's edge.
    crown:SetPoint("TOP", window, "TOP", 0, height * 50 / 108)
    crestFrame:Hide()
    ui.strip:Hide()
  end

  local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -2, -4)
  close:SetFrameLevel(window:GetFrameLevel() + 8)

  ui.title = label(window, "GameFontNormalLarge", "Warkit")
  titleFont(ui.title, 28)
  ui.title:SetPoint("TOP", window, "TOP", 0, -52)
  local version = api("C_AddOns", "GetAddOnMetadata", "Warkit", "Version") or api(nil, "GetAddOnMetadata", "Warkit", "Version")
  local versionText = label(window, "GameFontDisableSmall", version and ("v" .. tostring(version)) or "")
  versionText:SetPoint("BOTTOMLEFT", ui.title, "BOTTOMRIGHT", 6, 3)
  ui.cry = label(window, "GameFontDisableSmall")
  ui.cry:SetPoint("TOP", ui.title, "BOTTOM", 0, -2)

  -- Honor and the four marks, as tiles.
  local honorInfo = api("C_CurrencyInfo", "GetCurrencyInfo", HONOR_CURRENCY_ID)
  local data = WarkitData
  local markIDs = type(data) == "table" and type(data.marks) == "table" and data.marks or {}
  local tileWidth = (PAGE_WIDTH - 4 * 4) / 5
  ui.chips = {}
  for index = 1, 5 do
    local key = MARK_ORDER[index - 1]
    local chip = tile(window, tileWidth, 50, index == 1 and "Honor" or key)
    chip:SetPoint("TOPLEFT", window, "TOPLEFT", 12 + (index - 1) * (tileWidth + 4), -98)
    if index == 1 then
      chip.tip = "Honor Points"
      chip.tipIcon = type(honorInfo) == "table" and honorInfo.iconFileID or nil
    else
      chip.tip = (BG_NAMES[key] or key) .. " Mark of Honor"
      chip.itemID = markIDs[key]
      chip.remark:SetText("marks")
    end
    chip:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      pcall(function()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self.itemID then GameTooltip:SetHyperlink("item:" .. self.itemID) else GameTooltip:AddLine(self.tip) end
        GameTooltip:Show()
      end)
    end)
    chip:SetScript("OnLeave", hideTip)
    ui.chips[index] = chip
  end

  -- Rank.
  ui.rankLabel = label(window, "GameFontNormalSmall", "PvP Rank")
  ui.rankLabel:SetPoint("TOP", window, "TOP", 0, -154)
  ui.rankBar = statusBar(window, PAGE_WIDTH, 16, { 0.7, 0.55, 0.15 })
  ui.rankBar:SetPoint("TOP", ui.rankLabel, "BOTTOM", 0, -4)

  -- The pages, one per side tab.
  for _, key in ipairs({ "gear", "all", "rep", "guide" }) do
    local page = CreateFrame("Frame", nil, window)
    page:SetSize(PAGE_WIDTH, PAGE_HEIGHT)
    page:SetPoint("TOP", window, "TOP", 0, -PAGE_TOP)
    page:Hide()
    pages[key] = page
  end
  buildBoard(pages.all)
  buildRep(pages.rep)
  buildGuide(pages.guide)

  -- Gear page: the slots in two columns.
  local gear = pages.gear
  local slotsTitle = headerBar(gear, PAGE_WIDTH, "Gear Slots")
  slotsTitle:SetPoint("TOP", gear, "TOP", 0, 0)
  slotsTitle.note:SetText("best PvP reward")
  local perColumn = math.ceil(#SLOTS / 2)
  local columnWidth = (PAGE_WIDTH - 6) / 2
  local slotsTop = HEADER_HEIGHT + 4
  ui.slotRows = {}
  for index, slot in ipairs(SLOTS) do
    local column = index > perColumn and 1 or 0
    local line = index - column * perColumn
    local row = CreateFrame("Button", nil, gear)
    row:SetSize(columnWidth, SLOT_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", gear, "TOPLEFT", column * (columnWidth + 6), -slotsTop - (line - 1) * SLOT_ROW_HEIGHT)
    if line % 2 == 1 then stripe(row) end
    local glow = row:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints(row)
    fill(glow, 1, 0.82, 0.3, 0.1)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.name = label(row, "GameFontNormal", slot.label)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.status = label(row, "GameFontHighlight")
    row.status:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row:SetScript("OnEnter", showItemTip)
    row:SetScript("OnLeave", hideTip)
    row:SetScript("OnClick", function(self)
      if not self.itemID then return end
      selectedID = self.itemID
      if settings().cardHidden then
        settings().cardHidden = false
        if card then card:Show() end
      end
      pcall(refresh)
    end)
    ui.slotRows[index] = row
  end

  -- Gear page: progress.
  local progressTop = slotsTop + perColumn * SLOT_ROW_HEIGHT + 8
  local progressTitle = headerBar(gear, PAGE_WIDTH, "Progress")
  progressTitle:SetPoint("TOP", gear, "TOP", 0, -progressTop)
  ui.stats = {}
  for index, spec in ipairs({ { "honor", "Honor" }, { "rank", "Rank Points" }, { "ready", "Ready to buy" }, { "closest", "Closest upgrade" } }) do
    local row = statRow(gear, PAGE_WIDTH, index, spec[2])
    row:SetPoint("TOP", gear, "TOP", 0, -progressTop - HEADER_HEIGHT - 4 - (index - 1) * STAT_ROW_HEIGHT)
    ui.stats[spec[1]] = row
  end

  -- Gear page: buttons.
  local buttons = {
    { "Next Upgrade", "Interface\\Icons\\Ability_DualWield", toggleCard },
    { "Minimap", "Interface\\Icons\\INV_Misc_Map_01", function() Warkit_ToggleMinimapButton() end },
    { "Save Data", "Interface\\Icons\\INV_Scroll_03", saveNow },
  }
  local buttonWidth = (PAGE_WIDTH - 2 * 6) / #buttons
  for index, spec in ipairs(buttons) do
    local button = menuButton(gear, buttonWidth, 28, spec[1], spec[2], spec[3])
    button:SetPoint("BOTTOMLEFT", gear, "BOTTOMLEFT", (index - 1) * (buttonWidth + 6), 4)
  end

  -- Side tabs on the right edge.
  local previous
  for _, spec in ipairs({
    { "gear", "Interface\\Icons\\INV_Chest_Plate16" },
    { "all", "Interface\\Icons\\INV_Misc_Bag_10" },
    { "rep", "Interface\\Icons\\INV_Misc_Note_01" },
    { "guide", "Interface\\Icons\\INV_Misc_Book_09" },
  }) do
    local key = spec[1]
    local tab = sideTab(window, spec[2], TAB_TITLES[key], function() selectTab(key) end)
    tab:ClearAllPoints()
    if previous then
      tab:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -2)
    else
      tab:SetPoint("TOPLEFT", window, "TOPRIGHT", 0, -70)
    end
    previous = tab
    tabs[key] = tab
  end

  local credit = label(window, "GameFontDisableSmall")
  credit:SetPoint("BOTTOM", window, "BOTTOM", 0, 12)
  oneLine(credit, MAIN_WIDTH - 30)
  credit:SetText("Data: AllTheThings, game build "
    .. (type(data) == "table" and data.build and tostring(data.build) or "?")
    .. ". The vendor is the final word.")

  buildCard()
  if settings().cardHidden then card:Hide() end

  window:SetScript("OnShow", function() selectTab(currentTab) end)
  window:SetScript("OnEvent", refreshSoon)
  for _, event in ipairs({ "CURRENCY_DISPLAY_UPDATE", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED",
    "UPDATE_FACTION", "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" }) do
    pcall(window.RegisterEvent, window, event)
  end

  -- Escape closes it.
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "WarkitWindow") end
  window:Hide()
end

-- Called by the /warkit show command.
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

-- Shows the panel as the given side ("horde" or "alliance"), or as the
-- character's own side again with anything else. For checking the look only.
function Warkit_PreviewSide(name)
  name = type(name) == "string" and name:lower() or ""
  previewSide = name == "horde" and "Horde" or name == "alliance" and "Alliance" or nil
  say(previewSide and ("showing the panel as " .. previewSide .. ". /warkit side off ends it.") or "showing the panel as your own side.")
  if not window and not pcall(build) then return end
  if window and not window:IsShown() then window:Show() else pcall(refresh) end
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
