# Progress Reflection (WoW Forever addon)

Follow the `wow-addon` skill (.claude/skills/wow-addon/SKILL.md). Interface 16001, Lua 5.1.
Check every API call and event against the `wowapi` MCP server before using it.

## Goal
The player sees only their own damage done per second and damage taken per second per boss (no trash),
against their previous successful kills of that boss: ideally a live meter racing a "ghost" of a past kill,
otherwise a comparison (including damage breakdown) after the kill.

## Layout
Load order is the TOC's. Files share one table (`ns`, class `ProgressReflection`).
- `Core/`: locales (loaded first), startup, slash commands, the combat watcher that saves fights.
- `Data/`: types (`Types.lua`), damage meter reads, curves, saved kills, ability grouping, sorting. No frames
  except the event listeners in `Curve.lua`.
- `UI/`: one window or control per file; what several use is in `Widgets.lua`.
- `Debug/`: the temporary probe.

Every function has a `---` doc comment and LuaCATS `---@param` / `---@return`. Widgets are typed
`ProgressReflection.Widget` (the API definitions have no widget classes).

## Platform limits
Tested 2026-12-23 in one open-world mob fight (Combat restriction only, no boss encounter yet):
- C_DamageMeter returned data although GetCVarBool("damageMeterEnabled") was false.
- In combat, totalAmount, amountPerSecond, maxAmount, name, sourceGUID, session.durationSeconds and spell
  fields are secret. Readable: isLocalPlayer, classFilename, GetSessionDurationSeconds(Current) and the
  durationSeconds from GetAvailableCombatSessions().
- StatusBar:SetMinMaxValues / SetValue, FontString:SetText and AbbreviateLargeNumbers accept the secrets
  (no error, and the bar was seen on screen).
- Spell breakdown in combat: GetCombatSessionSourceFromType works with UnitGUID("player"), errors with the
  secret sourceGUID.
- Everything above except specIconID is readable already at PLAYER_REGEN_ENABLED.
- Session amountPerSecond = totalAmount / duration. DamageMeterType.Dps returned the same data as DamageDone.
- Because duration is readable in combat, a ghost bar can show pastPerSecond * duration (its total at this
  moment) next to the live secret total on the same saved scale.

- A session's name (GetAvailableCombatSessions) is readable in combat, but "" for a moment at the start.
- A ghost's curve comes from UNIT_COMBAT on "player" and "target" (no source, no spell), scaled to the
  meter's total. Tested 2026-12-23 on open-world mobs: the amount is secret, so every hit weighs the same
  (saved fights have secretHits = true). The timing is captured.
- Each saved kill also keeps spells = per-type {id, total, creature} from the meter, and casts = counts from
  UNIT_SPELLCAST_SUCCEEDED, for the coming per-ability comparison. The meter has no hit or proc counts.
  Checked 2026-12-23: both are saved. Cast and damage IDs differ (Arcane Missiles casts 5143, damages 7268)
  and ranks have own IDs, so abilities are matched by name. Spell fields are secret in combat; the live
  breakdown passes them to SetTexture/SetText/SetValue and C_Spell lookups (not yet tested in the client).
  Addons cannot read the combat log file.
- The meter copies the geometry of Blizzard_DamageMeter's session window and reads the global DamageMeter's
  Edit Mode settings (GetBarHeight, GetBarSpacing, GetTextScale, GetBackgroundAlpha, GetWindowAlpha).
- A secret cannot be compared, so the current fight cannot be sorted among the ghosts until combat ends.
- One meter session does not equal one fight: a pull within seconds of the last carries on in the same
  session, and its duration can grow about 3 s after combat ends (seen on open-world fights, not on raid
  bosses). The meter window keeps showing the value from the moment combat ended, so `Core/FightTracker.lua`
  takes durationSeconds (less what the session held when the fight began) as soon as the numbers are readable,
  never later: reading it 4 s on gave 1 s more than the window showed.

Still from API docs and community reports, not tested:
- No combat log: registering COMBAT_LOG_EVENT_UNFILTERED is blocked for addons.
- Boss start/end: ENCOUNTER_START / ENCOUNTER_END (encounterID, difficultyID, groupSize, success).
- Numbers come from C_DamageMeter (DamageDone, DamageTaken, per-spell breakdown). Never change the player's
  damage meter setting.
- Secret values cannot be compared, added, or relied on in SavedVariables: save results only after combat
  restrictions lift.
- So a live race is plausible: the current bar is fed the secret value, the ghost bar is animated from
  saved numbers on the same scale. A live "ahead/behind by N" number is not possible.
- The meter gives totals only, no damage-over-time curve.
- Open: repeat the probe on a real boss (Encounter restriction), and check that party dungeon bosses fire
  ENCOUNTER_START / ENCOUNTER_END.

## Probe (temporary)
While "Enable debugging" is ticked, `Debug/Probe.lua` records C_DamageMeter returns around encounters (any other fight counts as a stand-in
"test fight", which has no Encounter restriction) and on `/pr probe`, into
`ProgressReflectionDB.probe`, readable after /reload in
WTF/Account/<account>/<realm>/<character>/SavedVariables/ProgressReflection.lua. Delete it once findings are
written above.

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
- "$APPDATA/Code/User/globalStorage/johnnymorganz.stylua/stylua.exe" --check Core Data UI Debug
- Refresh API types after a game patch:
  curl -fsSL --create-dirs -o .luals/forever-api.d.lua https://wowaddons.gg/forever-api.d.lua
