---
name: wow-addon
description: Create, check and publish a World of Warcraft Forever addon (Interface 16001, Lua 5.1), including step-by-step guides that run on GoblinGPS. Works with plain files and the read-only Forever API or MCP; the WowAddons CLI is optional. Use when the user asks for a WoW Forever addon, a fix to one, a guide with an arrow, translations of an addon, or to publish an addon on wowaddons.gg.
---

# World of Warcraft Forever addon

You make an addon with a player and, if they want, publish it on wowaddons.gg or
anywhere else. The method is nine steps, in order. Do not skip one because the
addon looks small.

The full guide is in https://wowaddons.gg/agents.md: read it first. No download
is required to build or publish an addon. **Never download or install the
WowAddons app without the player's explicit permission.** If the player already
has it or explicitly opts in, every `wowaddons` CLI verb takes `--json`.

## 1. Before any code

Check it does not exist already: search with two or three words of what the
player wants, `https://wowaddons.gg/api/search?q=WORDS&limit=10` (JSON: `addons`
made on wowaddons.gg, `catalog` from CurseForge, GitHub and WoWInterface, all for
Forever), or `wowaddons search WORDS --json` with the CLI. If one already does it,
show it and ask: install that one, or make their own anyway. Go on only if they
want their own.

Write three lines and keep them in front of you:

- What the addon does for the player, in one sentence.
- The first value moment: what the player sees in the first minute, with no data saved yet.
- The game functions it needs, each checked to exist in Forever.

Forever is not Classic. Its client is the modern one: `## Interface: 16001`,
Lua 5.1, a retail-style API (`C_Map`, `C_QuestLog`, `C_Item`, `GetPlayerFacing`).
Before you call a function or register an event, read its page:
https://wowaddons.gg/forever-api/C_Spell.md (any namespace or name) has every
argument, return and referenced enum as Blizzard documents Forever,
https://wowaddons.gg/forever-api/removed.md lists every removed legacy global
with its replacement, https://wowaddons.gg/forever-api.json and
https://wowaddons.gg/forever-api.d.lua provide full JSON and LuaCATS exports, and
https://wowaddons.gg/forever-api?q=NAME says whether a name is in the game,
deprecated (with what to write instead) or absent. Blizzard's source is
https://github.com/Gethe/wow-ui-source/tree/forever. Prefer the `C_`
namespaces. If your client takes MCP servers, the same lookup is one tool call:
`https://wowaddons.gg/mcp` (Streamable HTTP, no account), tools `forever_api`,
`forever_api_search` and `addon_guide`. Claude Code:
`claude mcp add --transport http wowaddons https://wowaddons.gg/mcp`. Some values can be secret (in instances, fights, chat and auras): guard them with `issecretvalue()` before any arithmetic, comparison, `string.format`, table indexing or `Ambiguate`.

```lua
local function open(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
```

Nothing protected in combat: check `InCombatLockdown()` before you change a secure frame.

### Forever 16001 traps (what trips every AI)

Every one of these has already bitten real Forever addons:

- **Never hide a removed or deprecated API behind `if OldFunc then`**: write the Forever replacement first (`C_Item.GetItemInfo`, `C_Item.GetItemIconByID`, `C_SpecializationInfo.GetSpecializationInfo`, `GetNumUnspentTalents` / `C_ClassTalents.HasUnspentTalentPoints`, `C_Minimap.GetViewRadius`, `C_InstanceEncounter.IsEncounterInProgress`, `ChatFrameUtil.AddMessageEventFilter`, `RaidWarningUtil.AddMessage`), and **check its signature first**: `RaidWarningUtil.AddMessage(text, color, displayTime)` drops the frame argument that `RaidNotice_AddMessage` took, and `C_SpecializationInfo.IsSpecSelectionEnabled(classID)` requires `classID` (`select(3, UnitClass("player"))`).
- **WorldMapFrame pin and overlay frame levels**: Blizzard's `MapCanvasPinFrameLevelsManagerMixin` starts at `2000` (`PIN_FRAME_LEVEL_MAP_EXPLORATION` is ~`2002`). Setting `canvas:GetFrameLevel() + 500` or `+ 1000` buries pins behind zone maps. Query `WorldMapFrame:GetPinFrameLevelsManager():GetValidFrameLevel("PIN_FRAME_LEVEL_TOPMOST")` (or `PIN_FRAME_LEVEL_MAP_EXPLORATION + 200`, fallback `canvas:GetFrameLevel() + 3000`).
- **Never read player state at file load**: `UnitFactionGroup("player")`, `UnitName("player")` and `UnitLevel("player")` can return `nil` on a cold login. Resolve them lazily in `PLAYER_LOGIN` / `PLAYER_ENTERING_WORLD` or inside callbacks.
- **Secret values beyond positions**: `UnitName`, `UnitGUID`, `UnitClass`, `UnitLevel`, `UnitIsUnit`, `GetUnitSpeed`, `C_UnitAuras` fields, `CHAT_MSG_*` and `CHAT_MSG_ADDON` payloads can be secret in combat or instances. If an aura is secret, skip updating rather than flashing a false "buff missing" alert. Check `C_ChatInfo.InChatMessagingLockdown()` before `C_ChatInfo.SendChatMessage`.
- **Combat lockdown beyond Show/Hide/SetAttribute**: `CheckInteractDistance` triggers Blizzard's blocked-action popup in combat even inside `pcall` (guard with `InCombatLockdown()`). Guard `OnDragStop` -> `StopMovingOrSizing()` with a `moving` flag plus `InCombatLockdown()` and stop any active drag in `PLAYER_REGEN_DISABLED`.
- **Never silently change player CVars**: turning on `nameplateShowFriends` (even with alpha-0 nameplates) suppresses WoW's native 3D NPC names and `<roles>` up close. Any CVar write with visible or gameplay side effects must be off by default, opt-in, with a clear explanation of the trade-off and how to turn it off or on.
- **Forever specifics**: character names are **First + Surname** with spaces (`"Ayk Kim"`, never assume single-word names); Keyring is `Enum.BagIndex.Keyring` (`-1`, while `-2` is `Characterbanktab`); `GetLootSourceInfo(slot)` returns alternating `guid, qty` pairs (pack `{ GetLootSourceInfo(slot) }` and step by 2); `C_TaxiMap.GetTaxiNodesForMap` reports undiscovered nodes as reachable on Forever (track real discovery at `TAXIMAP_OPENED` via `NumTaxiNodes()` / `TaxiNodeGetType`); refresh HUDs hidden on flights or vehicles on `PLAYER_CONTROL_GAINED` / `LOST` and `UNIT_ENTERED_VEHICLE` / `UNIT_EXITED_VEHICLE`.

## 2. Data: never invented

Never write a coordinate, an ID, a drop rate or a level from memory. Take each
from a source and write the source in a comment beside it.

- Wowhead Forever tooltips, one JSON per thing and language:
  `https://nether.wowhead.com/forever/tooltip/{item|quest|npc|object}/ID?locale=N`
  (0 enUS, 1 koKR, 2 frFR, 3 deDE, 4 zhCN, 6 esES, 7 ruRU, 8 ptBR, 10 zhTW, 11 esMX; no Italian).
  It gives the name in each language, the icon and the tooltip text.
- QuestieDB (https://github.com/Questie/QuestieDB), `data/Forever/` and
  `src/corrections/Forever/`: spawns of NPCs and objects, quest givers and
  enders, quest levels. Its spawns are keyed by zone (area) ID; `C_Map` and
  GoblinGPS take a uiMapID: convert with its `support/Forever/Zones/areaIdToUiMapId.lua`.
- The game client itself, at runtime: `C_Map.GetAreaInfo(areaID)` and
  `C_Map.GetMapInfo(uiMapID).name` for place names, `C_Item.GetItemNameByID(id)`
  for an item's name (it can be nil until the item is cached: fall back, draw again later).

A number that is not Forever's own (a drop rate from classic tables, a time
measured once) is an estimate: the addon says so to the player, in words.

## 3. Languages

The game has 11 locales: enUS, frFR, deDE, esES, esMX, ptBR, itIT, ruRU, koKR, zhCN, zhTW
(`GetLocale()`; treat enGB as enUS). One `Locales.lua`, loaded first, with a
table per language and English as the fallback for a missing key or language:

```lua
local _, ns = ...
local L = GetLocale() == "enGB" and "enUS" or GetLocale()
local S = {
  enUS = { hello = "%d quests left in %s" },
  frFR = { hello = "%d quêtes restantes à %s" },
}
S.esMX = S.esMX or S.esES
function ns.T(key, ...)
  local s = (S[L] and S[L][key]) or S.enUS[key] or key
  return select("#", ...) > 0 and s:format(...) or s
end
```

- Place names come from the client (`C_Map.GetAreaInfo`), never hard-coded per language.
- Other names (NPCs, objects, items) come from Wowhead's tooltip per locale; Italian falls back to English.
- Lua 5.1's `string.format` has no positional `%1$s`. When a language needs the
  arguments in another order, rewrite that sentence so the arguments come in the
  order the code passes them, or pass one sentence per order.

## 4. Build

One folder, `<AddOns>/<Name>/`, `Name` in letters and digits, with `<Name>.toc`:

```
## Interface: 16001
## Title: Pull Timer
## Notes: One sentence that says what it does.
## Notes-frFR: La même phrase en français.
## Version: 1.0.0
## IconTexture: Interface\Icons\INV_Misc_PocketWatch_01
## SavedVariables: PullTimerDB
## SavedVariablesPerCharacter: PullTimerChar
## Dependencies: GoblinGPS
Locales.lua
Core.lua
```

- `Title-xxXX` and `Notes-xxXX` give the other languages; `Dependencies` only when it truly needs another addon.
- Saved variables exist only after `ADDON_LOADED` or `PLAYER_LOGIN`: initialise them there (`PullTimerDB = PullTimerDB or {}`).
- Everything `local`; the files share the table `local name, ns = ...` gives each. Only the saved variables, the `SLASH_` names and a TOC's `AddonCompartmentFunc` are global.
- `Author` is the player's own creator name, or leave it out.
- No em dash and no en dash in any text the player reads: a comma, a colon or parentheses.
- Write a `README.md` in the folder: it becomes the addon's page, the one search engines read. Open with one sentence that says what the addon does in the words a player would search, then `## What it does`, `## How to use the addon` (its commands and clicks) and `## Questions`; a guide gives its steps with their zones and coordinates. Facts read from the addon and the game, never invented. `**bold**`, `` `code` `` and `[words](https://...)` are drawn. Then the same page in the game's other languages, `README.frFR.md`, `README.deDE.md` and so on by the game's locale codes, and its `## Notes` as `## Notes-frFR:` in the TOC: the page in that language shows them. A name of the game is written as the game writes it there (the client's tables, Wowhead with its locale), never guessed; the game has no Italian, so Italian keeps the English names.
- Write a `CHANGELOG.md` in the folder: one section per version, its heading naming the version as the TOC's `## Version` does (`## 1.9.0`, `## v1.9.0` or `## [1.9.0] - 2026-12-14`), newest first, its lines what a player notices (`### Fixed`, `### Added`, `- ...` items). Each publish shows that version's section under it on the addon's page and in the app beside its update; `CHANGELOG.frFR.md` and so on in the game's other languages. No file or no section for the version: published without notes. `wowaddons publish FOLDER --notes "..."` says it instead.

## 5. Checks, every change

1. `luac -p` on every Lua file (`luac5.1 -p` on some systems): syntax.
2. If the player uses the optional `wowaddons` CLI, run `wowaddons check --json`
   (every TOC against the game, and every function, `C_` function and event the
   Lua uses against what Forever has) and `wowaddons try <Name> --json` (runs the
   addon in Lua 5.1 against a stand-in of Forever). Without the CLI, verify every
   call against https://wowaddons.gg/forever-api or the read-only MCP server
   (`https://wowaddons.gg/mcp`), and check for deprecated calls, needless globals
   and unthrottled `OnUpdate` handlers (r/wowaddons audits for them).
3. In the game: a new addon folder loads only when the game starts, so ask for a
   full restart; after that, changed files need only `/reload`. Without the CLI,
   ask the player to run `/console scriptErrors 1` and share any error. If the
   player opted into the `wowaddons` CLI, `wowaddons errors --json` (once before
   starting the game, with their permission) and `wowaddons errors <Name> --json`
   after each `/reload` read the errors saved by the game; check
   `saved_seconds_ago` matches the reload just made. Go on until it is empty and
   the player says it works.

## 6. Roast before shipping

Read the addon as a hostile reviewer, and fix what you find:

- Wrong data: each number traced to its source? An estimate said as one?
- Wrong game version: a Classic-only or removed function (even guarded with `if`), a deprecated call without its Forever replacement first, or a wrong replacement signature?
- Forever 16001 traps: WorldMap pins above `PIN_FRAME_LEVEL_MAP_EXPLORATION` (~2002)? `UnitFactionGroup("player")` resolved lazily? Secret values guarded in units, auras and chat? `InChatMessagingLockdown()` checked before sending chat? `CheckInteractDistance` and `OnDragStop` guarded against combat? Multi-word First+Surname player names preserved? No silent CVar writes (`nameplateShowFriends`, etc.) without opt-in and explanation?
- Unclear text: would a player who never read the code understand each line, in each language?
- Overlap: does a frame sit on top of the minimap, the quest tracker, the action
  bars or another popular addon's frame? Can the player move it and hide it?

## 7. Screenshot

A real in-game capture of the addon working: the player presses Print Screen
(or `/run Screenshot()`), and places the capture in `<Name>/screenshots/`
(or, if using the optional CLI, `wowaddons shot <Name> --json` copies the newest
capture there; the first file, `01.png`, is the cover; check `seconds_ago`).
Never a mockup, never an edited image: the product as it is.
Tell the player their chat and character name may show.

## 8. Publish

In the browser (no app needed): open https://wowaddons.gg/publish, sign in, and
choose the `AddOns/<Name>` folder.

Or, if the player uses the optional `wowaddons` CLI:

1. `wowaddons whoami --json`; if `not_linked`, link the app to the player's
   account first (`wowaddons link start --json`, then `wowaddons link wait`, as agents.md says).
2. Dependencies first: an addon whose `## Dependencies` names another addon the
   player made is refused until that one is published.
3. `wowaddons publish <Name> --json` gives the addon's page `url`: give it to the player.
4. A change: raise `## Version`, publish again.
5. Shared on r/wowaddons? It takes CurseForge, Wago, WoWInterface or GitHub links
   only: with the player's yes, a GitHub release of the very archive wowaddons.gg
   serves, or `wowaddons mirror` on to their CurseForge and Wago projects (agents.md,
   its step 7). The post itself is the player's own words, with an `AI Disclaimer:` line.

Players who install an addon get its dependencies installed with it when the
same creator published them; otherwise its page links to what it needs.

## 9. Guides: on GoblinGPS

A step-by-step guide (a chain of quests, a recipe to farm, a place to reach)
does not draw its own arrow or panel. It declares `## Dependencies: GoblinGPS`
and calls `GoblinGPS.register({...})`: GoblinGPS draws every guide in one
panel, one tab each, and one arrow for the guide followed, with distance, time
left and the boat or zeppelin across continents. The full API and a minimal
guide: [goblingps.md](goblingps.md).
