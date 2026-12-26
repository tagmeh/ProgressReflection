-- Watches combat and encounters, and saves a fight that ends in a kill, if the settings record that kind.
-- An encounter or world boss is a boss; any other fight is trash, or trivial if every enemy targeted in it
-- is, and is saved under the name of its enemy.
-- The API definitions type unit tokens and issecretvalue's argument too narrowly.
---@diagnostic disable: param-type-mismatch
---@class ProgressReflection
local ns = select(2, ...)

---@alias ProgressReflection.Kind "boss"|"trash"|"trivial"

-- The highest ranking enemy of a pull decides its kind.
local RANK = { trivial = 1, trash = 2, boss = 3 }
local RECORD = { boss = "recordBosses", trash = "recordTrash", trivial = "recordTrivial" }
local PROMOTE = 3 -- seconds after a pull in which an encounter takes the fight over

---@class ProgressReflection.FightInfo
---@field key string? Set for encounters.
---@field name string?
---@field startTime number?
---@field duration number? Set once the fight is over.
---@field sessionID integer?
---@field baseID integer? A session already running at the pull.
---@field base table<ProgressReflection.TypeKey, number>? Its totals then.
---@field baseSpells table<ProgressReflection.TypeKey, ProgressReflection.Spell[]>?
---@field baseDuration number? Its length then.
---@field hits table? From CurveStop.
---@field kind ProgressReflection.Kind? From the enemies targeted; encounters need none.

-- The fight being measured: started, and ended once it is over but not yet saved.
---@type ProgressReflection.FightInfo?
local fight

--- What kind of enemy is targeted, or nil when it is no enemy to fight.
---@return ProgressReflection.Kind?
local function targetKind()
  local hostile = UnitCanAttack("player", "target")
  if not issecretvalue(hostile) and not hostile then return nil end
  local class = UnitClassification("target")
  if not issecretvalue(class) and class == "worldboss" then return "boss" end
  local trivial = UnitIsTrivial("target")
  if not issecretvalue(trivial) and trivial then return "trivial" end
  return "trash"
end

--- Raises the kind of the fight in progress to that of the target.
local function noteTarget()
  if not fight or fight.duration then return end
  local kind = targetKind()
  if kind and (not fight.kind or RANK[kind] > RANK[fight.kind]) then fight.kind = kind end
end

--- Starts measuring a fight.
---@param info ProgressReflection.FightInfo
local function start(info)
  if ProgressReflectionSettings.disabled then return end
  info.startTime = GetTime()
  -- A quick second pull carries on in the previous session: remember what was already in it.
  local session = ns.NewestSession()
  if session and session.durationSeconds and session.durationSeconds > 0 then
    info.baseID = session.sessionID
    info.base = ns.SessionTotals(session.sessionID)
    info.baseSpells = ns.SessionSpells(session.sessionID)
    info.baseDuration = session.durationSeconds
  end
  ns.CurveStart()
  fight = info
  noteTarget()
  ns.MeterStart(info)
end

--- Drops the fight in progress: a wipe or a death.
local function discard()
  fight = nil
  ns.CurveStop()
  ns.MeterDiscard()
end
ns.DiscardFight = discard

--- Ends the fight in progress; it is saved once the game lets its numbers be read.
local function stop()
  local session = ns.NewestSession()
  if not session then
    discard()
    return
  end
  ns.MeterStop()
  ---@cast fight -nil
  fight.hits = ns.CurveStop()
  fight.duration = GetTime() - fight.startTime
  fight.sessionID = session.sessionID
  -- A secret name is read again when the fight is saved.
  if not fight.name and not issecretvalue(session.name) then fight.name = session.name end
end

--- Shows the ended fight and saves it if recorded, or leaves it for a later event while its numbers are secret.
local function save()
  if not fight or not fight.duration then return end
  local amounts = ns.SessionTotals(fight.sessionID)
  if not amounts then return end -- still secret: a later event tries again
  local spells = ns.SessionSpells(fight.sessionID)
  if not spells then return end
  if fight.baseID == fight.sessionID then
    for key, amount in pairs(fight.base or {}) do
      amounts[key] = amounts[key] - amount
    end
    for key, base in pairs(fight.baseSpells or {}) do
      ns.SubtractSpells(spells[key], base)
    end
  end
  local name = fight.name or ns.SessionName(fight.sessionID)
  if not name or issecretvalue(name) then return end
  local key = fight.key or ("mob:" .. name)
  local kind = fight.key and "boss" or fight.kind or "trash"
  local duration, startTime, hits = fight.duration, fight.startTime, fight.hits
  local sessionID = fight.sessionID --[[@as integer]]
  local baseDuration = fight.baseID == sessionID and fight.baseDuration or 0
  fight = nil
  ---@cast hits -nil
  if duration <= 0 or (amounts.done == 0 and amounts.taken == 0) then
    ns.MeterDiscard()
    return
  end

  -- The meter's length as the numbers become readable is what the game's meter goes on showing, though
  -- the session itself can tick on. The addon's own timing only stands in if the meter has none.
  local length = (ns.SessionDuration(sessionID) or 0) - baseDuration
  local record = {
    name = name,
    duration = length > 0 and length or duration,
    date = date("%Y-%m-%d %H:%M:%S"),
    curve = {},
    spells = spells,
    casts = hits.casts,
    -- A world boss is saved under its name like any mob, so its kills say what it is.
    boss = kind == "boss" or nil,
  }
  for _, kind in ipairs(ns.TYPES) do
    local typeHits = hits[kind.key]
    record[kind.key] = amounts[kind.key]
    record.curve[kind.key] = ns.CurveBuild(typeHits, startTime, record.duration, amounts[kind.key])
    -- Kept so the saved file shows whether the game let us read hit sizes.
    if typeHits.secret then record.secretHits = true end
  end

  local settings = ProgressReflectionSettings
  local previous = ns.PastFights(key) or {}
  local saving = settings[RECORD[kind]] and duration >= settings.minSeconds
  if saving then
    ns.AddFight(key, record)
  else
    ns.HoldFight(key, record)
  end
  ns.MeterResult(key, name, record, previous)
  ns.WindowRefresh()
  if saving and settings.debug then
    print(ns.T("kill_saved", name, record.duration, record.done / record.duration, record.taken / record.duration))
  end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("ENCOUNTER_START")
frame:RegisterEvent("ENCOUNTER_END")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "ENCOUNTER_START" then
    local encounterID, encounterName, difficultyID = ...
    local key = "encounter:" .. encounterID .. ":" .. difficultyID
    -- Combat can begin just before the encounter does: that fight is the encounter.
    if fight and not fight.key and not fight.duration and GetTime() - fight.startTime <= PROMOTE then
      fight.key, fight.name = key, encounterName
    else
      start({ key = key, name = encounterName })
    end
  elseif event == "ENCOUNTER_END" then
    local success = select(5, ...)
    if not fight or not fight.key then return end
    if success ~= 1 then
      discard()
      return
    end
    stop()
    C_Timer.After(1, save)
  elseif event == "PLAYER_REGEN_DISABLED" then
    -- An encounter kill still waiting for its numbers must not be replaced by the next pull.
    if not fight or (fight.duration and not fight.key) then start({}) end
  elseif event == "PLAYER_TARGET_CHANGED" then
    noteTarget()
  elseif event == "PLAYER_REGEN_ENABLED" then
    if fight and not fight.key and not fight.duration then
      -- Nothing says a mob was killed: surviving the fight is taken as success.
      if UnitIsDeadOrGhost("player") then
        discard()
      else
        stop()
      end
    end
    save()
  else
    -- The restriction is not lifted until this event has finished.
    C_Timer.After(0, save)
  end
end)
