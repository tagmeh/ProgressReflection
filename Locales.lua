local _, ns = ...
local locale = GetLocale() == "enGB" and "enUS" or GetLocale()

local S = {
  enUS = {
    status = "|cff33ff99Progress Reflection|r %s loaded.",
    title = "Progress Reflection",
    you = "You",
    last_kill = "Last kill",
    no_kill = "No earlier kill",
    done_heading = "Damage done per second",
    taken_heading = "Damage taken per second",
    general = "General",
    minimap_label = "Display minimap button",
    minimap_tooltip = "Show the Progress Reflection button on the minimap.",
    minimap_click = "Click to open settings.",
    minimap_drag = "Drag to move this button.",
    settings_in_combat = "|cff33ff99Progress Reflection|r: settings cannot be opened in combat.",
    kill_saved = "|cff33ff99Progress Reflection|r: saved %s (%.0f s, %.1f damage per second, %.1f taken per second).",
  },
}

function ns.T(key, ...)
  local s = (S[locale] and S[locale][key]) or S.enUS[key] or key
  return select("#", ...) > 0 and s:format(...) or s
end
