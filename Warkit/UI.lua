-- Warkit: the in-game progression window (/warkit show).
--
-- Lists, slot by slot, the PvP rewards from Data.lua that this character can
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
  { label = "Head", inv = { 1 }, equip = { 1 } },
  { label = "Neck", inv = { 2 }, equip = { 2 } },
  { label = "Shoulder", inv = { 3 }, equip = { 3 } },
  { label = "Back", inv = { 16 }, equip = { 15 } },
  { label = "Chest", inv = { 5 }, equip = { 5 } },
  { label = "Wrist", inv = { 9 }, equip = { 9 } },
  { label = "Hands", inv = { 10 }, equip = { 10 } },
  { label = "Waist", inv = { 6 }, equip = { 6 } },
  { label = "Legs", inv = { 7 }, equip = { 7 } },
  { label = "Feet", inv = { 8 }, equip = { 8 } },
  { label = "Ring", inv = { 11 }, equip = { 11, 12 } },
  { label = "Trinket", inv = { 12 }, equip = { 13, 14 } },
  { label = "Weapon", inv = { 13, 21, 17 }, equip = { 16 } },
  { label = "Off hand", inv = { 22, 14, 23 }, equip = { 17 } },
  { label = "Ranged", inv = { 15, 26, 25, 28 }, equip = { 18 } },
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

local STANDING_NAMES = { [4] = "Neutral", [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted" }
local BG_NAMES = { WSG = "Warsong Gulch", AB = "Arathi Basin", AV = "Alterac Valley", DI = "Darkspear Islands" }
local MARK_ORDER = { "WSG", "AB", "AV", "DI" }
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

-- Returns costText, needText (nil when nothing is missing), standingUnknown.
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

local function assess(item, data, state)
  local total = { honor = 0, gold = 0, marks = {} }
  local needs = {}
  local notes = {}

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

  if total.honor > state.honor then needs[#needs + 1] = number(total.honor - state.honor) .. " honor" end
  for _, key in ipairs(MARK_ORDER) do
    local want = total.marks[key]
    if want and want > (state.marks[key] or 0) then
      needs[#needs + 1] = (want - (state.marks[key] or 0)) .. " " .. key .. " marks"
    end
  end
  if total.gold > state.gold then needs[#needs + 1] = goldText(total.gold - state.gold) end
  if item.rank and item.rank > 0 then
    if not state.rank then
      needs[#needs + 1] = "rank " .. item.rank
    elseif state.rank < item.rank then
      needs[#needs + 1] = "rank " .. item.rank .. " (you: " .. state.rank .. ")"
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
    end
  end

  -- A battleground vendor item with no standing in the data: neither source
  -- says what it needs, so it is not called ready.
  local unknown = item.src == "rep" and not (faction and standing)

  local costText = table.concat(parts, " + ")
  if #notes > 0 then costText = costText .. "  (" .. table.concat(notes, ", ") .. ")" end
  if #needs == 0 then return costText, nil, unknown end
  return costText, table.concat(needs, ", "), unknown
end

-- Returns the lines to draw: { header = text } or { id, text, right }.
local function buildLines(state)
  local data = WarkitData
  local lines = {}
  if type(data) ~= "table" or type(data.items) ~= "table" then
    lines[1] = { header = "Reward data is missing (Data.lua did not load)." }
    return lines
  end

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

  for _, slot in ipairs(SLOTS) do
    -- Compare against the weakest equipped piece of the slot (rings, trinkets).
    local worst, names = nil, {}
    for _, equipSlot in ipairs(slot.equip) do
      local worn = state.equipped[equipSlot]
      local level = worn and worn.ilvl or 0
      if worst == nil or level < worst then worst = level end
      if worn then names[#names + 1] = worn.link .. " (" .. level .. ")" end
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

    lines[#lines + 1] = { header = slot.label .. ":  " .. (#names > 0 and table.concat(names, ", ") or "empty") }
    if #ids == 0 then
      lines[#lines + 1] = { text = "|cff808080nothing better from PvP|r" }
    end
    for i = 1, math.min(#ids, MAX_PER_SLOT) do
      local id = ids[i]
      local item = data.items[id]
      local ok, costText, needText, unknown = pcall(assess, item, data, state)
      if not ok then costText, needText, unknown = "?", nil, false end
      local color = QUALITY_COLORS[item.q or 1] or "ffffffff"
      local left = "|c" .. color .. tostring(item.name) .. "|r |cffaaaaaa" .. item.ilvl .. " (+" .. (item.ilvl - worst) .. ")|r  " .. tostring(costText)
      local right
      if needText then
        right = "|cffff6060need " .. needText .. (unknown and ", standing not known" or "") .. "|r"
      elseif unknown then
        right = "|cffffd100can afford; standing not known|r"
      else
        right = "|cff40ff40ready|r"
      end
      lines[#lines + 1] = { id = id, text = left, right = right }
    end
    if #ids > MAX_PER_SLOT then
      lines[#lines + 1] = { text = "|cff808080... and " .. (#ids - MAX_PER_SLOT) .. " lower ones|r" }
    end
  end
  return lines
end

------------------------------------------------------------------------------
-- The window
------------------------------------------------------------------------------

local window, content, summaryText
local rows = {}

local function summaryLine(state)
  local parts = { "Honor " .. number(state.honor or 0) }
  parts[#parts + 1] = "Rank " .. (state.rank and tostring(state.rank) or "?")
  for _, key in ipairs(MARK_ORDER) do
    parts[#parts + 1] = key .. " " .. (state.marks[key] or 0)
  end
  return table.concat(parts, "   ")
end

local function rowAt(index)
  local row = rows[index]
  if row then return row end
  row = CreateFrame("Button", nil, content)
  row:SetHeight(ROW_HEIGHT)
  row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
  row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
  row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.left:SetPoint("LEFT", row, "LEFT", 4, 0)
  row.left:SetJustifyH("LEFT")
  row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.right:SetPoint("RIGHT", row, "RIGHT", -4, 0)
  row.right:SetJustifyH("RIGHT")
  row.left:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
  if row.left.SetWordWrap then row.left:SetWordWrap(false) end
  row:SetScript("OnEnter", function(self)
    if not self.itemID or not GameTooltip then return end
    pcall(function()
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. self.itemID)
      GameTooltip:Show()
    end)
  end)
  row:SetScript("OnLeave", function()
    if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end
  end)
  rows[index] = row
  return row
end

local function refresh()
  if not window or not window:IsShown() then return end
  local ok, state = pcall(readState)
  if not ok or type(state) ~= "table" then return end
  summaryText:SetText(summaryLine(state))
  local built, lines = pcall(buildLines, state)
  if not built or type(lines) ~= "table" then lines = { { header = "Could not build the list: " .. tostring(lines) } } end

  for index, line in ipairs(lines) do
    local row = rowAt(index)
    row.itemID = line.id
    if line.header then
      row.left:SetText("|cffffd100" .. line.header .. "|r")
      row.right:SetText("")
    else
      row.left:SetText("    " .. tostring(line.text or ""))
      row.right:SetText(line.right or "")
    end
    row:Show()
  end
  for index = #lines + 1, #rows do rows[index]:Hide() end
  content:SetHeight(math.max(1, #lines * ROW_HEIGHT))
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
  local template = _G.BackdropTemplateMixin and "BackdropTemplate" or nil
  window = CreateFrame("Frame", "WarkitWindow", UIParent, template)
  window:SetSize(900, 560)
  window:SetPoint("CENTER")
  window:SetFrameStrata("HIGH")
  window:SetMovable(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", window.StopMovingOrSizing)
  window:SetClampedToScreen(true)
  if window.SetBackdrop then
    window:SetBackdrop({
      bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 14,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    window:SetBackdropColor(0.04, 0.04, 0.06, 0.94)
    window:SetBackdropBorderColor(0.4, 0.4, 0.45, 1)
  end

  local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", window, "TOPLEFT", 14, -12)
  title:SetText("Warkit")

  local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -2, -2)

  summaryText = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  summaryText:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)

  local credit = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  credit:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 14, 10)
  local data = WarkitData
  credit:SetText("Reward data: AllTheThings and the game client tables"
    .. (type(data) == "table" and data.build and (", build " .. tostring(data.build)) or "")
    .. ". Prices can change; the vendor is the final word.")

  local scroll = CreateFrame("ScrollFrame", "WarkitScroll", window, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", window, "TOPLEFT", 12, -58)
  scroll:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -32, 28)
  content = CreateFrame("Frame", nil, scroll)
  content:SetSize(850, 1)
  scroll:SetScrollChild(content)

  window:SetScript("OnShow", function() pcall(refresh) end)
  window:SetScript("OnEvent", refreshSoon)
  for _, event in ipairs({ "CURRENCY_DISPLAY_UPDATE", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED",
    "UPDATE_FACTION", "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED" }) do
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
      window = nil
      say("could not open the window - " .. tostring(err))
      return
    end
  end
  if window:IsShown() then window:Hide() else window:Show() end
end

------------------------------------------------------------------------------
-- Minimap button
------------------------------------------------------------------------------

local ICON = "Interface\\AddOns\\Warkit\\icon"
local minimapButton

local function settings()
  if type(WarkitSettings) ~= "table" then WarkitSettings = {} end
  return WarkitSettings
end

local function placeMinimapButton()
  if not minimapButton or not Minimap then return end
  local angle = math.rad(tonumber(settings().minimapAngle) or 215)
  local radius = (Minimap:GetWidth() or 140) / 2 + 6
  minimapButton:ClearAllPoints()
  minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- While dragging, the button follows the cursor around the minimap's edge.
local function followCursor()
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
