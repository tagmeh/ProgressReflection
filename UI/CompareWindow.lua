-- Ability comparison: the earlier kills of a boss on the left, then the chosen one's abilities next to the
-- latest kill's, the same ability on the same line.
---@class ProgressReflection
local ns = select(2, ...)

local KILLS_WIDTH = 170
local KILL_HEIGHT = 34

local panel, killList, abilityList, typeName, bossDropdown, pastHeading, currentHeading
local selectedKey, selectedPast -- no past chosen: the default
local lineSort -- nil: the abilities either fight did most with first

--- The key of the boss fought last.
---@return string?
local function latestBoss()
  local boss = ns.Bosses()[1]
  return boss and boss.key
end

--- A record's per second value of one type.
---@param record ProgressReflection.Record
---@param type ProgressReflection.TypeKey
---@return number
local function perSecond(record, type) return record[type] / record.duration end

--- The kill to beat: the best of the earlier ones. For damage taken, the less the better.
---@param fights ProgressReflection.Record[]
---@param type ProgressReflection.TypeKey
---@return ProgressReflection.Record?
local function defaultPast(fights, type)
  local sign = type == "taken" and -1 or 1
  local best
  for i = 2, #fights do
    if not best or sign * perSecond(fights[i], type) > sign * perSecond(best, type) then best = fights[i] end
  end
  return best
end

--- The heading over one side.
---@param text string?
---@param record ProgressReflection.Record?
---@param type ProgressReflection.TypeKey
---@return string
local function heading(text, record, type)
  if not record then return ns.T("no_kill") end
  return ns.T("compare_heading", text, ns.FormatAmount(record[type]), ns.FormatAmount(perSecond(record, type)))
end

--- One line per ability either fight used, the larger first.
---@param past ProgressReflection.Record?
---@param current ProgressReflection.Record?
---@param type ProgressReflection.TypeKey
---@return table[] lines
local function pair(past, current, type)
  local lines, byName = {}, {}
  local function add(record, side)
    for _, ability in ipairs(record and ns.Abilities(record, type) or {}) do
      ---@type table<string, any>
      local line = byName[ability.name]
      if not line then
        line = { max = 0 }
        byName[ability.name] = line
        lines[#lines + 1] = line
      end
      line[side] = ability
      line.max = math.max(line.max, ability.total)
    end
  end
  add(past, "past")
  add(current, "current")
  table.sort(lines, function(a, b) return a.max > b.max end)
  -- Every bar on one scale, so lines and sides can be compared by eye.
  local scale = lines[1] and lines[1].max
  for _, line in ipairs(lines) do
    line.scale = scale
  end
  return lines
end

--- Fills the window for the chosen boss, kill and meter type.
local function refresh()
  local kind = ns.SelectedType()
  local fights = selectedKey and ns.PastFights(selectedKey)
  if not fights then
    selectedKey, selectedPast = latestBoss(), nil
    fights = selectedKey and ns.PastFights(selectedKey)
  end

  local current, past, kills = fights and fights[1], nil, {}
  for i = 2, fights and #fights or 1 do
    ---@cast fights -nil
    kills[#kills + 1] = fights[i]
    if fights[i] == selectedPast then past = selectedPast end
  end
  past = past or (current and defaultPast(fights, kind.key))
  for i, record in ipairs(kills) do
    kills[i] = { record = record, chosen = record == past, type = kind.key }
  end

  typeName:SetText(kind.label)
  -- Regenerated so the dropdown's text follows the boss on show.
  bossDropdown:GenerateMenu()
  bossDropdown:SetShown(current ~= nil)
  pastHeading:SetSort(
    heading(past and past.date:sub(6, 16), past, kind.key),
    lineSort and lineSort.column == "past" and lineSort or nil
  )
  currentHeading:SetSort(
    heading(ns.T("current"), current, kind.key),
    lineSort and lineSort.column == "current" and lineSort or nil
  )
  killList:SetDataProvider(CreateDataProvider(kills), ScrollBoxConstants.RetainScrollPosition)
  local lines = pair(past, current, kind.key)
  ns.SortBy(lines, lineSort, function(line)
    local ability = line[lineSort.column]
    return ability and ability.total
  end)
  abilityList:SetDataProvider(CreateDataProvider(lines), ScrollBoxConstants.RetainScrollPosition)

  local note
  if not current then
    note = "no_kills"
  elseif not current.spells or (past and not past.spells) then
    note = "abilities_not_saved"
  elseif #lines == 0 then
    note = "no_abilities"
  end
  panel.note:SetText(note and ns.T(note) or "")
end

--- Fills a row of the earlier kills.
---@param row ProgressReflection.Widget
---@param kill table record, chosen and type
local function initKill(row, kill)
  if not row.name then
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("TOPLEFT", 6, -4)
    row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.value:SetPoint("BOTTOMLEFT", 6, 4)
    row:SetScript("OnClick", function(self)
      selectedPast = self.record
      refresh()
    end)
  end
  local record = kill.record
  row.record = record
  row.name:SetText(ns.T("kill_row", record.date:sub(6, 16), record.duration))
  row.value:SetText(
    ("%s (%s)"):format(ns.FormatAmount(record[kill.type]), ns.FormatAmount(perSecond(record, kill.type)))
  )
  if kill.chosen then
    row:LockHighlight()
  else
    row:UnlockHighlight()
  end
end

--- Fills one ability line, past on the left and current on the right.
---@param frame ProgressReflection.Widget
---@param line table
local function initLine(frame, line)
  if not frame.past then
    frame.past = ns.SkinRow(CreateFrame("Frame", nil, frame))
    frame.past:SetPoint("TOPLEFT")
    frame.past:SetPoint("RIGHT", frame, "CENTER", -4, 0)
    frame.current = ns.SkinRow(CreateFrame("Frame", nil, frame))
    frame.current:SetPoint("TOPLEFT", frame, "TOP", 4, 0)
    frame.current:SetPoint("RIGHT")
  end
  for _, side in ipairs({ "past", "current" }) do
    local row, ability = frame[side], line[side]
    ns.StyleRow(row)
    row:SetShown(ability ~= nil)
    if ability then ns.ShowAbility(row, ability, line.scale) end
  end
end

--- A scrolling list with its scroll bar.
---@param frameType string
---@param height number
---@param spacing number
---@param init fun(row: table, item: any)
---@return table
local function createList(frameType, height, spacing, init)
  local box = CreateFrame("Frame", nil, panel, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, panel, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(height)
  view:SetPadding(0, 0, 0, 0, spacing)
  view:SetElementInitializer(frameType, init)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
  return box
end

--- A single line text anchored to a region.
---@param font string
---@param point string
---@param relativeTo ProgressReflection.Widget
---@param relativePoint string
---@param x number
---@param y number
---@return ProgressReflection.Widget
local function createHeading(font, point, relativeTo, relativePoint, x, y)
  local text = panel:CreateFontString(nil, "OVERLAY", font)
  text:SetPoint(point, relativeTo, relativePoint, x, y)
  text:SetWordWrap(false)
  return text
end

--- Creates the panel, hidden.
local function build()
  panel = CreateFrame("Frame", "ProgressReflectionCompare", UIParent, "ButtonFrameTemplate")
  panel:SetSize(820, 440)
  panel:SetPoint("CENTER")
  panel:SetFrameStrata("HIGH")
  panel:SetToplevel(true)
  panel:SetClampedToScreen(true)
  panel:SetMovable(true)
  panel:EnableMouse(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", panel.StartMoving)
  panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
  panel:SetTitle(ns.T("compare_kills"))
  panel:SetPortraitToAsset("Interface\\Icons\\INV_Misc_PocketWatch_01")
  table.insert(UISpecialFrames, "ProgressReflectionCompare")
  local inset = panel.Inset

  local dropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle1ArrowDropdownTemplate")
  dropdown:SetPoint("TOPLEFT", 62, -30)
  local function isSelected(key) return ns.SelectedType().key == key end
  local function choose(key)
    ProgressReflectionSettings.meterType = key
    refresh()
  end
  dropdown:SetupMenu(function(_, root)
    for _, kind in ipairs(ns.TYPES) do
      root:CreateRadio(kind.label, isSelected, choose, kind.key)
    end
  end)
  typeName = createHeading("GameFontNormalMed1", "LEFT", dropdown, "RIGHT", 2, 0)

  bossDropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle2DropdownTemplate")
  bossDropdown:SetPoint("TOP", 0, -30)
  bossDropdown:SetWidth(260)
  local function isBoss(key) return selectedKey == key end
  local function chooseBoss(key)
    selectedKey, selectedPast = key, nil
    refresh()
  end
  bossDropdown:SetupMenu(function(_, root)
    root:SetScrollMode(400)
    for _, boss in ipairs(ns.Bosses()) do
      root:CreateRadio(boss.name, isBoss, chooseBoss, boss.key)
    end
  end)

  local height, spacing = ns.MeterStyle()
  killList = createList("Button", KILL_HEIGHT, 2, initKill)
  killList:SetPoint("TOPLEFT", inset, "TOPLEFT", 6, -26)
  killList:SetPoint("BOTTOMRIGHT", inset, "BOTTOMLEFT", KILLS_WIDTH, 6)
  abilityList = createList("Frame", height, spacing, initLine)
  abilityList:SetPoint("TOPLEFT", inset, "TOPLEFT", KILLS_WIDTH + 24, -26)
  abilityList:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 6)

  createHeading("GameFontNormalSmall", "BOTTOMLEFT", killList, "TOPLEFT", 6, 6):SetText(ns.T("earlier_kills"))
  local function sortHeading(column, relativePoint)
    local button = ns.CreateSortHeading(panel, 280, function()
      lineSort = ns.NextSort(lineSort, column)
      refresh()
    end)
    button:SetPoint("BOTTOMLEFT", abilityList, relativePoint, 4, 4)
    return button
  end
  pastHeading = sortHeading("past", "TOPLEFT")
  currentHeading = sortHeading("current", "TOP")

  panel.note = createHeading("GameFontDisable", "BOTTOM", panel, "BOTTOM", 0, 8)
  panel:Hide()
end

--- Opens the comparison for a boss, optionally against a given earlier kill.
---@param key string? the last one fought if nil
---@param record ProgressReflection.Record?
function ns.OpenCompare(key, record)
  if not panel then build() end
  selectedKey, selectedPast = key or latestBoss(), record
  panel:Show()
  refresh()
end

--- Redraws the comparison if it is open.
function ns.CompareRefresh()
  if panel and panel:IsShown() then refresh() end
end
