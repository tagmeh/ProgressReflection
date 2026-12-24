-- The saved kills: the last successful ones of each boss or mob, newest first, in ProgressReflectionDB.fights.
---@class ProgressReflection
local ns = select(2, ...)

--- The saved kills of a boss, newest first.
---@param key string
---@return ProgressReflection.Record[]?
function ns.PastFights(key) return ProgressReflectionDB.fights and ProgressReflectionDB.fights[key] end

--- Every boss with saved kills, the most recently fought first. Difficulties of one encounter are kept
--- apart, so their names say which is which.
---@return ProgressReflection.Boss[]
function ns.Bosses()
  local bosses, named = {}, {}
  for key, fights in pairs(ProgressReflectionDB.fights or {}) do
    local name = fights[1].name or key:match("^mob:(.*)") or key
    bosses[#bosses + 1] = { key = key, name = name, fights = fights }
    named[name] = (named[name] or 0) + 1
  end
  for _, boss in ipairs(bosses) do
    local difficulty = named[boss.name] > 1 and boss.key:match("^encounter:%d+:(%d+)$")
    if difficulty then
      boss.name = ("%s (%s)"):format(boss.name, GetDifficultyInfo(tonumber(difficulty) --[[@as integer]]))
    end
  end
  table.sort(bosses, function(a, b) return a.fights[1].date > b.fights[1].date end)
  return bosses
end

--- Saves a kill and drops those beyond the chosen number, oldest first. With keepBest, the best kill of
--- each type stays too, however old.
---@param key string
---@param record ProgressReflection.Record
---@return ProgressReflection.Record[] previous the kills saved before this one
function ns.AddFight(key, record)
  local settings = ProgressReflectionSettings
  local fights = ProgressReflectionDB.fights or {}
  ProgressReflectionDB.fights = fights
  local previous = fights[key] or {}
  local all = { record }
  for i, older in ipairs(previous) do
    all[i + 1] = older
  end
  local best = {}
  if settings.keepBest then
    for _, kind in ipairs(ns.TYPES) do
      -- On a tie the newest counts, so nothing extra is held for a type that stayed at zero.
      best[
        ns.BestFight(all, kind.key, 1) --[[@as ProgressReflection.Record]]
      ] = true
    end
  end
  local kept = {}
  for i, candidate in ipairs(all) do
    if i <= settings.keepKills or best[candidate] then kept[#kept + 1] = candidate end
  end
  fights[key] = kept
  return previous
end

--- 1 where more is better, -1 for damage taken.
---@param type ProgressReflection.TypeKey
---@return 1|-1
function ns.Sign(type) return type == "taken" and -1 or 1 end

--- The kill with the best per second value of one type. For damage taken, the less the better.
---@param fights ProgressReflection.Record[]
---@param type ProgressReflection.TypeKey
---@param first integer where to start: 2 leaves the latest out
---@return ProgressReflection.Record?
function ns.BestFight(fights, type, first)
  local sign = ns.Sign(type)
  local best, bestValue
  for i = first, #fights do
    local value = sign * fights[i][type] / fights[i].duration
    if not best or value > bestValue then
      best, bestValue = fights[i], value
    end
  end
  return best
end

--- Deletes one saved kill, and the boss with its last one.
---@param key string
---@param record ProgressReflection.Record
function ns.DeleteFight(key, record)
  local fights = ProgressReflectionDB.fights[key]
  for i, candidate in ipairs(fights) do
    if candidate == record then
      table.remove(fights, i)
      break
    end
  end
  if #fights == 0 then ProgressReflectionDB.fights[key] = nil end
end

--- Deletes every saved kill of a boss.
---@param key string
function ns.DeleteBoss(key) ProgressReflectionDB.fights[key] = nil end
