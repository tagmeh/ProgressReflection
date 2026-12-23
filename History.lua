-- Keeps the last successful kills of each boss, newest first, in ProgressReflectionDB.fights.
-- Outside instances an ordinary fight counts as a boss, named after its enemy, so the addon can be tested.
-- The API definitions type unit tokens and issecretvalue's argument too narrowly.
---@diagnostic disable: param-type-mismatch
local _, ns = ...

local KEEP_KILLS = 4

-- The fight being measured: started, and ended once it is over but not yet saved.
local fight

-- The meter's newest session, which is the current or just finished fight.
function ns.NewestSession()
  local sessions = C_DamageMeter.GetAvailableCombatSessions()
  return sessions[#sessions]
end

-- One meter type of a session, and the player's own row in it (nil if the player has none).
function ns.PlayerData(sessionID, meterType)
  local session = C_DamageMeter.GetCombatSessionFromID(sessionID, meterType)
  for _, source in ipairs(session.combatSources) do
    if source.isLocalPlayer then return session, source end
  end
  return session
end

function ns.PastFights(key)
  return ProgressReflectionDB.fights and ProgressReflectionDB.fights[key]
end

-- The player's total for one meter type, or nil while the game keeps it secret.
local function playerTotal(sessionID, meterType)
  local session, source = ns.PlayerData(sessionID, meterType)
  local amount = session.totalAmount
  if source then amount = source.totalAmount end
  if issecretvalue(amount) then return nil end
  return source and amount or 0
end

-- The player's totals by type key, or nil while any of them is still secret.
local function totals(sessionID)
  local amounts = {}
  for _, kind in ipairs(ns.TYPES) do
    amounts[kind.key] = playerTotal(sessionID, kind.meterType)
    if not amounts[kind.key] then return nil end
  end
  return amounts
end

local function start(info)
  info.startTime = GetTime()
  -- A quick second pull carries on in the previous session: remember what was already in it.
  local session = ns.NewestSession()
  if session and session.durationSeconds and session.durationSeconds > 0 then
    info.baseID = session.sessionID
    info.base = totals(session.sessionID)
  end
  ns.CurveStart()
  fight = info
  ns.MeterStart(info)
end

-- The fight does not count: a wipe or a death.
local function discard()
  fight = nil
  ns.CurveStop()
  ns.MeterStop()
end

local function stop()
  local session = ns.NewestSession()
  if not session then
    discard()
    return
  end
  ns.MeterStop()
  fight.hits = ns.CurveStop()
  fight.duration = GetTime() - fight.startTime
  fight.sessionID = session.sessionID
  fight.name = fight.name or session.name
end

local function save()
  if not fight or not fight.duration then return end
  local amounts = totals(fight.sessionID)
  if not amounts then return end -- still secret: a later event tries again
  if fight.baseID == fight.sessionID and fight.base then
    for key, amount in pairs(fight.base) do amounts[key] = amounts[key] - amount end
  end
  local key = fight.key or ("mob:" .. fight.name)
  local name, duration, startTime, hits = fight.name, fight.duration, fight.startTime, fight.hits
  fight = nil
  if duration <= 0 or (amounts.done == 0 and amounts.taken == 0) then return end

  local record = { duration = duration, date = date("%Y-%m-%d %H:%M:%S"), curve = {} }
  for _, kind in ipairs(ns.TYPES) do
    local typeHits = hits[kind.key]
    record[kind.key] = amounts[kind.key]
    record.curve[kind.key] = ns.CurveBuild(typeHits, startTime, duration, amounts[kind.key])
    -- Kept so the saved file shows whether the game let us read hit sizes.
    if typeHits.secret then record.secretHits = true end
  end

  local fights = ProgressReflectionDB.fights or {}
  ProgressReflectionDB.fights = fights
  local previous = fights[key] or {}
  local kept = { record }
  for i = 1, math.min(#previous, KEEP_KILLS - 1) do kept[i + 1] = previous[i] end
  fights[key] = kept
  ns.MeterResult(name, record, previous)
  print(ns.T("kill_saved", name, duration, amounts.done / duration, amounts.taken / duration))
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("ENCOUNTER_START")
frame:RegisterEvent("ENCOUNTER_END")
frame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "ENCOUNTER_START" then
    local encounterID, encounterName, difficultyID = ...
    start({ key = "encounter:" .. encounterID .. ":" .. difficultyID, name = encounterName })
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
    -- Inside instances only encounters count, which leaves out trash.
    if (not fight or fight.duration) and not IsInInstance() then start({}) end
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
