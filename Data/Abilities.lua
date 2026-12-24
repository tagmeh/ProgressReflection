-- Groups a saved kill's spells into the abilities a breakdown shows.
-- The API definitions type spell identifiers too narrowly.
---@diagnostic disable: param-type-mismatch
---@class ProgressReflection
local ns = select(2, ...)

--- A record's abilities of one type, highest first. Nil for a kill saved without them.
--- Ranks and the separate spell IDs of one ability share a name, so they are counted together.
---@param record ProgressReflection.Record
---@param key ProgressReflection.TypeKey
---@return ProgressReflection.Ability[]?
function ns.Abilities(record, key)
  ---@type ProgressReflection.Spell[]?
  local spells = record.spells and record.spells[key]
  if not spells then return nil end

  -- Casts are of the player's own spells, so they say nothing about damage taken.
  local casts, castsByName = key ~= "taken" and record.casts or {}, {}
  for id, count in pairs(casts) do
    local name = C_Spell.GetSpellName(id)
    if name then castsByName[name] = (castsByName[name] or 0) + count end
  end

  local list, byLabel, sum = {}, {}, 0
  for _, spell in ipairs(spells) do
    local name = C_Spell.GetSpellName(spell.id) or ("#" .. spell.id)
    local full = spell.creature and (name .. " (" .. spell.creature .. ")") or name
    local ability = byLabel[full]
    if not ability then
      ability = { id = spell.id, name = full, spellName = name, total = 0 }
      byLabel[full] = ability
      list[#list + 1] = ability
    end
    ability.total = ability.total + spell.total
    -- The ID that does the damage is not always the one that is cast.
    if casts[spell.id] then ability.casts = (ability.casts or 0) + casts[spell.id] end
    sum = sum + spell.total
  end
  for _, ability in ipairs(list) do
    ability.casts = ability.casts or castsByName[ability.spellName]
    ability.perSecond = ability.total / record.duration
    ability.share = sum > 0 and ability.total / sum * 100 or 0
  end
  table.sort(list, function(a, b) return a.total > b.total end)
  return list
end
