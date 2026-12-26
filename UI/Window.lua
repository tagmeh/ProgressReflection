-- The saved kills window: bosses and mobs on the left, and on the right the chosen one's kills or their
-- comparison, on two tabs.
---@class ProgressReflection
local ns = select(2, ...)

local NAME = "ProgressReflectionWindow"
local ROW_HEIGHT = 20
local KILLS, COMPARE = 1, 2

-- The width of the mob list; the tabs fill the rest.
ns.PANEL_LEFT = 200
-- Down from the top of the inset: the middle of the row of headings and dropdowns, and the lists under it.
ns.HEADER_Y, ns.LIST_Y = -18, -42

-- The chosen boss or mob, and the chosen kill of it. The tabs share both.
---@type { key: string?, kill: ProgressReflection.Record? }
ns.selection = {}

local window, bossList, bossHeading, countHeading, bossFilter, deleteBoss, empty
local tabs = {} -- per tab: view, and refresh(chosen)
local shownTab = KILLS
local pinned -- a mob asked for by name stays listed, even when "Bosses only" leaves it out
local bossSort -- nil: most recent first

--- What the list shows.
---@return ProgressReflection.Boss[]
local function listed()
  local bosses = ns.ListedBosses()
  if not pinned then return bosses end
  for _, boss in ipairs(bosses) do
    if boss.key == pinned then return bosses end
  end
  for _, boss in ipairs(ns.Bosses()) do
    if boss.key == pinned then bosses[#bosses + 1] = boss end
  end
  return bosses
end

--- Redraws the window if it is open.
function ns.WindowRefresh()
  if not window or not window:IsShown() then return end
  local bosses = listed()
  local chosen
  for _, boss in ipairs(bosses) do
    if boss.key == ns.selection.key then chosen = boss end
  end
  chosen = chosen or bosses[1]
  ns.selection.key = chosen and chosen.key

  local stillThere = false
  for _, record in ipairs(chosen and chosen.fights or {}) do
    stillThere = stillThere or record == ns.selection.kill
  end
  if not stillThere then ns.selection.kill = nil end

  -- Sorted only now, so the mob picked by default stays the most recent one.
  ns.SortBy(bosses, bossSort, function(boss)
    if bossSort.column == "count" then return #boss.fights end
    return boss.name
  end)
  bossHeading:SetSort(ns.T("column_boss"), bossSort and bossSort.column == "name" and bossSort or nil)
  countHeading:SetSort(ns.T("column_kills"), bossSort and bossSort.column == "count" and bossSort or nil)
  bossList:SetDataProvider(CreateDataProvider(bosses), ScrollBoxConstants.RetainScrollPosition)
  bossFilter:SetChecked(ProgressReflectionSettings.bossesOnly == true)
  deleteBoss:SetEnabled(chosen ~= nil)
  empty:SetText(ns.T(ProgressReflectionSettings.bossesOnly and "no_boss_kills" or "no_kills"))
  empty:SetShown(not chosen)

  local tab = tabs[shownTab]
  tab.view:SetShown(chosen ~= nil)
  if chosen then tab.refresh(chosen) end
end

--- Puts a tab in front.
---@param id integer
local function showTab(id)
  shownTab = id
  PanelTemplates_SetTab(window, id)
  for i, tab in ipairs(tabs) do
    tab.view:SetShown(i == id)
  end
end

--- Fills a row of the mob list.
---@param row ProgressReflection.Widget
---@param boss ProgressReflection.Boss
local function initBoss(row, boss)
  if not row.name then
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetWidth(ns.PANEL_LEFT - 40)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.count:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnClick", function(self)
      ns.selection.key, ns.selection.kill = self.boss.key, nil
      ns.WindowRefresh()
    end)
  end
  row.boss = boss
  row.name:SetText(boss.name)
  row.count:SetText(#boss.fights)
  if boss.key == ns.selection.key then
    row:LockHighlight()
  else
    row:UnlockHighlight()
  end
end

--- A scrolling list with its scroll bar.
---@param parent ProgressReflection.Widget
---@param frameType string
---@param height number
---@param spacing number
---@param init fun(row: table, item: any)
---@return ProgressReflection.Widget
function ns.CreateList(parent, frameType, height, spacing, init)
  local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 0)
  local layout = CreateScrollBoxListLinearView()
  layout:SetElementExtent(height)
  layout:SetPadding(0, 0, 0, 0, spacing)
  layout:SetElementInitializer(frameType, init)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, layout)
  return box
end

--- The game's own settings divider, under a row of headings or dropdowns.
---@param parent ProgressReflection.Widget
---@param inset ProgressReflection.Widget
---@param left number from the left edge of the inset
---@param right number from its right edge, or from its left one if positive
function ns.CreateDivider(parent, inset, left, right)
  local divider = parent:CreateTexture(nil, "ARTWORK")
  divider:SetAtlas("Options_HorizontalDivider", true)
  divider:SetPoint("LEFT", inset, "TOPLEFT", left, -35)
  divider:SetPoint("RIGHT", inset, right > 0 and "TOPLEFT" or "TOPRIGHT", right, -35)
end

--- A button along the bottom of the window.
---@param label string locale key
---@param onClick fun()
---@return ProgressReflection.Widget
local function createButton(label, onClick)
  local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
  button:SetSize(140, 22)
  button:SetText(ns.T(label))
  button:SetScript("OnClick", onClick)
  return button
end

--- One tab above the right side, and the frame its contents go in.
---@param id integer
---@param label string locale key
---@param build fun(view: table): fun(chosen: ProgressReflection.Boss)
local function createTab(id, label, build)
  local button = CreateFrame("Button", nil, window, "PanelTopTabButtonTemplate")
  button:SetID(id)
  button:SetText(ns.T(label))
  button:SetScript("OnClick", function()
    showTab(id)
    ns.WindowRefresh()
  end)
  if id == KILLS then
    button:SetPoint("BOTTOMLEFT", window.Inset, "TOPLEFT", ns.PANEL_LEFT + 24, -2)
  else
    button:SetPoint("LEFT", tabs[id - 1].button, "RIGHT", 2, 0)
  end
  local view = CreateFrame("Frame", nil, window)
  view:SetAllPoints()
  view.Inset = window.Inset
  view:Hide()
  tabs[id] = { button = button, view = view, refresh = build(view) }
end

--- Creates the window, hidden.
local function build()
  window = CreateFrame("Frame", NAME, UIParent, "ButtonFrameTemplate")
  window:SetSize(820, 440)
  window:SetPoint("CENTER")
  window:SetFrameStrata("HIGH")
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  window:SetMovable(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", window.StopMovingOrSizing)
  window:SetTitle(ns.T("saved_kills"))
  window:SetPortraitToAsset("Interface\\Icons\\INV_Misc_PocketWatch_01")
  table.insert(UISpecialFrames, NAME) -- closes with Escape
  local inset = window.Inset

  bossFilter = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
  bossFilter:SetSize(24, 24)
  bossFilter:SetPoint("TOPLEFT", 92, -31)
  local label = bossFilter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("LEFT", bossFilter, "RIGHT", 2, 0)
  label:SetText(ns.T("bosses_only"))
  bossFilter:SetScript("OnClick", function(self)
    ProgressReflectionSettings.bossesOnly = self:GetChecked() and true or false
    pinned = nil
    ns.WindowRefresh()
  end)

  bossList = ns.CreateList(window, "Button", ROW_HEIGHT, 0, initBoss)
  bossList:SetPoint("TOPLEFT", inset, "TOPLEFT", 6, ns.LIST_Y)
  bossList:SetPoint("BOTTOMRIGHT", inset, "BOTTOMLEFT", ns.PANEL_LEFT, 6)
  bossHeading = ns.CreateSortHeading(window, ns.PANEL_LEFT - 56, function()
    bossSort = ns.NextSort(bossSort, "name", true)
    ns.WindowRefresh()
  end)
  bossHeading:SetPoint("LEFT", inset, "TOPLEFT", 12, ns.HEADER_Y)
  -- Over the counts; the most first.
  countHeading = ns.CreateSortHeading(window, 40, function()
    bossSort = ns.NextSort(bossSort, "count")
    ns.WindowRefresh()
  end)
  countHeading:SetPoint("RIGHT", inset, "TOPLEFT", ns.PANEL_LEFT, ns.HEADER_Y)
  ns.CreateDivider(window, inset, 6, ns.PANEL_LEFT)

  deleteBoss = createButton("delete_boss", function()
    local key = ns.selection.key --[[@as string]]
    local fights = ns.PastFights(key)
    ---@cast fights -nil
    ns.ConfirmDelete(
      ns.T("confirm_delete_boss", fights[1].name or key:match("^mob:(.*)") or key),
      function() ns.DeleteBoss(key) end
    )
  end)
  deleteBoss:SetPoint("BOTTOMLEFT", 6, 4)
  local close = createButton("close", function() window:Hide() end)
  close:SetPoint("BOTTOMRIGHT", -6, 4)

  empty = window:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  empty:SetPoint("CENTER", inset, "CENTER", ns.PANEL_LEFT / 2, 0)

  createTab(KILLS, "tab_kills", ns.BuildKillsTab)
  createTab(COMPARE, "compare", ns.BuildCompareTab)
  PanelTemplates_SetNumTabs(window, #tabs)
  window:Hide()
end

--- Deleting cannot be undone, so it is confirmed first.
---@param text string
---@param action fun()
function ns.ConfirmDelete(text, action)
  ns.Confirm(text, function()
    action()
    ns.WindowRefresh()
    ns.MeterKillsChanged()
  end)
end

--- Opens the window at a tab and a mob.
---@param tab integer
---@param key string? the one fought last if nil or not listed
---@param record ProgressReflection.Record?
---@param pin boolean? list the mob even if "Bosses only" leaves it out
local function open(tab, key, record, pin)
  if not window then build() end
  ns.selection.key, ns.selection.kill = key, record
  pinned = pin and key or nil
  showTab(tab)
  window:Show()
  ns.WindowRefresh()
  local index = bossList:FindElementDataIndexByPredicate(function(boss) return boss.key == ns.selection.key end)
  if index then bossList:ScrollToElementDataIndex(index) end
end

--- Closes the window if it shows this tab, else opens it there at the meter's mob.
---@param tab integer
local function toggle(tab)
  if window and window:IsShown() and shownTab == tab then
    window:Hide()
  else
    open(tab, ns.MeterKey())
  end
end

--- Opens or closes the saved kills.
function ns.ToggleKills() toggle(KILLS) end

--- The meter menu's one entry: closes the window at whichever tab, else opens the saved kills.
function ns.ToggleWindow()
  if window and window:IsShown() then
    window:Hide()
  else
    ns.ToggleKills()
  end
end

--- Opens or closes the comparison.
function ns.ToggleCompare() toggle(COMPARE) end

--- Opens the comparison for a mob, optionally against a given earlier kill.
---@param key string? the meter's mob if nil, else the one fought last
---@param record ProgressReflection.Record?
function ns.OpenCompare(key, record) open(COMPARE, key or ns.MeterKey(), record, key ~= nil) end
