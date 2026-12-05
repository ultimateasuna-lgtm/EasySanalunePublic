-- Mesure du déplacement commun entre deux points repérés par le MJ.
local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, Movement, Protocol = UI._internals, Core.Movement, Core.Protocol
local M = { points = {}, received = 0 }
UI.movementMarkers = M

local function key(name) return I.normalize_player_name_key(name) end
local function finite(n) return type(n) == "number" and n == n and math.abs(n) < math.huge end
local function integer(n) return finite(n) and n == math.floor(n) end
local function refresh()
  if UI.RefreshMovementMarkerDialog then UI.RefreshMovementMarkerDialog() end
end
local function status(localeKey, ...)
  M.status = I.l_get(localeKey, ...)
  refresh()
end
local function unit_name(unit)
  local name, realm = UnitFullName(unit)
  if not name then return nil end
  return realm and realm ~= "" and (name .. "-" .. realm) or name
end
local function group_units()
  local units = {}
  if IsInRaid() then
    for index = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. index end
  elseif IsInGroup() then
    units[1] = "player"
    for index = 1, GetNumSubgroupMembers() do units[#units + 1] = "party" .. index end
  end
  return units
end
local function group_unit(name, guid)
  for _, unit in ipairs(group_units()) do
    if UnitExists(unit) and (guid and UnitGUID(unit) == guid or not guid and key(unit_name(unit)) == key(name)) then
      return unit
    end
  end
end
local function can_mark(unit)
  return IsInGroup() and (not IsInRaid() or (UnitIsGroupLeader and UnitIsGroupLeader(unit or "player"))
    or (UnitIsGroupAssistant and UnitIsGroupAssistant(unit or "player")))
end
local function send(message, recipient)
  if not (IsInGroup() and C_ChatInfo and C_ChatInfo.SendAddonMessage and recipient) then return false end
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, message, "WHISPER", recipient)
  return true
end
local function same_phase(data)
  local state = UI.GetCombatState()
  return state.active and data.combatId == state.combatId and data.round == state.round and data.side == state.side
end

function UI.GetMovementWorldPosition(unit, space)
  unit = unit or "player"
  local fn = UnitPosition
  if space == "epsilon" then fn = C_Epsilon and C_Epsilon.GetPosition end
  if not fn or space == "epsilon" and unit ~= "player" then return nil end
  local ok, x, y, z, map
  if space == "epsilon" then ok, x, y, z, map = pcall(fn)
  else ok, x, y, z, map = pcall(fn, unit) end
  if not ok or not finite(x) or not finite(y) or not finite(z) or not finite(map) then return nil end
  local phase
  if C_Epsilon and type(C_Epsilon.GetPhaseId) == "function" then
    local succeeded, value = pcall(C_Epsilon.GetPhaseId)
    if succeeded and value ~= nil then phase = tostring(value) end
  end
  return { x = x, y = y, z = z, map = map, space = space or "unit", phase = phase }
end

function UI.GetMovementMarkerBlockReason(marker)
  if not IsInGroup() then return "marker_no_group" end
  if not can_mark() then return "marker_no_permission" end
  if InCombatLockdown() then return "marker_lockdown" end
  if not UI.CanSetCombatSpellRanges() then return "marker_not_owner" end
  if not IsRaidMarkerActive or not integer(marker) or marker < 1 or marker > 8 then return "marker_unavailable" end
  if M.placementPending then return M.placementPending.cancelled and "marker_cancel_pose" or "marker_waiting_pose" end
  if M.removalPending then return "marker_waiting_removal" end
  local first = M.points[1]
  if M.points[2] or first and (not (first.epsilon or first.native) or not IsRaidMarkerActive(first.marker)) then
    return "marker_release_first"
  end
  if IsRaidMarkerActive(marker) then return "marker_busy" end
end

function UI.PrepareMovementMarker(button, marker)
  button.markerCandidate = nil
  if InCombatLockdown() then status("marker_lockdown"); return end
  button:SetAttribute("macrotext", "")
  local reason = UI.GetMovementMarkerBlockReason(marker)
  if reason then status(reason); return end
  button:SetAttribute("macrotext", "/wm [nocombat] " .. marker)
  button.markerCandidate = { marker = marker }
  M.placementPending = button.markerCandidate
end

function UI.FinishMovementMarker(button)
  local candidate = button.markerCandidate
  button.markerCandidate = nil
  if not candidate then return end
  if not InCombatLockdown() then button:SetAttribute("macrotext", "") end
  local function confirm(closedChecks)
    if M.placementPending ~= candidate then return end
    if not UI.CanSetCombatSpellRanges() or not can_mark() then candidate.cancelled = true end
    if IsRaidMarkerActive(candidate.marker) then
      M.placementPending = nil
      if candidate.cancelled then
        if can_mark() and type(ClearRaidMarker) == "function" and pcall(ClearRaidMarker, candidate.marker) then
          refresh()
          return
        end
        M.points[#M.points + 1] = candidate
        status("marker_cleanup_failed")
        return
      end
      -- Le client confirme la pose sans transmettre les coordonnées du clic.
      candidate.epsilon = UI.GetMovementWorldPosition("player", "epsilon")
      candidate.native = UI.GetMovementWorldPosition("player")
      local first = M.points[1]
      M.points[#M.points + 1] = candidate
      if not first then
        status((candidate.epsilon or candidate.native) and "marker_second_point" or "marker_unknown_position")
        return
      end
      if not IsRaidMarkerActive(first.marker) then status("marker_place_failed"); return end
      local distance, reason = Movement.marker_distance(first.epsilon, candidate.epsilon)
      if not distance and reason ~= "distance" then
        distance, reason = Movement.marker_distance(first.native, candidate.native)
      end
      if not distance then status(reason == "distance" and "marker_too_far" or "marker_unknown_position"); return end
      UI.SetCombatMovementYards(distance)
      status("marker_group_distance", distance, UI.GetCombatMovementYards())
      return
    end
    -- Laisser au serveur deux secondes après la fermeture du ciblage au sol.
    if SpellIsTargeting and SpellIsTargeting() then closedChecks = 0 end
    if closedChecks >= 20 then
      M.placementPending = nil
      if not candidate.cancelled then status("marker_place_failed") else refresh() end
      return
    end
    C_Timer.After(0.1, function() confirm(closedChecks + 1) end)
  end
  status("marker_waiting_pose")
  confirm(0)
end

function UI.CanRemoveMovementMarkers()
  return M.points[1] and not M.placementPending and not M.removalPending and not InCombatLockdown()
    and can_mark() and UI.CanSetCombatSpellRanges() and IsRaidMarkerActive ~= nil
end

function UI.PrepareMovementMarkerRemoval(button)
  if InCombatLockdown() then return end
  button:SetAttribute("macrotext", "")
  if not UI.CanRemoveMovementMarkers() then return end
  local commands = {}
  for _, point in ipairs(M.points) do commands[#commands + 1] = "/cwm [nocombat] " .. point.marker end
  button:SetAttribute("macrotext", table.concat(commands, "\n") .. "\n/stopspelltarget")
  M.removalPending = M.points
end

function UI.FinishMovementMarkerRemoval(button)
  if not InCombatLockdown() then button:SetAttribute("macrotext", "") end
  local points = M.removalPending
  if not points then return end
  local function confirm(attempt)
    if M.removalPending ~= points then return end
    for _, point in ipairs(points) do
      if IsRaidMarkerActive(point.marker) then
        if attempt < 20 then C_Timer.After(0.1, function() confirm(attempt + 1) end)
        else M.removalPending = nil; status("marker_place_failed") end
        return
      end
    end
    M.points, M.removalPending = {}, nil
    status("marker_group_cleared")
  end
  confirm(1)
end

function UI.HandleMovementMarkerPhase()
  local remaining = {}
  for _, point in ipairs(M.points) do
    if IsRaidMarkerActive and IsRaidMarkerActive(point.marker)
        and not (can_mark() and type(ClearRaidMarker) == "function" and pcall(ClearRaidMarker, point.marker)) then
      -- Un marqueur non retiré peut être libéré à la main. Sa position n'est plus utilisable.
      remaining[#remaining + 1] = { marker = point.marker }
    end
  end
  M.points, M.removalPending, M.status = remaining, nil, nil
  M.received, M.lastIncoming = 0, nil
  if M.placementPending then M.placementPending.cancelled = true end
  if UI.movementState then UI.movementState.markerLimit = nil end
  if #remaining > 0 then I.l_print("marker_cleanup_failed") end
  refresh()
end

-- Les anciens MJ peuvent encore envoyer leurs limites personnelles.
function UI.HandleMovementMarkerMessage(parsed, channel, sender)
  local kinds = Protocol.TYPES
  local kind = parsed.type
  if kind ~= kinds.MOVEMENT_INFO_REQUEST and kind ~= kinds.MOVEMENT_INFO
      and kind ~= kinds.MOVEMENT_MARKER_LIMIT and kind ~= kinds.MOVEMENT_MARKER_ACK then return false end
  if kind == kinds.MOVEMENT_INFO or kind == kinds.MOVEMENT_MARKER_ACK then return true end
  if parsed.version ~= "1" or channel ~= "WHISPER" or not IsInGroup() then return true end
  local unit = group_unit(sender)
  if not unit then return true end
  if kind == kinds.MOVEMENT_INFO_REQUEST then
    if not can_mark(unit) then return true end
    local position = UI.GetMovementWorldPosition("player") or UI.GetMovementWorldPosition("player", "epsilon")
    local proactivity = UI.ProactivityMovementMultiplier and UI.ProactivityMovementMultiplier(UI.GetCombatState()) or 1
    local speed = Movement.clamp_speed(Core.Spells.movement_speed(I.getState()) * proactivity)
    send(Protocol.build_movement_info(parsed.nonce, speed, UnitGUID("player"), position), sender)
  elseif kind == kinds.MOVEMENT_MARKER_LIMIT then
    local state = UI.GetCombatState()
    local authorized = key(sender) == key(state.startedBy) and can_mark(unit)
    if not authorized or not same_phase(parsed) or parsed.targetGuid ~= UnitGUID("player")
        or not integer(parsed.sequence) or parsed.sequence <= 0 then return true end
    local accepted = false
    local valid = (parsed.action == "set" or parsed.action == "clear") and finite(parsed.yards)
      and parsed.yards >= 0 and parsed.yards <= Movement.MAX_MARKER_YARDS
      and integer(parsed.marker) and parsed.marker >= 1 and parsed.marker <= 8
    if valid and parsed.sequence > M.received then
      accepted = UI.SetPersonalMovementLimit(parsed.action == "set" and parsed.yards or nil, parsed.marker)
      if accepted then
        M.received, M.lastIncoming = parsed.sequence, parsed
        if parsed.action == "set" then I.l_print("marker_received", parsed.yards)
        else I.l_print("marker_self_cleared") end
      end
    elseif valid and parsed.sequence == M.received and M.lastIncoming then
      accepted = parsed.action == M.lastIncoming.action and parsed.yards == M.lastIncoming.yards
        and parsed.marker == M.lastIncoming.marker
    end
    send(Protocol.build_movement_marker_ack(state.combatId, parsed.sequence, state.round, state.side, accepted), sender)
  end
  return true
end
