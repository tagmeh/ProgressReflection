-- Temporary: records what C_DamageMeter returns around boss fights, into ProgressReflectionDB.probe.
-- For testing, any other fight is recorded as a stand-in boss ("test fight").
-- Secret values are never stored, only marked as "<secret type>". Remove once the findings are in.
local _, ns = ...

-- The in-combat cap is lower so a long fight never crowds out the after-fight snapshots.
local KEEP_FIGHTS, MAX_DURING, MAX_SNAPSHOTS = 10, 30, 60
local TYPES = { "DamageDone", "Dps", "DamageTaken" }

local fight -- the fight still being recorded
local ticker

local function describe(value, depth)
  if issecretvalue(value) then return "<secret " .. type(value) .. ">" end
  local kind = type(value)
  if kind == "string" or kind == "number" or kind == "boolean" or kind == "nil" then return value end
  if kind ~= "table" or depth == 0 then return "<" .. kind .. ">" end
  if not canaccesstable(value) then return "<inaccessible table>" end
  local out = {}
  for k, v in pairs(value) do
    if type(k) ~= "number" or k <= 5 then out[k] = describe(v, (depth or 5) - 1) end
  end
  return out
end

-- Returns the raw result (nil on error) and its storable form.
local function call(fn, ...)
  local ok, result = pcall(fn, ...)
  if ok then return result, describe(result) end
  return nil, "error: " .. tostring(describe(result))
end

local function try(fn, ...)
  local ok, err = pcall(fn, ...)
  return ok and "ok" or "error: " .. tostring(describe(err))
end

-- The local player's row, or nil when it cannot be told apart.
local function findPlayer(session)
  local ok, found = pcall(function()
    for _, source in ipairs(session.combatSources) do
      if not issecretvalue(source.isLocalPlayer) and source.isLocalPlayer then return source end
    end
  end)
  return ok and found or nil
end

local bar = CreateFrame("StatusBar", nil, UIParent)
bar:SetSize(220, 18)
bar:SetPoint("TOP", 0, -160)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetStatusBarColor(0.2, 0.8, 0.4)
local label = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
label:SetPoint("CENTER")
bar:Hide()

-- Can a secret value drive a bar whose scale is a plain saved number (the ghost race)?
local function testWidgets(session, player)
  return {
    barOwnScale = try(function()
      bar:SetMinMaxValues(0, session.maxAmount)
      bar:SetValue(player.totalAmount)
    end),
    barSavedScale = try(function()
      bar:SetMinMaxValues(0, ProgressReflectionDB.probeScale or 100)
      bar:SetValue(player.amountPerSecond)
    end),
    setText = try(function() label:SetText(player.amountPerSecond) end),
    abbreviate = try(function() label:SetText(AbbreviateLargeNumbers(player.amountPerSecond)) end),
  }
end

local function snapshot(target, reason)
  if #target.snapshots >= MAX_SNAPSHOTS then return end
  local current = Enum.DamageMeterSessionType.Current
  local entry = {
    reason = reason,
    time = date("%H:%M:%S"),
    inCombat = InCombatLockdown(),
    combatRestricted = C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat),
    encounterRestricted = C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Encounter),
    meterEnabled = C_CVar.GetCVarBool("damageMeterEnabled"),
    meterAvailable = select(2, call(C_DamageMeter.IsDamageMeterAvailable)),
    duration = select(2, call(C_DamageMeter.GetSessionDurationSeconds, current)),
  }

  for _, name in ipairs(TYPES) do
    local meterType = Enum.DamageMeterType[name]
    local session, stored = call(C_DamageMeter.GetCombatSessionFromType, current, meterType)
    local result = { session = stored }
    local player = session and findPlayer(session)
    if player then
      result.player = describe(player)
      result.widgets = testWidgets(session, player)
      result.spellsBySourceGUID = select(2,
        call(C_DamageMeter.GetCombatSessionSourceFromType, current, meterType, player.sourceGUID))
    end
    ---@diagnostic disable-next-line: param-type-mismatch (the definitions type unit tokens too narrowly)
    local guid = UnitGUID("player")
    result.spellsByUnitGUID = select(2,
      call(C_DamageMeter.GetCombatSessionSourceFromType, current, meterType, guid))
    entry[name] = result
  end

  local sessions, stored = call(C_DamageMeter.GetAvailableCombatSessions)
  local ok = pcall(function()
    local last = assert(sessions)[#sessions]
    entry.sessionCount = #sessions
    entry.lastSession = describe(last)
    entry.lastSessionByID = select(2,
      call(C_DamageMeter.GetCombatSessionFromID, last.sessionID, Enum.DamageMeterType.DamageDone))
  end)
  if not ok then entry.sessions = stored end

  target.snapshots[#target.snapshots + 1] = entry
end

local function newFight(info)
  local log = ProgressReflectionDB.probe or {}
  ProgressReflectionDB.probe = log
  info.date = date("%Y-%m-%d %H:%M:%S")
  info.instanceType = select(2, GetInstanceInfo())
  info.snapshots = {}
  log[#log + 1] = info
  if #log > KEEP_FIGHTS then
    -- Drop the oldest stand-in first, so test fights never push out a real boss.
    local oldest = 1
    for i = 1, #log - 1 do
      if not log[i].encounterID then
        oldest = i
        break
      end
    end
    table.remove(log, oldest)
  end
  return info
end

local function updateBar()
  local session = call(C_DamageMeter.GetCombatSessionFromType,
    Enum.DamageMeterSessionType.Current, Enum.DamageMeterType.DamageDone)
  local player = session and findPlayer(session)
  if player then testWidgets(session, player) end
end

local function stopTicker()
  if ticker then ticker:Cancel() end
  ticker = nil
end

local function finish(target)
  -- After the fight the numbers should be readable: use them to scale the next fight's test bar.
  pcall(function()
    local session = C_DamageMeter.GetCombatSessionFromType(
      Enum.DamageMeterSessionType.Current, Enum.DamageMeterType.DamageDone)
    local perSecond = findPlayer(session).amountPerSecond
    if not issecretvalue(perSecond) and perSecond > 0 then ProgressReflectionDB.probeScale = perSecond * 1.5 end
  end)
  if fight == target then fight = nil end
  bar:Hide()
  print("Progress Reflection probe: fight recorded. /reload writes it to disk.")
end

local function startFight(info)
  stopTicker()
  local target = newFight(info)
  fight = target
  print("Progress Reflection probe: recording " .. tostring(target.encounterName) .. ".")
  bar:Show()
  snapshot(target, "encounter start")
  local seconds = 0
  ticker = C_Timer.NewTicker(1, function()
    seconds = seconds + 1
    updateBar()
    if (seconds == 3 or seconds % 10 == 0) and #target.snapshots < MAX_DURING then
      snapshot(target, "during, " .. seconds .. "s")
    end
  end)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("ENCOUNTER_START")
frame:RegisterEvent("ENCOUNTER_END")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "ENCOUNTER_START" then
    local encounterID, encounterName, difficultyID, groupSize = ...
    -- Combat can begin just before the encounter does: the real boss replaces that stand-in.
    if fight and not fight.encounterID and not fight.ended then
      table.remove(ProgressReflectionDB.probe)
    end
    startFight({
      encounterID = encounterID,
      encounterName = describe(encounterName),
      difficultyID = difficultyID,
      groupSize = groupSize,
    })
    return
  elseif event == "PLAYER_REGEN_DISABLED" then
    if not fight or fight.ended then startFight({ encounterName = "test fight" }) end
    return
  end

  local target = fight
  if not target then return end

  if event == "ENCOUNTER_END" then
    local success = select(5, ...)
    target.success = describe(success)
    target.ended = true
    stopTicker()
    snapshot(target, "encounter end")
    C_Timer.After(5, function()
      snapshot(target, "5s after end")
      if fight == target and not InCombatLockdown() then finish(target) end
    end)
  elseif event == "PLAYER_REGEN_ENABLED" then
    if not target.encounterID and target.encounterName == "test fight" then
      target.ended = true
      stopTicker()
    end
    snapshot(target, "combat ended")
    if target.ended then
      C_Timer.After(3, function()
        if fight ~= target then return end
        snapshot(target, "3s after combat")
        finish(target)
      end)
    end
  else
    local restrictionType, state = ...
    if state == Enum.AddOnRestrictionState.Inactive then
      C_Timer.After(0, function() snapshot(target, "restriction " .. restrictionType .. " lifted") end)
    end
  end
end)

-- /reflection probe: one snapshot now, inside or outside a boss fight.
function ns.Probe()
  -- Back-to-back manual snapshots share one entry, so they never push boss fights out of the log.
  local previous = (ProgressReflectionDB.probe or {})[#(ProgressReflectionDB.probe or {})]
  local target = fight or (previous and previous.encounterName == "manual" and previous)
    or newFight({ encounterName = "manual" })
  snapshot(target, "manual")
  print("Progress Reflection probe: snapshot taken. /reload writes it to disk.")
end
