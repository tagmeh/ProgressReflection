-- Reads the player's own numbers from the game's damage meter.
-- The API definitions type unit tokens and issecretvalue's argument too narrowly.
---@diagnostic disable: param-type-mismatch
---@class ProgressReflection
local ns = select(2, ...)

--- The meter's newest session, which is the current or just finished fight.
---@return table? session
function ns.NewestSession()
  local sessions = C_DamageMeter.GetAvailableCombatSessions()
  return sessions[#sessions]
end

--- The name the meter gave a session, which may be secret.
---@param sessionID integer
---@return string?
function ns.SessionName(sessionID)
  for _, session in ipairs(C_DamageMeter.GetAvailableCombatSessions()) do
    if session.sessionID == sessionID then return session.name end
  end
end

--- How long the meter has a session as lasting, which it divides by for its per second values.
---@param sessionID integer
---@return number?
function ns.SessionDuration(sessionID)
  for _, session in ipairs(C_DamageMeter.GetAvailableCombatSessions()) do
    if session.sessionID == sessionID then return session.durationSeconds end
  end
end

--- One meter type of a session, and the player's own row in it.
---@param sessionID integer
---@param meterType integer
---@return table session
---@return table? source nil if the player has no row
function ns.PlayerData(sessionID, meterType)
  local session = C_DamageMeter.GetCombatSessionFromID(sessionID, meterType)
  for _, source in ipairs(session.combatSources) do
    if source.isLocalPlayer then return session, source end
  end
  return session
end

--- The player's total for one meter type, or nil while the game keeps it secret.
---@param sessionID integer
---@param meterType integer
---@return number?
local function playerTotal(sessionID, meterType)
  local session, source = ns.PlayerData(sessionID, meterType)
  local amount = session.totalAmount
  if source then amount = source.totalAmount end
  if issecretvalue(amount) then return nil end
  return source and amount or 0
end

--- The player's totals of a session, or nil while any of them is still secret.
---@param sessionID integer
---@return table<ProgressReflection.TypeKey, number>?
function ns.SessionTotals(sessionID)
  local amounts = {}
  for _, kind in ipairs(ns.TYPES) do
    amounts[kind.key] = playerTotal(sessionID, kind.meterType)
    if not amounts[kind.key] then return nil end
  end
  return amounts
end

--- The player's totals per spell for one type, or nil while they are still secret.
--- For damage taken the spells are the enemies', told apart by the creature that cast them.
---@param sessionID integer
---@param meterType integer
---@return ProgressReflection.Spell[]?
local function spellTotals(sessionID, meterType)
  local source = C_DamageMeter.GetCombatSessionSourceFromID(sessionID, meterType, UnitGUID("player"))
  local spells = {}
  for _, spell in ipairs(source and source.combatSpells or {}) do
    local id, total, creature = spell.spellID, spell.totalAmount, spell.creatureName
    if issecretvalue(id) or issecretvalue(total) or issecretvalue(creature) then return nil end
    spells[#spells + 1] = { id = id, total = total, creature = creature ~= "" and creature or nil }
  end
  return spells
end

--- The spell totals of every type, or nil while any of them is still secret.
---@param sessionID integer
---@return table<ProgressReflection.TypeKey, ProgressReflection.Spell[]>?
function ns.SessionSpells(sessionID)
  local spells = {}
  for _, kind in ipairs(ns.TYPES) do
    spells[kind.key] = spellTotals(sessionID, kind.meterType)
    if not spells[kind.key] then return nil end
  end
  return spells
end

--- Takes what the session held before the fight out of its spell totals, in place.
---@param spells ProgressReflection.Spell[]
---@param base ProgressReflection.Spell[]
function ns.SubtractSpells(spells, base)
  local before = {}
  for _, spell in ipairs(base) do
    before[spell.id .. (spell.creature or "")] = spell.total
  end
  for i = #spells, 1, -1 do
    local spell = spells[i]
    spell.total = spell.total - (before[spell.id .. (spell.creature or "")] or 0)
    if spell.total <= 0 then table.remove(spells, i) end
  end
end
