-- The saved boss kills: bosses on the left, the chosen boss's kills on the right, in a standard panel.
---@class ProgressReflection
local ns = select(2, ...)

local ROW_HEIGHT = 20
local BOSS_WIDTH = 200

-- Right-hand columns: where each starts and how wide it is.
local COLUMNS = {
  { label = "column_date", x = 6, width = 90 },
  { label = "column_length", x = 100, width = 45 },
  { x = 150, width = 100, type = "done" },
  { x = 254, width = 100, type = "taken" },
  { x = 358, width = 80, type = "healing" },
}

local panel, bossList, killList, deleteKill, deleteBoss, compare
local selectedKey, selectedKill, selectedName
local bestKills = {} -- the shown boss's best kill of each type, marked in its column
-- How the two lists are sorted, or nil for their own order: most recent first.
local bossSort, killSort
---@type table
local bossHeading
---@type table[]
local killHeadings = {}

--- The sort, if this column leads it.
---@param sort ProgressReflection.Sort?
---@param column integer
---@return ProgressReflection.Sort?
local function headingSort(sort, column) return sort and sort.column == column and sort or nil end

--- What a kill is sorted by in a column: damage and healing by the per second value.
---@param record ProgressReflection.Record
---@param column table
---@return string|number
local function sortValue(record, column)
  if column.type then return record[column.type] / record.duration end
  if column.label == "column_date" then return record.date end
  return record.duration
end

--- A total with its per second value.
---@param record ProgressReflection.Record
---@param key ProgressReflection.TypeKey
---@return string
local function amount(record, key)
  local total = record[key]
  return ("%s (%s)"):format(
    AbbreviateLargeNumbers(total),
    AbbreviateLargeNumbers(math.floor(total / record.duration + 0.5))
  )
end

--- The text of one column of a kill.
---@param record ProgressReflection.Record
---@param column table
---@return string
local function cell(record, column)
  if column.type then return amount(record, column.type) end
  if column.label == "column_date" then return record.date:sub(6, 16) end
  return ns.T("seconds", record.duration)
end

--- A left aligned, single line text at a column.
---@param parent ProgressReflection.Widget
---@param font string
---@param x number
---@param width number
---@return ProgressReflection.Widget
local function createText(parent, font, x, width)
  local text = parent:CreateFontString(nil, "OVERLAY", font)
  text:SetPoint("LEFT", x, 0)
  text:SetWidth(width)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  return text
end

--- Keeps the chosen row highlighted.
---@param row ProgressReflection.Widget
---@param selected boolean
local function setSelected(row, selected)
  if selected then
    row:LockHighlight()
  else
    row:UnlockHighlight()
  end
end

--- Fills both lists from the saved kills.
local function refresh()
  local bosses = ns.Bosses()
  local chosen
  for _, boss in ipairs(bosses) do
    if boss.key == selectedKey then chosen = boss end
  end
  chosen = chosen or bosses[1]
  selectedKey, selectedName = chosen and chosen.key, chosen and chosen.name

  local kills, stillThere = {}, false
  for _, record in ipairs(chosen and chosen.fights or {}) do
    kills[#kills + 1] = record
    stillThere = stillThere or record == selectedKill
  end
  if not stillThere then selectedKill = nil end
  -- With a single kill there is nothing to be the best of.
  for _, kind in ipairs(ns.TYPES) do
    bestKills[kind.key] = #kills > 1 and ns.BestFight(kills, kind.key, 1) or nil
  end

  -- Sorted only now, so the boss picked by default stays the most recent one.
  ns.SortBy(bosses, bossSort, function(boss) return boss.name end)
  ns.SortBy(kills, killSort, function(record) return sortValue(record, COLUMNS[killSort.column]) end)
  bossHeading:SetSort(ns.T("column_boss"), bossSort)
  for i, column in ipairs(COLUMNS) do
    local label = column.label and ns.T(column.label)
    for _, kind in ipairs(ns.TYPES) do
      if kind.key == column.type then label = kind.label end
    end
    killHeadings[i]:SetSort(label, headingSort(killSort, i))
  end

  bossList:SetDataProvider(CreateDataProvider(bosses), ScrollBoxConstants.RetainScrollPosition)
  killList:SetDataProvider(CreateDataProvider(kills), ScrollBoxConstants.RetainScrollPosition)
  panel.empty:SetShown(not chosen)
  deleteKill:SetEnabled(selectedKill ~= nil)
  deleteBoss:SetEnabled(chosen ~= nil)
  compare:SetEnabled(chosen ~= nil)
end

--- Fills a row of the boss list.
---@param row ProgressReflection.Widget
---@param boss ProgressReflection.Boss
local function initBoss(row, boss)
  if not row.name then
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.name = createText(row, "GameFontNormal", 6, BOSS_WIDTH - 40)
    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.count:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnClick", function(self)
      selectedKey, selectedKill = self.boss.key, nil
      refresh()
    end)
  end
  row.boss = boss
  row.name:SetText(boss.name)
  row.count:SetText(#boss.fights)
  setSelected(row, boss.key == selectedKey)
end

--- Fills a row of the kill list.
---@param row ProgressReflection.Widget
---@param record ProgressReflection.Record
local function initKill(row, record)
  if not row.cells then
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.cells = {}
    for i, column in ipairs(COLUMNS) do
      row.cells[i] = createText(row, "GameFontHighlightSmall", column.x, column.width)
    end
    row:SetScript("OnClick", function(self)
      selectedKill = self.record
      refresh()
    end)
  end
  row.record = record
  for i, column in ipairs(COLUMNS) do
    row.cells[i]:SetText(cell(record, column))
    if column.type then
      -- A zero is no achievement, except as damage taken.
      local best = bestKills[column.type] == record and (record[column.type] > 0 or column.type == "taken")
      if best then
        row.cells[i]:SetTextColor(0.1, 1, 0.1)
      else
        row.cells[i]:SetTextColor(1, 1, 1)
      end
    end
  end
  setSelected(row, record == selectedKill)
end

--- A scrolling list with its scroll bar.
---@param init fun(row: table, item: any)
---@return table
local function createList(init)
  local box = CreateFrame("Frame", nil, panel, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, panel, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ROW_HEIGHT)
  view:SetElementInitializer("Button", init)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
  return box
end

--- A button in the game's style.
---@param label string locale key
---@param onClick fun()
---@return table
local function createButton(label, onClick)
  local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  button:SetSize(140, 22)
  button:SetText(ns.T(label))
  button:SetScript("OnClick", onClick)
  return button
end

--- Deleting cannot be undone, so it is confirmed first.
---@param text string
---@param action fun()
local function confirm(text, action)
  ns.Confirm(text, function()
    action()
    ns.KillsChanged()
    ns.MeterKillsChanged()
  end)
end

--- Creates the panel, hidden.
local function build()
  panel = CreateFrame("Frame", "ProgressReflectionKills", UIParent, "ButtonFrameTemplate")
  panel:SetSize(700, 420)
  panel:SetPoint("CENTER")
  panel:SetFrameStrata("HIGH")
  panel:SetToplevel(true)
  panel:SetClampedToScreen(true)
  panel:SetMovable(true)
  panel:EnableMouse(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", panel.StartMoving)
  panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
  panel:SetTitle(ns.T("saved_kills"))
  panel:SetPortraitToAsset("Interface\\Icons\\INV_Misc_PocketWatch_01")
  table.insert(UISpecialFrames, "ProgressReflectionKills") -- closes with Escape

  local inset = panel.Inset
  bossList = createList(initBoss)
  bossList:SetPoint("TOPLEFT", inset, "TOPLEFT", 6, -26)
  bossList:SetPoint("BOTTOMRIGHT", inset, "BOTTOMLEFT", BOSS_WIDTH, 6)
  killList = createList(initKill)
  killList:SetPoint("TOPLEFT", inset, "TOPLEFT", BOSS_WIDTH + 24, -26)
  killList:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 6)

  bossHeading = ns.CreateSortHeading(panel, BOSS_WIDTH - 40, function()
    bossSort = ns.NextSort(bossSort, "name", true)
    refresh()
  end)
  bossHeading:SetPoint("BOTTOMLEFT", bossList, "TOPLEFT", 6, 4)
  for i, column in ipairs(COLUMNS) do
    killHeadings[i] = ns.CreateSortHeading(panel, column.width, function()
      killSort = ns.NextSort(killSort, i)
      refresh()
    end)
    killHeadings[i]:SetPoint("BOTTOMLEFT", killList, "TOPLEFT", column.x, 4)
  end

  local legend = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  legend:SetPoint("BOTTOMLEFT", 158, 10)
  legend:SetText(ns.T("best_legend"))

  panel.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  panel.empty:SetPoint("CENTER", inset)
  panel.empty:SetText(ns.T("no_kills"))

  deleteBoss = createButton("delete_boss", function()
    local key = selectedKey
    confirm(ns.T("confirm_delete_boss", selectedName), function() ns.DeleteBoss(key) end)
  end)
  deleteBoss:SetPoint("BOTTOMLEFT", 6, 4)
  deleteKill = createButton("delete_kill", function()
    local key, record = selectedKey, selectedKill
    confirm(ns.T("confirm_delete_kill", record.date:sub(6, 16)), function() ns.DeleteFight(key, record) end)
  end)
  deleteKill:SetPoint("BOTTOMRIGHT", -6, 4)
  -- The selected kill against the latest; the latest itself gets the default opponent.
  compare = createButton("compare", function()
    local fights = ns.PastFights(selectedKey)
    ---@cast fights -nil
    ns.OpenCompare(selectedKey, selectedKill ~= fights[1] and selectedKill or nil)
  end)
  compare:SetPoint("RIGHT", deleteKill, "LEFT", -4, 0)
  panel:Hide()
end

--- Opens or closes the saved kills window.
function ns.ToggleKills()
  if not panel then build() end
  panel:SetShown(not panel:IsShown())
  if not panel:IsShown() then return end
  -- At the meter's enemy, else the one fought last.
  selectedKey, selectedKill = ns.MeterKey(), nil
  refresh()
end

--- Redraws the windows that list saved kills.
function ns.KillsChanged()
  if panel and panel:IsShown() then refresh() end
  ns.CompareRefresh()
end
