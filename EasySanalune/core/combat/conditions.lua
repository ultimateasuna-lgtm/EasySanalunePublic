local Core = _G.EasySanaluneCore
local C = {}
Core.Conditions = C

function C.phase(combat)
  return (combat.round - 1) * 2 + (combat.side == combat.startSide and 0 or 1)
end

function C.next_turn(combat, side)
  return C.phase(combat) + (combat.side == side and 2 or 1)
end

function C.state(target, combat)
  if not target or not combat.active then return end
  local saved = target.combatConditions
  if type(saved) ~= "table" or saved.combatId ~= tostring(combat.combatId) then
    saved = { combatId = tostring(combat.combatId), seen = {} }
    target.combatConditions = saved
  end
  if type(saved.seen) ~= "table" then saved.seen = {} end
  local untilPhase = Core.Damage.amount(saved.proneUntil)
  -- Une durée nulle représente À terre jusqu’au relevage, y compris pour les anciens états à durée limitée.
  if untilPhase and untilPhase > 0 then saved.proneNextPhase = saved.proneNextPhase or untilPhase end
  saved.proneUntil = untilPhase and 0 or nil
  if saved.standRound ~= combat.round then saved.standRound = nil end
  local g = saved.grapple
  local progress = type(g) == "table" and Core.Damage.amount(g.progress)
  if g and (type(g) ~= "table" or type(g.holder) ~= "string" or #g.holder > 80 or #g.holder == 0
      or type(g.required) ~= "number" or g.required < 1 or g.required > 3 or g.required ~= math.floor(g.required)
      or not progress or progress >= g.required) then saved.grapple = nil end
  if saved.grapple then
    saved.grapple.progress = progress
    if saved.grapple.expiresRound ~= nil then
      local expires = Core.Damage.amount(saved.grapple.expiresRound)
      if not expires or expires <= combat.round then saved.grapple = nil else saved.grapple.expiresRound = expires end
    end
  end
  if saved.grapple and type(saved.grapple.name) ~= "string" then saved.grapple.name = nil end
  return saved
end

local function once(saved, id, kind)
  local key = tostring(id) .. ":" .. kind
  if saved.seen[key] then return false end
  saved.seen[key] = true
  return true
end

function C.prone(target, id, combat, side)
  local saved = C.state(target, combat)
  if not saved or not once(saved, id, "prone") then return false end
  saved.proneUntil = 0
  saved.proneNextPhase = C.next_turn(combat, side)
  return true
end

function C.stand(target, id, combat)
  local saved = C.state(target, combat)
  local status = Core.Statuses and Core.Statuses.records(target).prone
  if not saved or not (saved.proneUntil or status) or not once(saved, id, "stand") then return false end
  saved.proneUntil, saved.proneNextPhase = nil, nil
  if status then Core.Statuses.remove(target, "prone") end
  if target.combatVitality then target.combatVitality.wakeRound = nil end
  return true
end

function C.grapple(target, id, holder, holderName, required, combat)
  local saved = C.state(target, combat)
  if not saved or saved.grapple or not once(saved, id, "grapple") then return false end
  saved.grapple = { holder = holder, name = holderName, required = math.max(1, math.min(3, required or 1)), progress = 0 }
  return true
end

function C.escape(target, id, holder, combat)
  local saved = C.state(target, combat)
  local g = saved and saved.grapple
  if not g or g.holder ~= holder or not once(saved, id, "escape") then return false end
  g.progress = g.progress + 1
  local count, required = g.progress, g.required
  if count >= required then saved.grapple = nil end
  return true, count, required, count >= required
end

function C.release(target, id, holder, combat)
  local saved = C.state(target, combat)
  if not saved or not saved.grapple or holder and saved.grapple.holder ~= holder or not once(saved, id, "release") then return false end
  saved.grapple = nil
  return true
end

function C.movement_blocked(target, combat)
  local saved = C.state(target, combat)
  if saved and saved.standRound == combat.round then return true, "tactic_self_stand_spent" end
  if saved and saved.proneUntil and not Core.Statuses then return true, "condition_prone" end
  if Core.Statuses and Core.Statuses.movement(target, combat) == 0 then return true, "status_movement_blocked" end
  if saved and saved.grapple then return true, "condition_grapple" end
  return false
end

function C.can_dodge(target, combat)
  local saved = C.state(target, combat)
  return not (saved and saved.grapple) and (not Core.Statuses or Core.Statuses.can_defend(target, "DODGE", combat))
end
