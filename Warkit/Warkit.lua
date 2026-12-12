-- Warkit: saves honor, reputation, PvP tokens, gear and bags to
-- SavedVariables (WarkitDB[full name]) so a script can read them
-- outside the game. Every client call is guarded: this file must never throw.

local ADDON = "Warkit"
local VERSION = "1.2.0"
local MIN_SAVE_INTERVAL = 5   -- seconds between two saves
local EVENT_DELAY = 0.5       -- lets a burst of events settle into one save

-- Items always reported, even at zero (WSG, AB, AV marks).
local MARK_ITEM_IDS = { 20558, 20559, 20560 }
-- Any other item whose name contains one of these (lower case) is reported too.
local MARK_NAME_PATTERNS = { "mark of honor" }
-- On WoW Forever honor is a currency, not a weekly rank standing.
local HONOR_CURRENCY_ID = 1792
local PVP_RANK_CURRENCY_ID = 3473
local PVP_RANK_FACTION_ID = 2800
local HONOR_CURRENCY_NAME = "Honor Points"

-- Battleground factions for the /warkit summary: faction id -> English name.
local BG_FACTIONS = {
  [729] = "Frostwolf Clan", [510] = "The Defilers", [889] = "Warsong Outriders",
  [2798] = "Darkspear Raiders", -- WoW Forever's own battleground faction
  [730] = "Stormpike Guard", [509] = "The League of Arathor", [890] = "Silverwing Sentinels",
}

local EVENTS = {
  "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_PVP_RANK_CHANGED", "HONOR_CURRENCY_UPDATE",
  "PLAYER_PVP_KILLS_CHANGED", "UPDATE_FACTION", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "BANKFRAME_OPENED",
  "BANKFRAME_CLOSED", "PLAYER_LOGOUT",
}

local bankOpen = false
local lastSave = 0            -- GetTime() of the last save
local dueAt = nil             -- GetTime() at which the pending save runs
local ignoreFactionUntil = 0  -- our own header expanding fires UPDATE_FACTION
local registered = {}

------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------

local function now()
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    if ok and type(t) == "number" then return t end
  end
  return 0
end

local function say(text)
  local line = "|cff33ff99Warkit|r: " .. tostring(text)
  if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
    pcall(DEFAULT_CHAT_FRAME.AddMessage, DEFAULT_CHAT_FRAME, line)
  elseif type(print) == "function" then
    pcall(print, line)
  end
end

-- Numbers, strings and booleans are kept; tables are copied (scalars only, two
-- levels deep); anything else becomes a string. nil stays nil.
local function clean(value, depth)
  local kind = type(value)
  if kind == "number" then
    if value ~= value or value == math.huge or value == -math.huge then return tostring(value) end
    return value
  end
  if kind == "string" or kind == "boolean" or kind == "nil" then return value end
  if kind == "table" then
    depth = depth or 0
    if depth >= 2 then return "<table>" end
    local out = {}
    local ok = pcall(function()
      for k, v in pairs(value) do
        local kk = type(k)
        if kk == "string" or kk == "number" then out[k] = clean(v, depth + 1) end
      end
    end)
    if not ok then return "<table>" end
    return out
  end
  return "<" .. kind .. ">"
end

local function gather(ok, ...)
  if not ok then return false, nil, 0 end
  local n = select("#", ...)
  local values = { ... }
  local out = {}
  for i = 1, n do
    local v = clean(values[i])
    if v == nil then v = "nil" end -- keeps the list dense, so it saves as a plain array
    out[i] = v
  end
  return true, out, n
end

-- Calls fn(...) safely. Returns ok, list of returns (nil written as "nil"), count.
local function call(fn, ...)
  if type(fn) ~= "function" then return false, nil, 0 end
  return gather(pcall(fn, ...))
end

-- First return of fn(...), or nil.
local function first(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, ...)
  if ok then return value end
  return nil
end

local function num(value)
  if value == "nil" then return nil end
  return tonumber(value)
end

-- Looks up "Name" or "Namespace.Name" in the global table.
local function resolve(path)
  local a, b = string.match(path, "^([%w_]+)%.([%w_]+)$")
  if a then
    local space = _G[a]
    if type(space) ~= "table" then return nil end
    local fn = space[b]
    return type(fn) == "function" and fn or nil
  end
  local fn = _G[path]
  return type(fn) == "function" and fn or nil
end

------------------------------------------------------------------------------
-- Honor and rank
------------------------------------------------------------------------------

-- name, argument
local HONOR_CALLS = {
  { "GetPVPLifetimeStats" }, { "GetPVPSessionStats" }, { "GetPVPYesterdayStats" },
  { "GetPVPThisWeekStats" }, { "GetPVPLastWeekStats" }, { "UnitPVPRank", "player" },
  { "GetPVPRankProgress" }, { "GetHonorCurrency" }, { "UnitHonor", "player" },
  { "UnitHonorMax", "player" }, { "UnitHonorLevel", "player" }, { "UnitPVPName", "player" },
}

-- Only checked for existence (recorded under api_available).
local OTHER_APIS = {
  "GetPVPRankInfo", "GetNumFactions", "GetFactionInfo", "ExpandFactionHeader", "CollapseFactionHeader",
  "C_Reputation.GetNumFactions", "C_Reputation.GetFactionDataByIndex", "C_Reputation.ExpandFactionHeader",
  "C_Reputation.CollapseFactionHeader", "GetCurrencyListSize", "GetCurrencyListInfo",
  "C_CurrencyInfo.GetCurrencyListSize", "C_CurrencyInfo.GetCurrencyListInfo",
  "GetItemCount", "C_Item.GetItemCount", "GetContainerNumSlots", "C_Container.GetContainerNumSlots",
}

-- Returns honor (named fields), honor_raw (untouched returns), api_available.
-- The named fields assume the Classic Era meaning of each return; honor_raw
-- holds the truth if the game reports something else.
local function scanHonor()
  local honor, raw, available = {}, {}, {}

  for _, entry in ipairs(HONOR_CALLS) do
    local name = entry[1]
    local fn = resolve(name)
    available[name] = fn ~= nil
    if fn then
      local ok, values
      if entry[2] then ok, values = call(fn, entry[2]) else ok, values = call(fn) end
      if ok then raw[name] = values else raw[name] = { "error" } end
    end
  end
  for _, name in ipairs(OTHER_APIS) do available[name] = resolve(name) ~= nil end

  local function ret(name)
    local r = raw[name]
    if type(r) ~= "table" or r[1] == "error" then return nil end
    return r
  end

  local r = ret("GetPVPLifetimeStats")
  if r then
    honor.lifetime_hk, honor.lifetime_dk, honor.lifetime_highest_rank = num(r[1]), num(r[2]), num(r[3])
  end
  r = ret("GetPVPSessionStats")
  if r then honor.session_hk, honor.session_dk = num(r[1]), num(r[2]) end
  r = ret("GetPVPYesterdayStats")
  if r then
    honor.yesterday_hk = num(r[1])
    if #r >= 3 then honor.yesterday_dk, honor.yesterday_honor = num(r[2]), num(r[3])
    else honor.yesterday_honor = num(r[2]) end
  end
  r = ret("GetPVPThisWeekStats")
  if r then honor.this_week_hk, honor.this_week_honor = num(r[1]), num(r[2]) end
  r = ret("GetPVPLastWeekStats")
  if r then
    honor.last_week_hk = num(r[1])
    if #r >= 4 then
      honor.last_week_dk, honor.last_week_honor, honor.last_week_standing = num(r[2]), num(r[3]), num(r[4])
    else
      honor.last_week_honor, honor.last_week_standing = num(r[2]), num(r[3])
    end
  end
  r = ret("GetPVPRankProgress")
  if r then honor.rank_progress = num(r[1]) end
  r = ret("GetHonorCurrency")
  if r then honor.honor_currency = num(r[1]) end
  r = ret("UnitHonor")
  if r then honor.unit_honor = num(r[1]) end
  r = ret("UnitHonorMax")
  if r then honor.unit_honor_max = num(r[1]) end
  r = ret("UnitHonorLevel")
  if r then honor.honor_level = num(r[1]) end
  r = ret("UnitPVPName")
  if r and type(r[1]) == "string" and r[1] ~= "nil" then honor.pvp_name = r[1] end

  r = ret("UnitPVPRank")
  local rank = r and num(r[1]) or nil
  honor.rank_id = rank
  local rankInfo = resolve("GetPVPRankInfo")
  if rankInfo and rank then
    local ok, values = call(rankInfo, rank, "player")
    if not ok then ok, values = call(rankInfo, rank) end
    if ok then
      raw.GetPVPRankInfo = values
      if type(values[1]) == "string" and values[1] ~= "nil" then honor.rank_name = values[1] end
      honor.rank_number = num(values[2])
    else
      raw.GetPVPRankInfo = { "error" }
    end
  end

  -- This client has no UnitPVPRank: the rank is the hidden currency
  -- "Renown - PvP Rank" (0 to 14), mirrored as the renown of a major faction.
  local currencyInfo = resolve("C_CurrencyInfo.GetCurrencyInfo")
  available["C_CurrencyInfo.GetCurrencyInfo"] = currencyInfo ~= nil
  if currencyInfo then
    local ok, values = call(currencyInfo, PVP_RANK_CURRENCY_ID)
    local info = ok and values[1] or nil
    if type(info) == "table" then
      raw.pvp_rank_currency = { num(info.quantity), num(info.maxQuantity), tostring(info.name) }
      honor.rank_currency = num(info.quantity)
    end
  end
  local progression = resolve("C_MajorFactions.GetMajorFactionProgressionInfo")
  local factionData = resolve("C_MajorFactions.GetMajorFactionData")
  available["C_MajorFactions.GetMajorFactionProgressionInfo"] = progression ~= nil
  available["C_MajorFactions.GetMajorFactionData"] = factionData ~= nil
  for _, majorFaction in ipairs({ progression or false, factionData or false }) do
    if majorFaction and not honor.rank_renown then
    local ok, values = call(majorFaction, PVP_RANK_FACTION_ID)
    local info = ok and values[1] or nil
    if type(info) == "table" then
      raw.pvp_rank_faction = {
        num(info.renownLevel), num(info.renownReputationEarned), num(info.renownLevelThreshold), tostring(info.name),
      }
      honor.rank_renown = num(info.renownLevel)
      honor.rank_points = num(info.renownReputationEarned)
      honor.rank_points_needed = num(info.renownLevelThreshold)
    end
    end
  end
  if not honor.rank_number then honor.rank_number = honor.rank_currency or honor.rank_renown end

  return honor, raw, available
end

------------------------------------------------------------------------------
-- Reputation
------------------------------------------------------------------------------

-- One row per line of the reputation list, from whichever API the client has.
local function factionApi()
  local C = type(C_Reputation) == "table" and C_Reputation or nil

  if type(GetNumFactions) == "function" and type(GetFactionInfo) == "function" then
    return {
      name = "GetFactionInfo",
      count = function() return tonumber(first(GetNumFactions)) or 0 end,
      row = function(i)
        local ok, v = call(GetFactionInfo, i)
        if not ok or type(v[1]) ~= "string" or v[1] == "nil" then return nil end
        return {
          name = v[1], standing_id = num(v[3]), barMin = num(v[4]), barMax = num(v[5]), barValue = num(v[6]),
          isHeader = v[9] == true or v[9] == 1, isCollapsed = v[10] == true or v[10] == 1,
          faction_id = num(v[14]),
        }
      end,
      expand = type(ExpandFactionHeader) == "function" and ExpandFactionHeader or (C and C.ExpandFactionHeader),
      collapse = type(CollapseFactionHeader) == "function" and CollapseFactionHeader or (C and C.CollapseFactionHeader),
    }
  end

  if C and type(C.GetNumFactions) == "function" and type(C.GetFactionDataByIndex) == "function" then
    return {
      name = "C_Reputation.GetFactionDataByIndex",
      count = function() return tonumber(first(C.GetNumFactions)) or 0 end,
      row = function(i)
        local d = first(C.GetFactionDataByIndex, i)
        if type(d) ~= "table" or type(d.name) ~= "string" then return nil end
        return {
          name = d.name, standing_id = tonumber(d.reaction), barMin = tonumber(d.currentReactionThreshold),
          barMax = tonumber(d.nextReactionThreshold), barValue = tonumber(d.currentStanding),
          isHeader = d.isHeader == true, isCollapsed = d.isCollapsed == true,
          faction_id = tonumber(d.factionID),
        }
      end,
      expand = C.ExpandFactionHeader,
      collapse = C.CollapseFactionHeader,
    }
  end
  return nil
end

-- Returns the list of faction rows and the name of the API used.
local function scanReputation()
  local api = factionApi()
  if not api then return {}, "none" end

  -- Open collapsed headers so their factions are listed.
  local wasCollapsed, anyCollapsed = {}, false
  if type(api.expand) == "function" then
    local i, guard = 1, 0
    while i <= api.count() and guard < 2000 do
      guard = guard + 1
      local row = api.row(i)
      if row and row.isHeader and row.isCollapsed then
        wasCollapsed[row.name] = true
        anyCollapsed = true
        pcall(api.expand, i)
      end
      i = i + 1
    end
  end

  local list, header = {}, nil
  local total = math.min(api.count(), 2000)
  for i = 1, total do
    local row = api.row(i)
    if row then
      local standing = row.standing_id and _G["FACTION_STANDING_LABEL" .. row.standing_id] or nil
      if row.isHeader then header = row.name end
      list[#list + 1] = {
        name = row.name,
        faction_id = row.faction_id,
        standing_id = row.standing_id,
        standing = type(standing) == "string" and standing or nil,
        barMin = row.barMin,
        barMax = row.barMax,
        barValue = row.barValue,
        isHeader = row.isHeader and true or false,
        header = (not row.isHeader) and header or nil,
      }
    end
  end

  -- Put the headers back the way the player had them, bottom up so the
  -- indexes above stay valid.
  if anyCollapsed then
    ignoreFactionUntil = now() + 2
    if type(api.collapse) == "function" then
      for i = math.min(api.count(), 2000), 1, -1 do
        local row = api.row(i)
        if row and row.isHeader and wasCollapsed[row.name] and not row.isCollapsed then
          pcall(api.collapse, i)
        end
      end
    end
  end

  return list, api.name
end

------------------------------------------------------------------------------
-- Marks of Honor
------------------------------------------------------------------------------

local function isMarkName(name)
  if type(name) ~= "string" then return false end
  local lower = string.lower(name)
  for _, pattern in ipairs(MARK_NAME_PATTERNS) do
    if string.find(lower, pattern, 1, true) then return true end
  end
  return false
end

local function isMarkId(id)
  for _, known in ipairs(MARK_ITEM_IDS) do
    if known == id then return true end
  end
  return false
end

local function itemName(id)
  local getInfo = (type(C_Item) == "table" and C_Item.GetItemInfo) or GetItemInfo
  local name = first(getInfo, id)
  if type(name) == "string" and name ~= "" then return name end
  if type(C_Item) == "table" then
    name = first(C_Item.GetItemNameByID, id)
    if type(name) == "string" and name ~= "" then return name end
  end
  return nil
end

-- Reads one container slot. Returns id, count, link, name, quality (nil id
-- for an empty slot) from whichever container API the client has.
local function readSlot(bag, slot)
  local C = type(C_Container) == "table" and C_Container or nil
  local getInfo = (C and C.GetContainerItemInfo) or GetContainerItemInfo
  local getLink = (C and C.GetContainerItemLink) or GetContainerItemLink
  local getId = (C and C.GetContainerItemID) or GetContainerItemID

  local id, count, link, name, quality
  if type(getInfo) == "function" then
    local ok, a, b, _, d = pcall(getInfo, bag, slot)
    if ok then
      if type(a) == "table" then
        id, count, link, name = tonumber(a.itemID), tonumber(a.stackCount), a.hyperlink, a.itemName
        quality = tonumber(a.quality)
      elseif a ~= nil then
        count, quality = tonumber(b), tonumber(d) -- old form: texture, count, locked, quality, ...
      end
    end
  end
  if not link then link = first(getLink, bag, slot) end
  if type(link) ~= "string" then link = nil end
  if not id then id = tonumber(first(getId, bag, slot)) end
  if not id and link then id = tonumber(string.match(link, "item:(%d+)")) end
  if not id then return nil end
  if type(name) ~= "string" and link then name = string.match(link, "%[(.-)%]") end
  if type(name) ~= "string" or name == "" then name = itemName(id) end
  return id, count or 1, link, name, quality
end

local function containerSlots(bag)
  local getSlots = (type(C_Container) == "table" and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  return math.min(tonumber(first(getSlots, bag)) or 0, 400)
end

-- Adds the marks found in one container to found[itemId] = { name, count }.
local function scanContainer(bag, found)
  for slot = 1, containerSlots(bag) do
    local id, count, _, name = readSlot(bag, slot)
    if id and (isMarkId(id) or isMarkName(name)) then
      local entry = found[id]
      if not entry then
        entry = { name = name, count = 0 }
        found[id] = entry
      end
      if not entry.name then entry.name = name end
      entry.count = entry.count + count
    end
  end
end

local function bagContainers()
  local list = {}
  local last = tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or tonumber(NUM_BAG_SLOTS) or 4
  for bag = 0, last do list[#list + 1] = bag end
  return list
end

local function bankContainers()
  local list, seen = {}, {}
  local function add(bag)
    bag = tonumber(bag)
    if bag and not seen[bag] then
      seen[bag] = true
      list[#list + 1] = bag
    end
  end
  add(tonumber(BANK_CONTAINER) or -1)
  local firstBag = (tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or tonumber(NUM_BAG_SLOTS) or 4) + 1
  for bag = firstBag, firstBag + (tonumber(NUM_BANKBAGSLOTS) or 7) - 1 do add(bag) end
  add(REAGENTBANK_CONTAINER)
  -- Newer clients: the bank is a set of tabs.
  if type(Enum) == "table" and type(Enum.BagIndex) == "table" then
    pcall(function()
      for key, bag in pairs(Enum.BagIndex) do
        if type(key) == "string" and string.find(key, "^CharacterBankTab") then add(bag) end
      end
    end)
  end
  return list
end

-- Returns the list of mark rows and whether the bank was read this time.
-- previous is the list saved last time: its bank counts are kept while the
-- bank is closed.
local function scanMarks(previous)
  local inBags, inBank = {}, {}
  for _, bag in ipairs(bagContainers()) do pcall(scanContainer, bag, inBags) end
  local bankRead = false
  if bankOpen then
    for _, bag in ipairs(bankContainers()) do pcall(scanContainer, bag, inBank) end
    bankRead = true
  end

  local rows = {}
  local function row(id)
    id = tonumber(id)
    if not id then return nil end
    if not rows[id] then rows[id] = { item_id = id, bags = 0 } end
    return rows[id]
  end
  for _, id in ipairs(MARK_ITEM_IDS) do row(id) end
  if type(previous) == "table" then
    for _, old in pairs(previous) do
      if type(old) == "table" then
        local r = row(old.item_id)
        if r then
          if type(old.name) == "string" then r.name = old.name end
          if not bankRead then r.bank = tonumber(old.bank) end
        end
      end
    end
  end
  for id, entry in pairs(inBags) do
    local r = row(id)
    r.bags = entry.count
    r.name = entry.name or r.name
  end
  if bankRead then
    for _, r in pairs(rows) do r.bank = 0 end
    for id, entry in pairs(inBank) do
      local r = row(id)
      r.bank = entry.count
      r.name = entry.name or r.name
    end
  end

  -- The client's own counter, as a cross-check (with_bank works on some
  -- clients even while the bank is closed).
  local getCount = (type(C_Item) == "table" and C_Item.GetItemCount) or GetItemCount
  local list = {}
  for id, r in pairs(rows) do
    if not r.name then r.name = itemName(id) end
    r.api_count = tonumber(first(getCount, id))
    r.api_count_with_bank = tonumber(first(getCount, id, true))
    list[#list + 1] = r
  end
  table.sort(list, function(a, b) return a.item_id < b.item_id end)
  return list, bankRead
end

------------------------------------------------------------------------------
-- Equipped gear and bag contents
------------------------------------------------------------------------------

local GEAR_SLOTS = {
  "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands",
  "Finger1", "Finger2", "Trinket1", "Trinket2", "Back", "MainHand", "OffHand", "Ranged", "Tabard",
}

-- Fills an item row with what the client knows about the item. Fields the
-- client has not loaded yet stay missing and appear on a later save.
local function describeItem(row, link)
  local subject = link or row.item_id
  if type(link) == "string" then
    -- "item:id:enchant:gem:..." without the colour codes: enchants and gems for a script
    row.item_string = string.match(link, "(item:[%-%d:]+)")
  end
  local getInfo = (type(C_Item) == "table" and C_Item.GetItemInfo) or GetItemInfo
  if type(getInfo) == "function" then
    local ok, name, _, quality, baseLevel, minLevel, itemType, subType, _, equipLoc = pcall(getInfo, subject)
    if ok and name then
      if type(row.name) ~= "string" and type(name) == "string" then row.name = name end
      row.quality = row.quality or tonumber(quality)
      row.item_level = tonumber(baseLevel)
      row.required_level = tonumber(minLevel)
      row.item_type = type(itemType) == "string" and itemType or nil
      row.item_subtype = type(subType) == "string" and subType or nil
      row.equip_slot = (type(equipLoc) == "string" and equipLoc ~= "") and equipLoc or nil
    end
  end
  -- The level as shown on the tooltip, where the client can tell it.
  local detailed = (type(C_Item) == "table" and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
  local shown = tonumber(first(detailed, subject))
  if shown and shown > 0 then row.item_level = shown end
  return row
end

-- One row per equipped item, in slot order. Empty slots are left out.
local function scanGear()
  local list = {}
  for slot, slotName in ipairs(GEAR_SLOTS) do
    local link = first(GetInventoryItemLink, "player", slot)
    if type(link) ~= "string" then link = nil end
    local id = tonumber(first(GetInventoryItemID, "player", slot))
    if not id and link then id = tonumber(string.match(link, "item:(%d+)")) end
    if id then
      local row = { slot = slot, slot_name = slotName, item_id = id }
      if link then row.name = string.match(link, "%[(.-)%]") end
      row.quality = tonumber(first(GetInventoryItemQuality, "player", slot))
      list[#list + 1] = describeItem(row, link)
    end
  end
  return list
end

-- One row per filled bag slot, plus the total and free slot counts.
local function scanBags()
  local list, total, free = {}, 0, 0
  for _, bag in ipairs(bagContainers()) do
    local slots = containerSlots(bag)
    total = total + slots
    for slot = 1, slots do
      local id, count, link, name, quality = readSlot(bag, slot)
      if id then
        local row = { bag = bag, slot = slot, item_id = id, count = count, name = name, quality = quality }
        list[#list + 1] = describeItem(row, link)
      else
        free = free + 1
      end
    end
  end
  return list, total, free
end

------------------------------------------------------------------------------
-- Currencies
------------------------------------------------------------------------------

local function scanCurrencies()
  local C = type(C_CurrencyInfo) == "table" and C_CurrencyInfo or nil
  local getSize = (C and C.GetCurrencyListSize) or GetCurrencyListSize
  local getInfo = (C and C.GetCurrencyListInfo) or GetCurrencyListInfo
  local expand = (C and C.ExpandCurrencyList) or ExpandCurrencyList
  local getLink = (C and C.GetCurrencyListLink) or GetCurrencyListLink
  if type(getSize) ~= "function" or type(getInfo) ~= "function" then return {}, "none" end

  local function size() return math.min(tonumber(first(getSize)) or 0, 1000) end
  -- Both forms end up as one flat row.
  local function read(i)
    local ok, a, b, c, d, e, f, g, h = pcall(getInfo, i)
    if not ok or a == nil then return nil end
    if type(a) == "table" then
      local row = clean(a)
      if type(row) ~= "table" then return nil end
      row.expanded = a.isHeaderExpanded
      return row
    end
    return {
      name = clean(a), isHeader = b and true or false, expanded = c and true or false,
      isUnused = d and true or false, isWatched = e and true or false, quantity = tonumber(f),
      icon = clean(g), maxQuantity = tonumber(h),
    }
  end

  local wasCollapsed, anyCollapsed = {}, false
  if type(expand) == "function" then
    local i, guard = 1, 0
    while i <= size() and guard < 1000 do
      guard = guard + 1
      local row = read(i)
      if row and row.isHeader and row.expanded == false and type(row.name) == "string" then
        wasCollapsed[row.name] = true
        anyCollapsed = true
        if not pcall(expand, i, true) then pcall(expand, i, 1) end
      end
      i = i + 1
    end
  end

  local list = {}
  for i = 1, size() do
    local row = read(i)
    if row then
      row.expanded = nil
      row.index = i
      if not row.currencyID then
        local link = first(getLink, i)
        if type(link) == "string" then row.currencyID = tonumber(string.match(link, "currency:(%d+)")) end
      end
      list[#list + 1] = row
    end
  end

  if anyCollapsed then
    for i = size(), 1, -1 do
      local row = read(i)
      if row and row.isHeader and row.expanded ~= false and wasCollapsed[row.name] then
        if not pcall(expand, i, false) then pcall(expand, i, 0) end
      end
    end
  end

  return list, (C and C.GetCurrencyListInfo) and "C_CurrencyInfo.GetCurrencyListInfo" or "GetCurrencyListInfo"
end

------------------------------------------------------------------------------
-- Saving
------------------------------------------------------------------------------

local function text(value)
  if type(value) == "string" and value ~= "" then return value end
  return nil
end

-- On WoW Forever a character has a name and a surname; the surname is the
-- second value of UnitFullName (the client reports no realm name at all).
local function surname()
  if type(UnitFullName) ~= "function" then return nil end
  local ok, _, second = pcall(UnitFullName, "player")
  if ok then return text(second) end
  return nil
end

-- Returns the saved record (or nil), its key (the full name), name, surname.
local function currentRecord()
  local name = first(UnitName, "player")
  if type(name) ~= "string" or name == "" then return nil end
  local last = surname()
  local key = last and (name .. " " .. last) or name
  if type(WarkitDB) ~= "table" then return nil, key, name, last end
  local record = WarkitDB[key]
  if type(record) ~= "table" then return nil, key, name, last end
  return record, key, name, last
end

local function save(reason)
  local previous, key, name, last = currentRecord()
  if not key or not name then return false, "the character name is not available yet" end
  previous = previous or {}

  local errors = {}
  local record = {
    addon_version = VERSION,
    reason = reason,
    name = name,
    surname = last,
    full_name = key,
    guid = text(first(UnitGUID, "player")),
    updated_at = tonumber(first(time)),
    updated_at_text = first(date, "%Y-%m-%d %H:%M:%S"),
  }

  local className, classToken = nil, nil
  if type(UnitClass) == "function" then
    local ok, a, b = pcall(UnitClass, "player")
    if ok then className, classToken = a, b end
  end
  record.class = type(className) == "string" and className or nil
  record.class_token = type(classToken) == "string" and classToken or nil
  record.level = tonumber(first(UnitLevel, "player"))
  local faction = first(UnitFactionGroup, "player")
  record.faction = type(faction) == "string" and faction or nil

  -- A part that fails keeps what was saved last time and is named in errors.
  local ok, a, b, c = pcall(scanHonor)
  if ok then
    record.honor, record.honor_raw, record.api_available = a, b, c
  else
    errors[#errors + 1] = "honor: " .. tostring(a)
    record.honor, record.honor_raw, record.api_available = previous.honor, previous.honor_raw, previous.api_available
  end

  ok, a, b = pcall(scanReputation)
  if ok then
    record.reputation, record.reputation_api = a, b
  else
    errors[#errors + 1] = "reputation: " .. tostring(a)
    record.reputation, record.reputation_api = previous.reputation, previous.reputation_api
  end

  ok, a, b = pcall(scanMarks, previous.marks)
  if ok then
    record.marks = a
    if b then
      record.marks_bank_updated_at = record.updated_at
      record.marks_bank_updated_at_text = record.updated_at_text
    else
      record.marks_bank_updated_at = previous.marks_bank_updated_at
      record.marks_bank_updated_at_text = previous.marks_bank_updated_at_text
    end
  else
    errors[#errors + 1] = "marks: " .. tostring(a)
    record.marks = previous.marks
    record.marks_bank_updated_at = previous.marks_bank_updated_at
    record.marks_bank_updated_at_text = previous.marks_bank_updated_at_text
  end

  ok, a = pcall(scanGear)
  if ok then
    record.gear = a
  else
    errors[#errors + 1] = "gear: " .. tostring(a)
    record.gear = previous.gear
  end

  ok, a, b, c = pcall(scanBags)
  if ok then
    record.bags, record.bag_slots, record.bag_slots_free = a, b, c
  else
    errors[#errors + 1] = "bags: " .. tostring(a)
    record.bags, record.bag_slots, record.bag_slots_free = previous.bags, previous.bag_slots, previous.bag_slots_free
  end

  ok, a, b = pcall(scanCurrencies)
  if ok then
    record.currencies, record.currencies_api = a, b
  else
    errors[#errors + 1] = "currencies: " .. tostring(a)
    record.currencies, record.currencies_api = previous.currencies, previous.currencies_api
  end

  -- Honor held as a currency, copied next to the other honor numbers.
  if type(record.honor) == "table" and type(record.currencies) == "table" then
    for _, row in ipairs(record.currencies) do
      if type(row) == "table" and not row.isHeader
        and (row.currencyID == HONOR_CURRENCY_ID or row.name == HONOR_CURRENCY_NAME) then
        record.honor.honor_points = tonumber(row.quantity)
        record.honor.honor_points_max = tonumber(row.maxQuantity)
      end
    end
  end

  record.events_registered = table.concat(registered, ",")
  record.errors = #errors > 0 and table.concat(errors, " | ") or nil

  if type(WarkitDB) ~= "table" then WarkitDB = {} end
  WarkitDB[key] = record
  lastSave = now()
  return true, record
end

-- Returns saved, record; when not saved, the second value says why.
local function safeSave(reason)
  local ok, saved, record = pcall(save, reason)
  if ok then return saved, record end
  return false, "error: " .. tostring(saved)
end

------------------------------------------------------------------------------
-- Events and throttling
------------------------------------------------------------------------------

local frame = CreateFrame("Frame")
local pendingReason = nil

local function onUpdate()
  if not dueAt or now() < dueAt then return end
  dueAt = nil
  pcall(frame.SetScript, frame, "OnUpdate", nil)
  local reason = pendingReason
  pendingReason = nil
  safeSave(reason or "event")
end

local function requestSave(reason)
  pendingReason = pendingReason or reason
  if dueAt then return end
  local t = now()
  local wait = EVENT_DELAY
  local sinceLast = t - lastSave
  if lastSave > 0 and sinceLast < MIN_SAVE_INTERVAL then wait = math.max(wait, MIN_SAVE_INTERVAL - sinceLast) end
  dueAt = t + wait
  pcall(frame.SetScript, frame, "OnUpdate", onUpdate)
end

local function onEvent(_, event)
  if event == "BANKFRAME_OPENED" then
    bankOpen = true
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen = false
    return
  elseif event == "PLAYER_LOGOUT" then
    safeSave(event) -- no timer runs after this: save now
    return
  elseif event == "UPDATE_FACTION" and now() < ignoreFactionUntil then
    return -- caused by our own header expanding
  end
  requestSave(event)
end

frame:SetScript("OnEvent", function(...)
  pcall(onEvent, ...)
end)

-- An unknown event name is an error on some clients: register one by one.
for _, event in ipairs(EVENTS) do
  if pcall(frame.RegisterEvent, frame, event) then registered[#registered + 1] = event end
end

------------------------------------------------------------------------------
-- /warkit
------------------------------------------------------------------------------

local function show(value)
  if value == nil then return "?" end
  return tostring(value)
end

local function summary(record)
  if type(record) ~= "table" then
    say("nothing saved yet for this character.")
    return
  end
  local honor = type(record.honor) == "table" and record.honor or {}
  say(show(record.full_name or record.name) .. ", saved " .. show(record.updated_at_text))

  -- Only what this client reports is shown.
  if honor.rank_name or honor.rank_number then
    local rank = honor.rank_name or "?"
    if honor.rank_number then rank = rank .. " (rank " .. honor.rank_number .. ")" end
    if type(honor.rank_progress) == "number" then
      rank = rank .. ", " .. string.format("%.1f", honor.rank_progress * 100) .. "% to next"
    end
    say("Rank: " .. rank)
  elseif honor.pvp_name then
    say("Title: " .. honor.pvp_name)
  end
  if honor.honor_points then
    local line = "Honor Points: " .. honor.honor_points
    if honor.honor_points_max and honor.honor_points_max > 0 then line = line .. "/" .. honor.honor_points_max end
    say(line)
  end
  if honor.this_week_hk or honor.this_week_honor then
    say("This week: " .. show(honor.this_week_hk) .. " HK, " .. show(honor.this_week_honor) .. " honor")
  end
  say("Kills: " .. show(honor.session_hk) .. " this session, " .. show(honor.yesterday_hk) .. " yesterday, "
    .. show(honor.lifetime_hk) .. " lifetime")

  local shown = 0
  if type(record.reputation) == "table" then
    for _, row in ipairs(record.reputation) do
      if type(row) == "table" and not row.isHeader then
        local isBg = row.faction_id and BG_FACTIONS[row.faction_id]
        if not isBg then
          for _, bgName in pairs(BG_FACTIONS) do
            if row.name == bgName then isBg = true end
          end
        end
        if isBg then
          local line = show(row.name) .. ": " .. show(row.standing or row.standing_id)
          if type(row.barValue) == "number" and type(row.barMin) == "number" and type(row.barMax) == "number" then
            line = line .. " " .. (row.barValue - row.barMin) .. "/" .. (row.barMax - row.barMin)
          end
          say(line)
          shown = shown + 1
        end
      end
    end
  end
  if shown == 0 then say("No battleground reputations found.") end

  if type(record.marks) == "table" then
    local parts = {}
    for _, row in ipairs(record.marks) do
      if type(row) == "table" then
        local text = show(row.name or row.item_id) .. " " .. show(row.bags)
        if row.bank then text = text .. " (+" .. row.bank .. " bank)" end
        parts[#parts + 1] = text
      end
    end
    if #parts > 0 then say("Marks: " .. table.concat(parts, ", ")) end
  end
  if type(record.gear) == "table" then
    local sum, counted = 0, 0
    for _, row in ipairs(record.gear) do
      -- shirt and tabard do not count toward the average
      if type(row) == "table" and type(row.item_level) == "number" and row.slot ~= 4 and row.slot ~= 19 then
        sum, counted = sum + row.item_level, counted + 1
      end
    end
    local line = "Gear: " .. #record.gear .. " items"
    if counted > 0 then line = line .. ", average item level " .. string.format("%.1f", sum / counted) end
    say(line)
  end
  if type(record.bags) == "table" then
    say("Bags: " .. #record.bags .. " stacks, " .. show(record.bag_slots_free) .. " of " .. show(record.bag_slots)
      .. " slots free")
  end
  if record.errors then say("Errors in the last save: " .. tostring(record.errors)) end
end

local function slash(message)
  local command = string.match(string.lower(tostring(message or "")), "^%s*(%S*)") or ""
  if command == "dump" or command == "save" then
    local saved, record = safeSave("manual")
    if saved and type(record) == "table" then
      local reps = type(record.reputation) == "table" and #record.reputation or 0
      say("saved (" .. reps .. " reputation rows). It reaches the file on /reload or logout.")
      if record.errors then say("Errors: " .. tostring(record.errors)) end
    else
      say("could not save - " .. tostring(record))
    end
  elseif command == "" then
    local record = currentRecord()
    if not record then
      local saved, fresh = safeSave("manual")
      if not saved then
        say("could not save - " .. tostring(fresh))
        return
      end
      record = fresh
    end
    summary(record)
  elseif command == "show" or command == "ui" or command == "gear" then
    local toggle = _G.Warkit_ToggleWindow
    if type(toggle) == "function" then toggle() else say("the Warkit window did not load.") end
  elseif command == "side" then
    -- Look check: shows the panel as the other faction would see it.
    local preview = _G.Warkit_PreviewSide
    local name = string.match(string.lower(tostring(message or "")), "^%s*%S+%s+(%S+)") or ""
    if type(preview) == "function" then preview(name) else say("the Warkit window did not load.") end
  elseif command == "minimap" then
    local toggle = _G.Warkit_ToggleMinimapButton
    if type(toggle) == "function" then toggle() else say("the minimap button did not load.") end
  else
    say("/warkit - summary; /warkit minimap - show or hide the minimap button; /warkit show - gear window; /warkit dump - save now. /wk works too.")
  end
end

SLASH_WARKIT1 = "/warkit"
SLASH_WARKIT2 = "/wk"
-- Only our own key is added: SlashCmdList itself is never replaced.
if type(SlashCmdList) == "table" then
  SlashCmdList.WARKIT = function(message)
    local ok, err = pcall(slash, message)
    if not ok then say("error: " .. tostring(err)) end
  end
end
