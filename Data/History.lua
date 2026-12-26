-- The kills of each boss or mob, newest first. Saved ones, the last successful ones the settings record, are
-- in ProgressReflectionDB.fights; the others are only held until a reload. Every view shows both alike.
---@class ProgressReflection
local ns = select(2, ...)

---@type table<string, ProgressReflection.Record[]>
local unsaved = {} -- by key; a list is replaced when added to, as earlier ones may still be on screen
---@type table<string, ProgressReflection.Record[]>
local merged = {} -- both lists of a key as one, built when first asked for

--- The kills of a boss, newest first.
---@param key string
---@return ProgressReflection.Record[]?
function ns.PastFights(key)
  local saved = ProgressReflectionDB.fights and ProgressReflectionDB.fights[key]
  local held = unsaved[key]
  if not held then return saved end
  if not saved then return held end
  local all = merged[key]
  if all then return all end
  all = {}
  local s, h = 1, 1
  while saved[s] or held[h] do
    if not held[h] or (saved[s] and saved[s].date > held[h].date) then
      all[#all + 1], s = saved[s], s + 1
    else
      all[#all + 1], h = held[h], h + 1
    end
  end
  merged[key] = all
  return all
end

--- Holds on to a kill that is not to be saved, as many per boss as are kept of the saved ones.
---@param key string
---@param record ProgressReflection.Record
function ns.HoldFight(key, record)
  local held = { record }
  for i, older in ipairs(unsaved[key] or {}) do
    if i >= ProgressReflectionSettings.keepKills then break end
    held[i + 1] = older
  end
  unsaved[key], merged[key] = held, nil
end

--- Every boss with kills, the most recently fought first. Difficulties of one encounter are kept
--- apart, so their names say which is which.
---@return ProgressReflection.Boss[]
function ns.Bosses()
  local bosses, named, keys = {}, {}, {}
  for key in pairs(ProgressReflectionDB.fights or {}) do
    keys[key] = true
  end
  for key in pairs(unsaved) do
    keys[key] = true
  end
  for key in pairs(keys) do
    local fights = ns.PastFights(key)
    ---@cast fights -nil
    local name = fights[1].name or key:match("^mob:(.*)") or key
    local isBoss = key:match("^encounter:") ~= nil
    for _, fight in ipairs(fights) do
      isBoss = isBoss or fight.boss == true
    end
    bosses[#bosses + 1] = { key = key, name = name, fights = fights, isBoss = isBoss }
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

--- What the kill and comparison windows list: every boss and mob, or with "Bosses only" the bosses.
---@return ProgressReflection.Boss[]
function ns.ListedBosses()
  local bosses = ns.Bosses()
  if not ProgressReflectionSettings.bossesOnly then return bosses end
  local listed = {}
  for _, boss in ipairs(bosses) do
    if boss.isBoss then listed[#listed + 1] = boss end
  end
  return listed
end

--- Saves a kill and drops those beyond the chosen number, oldest first. With keepBest, the best kill of
--- each type stays too, however old; while the meter shows the best n kills, the best n of each type.
---@param key string
---@param record ProgressReflection.Record
function ns.AddFight(key, record)
  local settings = ProgressReflectionSettings
  local fights = ProgressReflectionDB.fights or {}
  ProgressReflectionDB.fights = fights
  local all = { record }
  for i, older in ipairs(fights[key] or {}) do
    all[i + 1] = older
  end
  local best = {}
  if settings.keepBest then
    local count = settings.meterMode == "bestn" and settings.shownKills or 1
    for _, kind in ipairs(ns.TYPES) do
      -- On a tie the newest counts, so no more than that is held for a type that stayed at zero.
      for _, fight in ipairs(ns.BestFights(all, kind.key, count)) do
        best[fight] = true
      end
    end
  end
  local kept = {}
  for i, candidate in ipairs(all) do
    if i <= settings.keepKills or best[candidate] then kept[#kept + 1] = candidate end
  end
  fights[key], merged[key] = kept, nil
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

--- Up to count kills with the best per second values of one type, best first and the newest of equals first.
---@param fights ProgressReflection.Record[] newest first
---@param type ProgressReflection.TypeKey
---@param count integer
---@return ProgressReflection.Record[]
function ns.BestFights(fights, type, count)
  local sign = ns.Sign(type)
  local best, values = {}, {}
  for _, fight in ipairs(fights) do
    local value = sign * fight[type] / fight.duration
    local at = #best + 1
    while at > 1 and value > values[at - 1] do
      at = at - 1
    end
    if at <= count then
      table.insert(best, at, fight)
      table.insert(values, at, value)
      best[count + 1], values[count + 1] = nil, nil
    end
  end
  return best
end

--- Takes a kill out of one of the lists, and the list with its last one.
---@param lists table<string, ProgressReflection.Record[]>?
---@param key string
---@param record ProgressReflection.Record
local function remove(lists, key, record)
  local fights = lists and lists[key]
  if not fights then return end
  ---@cast lists -nil
  for i, candidate in ipairs(fights) do
    if candidate == record then
      table.remove(fights, i)
      break
    end
  end
  if #fights == 0 then lists[key] = nil end
end

--- Deletes one kill, and the boss with its last one.
---@param key string
---@param record ProgressReflection.Record
function ns.DeleteFight(key, record)
  remove(ProgressReflectionDB.fights, key, record)
  remove(unsaved, key, record)
  merged[key] = nil
end

--- Deletes every kill of every boss and mob, this character's.
function ns.DeleteAll()
  ProgressReflectionDB.fights = nil
  wipe(unsaved)
  wipe(merged)
end

--- Deletes every kill of a boss.
---@param key string
function ns.DeleteBoss(key)
  if ProgressReflectionDB.fights then ProgressReflectionDB.fights[key] = nil end
  unsaved[key], merged[key] = nil, nil
end
