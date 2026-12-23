-- How a fight's numbers grew over time, so a ghost can replay it at the original pace.
-- The damage meter only gives totals, so the shape comes from UNIT_COMBAT hits and is scaled to the meter's
-- total. Where the game keeps hit sizes secret, every hit counts the same. Secrets are never stored.
-- The API definitions type issecretvalue's argument too narrowly.
---@diagnostic disable: param-type-mismatch
local _, ns = ...

local STEP = 0.5 -- seconds per saved point
local OPENING = 0.5 -- the hit that starts a fight can arrive just before combat does

-- What the meter window can show. unit and action say which hits shape that type's curve.
ns.TYPES = {
  { key = "done", meterType = Enum.DamageMeterType.DamageDone, label = DAMAGE_METER_TYPE_DAMAGE_DONE,
    unit = "target", action = "WOUND" },
  { key = "taken", meterType = Enum.DamageMeterType.DamageTaken, label = DAMAGE_METER_TYPE_DAMAGE_TAKEN,
    unit = "player", action = "WOUND" },
  { key = "healing", meterType = Enum.DamageMeterType.HealingDone, label = DAMAGE_METER_TYPE_HEALING_DONE,
    unit = "player", action = "HEAL" },
}

local recording -- hits of the fight in progress, by type key
local lastHit = {}

local function add(hits, time, amount)
  if issecretvalue(amount) then
    hits.secret = true
    amount = 1
  end
  hits[#hits + 1] = { time = time, amount = amount }
end

local function onHit(unit, action, amount)
  if unit == "target" then
    local hostile = UnitCanAttack("player", "target")
    if not issecretvalue(hostile) and not hostile then return end
  end
  for _, kind in ipairs(ns.TYPES) do
    if kind.unit == unit and (issecretvalue(action) or action == kind.action) then
      if recording then
        add(recording[kind.key], GetTime(), amount)
      else
        lastHit[kind.key] = { time = GetTime(), amount = amount }
      end
    end
  end
end

for _, unit in ipairs({ "player", "target" }) do
  local frame = CreateFrame("Frame")
  frame:RegisterUnitEvent("UNIT_COMBAT", unit)
  frame:SetScript("OnEvent", function(_, _, _, action, _, amount) onHit(unit, action, amount) end)
end

function ns.CurveStart()
  recording = {}
  local now = GetTime()
  for _, kind in ipairs(ns.TYPES) do
    recording[kind.key] = {}
    local hit = lastHit[kind.key]
    if hit and now - hit.time <= OPENING then add(recording[kind.key], now, hit.amount) end
  end
  wipe(lastHit)
end

function ns.CurveStop()
  local hits = recording
  recording = nil
  return hits
end

-- The running total at every half second, or nil when no hit was seen.
function ns.CurveBuild(hits, startTime, duration, total)
  local steps = math.max(1, math.ceil(duration / STEP))
  local bins, sum = {}, 0
  for _, hit in ipairs(hits) do
    local i = math.min(steps, math.max(1, math.floor((hit.time - startTime) / STEP) + 1))
    local weight = hits.secret and 1 or hit.amount
    bins[i] = (bins[i] or 0) + weight
    sum = sum + weight
  end
  if sum == 0 then return nil end
  local curve, running = {}, 0
  for i = 1, steps do
    running = running + (bins[i] or 0)
    curve[i] = math.floor(total * running / sum + 0.5)
  end
  return curve
end

-- A past fight's running total after this many seconds. Without a curve it grows evenly.
function ns.CurveAt(curve, total, duration, elapsed)
  if elapsed >= duration then return total end
  if not curve then return total * elapsed / duration end
  local position = elapsed / STEP
  local i = math.floor(position)
  local lower = i == 0 and 0 or curve[i]
  return lower + ((curve[i + 1] or total) - lower) * (position - i)
end
