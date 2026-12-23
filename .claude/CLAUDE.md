# Progress Reflection (WoW Forever addon)

Follow the `wow-addon` skill (.claude/skills/wow-addon/SKILL.md). Interface 16001, Lua 5.1.
Check every API call and event against the `wowapi` MCP server before using it.

## Goal
The player sees only their own damage done per second and damage taken per second per boss (no trash),
against their previous successful kills of that boss: ideally a live meter racing a "ghost" of a past kill,
otherwise a comparison (including damage breakdown) after the kill.

## Platform limits (from API docs and community reports; none tested in this client yet)
- No combat log: registering COMBAT_LOG_EVENT_UNFILTERED is blocked for addons.
- Boss start/end: ENCOUNTER_START / ENCOUNTER_END (encounterID, difficultyID, groupSize, success).
- Numbers come from C_DamageMeter (DamageDone, Dps, DamageTaken, per-spell breakdown). Needs the built-in
  damage meter enabled; never flip that setting silently.
- During combat those numbers are secret values: they can be passed to StatusBar:SetValue and
  FontString:SetText, but not compared, added, formatted, or relied on in SavedVariables.
  Save results only after combat restrictions lift.
- So a live race is plausible: the current bar is fed the secret value, the ghost bar is animated from
  saved numbers on the same scale. A live "ahead/behind by N" number is not possible.
- A saved kill gives totals and averages, not a damage-over-time curve. Unless testing shows otherwise,
  the ghost runs at the past kill's average pace.
- First feature task: in a real boss fight, confirm with issecretvalue() what C_DamageMeter returns during
  and after the encounter, and whether party dungeon bosses fire ENCOUNTER_START / ENCOUNTER_END.

## UI: match the WoW Forever default
Meter, saved boss kills and settings look and behave like Blizzard's own UI. Use Blizzard templates, atlases
and fonts, never custom art, custom skins or UI libraries. Forever's UI source (flavor folder `Camelot`):
https://github.com/Gethe/wow-ui-source/tree/forever/Interface/AddOns
- Meter: model it on Blizzard_DamageMeter (DamageMeterSessionWindow.xml, DamageMeterEntry.xml and
  Camelot/DamageMeterEntryOverrides.lua). Atlases: ui-damagemeters-header-bar, damagemeters-background,
  ui-damagemeters-bar-shadowbg, ui-damagemeters-bar-shadowedge, damagemeters-scalehandle(-hover, -pressed).
  Fonts: GameFontNormalMed1 (header), NumberFontNormal (bars). Dropdowns: WowStyle1ArrowDropdownTemplate,
  WowStyle2DropdownTemplate. Own frames with that look: do not reuse Blizzard's DamageMeter mixins or
  modify its windows.
- Saved boss kills: a standard Blizzard panel (ButtonFrameTemplate, or PortraitFrameTemplate) with a
  WowScrollBoxList list, MinimalScrollBar and UIPanelButtonTemplate buttons.
- Settings: a category in the game's own Options > AddOns, built with Settings.RegisterVerticalLayoutCategory,
  Settings.RegisterAddOnSetting, Settings.CreateCheckbox / CreateSlider / CreateDropdown,
  Settings.RegisterAddOnCategory; open it with Settings.OpenToCategory. No custom settings window.
- The MCP lookup reports these Settings functions as "not in Forever" although Blizzard_Settings_Shared/
  Blizzard_Settings.lua on the forever branch defines them. For FrameXML (Lua-defined) functions and XML
  templates, the UI source is the authority. Template availability is not yet tested in the client.

## Checks
- "$HOME/.vscode/extensions/sumneko.lua-3.19.4-win32-x64/server/bin/lua-language-server.exe" --check="$PWD" --checklevel=Warning
- Refresh API types after a game patch:
  curl -fsSL --create-dirs -o .luals/forever-api.d.lua https://wowaddons.gg/forever-api.d.lua
