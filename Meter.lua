-- The race window: your damage next to the "ghost" of your last kill, in the look of Blizzard's damage meter.
-- A bar is full at the last kill's total. Live values may be secret: they are only passed on to widgets.
local _, ns = ...

local WIDTH, ROW_HEIGHT = 300, 24

local window, title, sections
local fight, ticker

local function format(value)
  if not issecretvalue(value) then value = math.floor(value + 0.5) end
  return AbbreviateLargeNumbers(value)
end

local function createRow(y, r, g, b)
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
  bar:SetStatusBarColor(r, g, b)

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

local function createSection(y, heading)
  local label = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("TOPLEFT", 10, y)
  label:SetText(heading)

  ---@diagnostic disable-next-line: param-type-mismatch (the definitions type unit tokens too narrowly)
  local _, class = UnitClass("player")
  local color = RAID_CLASS_COLORS[class]
  local you = createRow(y - 14, color.r, color.g, color.b)
  you.icon:SetAtlas("classicon-" .. class:lower())
  you.name:SetText(ns.T("you"))
  local ghost = createRow(y - 14 - ROW_HEIGHT, 0.6, 0.6, 0.65)
  ghost.icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
  ghost:SetAlpha(0.75)
  return { you = you, ghost = ghost }
end

local function savePosition()
  window:StopMovingOrSizing()
  local point, _, relativePoint, x, y = window:GetPoint()
  ProgressReflectionSettings.meterPosition = { point, relativePoint, x, y }
end

local function build()
  window = CreateFrame("Frame", "ProgressReflectionMeter", UIParent)
  window:SetSize(WIDTH, 164)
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

  title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalMed1")
  title:SetPoint("TOPLEFT", 10, -9)
  title:SetPoint("RIGHT", -28, 0)
  title:SetJustifyH("LEFT")
  title:SetWordWrap(false)
  title:SetText(ns.T("title"))

  local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", -3, -3)

  sections = {
    done = createSection(-36, ns.T("done_heading")),
    taken = createSection(-100, ns.T("taken_heading")),
  }
  window:Hide()
end

local function showGhost(row, past, amount, scale, elapsed)
  row.bar:SetMinMaxValues(0, scale)
  if past then
    row.name:SetText(ns.T("last_kill"))
    row.value:SetText(format(amount / past.duration))
    row.bar:SetValue(amount / past.duration * math.min(elapsed, past.duration))
  else
    row.name:SetText(ns.T("no_kill"))
    row.value:SetText("")
    row.bar:SetValue(0)
  end
end

-- One section during a fight. base is what a carried-on meter session held before this pull.
local function updateSection(section, sessionID, meterType, base, past, pastAmount, elapsed)
  local session, source = ns.PlayerData(sessionID, meterType)
  local scale = past and math.max(pastAmount, 1)
  local you = section.you
  if scale then
    you.bar:SetMinMaxValues(base or 0, (base or 0) + scale)
  else
    you.bar:SetMinMaxValues(base or 0, session.maxAmount)
  end
  you.bar:SetValue(source and source.totalAmount or base or 0)
  -- The meter's per-second figure would include the earlier pull, and a secret cannot be corrected.
  if base then
    you.value:SetText("")
  else
    you.value:SetText(format(source and source.amountPerSecond or 0))
  end
  showGhost(section.ghost, past, pastAmount, scale or 1, elapsed)
end

local function update()
  local session = ns.NewestSession()
  if not session then return end
  local key, name = fight.key, fight.name
  if not key then
    name = session.name
    if not issecretvalue(name) then key = "mob:" .. name end
  end
  if name then title:SetText(name) end

  local past = key and ns.LastKill(key)
  local elapsed = GetTime() - fight.startTime
  local carried = session.sessionID == fight.baseID
  updateSection(sections.done, session.sessionID, Enum.DamageMeterType.DamageDone,
    carried and fight.baseDone or nil, past, past and past.damageDone, elapsed)
  updateSection(sections.taken, session.sessionID, Enum.DamageMeterType.DamageTaken,
    carried and fight.baseTaken or nil, past, past and past.damageTaken, elapsed)
end

-- The fight is over: the ghost stops where it is.
function ns.MeterStop()
  if ticker then ticker:Cancel() end
  ticker = nil
end

function ns.MeterStart(info)
  if not window then build() end
  ns.MeterStop()
  fight = info
  title:SetText(info.name or ns.T("title"))
  window:Show()
  update()
  ticker = C_Timer.NewTicker(0.2, update)
end

local function showResult(section, record, amount, past, pastAmount)
  local scale = math.max(amount, past and pastAmount or 0, 1)
  local you = section.you
  you.bar:SetMinMaxValues(0, scale)
  you.bar:SetValue(amount)
  you.value:SetText(format(amount / record.duration))
  showGhost(section.ghost, past, pastAmount, scale, past and past.duration or 0)
end

-- The saved kill next to the one before it, both on one scale.
function ns.MeterResult(record, previous)
  ns.MeterStop()
  if not window then return end
  title:SetText(record.name)
  showResult(sections.done, record, record.damageDone, previous, previous and previous.damageDone)
  showResult(sections.taken, record, record.damageTaken, previous, previous and previous.damageTaken)
end

function ns.ToggleMeter()
  if not window then build() end
  window:SetShown(not window:IsShown())
end
