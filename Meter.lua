-- The race window, in the look of Blizzard's damage meter: one type at a time, your fight next to the
-- "ghosts" of your last kills. Live values may be secret: they are only passed on to widgets.
-- A secret cannot be compared either, so during a fight your row stays on top and only the ghosts are
-- sorted. After the kill all rows are sorted together.
local _, ns = ...

local WIDTH, ROW_HEIGHT, ROW_SPACING, ROWS = 300, 24, 1, 5
local ROWS_TOP = 36 -- just below the header bar

local window, typeName, enemy, rows, ticker
local fight, result -- what is on screen: a fight in progress, or a finished one
local ghosts = {} -- reused on every tick

local function format(value)
  if not issecretvalue(value) then value = math.floor(value + 0.5) end
  return AbbreviateLargeNumbers(value)
end

local function selectedType()
  for _, kind in ipairs(ns.TYPES) do
    if kind.key == ProgressReflectionSettings.meterType then return kind end
  end
  return ns.TYPES[1]
end

local function createRow(index)
  local y = -ROWS_TOP - (index - 1) * (ROW_HEIGHT + ROW_SPACING)
  local row = CreateFrame("Frame", nil, window)
  row:SetHeight(ROW_HEIGHT)
  row:SetPoint("TOPLEFT", 6, y)
  row:SetPoint("TOPRIGHT", -6, y)

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(ROW_HEIGHT, ROW_HEIGHT)
  row.icon:SetPoint("LEFT")

  local bar = CreateFrame("StatusBar", nil, row)
  bar:SetPoint("LEFT", row.icon, "RIGHT")
  bar:SetPoint("TOP", 0, -1)
  bar:SetPoint("BOTTOMRIGHT", -4, 1)
  local fill = bar:CreateTexture(nil, "ARTWORK")
  fill:SetAtlas("UI-HUD-CoolDownManager-Bar")
  bar:SetStatusBarTexture(fill)

  local background = bar:CreateTexture(nil, "BACKGROUND")
  background:SetAtlas("ui-damagemeters-bar-shadowbg")
  background:SetAllPoints()
  local edge = bar:CreateTexture(nil, "OVERLAY")
  edge:SetAtlas("ui-damagemeters-bar-shadowedge")
  edge:SetPoint("TOPLEFT", -2, 2)
  edge:SetPoint("BOTTOMRIGHT", 2, -2)

  row.name = bar:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  row.name:SetPoint("LEFT", 5, 0)
  row.value = bar:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  row.value:SetPoint("RIGHT", -5, 0)
  row.bar = bar
  return row
end

-- Gives a row its owner's look. The rows change hands as the order changes.
local function dress(row, isYou, name, rank)
  ---@diagnostic disable-next-line: param-type-mismatch (the definitions type unit tokens too narrowly)
  local _, class = UnitClass("player")
  if isYou then
    local color = RAID_CLASS_COLORS[class]
    row.icon:SetAtlas("classicon-" .. class:lower())
    row.bar:SetStatusBarColor(color.r, color.g, color.b)
    row:SetAlpha(1)
  else
    row.icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    row.bar:SetStatusBarColor(0.6, 0.6, 0.65)
    row:SetAlpha(0.75)
  end
  row.name:SetText(rank and (rank .. ". " .. name) or name)
  row:Show()
end

local function killName(record)
  return ns.T("kill_row", record.date:sub(6, 16), record.duration)
end

local function setTitle(name)
  if name and name ~= "" then enemy:SetText(name) else enemy:SetText(ns.T("title")) end
end

local function hideRows(from)
  for i = from, ROWS do rows[i]:Hide() end
end

-- Fills the reused ghost list from past fights, highest first, and returns how many there are.
local function sortGhosts(past, value)
  local count = past and math.min(#past, ROWS - 1) or 0
  for i = 1, count do
    local ghost = ghosts[i] or {}
    ghosts[i] = ghost
    ghost.record, ghost.value = past[i], value(past[i])
  end
  for i = count + 1, #ghosts do ghosts[i] = nil end
  table.sort(ghosts, function(a, b) return a.value > b.value end)
  return count
end

local function drawLive()
  local session = ns.NewestSession()
  if not session then return hideRows(1) end
  local kind = selectedType()
  local key, name = fight.key, fight.name
  if not key then
    name = session.name
    -- Empty for a moment at the start of a fight.
    if not issecretvalue(name) and name ~= "" then key = "mob:" .. name end
  end
  setTitle(name)

  local past = key and ns.PastFights(key)
  local elapsed = GetTime() - fight.startTime
  local count = sortGhosts(past, function(record)
    return ns.CurveAt(record.curve[kind.key], record[kind.key], record.duration, elapsed)
  end)
  -- A bar is full at the highest total any of the past kills reached.
  local scale
  for i = 1, count do scale = math.max(scale or 1, ghosts[i].record[kind.key]) end

  local data, source = ns.PlayerData(session.sessionID, kind.meterType)
  -- What a carried-on meter session held before this pull.
  local base = session.sessionID == fight.baseID and fight.base and fight.base[kind.key]
  local you = rows[1]
  dress(you, true, ns.T("current"))
  you.bar:SetMinMaxValues(base or 0, scale and (base or 0) + scale or data.maxAmount)
  you.bar:SetValue(source and source.totalAmount or base or 0)
  -- With an earlier pull in the session, the meter's numbers are not this fight's, and a secret cannot
  -- be corrected.
  if base and base > 0 then
    you.value:SetText("")
  else
    you.value:SetFormattedText("%s (%s)", format(source and source.totalAmount or 0),
      format(source and source.amountPerSecond or 0))
  end

  for i = 1, count do
    local record, amount, row = ghosts[i].record, ghosts[i].value, rows[i + 1]
    dress(row, false, killName(record))
    row.bar:SetMinMaxValues(0, scale)
    row.bar:SetValue(amount)
    local seconds = math.max(1, math.min(elapsed, record.duration))
    row.value:SetFormattedText("%s (%s)", format(amount), format(amount / seconds))
  end
  if count == 0 then
    local row = rows[2]
    dress(row, false, ns.T("no_kill"))
    row.bar:SetMinMaxValues(0, 1)
    row.bar:SetValue(0)
    row.value:SetText("")
  end
  hideRows(math.max(count, 1) + 2)
end

-- The finished kill among the ones before it, by per-second value: totals on one enemy hardly differ.
local function drawResult()
  local kind = selectedType()
  setTitle(result.name)
  local all = { result.record }
  for i = 1, math.min(#result.previous, ROWS - 1) do all[#all + 1] = result.previous[i] end
  local function perSecond(record) return record[kind.key] / record.duration end
  table.sort(all, function(a, b) return perSecond(a) > perSecond(b) end)

  local scale = math.max(perSecond(all[1]), 1)
  for i, record in ipairs(all) do
    local row, isYou = rows[i], record == result.record
    dress(row, isYou, isYou and ns.T("current") or killName(record), i)
    row.bar:SetMinMaxValues(0, scale)
    row.bar:SetValue(perSecond(record))
    row.value:SetFormattedText("%s (%s)", format(record[kind.key]), format(perSecond(record)))
  end
  hideRows(#all + 1)
end

local function draw()
  typeName:SetText(selectedType().label)
  if fight then
    drawLive()
  elseif result then
    drawResult()
  else
    setTitle()
    hideRows(1)
  end
end

local function savePosition()
  window:StopMovingOrSizing()
  local point, _, relativePoint, x, y = window:GetPoint()
  ProgressReflectionSettings.meterPosition = { point, relativePoint, x, y }
end

local function build()
  window = CreateFrame("Frame", "ProgressReflectionMeter", UIParent)
  window:SetSize(WIDTH, ROWS_TOP + 6 + ROWS * (ROW_HEIGHT + ROW_SPACING))
  window:SetClampedToScreen(true)
  window:SetMovable(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", savePosition)
  local saved = ProgressReflectionSettings.meterPosition
  if saved then
    window:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    window:SetPoint("RIGHT", UIParent, "RIGHT", -260, 0)
  end

  local header = window:CreateTexture(nil, "BACKGROUND")
  header:SetAtlas("ui-damagemeters-header-bar")
  header:SetHeight(32)
  header:SetPoint("TOPLEFT")
  header:SetPoint("TOPRIGHT")
  local background = window:CreateTexture(nil, "BACKGROUND")
  background:SetAtlas("damagemeters-background")
  background:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
  background:SetPoint("BOTTOMRIGHT")
  background:SetAlpha(0.6)

  local dropdown = CreateFrame("DropdownButton", nil, window, "WowStyle1ArrowDropdownTemplate")
  dropdown:SetPoint("TOPLEFT", 6, -5)
  local function isSelected(key) return selectedType().key == key end
  local function choose(key)
    ProgressReflectionSettings.meterType = key
    draw()
  end
  dropdown:SetupMenu(function(_, root)
    for _, kind in ipairs(ns.TYPES) do root:CreateRadio(kind.label, isSelected, choose, kind.key) end
  end)

  typeName = window:CreateFontString(nil, "OVERLAY", "GameFontNormalMed1")
  typeName:SetPoint("LEFT", dropdown, "RIGHT", 2, 0)

  -- Both points hang off the type name, which keeps the two texts on one line.
  enemy = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  enemy:SetPoint("LEFT", typeName, "RIGHT", 8, 0)
  enemy:SetPoint("RIGHT", typeName, "LEFT", WIDTH - 36 - dropdown:GetWidth(), 0)
  enemy:SetJustifyH("RIGHT")
  enemy:SetWordWrap(false)

  local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", -3, -3)

  rows = {}
  for i = 1, ROWS do rows[i] = createRow(i) end
  window:Hide()
end

local function stopTicker()
  if ticker then ticker:Cancel() end
  ticker = nil
end

-- The fight does not count, or is waiting for its numbers: the window stays as it is.
function ns.MeterStop()
  stopTicker()
end

function ns.MeterStart(info)
  if not window then build() end
  stopTicker()
  fight, result = info, nil
  window:Show()
  draw()
  ticker = C_Timer.NewTicker(0.2, draw)
end

-- The saved kill among the ones before it.
function ns.MeterResult(name, record, previous)
  stopTicker()
  if not window then return end
  fight, result = nil, { name = name, record = record, previous = previous }
  draw()
end

function ns.ToggleMeter()
  if not window then
    build()
    draw()
  end
  window:SetShown(not window:IsShown())
end
