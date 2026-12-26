-- The addon's page under Options > AddOns.
---@class ProgressReflection
local ns = select(2, ...)

local category

-- The behaviour of UI/SectionHeader.xml. Global because an XML template names its mixin.
ProgressReflectionSectionHeaderMixin = {}

--- Called by the settings list each time it puts the header on screen.
---@param initializer table
function ProgressReflectionSectionHeaderMixin:Init(initializer) self.Title:SetText(initializer.data.name) end

--- Adds a section header to the options page.
---@param layout table
---@param key string locale key
local function addHeader(layout, key)
  layout:AddInitializer(
    Settings.CreateElementInitializer("ProgressReflectionSectionHeaderTemplate", { name = ns.T(key) })
  )
end

--- Registers one setting, saved in ProgressReflectionSettings under key.
---@param key string
---@param varType string Settings.VarType value
---@param label string locale key
---@param default boolean|number|string
---@return table setting
local function register(key, varType, label, default)
  return Settings.RegisterAddOnSetting(
    category,
    "PROGRESSREFLECTION_" .. key:upper(),
    key,
    ProgressReflectionSettings,
    varType,
    ns.T(label),
    default
  )
end

--- A checkbox whose tooltip has the locale key label .. "_tooltip".
---@param key string
---@param label string
---@param default boolean
local function addCheckbox(key, label, default)
  Settings.CreateCheckbox(category, register(key, Settings.VarType.Boolean, label, default), ns.T(label .. "_tooltip"))
end

--- A slider over whole numbers.
---@param key string
---@param label string
---@param default integer
---@param min integer
---@param max integer
---@return table initializer
local function addSlider(key, label, default, min, max)
  local setting = register(key, Settings.VarType.Number, label, default)
  local range = Settings.CreateSliderOptions(min, max, 1)
  range:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
  return Settings.CreateSlider(category, setting, range, ns.T(label .. "_tooltip"))
end

--- Deletes every kill after a warning, and redraws what listed them.
local function confirmDeleteAll()
  ns.Confirm(ns.T("confirm_delete_all"), function()
    ns.DeleteAll()
    ns.WindowRefresh()
    ns.MeterKillsChanged()
  end)
end

--- The choices of the meter's Visibility dropdown.
---@return table
local function visibilities()
  local container = Settings.CreateControlTextContainer()
  for _, visibility in ipairs({ "always", "combat", "nocombat", "instance" }) do
    container:Add(visibility, ns.T("visibility_" .. visibility))
  end
  return container:GetData()
end

--- The choices of the meter's Display dropdown.
---@return table
local function meterModes()
  local container = Settings.CreateControlTextContainer()
  for _, mode in ipairs({ "current", "previous", "best", "bestn", "all" }) do
    container:Add(mode, ns.T("mode_" .. mode))
  end
  return container:GetData()
end

--- Registers the options page. Call from ADDON_LOADED or later: the saved table is read just before it.
---@param onMinimapChanged fun(shown: boolean) runs when the checkbox changes, also via Defaults
function ns.InitSettings(onMinimapChanged)
  local layout
  category, layout = Settings.RegisterVerticalLayoutCategory(ns.T("title"))

  addHeader(layout, "general")
  addCheckbox("showMinimapButton", "minimap", true)
  Settings.SetOnValueChangedCallback(
    "PROGRESSREFLECTION_SHOWMINIMAPBUTTON",
    function(_, _, shown) onMinimapChanged(shown) end
  )

  addCheckbox("debug", "debug", false)

  addHeader(layout, "meter")
  local mode = register("meterMode", Settings.VarType.String, "display", "all")
  local display = Settings.CreateDropdown(category, mode, meterModes, ns.T("display_tooltip"))
  Settings.SetOnValueChangedCallback("PROGRESSREFLECTION_METERMODE", function() ns.MeterRefresh() end)
  -- Under Display, and greyed out unless that is set to the best n kills.
  local shown = addSlider("shownKills", "shown_kills", 4, 1, 10)
  shown:SetParentInitializer(display, function() return ProgressReflectionSettings.meterMode == "bestn" end)
  Settings.SetOnValueChangedCallback("PROGRESSREFLECTION_SHOWNKILLS", function() ns.MeterRefresh() end)
  local visibility = register("meterVisibility", Settings.VarType.String, "visibility", "always")
  Settings.CreateDropdown(category, visibility, visibilities, ns.T("visibility_tooltip"))
  Settings.SetOnValueChangedCallback("PROGRESSREFLECTION_METERVISIBILITY", function() ns.MeterVisibilityChanged() end)

  addHeader(layout, "record")
  addCheckbox("recordBosses", "record_bosses", true)
  addCheckbox("recordTrash", "record_trash", false)
  addCheckbox("recordTrivial", "record_trivial", false)

  addSlider("minSeconds", "min_seconds", 0, 0, 60)

  addHeader(layout, "history")
  addSlider("keepKills", "keep_kills", 4, 1, 40)
  addCheckbox("keepBest", "keep_best", true)
  layout:AddInitializer(CreateSettingsButtonInitializer(
    ns.T("delete_all"),
    ns.T("delete_all_button"),
    confirmDeleteAll,
    ns.T("delete_all_tooltip"),
    true -- found by the options search
  ))

  layout:AddInitializer(
    Settings.CreateElementInitializer("ProgressReflectionFooterTemplate", { name = ns.T("version", ns.Version()) })
  )

  Settings.RegisterAddOnCategory(category)
end

--- Opens the options page, which the game forbids in combat.
function ns.OpenSettings()
  if InCombatLockdown() then
    print(ns.T("settings_in_combat"))
    return
  end
  Settings.OpenToCategory(category:GetID())
end
