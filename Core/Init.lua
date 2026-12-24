-- Sets up the saved variables and says hello.
local addonName = ...
---@class ProgressReflection
local ns = select(2, ...)

--- Says in chat that the addon is loaded.
local function printStatus() print(ns.T("status", C_AddOns.GetAddOnMetadata(addonName, "Version"))) end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, loaded)
  if event == "PLAYER_LOGIN" then
    printStatus()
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
