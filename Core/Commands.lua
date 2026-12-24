-- The /personalreflection and /pr commands.
local addonName = ...
---@class ProgressReflection
local ns = select(2, ...)

--- Turns fight tracking on or off. While off no fight is measured or saved; saved kills stay.
---@param enabled boolean
local function setEnabled(enabled)
  ProgressReflectionSettings.disabled = not enabled or nil
  if not enabled then
    ns.DiscardFight()
    ns.MeterClear()
  else
    ns.MeterUpdateVisibility()
  end
  print(ns.T(enabled and "tracking_enabled" or "tracking_disabled"))
end

local COMMANDS = {
  show = function()
    ns.SetMeterShown(true)
    if ProgressReflectionSettings.disabled then print(ns.T("tracking_disabled")) end
  end,
  hide = function() ns.SetMeterShown(false) end,
  enable = function() setEnabled(true) end,
  disable = function() setEnabled(false) end,
  settings = function() ns.OpenSettings() end,
  kills = function() ns.ToggleKills() end,
  list = function() ns.ToggleKills() end,
  compare = function() ns.ToggleCompare() end,
  probe = function() ns.Probe() end,
  help = function() print(ns.T("help", C_AddOns.GetAddOnMetadata(addonName, "Version"))) end,
}

SLASH_PROGRESSREFLECTION1 = "/personalreflection"
SLASH_PROGRESSREFLECTION2 = "/pr"
SlashCmdList.PROGRESSREFLECTION = function(message)
  local command = COMMANDS[message:lower():match("^%s*(.-)%s*$")] or COMMANDS.help
  command()
end
