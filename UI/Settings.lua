-- The addon's page under Options > AddOns.
---@class ProgressReflection
local ns = select(2, ...)

local category

--- Registers the options page. Call from ADDON_LOADED or later: the saved table is read just before it.
---@param onMinimapChanged fun(shown: boolean) runs when the checkbox changes, also via Defaults
function ns.InitSettings(onMinimapChanged)
  local layout
  category, layout = Settings.RegisterVerticalLayoutCategory(ns.T("title"))
  layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(ns.T("general")))

  local variable = "PROGRESSREFLECTION_SHOW_MINIMAP_BUTTON"
  local setting = Settings.RegisterAddOnSetting(
    category,
    variable,
    "showMinimapButton",
    ProgressReflectionSettings,
    Settings.VarType.Boolean,
    ns.T("minimap_label"),
    true
  )
  Settings.CreateCheckbox(category, setting, ns.T("minimap_tooltip"))
  Settings.SetOnValueChangedCallback(variable, function(_, _, shown) onMinimapChanged(shown) end)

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
