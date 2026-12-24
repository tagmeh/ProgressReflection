-- Player-facing text.
---@class ProgressReflection
local ns = select(2, ...)
local locale = GetLocale() == "enGB" and "enUS" or GetLocale()

local S = {
  enUS = {
    status = "|cff33ff99Progress Reflection|r %s loaded. Type /pr help for commands.",
    help = table.concat({
      "|cff33ff99Progress Reflection|r %s commands (/personalreflection or /pr):",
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
    minimap = "Display minimap button",
    minimap_tooltip = "Show the Progress Reflection button on the minimap.",
    meter = "Meter",
    display = "Display",
    display_tooltip = "Which past kills the meter shows next to your current fight.",
    mode_current = "Current fight only",
    mode_previous = "Current and previous kill",
    mode_best = "Current and best kill",
    mode_all = "Current and all kills",
    record = "Record",
    record_bosses = "Bosses",
    record_bosses_tooltip = "Save kills of dungeon, raid and world bosses.",
    record_trash = "Trash",
    record_trash_tooltip = "Save fights with other enemies that are not trivial to you.",
    record_trivial = "Trivial",
    record_trivial_tooltip = "Save fights with enemies too low in level to give you experience.",
    debug = "Enable debugging",
    debug_tooltip = "Show chat messages at login and when a kill is saved, and record diagnostic data about boss fights.",
    visibility = "Visibility",
    visibility_tooltip = "When the meter is on screen. /pr hide hides it in every case.",
    visibility_always = "Always",
    visibility_combat = "In combat only",
    visibility_instance = "In dungeons and raids only",
    min_seconds = "Ignore fights shorter than (seconds)",
    min_seconds_tooltip = "Shorter fights are shown but not saved. 0 saves fights of any length.",
    keep_best = "Always keep the best kill",
    keep_best_tooltip = "Keep your best kill of a boss even when it is older than the kills kept.",
    history = "History",
    keep_kills = "Kills kept per boss or mob",
    keep_kills_tooltip = "Older kills are dropped the next time that boss or mob is saved.",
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
