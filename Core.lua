local addonName, ns = ...

local function printStatus()
  print(ns.T("status", C_AddOns.GetAddOnMetadata(addonName, "Version")))
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, loaded)
  if event == "PLAYER_LOGIN" then
    printStatus()
  elseif loaded == addonName then
    ProgressReflectionDB = ProgressReflectionDB or {}
    ProgressReflectionSettings = ProgressReflectionSettings or {}
    ns.InitSettings(ns.SetMinimapButtonShown)
    -- The setting is registered above, so a missing value already holds its default.
    ns.SetMinimapButtonShown(ProgressReflectionSettings.showMinimapButton)
    self:UnregisterEvent("ADDON_LOADED")
  end
end)

SLASH_PROGRESSREFLECTION1 = "/reflection"
SLASH_PROGRESSREFLECTION2 = "/progressreflection"
SlashCmdList.PROGRESSREFLECTION = function(message)
  if message == "probe" then
    ns.Probe()
  elseif message == "meter" then
    ns.ToggleMeter()
  else
    printStatus()
  end
end
