-- The addon's one window for saved kills, and what its views share. A view fills the window; one shows at a time.
---@class ProgressReflection
local ns = select(2, ...)

local NAME = "ProgressReflectionWindow"

local window, bossFilter
local views = {}
local shown -- the view last put in the window

-- The width of the list on the left in every view, so the divider stays put.
ns.PANEL_LEFT = 200

--- Redraws the window if it is open.
function ns.WindowRefresh()
  if not window or not window:IsShown() then return end
  bossFilter:SetChecked(ProgressReflectionSettings.bossesOnly == true)
  shown.refresh()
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
  window:SetPortraitToAsset("Interface\\Icons\\INV_Misc_PocketWatch_01")
  table.insert(UISpecialFrames, NAME) -- closes with Escape

  bossFilter = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
  bossFilter:SetSize(24, 24)
  bossFilter:SetPoint("TOPRIGHT", -100, -29)
  local label = bossFilter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("LEFT", bossFilter, "RIGHT", 2, 0)
  label:SetText(ns.T("bosses_only"))
  bossFilter:SetScript("OnClick", function(self)
    ProgressReflectionSettings.bossesOnly = self:GetChecked() and true or false
    if shown.onFilter then shown.onFilter() end
    ns.WindowRefresh()
  end)
  window:Hide()
end

--- A new view of the window, hidden.
---@param title string locale key of the window's title while it shows
---@param refresh fun() fills the view
---@param onFilter fun()? runs when "Bosses only" is clicked on this view, before the refresh
---@return ProgressReflection.Widget view what its lists and buttons go in; it has the window's Inset
function ns.CreateView(title, refresh, onFilter)
  if not window then build() end
  local view = CreateFrame("Frame", nil, window)
  view:SetAllPoints()
  view.Inset = window.Inset
  view.title, view.refresh, view.onFilter = title, refresh, onFilter
  view:Hide()
  views[#views + 1] = view
  return view
end

--- Puts a view in the window, and opens it.
---@param view ProgressReflection.Widget
function ns.ShowView(view)
  for _, other in ipairs(views) do
    other:SetShown(other == view)
  end
  shown = view
  window:SetTitle(ns.T(view.title))
  window:Show()
  ns.WindowRefresh()
end

--- Closes the window.
function ns.CloseWindow() window:Hide() end

--- Whether the window is open at this view.
---@param view ProgressReflection.Widget? nil before it is first opened
---@return boolean
function ns.ViewShown(view) return view ~= nil and view == shown and window:IsShown() end

--- A button along the bottom of a view.
---@param view ProgressReflection.Widget
---@param label string locale key
---@param onClick fun()
---@return ProgressReflection.Widget
function ns.CreateViewButton(view, label, onClick)
  local button = CreateFrame("Button", nil, view, "UIPanelButtonTemplate")
  button:SetSize(140, 22)
  button:SetText(ns.T(label))
  button:SetScript("OnClick", onClick)
  return button
end
