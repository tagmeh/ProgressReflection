-- The Compare tab: an earlier kill's abilities next to the latest kill's, the same ability on the same line.
---@class ProgressReflection
local ns = select(2, ...)

local abilityList, typeName, note, pastDropdown, pastName, pastHeading, currentHeading
local earlier, best, shownPast = {}, nil, nil -- the kills before the latest, the best of them, the one compared
local lineSort -- nil: the abilities either fight did most with first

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

--- How the dropdown names an earlier kill: marked when it is the best of them or the one before the latest.
---@param record ProgressReflection.Record
---@return string
local function killName(record)
  local name = ns.KillName(record, record == best)
  if record ~= best and record == earlier[1] then return ns.T("tag_previous", name) end
  return name
end

--- Fills the tab for a boss or mob, the chosen kill and the meter type.
---@param chosen ProgressReflection.Boss
local function refresh(chosen)
  local kind = ns.SelectedType()
  local fights = chosen.fights
  local current, past = fights[1], nil
  earlier = {}
  for i = 2, #fights do
    earlier[#earlier + 1] = fights[i]
    if fights[i] == ns.selection.kill then past = fights[i] end
  end
  best = ns.BestFight(fights, kind.key, 2)
  past = past or best
  shownPast = past

  typeName:SetText(kind.label)
  -- With a single kill the dropdown stays, greyed out, so the row does not look empty.
  pastDropdown:SetEnabled(past ~= nil)
  pastName:SetText(past and killName(past) or ns.T("no_kill"))
  if past then
    pastName:SetTextColor(1, 0.82, 0)
  else
    pastName:SetTextColor(0.5, 0.5, 0.5)
  end
  pastHeading:SetSort(
    past and heading(ns.T("earlier"), past, kind.key) or "",
    lineSort and lineSort.column == "past" and lineSort or nil
  )
  currentHeading:SetSort(
    heading(ns.T("latest"), current, kind.key),
    lineSort and lineSort.column == "current" and lineSort or nil
  )
  local lines = pair(past, current, kind.key)
  ns.SortBy(lines, lineSort, function(line)
    local ability = line[lineSort.column]
    return ability and ability.total
  end)
  abilityList:SetDataProvider(CreateDataProvider(lines), ScrollBoxConstants.RetainScrollPosition)

  local problem
  if not current.spells or (past and not past.spells) then
    problem = "abilities_not_saved"
  elseif #lines == 0 then
    problem = "no_abilities"
  end
  note:SetText(problem and ns.T(problem) or "")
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

--- The earlier kills to compare with, each with its numbers for the meter type.
---@param root table
local function pastMenu(_, root)
  root:SetScrollMode(300)
  local kind = ns.SelectedType()
  local function isPast(record) return shownPast == record end
  local function choose(record)
    ns.selection.kill = record
    ns.WindowRefresh()
  end
  for _, record in ipairs(earlier) do
    root:CreateRadio(heading(killName(record), record, kind.key), isPast, choose, record)
  end
end

--- Creates the contents of the Compare tab.
---@param view ProgressReflection.Widget
---@return fun(chosen: ProgressReflection.Boss) refresh
function ns.BuildCompareTab(view)
  local inset = view.Inset
  -- One row: the earlier kill on the left, the meter type on the right, both as on the meter.
  pastDropdown = CreateFrame("DropdownButton", nil, view, "WowStyle1ArrowDropdownTemplate")
  pastDropdown:SetPoint("LEFT", inset, "TOPLEFT", ns.PANEL_LEFT + 24, ns.HEADER_Y)
  pastDropdown:SetupMenu(pastMenu)
  pastName = view:CreateFontString(nil, "OVERLAY", "GameFontNormalMed1")
  pastName:SetPoint("LEFT", pastDropdown, "RIGHT", 2, 0)

  typeName = view:CreateFontString(nil, "OVERLAY", "GameFontNormalMed1")
  local typeDropdown = CreateFrame("DropdownButton", nil, view, "WowStyle1ArrowDropdownTemplate")
  typeDropdown:SetPoint("RIGHT", typeName, "LEFT", -2, 0)
  typeName:SetPoint("RIGHT", inset, "TOPRIGHT", -22, ns.HEADER_Y)
  local function isSelected(key) return ns.SelectedType().key == key end
  typeDropdown:SetupMenu(function(_, root)
    for _, kind in ipairs(ns.TYPES) do
      root:CreateRadio(kind.label, isSelected, ns.SetMeterType, kind.key)
    end
  end)

  ns.CreateDivider(view, inset, ns.PANEL_LEFT + 24, -22)

  local height, spacing = ns.MeterStyle()
  abilityList = ns.CreateList(view, "Frame", height, spacing, initLine)
  abilityList:SetPoint("TOPLEFT", inset, "TOPLEFT", ns.PANEL_LEFT + 24, -60)
  abilityList:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 6)

  local function sortHeading(column, relativePoint)
    local button = ns.CreateSortHeading(view, 270, function()
      lineSort = ns.NextSort(lineSort, column)
      ns.WindowRefresh()
    end)
    button:SetPoint("BOTTOMLEFT", abilityList, relativePoint, 4, 4)
    return button
  end
  pastHeading = sortHeading("past", "TOPLEFT")
  currentHeading = sortHeading("current", "TOP")

  note = view:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  note:SetPoint("BOTTOMLEFT", ns.PANEL_LEFT + 28, 9)
  return refresh
end
