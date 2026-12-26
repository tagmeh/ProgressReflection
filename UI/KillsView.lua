-- The Kills tab: the saved kills of the chosen boss or mob, the best of each type marked.
---@class ProgressReflection
local ns = select(2, ...)

local ROW_HEIGHT = 20

-- Right-hand columns: where each starts and how wide it is.
local COLUMNS = {
  { label = "column_date", x = 6, width = 100 },
  { label = "column_length", x = 112, width = 50 },
  { x = 170, width = 130, type = "done" },
  { x = 306, width = 130, type = "taken" },
  { x = 442, width = 100, type = "healing" },
}

local killList
local bestKills = {} -- the shown boss's best kill of each type, marked in its column
-- How the list is sorted, or nil for its own order: most recent first.
local killSort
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
  return ("%s (%s)"):format(AbbreviateLargeNumbers(total), ns.FormatPerSecond(total / record.duration))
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
    -- On the chosen row and the one under the mouse.
    row.delete = CreateFrame("Button", nil, row, "UIPanelCloseButton")
    row.delete:SetSize(ROW_HEIGHT, ROW_HEIGHT)
    row.delete:SetPoint("RIGHT")
    local function hover() row.delete:SetShown(row.record == ns.selection.kill or row:IsMouseOver()) end
    row:SetScript("OnEnter", hover)
    row:SetScript("OnLeave", hover)
    row.delete:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(ns.T("delete_kill"))
      GameTooltip:Show()
    end)
    row.delete:SetScript("OnLeave", function()
      GameTooltip:Hide()
      hover()
    end)
    row.delete:SetScript("OnClick", function()
      local key, kill = ns.selection.key, row.record
      ---@cast key -nil
      ns.ConfirmDelete(ns.T("confirm_delete_kill", kill.date:sub(6, 16)), function() ns.DeleteFight(key, kill) end)
    end)
    row:SetScript("OnClick", function(self)
      ns.selection.kill = self.record
      ns.WindowRefresh()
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
  local selected = record == ns.selection.kill
  row.delete:SetShown(selected or row:IsMouseOver())
  if selected then
    row:LockHighlight()
  else
    row:UnlockHighlight()
  end
end

--- Fills the kill list with a boss's or mob's kills.
---@param chosen ProgressReflection.Boss
local function refresh(chosen)
  local kills = {}
  for _, record in ipairs(chosen.fights) do
    kills[#kills + 1] = record
  end
  -- With a single kill there is nothing to be the best of.
  for _, kind in ipairs(ns.TYPES) do
    bestKills[kind.key] = #kills > 1 and ns.BestFight(kills, kind.key, 1) or nil
  end
  ns.SortBy(kills, killSort, function(record) return sortValue(record, COLUMNS[killSort.column]) end)
  for i, column in ipairs(COLUMNS) do
    local label = column.label and ns.T(column.label)
    for _, kind in ipairs(ns.TYPES) do
      if kind.key == column.type then label = kind.label end
    end
    killHeadings[i]:SetSort(label, headingSort(killSort, i))
  end
  killList:SetDataProvider(CreateDataProvider(kills), ScrollBoxConstants.RetainScrollPosition)
end

--- Creates the contents of the Kills tab.
---@param view ProgressReflection.Widget
---@return fun(chosen: ProgressReflection.Boss) refresh
function ns.BuildKillsTab(view)
  local inset = view.Inset
  killList = ns.CreateList(view, "Button", ROW_HEIGHT, 0, initKill)
  killList:SetPoint("TOPLEFT", inset, "TOPLEFT", ns.PANEL_LEFT + 24, ns.LIST_Y)
  killList:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 6)
  for i, column in ipairs(COLUMNS) do
    killHeadings[i] = ns.CreateSortHeading(view, column.width, function()
      killSort = ns.NextSort(killSort, i)
      ns.WindowRefresh()
    end)
    killHeadings[i]:SetPoint("LEFT", inset, "TOPLEFT", ns.PANEL_LEFT + 24 + column.x, ns.HEADER_Y)
  end

  ns.CreateDivider(view, inset, ns.PANEL_LEFT + 24, -22)

  local legend = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  legend:SetPoint("BOTTOMLEFT", ns.PANEL_LEFT + 28, 10)
  legend:SetText(ns.T("best_legend"))
  return refresh
end
