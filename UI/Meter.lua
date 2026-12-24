-- The race window, in the look of Blizzard's damage meter: one type at a time, your fight next to the
-- "ghosts" of past kills, as many as the Display setting asks for; the list scrolls. Live values may be secret: they are only passed on to widgets.
-- A secret cannot be compared either, so during a fight your row stays on top and only the ghosts are
-- sorted. After the kill all rows are sorted together. The enemy's name in the header is a menu of the most
-- recent enemies with saved kills, to look at one of them against its own earlier kills.
-- The API definitions type issecretvalue's argument too narrowly.
---@diagnostic disable: param-type-mismatch
---@class ProgressReflection
local ns = select(2, ...)

-- Geometry from Blizzard_DamageMeter's session window and entry templates.
local ROWS = 5 -- rows of the untouched window; more are scrolled to
local MAX_PAST = 40
local FADE = 6 -- seconds the meter takes to fade out after combat when it only shows in combat
local MENU_ENEMIES = 20
local HEADER_HEIGHT = 32
local ROWS_TOP = HEADER_HEIGHT + 2
local MIN_WIDTH, MAX_WIDTH, MAX_HEIGHT = 200, 600, 400
local HEADER_BUTTONS = 56 -- room the gear and minimize buttons take
local ARROW_SIZE = 16

local window, background, content, dropdown, typeName, enemyButton, enemy, arrow, gear, minimizeButton, resizeButton
local box, view, ticker
local inCombat
local fadeLeft -- seconds of fading left, or nil while not fading
local pinned -- /pr show asked for the meter although the visibility setting would hide it
local hidden -- /pr hide or the meter's menu closed it, until shown again or a reload

---@class ProgressReflection.Result A finished fight, or an enemy picked from the header's menu.
---@field key string? nil when the enemy's name never became readable
---@field name string?
---@field record ProgressReflection.Record? the kill compared with the ones before it
---@field previous ProgressReflection.Record[]
---@field latest boolean? record is a kill picked from the menu, not the fight just fought

---@type ProgressReflection.FightInfo?
local fight
---@type ProgressReflection.Result?
local result -- fight and result are what is on screen: a fight in progress, or a finished one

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
---@field key string? the enemy's saved kills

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
  row.source, row.label, row.key = entry.source, entry.name, entry.key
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
  entry.source, entry.isYou, entry.name, entry.rank, entry.key = source, isYou, name, nil, nil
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

--- Sizes the enemy's name and its menu arrow to the room the type name and the buttons leave of the header.
--- The menu button only covers the name, so the rest of the header still drags the window.
local function fitTitle()
  local room = math.max(1, window:GetWidth() - 9 - dropdown:GetWidth() - typeName:GetStringWidth() - HEADER_BUTTONS)
  -- During a fight the name may be secret, so it cannot be measured; there is no menu then anyway.
  local usable = not fight
  local width = room
  if usable then width = math.min(room, enemy:GetUnboundedStringWidth() + ARROW_SIZE) end
  enemyButton:SetWidth(width)
  enemyButton:EnableMouse(usable)
  arrow:SetShown(usable)
  enemy:SetWidth(math.max(1, usable and width - ARROW_SIZE or width))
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

--- A row without a bar that says why there is nothing.
---@param text string
local function addNote(text) add(nil, false, text) end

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
  if mode == "bestn" then
    for _, record in ipairs(ns.BestFights(past, type, ProgressReflectionSettings.shownKills)) do
      take(record)
    end
    return
  end
  for i = 1, math.min(#past, MAX_PAST) do
    take(past[i])
  end
end

--- The enemy of the fight in progress: its saved kills' key and its name, each nil or secret until known.
---@return string? key
---@return string? name
local function fightEnemy()
  ---@cast fight -nil
  local key, name = fight.key, fight.name
  if key then return key, name end
  local session = ns.NewestSession()
  name = name or (session and session.name)
  -- Empty for a moment at the start of a fight.
  if name and not issecretvalue(name) and name ~= "" then key = "mob:" .. name end
  return key, name
end

--- Your running numbers against the ghosts at the same moment of their fight.
local function drawLive()
  ---@cast fight -nil
  local session = ns.NewestSession()
  if not session then return end
  local kind = ns.SelectedType()
  local key, name = fightEnemy()
  setTitle(name)

  -- A fight that is over, waiting for its numbers, stops the clock.
  local elapsed = fight.duration or GetTime() - fight.startTime
  local past = key and ns.PastFights(key)
  local best = past and ns.BestFight(past, kind.key, 1)
  local count, scale = 0, nil
  eachShown(past, kind.key, function(record)
    count = count + 1
    local ghost = ghosts[count] or {}
    ghosts[count] = ghost
    ---@cast past -nil
    ghost.record, ghost.last = record, record == past[1]
    ghost.value = ns.CurveAt(record.curve[kind.key], record[kind.key], record.duration, elapsed)
    -- A bar is full at the highest total any of the shown kills reached.
    scale = math.max(scale or 1, record[kind.key])
  end)
  for i = count + 1, #ghosts do
    ghosts[i] = nil
  end
  local sign = ns.Sign(kind.key)
  table.sort(ghosts, function(a, b) return sign * a.value > sign * b.value end)

  local data, source = ns.PlayerData(session.sessionID, kind.meterType)
  -- What a carried-on meter session held before this pull.
  local base = session.sessionID == fight.baseID and fight.base and fight.base[kind.key]
  local you = add("live", true, ns.T("current"))
  you.key = key
  you.min = base or 0
  you.max = scale and (base or 0) + scale or data.maxAmount
  you.value = source and source.totalAmount or base or 0
  -- With an earlier pull in the session, the meter's numbers are not this fight's, and a secret cannot
  -- be corrected.
  if not base or base == 0 then
    you.total = ns.FormatAmount(source and source.totalAmount or 0)
    you.perSecond = ns.FormatPerSecond(source and source.amountPerSecond or 0)
  end

  for i = 1, count do
    local record, amount = ghosts[i].record, ghosts[i].value
    local entry = add(record, false, ns.KillName(record, record == best, ghosts[i].last, true))
    entry.key = key
    entry.max, entry.value = scale or 1, amount
    local seconds = math.max(1, math.min(elapsed, record.duration))
    entry.total, entry.perSecond = ns.FormatAmount(amount), ns.FormatPerSecond(amount / seconds)
  end
  if count == 0 and ProgressReflectionSettings.meterMode ~= "current" then addNote(ns.T("no_kill")) end
end

--- A finished fight, or the latest kill of a picked enemy, among the kills before it. Ranked by per-second
--- value, totals on one enemy hardly differ; for damage taken the least comes first.
local function drawResult()
  local kind = ns.SelectedType()
  local shown = result --[[@as ProgressReflection.Result]]
  setTitle(shown.name)
  local previous = shown.previous
  local best = ns.BestFight(previous, kind.key, 1)
  local scale = 1
  local function addKill(record)
    local isYou = record == shown.record
    local name
    if isYou then
      name = ns.T(shown.latest and "latest" or "current")
    else
      name = ns.KillName(record, record == best, record == previous[1], true)
    end
    local entry = add(record, isYou, name)
    entry.key = shown.key
    entry.order = record[kind.key] / record.duration
    entry.value = entry.order
    scale = math.max(scale, entry.order)
    entry.total, entry.perSecond = ns.FormatAmount(record[kind.key]), ns.FormatPerSecond(entry.order)
  end

  if shown.record then
    addKill(shown.record)
    -- A picked enemy is there to be compared, even when the meter shows only the current fight.
    if shown.latest and ProgressReflectionSettings.meterMode == "current" then
      if best then addKill(best) end
    else
      eachShown(previous, kind.key, addKill)
    end
  end

  -- Only the entries of this draw take part.
  for i = #entries, used + 1, -1 do
    entries[i] = nil
  end
  local sign = ns.Sign(kind.key)
  table.sort(entries, function(a, b) return sign * a.order > sign * b.order end)
  for i, entry in ipairs(entries) do
    entry.max = scale
    if #entries > 1 then entry.rank = i end
  end
  if #entries == 0 then addNote(ns.T("no_kill")) end
end

--- Redraws the window. A hidden meter is drawn when it is shown again.
local function draw()
  -- A hidden meter is drawn when it is shown again.
  if not window:IsShown() then return end
  typeName:SetText(ns.SelectedType().label)
  used = 0
  if ProgressReflectionSettings.disabled then
    setTitle()
    addNote(ns.T("tracking_off"))
  elseif fight then
    drawLive()
  elseif result then
    drawResult()
  else
    setTitle()
    addNote(ns.T("waiting"))
  end
  show()
  -- A live breakdown turns into the saved fight's, not into that of an enemy picked from the menu.
  ns.AbilitiesRefresh(result and not result.latest and result.record or nil)
end

--- Puts an enemy's latest kill on the meter, among its own earlier kills.
---@param key string?
---@param name string?
local function browse(key, name)
  -- A secret name cannot be measured for the header's menu, or matched with saved kills.
  if name and issecretvalue(name) then name = nil end
  local fights = key and ns.PastFights(key)
  local previous = {}
  for i = 2, fights and #fights or 0 do
    ---@cast fights -nil
    previous[i - 1] = fights[i]
  end
  fight, result = nil, { key = key, name = name, record = fights and fights[1], previous = previous, latest = true }
  draw()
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

--- The alpha the game's meter has in Edit Mode.
---@return number
local function baseAlpha() return DamageMeter and DamageMeter:GetWindowAlpha() or 1 end

--- Whether the mouse is on the meter, on its breakdown or in one of its menus.
---@return boolean
local function inUse()
  local hidden = ProgressReflectionSettings.meterMinimized and window:GetHeight() - HEADER_HEIGHT or 0
  return window:IsMouseOver(0, hidden)
    or resizeButton.sizing
    or resizeButton:IsShown() and resizeButton:IsMouseOver()
    or dropdown:IsMenuOpen()
    or enemyButton:IsMenuOpen()
    or gear:IsMenuOpen()
    or ns.AbilitiesInUse()
end

--- Ends a fade and makes the window solid again.
local function stopFade()
  fadeLeft = nil
  if window then window:SetAlpha(baseAlpha()) end
end

--- One frame of the fade after combat: it starts over while the meter is in use.
---@param elapsed number
local function fade(elapsed)
  if inUse() then
    fadeLeft = FADE
  else
    fadeLeft = fadeLeft - elapsed
  end
  if fadeLeft > 0 then
    window:SetAlpha(baseAlpha() * fadeLeft / FADE)
  else
    stopFade()
    ns.AbilitiesClose()
    window:Hide()
  end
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
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", startMoving)
    row:SetScript("OnDragStop", saveLayout)
    row:SetScript("OnClick", function(self, mouseButton)
      if not self.source then return end
      if mouseButton == "RightButton" then
        -- The latest kill against this one; your own row gets the default opponent.
        -- Never for an enemy without saved kills: the window would fall back to another one.
        if self.key and ns.PastFights(self.key) then
          ns.OpenCompare(self.key, self.source ~= "live" and self.source or nil)
        end
      else
        ns.ToggleAbilities(window, content, self.source, self.label)
      end
    end)
    row:SetScript("OnEnter", function(self)
      -- A hint only between fights, not over the race.
      if not self.source or InCombatLockdown() then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(ns.T("row_click"), 1, 1, 1)
      GameTooltip:AddLine(ns.T("row_right_click"))
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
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
  dropdown:SetupMenu(function(_, root)
    for _, kind in ipairs(ns.TYPES) do
      root:CreateRadio(kind.label, isSelected, ns.SetMeterType, kind.key)
    end
  end)

  typeName = window:CreateFontString(nil, "OVERLAY", "GameFontNormalMed1")
  typeName:SetPoint("LEFT", dropdown.Arrow, "RIGHT", 0, 3)
end

--- The enemy's name, a menu of the enemies fought most recently that have saved kills.
local function createEnemyDropdown()
  enemyButton = CreateFrame("DropdownButton", nil, window)
  enemyButton:SetHeight(ARROW_SIZE)
  enemy = enemyButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  enemy:SetPoint("LEFT")
  enemy:SetJustifyH("LEFT")
  enemy:SetWordWrap(false)
  arrow = enemyButton:CreateTexture(nil, "OVERLAY")
  arrow:SetAtlas("common-dropdown-a-button-shadowless")
  arrow:SetSize(ARROW_SIZE, ARROW_SIZE)
  arrow:SetPoint("LEFT", enemy, "RIGHT")
  enemyButton:HookScript("OnEnter", function() enemy:SetFontObject("GameFontHighlightSmall") end)
  enemyButton:HookScript("OnLeave", function() enemy:SetFontObject("GameFontNormalSmall") end)

  local function isShown(boss) return result ~= nil and result.key == boss.key end
  local function pick(boss) browse(boss.key, boss.name) end
  enemyButton:SetupMenu(function(_, root)
    local bosses = ns.Bosses()
    if #bosses == 0 then root:CreateTitle(ns.T("no_kills")) end
    for i = 1, math.min(#bosses, MENU_ENEMIES) do
      root:CreateRadio(bosses[i].name, isShown, pick, bosses[i])
    end
  end)
end

--- The gear, drawn like the one on the game's meter.
local function createSettingsDropdown()
  gear = CreateFrame("DropdownButton", nil, window)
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
    root:CreateButton(ns.T("hide_meter"), function() ns.HideMeterFromMenu() end)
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

  createEnemyDropdown()
  enemyButton:SetPoint("BOTTOMLEFT", typeName, "BOTTOMRIGHT", 8, -2)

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
  window:SetScript("OnUpdate", function(_, elapsed)
    updateResizeButton()
    if fadeLeft then fade(elapsed) end
  end)
  window:Hide()
end

--- Whether the Visibility setting has the meter on screen now.
---@return boolean
local function inView()
  local settings = ProgressReflectionSettings
  if settings.meterVisibility == "combat" then return inCombat == true end
  if settings.meterVisibility == "nocombat" then return not inCombat end
  if settings.meterVisibility == "instance" then return IsInInstance() == true end
  return true
end

--- Whether the meter should be on screen now.
---@return boolean
local function wanted()
  local settings = ProgressReflectionSettings
  if hidden or settings.disabled then return false end
  return pinned or inView()
end

--- The saved kills' key of the enemy the meter is on, which the other windows open at.
---@return string?
function ns.MeterKey()
  if fight then return (fightEnemy()) end
  return result and result.key
end

--- Stops the live redraw.
local function stopTicker()
  if ticker then ticker:Cancel() end
  ticker = nil
end

--- The fight is over and waiting for its numbers: the window stays as it is.
function ns.MeterStop() stopTicker() end

--- The fight does not count: a wipe, a death or no damage. The meter goes back to the enemy's kills.
function ns.MeterDiscard()
  stopTicker()
  if not fight then return end
  browse(fightEnemy())
end

--- Opens the race for a fight that just began.
---@param info ProgressReflection.FightInfo
function ns.MeterStart(info)
  if not window then build() end
  stopTicker()
  applyStyle()
  fight, result = info, nil
  inCombat = true
  stopFade()
  window:SetShown(wanted())
  draw()
  box:ScrollToBegin()
  ticker = C_Timer.NewTicker(0.2, draw)
end

--- Among many kills, starts the list at the one that just finished.
local function scrollToResult()
  if not result or not window:IsShown() then return end
  for i, entry in ipairs(entries) do
    if entry.source == result.record then box:ScrollToElementDataIndex(i, ScrollBoxConstants.AlignCenter) end
  end
end

--- Shows the finished kill among the ones before it.
---@param key string
---@param name string
---@param record ProgressReflection.Record
---@param previous ProgressReflection.Record[]
function ns.MeterResult(key, name, record, previous)
  stopTicker()
  if not window then return end
  fight, result = nil, { key = key, name = name, record = record, previous = previous }
  draw()
  scrollToResult()
end

--- Takes deleted kills off the meter.
function ns.MeterKillsChanged()
  if not window or not result or not result.key then return end
  -- With none left, the kill on show is gone too.
  if not ns.PastFights(result.key) then
    result = nil
    draw()
    return
  end
  if result.latest then
    browse(result.key, result.name)
    return
  end
  local saved = {}
  for _, record in ipairs(ns.PastFights(result.key) or {}) do
    saved[record] = true
  end
  for i = #result.previous, 1, -1 do
    if not saved[result.previous[i]] then table.remove(result.previous, i) end
  end
  draw()
end

--- Redraws after the Display setting or the meter type changed.
function ns.MeterRefresh()
  if window then draw() end
end

--- Forgets the fight and result on show, and closes the meter until the next fight or /pr show.
function ns.MeterClear()
  stopTicker()
  stopFade()
  fight, result = nil, nil
  if window then window:Hide() end
end

--- Shows or hides the meter. Showing it while the Visibility setting would hide it overrides that setting,
--- without changing it, until hidden again or a reload; hiding then only ends the override. Otherwise a
--- hidden meter stays hidden through later fights, until a reload or login.
---@param shown boolean
function ns.SetMeterShown(shown)
  local override = pinned
  pinned = nil
  stopFade()
  if not shown then
    if override and not inView() then
      print(ns.T("override_ended"))
    else
      hidden = true
    end
    if window then window:Hide() end
    return
  end
  hidden = nil
  pinned = not ProgressReflectionSettings.disabled and (override or not inView()) or nil
  if not window then build() end
  applyStyle()
  window:Show()
  draw()
end

--- Shows or hides the meter as the settings ask.
function ns.MeterUpdateVisibility()
  stopFade()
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
    -- The result may have arrived while the meter was hidden for combat.
    scrollToResult()
  else
    draw()
  end
end

--- Hide meter in the meter's menu. Ending an override of /pr show loses nothing, so it does not ask.
function ns.HideMeterFromMenu()
  if pinned and not inView() then
    ns.SetMeterShown(false)
  else
    ns.Confirm(ns.T("confirm_hide_meter"), function() ns.SetMeterShown(false) end)
  end
end

--- The visibility setting was changed: it takes over again from an earlier /pr show or /pr hide.
function ns.MeterVisibilityChanged()
  pinned, hidden = nil, nil
  ns.MeterUpdateVisibility()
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
  if event == "PLAYER_REGEN_ENABLED" and ProgressReflectionSettings.meterVisibility == "combat" then
    -- Long enough to see where the fight ranks, and for as long as it is being looked at.
    if not pinned and window and window:IsShown() then fadeLeft = FADE end
  else
    ns.MeterUpdateVisibility()
  end
end)
