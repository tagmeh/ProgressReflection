# Progress Reflection (WoW Forever addon)

Follow the `wow-addon` skill (.claude/skills/wow-addon/SKILL.md). Interface 16001, Lua 5.1.
Check every API call and event against the `wowapi` MCP server before using it.

## Goal
The player sees only their own damage done per second and damage taken per second per boss (no trash),
against their previous successful kills of that boss: ideally a live meter racing a "ghost" of a past kill,
otherwise a comparison (including damage breakdown) after the kill.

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
- A secret cannot be compared, so the current fight cannot be sorted among the ghosts until combat ends.
- One meter session does not equal one fight: a pull within seconds of the last carries on in the same
  session, and its duration can grow about 3 s after combat ends. `History.lua` therefore times fights
  with GetTime() and subtracts what the session already held when the fight began.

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
`Probe.lua` records C_DamageMeter returns around encounters (any other fight counts as a stand-in
"test fight", which has no Encounter restriction) and on `/reflection probe`, into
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
- Refresh API types after a game patch:
  curl -fsSL --create-dirs -o .luals/forever-api.d.lua https://wowaddons.gg/forever-api.d.lua
