-- Limites de déplacement par phase, mesurées depuis la position du MJ après la pose du marqueur au sol.
local UI = _G.EasySanaluneUI
local Core = _G.EasySanaluneCore
local I, Movement, Protocol = UI._internals, _G.EasySanaluneCore.Movement, _G.EasySanaluneCore.Protocol
local M = { info = {}, requests = {}, lastRequests = {}, bindings = {}, pending = {}, serial = 0, received = 0 }
UI.movementMarkers = M

local function key(name) return I.normalize_player_name_key(name) end
local function finite(n) return type(n) == "number" and n == n and math.abs(n) < math.huge end
local function integer(n) return finite(n) and n == math.floor(n) end
local function refresh()
  UI.NotifyCombatModalRefresh()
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
function UI.CanManageMovementMarkers() return can_mark() end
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

function UI.GetGroupMovementPlayers()
  local players = {}
  for _, unit in ipairs(group_units()) do
    local name = UnitExists(unit) and unit_name(unit)
    if name and UnitGUID(unit) ~= UnitGUID("player") then
      local isMJ = false
      for known in pairs(UI.knownMJs or {}) do if key(known) == key(name) then isMJ = true end end
      if not isMJ then
        local info = M.info[key(name)]
        if info and info.guid ~= UnitGUID(unit) then info = nil end
        local live = UI.playerMovementStates[key(name)]
        players[#players + 1] = { name = name, guid = UnitGUID(unit), unit = unit,
          connected = UnitIsConnected(unit), speed = info and info.speed or (live and live.budgetPercent) }
      end
    end
  end
  table.sort(players, function(a, b) return a.name < b.name end)
  return players
end

local function request_info(name, purpose)
  if not I.getState().mj_enabled or not can_mark() then return false end
  local unit = group_unit(name)
  if not unit or not UnitIsConnected(unit) then return false end
  if not purpose then
    local lastRequest = M.lastRequests[key(name)]
    if lastRequest and GetTime() - lastRequest < 2 then return true end
    for _, request in pairs(M.requests) do
      if key(request.name) == key(name) and GetTime() - request.at < 2 then return true end
    end
    local info = M.info[key(name)]
    if info and GetTime() - info.at < 2 then return true end
  end
  M.serial = M.serial + 1
  local nonce = tostring(M.serial)
  local request = { name = name, guid = UnitGUID(unit), at = GetTime(), purpose = purpose }
  M.lastRequests[key(name)] = request.at
  M.requests[nonce] = request
  if not send(Protocol.build_movement_info_request(nonce), name) then M.requests[nonce] = nil; return false end
  C_Timer.After(4, function()
    if M.requests[nonce] ~= request then return end
    M.requests[nonce] = nil
    if purpose or (UI.MovementMarkerDialog and UI.MovementMarkerDialog:IsShown()
        and key(UI.MovementMarkerDialog.selectedName) == key(name)) then status("marker_timeout") end
  end)
  return true
end
UI.RequestMovementMarkerInfo = request_info

function UI.GetMovementMarkerBlockReason(name, marker, measuring)
  if not IsInGroup() then return "marker_no_group" end
  if not can_mark() then return "marker_no_permission" end
  if InCombatLockdown() then return "marker_lockdown" end
  if not integer(marker) or marker < 1 or marker > 8 then return "marker_unavailable" end
  local state = UI.GetCombatState()
  if not state.active then return "marker_no_combat" end
  if not I.getState().mj_enabled or key(state.startedBy) ~= key(UnitName("player")) then return "marker_not_owner" end
  if M.placementPending then return M.placementPending.cancelled and "marker_cancel_pose" or "marker_waiting_pose" end
  local unit = name and group_unit(name)
  if not unit then return name and "marker_player_unavailable" or "marker_no_player" end
  if not UnitIsConnected(unit) then return "marker_player_unavailable" end
  local info = M.info[key(name)]
  if not info or info.guid ~= UnitGUID(unit) or GetTime() - info.at > 10 then return "marker_waiting" end
  if not IsRaidMarkerActive then return "marker_unavailable" end
  local binding = M.bindings[UnitGUID(unit)]
  if measuring then
    if not binding or binding.marker ~= marker or not IsRaidMarkerActive(marker) then return "marker_place_first" end
    return
  end
  if binding and binding.marker ~= marker and IsRaidMarkerActive(binding.marker) then return "marker_release_first" end
  if IsRaidMarkerActive(marker) then return binding and binding.marker == marker and "marker_release_first" or "marker_busy" end
end

local function retry_command(pending, attempt)
  if M.pending[pending.sequence] ~= pending then return end
  if not same_phase(pending) then M.pending[pending.sequence] = nil; return end
  if attempt >= 4 then
    M.pending[pending.sequence] = nil
    status("marker_timeout")
    return
  end
  send(pending.message, pending.name)
  C_Timer.After(1, function() retry_command(pending, attempt + 1) end)
end

local function issue_limit(binding, action, yards)
  local state = UI.GetCombatState()
  if not state.active then return end
  M.serial = M.serial + 1
  local pending = { name = binding.name, guid = binding.guid, marker = binding.marker, yards = yards,
    sequence = M.serial, combatId = state.combatId, round = state.round, side = state.side, action = action }
  pending.message = Protocol.build_movement_marker_limit(pending.combatId, pending.sequence,
    pending.round, pending.side, pending.guid, action, yards, pending.marker)
  M.pending[pending.sequence] = pending
  retry_command(pending, 1)
end

local function finish_placement(candidate, position)
  if not same_phase(candidate) then status("marker_rejected"); return end
  local unit = group_unit(candidate.name, candidate.guid)
  if not unit or not UnitIsConnected(unit) then status("marker_player_unavailable"); return end
  local foot = position and candidate.positions[position.space]
  local distance, reason = Movement.marker_distance(foot, position)
  if not distance then status(reason == "distance" and "marker_too_far" or "marker_unknown_position"); return end
  if not IsRaidMarkerActive(candidate.marker) then status("marker_place_failed"); return end
  local binding = M.bindings[candidate.guid]
  if not binding or binding.measurement ~= candidate then return end
  issue_limit(binding, "set", distance)
end

local function cancel_pending_for(guid)
  for sequence, pending in pairs(M.pending) do
    if pending.guid == guid then M.pending[sequence] = nil end
  end
end

function UI.PrepareMovementMarker(button, name, marker)
  button.markerCandidate = nil
  -- En combat WoW, les attributs protégés doivent rester intacts. La macro vérifie aussi la condition nocombat.
  if InCombatLockdown() then status("marker_lockdown"); return false end
  button:SetAttribute("macrotext", "")
  local reason = UI.GetMovementMarkerBlockReason(name, marker)
  if reason then status(reason); return false end
  local unit, state = group_unit(name), UI.GetCombatState()
  local previous = M.bindings[UnitGUID(unit)]
  -- Le client permet de viser au sol, mais ne fournit pas les coordonnées du clic.
  -- Le MJ déclenche donc la mesure depuis sa propre position, après la pose.
  button:SetAttribute("macrotext", "/wm [nocombat] " .. marker)
  button.markerCandidate = { name = name, guid = UnitGUID(unit), marker = marker,
    combatId = state.combatId, round = state.round, side = state.side, previousBinding = previous }
  M.placementPending = button.markerCandidate
  return true
end

function UI.FinishMovementMarker(button)
  local candidate = button.markerCandidate
  button.markerCandidate = nil
  if not candidate then return end
  if not InCombatLockdown() then button:SetAttribute("macrotext", "") end
  local binding = { name = candidate.name, guid = candidate.guid, marker = candidate.marker, placement = candidate }
  M.bindings[candidate.guid] = binding
  local function reject()
    if M.placementPending == candidate then M.placementPending = nil end
    if M.bindings[candidate.guid] == binding then M.bindings[candidate.guid] = candidate.previousBinding end
    if not candidate.cancelled then status("marker_place_failed") else refresh() end
  end
  local function confirm(closedChecks)
    if M.placementPending ~= candidate then return end
    if not same_phase(candidate) then candidate.cancelled = true end
    if IsRaidMarkerActive(candidate.marker) then
      M.placementPending = nil
      if candidate.cancelled then
        if not (can_mark() and type(ClearRaidMarker) == "function" and pcall(ClearRaidMarker, candidate.marker)) then
          M.bindings[candidate.guid] = binding
          I.l_print("marker_cleanup_failed")
        end
        refresh()
      else
        binding.placement = nil
        status("marker_ready_to_measure")
      end
      return
    end
    -- Suivre le ciblage jusqu’à sa fermeture, même si Suite ou Fin a annulé la pose.
    -- Laisser ensuite deux secondes au serveur pour actualiser le marqueur.
    if SpellIsTargeting and SpellIsTargeting() then closedChecks = 0 end
    if closedChecks >= 20 then reject(); return end
    C_Timer.After(0.1, function() confirm(closedChecks + 1) end)
  end
  status("marker_waiting_pose")
  confirm(0)
end

function UI.MeasureMovementMarker(name, marker)
  local reason = UI.GetMovementMarkerBlockReason(name, marker, true)
  if reason then status(reason); return false end
  local positions = { unit = UI.GetMovementWorldPosition("player"), epsilon = UI.GetMovementWorldPosition("player", "epsilon") }
  if not positions.unit and not positions.epsilon then status("marker_unknown_position"); return false end
  local unit, state = group_unit(name), UI.GetCombatState()
  local candidate = { name = name, guid = UnitGUID(unit), marker = marker, positions = positions,
    combatId = state.combatId, round = state.round, side = state.side }
  local binding = M.bindings[candidate.guid]
  cancel_pending_for(candidate.guid)
  binding.measurement = candidate
  status("marker_waiting_ack")
  if not request_info(name, candidate) then status("marker_rejected"); return false end
  return true
end

function UI.PrepareMovementMarkerRemoval(button, name)
  button.markerRemoval = nil
  if InCombatLockdown() then status("marker_lockdown"); return false end
  button:SetAttribute("macrotext", "")
  if not can_mark() then status("marker_no_permission"); return false end
  local unit = group_unit(name)
  local binding = unit and M.bindings[UnitGUID(unit)]
  if not binding then return false end
  local state = UI.GetCombatState()
  if state.active and key(state.startedBy) ~= key(UnitName("player")) then status("marker_not_owner"); return false end
  button:SetAttribute("macrotext", "/cwm [nocombat] " .. binding.marker .. "\n/stopspelltarget")
  button.markerRemoval = binding
  return true
end

function UI.FinishMovementMarkerRemoval(button)
  local binding = button.markerRemoval
  button.markerRemoval = nil
  if not binding then return end
  if not InCombatLockdown() then button:SetAttribute("macrotext", "") end
  local candidate = M.placementPending
  if candidate and candidate.guid == binding.guid and candidate.marker == binding.marker then
    candidate.cancelled = true
    M.placementPending = nil
  end
  local function confirm(attempt)
    if not IsRaidMarkerActive(binding.marker) then
      cancel_pending_for(binding.guid)
      M.bindings[binding.guid] = nil
      if UI.GetCombatState().active then issue_limit(binding, "clear", 0)
      else status("marker_cleared", I.get_display_name_for(binding.name)) end
    elseif attempt < 20 then C_Timer.After(0.1, function() confirm(attempt + 1) end)
    else status("marker_place_failed") end
  end
  confirm(1)
end

function UI.HandleMovementMarkerPhase()
  local failed = false
  for guid, binding in pairs(M.bindings) do
    if can_mark() and type(ClearRaidMarker) == "function" and pcall(ClearRaidMarker, binding.marker) then
      M.bindings[guid] = nil
    else failed = true end
  end
  M.received = 0
  if M.placementPending then M.placementPending.cancelled = true end
  M.lastIncoming = nil
  M.pending = {}
  M.status = nil
  for _, binding in pairs(M.bindings) do binding.yards = nil; binding.placement = nil; binding.measurement = nil end
  if UI.movementState then UI.movementState.markerLimit = nil end
  if failed then I.l_print("marker_cleanup_failed") end
end

function UI.HandleMovementMarkerMessage(parsed, channel, sender)
  local kinds = Protocol.TYPES
  local kind = parsed.type
  if kind ~= kinds.MOVEMENT_INFO_REQUEST and kind ~= kinds.MOVEMENT_INFO
      and kind ~= kinds.MOVEMENT_MARKER_LIMIT and kind ~= kinds.MOVEMENT_MARKER_ACK then return false end
  if parsed.version ~= "1" or channel ~= "WHISPER" or not IsInGroup() then return true end
  local unit = group_unit(sender)
  if not unit then return true end
  if kind == kinds.MOVEMENT_INFO_REQUEST then
    if not can_mark(unit) then return true end
    local position = UI.GetMovementWorldPosition("player") or UI.GetMovementWorldPosition("player", "epsilon")
    local proactivity = UI.ProactivityMovementMultiplier and UI.ProactivityMovementMultiplier(UI.GetCombatState()) or 1
    local speed = Movement.clamp_speed(Core.Spells.movement_speed(I.getState()) * proactivity)
    send(Protocol.build_movement_info(parsed.nonce, speed, UnitGUID("player"), position), sender)
  elseif kind == kinds.MOVEMENT_INFO then
    local request = M.requests[parsed.nonce]
    if not request or key(sender) ~= key(request.name) or parsed.guid ~= request.guid or UnitGUID(unit) ~= request.guid
        or not integer(parsed.speed) or parsed.speed < 0 or parsed.speed > Movement.MAX_MOVEMENT_SPEED then return true end
    M.requests[parsed.nonce] = nil
    M.info[key(sender)] = { speed = parsed.speed, guid = parsed.guid, position = parsed.position, at = GetTime() }
    if request.purpose then finish_placement(request.purpose, parsed.position) end
    refresh()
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
  else
    local pending = M.pending[parsed.sequence]
    if not pending or not same_phase(parsed) or key(sender) ~= key(pending.name)
        or UnitGUID(unit) ~= pending.guid then return true end
    M.pending[parsed.sequence] = nil
    if not parsed.accepted then status("marker_rejected"); return true end
    local binding = M.bindings[pending.guid]
    if binding and pending.action == "set" then
      binding.yards = pending.yards
      binding.combatId, binding.round, binding.side = pending.combatId, pending.round, pending.side
    end
    status(pending.action == "set" and "marker_confirmed" or "marker_cleared",
      I.get_display_name_for(pending.name), pending.yards)
    I.push_combat_history_event("movement_marker", M.status, { actor = pending.name })
  end
  return true
end
