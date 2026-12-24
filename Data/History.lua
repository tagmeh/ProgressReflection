-- The saved kills: the last few successful ones of each boss, newest first, in ProgressReflectionDB.fights.
---@class ProgressReflection
local ns = select(2, ...)

local KEEP_KILLS = 4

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

--- Saves a kill, dropping the oldest beyond the limit.
---@param key string
---@param record ProgressReflection.Record
---@return ProgressReflection.Record[] previous the kills saved before this one
function ns.AddFight(key, record)
  local fights = ProgressReflectionDB.fights or {}
  ProgressReflectionDB.fights = fights
  local previous = fights[key] or {}
  local kept = { record }
  for i = 1, math.min(#previous, KEEP_KILLS - 1) do
    kept[i + 1] = previous[i]
  end
  fights[key] = kept
  return previous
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
