-- The damage per ability window beside the meter that a click on a row opens, like the breakdown of the
-- game's damage meter. In combat the meter's spell fields are secret: they are only passed on to widgets and
-- spell lookups.
-- The API definitions type unit tokens too narrowly.
---@diagnostic disable: param-type-mismatch
---@class ProgressReflection
local ns = select(2, ...)

local window, meter, box, title
local shown, shownType, label -- "live" for the fight in progress, else a saved record

--- The current meter session as the game gives it: already sorted, and secret during combat.
---@param meterType integer
---@return ProgressReflection.Ability[] list
---@return number? max
local function liveAbilities(meterType)
  local session = ns.NewestSession()
  local source = session
    and C_DamageMeter.GetCombatSessionSourceFromID(session.sessionID, meterType, UnitGUID("player"))
  local list = {}
  for i, spell in ipairs(source and source.combatSpells or {}) do
    list[i] = { live = true, id = spell.spellID, total = spell.totalAmount, perSecond = spell.amountPerSecond }
  end
  return list, source and source.maxAmount
end

--- Fills the window for what it shows and the selected meter type.
local function render()
  local kind = ns.SelectedType()
  shownType = kind.key
  local list, max
  if shown == "live" then
    list, max = liveAbilities(kind.meterType)
  else
    list = ns.Abilities(shown, kind.key)
    max = list and list[1] and list[1].total
  end
  title:SetText(label .. ": " .. kind.label)
  window.empty:SetText(ns.T(list and "no_abilities" or "abilities_not_saved"))
  window.empty:SetShown(not list or #list == 0)
  for _, ability in ipairs(list or {}) do
    ability.max = max
  end
  box:SetDataProvider(CreateDataProvider(list or {}), ScrollBoxConstants.RetainScrollPosition)
end

--- Creates the window, hidden.
---@param parent ProgressReflection.Widget
local function build(parent)
  window = CreateFrame("Frame", "ProgressReflectionAbilities", parent)
  window:SetSize(320, 240)
  window:SetFrameStrata("HIGH")
  window:SetClampedToScreen(true)
  window:EnableMouse(true)

  local background = window:CreateTexture(nil, "BACKGROUND")
  background:SetAtlas("common-dropdown-bg")
  background:SetAllPoints()

  title = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 20, -15)
  title:SetPoint("RIGHT", -34, 0)
  title:SetJustifyH("LEFT")
  title:SetWordWrap(false)
  local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -5, -5)

  box = CreateFrame("Frame", nil, window, "WowScrollBoxList")
  box:SetPoint("TOPLEFT", 18, -36)
  box:SetPoint("BOTTOMRIGHT", -32, 17)
  local bar = CreateFrame("EventFrame", nil, window, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 5, -4)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 5, 4)
  local height, spacing = ns.MeterStyle()
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(height)
  view:SetPadding(0, 0, 0, 0, spacing)
  view:SetElementInitializer("Frame", function(row, ability)
    if not row.bar then ns.SkinRow(row) end
    ns.StyleRow(row)
    ns.ShowAbility(row, ability, ability.max)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)

  window.empty = window:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  window.empty:SetPoint("CENTER")

  -- As on the game's meter, a click elsewhere closes the breakdown.
  window:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
  window:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
  window:SetScript("OnEvent", function(self)
    if not self:IsMouseOver() and not meter:IsMouseOver() then self:Hide() end
  end)
  window:Hide()
end

--- Whether the mouse is on the open breakdown, which keeps the meter from fading.
---@return boolean
function ns.AbilitiesInUse() return window ~= nil and window:IsShown() and window:IsMouseOver() end

--- Closes the breakdown, so it does not come back with a meter that faded away.
function ns.AbilitiesClose()
  if window then window:Hide() end
end

--- Opens the breakdown of a meter row, or closes it on a second click.
---@param meterWindow ProgressReflection.Widget
---@param parent ProgressReflection.Widget the part of the meter that minimizing hides
---@param source ProgressReflection.Record|"live"
---@param name string
function ns.ToggleAbilities(meterWindow, parent, source, name)
  meter = meterWindow
  if not window then build(parent) end
  if window:IsShown() and shown == source then
    window:Hide()
    return
  end
  shown, label = source, name

  -- Beside the meter, on whichever side has more room.
  window:ClearAllPoints()
  if meter:GetCenter() < UIParent:GetCenter() then
    window:SetPoint("TOPLEFT", meter, "TOPRIGHT")
  else
    window:SetPoint("TOPRIGHT", meter, "TOPLEFT")
  end
  window:Show()
  render()
end

--- Called on every redraw of the meter.
---@param finished ProgressReflection.Record? replaces the live fight once saved
function ns.AbilitiesRefresh(finished)
  if not window or not window:IsShown() then return end
  if shown == "live" and finished then
    shown = finished
  elseif shown ~= "live" and shownType == ns.SelectedType().key then
    return
  end
  render()
end
