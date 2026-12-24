-- The race window, in the look of Blizzard's damage meter: one type at a time, your fight next to the
-- "ghosts" of your last kills. Live values may be secret: they are only passed on to widgets.
-- A secret cannot be compared either, so during a fight your row stays on top and only the ghosts are
-- sorted. After the kill all rows are sorted together.
---@class ProgressReflection
local ns = select(2, ...)

-- Geometry from Blizzard_DamageMeter's session window and entry templates.
local ROWS = 5
local HEADER_HEIGHT = 32
local ROWS_TOP = HEADER_HEIGHT + 2
local MIN_WIDTH, MAX_WIDTH, MAX_HEIGHT = 200, 600, 400
local HEADER_BUTTONS = 56 -- room the gear and minimize buttons take

local window, background, content, dropdown, typeName, enemy, minimizeButton, resizeButton, rows, ticker
local fight, result -- what is on screen: a fight in progress, or a finished one
local ghosts = {} -- reused on every tick

--- Copies the game meter's look and lays the rows out.
local function applyStyle()
  local meter = DamageMeter
  local height, spacing = ns.MeterStyle()
  background:SetAlpha(meter and meter:GetBackgroundAlpha() or 1)
  window:SetAlpha(meter and meter:GetWindowAlpha() or 1)

  for i, row in ipairs(rows) do
    local y = -ROWS_TOP - (i - 1) * (height + spacing)
    ns.StyleRow(row)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", window, "TOPLEFT", 5, y)
    row:SetPoint("TOPRIGHT", window, "TOPRIGHT", -1, y)
  end

  -- Never so small that a row, possibly the current fight, is cut off.
  local minHeight = ROWS_TOP + ROWS * height + (ROWS - 1) * spacing + 6
  window:SetResizeBounds(MIN_WIDTH, minHeight, MAX_WIDTH, math.max(MAX_HEIGHT, minHeight))
  -- Until resized by hand, the window is just tall enough for its rows.
  if not ProgressReflectionSettings.meterSize or window:GetHeight() < minHeight then window:SetHeight(minHeight) end
end

--- Gives a row its owner's look. The rows change hands as the order changes.
---@param row ProgressReflection.Widget
---@param source (ProgressReflection.Record|"live")? what a click breaks down
---@param isYou boolean
---@param name string
---@param rank integer?
local function dress(row, source, isYou, name, rank)
  row.source, row.label = source, name
  ---@diagnostic disable-next-line: param-type-mismatch (the definitions type unit tokens too narrowly)
  local _, class = UnitClass("player")
  if isYou then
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
  row.name:SetText(rank and (rank .. ". " .. name) or name)
  row:Show()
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

--- Hides this row and the ones below.
---@param from integer
local function hideRows(from)
  for i = from, ROWS do
    rows[i]:Hide()
  end
end

--- Fills the reused ghost list from past fights, highest first.
---@param past ProgressReflection.Record[]?
---@param value fun(record: ProgressReflection.Record): number
---@return integer count
local function sortGhosts(past, value)
  local count = past and math.min(#past, ROWS - 1) or 0
  for i = 1, count do
    local ghost = ghosts[i] or {}
    ghosts[i] = ghost
    ---@cast past -nil
    ghost.record, ghost.value = past[i], value(past[i])
  end
  for i = count + 1, #ghosts do
    ghosts[i] = nil
  end
  table.sort(ghosts, function(a, b) return a.value > b.value end)
  return count
end

--- Your running numbers against the ghosts at the same moment of their fight.
local function drawLive()
  local session = ns.NewestSession()
  if not session then return hideRows(1) end
  local kind = ns.SelectedType()
  local key, name = fight.key, fight.name
  if not key then
    name = session.name
    -- Empty for a moment at the start of a fight.
    if not issecretvalue(name) and name ~= "" then key = "mob:" .. name end
  end
  setTitle(name)

  local past = key and ns.PastFights(key)
  local elapsed = GetTime() - fight.startTime
  local count = sortGhosts(
    past,
    function(record) return ns.CurveAt(record.curve[kind.key], record[kind.key], record.duration, elapsed) end
  )
  -- A bar is full at the highest total any of the past kills reached.
  local scale
  for i = 1, count do
    scale = math.max(scale or 1, ghosts[i].record[kind.key])
  end

  local data, source = ns.PlayerData(session.sessionID, kind.meterType)
  -- What a carried-on meter session held before this pull.
  local base = session.sessionID == fight.baseID and fight.base and fight.base[kind.key]
  local you = rows[1]
  dress(you, "live", true, ns.T("current"))
  you.bar:SetMinMaxValues(base or 0, scale and (base or 0) + scale or data.maxAmount)
  you.bar:SetValue(source and source.totalAmount or base or 0)
  -- With an earlier pull in the session, the meter's numbers are not this fight's, and a secret cannot
  -- be corrected.
  if base and base > 0 then
    you.value:SetText("")
  else
    you.value:SetFormattedText(
      "%s (%s)",
      ns.FormatAmount(source and source.totalAmount or 0),
      ns.FormatAmount(source and source.amountPerSecond or 0)
    )
  end

  for i = 1, count do
    local record, amount, row = ghosts[i].record, ghosts[i].value, rows[i + 1]
    dress(row, record, false, killName(record))
    row.bar:SetMinMaxValues(0, scale)
    row.bar:SetValue(amount)
    local seconds = math.max(1, math.min(elapsed, record.duration))
    row.value:SetFormattedText("%s (%s)", ns.FormatAmount(amount), ns.FormatAmount(amount / seconds))
  end
  if count == 0 then
    local row = rows[2]
    dress(row, nil, false, ns.T("no_kill"))
    row.bar:SetMinMaxValues(0, 1)
    row.bar:SetValue(0)
    row.value:SetText("")
  end
  hideRows(math.max(count, 1) + 2)
end

--- The finished kill among the ones before it, by per-second value: totals on one enemy hardly differ.
local function drawResult()
  local kind = ns.SelectedType()
  setTitle(result.name)
  local all = { result.record }
  for i = 1, math.min(#result.previous, ROWS - 1) do
    all[#all + 1] = result.previous[i]
  end
  local function perSecond(record) return record[kind.key] / record.duration end
  table.sort(all, function(a, b) return perSecond(a) > perSecond(b) end)

  local scale = math.max(perSecond(all[1]), 1)
  for i, record in ipairs(all) do
    local row, isYou = rows[i], record == result.record
    dress(row, record, isYou, isYou and ns.T("current") or killName(record), i)
    row.bar:SetMinMaxValues(0, scale)
    row.bar:SetValue(perSecond(record))
    row.value:SetFormattedText("%s (%s)", ns.FormatAmount(record[kind.key]), ns.FormatAmount(perSecond(record)))
  end
  hideRows(#all + 1)
end

--- Redraws the window. A hidden meter is drawn when it is shown again.
local function draw()
  -- A hidden meter is drawn when it is shown again.
  if not window:IsShown() then return end
  typeName:SetText(ns.SelectedType().label)
  if fight then
    drawLive()
  elseif result then
    drawResult()
  else
    setTitle()
    hideRows(1)
  end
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

--- A row that shows its abilities on a click and drags the window.
---@return table
local function createRow()
  local row = ns.SkinRow(CreateFrame("Button", nil, content))
  row:RegisterForDrag("LeftButton")
  row:SetScript("OnDragStart", startMoving)
  row:SetScript("OnDragStop", saveLayout)
  row:SetScript("OnClick", function(self)
    if self.source then ns.ToggleAbilities(window, content, self.source, self.label) end
  end)
  return row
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
  rows = {}
  for i = 1, ROWS do
    rows[i] = createRow()
  end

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
  window:SetShown(not ProgressReflectionSettings.meterHidden)
  draw()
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
end

--- Forgets the fight and result on show, and closes the meter until the next fight or /pr show.
function ns.MeterClear()
  stopTicker()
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
