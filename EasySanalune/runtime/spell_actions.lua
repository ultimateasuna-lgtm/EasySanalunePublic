-- Ciblage des soutiens, choix de défense et confirmation des effets entre le lanceur, la cible et le MJ.

local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, A, D = UI._internals, Core.Spells, Core.SpellActions, Core.Damage
local L = _G.EasySanaluneLocale.get
local R = { serial = 0, jobs = {}, inbox = {}, completed = {}, fragments = {} }
local rangePending
local positionRequests, positionSerial, lastPositionQuery = {}, 0, nil
local function current_combat_mj(sender)
  local combat = UI.GetCombatState()
  return combat.active and UI.SpellSamePlayer(sender, combat.startedBy)
end
local function peaceful_id(id)
  if id then return id:match("^ss(%d+)%-(%d+)%-([%w]+)$") end
end
UI.spellActionState = R

local function full_name(unit)
  local name, realm = UnitFullName(unit)
  return name and (realm and realm ~= "" and name .. "-" .. realm or name)
end

function UI.GetSpellMobRoster()
  local state, combat = I.getState(), UI.GetCombatState()
  if state.mj_enabled and UI.SpellSamePlayer(combat.startedBy, UnitName("player")) then return state.mj_mobs, "" end
  local synced = UI.GetSyncedMobState()
  if synced and synced.complete and UI.SpellSamePlayer(synced.sender, UI.GetSpellMJ()) then
    return synced.mobs, synced.syncId
  end
end

local function unique_named_mob(mobs, name)
  local foundId, found
  for id, mob in pairs(mobs) do
    if mob.name == name then
      if found then return nil end
      foundId, found = id, mob
    end
  end
  if found and not found.npc_unit_guid then return foundId, found end
end

function UI.GetTargetedSpellMob()
  local guid = Core.MJ.npc_unit_guid(UnitGUID("target"))
  if not guid then return nil end
  local mobs = UI.GetSpellMobRoster() or {}
  local foundId, found
  for id, mob in pairs(mobs) do
    if mob.npc_unit_guid == guid then
      if found then return nil end
      foundId, found = id, mob
    end
  end
  if not found then foundId, found = unique_named_mob(mobs, UnitName("target")) end
  if not found then return nil end
  return { kind = "mob", id = tostring(foundId), name = found.name, npcUnitGuid = guid, isSupport = found.isSupport or found.is_support }
end

local function mob_unit(mob, mobs, expectedGuid)
  if not mob then return nil end
  local guid = mob.npc_unit_guid
  if not guid then
    -- Le nom identifie une fiche unique. Le GUID client vérifie que la cible reste la même pendant le lancement.
    local targetGuid = Core.MJ.npc_unit_guid(UnitGUID("target"))
    local _, found = unique_named_mob(mobs, UnitName("target"))
    if targetGuid and found == mob and (not expectedGuid or expectedGuid == targetGuid) then return "target" end
    return nil
  end
  if expectedGuid and expectedGuid ~= guid then return nil end
  for _, unit in ipairs({ "target", "focus", "mouseover" }) do
    if UnitGUID(unit) == guid then return unit end
  end
  for index = 1, 40 do
    local unit = "nameplate" .. index
    if UnitGUID(unit) == guid then return unit end
  end
end

function UI.CheckSpellRange(spell, target, casterMob, quiet, positions, relocated)
  local percent = UI.GetSpellRangePercent(spell.range)
  if not percent or not target then return true end
  local mobs = UI.GetSpellMobRoster() or {}
  local mob = target.kind == "mob" and mobs[tonumber(target.id)]
  if casterMob and mob == casterMob then return true end
  local source = (relocated or not casterMob) and "player" or mob_unit(casterMob, mobs)
  local unit = target.kind == "mob" and mob_unit(mob, mobs, target.npcUnitGuid)
    or target.kind == "player" and (UI.GetCombatState().active and UI.SpellGroupUnit(target.name) or UI.SpellPeacefulUnit(target.name))
  if target.kind == "player" and UnitGUID(unit or "") ~= target.id then unit = nil end
  if source and unit and UnitIsUnit(source, unit) then return true end
  local distance
  if source and unit then
    local first, second = UI.GetMovementWorldPosition(source), UI.GetMovementWorldPosition(unit)
    distance = Core.Movement.marker_distance(first, second)
    if not distance and positions then
      local measuredSource, measuredTarget = positions[UnitGUID(source)], positions[UnitGUID(unit)]
      distance = Core.Movement.marker_distance(measuredSource, measuredTarget)
        or Core.Movement.marker_distance(first, measuredTarget)
        or Core.Movement.marker_distance(measuredSource, second)
    end
    if not distance and (not first or not second) and source == "player" and type(UnitDistanceSquared) == "function" then
      local square, checked = UnitDistanceSquared(unit)
      if checked and type(square) == "number" and square >= 0 and square < math.huge then distance = math.sqrt(square) end
    end
  end
  local maximum
  if casterMob then
    local speed = (tonumber(casterMob.movement_speed) or 100) + Core.Modifiers.total(casterMob, "movement_speed", casterMob)
    maximum = Core.Movement.allowed_yards(speed * Core.Statuses.movement(casterMob, UI.GetCombatState()), UI.GetCombatMovementYards())
  else
    maximum = UI.GetLocalMaximumMovement()
  end
  if distance and distance <= maximum * percent / 100 then return true end
  if not quiet then
    I.l_print(distance and "spell_range_outside" or "spell_range_unknown", I.escape_chat_message(target.name),
      UI.GetSpellRangeLabel(spell.range))
  end
  return false, distance and "outside" or "unknown", source, unit
end

local function gps_position(lines)
  local position = { space = "epsilon" }
  for _, line in ipairs(lines or {}) do
    local plain = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    position.map = position.map or tonumber(plain:match("%f[%a]map:%s*(%d+)"))
    position.phase = position.phase or plain:match("%f[%a]phase:%s*(%d+)") or plain:match("%f[%a]phase id:%s*(%d+)")
    for _, axis in ipairs({ "x", "y", "z", "o" }) do
      position[axis] = position[axis] or tonumber(plain:match("%f[%a]" .. axis .. ":%s*([%+%-]?%d+%.?%d*)"))
    end
    position.o = position.o or tonumber(plain:match("%f[%a]orientation:%s*([%+%-]?%d+%.?%d*)"))
  end
  if position.map and position.x and position.y and position.z then return position end
end

local function confirmed_gps_position(unit, position, phase)
  if not position then return nil end
  if position.phase and phase and position.phase ~= tostring(phase) then return nil, "spell_measure_phase" end
  if not UnitIsUnit(unit, "player") and not Core.MJ.npc_unit_guid(UnitGUID(unit)) then
    if not (position.phase and phase) and not (UnitIsVisible and UnitIsVisible(unit) and UnitInPhase and UnitInPhase(unit) == true) then
      return nil, "spell_measure_phase"
    end
  end
  position.phase = phase and tostring(phase) or position.phase
  return position
end

local function sample_area_position(callback)
  local position = UI.GetMovementWorldPosition("player", "epsilon")
  if position then callback(position); return end
  local function fallback()
    callback(UI.GetMovementWorldPosition("player"))
  end
  -- Sans argument, .gps mesure la cible sélectionnée ou le joueur sans cible.
  if UnitGUID("target") and not UnitIsUnit("target", "player") then fallback(); return end
  if not UI.SendEpsilonCommand("gps", function(ok, lines)
    if ok and (not UnitGUID("target") or UnitIsUnit("target", "player")) then
      position = gps_position(lines)
    end
    if position then callback(position) else fallback() end
  end) then fallback() end
end

local function append_position(fields, position)
  fields[#fields + 1] = position.space
  fields[#fields + 1] = position.map
  fields[#fields + 1] = position.x
  fields[#fields + 1] = position.y
  fields[#fields + 1] = position.z
  fields[#fields + 1] = position.phase or ""
end

local function read_position(f, start)
  local space, phase = f[start], f[start + 5]
  local map, x, y, z = tonumber(f[start + 1]), tonumber(f[start + 2]), tonumber(f[start + 3]), tonumber(f[start + 4])
  local function finite(n) return n and n == n and math.abs(n) < math.huge end
  if (space ~= "epsilon" and space ~= "unit") or not D.amount(map)
      or not finite(x) or not finite(y) or not finite(z) or phase ~= "" and not phase:match("^%d+$") then return end
  return { space = space, map = map, x = x, y = y, z = z, phase = phase ~= "" and phase or nil }
end

local function handle_area_position(message, channel, sender)
  if channel ~= "WHISPER" or #message > 255 then return true end
  local unit = UI.SpellGroupUnit(sender)
  local f = unit and S.decode_fields(message)
  if not f or (f[2] ~= "1" and f[2] ~= "2") or not f[3] or #f[3] > 28 or not f[3]:match("^%d+%-%d+$") then return true end
  if f[1] == "SPELL_POSITION_QUERY" then
    local phase = { combatId = f[4], round = tonumber(f[5]), side = f[6] }
    if #f ~= 6 or not current_combat_mj(sender) or not UI.SpellPhaseMatches(phase)
        or lastPositionQuery and lastPositionQuery == f[3] then return true end
    lastPositionQuery = f[3]
    sample_area_position(function(position)
      if not UI.SpellPhaseMatches(phase) or not current_combat_mj(sender) then return end
      local reply = { "SPELL_POSITION_REPLY", f[2], f[3] }
      if position then
        append_position(reply, position)
        if f[2] == "2" and position.space == "epsilon" then
          local native = UI.GetMovementWorldPosition("player")
          if native then append_position(reply, native) end
        end
      end
      UI.SendSpellPacket(S.encode_fields(reply), sender)
    end)
  elseif f[1] == "SPELL_POSITION_REPLY" then
    local request = positionRequests[f[3]]
    if not request or request.guid ~= UnitGUID(unit) or not UI.SpellPhaseMatches(request.phase) then return true end
    if #f ~= 3 and #f ~= 9 and not (#f == 15 and f[2] == "2" and request.bothFrames) then return true end
    local first, second = #f >= 9 and read_position(f, 4), #f == 15 and read_position(f, 10)
    if #f == 15 and (not first or not second or first.space == second.space) or #f == 9 and not first then
      positionRequests[f[3]] = nil
      request.callback(nil, nil, "spell_measure_invalid")
      return true
    end
    positionRequests[f[3]] = nil
    request.callback(first or nil, second or nil, first and "spell_measure_received" or "spell_measure_empty")
  end
  return true
end

local function request_position(unit, phase, callback, bothFrames)
  local guid = UnitGUID(unit)
  if Core.MJ.npc_unit_guid(guid) then
    if unit ~= "target" then return false end
    return UI.SendEpsilonCommand("gps", function(ok, lines)
      callback(ok and UnitGUID(unit) == guid and gps_position(lines) or nil)
    end)
  end
  if UnitIsUnit(unit, "player") then sample_area_position(callback); return true end
  if not current_combat_mj(UnitName("player")) then return false end
  local name = full_name(unit)
  if not guid or not name then return false end
  positionSerial = positionSerial + 1
  local id = GetServerTime() .. "-" .. positionSerial
  positionRequests[id] = { guid = guid, callback = callback, phase = phase, bothFrames = bothFrames }
  local function send(version)
    local packet = S.encode_fields({ "SPELL_POSITION_QUERY", version, id, phase.combatId, phase.round, phase.side })
    return UI.SendSpellPacket(packet, name)
  end
  if not send(bothFrames and "2" or "1") then positionRequests[id] = nil; return false end
  if bothFrames and positionRequests[id] then
    C_Timer.After(1, function()
      if positionRequests[id] and UI.SpellPhaseMatches(phase) then send("1") end
    end)
  end
  C_Timer.After(6, function()
    if positionRequests[id] then positionRequests[id] = nil; callback(nil, nil, "spell_measure_no_reply") end
  end)
  return true
end

-- Le GPS d’un sort de mob part de la position du MJ après sa téléportation au PNJ.
-- La portée continue de dépendre du déplacement et des effets du mob.
function UI.CheckSpellRanges(spell, targets, casterMob, onMeasured, quiet)
  if not spell.range then return true end
  if rangePending then if not quiet then I.l_print("spell_follow_busy") end; return false end
  local combat = UI.GetCombatState()
  local phase = { combatId = tostring(combat.combatId or ""), round = combat.round, side = combat.side,
    peaceful = not combat.active, epoch = UI.GetPeacefulSpellEpoch() }
  local epsilonPhase = C_Epsilon and C_Epsilon.GetPhaseId and C_Epsilon.GetPhaseId()
  local positions, units = {}, {}
  local started = GetTime()
  local relocated, release
  local function measured(ok)
    rangePending = nil
    if release then release() end
    onMeasured(ok)
  end
  local function valid()
    if not UI.SpellPhaseMatches(phase) or epsilonPhase and C_Epsilon.GetPhaseId() ~= epsilonPhase then return false end
    for token, expected in pairs(units) do
      if UnitGUID(token) ~= expected then return false end
    end
    return true
  end
  local function report(target, reason)
    if quiet then return end
    if reason == "outside" or reason == "unknown" then
      I.l_print(reason == "outside" and "spell_range_outside" or "spell_range_unknown",
        I.escape_chat_message(target.name), UI.GetSpellRangeLabel(spell.range))
    else
      I.l_print(reason, I.escape_chat_message(casterMob and casterMob.name))
    end
  end
  local function check()
    for _, target in ipairs(targets) do
      local ok, reason, source, unit = UI.CheckSpellRange(spell, target, casterMob, true, positions, relocated)
      if not ok then
        if reason ~= "unknown" or not unit or not onMeasured then report(target, reason); return false end
        if casterMob and not relocated then
          units[unit] = UnitGUID(unit)
          rangePending = true
          local preparing, failure = UI.PrepareMobSpellGPS(casterMob, source, valid, function(arrived, cleanup)
            if not arrived then report(target, cleanup); measured(false); return end
            relocated, release, started = true, cleanup, GetTime()
            local result = check()
            if result ~= nil then measured(result) end
          end)
          if preparing then return nil end
          rangePending = nil
          report(target, failure or "unknown")
          return false
        end
        if not source then report(target, reason); return false end
        local missing
        for _, token in ipairs({ source, unit }) do
          local guid = UnitGUID(token)
          if not guid then report(target, reason); return false end
          units[token] = guid
          if not missing and not positions[guid] then missing = token end
        end
        if not missing then report(target, reason); return false end
        local guid = units[missing]
        rangePending = true
        local function received(position)
          if not valid() then report(target, "spell_target_changed"); measured(false); return end
          if GetTime() - started > 6 then report(target, "unknown"); measured(false); return end
          position = confirmed_gps_position(missing, position, epsilonPhase)
          if not position then report(target, "unknown"); measured(false); return end
          positions[guid] = position
          local result = check()
          if result ~= nil then measured(result) end
        end
        if not request_position(missing, phase, received) then
          rangePending = nil
          report(target, reason)
          return false
        end
        return nil
      end
    end
    return true
  end
  return check()
end

function UI.GetSpellTargetCandidates(mode, caster)
  local result = {}
  if A.is_personal(mode) then
    local unit = UI.GetCombatState().active and UI.SpellGroupUnit(caster) or UI.SpellPeacefulUnit(caster)
    local id = unit and UnitGUID(unit)
    if id then result[1] = { kind = "player", id = id, name = full_name(unit) or caster } end
    return result
  end
  local targetedAsterism = A.ASTERISM_TARGETS[mode]
  mode = targetedAsterism or A.ASTERISM_AREAS[mode] or mode
  local allies = mode == "ally" or mode == "random_ally" or mode == "random_any" or mode == "all_allies" or mode == "everyone"
  local enemies = mode == "enemy" or mode == "random_enemy" or mode == "random_any" or mode == "all_enemies" or mode == "everyone"
  local combat = UI.GetCombatState()
  if allies then
    local units = IsInRaid() and {} or { "player" }
    local prefix, count = IsInRaid() and "raid" or "party", IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
    for index = 1, count do units[#units + 1] = prefix .. index end
    local seen = {}
    for _, unit in ipairs(units) do
      local name, guid = full_name(unit), UnitGUID(unit)
      if name and guid and UnitIsConnected(unit) and not seen[guid]
          and (not targetedAsterism or not UI.SpellSamePlayer(name, caster))
          and (not combat.active or not UI.SpellSamePlayer(name, combat.startedBy) or UI.SpellSamePlayer(name, caster)) then
        seen[guid] = true
        result[#result + 1] = { kind = "player", id = guid, name = name }
      end
    end
  end
  if enemies then
    local mobs = UI.GetSpellMobRoster()
    if not mobs then return nil, "mj_sync_missing" end
    for id, mob in pairs(mobs or {}) do
      result[#result + 1] = { kind = "mob", id = tostring(mob.id or id), name = mob.name, npcUnitGuid = mob.npc_unit_guid }
    end
  end
  table.sort(result, function(a, b)
    if a.kind ~= b.kind then return a.kind < b.kind end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  return result
end

local function spell_player_unit(name)
  if UI.GetCombatState().active then return UI.SpellGroupUnit(name) end
  return UI.SpellPeacefulUnit(name)
end

local function target_key(target)
  return target.kind .. ":" .. target.id
end

function UI.GetConfiguredSpellCandidates(targeting, caster, casterMob)
  local filter = targeting.filter
  local area = A.is_area(targeting)
  local mj = area and UI.GetCombatState().startedBy
  local allies = filter == "allies" or filter == "allies_self" or filter == "everyone"
  local enemies = filter == "enemies" or filter == "everyone"
  local self = filter == "self" or filter == "allies_self" or filter == "everyone"
  local result, seen = {}, {}
  local function add(target, own, allied)
    if area and (own or target.kind == "player" and mj and UI.SpellSamePlayer(target.name, mj)
        or casterMob and target.npcUnitGuid and target.npcUnitGuid == casterMob.npc_unit_guid) then return end
    local unit = target.kind == "player" and spell_player_unit(target.name)
    if unit and not UnitIsUnit(unit, "player") and type(UnitInPhase) == "function" and UnitInPhase(unit) == false then return end
    local key = target.npcUnitGuid or target_key(target)
    if (own and self or not own and (allied and allies or not allied and enemies)) and not seen[key] then
      result[#result + 1], seen[key] = target, true
    end
  end
  if not casterMob and self then
    for _, target in ipairs(UI.GetSpellTargetCandidates("personal", caster)) do add(target, true, true) end
  end
  if casterMob and enemies or not casterMob and allies then
    for _, target in ipairs(UI.GetSpellTargetCandidates("all_allies", caster)) do
      add(target, not casterMob and UI.SpellSamePlayer(target.name, caster) or not casterMob and target.id == UnitGUID("player")
        and UI.SpellPeacefulUnit(caster) == "player", not casterMob)
    end
  end
  if casterMob and (allies or self) or not casterMob and enemies then
    local mobs = UI.GetSpellMobRoster()
    if not mobs then return nil, "mj_sync_missing" end
    for id, mob in pairs(mobs) do
      add({ kind = "mob", id = tostring(id), name = mob.name, npcUnitGuid = mob.npc_unit_guid }, mob == casterMob, casterMob ~= nil)
    end
  end
  table.sort(result, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return target_key(a) < target_key(b)
  end)
  return result
end

function UI.GetConfiguredSpellRangeTargets(spell)
  local targeting = spell.targeting
  if targeting.shape == "single" or targeting.shape == "multiple" then return spell.castTargets end
  if spell.castCenter then return { spell.castCenter } end
  return {}
end

function UI.ValidateConfiguredSpellTargets(spell, caster, casterMob)
  local targets = A.normalize_targets(spell.castTargets)
  local pool = UI.GetConfiguredSpellCandidates(spell.targeting, caster, casterMob)
  if not targets or not pool or #targets < 1 or #targets > A.target_limit(spell.targeting) then return false end
  local allowed = {}
  for _, target in ipairs(pool) do allowed[target_key(target)] = target end
  local function canonical(target)
    local entry = allowed[target_key(target)]
    if entry and (not target.npcUnitGuid or target.npcUnitGuid == entry.npcUnitGuid)
        and (target.name == entry.name or target.kind == "player" and UI.SpellSamePlayer(entry.name, target.name)) then return entry end
  end
  for index, target in ipairs(targets) do
    targets[index] = canonical(target)
    if not targets[index] then return false end
  end
  local targeting = spell.targeting
  local needsCenter = targeting.shape == "chain" or targeting.shape == "circle" and targeting.center == "target"
  if needsCenter then
    local center = spell.castCenter and canonical(spell.castCenter)
    if not center or targeting.shape == "chain" and target_key(center) ~= target_key(targets[1]) then return false end
    spell.castCenter = center
  elseif spell.castCenter then return false end
  spell.castTargets = targets
  return true
end

-- Relever les positions dans un seul repère. Une unité sans position exploitable
-- reste seulement disponible pour le ciblage manuel.
function UI.MeasureConfiguredSpellTargets(candidates, casterMob, callback, directional, center, release)
  local combat = UI.GetCombatState()
  local phase = { combatId = tostring(combat.combatId or ""), round = combat.round, side = combat.side,
    peaceful = not combat.active, epoch = UI.GetPeacefulSpellEpoch() }
  local mobs = UI.GetSpellMobRoster() or {}
  local units, coordinates, seen = {}, {}, {}
  local function register(unit)
    local guid = unit and UnitGUID(unit)
    if not guid then return end
    if not Core.MJ.npc_unit_guid(guid) and type(UnitInPhase) == "function"
        and not UnitIsUnit(unit, "player") and UnitInPhase(unit) == false then return end
    if not seen[guid] then
      seen[guid] = unit
      coordinates[guid] = UI.GetMovementWorldPosition(unit)
    end
    return guid
  end
  local npcUnit = casterMob and mob_unit(casterMob, mobs)
  local casterUnit = (not casterMob or release) and "player" or npcUnit
  local source = register(casterUnit)
  for _, target in ipairs(candidates) do
    local unit = target.kind == "player" and spell_player_unit(target.name)
      or target.kind == "mob" and mob_unit(mobs[tonumber(target.id)], mobs, target.npcUnitGuid)
    if target.kind ~= "player" or unit and UnitGUID(unit) == target.id then units[target_key(target)] = register(unit) end
  end
  local epsilonPhase = C_Epsilon and C_Epsilon.GetPhaseId and C_Epsilon.GetPhaseId()
  local facing = casterUnit == "player" and type(GetPlayerFacing) == "function" and GetPlayerFacing() or nil
  -- Après téléportation, le MJ donne le point de départ. Le PNJ ciblé peut fournir son orientation réelle.
  local facingSource = directional and release and npcUnit == "target" and register(npcUnit)
  local origin = center and units[target_key(center)] or not center and source
  local replies = {}
  local needsPositions = not coordinates[origin]
  for _, guid in pairs(units) do
    if not coordinates[guid] then needsPositions = true; break end
  end
  local function phase_unchanged()
    return UI.SpellPhaseMatches(phase) and (not epsilonPhase or C_Epsilon.GetPhaseId() == epsilonPhase)
  end
  local function valid()
    if not phase_unchanged() then return false end
    for guid, unit in pairs(seen) do if UnitGUID(unit) ~= guid then return false end end
    return true
  end
  local function finish(gps)
    if release then release() end
    if not valid() then I.l_print("spell_target_changed"); return end
    local positions, fallback, distances = {}, {}, {}
    for key, guid in pairs(units) do
      positions[key], fallback[key] = coordinates[guid], gps[guid]
      if not center and casterUnit == "player" and type(UnitDistanceSquared) == "function"
          and key:sub(1, 7) == "player:" then
        local square, checked = UnitDistanceSquared(seen[guid])
        if checked and type(square) == "number" and square >= 0 and square < math.huge then
          distances[key] = math.sqrt(square) * 0.9144
        end
      end
    end
    local orientation = gps[facingSource] and gps[facingSource].o or facing or (gps[source] and gps[source].o)
    local reports = {}
    for key, guid in pairs(units) do reports[key] = replies[guid] end
    callback(positions, coordinates[source], orientation, {
      positions = fallback, origin = gps[source] or gps[facingSource], facing = orientation,
      distances = distances, replies = reports,
    })
  end
  if not needsPositions and (not directional or facing and not facingSource) then finish({}); return end
  if casterMob and not release then
    local preparing, reason = UI.PrepareMobSpellGPS(casterMob, casterUnit, phase_unchanged, function(arrived, cleanup)
      if arrived then
        UI.MeasureConfiguredSpellTargets(candidates, casterMob, callback, directional, center, cleanup)
      else
        I.l_print(cleanup, I.escape_chat_message(casterMob.name))
        finish({})
      end
    end)
    if not preparing then
      if reason then I.l_print(reason, I.escape_chat_message(casterMob.name)) end
      finish({})
    end
    return
  end

  -- Le MJ demande aux clients de relever leur propre position pour les zones de mobs.
  local gps, pending, done = {}, {}, false
  for guid, unit in pairs(seen) do
    if (unit == "target" or not Core.MJ.npc_unit_guid(guid))
        and (needsPositions or guid == facingSource or directional and not facing and guid == source) then
      pending[#pending + 1] = guid
    end
  end
  local remaining = #pending
  local function complete()
    if done then return end
    done = true
    finish(gps)
  end
  if remaining == 0 then complete(); return end
  C_Timer.After(6, complete)
  local function store_position(guid, unit, position)
    local confirmed, reason = confirmed_gps_position(unit, position, epsilonPhase)
    if not confirmed then return reason end
    if confirmed.space == "unit" then
      coordinates[guid] = coordinates[guid] or confirmed
    else gps[guid] = confirmed end
  end
  local function receive(guid, unit, position, otherPosition, status)
    if done then return end
    local firstError = store_position(guid, unit, position)
    local secondError = store_position(guid, unit, otherPosition)
    replies[guid] = firstError or secondError or status
    remaining = remaining - 1
    if remaining == 0 then complete() end
  end
  for _, guid in ipairs(pending) do
    local unit = seen[guid]
    local function onPosition(position, otherPosition, status)
      receive(guid, unit, position, otherPosition, status)
    end
    if request_position(unit, phase, onPosition, true) then
      replies[guid] = replies[guid] or "spell_measure_no_reply"
    else onPosition() end
  end
end

function UI.ValidateSpellTargets(spell, caster)
  if spell.targeting then return UI.ValidateConfiguredSpellTargets(spell, caster) end
  local targets = A.normalize_targets(spell.castTargets or {})
  if not targets or not A.valid_mode(spell.targetMode) or spell.targetMode == "asterism_use" then return false end
  if spell.targetMode == "none" then
    if #targets > 0 then return false end
    for _, outcome in ipairs(S.OUTCOMES) do
      local hit = #spell.damageTags > 0 and D.spell_hit(spell, outcome)
      if A.has_target(spell.actions[outcome]) or D.has_target_hit(hit) then return false end
    end
    return true
  end
  local pool = UI.GetSpellTargetCandidates(spell.targetMode, caster)
  if not pool or #targets == 0 then return false end
  if A.is_personal(spell.targetMode) and spell.damageType ~= "support" then return false end
  local single = A.is_personal(spell.targetMode) or A.ASTERISM_TARGETS[spell.targetMode] or spell.targetMode == "ally" or spell.targetMode == "enemy" or spell.targetMode:find("^random_")
  if spell.targetMode == "asterism_balance" then
    if #targets > 2 or #targets == 2 and targets[1].kind == targets[2].kind then return false end
  elseif not A.ASTERISM_AREAS[spell.targetMode] and #targets ~= (single and 1 or #pool) then return false end
  local allowed = {}
  for _, target in ipairs(pool) do allowed[target.kind .. ":" .. target.id] = target.name end
  for _, target in ipairs(targets) do
    local name = allowed[target.kind .. ":" .. target.id]
    if not name or name ~= target.name and (target.kind ~= "player" or not UI.SpellSamePlayer(name, target.name)) then return false end
    target.name = name
  end
  spell.castTargets = targets
  return true
end

local function notice(text, job)
  if job and job.combatReport then UI.AddCombatReport(job.combatReport, text); return end
  local escaped = I.escape_chat_message(text)
  I.l_print("mj_resolution_text", escaped)
  I.record_action_history({ kind = "spell_effect", resultText = escaped })
end

local function complete_job_report(job)
  if job and job.reportHeld then job.reportHeld = nil; UI.CompleteCombatReport(job.combatReport) end
end

function UI.DotTypeLabel(kind)
  return L("spell_dot_" .. kind)
end

local function with_control_points(text, points)
  return points and L("status_control_summary", text, points) or text
end

function UI.SpellActionText(action)
  local parts, labels = {}, {}
  for _, option in ipairs(UI.Buffs.GetSpellStatOptions()) do labels[option.key] = option.label end
  for _, modifier in ipairs(action.modifiers or {}) do
    parts[#parts + 1] = L("spell_modifier_summary", labels[modifier.stat], modifier.value)
  end
  if action.damage and action.damage.target > 0 then
    parts[#parts + 1] = action.damage.components and D.components_text(action.damage.components) or L("damage_amount_summary", action.damage.target)
  end
  if action.damage and (action.damage.durability or 0) > 0 then parts[#parts + 1] = L("damage_durability_summary", action.damage.durability) end
  if action.damage and (action.damage.barrier or 0) > 0 then parts[#parts + 1] = L("damage_barrier_summary", action.damage.barrier) end
  if action.rdb then parts[#parts + 1] = L("spell_rdb_summary", action.rdb.amount) end
  if action.dot then
    parts[#parts + 1] = with_control_points(L("spell_dot_summary", UI.DotTypeLabel(action.dot.type),
      action.dot.minAmount, action.dot.maxAmount, action.dot.turns), action.dotStacks)
  end
  if action.dot and action.dot.durabilityOnly then parts[#parts + 1] = L("spell_dot_durability_only") end
  if action.hot then parts[#parts + 1] = L("spell_hot_summary", action.hot.minAmount, action.hot.maxAmount, action.hot.turns) end
  if action.silence then
    parts[#parts + 1] = with_control_points(L("control_silence_" .. (action.silenceType or "magic") .. "_summary", action.silence), action.silenceStacks)
  end
  for _, status in ipairs(action.statuses or {}) do
    local definition = Core.Statuses.DEFS[status.id]
    parts[#parts + 1] = with_control_points(definition.name, Core.Statuses.control_points(status))
  end
  for _, status in ipairs(action.selfStatuses or {}) do
    local name = Core.Statuses.DEFS[status.id].name
    parts[#parts + 1] = L("status_self_summary", with_control_points(name, Core.Statuses.control_points(status)))
  end
  if action.dispelSchool then parts[#parts + 1] = L("status_dispel_" .. action.dispelSchool) end
  if action.tactic then parts[#parts + 1] = L("tactic_" .. action.tactic) end
  if action.heal then parts[#parts + 1] = L("spell_heal_summary", action.heal) end
  if action.dispel then
    parts[#parts + 1] = L("spell_dispel_summary", L("spell_dispel_" .. action.dispel),
      action.dispelCount == 0 and L("spell_dispel_all_count") or tostring(action.dispelCount))
  end
  return table.concat(parts, " · ")
end

local Effects = Core.CombatEffects
local function refresh()
  if UI.activeModule == "MJ" and UI.RefreshMJPanel then UI.RefreshMJPanel() end
  if UI.RefreshShell then UI.RefreshShell() end
end

function UI.RefreshSpellModifiers()
  if UI.SyncVitality then UI.SyncVitality() end
  if UI.RefreshResourceUI then UI.RefreshResourceUI() end
  if UI.RefreshCharacterVitality then UI.RefreshCharacterVitality() end
  if UI.RefreshLocalBarrier then UI.RefreshLocalBarrier() end
  if UI.RefreshMovementBudget then UI.RefreshMovementBudget() end
  if UI.activeModule == "Buffs" and UI.Buffs.RefreshList then UI.Buffs.RefreshList() end
  if UI.activeModule == "Rands" and UI.REFRESH then UI.REFRESH() end
  refresh()
end

function UI.SpellDurationText(action, peaceful)
  if peaceful then return action.turns and L("spell_duration_seconds", action.turns * A.PEACEFUL_TURN_SECONDS) or L("spell_duration_next_combat") end
  return action.turns and L("spell_duration_count", action.turns) or L("spell_duration_combat")
end

local function same_combat(offer)
  if offer.peaceful then return UI.SpellPeacefulPhase(offer) end
  local combat = UI.GetCombatState()
  return combat.active and tostring(combat.combatId or "") == offer.combatId
end

local function job_valid(job)
  return job and R.jobs[job.id] == job and UI.SpellPhaseMatches(job)
    and (not job.peaceful or GetTime() - job.time < 120)
    and UI.pendingMJRequests[job.id] and UI.pendingMJRequests[job.id].spellSave == job
end

local function same_target(job, sender)
  local unit = job.peaceful and UI.SpellPeacefulUnit(sender) or UI.SpellGroupUnit(sender)
  return job.target.kind == "player" and unit and UnitGUID(unit) == job.target.id
end

local function in_profile(record)
  return record.profileList == S.get_list(I.getState())
end

local function profile_exists(profileList)
  for _, list in ipairs(I.getState().profile_spells) do if list == profileList then return true end end
  return false
end

-- Application des effets à la cible
local function apply_modifiers(target, offer)
  local combat = UI.GetCombatState()
  if Core.Statuses and Core.SpellActions.has_harmful_target(offer.action) and Core.Statuses.immune(target, offer.sourceNature or "magic", combat) then return false end
  local applied, modifiers = Effects.apply(target, offer, combat, I.getState(), function(count, threshold)
    notice(L("control_stack_progress", offer.spellName, count, threshold), offer)
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  end)
  if applied then
    UI.RefreshSpellModifiers()
    return modifiers
  end
end

local function apply_barrier(target, offer)
  if Effects.apply_barrier(target, offer, UI.GetCombatState(), I.getState()) then
    if target == S.get_list(I.getState()) and UI.SyncPlayerBarrierVisual then UI.SyncPlayerBarrierVisual(true) end
    UI.RefreshSpellModifiers()
    return true
  end
end

local function barrier_text(offer, name)
  local amount = offer.action.rdb.amount
  return L("spell_rdb_applied", offer.spellName, name, amount, amount, UI.SpellDurationText(offer.action, offer.peaceful))
end

local function periodic_text(offer, name, kind)
  local effect = offer.action[kind]
  local summary = kind == "dot" and L("spell_dot_summary", UI.DotTypeLabel(effect.type), effect.minAmount, effect.maxAmount, effect.turns)
    or L("spell_hot_summary", effect.minAmount, effect.maxAmount, effect.turns)
  if kind == "dot" and effect.durabilityOnly then summary = summary .. " - " .. L("spell_dot_durability_only") end
  return L("spell_periodic_applied", offer.spellName, name, summary)
end

local function apply_periodic(target, offer, kind)
  if kind == "dot" and UI.ApplyStatusDot then
    local mapped = UI.ApplyStatusDot(target, offer)
    if mapped ~= nil then return mapped end
  end
  if kind == "dot" and offer.action.dot and Core.Statuses and Core.Statuses.immune(target, offer.sourceNature or (D.family(offer.action.dot.type) == "physique" and "physical" or "magic"), UI.GetCombatState()) then return false end
  if kind == "dot" and offer.action.dot and not UI.ApplyControlStacks(target, offer, "dot:" .. offer.action.dot.type,
      { offer.action.dot.type }, nil, offer.action.dotStacks) then return false end
  if Effects.apply_periodic(target, offer, UI.GetCombatState(), I.getState(), kind) then
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
    return true
  end
end

local function apply_silence(target, offer)
  if not offer.action.silence or Core.Statuses and Core.Statuses.immune(target, offer.sourceNature or "magic", UI.GetCombatState()) then return false end
  local applied = false
  local kinds = offer.action.silenceType == "both" and { "physical", "magic" } or { offer.action.silenceType or "magic" }
  for _, kind in ipairs(kinds) do
    local tags = {}
    for _, tag in ipairs(offer.action.controlTags or {}) do
      if D.family(tag) == (kind == "magic" and "magique" or "physique") then tags[#tags + 1] = tag end
    end
    if #tags == 0 then tags[1] = kind == "magic" and "magique" or "physique" end
    if UI.ApplyControlStacks(target, offer, "silence:" .. kind .. ":" .. D.encode_tags(tags), tags, nil, offer.action.silenceStacks) then
      local single = {}
      for key, value in pairs(offer) do single[key] = value end
      single.action = A.normalize(offer.action)
      single.action.silenceType = kind
      if Effects.apply_silence(target, single, UI.GetCombatState(), I.getState()) then applied = true end
    end
  end
  if applied then
    UI.CancelSilencedIncantations(target)
    UI.RefreshSpellModifiers()
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  end
  return applied
end

local function heal_mob(mob, job)
  if not job.action.heal then return end
  local healed, health, maximum = UI.ApplyMobHealing(mob, job.action.heal)
  notice(L("mj_mob_healed", job.spellName, mob.name, healed, health, maximum), job)
end

local function announce_manual(job, mob)
  local text = UI.SpellActionText({ heal = not mob and job.action.heal or nil, dispel = job.action.dispel, dispelCount = job.action.dispelCount })
  if job.effect ~= "" then text = text ~= "" and job.effect .. " — " .. text or job.effect end
  if text ~= "" then notice(L("spell_actions_apply", job.spellName, job.target.name, text), job) end
end

local function announce_modifiers(job, modifiers)
  if not modifiers then
    local harmful, beneficial
    for _, mod in ipairs(job.action.modifiers) do
      if Core.Modifiers.harmful(mod) then harmful = true else beneficial = true end
    end
    if harmful and (beneficial or #job.action.modifiers > 1) then
      notice(L("spell_modifiers_acknowledged", job.spellName, job.target.name), job)
      return
    end
  end
  notice(L("spell_modifiers_applied", job.spellName, job.target.name, UI.SpellActionText({ modifiers = modifiers or job.action.modifiers }), UI.SpellDurationText(job.action, job.peaceful)), job)
end

local function send_decision(done, attempt)
  if done.ack or done.awaitingDamage or R.completed[done.job.id] ~= done or not same_combat(done.job) then return end
  if attempt > 3 then
    local job = done.job
    if done.apply and (job.peaceful or #job.action.modifiers > 0 or job.action.rdb or job.action.dot or job.action.hot or job.action.silence or job.action.tactic or job.action.statuses or job.action.dispel) and R.completed[job.id] == done then
      I.l_print("spell_effect_unconfirmed", I.escape_chat_message(job.target.name))
      UI.pendingMJRequests[job.id] = { id = job.id, kind = "spell_delivery", time = GetTime(), spellSave = job }
      refresh()
    end
    complete_job_report(done.job)
    return
  end
  UI.SendSpellPacket(S.encode_fields({ "SPELL_SAVE_DONE", "2", done.job.id, done.apply and "1" or "0" }), done.job.target.name)
  C_Timer.After(1.5, function() send_decision(done, attempt + 1) end)
end

-- Réponses et résolution des demandes de soutien
function UI.RetrySpellDecision(id)
  local done = R.completed[id]
  if done and not done.ack then send_decision(done, 1) end
end

local function finish(job, apply)
  if not job_valid(job) then return end
  local mob = job.target.kind == "mob" and I.getState().mj_mobs[tonumber(job.target.id)]
  if job.target.kind == "mob" and (not mob or mob ~= job.mob) then
    UI.CancelSpellSave(job.id); I.l_print("spell_target_changed"); return
  end
  if apply and job.physicalSuccess and not job.escapeDecided then
    job.escapeDecided = true
    if UI.OfferEscapeConversion(job.target, job.requestSource, function(converted)
      if job_valid(job) then finish(job, not converted) end
    end) then return end
  end
  if apply and job.canInterrupt and job.action.damage and job.action.damage.target > 0 and not job.interruptDecided then
    job.interruptDecided = true
    if UI.OfferInterruptConversion(job.target, job.requestSource, job.action.damage.target, job.spellName, function(converted)
      if not job_valid(job) then return end
      if converted then job.action = A.normalize(job.action); job.action.damage = nil end
      finish(job, true)
    end) then return end
  end
  if not job.preliminary and not job.selfCast and UI.NotifyStatusAttack and (job.requestSource.spell.damageType ~= "support" or A.has_harmful_target(job.action)) then UI.NotifyStatusAttack(job.target, job.id, apply and job.canInterrupt) end
  R.jobs[job.id], UI.pendingMJRequests[job.id] = nil, nil
  local damage, damageResult = apply and job.action.damage, nil
  if apply then
    if mob then
      local modifiers = apply_modifiers(mob, job)
      if modifiers then announce_modifiers(job, modifiers) end
      if damage then
        damage.statusNature = job.sourceNature
        damageResult = UI.ApplyMobDamage(mob, job.spellName, damage.target, job.damageTags, damage, job.criticalDamage, job.combatReport)
      end
      if apply_barrier(mob, job) then notice(barrier_text(job, job.target.name), job) end
      heal_mob(mob, job)
      if UI.ApplyStatusEffects then
        if UI.ApplyStatusEffects(mob, job) and job.compendiumState then
          notice(L("compendium_applied", Core.Statuses.DEFS[job.compendiumState].name, job.target.name), job)
        end
        UI.ApplyStatusDispel(mob, job)
      end
      if UI.ApplyTacticEffect(mob, job) then notice(L("tactic_applied", job.spellName, mob.name), job) end
      if apply_periodic(mob, job, "dot") then notice(periodic_text(job, mob.name, "dot"), job) end
      if apply_periodic(mob, job, "hot") then notice(periodic_text(job, mob.name, "hot"), job) end
      if apply_silence(mob, job) then notice(L("control_silence_applied", job.spellName, mob.name, L("control_silence_" .. job.action.silenceType)), job) end
    end
    announce_manual(job, mob)
  end
  if job.resourceOffense then
    UI.SendResourceAttackResult(job.resourceSource, job.resourceOffense.hit, job.resourceOffense.critical, damageResult)
  end
  if job.target.kind == "player" then
    local done = { job = job, apply = apply, at = GetTime() }
    R.completed[job.id] = done
    local waiting
    if damage then
      local afterDamage
      if job.action.rdb or job.action.dot or job.action.hot or job.action.silence or job.action.tactic or job.action.statuses or job.action.dispel then
        done.awaitingDamage = true
        afterDamage = function()
          done.awaitingDamage = nil
          send_decision(done, 1)
        end
      end
      local sent = UI.SendPlayerDamage(job.id, job.target.name, job.spellName, damage.target, job.damageTags, damage, job.criticalDamage, afterDamage, job.combatReport)
      waiting = afterDamage and sent
    end
    if not waiting then done.awaitingDamage = nil; send_decision(done, 1) end
  end
  if job.target.kind ~= "player" or not job.parts then complete_job_report(job) end
  refresh()
end

local function complete_roll(job, roll, bonus)
  if not job_valid(job) then return end
  local total = roll + bonus
  if UI.AdjustStatusTotal then
    local book = job.mob or UI.GetStatusTarget(job.target.id)
    if book then total = UI.AdjustStatusTotal(book, total, { name = job.claim and job.claim.kind or job.defense.stat, kind = job.claim and job.claim.kind or job.defense.stat, targetKey = job.sourceId }) end
  end
  if job.preliminary then
    local request = job.requestSource
    local defending = job.mob
    local crit = defending and Effects.mob_crit(defending, "crit_def_success", defending.crit_def_success)
      or job.claim and job.claim.crit
    local failure = defending and defending.crit_def_failure_visual or job.claim and job.claim.failure
    local hit, critical, defenseCritical
    if request.fixedAttackDefense then
      hit, critical, defenseCritical = total < job.defense.threshold, 0, 0
    else
      local _
      hit, _, critical, defenseCritical = Core.Resolution.compute(
        request.attackTotal, total, request.attackerCritOff, crit, request.attackerCritOffFailure, failure)
      if request.doubleAction == "no_crit" then critical = 0 end
    end
    local child = {}
    for key, value in pairs(request) do child[key] = value end
    child.preliminary, child.actionsResolved = nil, nil
    child.configuredTarget = job.target
    child.secondaryTarget = job.target ~= request.spell.castTargets[1]
    finish(job, false)
    if not child.secondaryTarget and not child.mobCaster and UI.SendDoubleActionResult then UI.SendDoubleActionResult(child, critical > 0) end
    UI.NotifySpellOutcome(child, S.classify(hit, critical, defenseCritical, S.has_rcc(child.spell)), critical)
    return
  end
  local resisted = total >= job.defense.threshold
  if job.requestSource and job.requestSource.rageAttack then
    local attack = job.requestSource.rageAttack
    local source = UI.GetStatusTarget(attack.sourceKey)
    local crit = attack.crit
    if source and UI.ActorStatusFlags(source).disarmed then crit = nil end
    local _, _, count = Core.Resolution.compute(attack.attack, total, crit, nil, 0, 0)
    local outcome = S.classify(not resisted, count, 0, S.has_rcc(attack.spell))
    job.action = A.normalize(job.action)
    job.action.damage = D.resolve_spell_hit(attack.spell, outcome, count)
    if job.action.damage then job.action.damage.self = 0 end
    job.criticalDamage = job.action.damage and job.action.damage.targetCritical
  end
  notice(L("spell_save_result", job.target.name, L("spell_save_" .. job.defense.stat), roll, bonus, total,
    job.defense.threshold, L(resisted and "spell_save_resisted" or "spell_save_failed")), job)
  finish(job, not resisted)
end

function UI.CaptureSpellSaveRoll(roll)
  if not roll or roll.spellSaveId or roll.spellRequestId then return nil end
  local pending = UI.pendingRand
  local own = pending and pending.spellSaveId and R.jobs[pending.spellSaveId]
  if own and own.target.kind == "mob" and job_valid(own) and UI.SpellSamePlayer(roll.roller, UnitName("player"))
      and pending.min == roll.min and pending.max == roll.max and roll.time >= pending.time then
    roll.spellSaveId = own.id
    complete_roll(own, roll.roll, pending.saveBonus)
    return own.id
  end
  for _, job in pairs(R.jobs) do
    local claim = job.claim
    if claim and job_valid(job) and same_target(job, roll.roller)
        and roll.time >= job.time and roll.roll == claim.roll and roll.min == claim.low and roll.max == claim.high then
      roll.spellSaveId = job.id
      complete_roll(job, claim.roll, claim.bonus)
      return job.id
    end
  end
end

-- Toutes les cibles et les tentatives de renvoi partagent la file. Le choix attend la réception de l’offre complète.
local queue, sending = {}, false
local function pump()
  local transfer = table.remove(queue, 1)
  if not transfer then sending = false; return end
  local job, i = transfer.job, transfer.index
  if job_valid(job) and not job.ack then
    UI.SendSpellPacket(table.concat({ "SPELL_OFFER", job.peaceful and "2" or "1", job.id, i, #job.parts, job.parts[i] }, "|"), job.target.name)
    if i < #job.parts then
      transfer.index = i + 1
      queue[#queue + 1] = transfer
    else
      job.sending = nil
      C_Timer.After(2, function() UI.RequestSpellSave(job, transfer.attempt + 1) end)
    end
  else job.sending = nil end
  C_Timer.After(0.08, pump)
end

function UI.RequestSpellSave(job, attempt)
  if not job_valid(job) or job.ack or job.sending then return end
  attempt = attempt or 1
  if attempt > 3 then I.l_print("spell_save_no_ack", I.escape_chat_message(job.target.name)); complete_job_report(job); return end
  if not job.parts then
    local fields = { job.combatId, job.round, job.side, job.target.id, job.sender, job.sourceId, job.spellId,
      job.spellName, job.effect, job.defense and job.defense.stat or "", job.defense and job.defense.threshold or "",
      job.fixed and "1" or "0", A.serialize(job.action) }
    if job.castProfileId then fields[#fields + 1] = job.castProfileId end
    if UI.IsAddonCompatible(job.target.name) and job.sourceNature then
      fields[14], fields[15], fields[16] = fields[14] or "", job.sourceNature, job.casterPhysicalRank or 1
    end
    if job.preliminary or job.autoHeal then fields[17] = job.preliminary and "defense" or "heal" end
    job.parts = S.split_payload(S.encode_fields(fields), 170)
  end
  if not job.parts or #job.parts > 120 then I.l_print("spell_send_failed"); return end
  job.sending = true
  queue[#queue + 1] = { job = job, index = 1, attempt = attempt }
  if not sending then sending = true; pump() end
end

function UI.ResolveSpellActions(request, outcome, damage, effect, critCount, conversionBudget)
  if request.actionsResolved then return end
  request.actionsResolved = true
  local spell, combat = request.spell, UI.GetCombatState()
  local peaceful = request.peaceful
  if peaceful then
    if not UI.SpellPeacefulPhase(request) or not UI.IsPeacefulSpell(spell) then return end
  elseif not combat.active or request.spellPhase and request.spellPhase.combatId ~= tostring(combat.combatId) then return end
  local successful = outcome ~= "failure" and outcome ~= "critical_failure"
  local conversion, conversionKind, cost = S.compendium_conversion(spell)
  local action = A.normalize(not request.preliminary and spell.actions[outcome] or nil)
  if request.fixedAttackDefense then action.defense = nil end
  local asterismDraw = not spell.targeting and spell.damageType == "support" and spell.targetMode == "asterism_draw"
  if asterismDraw and outcome == "critical_failure" then
    action.dispel, action.dispelCount, action.dispelSchool = "buff", 0, "magic"
  end
  local asterismBarrier = asterismDraw and outcome == "double_critical_success"
  if asterismBarrier then action.rdb = { amount = 1, recipient = "self" } end
  if conversion then
    conversionBudget = conversionBudget or damage and damage.target or 0
    damage = nil
    if not successful or cost and conversionBudget < cost then return end
    if conversion.state then action.statuses = { { id = conversion.state, nature = "physical" } } end
  elseif not successful then
    action.dot, action.silence, action.tactic, action.statuses = nil, nil, nil, nil
  end
  -- Résoudre le cumul avant les protections et conserver le même apport sur chaque client.
  if action.statuses then
    local E = Core.Statuses
    for index = #action.statuses, 1, -1 do
      local status = action.statuses[index]
      if E.DEFS[status.id].controlValue and not E.control_points(status) then
        if conversion or damage and damage.target >= 2 then status.controlStacks = 1
        else table.remove(action.statuses, index) end
      end
    end
    if #action.statuses == 0 then action.statuses = nil end
  end
  if action.dot or action.silence or action.tactic or action.statuses then
    action.controlStacks, action.controlTags = conversion and 1 or Core.Control.stacks(damage, critCount), Core.Control.spell_tags(spell)
    if action.silence and #spell.damageTags == 0 then action.controlTags = { action.silenceType == "physical" and "physique" or "magique" } end
  end
  local support = spell.damageType == "support"
  local mobCaster = request.mobCaster
  if mobCaster and I.getState().mj_mobs[request.casterMobId] ~= mobCaster then return end
  if action.tactic then
    action.casterPhysicalRank = mobCaster and D.control_threshold(mobCaster.damage_defenses, { "physique" }) or spell.casterPhysicalRank or 1
  end
  local caster = not mobCaster and (peaceful and UI.SpellPeacefulUnit(request.sender) or UI.SpellGroupUnit(request.sender))
  local sourceId = mobCaster and ("mob:" .. request.casterMobId) or caster and UnitGUID(caster) or request.sender
  local casterName = mobCaster and mobCaster.name or request.sender

  local function start_action(target, targetAction, defense, text, castProfileId, selfCast)
    if target.kind == "player" and not UI.IsAddonCompatible(target.name) then
      I.l_print("addon_update_required"); return
    end
    if spell.targeting and target.kind == "player" and not UI.SupportsConfiguredSpellTargets(target.name) then
      I.l_print("spell_targeting_update"); return
    end
    R.serial = R.serial + 1
    local stamp = GetServerTime()
    local id = "ss" .. tostring(stamp) .. "-" .. R.serial
    if peaceful then id = id .. "-" .. sourceId:gsub("%W", "") end
    local job = { id = id, sequence = R.serial, target = target, peaceful = peaceful, stamp = stamp, epoch = request.epoch,
      action = targetAction, damageTags = spell.damageTags, criticalDamage = damage and damage.targetCritical,
      spellId = spell.id, spellName = spell.name, sender = casterName, sourceId = sourceId,
      sourceNature = UI.StatusSpellNature and UI.StatusSpellNature(spell),
      casterPhysicalRank = mobCaster and D.control_threshold(mobCaster.damage_defenses, { "physique" }) or spell.casterPhysicalRank or 1,
      effect = text, time = GetTime(), combatId = peaceful and "" or tostring(combat.combatId or ""),
      round = peaceful and stamp or combat.round, side = peaceful and "ally" or combat.side,
      defense = defense, optional = support, fixed = targetAction.defense ~= nil or request.preliminary and request.fixedAttackDefense ~= nil,
      castProfileId = castProfileId,
      preliminary = request.preliminary, autoHeal = spell.targeting and not peaceful and targetAction.heal ~= nil,
      mob = target.kind == "mob" and I.getState().mj_mobs[tonumber(target.id)] or nil, requestSource = request,
      canInterrupt = successful,
      physicalSuccess = not selfCast and not conversion and not support and targetAction.tactic ~= "stand" and Core.Control.is_school(spell, "physical") and successful,
      selfCast = selfCast,
      compendiumState = conversion and conversion.state,
      combatReport = request.combatReport }
    if conversion and not A.has_target(targetAction) then
      if UI.NotifyStatusAttack then UI.NotifyStatusAttack(target, job.id, true) end
      if conversionKind == "interrupt" then
        if job.combatReport then UI.HoldCombatReport(job.combatReport); job.reportHeld = true end
        local offered, required = UI.OfferInterruptConversion(target, request, conversionBudget, spell.name, function(interrupted)
          if not interrupted then
            notice(L(interrupted == nil and "compendium_interrupt_unconfirmed" or "compendium_interrupt_unavailable", target.name), job)
          end
          complete_job_report(job)
        end, true)
        if not offered then
          notice(required and L("compendium_insufficient", conversionBudget, required)
            or L("compendium_interrupt_unavailable", target.name), job)
          complete_job_report(job)
        end
      else
        announce_manual(job, job.mob)
      end
      return
    end
    if job.combatReport then UI.HoldCombatReport(job.combatReport); job.reportHeld = true end
    if not mobCaster and not peaceful then job.resourceSource = { id = request.id or request.requestId, sender = request.sender } end
    if target.kind == "mob" and request.resourceOffense and targetAction.damage then
      request.resourceAwaiting, job.resourceOffense = true, request.resourceOffense
    end
    R.jobs[job.id] = job
    UI.pendingMJRequests[job.id] = { id = job.id, kind = "spell_save", time = job.time, sender = request.sender, randName = spell.name, spellSave = job }
    if defense then
      notice(L(support and "spell_resist_requested" or "spell_save_requested", spell.name, target.name, L("spell_save_" .. defense.stat), defense.threshold), job)
    end
    if target.kind == "player" and (peaceful and (A.has_target(targetAction) or targetAction.rdb) or defense or targetAction.rdb or targetAction.dot or targetAction.hot or targetAction.silence or targetAction.tactic or targetAction.statuses or targetAction.dispel or job.autoHeal or (mobCaster or selfCast or spell.targeting) and A.has_target(targetAction)) then UI.RequestSpellSave(job)
    elseif not defense then finish(job, true) end
  end

  if damage and damage.self > 0 and not request.secondaryTarget then
    local selfHit = { pierceArmor = damage.pierceArmor, pierceBarrier = damage.pierceBarrier,
      statusNature = UI.StatusSpellNature and UI.StatusSpellNature(spell) }
    if mobCaster then UI.ApplyMobDamage(mobCaster, spell.name, damage.self, spell.damageTags, selfHit, damage.selfCritical, request.combatReport)
    else UI.SendPlayerDamage(request.id, request.sender, spell.name, damage.self, spell.damageTags, selfHit, damage.selfCritical, nil, request.combatReport) end
  end
  action.damage = D.has_target_hit(damage) and D.normalize_hit(damage) or nil
  if action.damage then action.damage.self = 0 end
  local selfBarrier = action.rdb and action.rdb.recipient == "self" and action.rdb
  if not request.secondaryTarget and (selfBarrier or action.selfStatuses) then
    local selfAction = { modifiers = {}, rdb = selfBarrier, turns = asterismBarrier and 1 or action.turns, statuses = action.selfStatuses }
    if selfBarrier then action.rdb = nil end
    action.selfStatuses = nil
    if selfAction.statuses then
      selfAction.controlStacks, selfAction.controlTags = 1, Core.Control.spell_tags(spell)
      for _, status in ipairs(selfAction.statuses) do
        if status.id == "prone" then status.controlStacks = Core.Statuses.control_points(status) or 1 end
      end
    end
    if mobCaster then
      start_action({ kind = "mob", id = tostring(request.casterMobId), name = mobCaster.name },
        selfAction, nil, "", nil, true)
    elseif caster then
      start_action({ kind = "player", id = sourceId, name = request.sender },
        selfAction, nil, "", request.id or request.requestId, true)
    else I.l_print("spell_target_changed") end
  end
  if request.vigilanceTarget then A.double_vigilance_durations(action) end
  local targets = request.configuredTarget and { request.configuredTarget }
    or request.vigilanceTarget and { request.vigilanceTarget } or spell.castTargets or {}
  if not request.fixedAttackDefense and not spell.targeting and not support and not mobCaster and not request.vigilanceTarget then
    if not conversion and not A.has_target(action) then return end
    local id = tonumber(request.selectedMobId or request.mobId)
    local mob = id and I.getState().mj_mobs[id]
    targets = mob and { { kind = "mob", id = tostring(id), name = mob.name } } or {}
  end
  if #targets == 0 then return end
  local available, names = {}, {}
  for _, target in ipairs(targets) do
    local valid
    if target.kind == "mob" then
      local mob = I.getState().mj_mobs[tonumber(target.id)]
      local original = request.vigilanceMob or (support or spell.targeting) and request.spellMobTargets and request.spellMobTargets[target.id] or request.spellDefendingMob
      valid = mob and mob.name == target.name and (not original or original == mob)
    else
      local unit = peaceful and UI.SpellPeacefulUnit(target.name) or UI.SpellGroupUnit(target.name)
      valid = unit and UnitGUID(unit) == target.id
    end
    if valid then available[#available + 1] = target; names[#names + 1] = target.name
    else I.l_print("spell_target_changed") end
  end
  targets = available
  if #targets == 0 then return end
  if request.preliminary then
    local fixed, areaDefense = request.fixedAttackDefense, A.area_defense(spell)
    local stat = areaDefense or (fixed and fixed.stat) or (request.noDefenseAttack and "DODGE")
      or (request.noDodgeAttack or spell.mentalAttack) and (spell.damageType == "physical" and "PHY_DEF" or "MAG_DEF") or "ANY"
    local defense = { stat = stat, threshold = fixed and fixed.threshold or math.max(1, math.min(1000000, request.attackTotal)) }
    for _, target in ipairs(targets) do start_action(target, action, defense, "", nil, false) end
    if UI.ShowMJNotification then UI.ShowMJNotification() end
    refresh()
    return
  end
  if not request.combatReport then notice(L("spell_targets_notice", spell.name, table.concat(names, ", ")))
  elseif not action.damage then UI.AddCombatReport(request.combatReport, L("spell_targets_notice", spell.name, table.concat(names, ", "))) end
  if not conversion and not A.has_target(action) and not (support and not selfBarrier and effect ~= "") then return end
  local personal = not spell.targeting and support and A.is_personal(spell.targetMode)
  local defense = not personal and action.defense or nil
  local areaDefense = A.area_defense(spell)
  if defense and areaDefense then defense = { stat = areaDefense, threshold = defense.threshold } end
  if peaceful and defense and defense.stat == "ANY" then defense = { stat = "MAG_DEF", threshold = defense.threshold } end
  if support and not personal and not defense and (not peaceful or A.has_target(action) or action.rdb) then
    if not request.spellRoll then return end
    defense = { stat = "MAG_DEF", threshold = request.spellRoll.roll }
  end
  local castProfileId = personal and request.id or request.mobDefenseId and ("attack:" .. request.mobDefenseId)
  for _, target in ipairs(targets) do
    if (peaceful or spell.targeting and support) and target.id == sourceId then
      start_action(target, action, nil, effect, not mobCaster and request.id or nil, true)
    else start_action(target, action, defense, effect, castProfileId, personal) end
  end
  if defense and not peaceful and UI.ShowMJNotification then UI.ShowMJNotification() end
  refresh()
end

function UI.ResolveConfiguredSpellAttack(request)
  local spell = request.spell
  local fixed = A.fixed_attack_defense(spell)
  local kind = spell.damageType == "physical" and "ATK_PHY" or spell.damageType == "magic" and "ATK_MAG"
  local attack = fixed and fixed.threshold or request.spellRoll.roll + (request.spellBonus or 0)
  local unit = not request.mobCaster and UI.SpellGroupUnit(request.sender)
  local source = request.mobCaster or unit and UI.GetStatusTarget and UI.GetStatusTarget(UnitGUID(unit))
  if not fixed and source and UI.AdjustStatusTotal then
    attack = UI.AdjustStatusTotal(source, attack, { name = request.randName or spell.name, kind = kind, offensive = true })
  end
  request.preliminary, request.attackTotal, request.fixedAttackDefense = true, attack, fixed
  UI.ResolveSpellActions(request, "success", nil, "", 0)
  UI.pendingMJRequests[request.id] = nil
end

local function busy()
  return UI.pendingRand and GetTime() - (UI.pendingRand.time or 0) <= 8
end

function UI.RollMobSpellSave(id)
  local job = R.jobs[id]
  if not job_valid(job) or job.target.kind ~= "mob" or busy() then return false end
  local mob = I.getState().mj_mobs[tonumber(job.target.id)]
  if not mob or mob ~= job.mob then I.l_print("spell_target_changed"); UI.CancelSpellSave(id); return false end
  local kind = job.defense.stat
  if kind == "ANY" then
    kind = job.sourceNature == "physical" and "PHY_DEF" or "MAG_DEF"
    if not UI.CanActorDefend(mob, kind) then kind = "DODGE" end
    if not UI.CanActorDefend(mob, kind) then complete_roll(job, 0, 0); return true end
    job.claim = { kind = kind }
  elseif UI.CanActorDefend and not UI.CanActorDefend(mob, kind) then complete_roll(job, 0, 0); return true end
  local low, high = Core.parse_command(mob.rands and mob.rands[kind] or "1-100")
  if not low or not high then return false end
  local bonus = Effects.mob_bonus(mob, kind)
  UI.pendingRand = { time = GetTime(), min = low, max = high, spellSaveId = id, saveBonus = bonus, onRolled = function(roll)
    complete_roll(job, roll, bonus)
  end }
  if UI.RollWithStatuses then UI.RollWithStatuses(low, high, { book = mob, name = kind, kind = kind, targetKey = job.sourceId, requestId = id }) else RandomRoll(low, high) end
  return true
end

function UI.AcceptMobSpellEffect(id)
  local job = R.jobs[id]
  if not job_valid(job) or job.target.kind ~= "mob" or not job.optional
      or busy() and UI.pendingRand.spellSaveId == id then return false end
  finish(job, true)
  return true
end

local function cancel_job(job)
  complete_job_report(job)
  if job.resourceOffense and same_combat(job) then
    UI.SendResourceAttackResult(job.resourceSource, job.resourceOffense.hit, job.resourceOffense.critical)
  end
  R.jobs[job.id], UI.pendingMJRequests[job.id] = nil, nil
  if UI.pendingRand and UI.pendingRand.spellSaveId == job.id then UI.pendingRand = nil end
  if job.target.kind == "player" and not job.peaceful and UI.SpellPhaseMatches(job) then
    UI.SendSpellPacket(S.encode_fields({ "SPELL_SAVE_CANCEL", "2", job.id, job.combatId, job.round, job.side }), job.target.name)
  end
end

function UI.CancelSpellSave(id)
  if not R.jobs[id] then return end
  cancel_job(R.jobs[id])
  refresh()
end

local function send_choice(record, attempt)
  if record.cancelled or record.confirmed or not UI.SpellPhaseMatches(record) then return end
  if attempt > 3 then I.l_print("spell_choice_unconfirmed", I.escape_chat_message(record.spellName)); return end
  local claim = record.result
  local fields = claim.pass and { "SPELL_SAVE_PASS", "2", record.id }
    or { "SPELL_SAVE_ROLL", "2", record.id, claim.roll, claim.low, claim.high, claim.bonus }
  if not claim.pass and (record.stat == "ANY" or record.attackDefense) then fields[8] = claim.kind end
  if not claim.pass and record.attackDefense then
    local state = I.getState()
    local crit = tonumber(state.crit_def_success) or 0
    if I.get_adjusted_crit_threshold then crit = select(1, I.get_adjusted_crit_threshold("crit_def_success", crit)) or crit end
    fields[9], fields[10] = crit, tonumber(state.crit_def_failure_visual) or 0
  end
  UI.SendSpellPacket(S.encode_fields(fields), record.mj)
  C_Timer.After(1, function() send_choice(record, attempt + 1) end)
end

local function can_choose(record)
  if not record or record.cancelled or record.result or record.rolling or not UI.SpellPhaseMatches(record) then return false end
  if not in_profile(record) then I.l_print("spell_follow_stale"); return false end
  return true
end

function UI.AcceptPlayerSpellEffect(id)
  local record = R.inbox[id]
  if not can_choose(record) or record.attackDefense then return false end
  record.choiceAt, record.result = GetTime(), { pass = true }
  send_choice(record, 1)
  UI.ShowSpellSavePrompt()
  return true
end

function UI.AutoFailSpellSave(id)
  local record = R.inbox[id]
  if not record or record.peaceful or record.result or record.rolling or not UI.SpellPhaseMatches(record) then return false end
  local kind = record.stat == "ANY" and (record.sourceNature == "physical" and "PHY_DEF" or "MAG_DEF") or record.stat
  if not UI.CanActorDefend or UI.CanActorDefend(record.profileList, kind) or record.stat == "ANY" and UI.CanActorDefend(record.profileList, "DODGE") then return false end
  record.choiceAt, record.result = GetTime(), { roll = 0, low = 0, high = 0, bonus = 0, kind = kind }
  send_choice(record, 1)
  return true
end

function UI.RollPlayerSpellSave(id, chosenKind)
  local record = R.inbox[id]
  if not can_choose(record) then return false end
  if busy() then I.l_print("spell_follow_busy"); return false end
  if record.stat ~= "ANY" and chosenKind and chosenKind ~= record.stat then return false end
  local kind = record.stat == "ANY" and chosenKind or record.stat
  if kind == "ANY" or not A.valid_defense(kind) or UI.CanActorDefend and not UI.CanActorDefend(record.profileList, kind) then return false end
  if record.stat == "ANY" and kind ~= "DODGE" and kind ~= (record.sourceNature == "physical" and "PHY_DEF" or "MAG_DEF") then return false end
  local low, high = UI.GetPlayerDefenseRange(kind)
  local name = Core.MJ.get_defense_rand_name(kind)
  local bonus = UI.Buffs.GetTotalBonusForRand(name, "defensive") or 0
  record.rolling = true
  UI.pendingRand = { time = GetTime(), min = low, max = high, spellSaveId = id, onRolled = function(roll)
    record.rolling = false
    if record.cancelled or not UI.SpellPhaseMatches(record) or not in_profile(record) then return end
    record.choiceAt, record.result = GetTime(), { roll = roll, low = low, high = high, bonus = bonus, kind = kind }
    I.l_print("spell_save_local_result", roll + bonus, record.threshold,
      L(roll + bonus >= record.threshold and "spell_save_resisted" or "spell_save_failed"))
    send_choice(record, 1)
    UI.ShowSpellSavePrompt()
  end }
  local pending = UI.pendingRand
  C_Timer.After(8, function()
    if not record.rolling or record.cancelled or record.result then return end
    if UI.pendingRand == pending then UI.pendingRand = nil end
    record.rolling = false
    if UI.SpellPhaseMatches(record) then I.l_print("spell_save_retry_roll"); UI.ShowSpellSavePrompt() end
  end)
  if UI.RollWithStatuses then UI.RollWithStatuses(low, high, { book = record.profileList, name = kind, kind = kind, targetKey = record.sourceId, requestId = id }) else RandomRoll(low, high) end
  return true
end

-- Réception des offres et des résultats
local function receive_offer(message, sender)
  local version, id, part, count, chunk = message:match("^SPELL_OFFER|([12])|([%w%-]+)|(%d+)|(%d+)|(.+)$")
  if not id then return end
  local peaceful, stamp, sequence = version == "2"
  local unit = peaceful and UI.SpellPeacefulUnit(sender)
  if peaceful then
    local guid
    stamp, sequence, guid = peaceful_id(id)
    stamp, sequence = tonumber(stamp), tonumber(sequence)
    local source = unit and UnitGUID(unit)
    if not source or not stamp or guid ~= source:gsub("%W", "") or math.abs(GetServerTime() - stamp) > 30
        or not UI.SpellPeacefulPhase({ stamp = stamp, epoch = unit == "player" and UI.GetPeacefulSpellEpoch() or nil }) then return end
  elseif not id:match("^ss%d+%-%d+$") or not current_combat_mj(sender) then return end
  part, count = tonumber(part), tonumber(count)
  if #id > (peaceful and 60 or 40) or part < 1 or count > 120 or part > count or #chunk > 170 then return end
  local existing = R.inbox[id]
  if existing then
    if part == 1 and not existing.cancelled and UI.SpellPhaseMatches(existing) and (peaceful and existing.mj == sender or UI.SpellSamePlayer(sender, existing.mj)) then
      UI.SendSpellPacket(S.encode_fields({ "SPELL_SAVE_ACK", "2", id }), sender)
      if not existing.automatic then
        if existing.result then send_choice(existing, 1) else UI.ShowSpellSavePrompt() end
      end
    end
    return
  end
  local batch = R.fragments[id]
  if not batch then
    batch = { parts = {}, size = count, received = 0, at = GetTime(), mj = sender }
    R.fragments[id] = batch
  end
  if batch.size ~= count or batch.mj ~= sender and (peaceful or not UI.SpellSamePlayer(batch.mj, sender)) or batch.parts[part] then return end
  batch.parts[part], batch.received, batch.at = chunk, batch.received + 1, GetTime()
  if batch.received ~= count then return end
  R.fragments[id] = nil
  local f = S.decode_fields(table.concat(batch.parts))
  if not f or (#f ~= 13 and #f ~= 14 and #f ~= 16 and #f ~= 17) or f[4] ~= UnitGUID("player") then return end
  local threshold = tonumber(f[11])
  local peerVersion = UI.GetAddonNetworkVersion(sender)
  local legacy = peerVersion > 0 and peerVersion < S.PERIODIC_ROLL_VERSION or peerVersion == 0 and #f < 16
  local action = A.deserialize(f[13], legacy)
  if not action then return end
  if peaceful and (f[1] ~= "" or tonumber(f[2]) ~= stamp or f[3] ~= "ally"
      or f[6] ~= UnitGUID(unit)) then return end
  local automatic = f[10] == ""
  local attackDefense, autoHeal = f[17] == "defense", f[17] == "heal"
  if #f == 17 and (peaceful or not attackDefense and not autoHeal
      or attackDefense and (automatic or A.has(action)) or autoHeal and not action.heal) then return end
  if peaceful and automatic and not UnitIsUnit(unit, "player") then return end
  if automatic then
    if f[11] ~= "" or not (action.rdb or A.has_target(action)) then return end
  elseif not A.valid_defense(f[10]) or not threshold or threshold < (f[10] == "ANY" and -1000000 or 1) or threshold > 1000000 or threshold ~= math.floor(threshold) then return end
  local profileList, cast
  if f[14] and f[14] ~= "" then
    local attackId = f[14]:match("^attack:(.+)$")
    if attackId then
      profileList = UI.GetTrackedDamageProfile(attackId, sender)
    else
      local selfBarrier = action.rdb and action.rdb.recipient == "self"
      if not automatic or f[6] ~= UnitGUID("player")
          or not (peaceful and unit == "player" and f[5] == sender or UI.SpellSamePlayer(f[5], UnitName("player"))) then return end
      profileList, cast = UI.GetSpellCastProfile(f[14], sender, not (selfBarrier or action.statuses) and not peaceful and f[7] or nil)
    end
    if not profileList then return end
  else profileList = S.get_list(I.getState()) end
  if peaceful then
    local testedAction = action
    -- L'échec critique du tirage peut dissiper uniquement les buffs magiques du lanceur.
    if cast and cast.peaceful and cast.spell.id == f[7] and cast.spell.targetMode == "asterism_draw"
        and cast.outcome == "critical_failure" and action.dispel == "buff" and action.dispelCount == 0
        and action.dispelSchool == "magic" then
      testedAction = A.normalize(action)
      testedAction.dispel = nil
    end
    if not A.peaceful(testedAction) then return end
  end
  local record = { id = id, mj = sender, peaceful = peaceful, stamp = stamp, epoch = peaceful and UI.GetPeacefulSpellEpoch(),
    combatId = f[1], round = tonumber(f[2]), side = f[3], sender = peaceful and sender or f[5], sourceId = f[6],
    spellId = f[7], spellName = f[8], effect = f[9], stat = f[10], threshold = threshold, fixed = f[12] == "1", action = action,
    sequence = sequence or tonumber(id:match("%-(%d+)$")), time = GetTime(), profileList = profileList,
    automatic = automatic, result = automatic and {} or nil, attackDefense = attackDefense, autoHeal = autoHeal,
    sourceNature = f[15], casterPhysicalRank = tonumber(f[16]) or 1 }
  if #f >= 16 and (f[15] ~= "physical" and f[15] ~= "magic" or not D.amount(f[16]) or tonumber(f[16]) < 1 or tonumber(f[16]) > 3) then return end
  if not UI.SpellPhaseMatches(record) then return end
  R.inbox[id] = record
  UI.SendSpellPacket(S.encode_fields({ "SPELL_SAVE_ACK", "2", id }), sender)
  if not automatic then UI.ShowSpellSavePrompt() end
end

function UI.HandleSpellActionMessage(message, channel, sender)
  if message:sub(1, 15) == "SPELL_POSITION_" then return handle_area_position(message, channel, sender) end
  local offer = message:sub(1, 12) == "SPELL_OFFER|"
  if not offer and message:sub(1, 11) ~= "SPELL_SAVE_" then return false end
  if channel ~= "WHISPER" or #message > 255 or not UI.SpellPeacefulUnit(sender) then return true end
  if offer then receive_offer(message, sender); return true end
  local f = S.decode_fields(message)
  if not f then return true end
  local kind, id = f[1], f[3]
  if f[2] ~= "2" or not id or #id > 60 or not (peaceful_id(id) or id:match("^ss%d+%-%d+$")) then return true end
  local job, record, done = R.jobs[id], R.inbox[id], R.completed[id]
  if kind == "SPELL_SAVE_ACK" then
    if #f == 3 and job_valid(job) and same_target(job, sender) then
      job.ack = true
      if not job.defense then finish(job, true) end
    end
  elseif kind == "SPELL_SAVE_CANCEL" then
    local phase = { combatId = f[4], round = tonumber(f[5]), side = f[6] }
    if #f ~= 6 or not current_combat_mj(sender) or not UI.SpellPhaseMatches(phase) then return true end
    record = record or phase
    record.mj, record.time, record.cancelled = sender, GetTime(), true
    R.inbox[id], R.fragments[id] = record, nil
    if UI.pendingRand and UI.pendingRand.spellSaveId == id then UI.pendingRand = nil end
    if UI.SPELL_SAVE_PROMPT and UI.SPELL_SAVE_PROMPT.currentId == id then UI.ShowSpellSavePrompt() end
  elseif kind == "SPELL_SAVE_DONE" then
    if #f ~= 4 or (f[4] ~= "1" and f[4] ~= "0") or not record or not record.result or record.cancelled or not same_combat(record)
        or (record.peaceful and sender ~= record.mj
          or not record.peaceful and (not UI.SpellSamePlayer(sender, record.mj) or not current_combat_mj(sender))) then return true end
    if not record.confirmed then
      record.confirmed = true
      if f[4] == "0" and record.result.roll and record.sourceId:match("^mob:") and UI.RecordResourceDefense then
        UI.RecordResourceDefense(id, record.profileList, sender, false)
      end
      record.applied = f[4] == "1" and apply_modifiers(record.profileList, record) or false
      record.barrierApplied = f[4] == "1" and profile_exists(record.profileList) and apply_barrier(record.profileList, record) or false
      if record.barrierApplied and not UI.SpellSamePlayer(sender, UnitName("player")) then
        notice(barrier_text(record, UnitName("player")))
      end
      if f[4] == "1" and profile_exists(record.profileList) then
        if (record.peaceful or record.autoHeal) and record.action.heal then
          local healed, health, maximum = UI.ApplyPlayerHealing(record.profileList, record.action.heal)
          if healed then notice(L("spell_player_healed", record.spellName, healed, health, maximum)) end
        end
        if UI.ApplyStatusEffects then
          record.statusesApplied = UI.ApplyStatusEffects(record.profileList, record)
          record.dispelApplied = UI.ApplyStatusDispel(record.profileList, record)
        end
        record.tacticApplied = UI.ApplyTacticEffect(record.profileList, record)
        record.dotApplied = apply_periodic(record.profileList, record, "dot")
        record.hotApplied = apply_periodic(record.profileList, record, "hot")
        record.silenceApplied = apply_silence(record.profileList, record)
        if record.silenceApplied then notice(L("control_silence_applied", record.spellName, UnitName("player"), L("control_silence_" .. record.action.silenceType))) end
        if record.dotApplied or record.hotApplied or record.silenceApplied or record.tacticApplied or record.statusesApplied or record.dispelApplied then
          local player = UnitName("player")
          if not UI.SpellSamePlayer(sender, player) then
            if record.dotApplied then notice(periodic_text(record, player, "dot")) end
            if record.hotApplied then notice(periodic_text(record, player, "hot")) end
          end
          UI.TickPeriodicSpellEffects(UI.GetCombatState())
          UI.RefreshSpellModifiers()
        end
      end
      if record.applied then
        I.l_print("spell_effect_received", I.escape_chat_message(record.spellName), UI.SpellActionText({ modifiers = record.applied }), UI.SpellDurationText(record.action, record.peaceful))
      elseif record.result.pass and #record.action.modifiers == 0 then
        I.l_print("spell_pass_confirmed", I.escape_chat_message(record.spellName))
      end
    end
    local receipt = { "SPELL_SAVE_RECEIPT", "2", id, record.applied and "1" or "0" }
    if record.action.rdb or record.action.dot or record.action.hot then receipt[5] = record.barrierApplied and "1" or "0" end
    if record.action.dot or record.action.hot then receipt[6] = record.dotApplied and "1" or "0" end
    if record.action.hot then receipt[7] = record.hotApplied and "1" or "0" end
    if record.action.silence then
      for index = 5, 7 do receipt[index] = receipt[index] or "0" end
      receipt[8] = record.silenceApplied and "1" or "0"
    end
    if record.action.tactic then
      for index = 5, 8 do receipt[index] = receipt[index] or "0" end
      receipt[9] = record.tacticApplied and "1" or "0"
    end
    if record.action.statuses or record.action.dispel then
      for index = 5, 9 do receipt[index] = receipt[index] or "0" end
      receipt[10] = (record.statusesApplied or record.dispelApplied) and "1" or "0"
    end
    UI.SendSpellPacket(S.encode_fields(receipt), sender)
  elseif kind == "SPELL_SAVE_RECEIPT" then
    local action = done and done.job.action
    local valid = action and #f == ((action.statuses or action.dispel) and 10 or action.tactic and 9 or action.silence and 8 or action.hot and 7 or action.dot and 6 or action.rdb and 5 or 4)
    for index = 4, #f do valid = valid and f[index]:match("^[01]$") end
    if valid and not done.ack and same_target(done.job, sender) then
      done.ack = true
      if UI.pendingMJRequests[id] and UI.pendingMJRequests[id].kind == "spell_delivery" then
        UI.pendingMJRequests[id] = nil
        refresh()
      end
      if done.apply and f[4] == "1" and #done.job.action.modifiers > 0 then announce_modifiers(done.job) end
      if done.apply and action.rdb and f[5] == "1" then notice(barrier_text(done.job, done.job.target.name), done.job) end
      if done.apply and action.dot and f[6] == "1" then notice(periodic_text(done.job, done.job.target.name, "dot"), done.job) end
      if done.apply and action.hot and f[7] == "1" then notice(periodic_text(done.job, done.job.target.name, "hot"), done.job) end
      if done.apply and action.tactic and f[9] == "1" then notice(L("tactic_applied", done.job.spellName, done.job.target.name), done.job) end
      if done.apply and done.job.compendiumState and f[10] == "1" then
        notice(L("compendium_applied", Core.Statuses.DEFS[done.job.compendiumState].name, done.job.target.name), done.job)
      end
      if done.apply and action.silence and f[8] == "1" then notice(L("control_silence_applied", done.job.spellName, done.job.target.name, L("control_silence_" .. action.silenceType)), done.job) end
      complete_job_report(done.job)
    end
  elseif kind == "SPELL_SAVE_PASS" or kind == "SPELL_SAVE_ROLL" then
    if done and same_combat(done.job) and same_target(done.job, sender) then
      if not done.awaitingDamage then
        UI.SendSpellPacket(S.encode_fields({ "SPELL_SAVE_DONE", "2", id, done.apply and "1" or "0" }), sender)
      end
      return true
    end
    if not job_valid(job) or not (job.peaceful or I.getState().mj_enabled) or not same_target(job, sender) or job.claim then return true end
    if kind == "SPELL_SAVE_PASS" then
      if #f == 3 and job.optional then finish(job, true) end
      return true
    end
    local roll, low, high, bonus = tonumber(f[4]), tonumber(f[5]), tonumber(f[6]), tonumber(f[7])
    local targetState = job.mob or UI.GetStatusTarget and UI.GetStatusTarget(job.target.id)
    local claimedKind = job.defense.stat == "ANY" and f[8] or job.defense.stat
    local autoZero = roll == 0 and low == 0 and high == 0 and bonus == 0 and (job.preliminary or targetState and
      not UI.CanActorDefend(targetState, claimedKind) and (job.defense.stat ~= "ANY" or not UI.CanActorDefend(targetState, "DODGE")))
    local crit, failure
    if job.preliminary then
      crit, failure = Core.Modifiers.integer(f[9], 0, 1000000), Core.Modifiers.integer(f[10], 0, 1000000)
      if #f ~= 10 or not crit or not failure or f[8] ~= claimedKind then return true end
    elseif #f ~= 7 and not (#f == 8 and job.defense.stat == "ANY") then return true end
    if not roll or not low or not high or not bonus or low < (autoZero and 0 or 1) or high > 1000000 or high < low or roll < low or roll > high
        or roll ~= math.floor(roll) or low ~= math.floor(low) or high ~= math.floor(high)
        or bonus ~= math.floor(bonus) or math.abs(bonus) > 1000000 then return true end
    local kind = job.defense.stat == "ANY" and f[8] or job.defense.stat
    if not A.valid_defense(kind) or kind == "ANY" or job.defense.stat == "ANY" and kind ~= "DODGE" and kind ~= (job.sourceNature == "physical" and "PHY_DEF" or "MAG_DEF") then return true end
    local targetBook = job.mob or UI.GetStatusTarget and UI.GetStatusTarget(job.target.id)
    if targetBook and not autoZero and not UI.CanActorDefend(targetBook, kind) then return true end
    job.claim = { roll = roll, low = low, high = high, bonus = bonus, kind = kind, crit = crit, failure = failure }
    if autoZero or job.peaceful then complete_roll(job, roll, bonus); return true end
    for _, native in ipairs(UI.rollBuffer or {}) do if UI.CaptureSpellSaveRoll(native) == id then break end end
  end
  return true
end

function UI.GetSpellDamageTarget(id)
  local record = R.inbox[id]
  if not record or record.peaceful or record.cancelled or not record.result or not same_combat(record) then return nil end
  return { profileList = record.profileList, mj = record.mj, label = record.spellName, sourceNature = record.sourceNature }
end

function UI.ClearExpiredSpellChecks()
  for _, job in pairs(R.jobs) do if not job_valid(job) then cancel_job(job) end end
  for id, record in pairs(R.inbox) do
    local outside = not UI.SpellPhaseMatches(record)
    local expired = record.action and record.action.turns and UI.GetCombatState().round >= record.round + record.action.turns
    if not same_combat(record) or record.peaceful and GetTime() - record.time >= 120 or outside and (not record.result or expired or record.confirmed and GetTime() - (record.choiceAt or record.time) >= 120) then
      R.inbox[id] = nil
      if UI.pendingRand and UI.pendingRand.spellSaveId == id then UI.pendingRand = nil end
    end
  end
  for id, done in pairs(R.completed) do
    local job = done.job
    local expired = job.action.turns and UI.GetCombatState().round >= job.round + job.action.turns
    if not same_combat(job) or job.peaceful and GetTime() - job.time >= 120 or expired or (done.ack or not done.apply) and GetTime() - done.at > 120 then
      R.completed[id] = nil
      if UI.pendingMJRequests[id] and UI.pendingMJRequests[id].kind == "spell_delivery" then UI.pendingMJRequests[id] = nil end
    end
  end
  for id, partial in pairs(R.fragments) do if GetTime() - partial.at > 60 then R.fragments[id] = nil end end
  if UI.SPELL_SAVE_PROMPT and UI.SPELL_SAVE_PROMPT:IsShown() then UI.ShowSpellSavePrompt() end
end
