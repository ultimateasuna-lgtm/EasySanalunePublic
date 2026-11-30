local L = _G.EasySanaluneLocale.get
local Core = _G.EasySanaluneCore or {}
_G.EasySanaluneCore = Core

Core.Resolution = Core.Resolution or {}
local Resolution = Core.Resolution

local function effective_crit_threshold(base, opposingFailure)
  local threshold = tonumber(base)
  if threshold and threshold > 0 then
    return math.min(100, math.max(40, threshold) + math.max(0, tonumber(opposingFailure) or 0))
  end
  return threshold
end

function Resolution.effective_crit_thresholds(critOff, critDef, critOffFailure, critDefFailure)
  return effective_crit_threshold(critOff, critDefFailure),
    effective_crit_threshold(critDef, critOffFailure)
end

function Resolution.compute(attackRoll, defendRoll, critOff, critDef, critOffFailure, critDefFailure)
  local diff = attackRoll - defendRoll
  local hit = diff > 0
  local critCount = 0
  local defCritCount = 0
  local CRIT_CAP = 5
  local effectiveCritOff, effectiveCritDef = Resolution.effective_crit_thresholds(
    critOff, critDef, critOffFailure, critDefFailure)

  if hit then
    if effectiveCritOff and effectiveCritOff > 0 then
      critCount = math.min(CRIT_CAP, math.floor(diff / effectiveCritOff))
    end
  else
    local defDiff = -diff
    if effectiveCritDef and effectiveCritDef > 0 then
      defCritCount = math.min(CRIT_CAP, math.floor(defDiff / effectiveCritDef))
    end
  end

  return hit, diff, critCount, defCritCount
end

function Resolution.extract_bonus_from_label(text)
  local raw = tostring(text or "")
  local bonus = string.match(raw, "%(([%+%-]%d+)%)")
  return tonumber(bonus) or 0
end

local function format_roll_segment(baseRoll, totalRoll)
  local baseValue = tonumber(baseRoll) or 0
  local totalValue = tonumber(totalRoll)
  if not totalValue or totalValue == baseValue then
    return tostring(baseRoll)
  end

  local bonus = totalValue - baseValue
  return string.format("%d (%+d) => %d", baseValue, bonus, totalValue)
end

function Resolution.format_text(attacker, mobName, attackRoll, defendRoll, attackTotal, defendTotal, hit, diff, critCount, defCritCount, attackReason, defenseReason)
  local result = hit and L("resolution_hit") or L("resolution_miss")
  local sign = diff > 0 and "+" or ""

  local atkSegment = format_roll_segment(attackRoll, attackTotal)
  local defSegment = format_roll_segment(defendRoll, defendTotal)

  local text = string.format(
    L("resolution_format"),
    attacker,
    (mobName ~= "" and mobName or "Mob"),
    atkSegment,
    defSegment,
    result,
    sign,
    diff
  )

  if hit and critCount >= 1 then
    if critCount == 1 then
      text = text .. L("resolution_crit_single")
    elseif critCount == 2 then
      text = text .. L("resolution_crit_double")
    elseif critCount == 3 then
      text = text .. L("resolution_crit_triple")
    else
      text = text .. L("resolution_crit_multiple") .. critCount
    end
  elseif not hit and defCritCount >= 1 then
    if defCritCount == 1 then
      text = text .. L("resolution_def_crit_single")
    elseif defCritCount == 2 then
      text = text .. L("resolution_def_crit_double")
    elseif defCritCount == 3 then
      text = text .. L("resolution_def_crit_triple")
    else
      text = text .. L("resolution_def_crit_multiple") .. defCritCount
    end
  end

  local reasonSegments = {}
  local attackReasonText = tostring(attackReason or "")
  local defenseReasonText = tostring(defenseReason or "")
  if attackReasonText ~= "" then
    reasonSegments[#reasonSegments + 1] = attackReasonText
  end
  if defenseReasonText ~= "" then
    reasonSegments[#reasonSegments + 1] = defenseReasonText
  end
  if #reasonSegments > 0 then
    text = text .. " [" .. table.concat(reasonSegments, " | ") .. "]"
  end

  return text
end
