-- Watches combat and encounters, and saves a fight that ends in a kill.
-- Outside instances an ordinary fight counts as a boss, named after its enemy, so the addon can be tested.
-- The API definitions type unit tokens and issecretvalue's argument too narrowly.
---@diagnostic disable: param-type-mismatch
---@class ProgressReflection
local ns = select(2, ...)

---@class ProgressReflection.FightInfo
---@field key string? Set for encounters.
---@field name string?
---@field startTime number?
---@field duration number? Set once the fight is over.
---@field sessionID integer?
---@field baseID integer? A session already running at the pull.
---@field base table<ProgressReflection.TypeKey, number>? Its totals then.
---@field baseSpells table<ProgressReflection.TypeKey, ProgressReflection.Spell[]>?
---@field hits table? From CurveStop.

-- The fight being measured: started, and ended once it is over but not yet saved.
---@type ProgressReflection.FightInfo?
local fight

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
  end
  ns.CurveStart()
  fight = info
  ns.MeterStart(info)
end

--- Drops the fight in progress: a wipe or a death.
local function discard()
  fight = nil
  ns.CurveStop()
  ns.MeterStop()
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
  fight.name = fight.name or session.name
end

--- Saves the ended fight, or leaves it for a later event while its numbers are secret.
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
  local key = fight.key or ("mob:" .. fight.name)
  local name, duration, startTime, hits = fight.name, fight.duration, fight.startTime, fight.hits
  fight = nil
  ---@cast hits -nil
  if duration <= 0 or (amounts.done == 0 and amounts.taken == 0) then return end

  local record = {
    name = name,
    duration = duration,
    date = date("%Y-%m-%d %H:%M:%S"),
    curve = {},
    spells = spells,
    casts = hits.casts,
  }
  for _, kind in ipairs(ns.TYPES) do
    local typeHits = hits[kind.key]
    record[kind.key] = amounts[kind.key]
    record.curve[kind.key] = ns.CurveBuild(typeHits, startTime, duration, amounts[kind.key])
    -- Kept so the saved file shows whether the game let us read hit sizes.
    if typeHits.secret then record.secretHits = true end
  end

  local previous = ns.AddFight(key, record)
  ns.MeterResult(name, record, previous)
  ns.KillsChanged()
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
