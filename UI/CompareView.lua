-- Ability comparison: the earlier kills of a boss on the left, then the chosen one's abilities next to the
-- latest kill's, the same ability on the same line.
---@class ProgressReflection
local ns = select(2, ...)

local KILLS_WIDTH = ns.PANEL_LEFT
local KILL_HEIGHT = 34

local view, killList, abilityList, typeName, bossDropdown, pastHeading, currentHeading
local selectedKey, selectedPast -- no past chosen: the default
local lineSort -- nil: the abilities either fight did most with first

--- The key of the boss fought last.
---@return string?
local function latestBoss()
  local boss = ns.ListedBosses()[1]
  return boss and boss.key
end

--- A record's per second value of one type.
---@param record ProgressReflection.Record
---@param type ProgressReflection.TypeKey
---@return number
local function perSecond(record, type) return record[type] / record.duration end

--- The heading over one side.
---@param text string?
---@param record ProgressReflection.Record?
---@param type ProgressReflection.TypeKey
---@return string
local function heading(text, record, type)
  if not record then return ns.T("no_kill") end
  return ns.T("compare_heading", text, ns.FormatAmount(record[type]), ns.FormatPerSecond(perSecond(record, type)))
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
  local best = current and ns.BestFight(fights, kind.key, 2)
  past = past or best
  for i, record in ipairs(kills) do
    local name = ns.KillName(record, record == best, i == 1)
    kills[i] = { record = record, name = name, chosen = record == past, type = kind.key }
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
    heading(ns.T("latest"), current, kind.key),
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
    note = ProgressReflectionSettings.bossesOnly and "no_boss_kills" or "no_kills"
  elseif not current.spells or (past and not past.spells) then
    note = "abilities_not_saved"
  elseif #lines == 0 then
    note = "no_abilities"
  end
  view.note:SetText(note and ns.T(note) or "")
end

--- Fills a row of the earlier kills.
---@param row ProgressReflection.Widget
---@param kill table record, name, chosen and type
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
  row.name:SetText(kill.name)
  row.value:SetText(
    ("%s (%s)"):format(ns.FormatAmount(record[kill.type]), ns.FormatPerSecond(perSecond(record, kill.type)))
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
  local box = CreateFrame("Frame", nil, view, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, view, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 0)
  local layout = CreateScrollBoxListLinearView()
  layout:SetElementExtent(height)
  layout:SetPadding(0, 0, 0, 0, spacing)
  layout:SetElementInitializer(frameType, init)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, layout)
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
  local text = view:CreateFontString(nil, "OVERLAY", font)
  text:SetPoint(point, relativeTo, relativePoint, x, y)
  text:SetWordWrap(false)
  return text
end

--- A mob on show makes way for a boss when the list is narrowed to bosses.
local function dropUnlisted()
  if not ProgressReflectionSettings.bossesOnly then return end
  for _, boss in ipairs(ns.ListedBosses()) do
    if boss.key == selectedKey then return end
  end
  selectedKey, selectedPast = nil, nil
end

--- Creates the view, hidden.
local function build()
  view = ns.CreateView("compare_kills", refresh, dropUnlisted)
  local inset = view.Inset

  local dropdown = CreateFrame("DropdownButton", nil, view, "WowStyle1ArrowDropdownTemplate")
  dropdown:SetPoint("TOPLEFT", 62, -30)
  local function isSelected(key) return ns.SelectedType().key == key end
  dropdown:SetupMenu(function(_, root)
    for _, kind in ipairs(ns.TYPES) do
      root:CreateRadio(kind.label, isSelected, ns.SetMeterType, kind.key)
    end
  end)
  typeName = createHeading("GameFontNormalMed1", "LEFT", dropdown, "RIGHT", 2, 0)

  bossDropdown = CreateFrame("DropdownButton", nil, view, "WowStyle2DropdownTemplate")
  bossDropdown:SetPoint("TOP", 0, -30)
  bossDropdown:SetWidth(260)
  local function isBoss(key) return selectedKey == key end
  local function chooseBoss(key)
    selectedKey, selectedPast = key, nil
    refresh()
  end
  bossDropdown:SetupMenu(function(_, root)
    root:SetScrollMode(400)
    for _, boss in ipairs(ns.ListedBosses()) do
      root:CreateRadio(boss.name, isBoss, chooseBoss, boss.key)
    end
  end)

  -- Where the saved kills view has its Compare button, so one click there and back.
  local back = ns.CreateViewButton(view, "saved_kills", function() ns.OpenKills(selectedKey, selectedPast) end)
  back:SetPoint("BOTTOMRIGHT", -150, 4)
  local close = ns.CreateViewButton(view, "close", ns.CloseWindow)
  close:SetPoint("BOTTOMRIGHT", -6, 4)

  local height, spacing = ns.MeterStyle()
  killList = createList("Button", KILL_HEIGHT, 2, initKill)
  killList:SetPoint("TOPLEFT", inset, "TOPLEFT", 6, -26)
  killList:SetPoint("BOTTOMRIGHT", inset, "BOTTOMLEFT", KILLS_WIDTH, 6)
  abilityList = createList("Frame", height, spacing, initLine)
  abilityList:SetPoint("TOPLEFT", inset, "TOPLEFT", KILLS_WIDTH + 24, -26)
  abilityList:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 6)

  createHeading("GameFontNormalSmall", "BOTTOMLEFT", killList, "TOPLEFT", 6, 6):SetText(ns.T("earlier_kills"))
  local function sortHeading(column, relativePoint)
    local button = ns.CreateSortHeading(view, 280, function()
      lineSort = ns.NextSort(lineSort, column)
      refresh()
    end)
    button:SetPoint("BOTTOMLEFT", abilityList, relativePoint, 4, 4)
    return button
  end
  pastHeading = sortHeading("past", "TOPLEFT")
  currentHeading = sortHeading("current", "TOP")

  view.note = createHeading("GameFontDisable", "BOTTOMLEFT", view, "BOTTOMLEFT", 12, 9)
end

--- Opens the comparison for a boss, optionally against a given earlier kill.
---@param key string? the meter's enemy if nil, else the one fought last
---@param record ProgressReflection.Record?
function ns.OpenCompare(key, record)
  if not view then build() end
  selectedKey, selectedPast = key or ns.MeterKey() or latestBoss(), record
  ns.ShowView(view)
end

--- Opens the window at the comparison of the meter's mob, or closes it if it shows that.
function ns.ToggleCompare()
  if ns.ViewShown(view) then
    ns.CloseWindow()
  else
    ns.OpenCompare()
  end
end
