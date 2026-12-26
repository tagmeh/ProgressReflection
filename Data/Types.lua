-- The meter types the addon records, and the shapes of its data.

---@alias ProgressReflection.TypeKey "done"|"taken"|"healing"

---@alias ProgressReflection.Widget any A frame or region: the API definitions do not type widgets.

---@class ProgressReflection.Type
---@field key ProgressReflection.TypeKey
---@field meterType integer Enum.DamageMeterType value.
---@field label string Localized name from the game.
---@field unit "player"|"target" Whose UNIT_COMBAT hits shape this type's curve.
---@field action "WOUND"|"HEAL" The UNIT_COMBAT action that counts.

---@class ProgressReflection.Spell One spell's total in a saved kill.
---@field id integer
---@field total number
---@field creature string? The enemy that cast it, for damage taken.

---@class ProgressReflection.Record A saved kill.
---@field name string
---@field duration number Seconds.
---@field date string "YYYY-MM-DD HH:MM:SS", local time.
---@field done number Damage done.
---@field taken number Damage taken.
---@field healing number Healing done.
---@field curve table<ProgressReflection.TypeKey, number[]?> Running total every half second.
---@field spells table<ProgressReflection.TypeKey, ProgressReflection.Spell[]>? Missing in old saves.
---@field casts table<integer, integer>? Casts per spell ID, missing in old saves.
---@field secretHits boolean? The game kept hit sizes secret.
---@field boss boolean? An encounter or world boss; missing in old saves.

---@class ProgressReflection.Boss
---@field key string "encounter:<id>:<difficulty>" or "mob:<name>".
---@field name string
---@field fights ProgressReflection.Record[] Newest first.
---@field isBoss boolean An encounter or world boss, not a mob.

---@class ProgressReflection.Ability One line of a damage breakdown.
---@field id integer Spell ID, possibly secret when live.
---@field total number Possibly secret when live.
---@field perSecond number Possibly secret when live.
---@field name string? Absent when live.
---@field spellName string? The name without the casting creature.
---@field casts integer?
---@field share number? Percent of the type's total.
---@field live boolean? From the running session, so values may be secret.
---@field max number? The value of a full bar.

---@class ProgressReflection.Sort
---@field column integer|string
---@field ascending boolean

---@class ProgressReflection.Hit
---@field time number GetTime() of the hit.
---@field amount number

---@class ProgressReflection.DB SavedVariablesPerCharacter.
---@field fights table<string, ProgressReflection.Record[]>? By boss key.
---@field probe table[]? Temporary, see Debug/Probe.lua.

---@class ProgressReflection.Settings SavedVariables.
---@field disabled boolean? True while fight tracking is off.
---@field meterLocked boolean?
---@field meterMinimized boolean?
---@field meterType ProgressReflection.TypeKey?
---@field meterPosition table? point, relativePoint, x, y
---@field meterSize number[]? width, height
---@field minimapAngle number? Degrees.
---@field showMinimapButton boolean?
---@field meterMode "current"|"previous"|"best"|"bestn"|"all"? Which past kills the meter shows.
---@field shownKills integer? How many, when meterMode is "bestn".
---@field recordBosses boolean?
---@field recordTrash boolean?
---@field recordTrivial boolean?
---@field keepKills integer? Kills saved per boss or mob.
---@field keepBest boolean? Keep the best kill of each type, or the best n shown, beyond that number.
---@field minSeconds integer? Shorter fights are not saved.
---@field debug boolean? Chat messages and the probe.
---@field bossesOnly boolean? The kill and comparison windows list bosses only.
---@field meterVisibility "always"|"combat"|"nocombat"|"instance"?
---@class ProgressReflection
local ns = select(2, ...)

-- What the meter window can show. unit and action say which hits shape that type's curve.
---@type ProgressReflection.Type[]
ns.TYPES = {
  {
    key = "done",
    meterType = Enum.DamageMeterType.DamageDone,
    label = DAMAGE_METER_TYPE_DAMAGE_DONE,
    unit = "target",
    action = "WOUND",
  },
  {
    key = "taken",
    meterType = Enum.DamageMeterType.DamageTaken,
    label = DAMAGE_METER_TYPE_DAMAGE_TAKEN,
    unit = "player",
    action = "WOUND",
  },
  {
    key = "healing",
    meterType = Enum.DamageMeterType.HealingDone,
    label = DAMAGE_METER_TYPE_HEALING_DONE,
    unit = "player",
    action = "HEAL",
  },
}

--- Picks the type for the meter and the comparison window alike.
---@param key ProgressReflection.TypeKey
function ns.SetMeterType(key)
  ProgressReflectionSettings.meterType = key
  ns.MeterRefresh()
  ns.WindowRefresh()
end

--- The meter type picked in the meter window.
---@return ProgressReflection.Type
function ns.SelectedType()
  for _, kind in ipairs(ns.TYPES) do
    if kind.key == ProgressReflectionSettings.meterType then return kind end
  end
  return ns.TYPES[1]
end
