-- Player-facing text.
---@class ProgressReflection
local ns = select(2, ...)
local locale = GetLocale() == "enGB" and "enUS" or GetLocale()

local S = {
  enUS = {
    status = "|cff33ff99Progress Reflection|r %s loaded. Type /pr help for commands.",
    help = table.concat({
      "|cff33ff99Progress Reflection|r commands (/personalreflection or /pr):",
      -- The game reads a single | as the start of a chat code, so a shown one is doubled.
      "  /pr [show||hide] - show or hide the meter",
      "  /pr [enable||disable] - turn fight tracking on or off",
      "  /pr [kills||list] - saved boss kills",
      "  /pr compare - compare two kills ability by ability",
      "  /pr settings - open the settings",
      "  /pr help - this list",
    }, "\n"),
    tracking_enabled = "|cff33ff99Progress Reflection|r: fight tracking is on.",
    tracking_disabled = "|cff33ff99Progress Reflection|r: fight tracking is off. Type /pr enable to turn it on.",
    confirm_delete_window = "Delete the meter window? /pr show brings it back.",
    title = "Progress Reflection",
    current = "Current",
    kill_row = "%s (%.0f s)",
    no_kill = "No earlier kill",
    saved_kills = "Saved boss kills",
    settings = "Settings",
    column_boss = "Boss",
    column_date = "Date",
    column_length = "Time",
    seconds = "%.0f s",
    no_kills = "No saved kills yet.",
    delete_kill = "Delete kill",
    delete_boss = "Delete boss",
    confirm_delete_kill = "Delete the kill from %s?",
    confirm_delete_boss = "Delete every saved kill of %s?",
    minimap_right_click = "Right-click for saved boss kills.",
    compare = "Compare",
    compare_kills = "Compare kills",
    compare_heading = "%s: %s (%s)",
    earlier_kills = "Earlier kills",
    no_abilities = "No abilities to show.",
    abilities_not_saved = "This kill was saved without abilities.",
    general = "General",
    minimap_label = "Display minimap button",
    minimap_tooltip = "Show the Progress Reflection button on the minimap.",
    minimap_click = "Click to open settings.",
    minimap_drag = "Drag to move this button.",
    settings_in_combat = "|cff33ff99Progress Reflection|r: settings cannot be opened in combat.",
    kill_saved = "|cff33ff99Progress Reflection|r: saved %s (%.0f s, %.1f damage per second, %.1f taken per second).",
  },
}

--- The localized text for key, formatted with any further arguments. English fills the gaps.
---@param key string
---@param ... any
---@return string
function ns.T(key, ...)
  local s = (S[locale] and S[locale][key]) or S.enUS[key] or key
  return select("#", ...) > 0 and s:format(...) or s
end
