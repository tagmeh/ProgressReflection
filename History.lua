-- Keeps the last successful kill of each boss in ProgressReflectionDB.kills.
-- Outside instances an ordinary fight counts as a boss, named after its enemy, so the addon can be tested.
-- The API definitions type unit tokens and issecretvalue's argument too narrowly.
---@diagnostic disable: param-type-mismatch
local _, ns = ...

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

function ns.LastKill(key)
  return ProgressReflectionDB.kills and ProgressReflectionDB.kills[key]
end

-- The player's total for one meter type, or nil while the game keeps it secret.
local function playerTotal(sessionID, meterType)
  local session, source = ns.PlayerData(sessionID, meterType)
  local amount = session.totalAmount
  if source then amount = source.totalAmount end
  if issecretvalue(amount) then return nil end
  return source and amount or 0
end

local function totals(sessionID)
  local done = playerTotal(sessionID, Enum.DamageMeterType.DamageDone)
  local taken = playerTotal(sessionID, Enum.DamageMeterType.DamageTaken)
  if done and taken then return done, taken end
end

local function start(info)
  info.startTime = GetTime()
  -- A quick second pull carries on in the previous session: remember what was already in it.
  local session = ns.NewestSession()
  if session and session.durationSeconds and session.durationSeconds > 0 then
    info.baseID = session.sessionID
    info.baseDone, info.baseTaken = totals(session.sessionID)
  end
  fight = info
  ns.MeterStart(info)
end

-- The fight does not count: a wipe or a death.
local function discard()
  fight = nil
  ns.MeterStop()
end

local function stop()
  local session = ns.NewestSession()
  if not session then
    discard()
    return
  end
  ns.MeterStop()
  fight.duration = GetTime() - fight.startTime
  fight.sessionID = session.sessionID
  fight.name = fight.name or session.name
end

local function save()
  if not fight or not fight.duration then return end
  local done, taken = totals(fight.sessionID)
  if not done then return end -- still secret: a later event tries again
  if fight.baseID == fight.sessionID and fight.baseDone then
    done, taken = done - fight.baseDone, taken - fight.baseTaken
  end
  local key = fight.key or ("mob:" .. fight.name)
  local name, duration = fight.name, fight.duration
  fight = nil
  if duration <= 0 or (done == 0 and taken == 0) then return end

  local kills = ProgressReflectionDB.kills or {}
  ProgressReflectionDB.kills = kills
  local previous = kills[key]
  kills[key] = {
    name = name,
    duration = duration,
    damageDone = done,
    damageTaken = taken,
    date = date("%Y-%m-%d %H:%M:%S"),
  }
  ns.MeterResult(kills[key], previous)
  print(ns.T("kill_saved", name, duration, done / duration, taken / duration))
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
