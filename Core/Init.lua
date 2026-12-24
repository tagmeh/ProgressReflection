-- Sets up the saved variables.
local addonName = ...
---@class ProgressReflection
local ns = select(2, ...)

--- Says in chat that the addon is loaded, when debugging.
local function printStatus() print(ns.T("status", ns.Version())) end

--- The version in the .toc file, the one place it is set.
---@return string
function ns.Version() return C_AddOns.GetAddOnMetadata(addonName, "Version") end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, loaded)
  if event == "PLAYER_LOGIN" then
    if ProgressReflectionSettings.debug then printStatus() end
  elseif loaded == addonName then
    ---@type ProgressReflection.DB
    ProgressReflectionDB = ProgressReflectionDB or {}
    ---@type ProgressReflection.Settings
    ProgressReflectionSettings = ProgressReflectionSettings or {}
    ns.InitSettings(ns.SetMinimapButtonShown)
    -- The setting is registered above, so a missing value already holds its default.
    ns.SetMinimapButtonShown(ProgressReflectionSettings.showMinimapButton)
    self:UnregisterEvent("ADDON_LOADED")
  end
end)
