-- The race window, in the look of Blizzard's damage meter: one type at a time, your fight next to the
-- "ghosts" of past kills, as many as the Display setting asks for; the list scrolls. Live values may be secret: they are only passed on to widgets.
-- A secret cannot be compared either, so during a fight your row stays on top and only the ghosts are
-- sorted. After the kill all rows are sorted together.
---@class ProgressReflection
local ns = select(2, ...)

-- Geometry from Blizzard_DamageMeter's session window and entry templates.
local ROWS = 5 -- rows of the untouched window; more are scrolled to
local MAX_PAST = 40
local LINGER = 10 -- seconds the meter stays after combat when it only shows in combat
local HEADER_HEIGHT = 32
local ROWS_TOP = HEADER_HEIGHT + 2
local MIN_WIDTH, MAX_WIDTH, MAX_HEIGHT = 200, 600, 400
local HEADER_BUTTONS = 56 -- room the gear and minimize buttons take

local window, background, content, dropdown, typeName, enemy, minimizeButton, resizeButton, ticker
local box, view
local inCombat, linger
local fight, result -- what is on screen: a fight in progress, or a finished one

---@class ProgressReflection.Entry What one meter row shows.
---@field source (ProgressReflection.Record|"live")? what a click breaks down
---@field isYou boolean
---@field name string
---@field rank integer?
---@field min number
---@field max number possibly secret
---@field value number possibly secret
---@field total string? the text left of the parentheses; nil for no text
---@field perSecond string?
---@field order number what the rows are sorted by

---@type ProgressReflection.Entry[]
local entries = {} -- reused on every tick
local used, listed = 0, nil -- entries filled by the current draw, and how many the list holds
local ghosts = {} -- reused on every tick

--- Copies the game meter's look and lays the list out.
local function applyStyle()
  local meter = DamageMeter
  local height, spacing = ns.MeterStyle()
  background:SetAlpha(meter and meter:GetBackgroundAlpha() or 1)
  window:SetAlpha(meter and meter:GetWindowAlpha() or 1)
  view:SetElementExtent(height)
  view:SetPadding(0, 0, 0, 0, spacing)
  listed = nil -- so the next draw lays every row out again

  -- Never so small that the first row is cut off. Until resized by hand, the window holds ROWS rows.
  local minHeight = ROWS_TOP + height + 6
  window:SetResizeBounds(MIN_WIDTH, minHeight, MAX_WIDTH, MAX_HEIGHT)
  local fullHeight = ROWS_TOP + ROWS * height + (ROWS - 1) * spacing + 6
  if not ProgressReflectionSettings.meterSize then window:SetHeight(fullHeight) end
end

--- Fills a row with an entry. Rows change hands as the order changes.
---@param row ProgressReflection.Widget
---@param entry ProgressReflection.Entry
local function paint(row, entry)
  row.source, row.label = entry.source, entry.name
  ---@diagnostic disable-next-line: param-type-mismatch (the definitions type unit tokens too narrowly)
  local _, class = UnitClass("player")
  if entry.isYou then
    local color = RAID_CLASS_COLORS[class]
    row.icon:SetAtlas("classicon-" .. class:lower())
    row.bar:SetStatusBarColor(color.r, color.g, color.b)
    row:SetAlpha(1)
  else
    row.icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    row.icon:SetTexCoord(0.0625, 0.9, 0.0626, 0.9)
    row.bar:SetStatusBarColor(0.6, 0.6, 0.65)
    row:SetAlpha(0.75)
  end
  row.name:SetText(entry.rank and (entry.rank .. ". " .. entry.name) or entry.name)
  row.bar:SetMinMaxValues(entry.min, entry.max)
  row.bar:SetValue(entry.value)
  if entry.total then
    row.value:SetFormattedText("%s (%s)", entry.total, entry.perSecond)
  else
    row.value:SetText("")
  end
end

--- The next free entry of this draw.
---@param source (ProgressReflection.Record|"live")?
---@param isYou boolean
---@param name string
---@return ProgressReflection.Entry
local function add(source, isYou, name)
  used = used + 1
  local entry = entries[used] or {}
  entries[used] = entry
  entry.source, entry.isYou, entry.name, entry.rank = source, isYou, name, nil
  entry.min, entry.max, entry.value, entry.total, entry.perSecond, entry.order = 0, 1, 0, nil, nil, 0
  return entry
end

--- Puts the entries of this draw on screen, keeping the scroll position.
local function show()
  if used ~= listed then
    local indexes = {}
    for i = 1, used do
      indexes[i] = i
    end
    listed = used
    box:SetDataProvider(CreateDataProvider(indexes), ScrollBoxConstants.RetainScrollPosition)
  else
    box:ForEachFrame(function(row, index) paint(row, entries[index]) end)
  end
end

--- The row label of a past kill.
---@param record ProgressReflection.Record
---@return string
local function killName(record) return ns.T("kill_row", record.date:sub(6, 16), record.duration) end

--- Gives the enemy's name what the type name and the buttons leave of the header.
local function fitTitle()
  local room = window:GetWidth() - 9 - dropdown:GetWidth() - typeName:GetStringWidth() - HEADER_BUTTONS
  enemy:SetWidth(math.max(1, room))
end

--- Shows the enemy's name, or the addon's without one.
---@param name string? possibly secret
local function setTitle(name)
  if name and name ~= "" then
    enemy:SetText(name)
  else
    enemy:SetText(ns.T("title"))
  end
  fitTitle()
end

--- Calls take for every past kill the Display setting asks for.
---@param past ProgressReflection.Record[]? newest first
---@param type ProgressReflection.TypeKey
---@param take fun(record: ProgressReflection.Record)
local function eachShown(past, type, take)
  local mode = ProgressReflectionSettings.meterMode
  if mode == "current" or not past or not past[1] then return end
  if mode == "previous" then return take(past[1]) end
  if mode == "best" then
    return take(ns.BestFight(past, type, 1) --[[@as ProgressReflection.Record]])
  end
  for i = 1, math.min(#past, MAX_PAST) do
    take(past[i])
  end
end

--- Your running numbers against the ghosts at the same moment of their fight.
local function drawLive()
  local session = ns.NewestSession()
  if not session then return end
  local kind = ns.SelectedType()
  local key, name = fight.key, fight.name
  if not key then
    name = session.name
    -- Empty for a moment at the start of a fight.
    if not issecretvalue(name) and name ~= "" then key = "mob:" .. name end
  end
  setTitle(name)

  local elapsed = GetTime() - fight.startTime
  local count, scale = 0, nil
  eachShown(key and ns.PastFights(key), kind.key, function(record)
    count = count + 1
    local ghost = ghosts[count] or {}
    ghosts[count] = ghost
    ghost.record = record
    ghost.value = ns.CurveAt(record.curve[kind.key], record[kind.key], record.duration, elapsed)
    -- A bar is full at the highest total any of the shown kills reached.
    scale = math.max(scale or 1, record[kind.key])
  end)
  for i = count + 1, #ghosts do
    ghosts[i] = nil
  end
  table.sort(ghosts, function(a, b) return a.value > b.value end)

  local data, source = ns.PlayerData(session.sessionID, kind.meterType)
  -- What a carried-on meter session held before this pull.
  local base = session.sessionID == fight.baseID and fight.base and fight.base[kind.key]
  local you = add("live", true, ns.T("current"))
  you.min = base or 0
  you.max = scale and (base or 0) + scale or data.maxAmount
  you.value = source and source.totalAmount or base or 0
  -- With an earlier pull in the session, the meter's numbers are not this fight's, and a secret cannot
  -- be corrected.
  if not base or base == 0 then
    you.total = ns.FormatAmount(source and source.totalAmount or 0)
    you.perSecond = ns.FormatAmount(source and source.amountPerSecond or 0)
  end

  for i = 1, count do
    local record, amount = ghosts[i].record, ghosts[i].value
    local entry = add(record, false, killName(record))
    entry.max, entry.value = scale or 1, amount
    local seconds = math.max(1, math.min(elapsed, record.duration))
    entry.total, entry.perSecond = ns.FormatAmount(amount), ns.FormatAmount(amount / seconds)
  end
  if count == 0 and ProgressReflectionSettings.meterMode ~= "current" then add(nil, false, ns.T("no_kill")) end
end

--- The finished fight among the kills before it, by per-second value: totals on one enemy hardly differ.
local function drawResult()
  local kind = ns.SelectedType()
  setTitle(result.name)
  local function addKill(record)
    local isYou = record == result.record
    local entry = add(record, isYou, isYou and ns.T("current") or killName(record))
    entry.order = record[kind.key] / record.duration
    entry.value = entry.order
    entry.total, entry.perSecond = ns.FormatAmount(record[kind.key]), ns.FormatAmount(entry.order)
  end
  addKill(result.record)
  eachShown(result.previous, kind.key, addKill)

  -- Only the entries of this draw take part.
  for i = #entries, used + 1, -1 do
    entries[i] = nil
  end
  table.sort(entries, function(a, b) return a.order > b.order end)
  local scale = math.max(entries[1].order, 1)
  for i, entry in ipairs(entries) do
    entry.max = scale
    if used > 1 then entry.rank = i end
  end
end

--- Redraws the window. A hidden meter is drawn when it is shown again.
local function draw()
  -- A hidden meter is drawn when it is shown again.
  if not window:IsShown() then return end
  typeName:SetText(ns.SelectedType().label)
  used = 0
  if fight then
    drawLive()
  elseif result then
    drawResult()
  else
    setTitle()
  end
  show()
  ns.AbilitiesRefresh(result and result.record)
end

--- Ends a drag and remembers the position.
local function saveLayout()
  window:StopMovingOrSizing()
  local point, _, relativePoint, x, y = window:GetPoint()
  ProgressReflectionSettings.meterPosition = { point, relativePoint, x, y }
end

--- Ends a resize and remembers size and position.
local function saveSize()
  saveLayout()
  ProgressReflectionSettings.meterSize = { window:GetWidth(), window:GetHeight() }
end

--- Collapses the window to its header, or restores it.
---@param minimized boolean?
local function setMinimized(minimized)
  ProgressReflectionSettings.meterMinimized = minimized
  local atlas = minimized and "ui-questtrackerbutton-expand-all" or "ui-questtrackerbutton-collapse-all"
  minimizeButton:SetNormalAtlas(atlas)
  minimizeButton:SetPushedAtlas(atlas .. "-pressed")
  content:SetShown(not minimized)
  background:SetShown(not minimized)
  -- What is not drawn must not swallow clicks.
  window:SetHitRectInsets(0, 0, 0, minimized and window:GetHeight() - HEADER_HEIGHT or 0)
end

--- The resize handle only shows under the mouse, as on the game's meter.
local function updateResizeButton()
  local settings = ProgressReflectionSettings
  local usable = not settings.meterLocked and not settings.meterMinimized
  resizeButton:SetShown(usable)
  resizeButton:SetAlpha((resizeButton.sizing or window:IsMouseOver() or resizeButton:IsMouseOver()) and 1 or 0)
end

--- Starts a drag unless the window is locked.
local function startMoving()
  if not ProgressReflectionSettings.meterLocked then window:StartMoving() end
end

--- Sets up a list row when the list first uses it, and fills it. A click shows its abilities, and rows
--- drag the window like the rest of it.
---@param row ProgressReflection.Widget
---@param index integer
local function initRow(row, index)
  if not row.bar then
    ns.SkinRow(row)
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", startMoving)
    row:SetScript("OnDragStop", saveLayout)
    row:SetScript("OnClick", function(self)
      if self.source then ns.ToggleAbilities(window, content, self.source, self.label) end
    end)
  end
  ns.StyleRow(row)
  paint(row, entries[index])
end

--- The scrolling list of rows. Its scroll bar shows only when the rows do not fit.
local function createList()
  box = CreateFrame("Frame", nil, content, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, content, "MinimalScrollBar")
  bar:SetPoint("TOPRIGHT", window, "TOPRIGHT", -6, -ROWS_TOP - 2)
  bar:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -6, 16)
  view = CreateScrollBoxListLinearView()
  view:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
  local top = CreateAnchor("TOPLEFT", window, "TOPLEFT", 5, -ROWS_TOP)
  ScrollUtil.AddManagedScrollBarVisibilityBehavior(
    box,
    bar,
    { top, CreateAnchor("BOTTOMRIGHT", window, "BOTTOMRIGHT", -18, 6) },
    { top, CreateAnchor("BOTTOMRIGHT", window, "BOTTOMRIGHT", -1, 6) }
  )
end

--- The meter type picker in the header.
local function createTypeDropdown()
  dropdown = CreateFrame("DropdownButton", nil, window, "WowStyle1ArrowDropdownTemplate")
  dropdown:SetPoint("TOPLEFT", 1, -3)
  dropdown.hasShadow = false
  dropdown:OnButtonStateChanged()
  local function isSelected(key) return ns.SelectedType().key == key end
  local function choose(key)
    ProgressReflectionSettings.meterType = key
    draw()
  end
  dropdown:SetupMenu(function(_, root)
    for _, kind in ipairs(ns.TYPES) do
      root:CreateRadio(kind.label, isSelected, choose, kind.key)
    end
  end)

  typeName = window:CreateFontString(nil, "OVERLAY", "GameFontNormalMed1")
  typeName:SetPoint("LEFT", dropdown.Arrow, "RIGHT", 0, 3)
end

--- The gear, drawn like the one on the game's meter.
local function createSettingsDropdown()
  local gear = CreateFrame("DropdownButton", nil, window)
  gear:SetSize(27, 27)
  gear:SetPoint("RIGHT", minimizeButton, "LEFT", -2, -2)
  local icon = gear:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  local function paint(state) icon:SetAtlas("common-dropdown-a-button-settings-" .. state .. "shadowless", true) end
  paint("")
  gear:HookScript("OnEnter", function() paint("hover-") end)
  gear:HookScript("OnLeave", function() paint("") end)
  gear:HookScript("OnMouseDown", function() paint("pressed-") end)
  gear:HookScript("OnMouseUp", function() paint("hover-") end)
  gear:SetupMenu(function(_, root)
    local settings = ProgressReflectionSettings
    root:CreateButton(ns.T("saved_kills"), function() ns.ToggleKills() end)
    root:CreateButton(ns.T("compare_kills"), function() ns.OpenCompare() end)
    root:CreateButton(ns.T("settings"), function() ns.OpenSettings() end)
    root:CreateButton(
      settings.meterLocked and DAMAGE_METER_UNLOCK_WINDOW or DAMAGE_METER_LOCK_WINDOW,
      function() settings.meterLocked = not settings.meterLocked end
    )
    root:CreateDivider()
    root:CreateButton(DAMAGE_METER_HIDE_WINDOW, function()
      ns.Confirm(ns.T("confirm_delete_window"), function() ns.SetMeterShown(false) end)
    end)
  end)
end

--- Creates the window, hidden.
local function build()
  window = CreateFrame("Frame", "ProgressReflectionMeter", UIParent)
  local size = ProgressReflectionSettings.meterSize
  window:SetSize(size and size[1] or 300, size and size[2] or ROWS_TOP)
  window:SetClampedToScreen(true)
  window:SetMovable(true)
  window:SetResizable(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", startMoving)
  window:SetScript("OnDragStop", saveLayout)
  local saved = ProgressReflectionSettings.meterPosition
  if saved then
    window:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    window:SetPoint("RIGHT", UIParent, "RIGHT", -260, 0)
  end

  -- Like the game's meter, the background lies under the whole window, header included.
  background = window:CreateTexture(nil, "BACKGROUND")
  background:SetAtlas("damagemeters-background")
  background:SetAllPoints()
  local header = window:CreateTexture(nil, "BORDER")
  header:SetAtlas("ui-damagemeters-header-bar")
  header:SetHeight(HEADER_HEIGHT)
  header:SetPoint("TOPLEFT")
  header:SetPoint("TOPRIGHT")

  createTypeDropdown()

  minimizeButton = CreateFrame("Button", nil, window)
  minimizeButton:SetSize(18, 19)
  minimizeButton:SetPoint("TOPRIGHT", header, "TOPRIGHT", -3, -5)
  minimizeButton:SetHighlightAtlas("ui-questtrackerbutton-red-highlight", "ADD")
  minimizeButton:SetScript("OnClick", function() setMinimized(not ProgressReflectionSettings.meterMinimized) end)
  createSettingsDropdown()

  enemy = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  enemy:SetPoint("BOTTOMLEFT", typeName, "BOTTOMRIGHT", 8, 0)
  enemy:SetJustifyH("RIGHT")
  enemy:SetWordWrap(false)

  content = CreateFrame("Frame", nil, window)
  content:SetAllPoints()
  createList()

  resizeButton = CreateFrame("Button", nil, window)
  resizeButton:SetSize(60, 60)
  resizeButton:SetPoint("BOTTOMRIGHT", 9, -8)
  resizeButton:SetFrameLevel(window:GetFrameLevel() + 10)
  resizeButton:SetNormalAtlas("damagemeters-scalehandle")
  resizeButton:SetHighlightAtlas("damagemeters-scalehandle-hover")
  resizeButton:SetPushedAtlas("damagemeters-scalehandle-pressed")
  resizeButton:SetScript("OnMouseDown", function(self, mouseButton)
    if mouseButton ~= "LeftButton" then return end
    self.sizing = true
    window:StartSizing("BOTTOMRIGHT")
  end)
  resizeButton:SetScript("OnMouseUp", function(self)
    self.sizing = false
    saveSize()
  end)

  applyStyle()
  setMinimized(ProgressReflectionSettings.meterMinimized)
  window:SetScript("OnSizeChanged", fitTitle)
  window:SetScript("OnUpdate", updateResizeButton)
  window:Hide()
end

--- Whether the settings want the meter on screen now.
---@return boolean
local function wanted()
  local settings = ProgressReflectionSettings
  if settings.meterHidden or settings.disabled then return false end
  if settings.meterVisibility == "combat" then return inCombat == true end
  if settings.meterVisibility == "instance" then return IsInInstance() == true end
  return true
end

--- Cancels a pending hide after combat.
local function stopLinger()
  if linger then linger:Cancel() end
  linger = nil
end

--- Stops the live redraw.
local function stopTicker()
  if ticker then ticker:Cancel() end
  ticker = nil
end

--- The fight does not count, or is waiting for its numbers: the window stays as it is.
function ns.MeterStop() stopTicker() end

--- Opens the race for a fight that just began.
---@param info ProgressReflection.FightInfo
function ns.MeterStart(info)
  if not window then build() end
  stopTicker()
  applyStyle()
  fight, result = info, nil
  inCombat = true
  stopLinger()
  window:SetShown(wanted())
  draw()
  box:ScrollToBegin()
  ticker = C_Timer.NewTicker(0.2, draw)
end

--- Shows the saved kill among the ones before it.
---@param name string
---@param record ProgressReflection.Record
---@param previous ProgressReflection.Record[]
function ns.MeterResult(name, record, previous)
  stopTicker()
  if not window then return end
  fight, result = nil, { name = name, record = record, previous = previous }
  draw()
  -- Among many kills, start at this one.
  if window:IsShown() then
    for i, entry in ipairs(entries) do
      if entry.source == record then box:ScrollToElementDataIndex(i, ScrollBoxConstants.AlignCenter) end
    end
  end
end

--- Redraws after the Display setting changed.
function ns.MeterRefresh()
  if window then draw() end
end

--- Forgets the fight and result on show, and closes the meter until the next fight or /pr show.
function ns.MeterClear()
  stopTicker()
  stopLinger()
  fight, result = nil, nil
  if window then window:Hide() end
end

--- Shows or hides the meter. A hidden meter stays hidden through later fights and sessions.
---@param shown boolean
function ns.SetMeterShown(shown)
  ProgressReflectionSettings.meterHidden = not shown or nil
  if not shown then
    if window then window:Hide() end
    return
  end
  if not window then build() end
  applyStyle()
  window:Show()
  draw()
end

--- Shows or hides the meter as the settings ask.
function ns.MeterUpdateVisibility()
  local show = wanted()
  if not window then
    if not show then return end
    build()
  end
  if not show then
    window:Hide()
  elseif not window:IsShown() then
    applyStyle()
    window:Show()
    draw()
  end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_ENTERING_WORLD" then
    inCombat = InCombatLockdown()
  else
    inCombat = event == "PLAYER_REGEN_DISABLED"
  end
  stopLinger()
  if event == "PLAYER_REGEN_ENABLED" then
    -- Long enough to see where the fight ranks.
    if ProgressReflectionSettings.meterVisibility == "combat" then
      linger = C_Timer.NewTimer(LINGER, ns.MeterUpdateVisibility)
    end
  else
    ns.MeterUpdateVisibility()
  end
end)
