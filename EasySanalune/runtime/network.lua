-- Synchronisation du groupe et traitement des demandes de combat. Les calculs de résolution sont dans runtime/resolution.lua.

local UI = _G.EasySanaluneUI
local I = UI._internals
local Core = _G.EasySanaluneCore
local playerSyncBatch
local lastVisualRefreshRequest = -math.huge

function UI.RefreshGroupPlayerVisuals()
  if not I.getState() or not I.getState().mj_enabled then return false end
  if GetTime() - lastVisualRefreshRequest < 2 then return false end
  lastVisualRefreshRequest = GetTime()
  UI.RefreshPlayerVisuals()
  UI.SendMJAnnounce(true)
  local prefix = IsInRaid() and "raid" or "party"
  local count = IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
  for index = 1, count do
    local unit = prefix .. index
    if UnitIsConnected(unit) and not UnitIsUnit(unit, "player") then
      local name, realm = UnitFullName(unit)
      if name then
        local target = realm and realm ~= "" and name .. "-" .. realm or name
        C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, "PLAYER_VISUAL_REFRESH|1", "WHISPER", target)
      end
    end
  end
  I.l_print("visual_refresh_group_sent")
  return true
end

local function reset_synced_mob_state(syncId, senderName, timestamp, activeMobId, expectedCount)
  local state = UI.syncedMobState or {}
  state.syncId = tostring(syncId or "")
  state.sender = tostring(senderName or "")
  state.activeMobId = tonumber(activeMobId)
  state.timestamp = tonumber(timestamp) or GetTime()
  state.expectedCount = tonumber(expectedCount) or 0
  state.receivedCount = 0
  state.complete = false
  state.mobs = {}
  UI.syncedMobState = state
  I.COMBAT_SESSION.syncedMobState = state
  I.log_mob_sync_debug(string.format(
    I.l_get("debug_sync_begin"),
    tostring(state.syncId or ""),
    tostring(state.sender or ""),
    tonumber(state.expectedCount) or 0,
    tostring(state.activeMobId or "")
  ))
end

local function resolve_pending_request_selected_mob_id(state, requestedMobId, requestedMobName)
  if type(state) ~= "table" or type(state.mj_mobs) ~= "table" then
    return nil
  end

  local numericMobId = tonumber(requestedMobId)
  if numericMobId then
    return state.mj_mobs[numericMobId] and numericMobId or nil
  end

  local targetName = tostring(requestedMobName or "")
  targetName = string.gsub(targetName, "^%s+", "")
  targetName = string.gsub(targetName, "%s+$", "")
  if targetName ~= "" then
    local lowerTargetName = string.lower(targetName)
    local found
    for mobId, mob in pairs(state.mj_mobs) do
      local mobName = tostring(mob and mob.name or "")
      mobName = string.gsub(mobName, "^%s+", "")
      mobName = string.gsub(mobName, "%s+$", "")
      if mobName ~= "" and string.lower(mobName) == lowerTargetName then
        if found then return nil end
        found = tonumber(mobId) or mobId
      end
    end
    return found
  end

  return nil
end

local function add_synced_mob_entry(syncId, senderName, mobId, mobName, isSupport, isActive, npcUnitGuid)
  local state = UI.syncedMobState
  if type(state) ~= "table" then
    reset_synced_mob_state(syncId, senderName, GetTime(), nil, 0)
    state = UI.syncedMobState
  end
  if tostring(state.syncId or "") ~= tostring(syncId or "") or tostring(state.sender or "") ~= tostring(senderName or "") then
    reset_synced_mob_state(syncId, senderName, GetTime(), nil, 0)
    state = UI.syncedMobState
  end

  local numericMobId = tonumber(mobId)
  if not numericMobId then
    -- Conserver les entrées reçues sans identifiant de mob, y compris avec un ancien format.
    numericMobId = (tonumber(state.receivedCount) or 0) + 1
  end

  local isNewEntry = state.mobs[numericMobId] == nil
  state.mobs[numericMobId] = {
    id = numericMobId,
    name = tostring(mobName or "Mob"),
    isSupport = isSupport and true or false,
    isActive = isActive and true or false,
    npc_unit_guid = Core.MJ.npc_unit_guid(npcUnitGuid),
  }
  if isActive then
    state.activeMobId = numericMobId
  end
  if isNewEntry then
    state.receivedCount = (tonumber(state.receivedCount) or 0) + 1
  end

  local expected = tonumber(state.expectedCount) or 0
  local received = tonumber(state.receivedCount) or 0
  if expected > 0 and received >= expected then
    state.complete = true
  end

  I.log_mob_sync_debug(string.format(
    I.l_get("debug_sync_entry"),
    tostring(state.syncId or ""),
    tostring(state.sender or ""),
    tostring(numericMobId),
    tostring(mobName or "Mob"),
    isSupport and "1" or "0",
    isActive and "1" or "0",
    received,
    expected,
    state.complete and "1" or "0"
  ))
end

local function finalize_synced_mob_state(syncId, senderName, timestamp, receivedCount)
  local state = UI.syncedMobState
  if type(state) ~= "table" then
    return
  end
  if tostring(state.syncId or "") ~= tostring(syncId or "") or tostring(state.sender or "") ~= tostring(senderName or "") then
    return
  end
  state.timestamp = tonumber(timestamp) or GetTime()
  local doneCount = tonumber(receivedCount)
  if doneCount and doneCount > (tonumber(state.receivedCount) or 0) then
    state.receivedCount = doneCount
  else
    state.receivedCount = tonumber(state.receivedCount) or 0
  end
  state.complete = true
  I.log_mob_sync_debug(string.format(
    I.l_get("debug_sync_end"),
    tostring(state.syncId or ""),
    tostring(senderName or ""),
    tonumber(state.receivedCount) or 0,
    tonumber(state.expectedCount) or 0
  ))
end

local RECENT_MOB_ATTACK_TTL = 180

local function normalize_mob_name_key(mobName)
  local raw = tostring(mobName or "")
  raw = string.gsub(raw, "^%s+", "")
  raw = string.gsub(raw, "%s+$", "")
  raw = string.lower(raw)
  return raw
end

-- Attaques récentes et enchaînement des combos
local function prune_recent_mob_attack_requests(nowTs)
  local cache = UI.recentMobAttackRequests
  if type(cache) ~= "table" then
    return
  end
  local nowValue = tonumber(nowTs) or GetTime()
  for reqId, entry in pairs(cache) do
    local age = nowValue - (tonumber(entry and entry.time) or 0)
    if age > RECENT_MOB_ATTACK_TTL then
      cache[reqId] = nil
    end
  end
end

local function remember_recent_mob_attack_request(requestId, senderName, mobName, rMin, rMax, nowTs, attackerCritOff, attackerCritOffFailure, comboWithRequestId)
  local cache = UI.recentMobAttackRequests
  if type(cache) ~= "table" then
    return
  end
  local reqId = tostring(requestId or "")
  if reqId == "" then
    return
  end
  local mobKey = normalize_mob_name_key(mobName)
  if mobKey == "" then
    return
  end

  local senderShort = Ambiguate(tostring(senderName or ""), "short")
  if senderShort == "" then
    senderShort = tostring(senderName or "")
  end

  cache[reqId] = {
    requestId = reqId,
    sender = senderShort,
    mobName = tostring(mobName or ""),
    mobKey = mobKey,
    min = tonumber(rMin),
    max = tonumber(rMax),
    attackerCritOff = tonumber(attackerCritOff),
    attackerCritOffFailure = tonumber(attackerCritOffFailure) or 0,
    comboWithRequestId = tostring(comboWithRequestId or ""),
    -- Dater la réception avec l’horloge locale. Les valeurs de GetTime() de deux clients ne sont pas comparables.
    time = GetTime(),
  }

  -- Garder la demande en mémoire pour que le joueur suivant puisse prolonger le combo.

  prune_recent_mob_attack_requests(GetTime())
end

function UI.FindComboCandidateForMob(mobName, requesterName)
  local cache = UI.recentMobAttackRequests
  if type(cache) ~= "table" then
    return nil
  end

  local mobKey = normalize_mob_name_key(mobName)
  if mobKey == "" then
    return nil
  end

  prune_recent_mob_attack_requests(GetTime())

  local requesterShort = Ambiguate(tostring(requesterName or UnitName("player") or ""), "short")
  local chosen = nil
  for _, entry in pairs(cache) do
    if entry and entry.mobKey == mobKey then
      -- Une demande déjà liée peut à son tour servir de point de départ.
      local senderShort = Ambiguate(tostring(entry.sender or ""), "short")
      if senderShort ~= "" and senderShort ~= requesterShort then
        if not chosen or (tonumber(entry.time) or 0) > (tonumber(chosen.time) or 0) then
          chosen = entry
        end
      end
    end
  end

  return chosen
end

local function normalize_target_name_key(targetName)
  local raw = tostring(targetName or "")
  raw = string.gsub(raw, "^%s+", "")
  raw = string.gsub(raw, "%s+$", "")
  raw = Ambiguate(raw, "short")
  raw = string.lower(raw)
  return raw
end

local function normalize_combo_attack_type_key(attackType)
  local raw = tostring(attackType or "")
  if raw == "ATK_MAG" then
    return "ATK_MAG"
  end
  return "ATK_PHY"
end

local function prune_recent_mj_attack_requests(nowTs)
  local cache = UI.recentMjAttackRequests
  if type(cache) ~= "table" then
    return
  end
  local nowValue = tonumber(nowTs) or GetTime()
  for reqId, entry in pairs(cache) do
    local age = nowValue - (tonumber(entry and entry.time) or 0)
    if age > RECENT_MOB_ATTACK_TTL then
      cache[reqId] = nil
    end
  end
end

local function remember_recent_mj_attack_request(requestId, mjName, targetName, attackType, mobName, rMin, rMax, nowTs, attackerCritOff, attackerCritOffFailure, attackerBonus, managedMobAttack)
  local cache = UI.recentMjAttackRequests
  if type(cache) ~= "table" then
    return
  end

  local reqId = tostring(requestId or "")
  local targetKey = normalize_target_name_key(targetName)
  local mobKey = normalize_mob_name_key(mobName)
  if reqId == "" or targetKey == "" or mobKey == "" then
    return
  end

  cache[reqId] = {
    requestId = reqId,
    mjName = tostring(mjName or "MJ"),
    targetName = tostring(targetName or ""),
    targetKey = targetKey,
    attackType = normalize_combo_attack_type_key(attackType),
    attackerBonus = attackerBonus,
    managedMobAttack = managedMobAttack,
    mobAttackCombatId = managedMobAttack and tostring(UI.GetCombatState().combatId or ""),
    mobName = tostring(mobName or "Mob"),
    mobKey = mobKey,
    min = tonumber(rMin),
    max = tonumber(rMax),
    attackerCritOff = tonumber(attackerCritOff),
    attackerCritOffFailure = tonumber(attackerCritOffFailure) or 0,
    -- Mesurer la durée de conservation avec l’horloge locale, indépendamment de celle de l’expéditeur.
    time = GetTime(),
  }

  prune_recent_mj_attack_requests(GetTime())
end

local function find_mj_attack_combo_candidate(targetName, attackType, mobName, currentRequestId)
  local cache = UI.recentMjAttackRequests
  if type(cache) ~= "table" then
    return nil
  end

  prune_recent_mj_attack_requests(GetTime())

  local targetKey = normalize_target_name_key(targetName)
  local mobKey = normalize_mob_name_key(mobName)
  local atkType = normalize_combo_attack_type_key(attackType)
  local currentId = tostring(currentRequestId or "")

  if targetKey == "" or mobKey == "" then
    return nil
  end

  local chosen = nil
  for reqId, entry in pairs(cache) do
    if reqId ~= currentId and entry and entry.targetKey == targetKey and entry.attackType == atkType and entry.mobKey ~= mobKey then
      if not chosen or (tonumber(entry.time) or 0) > (tonumber(chosen.time) or 0) then
        chosen = entry
      end
    end
  end

  return chosen
end

function UI.GetSyncedMobEntries()
  local state = UI.syncedMobState
  local entries = {}
  if type(state) ~= "table" or type(state.mobs) ~= "table" then
    return entries
  end
  for _, mob in pairs(state.mobs) do
    entries[#entries + 1] = mob
  end
  table.sort(entries, function(a, b)
    local aName = tostring(a and a.name or "")
    local bName = tostring(b and b.name or "")
    if aName == bName then
      return (tonumber(a and a.id) or 0) < (tonumber(b and b.id) or 0)
    end
    return aName < bName
  end)
  return entries
end

function UI.GetSyncedMobState()
  return UI.syncedMobState
end

local function is_synced_mob_list_ready()
  local state = UI.GetSyncedMobState and UI.GetSyncedMobState() or UI.syncedMobState
  if type(state) ~= "table" then
    return false
  end
  local entries = UI.GetSyncedMobEntries and UI.GetSyncedMobEntries() or {}
  if #entries <= 0 then
    return false
  end

  if state.complete then
    return true
  end

  -- Des paquets peuvent arriver en retard. Ouvrir le choix du mob dès qu’une entrée est disponible.
  local expectedCount = tonumber(state.expectedCount) or 0
  local receivedCount = tonumber(state.receivedCount) or #entries
  if expectedCount > 0 and receivedCount >= expectedCount then
    return true
  end
  return true
end

local function get_addon_send_channel()
  if IsInRaid() then
    return "RAID"
  elseif IsInGroup() then
    return "PARTY"
  end
  return nil
end

-- -----------------------------------------------------------------------------
-- Validation des attaques et des bornes de rand reçues
-- -----------------------------------------------------------------------------
local function normalize_mj_attack_type(rawAttackType)
  local normalized = string.upper(tostring(rawAttackType or "ATK_PHY"))
  normalized = string.gsub(normalized, "|", "")
  if normalized == "ATK_MAG" then
    return "ATK_MAG"
  end
  return "ATK_PHY"
end

-- Refuser les bornes non entières ou inversées avant de transmettre le jet.
local function normalize_network_roll_bounds(minValue, maxValue)
  local minRoll = tonumber(minValue)
  local maxRoll = tonumber(maxValue)
  if not minRoll or not maxRoll then
    return nil, nil
  end

  minRoll = math.floor(minRoll)
  maxRoll = math.floor(maxRoll)
  if minRoll > maxRoll then
    minRoll, maxRoll = maxRoll, minRoll
  end

  if minRoll < 1 then
    minRoll = 1
  end
  if maxRoll < 1 then
    return nil, nil
  end

  return minRoll, maxRoll
end

function UI.SendMJAnnounce(isEnabled)
  local channel = get_addon_send_channel()
  if not channel then return end
  local playerName = UnitName("player") or "Unknown"
  local enabledState = isEnabled
  if enabledState == nil then
    enabledState = I.getState() and I.getState().mj_enabled and true or false
  end
  local msg = nil
  if Core.Protocol and Core.Protocol.build_mj_announce then
    msg = Core.Protocol.build_mj_announce(playerName, GetTime(), enabledState, true, true, Core.NETWORK_VERSION, true)
  else
    msg = "MJ_ANNOUNCE|1|" .. playerName .. "|" .. tostring(GetTime()) .. "|" .. (enabledState and "1" or "0") .. "|1|1"
  end
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, channel)
end

local survivalPeers = {}
local lastSurvivalSignature

function UI.SendPlayerSurvivalSync(targetPlayer, includeMaximum)
  local state = I.getState()
  local playerName = I.player_survival_unit_name("player")
  local sendTarget = Core.Text.trim(targetPlayer)
  local key = I.normalize_player_name_key(sendTarget)
  -- Envoyer en privé : certains anciens clients affichent les données brutes des messages de groupe.
  if not state or not playerName or not key then return false end

  local snapshot = Core.Modifiers.snapshot(state, Core.Spells.get_list(state))
  local peer = survivalPeers[key] or {}
  if includeMaximum then
    peer.includeMaximum = true
    survivalPeers[key] = peer
  end
  local sendMaximum = peer.includeMaximum
  if sendMaximum == nil and UI.IsAddonCompatible then sendMaximum = UI.IsAddonCompatible(targetPlayer) end
  local msg = Core.Protocol.build_player_survival_sync(
    playerName, GetTime(), snapshot.hit_points, snapshot.armor_type, snapshot.durability_current,
    snapshot.durability_max, snapshot.durability_infinite, snapshot.rda, snapshot.rda_crit,
    state.display_name, Core.Damage.player_barrier_status(state), snapshot.unconscious_at,
    sendMaximum and snapshot.max_hit_points or nil, peer.reportsVersion and Core.VERSION or nil, peer.typedRdb
  )

  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, "WHISPER", sendTarget)
  return true
end

function UI.RefreshLocalBarrier()
  local state = I.getState()
  if not state then return end
  if UI.SyncPlayerBarrierVisual then UI.SyncPlayerBarrierVisual() end
  if UI.RefreshCharacterBarrier then UI.RefreshCharacterBarrier() end
  if I.refresh_own_survival_hover then I.refresh_own_survival_hover() end
  local status = Core.Damage.player_barrier_status(state)
  local snapshot = Core.Modifiers.snapshot(state, Core.Spells.get_list(state))
  local signature = table.concat({ status.rdb_physical, status.rdb_magic, status.barrier_current, status.barrier_max, snapshot.unconscious_at,
    snapshot.max_hit_points, snapshot.hit_points, snapshot.armor_type, Core.format_durability_text(snapshot), snapshot.rda, snapshot.rda_crit }, "/")
  if signature == lastSurvivalSignature then return end
  lastSurvivalSignature = signature
  local now = GetTime()
  for _, peer in pairs(survivalPeers) do
    if peer.observedAt and now - peer.observedAt < 60 then
      UI.SendPlayerSurvivalSync(peer.target)
    end
  end
end

local function survival_sender_key(sender, playerName)
  local senderKey = I.normalize_player_name_key(sender)
  local ownKey = I.normalize_player_name_key(I.player_survival_unit_name("player"))
  local declaredKey = I.normalize_player_name_key(playerName)
  -- Un ancien client peut transmettre un nom court. La clé reste celle de l’expéditeur WoW.
  if senderKey and senderKey ~= ownKey and declaredKey and
      (senderKey == declaredKey or senderKey:match("^([^-]+)%-") == declaredKey) then
    return senderKey
  end
end

function UI.SendMJMobSync()
  local channel = get_addon_send_channel()
  if not channel then
    return false
  end

  local mjName = UnitName("player") or "MJ"
  UI.SendMJAnnounce(true)
  local mobs = {}
  local mobTable = I.getState() and I.getState().mj_mobs or {}
  for mobId, mob in pairs(mobTable or {}) do
    mobs[#mobs + 1] = {
      id = tonumber(mobId),
      name = tostring(mob and mob.name or "Mob"),
      isSupport = mob and mob.is_support and true or false,
      npcUnitGuid = mob.npc_unit_guid,
      isActive = I.getState() and tonumber(I.getState().mj_active_mob_id) == tonumber(mobId) or false,
    }
  end
  table.sort(mobs, function(a, b)
    return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
  end)

  local syncId = string.format("%s_SYNC_%d", mjName, math.floor(GetTime() * 1000))
  I.log_mob_sync_debug(string.format(I.l_get("debug_sync_send_begin"), syncId, tostring(channel), #mobs))
  local resetMsg = Core.Protocol and Core.Protocol.build_mj_mob_sync_reset
    and Core.Protocol.build_mj_mob_sync_reset(syncId, mjName, GetTime(), I.getState() and I.getState().mj_active_mob_id or "", #mobs)
    or table.concat({ "MJ_MOB_SYNC_RESET", "1", syncId, mjName, tostring(GetTime()), tostring(I.getState() and I.getState().mj_active_mob_id or ""), tostring(#mobs) }, "|")
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, resetMsg, channel)

  for i = 1, #mobs do
    local mob = mobs[i]
    if not tonumber(mob.id) then
      mob.id = i
    end
    I.log_mob_sync_debug(string.format(I.l_get("debug_sync_send_entry"), syncId, tostring(mob.id or ""), tostring(mob.name or "Mob")))
    local entryMsg = Core.Protocol and Core.Protocol.build_mj_mob_sync_entry
      and Core.Protocol.build_mj_mob_sync_entry(syncId, mjName, mob.id, mob.name, mob.isSupport, mob.isActive, mob.npcUnitGuid)
      or table.concat({ "MJ_MOB_SYNC_ENTRY", "1", syncId, mjName, tostring(mob.id or ""), tostring(mob.name or "Mob"), mob.isSupport and "1" or "0", mob.isActive and "1" or "0" }, "|")
    C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, entryMsg, channel)
  end

  local doneMsg = Core.Protocol and Core.Protocol.build_mj_mob_sync_done
    and Core.Protocol.build_mj_mob_sync_done(syncId, mjName, GetTime(), #mobs)
    or table.concat({ "MJ_MOB_SYNC_DONE", "1", syncId, mjName, tostring(GetTime()), tostring(#mobs) }, "|")
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, doneMsg, channel)
  C_Timer.After(0.25, function()
    C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, doneMsg, channel)
    I.log_mob_sync_debug(string.format(I.l_get("debug_sync_resend"), syncId, #mobs))
  end)
  I.log_mob_sync_debug(string.format(I.l_get("debug_sync_send_end"), syncId, #mobs))
  return true
end

function UI.MaybeAutoRefreshMJMobSync(delaySeconds)
  if not I.getState() or not I.getState().mj_enabled then
    return false
  end

  local mobTable = I.getState().mj_mobs or {}
  if type(mobTable) ~= "table" or next(mobTable) == nil then
    return false
  end

  if not get_addon_send_channel() then
    return false
  end

  local now = GetTime()
  if UI._mjAutoSyncScheduledAt and (now - UI._mjAutoSyncScheduledAt) < 1 then
    return false
  end

  UI._mjAutoSyncScheduledAt = now
  local delay = tonumber(delaySeconds)
  if delay == nil or delay < 0 then
    delay = 0.5
  end

  C_Timer.After(delay, function()
    UI._mjAutoSyncScheduledAt = nil
    if not I.getState() or not I.getState().mj_enabled then
      return
    end
    local refreshedMobTable = I.getState().mj_mobs or {}
    if type(refreshedMobTable) ~= "table" or next(refreshedMobTable) == nil then
      return
    end
    UI.SendMJMobSync()
  end)
  return true
end

local function has_known_mj_in_current_group()
  if I.getState() and I.getState().mj_enabled then
    return true
  end

  local knownMJs = UI.knownMJs
  if type(knownMJs) ~= "table" then
    return false
  end

  local currentPlayer = Ambiguate(UnitName("player") or "", "short")
  local currentGroup = {}

  local function add_group_member(unit)
    if not UnitExists(unit) then
      return
    end
    local name = UnitName(unit)
    if not name or name == "" then
      return
    end
    currentGroup[Ambiguate(name, "short")] = true
  end

  if IsInRaid() then
    for i = 1, (GetNumGroupMembers() or 0) do
      add_group_member("raid" .. tostring(i))
    end
  elseif IsInGroup() then
    add_group_member("player")
    for i = 1, (GetNumSubgroupMembers() or 0) do
      add_group_member("party" .. tostring(i))
    end
  else
    return false
  end

  for mjName in pairs(knownMJs) do
    local shortName = Ambiguate(tostring(mjName or ""), "short")
    if shortName ~= "" and shortName ~= currentPlayer and currentGroup[shortName] then
      return true
    end
  end

  return false
end

UI.HasKnownMJInCurrentGroup = has_known_mj_in_current_group

function UI.ShouldPromptForOffensiveRand(randName, randRole)
  local combatState = I.ensure_combat_state()
  if not (combatState and combatState.active) then
    return false
  end

  local explicitRole = string.lower(tostring(randRole or ""))
  explicitRole = string.gsub(explicitRole, "^%s+", "")
  explicitRole = string.gsub(explicitRole, "%s+$", "")
  if explicitRole == "support" or explicitRole == "sout" or explicitRole == "defensive" then
    return false
  end
  if explicitRole == "offensive" then
    return has_known_mj_in_current_group() or is_synced_mob_list_ready()
  end

  local rawName = Core.Text.normalize_name(randName)
  if rawName == "soutien" or rawName == "support" or rawName == "sout" or rawName == "defense physique" or rawName == "defense magique" or rawName == "esquive" or rawName == "dodge" then
    return false
  end
  return has_known_mj_in_current_group() or is_synced_mob_list_ready()
end


local function get_adjusted_crit_threshold(kind, baseValue)
  local numericBase = tonumber(baseValue)
  if numericBase == nil then
    return nil, 0, nil
  end

  local bonus = 0
  local sourceText = nil
  if UI.Buffs and UI.Buffs.GetCritThresholdBonus then
    local totalBonus, sources = UI.Buffs.GetCritThresholdBonus(kind)
    bonus = tonumber(totalBonus) or 0
    if type(sources) == "table" and #sources > 0 then
      sourceText = table.concat(sources, ", ")
    end
  end

  local adjusted = numericBase - bonus
  if adjusted < 1 then
    adjusted = 1
  end

  return adjusted, bonus, sourceText
end

-- Demandes de rand et d’attaque du MJ
local function send_rand_request_payload(requestId, channel, sender, safeName, reqMin, reqMax, critOff, critDef, mobName, attackerReason, mobSyncId, mobId, isBehindAttack, critOffFailure, comboWithRequestId, comboWithSender, noDodgeAttack, noDefenseAttack, spellData, randDamage, bonusAttack, reduceDefenderCritFailure, doubleAction, actionTarget)
  local msg = nil
  if Core.Protocol and Core.Protocol.build_rand_request then
    msg = Core.Protocol.build_rand_request(requestId, sender, safeName, reqMin, reqMax, GetTime(), critOff, critDef, mobName, attackerReason, mobSyncId, mobId, isBehindAttack, critOffFailure, comboWithRequestId, comboWithSender, noDodgeAttack, noDefenseAttack, randDamage, reduceDefenderCritFailure, doubleAction)
  else
    msg = table.concat({
      "RAND_REQUEST", requestId, sender, safeName,
      tostring(reqMin), tostring(reqMax), tostring(GetTime()),
      tostring(critOff), tostring(critDef), tostring(mobName or ""), string.gsub(tostring(attackerReason or ""), "|", "/"),
      tostring(mobSyncId or ""), tostring(mobId or ""), isBehindAttack and "1" or "0", tostring(tonumber(critOffFailure) or 0),
      tostring(comboWithRequestId or ""), tostring(comboWithSender or ""),
      noDodgeAttack and "1" or "0", noDefenseAttack and "1" or "0"
    }, "|")
  end
  if not msg then I.l_print("damage_send_limit"); return false end
  if spellData then
    UI.SendSpellRequest(requestId, msg, spellData, function()
      if doubleAction ~= nil and UI.MarkDoubleActionSpent then UI.MarkDoubleActionSpent(actionTarget, requestId) end
      UI.MarkCurrentPlayerTurnPlayed()
      local fixed = Core.SpellActions.fixed_attack_defense(spellData.spell)
      if not fixed then I.announce_local_rand_roll(safeName) end
      local context = { book = spellData.profileList, name = spellData.statName, offensive = true,
        targetKey = mobId and "mob:" .. mobId, noRoll = fixed ~= nil }
      if UI.RollPlayerAction then
        local targets = (spellData.spell.targeting or spellData.spell.damageType == "support") and spellData.spell.castTargets
          or mobId and { kind = "mob", id = tostring(mobId), name = mobName, npcUnitGuid = spellData.npcUnitGuid }
        UI.RollPlayerAction(reqMin, reqMax, context, true, targets)
      elseif not fixed then
        if UI.RollWithStatuses then UI.RollWithStatuses(reqMin, reqMax, context)
        else RandomRoll(reqMin, reqMax) end
      end
    end, bonusAttack)
    return
  end
  if bonusAttack and not UI.ReserveResourceBonusAttack(bonusAttack) then return false end
  local mj = UI.GetSpellMJ()
  local resourceMJ = UI.TrackResourceAttack and UI.TrackResourceAttack(requestId, mj, bonusAttack)
  if randDamage then UI.TrackDamageCast(requestId, mj, safeName) end
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, channel)
  if bonusAttack then UI.SettleResourceBonusAttack(bonusAttack, true) end
  if (resourceMJ or randDamage) and UI.SpellSamePlayer(mj, sender) then UI.OnAddonMessage(I.ADDON_CHANNEL, msg, channel, sender) end
  -- WoW ne renvoie pas les messages de groupe à leur auteur. Conserver la demande pour retirer le combo local à sa résolution.
  if mobName and mobName ~= "" then
    remember_recent_mob_attack_request(requestId, sender, mobName, reqMin, reqMax, GetTime(), critOff, critOffFailure, comboWithRequestId)
  end
  return true
end

local function announce_local_rand_roll(randName)
  if not (I.getState() and I.getState().raid_announce) then
    return
  end

  local channel = nil
  if IsInRaid() then
    channel = "RAID"
  elseif IsInGroup() then
    channel = "PARTY"
  end
  if not channel then
    return
  end

  local safeRandName = string.gsub(tostring(randName or ""), "|", "/")
  if safeRandName == "" then
    safeRandName = "attaque"
  end

  SendChatMessage(I.l_get("ui_rand_announce", safeRandName), channel)
end

function UI.SendRandRequest(min, max, randName, randInfo, randRole, mobName, mobId, mobSyncId, isBehindAttack, skipPrompt, bypassTurnGate, comboWithRequestId, comboWithSender, forcedRequestId, noDodgeAttack, noDefenseAttack, spellData, randDamage, rangeChecked)
  if not spellData and UI.CastRageAttack and UI.ActorStatusFlags(Core.Spells.get_list(I.getState())).enraged then
    local kind = UI.StatusRandKind and UI.StatusRandKind(randName)
    if kind == "ATK_PHY" or kind == "ATK_MAG" then UI.CastRageAttack(Core.Spells.get_list(I.getState())); return nil end
  end
  if Core.is_dodge_rand(randName) and UI.CanActorDodge and not UI.CanActorDodge(Core.Spells.get_list(I.getState())) then
    I.l_print("tactic_dodge_blocked"); return nil
  end
  if not spellData and UI.CheckStatusRand and not UI.CheckStatusRand(randName, randRole) then I.l_print("status_cannot_act", tostring(randName)); return nil end
  local channel = get_addon_send_channel()
  if not channel then return end

  local reqMin, reqMax = normalize_network_roll_bounds(min, max)
  if not reqMin or not reqMax then
    return
  end

  local effectiveRole = I.normalize_rand_role(randRole, randName)
  if effectiveRole ~= "offensive" then
    return nil
  end

  local requestId = nil
  local sender = UnitName("player") or "Unknown"
  local forcedId = tostring(forcedRequestId or "")
  if forcedId ~= "" then
    requestId = forcedId
  elseif Core.CombatSession and Core.CombatSession.next_rand_request_id then
    requestId = Core.CombatSession.next_rand_request_id(I.COMBAT_SESSION, sender)
  else
    I.COMBAT_SESSION.mjRequestCounter = (tonumber(I.COMBAT_SESSION.mjRequestCounter) or 0) + 1
    requestId = tostring(sender) .. "_" .. tostring(I.COMBAT_SESSION.mjRequestCounter)
  end
  local critOff = tonumber(I.getState() and I.getState().crit_off_success) or 0
  local critDef = tonumber(I.getState() and I.getState().crit_def_success) or 0
  local critOffFailure = tonumber(I.getState() and I.getState().crit_off_failure_visual) or 0
  critOff = select(1, get_adjusted_crit_threshold("crit_off_success", critOff)) or critOff
  critDef = select(1, get_adjusted_crit_threshold("crit_def_success", critDef)) or critDef
  -- La barre verticale sépare les champs du protocole et ne peut pas figurer dans le nom transmis.
  local safeName = string.gsub(tostring(randName or ""), "|", "/")
  if spellData then safeName = Core.Text.utf8_prefix(safeName, 96) end
  local attackerReason = ""
  local attackerBonus = spellData and spellData.bonus or I.extract_bonus_from_label(randName)
  if UI.Buffs and UI.Buffs.GetBonusSourceText and attackerBonus ~= 0 then
    local sourceText = UI.Buffs.GetBonusSourceText(spellData and spellData.statName or I.strip_bonus_from_rand_name(randName))
    if sourceText and sourceText ~= "" then
      attackerReason = string.format("%s: %s", attackerBonus > 0 and "Bonus" or "Malus", sourceText)
    end
  end

  local cleanMobName = tostring(mobName or "")
  cleanMobName = string.gsub(cleanMobName, "^%s+", "")
  cleanMobName = string.gsub(cleanMobName, "%s+$", "")

  local combatState = I.ensure_combat_state()
  local isCombatActive = combatState and combatState.active and true or false
  randDamage = isCombatActive and Core.Damage.normalize_rand(randDamage) or nil
  if isCombatActive and UI.CheckSpellControl then
    local ability = spellData and spellData.spell or randDamage and { damageTags = randDamage.tags }
    if not ability and effectiveRole == "offensive" then
      local folded = Core.Text.fold_accents(tostring(randName or ""))
      if folded:find("magique", 1, true) then ability = { damageType = "magic" }
      elseif folded:find("physique", 1, true) then ability = { damageType = "physical" } end
    end
    if ability and not spellData then
      if ability.damageType == "physical" then ability.basicPhysical = true end
      if ability.damageType == "magic" then ability.basicMagic = true end
    end
    if ability then
      ability.name = ability.name or tostring(randName or "")
      if not UI.CheckSpellControl(Core.Spells.get_list(I.getState()), ability) then return nil end
    end
  end
  if randDamage then
    if not UI.IsAddonCompatible(UI.GetSpellMJ()) then I.l_print("addon_update_required"); return nil end
    if forcedId == "" then requestId = requestId .. "_" .. tostring(GetServerTime()) end
  end
  if spellData then
    if not isCombatActive then I.l_print("spell_combat_required"); return nil end
    if not UI.GetSpellMJ() then I.l_print("spell_mj_required"); return nil end
    comboWithRequestId, comboWithSender = nil, nil
  end

  local targetedMob, rangeTargets
  if isCombatActive and (not spellData or not spellData.spell.targeting and spellData.spell.damageType ~= "support") then
    local mobs, syncId = UI.GetSpellMobRoster()
    local chosen = mobs and mobs[tonumber(mobId)]
    local targeted = UI.GetTargetedSpellMob()
    if not skipPrompt and cleanMobName == "" and targeted then
      targeted.mobSyncId = syncId
      targetedMob = targeted
    elseif chosen and chosen.npc_unit_guid and (not targeted or targeted.id ~= tostring(mobId)) and not (spellData and spellData.timedCast) then
      I.l_print("mj_npc_attack_target_required"); return nil
    end
    if spellData and (skipPrompt or cleanMobName ~= "" or spellData.spell.range) then
      local target = spellData.timedCast and chosen and {
        kind = "mob", id = tostring(mobId), name = chosen.name,
        npcUnitGuid = chosen.npc_unit_guid or spellData.npcUnitGuid,
      } or targeted
      local expectedId = targetedMob and targetedMob.id or tostring(mobId)
      if spellData.npcUnitGuid and (not target or spellData.npcUnitGuid ~= target.npcUnitGuid) then
        I.l_print("spell_target_changed"); return nil
      end
      if spellData.spell.range and (not target or target.id ~= expectedId) then
        I.l_print("mj_npc_attack_target_required"); return nil
      end
      if target and target.id == expectedId then
        spellData.npcUnitGuid = target.npcUnitGuid
        if not targetedMob then rangeTargets = { target } end
      end
    end
  elseif spellData then
    rangeTargets = spellData.spell.targeting and UI.GetConfiguredSpellRangeTargets(spellData.spell) or spellData.spell.castTargets or {}
  end

  if rangeTargets and not rangeChecked and spellData.spell.range then
    if spellData.awaitingRange then return nil end
    local cast = spellData.timedCast
    spellData.awaitingRange = true
    if cast then cast.awaitingRange = true end
    local checked = UI.CheckSpellRanges(spellData.spell, rangeTargets, nil, function(ok)
      spellData.awaitingRange = nil
      if cast then cast.awaitingRange = nil end
      if ok then
        UI.SendRandRequest(min, max, randName, randInfo, randRole, mobName, mobId, mobSyncId, isBehindAttack,
          skipPrompt, bypassTurnGate, comboWithRequestId, comboWithSender, requestId, noDodgeAttack, noDefenseAttack,
          spellData, randDamage, true)
      end
      if cast and not cast.transferId then UI.SpellTimingFailed(cast) end
    end)
    if checked == nil then return nil end
    spellData.awaitingRange = nil
    if cast then cast.awaitingRange = nil end
    if not checked then return nil end
  end

  if effectiveRole == "offensive" and not skipPrompt and isCombatActive and cleanMobName == "" then
    local syncedState = UI.GetSyncedMobState and UI.GetSyncedMobState() or UI.syncedMobState
    if UI.ShowOffensiveMobPrompt then
      local canUseSyncedList = targetedMob or is_synced_mob_list_ready()
      local canUseKnownMJ = has_known_mj_in_current_group()
      if not canUseSyncedList and not canUseKnownMJ then
        I.l_print("mj_group_required")
        return nil
      end
      if not canUseSyncedList then
        I.l_print("mj_sync_missing")
      end
      UI.ShowOffensiveMobPrompt({
        min = reqMin,
        max = reqMax,
        randName = randName,
        randInfo = randInfo,
        randRole = randRole,
        requestId = requestId,
        spell = spellData,
        targetedMob = targetedMob,
        randDamage = randDamage,
      })
      return nil
    end
  end

  local bonusAttack
  if isCombatActive and (not spellData or spellData.spell.damageType ~= "support") and UI.GetResourceBonusAttack then
    local available = UI.GetResourceBonusAttack()
    if available and available.armed and not available.reserved then bonusAttack = available end
  end
  local actionTarget, doubleAction
  if isCombatActive and not bonusAttack and (not spellData or (spellData.depth or 0) == 0) and UI.CanSpendDoubleAction then
    actionTarget = UI.DoubleActionTarget(mobId, spellData and (spellData.spell.targeting or spellData.spell.damageType == "support") and spellData.spell.castTargets or nil)
    local allowed
    allowed, doubleAction = UI.CanSpendDoubleAction(actionTarget, false,
      spellData and spellData.spell.damageType == "support" and Core.SpellActions.is_personal(spellData.spell.targetMode))
    if not allowed then return nil end
    if doubleAction and not UI.IsAddonCompatible(UI.GetSpellMJ()) then I.l_print("addon_update_required"); return nil end
    if spellData then spellData.doubleActionTarget = doubleAction and actionTarget or nil end
  end
  local isEnemyTurn = combatState.active and I.normalize_combat_side(combatState.side) == "enemy"
  if isEnemyTurn and not bonusAttack and not bypassTurnGate and not (I.getState() and I.getState().mj_enabled) then
    local approvalId = requestId
    UI.pendingTurnGateRequests = UI.pendingTurnGateRequests or {}
    UI.pendingTurnGateRequests[approvalId] = {
      id = approvalId,
      min = reqMin,
      max = reqMax,
      randName = randName,
      randInfo = randInfo,
      randRole = randRole,
      mobName = mobName,
      mobId = mobId,
      mobSyncId = mobSyncId,
      isBehindAttack = isBehindAttack and true or false,
      comboWithRequestId = comboWithRequestId,
      comboWithSender = comboWithSender,
      spell = spellData,
      randDamage = randDamage,
      noDodgeAttack = noDodgeAttack,
      noDefenseAttack = noDefenseAttack,
      createdAt = GetTime(),
    }
    local alertMsg = nil
    if Core.Protocol and Core.Protocol.build_mj_rand_turn_alert then
      alertMsg = Core.Protocol.build_mj_rand_turn_alert(approvalId, sender, safeName, reqMin, reqMax, effectiveRole, GetTime())
    else
      alertMsg = table.concat({
        "MJ_RAND_TURN_ALERT", "1", tostring(approvalId), tostring(sender), tostring(safeName),
        tostring(reqMin), tostring(reqMax), tostring(effectiveRole), tostring(GetTime())
      }, "|")
    end
    C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, alertMsg, channel)
    I.print_resolution_for_local_context(I.l_get("combat_enemy_validation_pending"))
    return nil
  end

  local skipMJRequest = effectiveRole == "offensive" and not isCombatActive and not (I.getState() and I.getState().mj_enabled)
  if not skipMJRequest then
    local sent = send_rand_request_payload(
      requestId,
      channel,
      sender,
      safeName,
      reqMin,
      reqMax,
      critOff,
      critDef,
      tostring(mobName or ""),
      attackerReason,
      mobSyncId,
      mobId,
      isBehindAttack and true or false,
      critOffFailure,
      comboWithRequestId,
      comboWithSender,
      noDodgeAttack and true or false,
      noDefenseAttack and true or false,
      spellData,
      randDamage,
      bonusAttack,
      effectiveRole == "offensive" and Core.LevelPassives
        and Core.LevelPassives.choice(Core.Spells.get_list(I.getState()), 70) == "precision_70",
      doubleAction, actionTarget
    )
    if sent == false then return nil end
    if not spellData and doubleAction ~= nil and UI.MarkDoubleActionSpent then UI.MarkDoubleActionSpent(actionTarget, requestId) end
  end
  if spellData then return nil end
  return requestId
end

function UI.SendMJAttackRequest(targetPlayer, attackType, min, max, mobName, attackCritOff, attackCritDef, isBehindAttack, attackCritOffFailure, preferMobCombo, noDodgeAttack, noDefenseAttack, mobId, spell, vigilanceExclusion)
  local channel = get_addon_send_channel()
  if not channel then return nil end

  local reqMin, reqMax = normalize_network_roll_bounds(min, max)
  if not reqMin or not reqMax then
    return nil
  end

  local target = tostring(targetPlayer or "")
  target = string.gsub(target, "^%s+", "")
  target = string.gsub(target, "%s+$", "")
  if target == "" then return nil end

  local requestId = nil
  if Core.CombatSession and Core.CombatSession.next_attack_request_id then
    requestId = Core.CombatSession.next_attack_request_id(I.COMBAT_SESSION, UnitName("player") or "MJ")
  else
    I.COMBAT_SESSION.mjAttackRequestCounter = (tonumber(I.COMBAT_SESSION.mjAttackRequestCounter) or 0) + 1
    requestId = (UnitName("player") or "MJ") .. "_ATK_" .. I.COMBAT_SESSION.mjAttackRequestCounter
  end
  local mjName = UnitName("player") or "MJ"
  local atkType = normalize_mj_attack_type(attackType)
  local safeMobName = string.gsub(tostring(mobName or ""), "|", "/")
  local state = I.getState()
  local mob = mobId and state.mj_mobs and state.mj_mobs[mobId]
  if mob and UI.CheckSpellControl and not UI.CheckSpellControl(mob, spell or {
      name = safeMobName, damageType = atkType == "ATK_MAG" and "magic" or "physical",
      damageTags = Core.MJ.normalize_attack(mob.attacks and mob.attacks[atkType], atkType).tags }) then return nil end
  local attackerBonus = Core.CombatEffects.mob_bonus(mob, atkType)
  local critOff = Core.CombatEffects.mob_crit(mob, "crit_off_success", tonumber(attackCritOff)) or 0
  local critDef = Core.CombatEffects.mob_crit(mob, "crit_def_success", tonumber(attackCritDef)) or 0
  local critOffFailure = tonumber(attackCritOffFailure) or 0
  local comboWithRequestId = ""
  local comboWithSender = ""

  if preferMobCombo and safeMobName ~= "" then
    local comboCandidate = find_mj_attack_combo_candidate(target, atkType, safeMobName, requestId)
    if comboCandidate and comboCandidate.requestId and comboCandidate.requestId ~= "" then
      comboWithRequestId = tostring(comboCandidate.requestId)
      comboWithSender = tostring(comboCandidate.mjName or mjName)
    end
  end

  local noDodge = noDodgeAttack and true or false
  local noDefense = noDefenseAttack and true or false
  local managed = UI.PrepareMobAttack and UI.PrepareMobAttack(requestId, mobId, atkType, target, spell)
  if managed == false then return nil end

  vigilanceExclusion = vigilanceExclusion or spell and spell.mentalAttack and "mental" or nil
  local msg = nil
  if Core.Protocol and Core.Protocol.build_mj_attack_request then
    msg = Core.Protocol.build_mj_attack_request(requestId, mjName, target, atkType, reqMin, reqMax, GetTime(), critOff, critDef, safeMobName, isBehindAttack, critOffFailure, comboWithRequestId, comboWithSender, noDodge, noDefense, attackerBonus, managed, vigilanceExclusion, mobId)
  else
    msg = table.concat({
      "MJ_ATTACK_REQUEST", requestId, mjName, target, atkType,
      tostring(reqMin), tostring(reqMax), tostring(GetTime()),
      tostring(critOff), tostring(critDef), safeMobName, isBehindAttack and "1" or "0", tostring(critOffFailure), tostring(comboWithRequestId), tostring(comboWithSender), noDodge and "1" or "0", noDefense and "1" or "0"
    }, "|")
  end
  if #msg > 255 then
    if managed then UI.CancelManagedMobAttack(requestId) end
    return nil
  end
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, channel)
  if UI.ObserveVigilanceAttack then UI.ObserveVigilanceAttack(Core.Protocol.parse_message(msg), mjName) end
  if UI.ObserveLevelInterventionAttack then
    UI.ObserveLevelInterventionAttack(Core.Protocol.parse_message(msg), mjName)
  end
  if managed and UI.SpellSamePlayer(target, mjName) then UI.OnAddonMessage(I.ADDON_CHANNEL, msg, channel, mjName) end
  remember_recent_mj_attack_request(requestId, mjName, target, atkType, safeMobName, reqMin, reqMax, GetTime(), critOff, critOffFailure, attackerBonus, managed)
  I.record_action_history({
    kind = "mj_attack_request",
    actor = mjName,
    target = target,
    mobName = safeMobName,
    attackType = atkType,
    min = reqMin,
    max = reqMax,
    isBehindAttack = isBehindAttack and true or false,
    replay = {
      kind = "mj_attack_request",
      target = target,
      attackType = atkType,
      min = reqMin,
      max = reqMax,
      mobName = safeMobName,
      mobId = mobId,
      spell = spell,
      critOff = attackCritOff,
      critDef = attackCritDef,
      critOffFailure = critOffFailure,
      isBehindAttack = isBehindAttack and true or false,
      comboWithRequestId = comboWithRequestId,
      comboWithSender = comboWithSender,
      preferMobCombo = preferMobCombo and true or false,
      noDodgeAttack = noDodge,
      noDefenseAttack = noDefense,
      vigilanceExclusion = vigilanceExclusion,
    },
  })
  return requestId
end

-- Réception des messages du groupe
function UI.OnAddonMessage(prefix, message, channel, sender, spellContext)
  if (prefix ~= I.ADDON_CHANNEL and prefix ~= I.LEGACY_ADDON_CHANNEL) or not message then return end
  if prefix == I.ADDON_CHANNEL and UI.HandleSpellMessage and UI.HandleSpellMessage(message, channel, sender) then return end

  local parsed = nil
  if Core.Protocol and Core.Protocol.parse_message then
    parsed = Core.Protocol.parse_message(message)
  end
  if not parsed then
    return
  end

  local msgType = parsed.type
  if prefix == I.ADDON_CHANNEL and UI.HandleMovementMarkerMessage
      and UI.HandleMovementMarkerMessage(parsed, channel, sender) then return end

  if msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_ANNOUNCE) or "MJ_ANNOUNCE") then
    local mjName = parsed.playerName
    if UI.MarkSpellSupport then UI.MarkSpellSupport(sender, parsed.isEnabled and parsed.supportsSpells, parsed.spellVersion, parsed.spellTargeting) end
    if mjName and mjName ~= "" then
      if parsed.isEnabled == false then
        if type(UI.knownMJs) == "table" then
          UI.knownMJs[mjName] = nil
        end
      elseif Core.CombatSession and Core.CombatSession.add_known_mj then
        Core.CombatSession.add_known_mj(I.COMBAT_SESSION, mjName, GetTime())
      else
        UI.knownMJs[mjName] = GetTime()
      end
    end

  elseif msgType == Core.Protocol.TYPES.PLAYER_VISUAL_REFRESH then
    local unit = UI.SpellGroupUnit(sender)
    if not unit then return end
    local combat = UI.GetCombatState()
    local peer = UI.spellTransfers.capabilities[UnitGUID(unit)]
    local authorized = combat.active and UI.IsSpellMJPeer(sender)
      or not combat.active and peer and peer.mj
    if not authorized or GetTime() - lastVisualRefreshRequest < 2 then return end
    lastVisualRefreshRequest = GetTime()
    if UI.RefreshPlayerVisuals then UI.RefreshPlayerVisuals() end
    if UI.SendPlayerSurvivalSync then UI.SendPlayerSurvivalSync(sender, true) end

  elseif msgType == Core.Protocol.TYPES.PLAYER_SURVIVAL_REQUEST or msgType == Core.Protocol.TYPES.PLAYER_SURVIVAL_RDB_REQUEST then
    if channel ~= "WHISPER" then return end
    local key = survival_sender_key(sender, parsed.playerName)
    if not key then return end
    local now = GetTime()
    local peer = survivalPeers[key] or {}
    if not parsed.typedRdb and peer.typedRequestAt == parsed.timestamp then return end
    if peer.observedAt and now - peer.observedAt < 1 and (peer.typedRdb or not parsed.typedRdb) then return end
    peer.includeMaximum = parsed.includeMaximum
    peer.reportsVersion = parsed.publicVersion ~= nil
    peer.typedRdb = parsed.typedRdb
    peer.typedRequestAt = parsed.typedRdb and parsed.timestamp or nil
    survivalPeers[key] = peer
    if UI.SendPlayerSurvivalSync(sender) then peer.observedAt, peer.target = now, sender end

  elseif msgType == Core.Protocol.TYPES.PLAYER_SURVIVAL_SYNC then
    if not survival_sender_key(sender, parsed.playerName) then return end
    if parsed.barrier and parsed.barrier.rdb_physical and channel ~= "WHISPER" then return end
    I.cache_player_survival(sender, {
      hit_points = parsed.hitPoints,
      max_hit_points = parsed.maxHitPoints,
      unconscious_at = parsed.unconsciousAt,
      armor_type = parsed.armorType,
      durability_current = parsed.durabilityCurrent,
      durability_max = parsed.durabilityMax,
      durability_infinite = parsed.durabilityInfinite,
      rda = parsed.rda,
      rda_crit = parsed.rdaCrit,
      barrier = parsed.barrier,
      display_name = parsed.displayName,
      public_version = parsed.publicVersion,
    }, GetTime())
    I.refresh_player_survival_hover()
    if UI.NotifyCombatModalRefresh then UI.NotifyCombatModalRefresh() end

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.RAND_REQUEST) or "RAND_REQUEST") then
    local requestId = parsed.requestId
    local reqSender = parsed.sender
    local reqName  = parsed.randName
    local reqMin   = parsed.min
    local reqMax   = parsed.max
    local reqCritOff = parsed.attackerCritOff
    local reqCritDef = parsed.attackerCritDef
    local reqCritOffFailure = parsed.attackerCritOffFailure
    local mobName = parsed.mobName or ""
    local attackerReason = parsed.attackerReason or ""

    reqMin, reqMax = normalize_network_roll_bounds(reqMin, reqMax)
    if not requestId or not reqSender or not reqMin or not reqMax then return end
    if not spellContext and UI.pendingMJRequests[requestId] and UI.pendingMJRequests[requestId].spell then return end

    if not spellContext and mobName and mobName ~= "" then
      remember_recent_mob_attack_request(
        requestId,
        reqSender,
        mobName,
        reqMin,
        reqMax,
        parsed.timestamp,
        reqCritOff,
        reqCritOffFailure,
        parsed.comboWithRequestId
      )
      -- Actualiser le bouton du joueur pour lier le prochain combo au dernier maillon encore en attente.
      if UI.OFFENSIVE_MOB_MODAL and UI.OFFENSIVE_MOB_MODAL:IsShown() and UI.OFFENSIVE_MOB_MODAL.RefreshComboOffer then
        UI.OFFENSIVE_MOB_MODAL.RefreshComboOffer()
      end
    end

    if not I.getState() or not I.getState().mj_enabled then return end

    local damageCombatId
    if parsed.randDamage then
      if spellContext or not UI.SpellSamePlayer(sender, reqSender) then return end
      damageCombatId = UI.RegisterRandDamageRequest(requestId)
      if not damageCombatId then return end
    end

    local selectedMobId = resolve_pending_request_selected_mob_id(I.getState(), parsed.mobId, mobName)
    local selectedMob = selectedMobId and I.getState().mj_mobs[selectedMobId]
    local pendingRequest = {
      id       = requestId,
      sender   = reqSender,
      randName = reqName,
      min      = reqMin,
      max      = reqMax,
      attackerCritOff = reqCritOff,
      attackerCritDef = reqCritDef,
      attackerCritOffFailure = reqCritOffFailure,
      reduceDefenderCritFailure = parsed.reduceDefenderCritFailure == true and UI.SpellSamePlayer(sender, reqSender),
      attackerReason = attackerReason,
      time     = GetTime(),
      mobName  = mobName,
      mobSyncId = parsed.mobSyncId or "",
      mobId = parsed.mobId,
      isBehindAttack = parsed.isBehindAttack and true or false,
      comboWithRequestId = tostring(parsed.comboWithRequestId or ""),
      comboWithSender = tostring(parsed.comboWithSender or ""),
      noDodgeAttack = parsed.noDodgeAttack and true or false,
      noDefenseAttack = parsed.noDefenseAttack and true or false,
      selectedMobId = selectedMobId,
      npcTargetGuid = parsed.mobId and selectedMob and selectedMob.npc_guid,
      doubleAction = UI.SpellSamePlayer(sender, reqSender) and parsed.doubleAction or nil,
      spell = spellContext and spellContext.spell,
      spellBonus = spellContext and spellContext.bonus,
      randDamage = parsed.randDamage,
      damageCombatId = damageCombatId,
    }

    local comboTargetId = tostring(pendingRequest.comboWithRequestId or "")
    pendingRequest.comboAncestors = {}
    if comboTargetId ~= "" and comboTargetId ~= tostring(requestId or "") then
      local comboRequest = UI.pendingMJRequests[comboTargetId]
      local comboResolution = UI.pendingResolutions and UI.pendingResolutions[comboTargetId] or nil
      -- Si une demande plus récente contient déjà la cible directe dans ses ancêtres, prolonger cette demande.
      local absorbedTargetId = comboTargetId
      if type(comboRequest) ~= "table" then
        for otherId, otherReq in pairs(UI.pendingMJRequests) do
          if type(otherReq) == "table" and type(otherReq.comboAncestors) == "table" then
            for ai = 1, #otherReq.comboAncestors do
              local anc = otherReq.comboAncestors[ai]
              if anc and tostring(anc.requestId or "") == comboTargetId then
                comboRequest = otherReq
                absorbedTargetId = tostring(otherId)
                comboResolution = UI.pendingResolutions and UI.pendingResolutions[absorbedTargetId] or nil
                break
              end
            end
          end
          if type(comboRequest) == "table" then break end
        end
      end
      if type(comboRequest) == "table" and not comboRequest.spell then
        -- Recopier la chaîne depuis l’ancêtre direct même si son jet est déjà connu.
        local capturedRoll = nil
        if type(comboResolution) == "table" and comboResolution.attackerRoll and comboResolution.attackerRoll.roll then
          capturedRoll = tonumber(comboResolution.attackerRoll.roll)
        end
        pendingRequest.comboAncestors[#pendingRequest.comboAncestors + 1] = {
          requestId = absorbedTargetId,
          attackerBonus = I.extract_bonus_from_label(comboRequest.randName),
          sender = tostring(comboRequest.sender or ""),
          min = tonumber(comboRequest.min),
          max = tonumber(comboRequest.max),
          time = tonumber(comboRequest.time),
          attackerCritOff = tonumber(comboRequest.attackerCritOff),
          attackerCritOffFailure = tonumber(comboRequest.attackerCritOffFailure) or 0,
          attackerRoll = capturedRoll,
          randName = comboRequest.randName,
          randDamage = comboRequest.randDamage,
          damageCombatId = comboRequest.damageCombatId,
        }
        if type(comboRequest.comboAncestors) == "table" then
          for i = 1, #comboRequest.comboAncestors do
            pendingRequest.comboAncestors[#pendingRequest.comboAncestors + 1] = comboRequest.comboAncestors[i]
          end
        end
        -- Les champs historiques permettent de retrouver le jet du premier ancêtre.
        pendingRequest.comboAttackerCritOff = tonumber(comboRequest.attackerCritOff)
        pendingRequest.comboAttackerCritOffFailure = tonumber(comboRequest.attackerCritOffFailure) or 0
        pendingRequest.comboAttackerMin = tonumber(comboRequest.min)
        pendingRequest.comboAttackerMax = tonumber(comboRequest.max)
        pendingRequest.comboAttackerTime = tonumber(comboRequest.time)
        if pendingRequest.comboWithSender == "" then
          pendingRequest.comboWithSender = tostring(comboRequest.sender or "")
        end
        -- La nouvelle demande remplace la précédente dans la file du MJ. Ses ancêtres conservent leurs jets.
        UI.pendingMJRequests[absorbedTargetId] = nil
        if UI.pendingResolutions then
          UI.pendingResolutions[absorbedTargetId] = nil
        end
      end
    end

    UI.pendingMJRequests[requestId] = pendingRequest

    I.record_action_history({
      kind = "rand_request",
      actor = reqSender,
      target = UnitName("player") or "MJ",
      randName = reqName,
      min = reqMin,
      max = reqMax,
      mobName = mobName,
      isBehindAttack = parsed.isBehindAttack and true or false,
      replay = {
        kind = "rand_request",
        sender = reqSender,
        randName = reqName,
        min = reqMin,
        max = reqMax,
        attackerCritOff = reqCritOff,
        attackerCritDef = reqCritDef,
        attackerCritOffFailure = reqCritOffFailure,
        attackerReason = attackerReason,
        spell = spellContext and Core.Spells.normalize(spellContext.spell),
        spellBonus = spellContext and spellContext.bonus,
        randDamage = parsed.randDamage,
        damageCombatId = damageCombatId,
        mobName = mobName,
        mobSyncId = parsed.mobSyncId or "",
        mobId = parsed.mobId,
        isBehindAttack = parsed.isBehindAttack and true or false,
        comboWithRequestId = tostring(parsed.comboWithRequestId or ""),
        comboWithSender = tostring(parsed.comboWithSender or ""),
      },
    })

    if UI.ShowMJNotification and not (spellContext and (spellContext.spell.targeting or spellContext.spell.damageType == "support"
        or Core.SpellActions.fixed_attack_defense(spellContext.spell))) then
      UI.ShowMJNotification(requestId)
    end

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.RAND_RESOLVE) or "RAND_RESOLVE") then
    -- Une défense précédente du MJ ne doit pas servir de jet à une attaque reçue avant son propre rand.
    if Core.Text.player_names_equal(parsed.sender, sender) then
      for _, entry in ipairs(UI.rollBuffer or {}) do
        if not entry.playerAttackRequestId and Core.Text.player_names_equal(entry.roller, sender) then
          entry.mjDefenseResolved = true
        end
      end
    end
    local resolvedRequestId = tostring(parsed.requestId or "")
    if resolvedRequestId ~= "" and type(UI.recentMobAttackRequests) == "table" then
      -- Une résolution termine tout le combo sur le mob. Retirer aussi les demandes qui partagent sa clé.
      local resolvedEntry = UI.recentMobAttackRequests[resolvedRequestId]
      local resolvedMobKey = type(resolvedEntry) == "table" and tostring(resolvedEntry.mobKey or "") or ""

      -- Suivre les liens directs du combo si la clé du mob est absente.
      local toClear = { resolvedRequestId }
      local guard = 0
      while #toClear > 0 and guard < 32 do
        guard = guard + 1
        local currentId = table.remove(toClear)
        local entry = UI.recentMobAttackRequests[currentId]
        UI.recentMobAttackRequests[currentId] = nil
        if type(entry) == "table" then
          if resolvedMobKey == "" then
            resolvedMobKey = tostring(entry.mobKey or "")
          end
          local parentId = tostring(entry.comboWithRequestId or "")
          if parentId ~= "" and UI.recentMobAttackRequests[parentId] then
            toClear[#toClear + 1] = parentId
          end
        end
      end

      -- La clé du mob permet aussi de retirer les descendants et les demandes arrivées dans le désordre.
      if resolvedMobKey ~= "" then
        for reqId, entry in pairs(UI.recentMobAttackRequests) do
          if type(entry) == "table" and tostring(entry.mobKey or "") == resolvedMobKey then
            UI.recentMobAttackRequests[reqId] = nil
          end
        end
      end
    end
    if UI.OFFENSIVE_MOB_MODAL and UI.OFFENSIVE_MOB_MODAL:IsShown() and UI.OFFENSIVE_MOB_MODAL.RefreshComboOffer then
      UI.OFFENSIVE_MOB_MODAL.RefreshComboOffer()
    end
    local resultText = parsed.resultText
    if resultText and resultText ~= "" then
      I.print_resolution_for_local_context(resultText)
    end

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_ATTACK_REQUEST) or "MJ_ATTACK_REQUEST") then
    local requestId = parsed.requestId
    local mjName    = parsed.mjName
    local target    = parsed.target
    local attackType = normalize_mj_attack_type(parsed.attackType)
    local reqMin    = parsed.min
    local reqMax    = parsed.max
    local reqCritOff = parsed.attackerCritOff
    local reqCritDef = parsed.attackerCritDef
    local reqCritOffFailure = parsed.attackerCritOffFailure
    local mobName = parsed.mobName or ""

    reqMin, reqMax = normalize_network_roll_bounds(reqMin, reqMax)
    if not requestId or not mjName or not reqMin or not reqMax then return end
    if parsed.managedMobAttack and (not UI.GetCombatState().active or not UI.IsSpellMJPeer(sender) or not UI.SpellSamePlayer(mjName, sender)) then return end

    if prefix == I.ADDON_CHANNEL and (channel == "RAID" or channel == "PARTY") and UI.ObserveLevelInterventionAttack then
      UI.ObserveLevelInterventionAttack(parsed, sender)
    end
    if prefix == I.ADDON_CHANNEL and (channel == "RAID" or channel == "PARTY") and UI.ObserveVigilanceAttack then
      UI.ObserveVigilanceAttack(parsed, sender)
    end
    if UI.completedPlayerDefenses[requestId] ~= nil then return end
    if mobName and mobName ~= "" then
      remember_recent_mj_attack_request(requestId, mjName, target, attackType, mobName, reqMin, reqMax, parsed.timestamp, reqCritOff, reqCritOffFailure, parsed.attackerBonus, parsed.managedMobAttack)
    end

    local myName = UnitName("player") or ""
    local myShort = Ambiguate(myName, "short")
    local targetShort = Ambiguate(tostring(target or ""), "short")
    if targetShort ~= "" and targetShort ~= myShort then
      return
    end

    if UI.pendingPlayerDefenseRequests[requestId] then
      if UI.ShowPlayerDefensePrompt then UI.ShowPlayerDefensePrompt(requestId) end
      return
    end
    UI.playerDefenseRequestSequence = (UI.playerDefenseRequestSequence or 0) + 1
    local currentCombat = UI.GetCombatState()
    UI.pendingPlayerDefenseRequests[requestId] = {
      id = requestId,
      sequence = UI.playerDefenseRequestSequence,
      defenseCombatId = currentCombat.active and tostring(currentCombat.combatId or "") or nil,
      attacker = mjName,
      target = target,
      attackType = attackType,
      attackerBonus = parsed.attackerBonus,
      managedMobAttack = parsed.managedMobAttack,
      mobAttackCombatId = parsed.managedMobAttack and tostring(UI.GetCombatState().combatId or ""),
      mobId = parsed.mobId,
      min = reqMin,
      max = reqMax,
      attackerCritOff = reqCritOff,
      attackerCritDef = reqCritDef,
      attackerCritOffFailure = reqCritOffFailure,
      mobName = mobName,
      isBehindAttack = parsed.isBehindAttack and true or false,
      comboWithRequestId = tostring(parsed.comboWithRequestId or ""),
      comboWithSender = tostring(parsed.comboWithSender or ""),
      noDodgeAttack = parsed.noDodgeAttack and true or false,
      noDefenseAttack = parsed.noDefenseAttack and true or false,
      time = GetTime(),
    }
    Core.CombatSession.claim_player_attack_roll(I.COMBAT_SESSION, requestId, function(name) return Ambiguate(name, "short") end)

    if UI.BeginVigilanceDefense then UI.BeginVigilanceDefense(UI.pendingPlayerDefenseRequests[requestId]) end
    if UI.ShowPlayerDefensePrompt then
      UI.ShowPlayerDefensePrompt(requestId)
    end

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_MOB_SYNC_RESET) or "MJ_MOB_SYNC_RESET") then
    if not UI.SpellGroupUnit(sender) or not UI.SpellSamePlayer(sender, parsed.sender) then return end
    I.log_mob_sync_debug(string.format(
      I.l_get("debug_sync_receive_begin"),
      tostring(parsed.syncId or ""),
      tostring(parsed.sender or ""),
      tostring(parsed.expectedCount or "")
    ))
    reset_synced_mob_state(parsed.syncId, parsed.sender, parsed.timestamp, parsed.activeMobId, parsed.expectedCount)

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_MOB_SYNC_ENTRY) or "MJ_MOB_SYNC_ENTRY") then
    if not UI.SpellGroupUnit(sender) or not UI.SpellSamePlayer(sender, parsed.sender) then return end
    I.log_mob_sync_debug(string.format(
      I.l_get("debug_sync_receive_entry"),
      tostring(parsed.syncId or ""),
      tostring(parsed.sender or ""),
      tostring(parsed.mobId or ""),
      tostring(parsed.mobName or "")
    ))
    add_synced_mob_entry(parsed.syncId, parsed.sender, parsed.mobId, parsed.mobName, parsed.isSupport, parsed.isActive, parsed.npcUnitGuid)

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_MOB_SYNC_DONE) or "MJ_MOB_SYNC_DONE") then
    if not UI.SpellGroupUnit(sender) or not UI.SpellSamePlayer(sender, parsed.sender) then return end
    I.log_mob_sync_debug(string.format(
      I.l_get("debug_sync_receive_end"),
      tostring(parsed.syncId or ""),
      tostring(parsed.sender or ""),
      tostring(parsed.receivedCount or "")
    ))
    finalize_synced_mob_state(parsed.syncId, parsed.sender, parsed.timestamp, parsed.receivedCount)

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_ATTACK_RESOLVE) or "MJ_ATTACK_RESOLVE") then
    local resultText = parsed.resultText
    if resultText and resultText ~= "" then
      I.print_resolution_for_local_context(resultText)
      I.record_action_history({
        kind = "mj_attack_result",
        actor = parsed.sender,
        resultText = resultText,
      })
    end

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_COMBAT_BANNER) or "MJ_COMBAT_BANNER") then
    local senderName = tostring(parsed.sender or sender or "MJ")
    local currentCombat = UI.GetCombatState()
    if not Core.Text.player_names_equal(senderName, sender)
        or currentCombat.active and not Core.Text.player_names_equal(currentCombat.startedBy, sender) then return end
    if parsed.action ~= "start" and (not currentCombat.active
        or parsed.combatId and parsed.combatId ~= "" and parsed.combatId ~= currentCombat.combatId) then return end
    if parsed.action ~= "start" and parsed.action ~= "next" and parsed.action ~= "stop" then return end
    if not parsed.round or parsed.round < 1 or parsed.round ~= math.floor(parsed.round)
        or parsed.side ~= "ally" and parsed.side ~= "enemy" then return end
    if currentCombat.active and parsed.combatId == currentCombat.combatId then
      if parsed.action == "start" then return end
      local startSide = currentCombat.startSide
      local incomingPhase = (parsed.round - 1) * 2 + (parsed.side == startSide and 0 or 1)
      local currentPhase = (currentCombat.round - 1) * 2 + (currentCombat.side == startSide and 0 or 1)
      if incomingPhase < currentPhase or parsed.action == "next" and incomingPhase == currentPhase then return end
    end
    local myName = UnitName("player") or ""
    local parsedTs = tonumber(parsed.timestamp)
    if senderName ~= "" and myName ~= "" and Ambiguate(senderName, "short") == Ambiguate(myName, "short") then
      if parsedTs and I.get_last_combat_banner_time() and math.abs(parsedTs - I.get_last_combat_banner_time()) < 0.01 then
        return
      end
    end

    I.apply_combat_banner_update(
      tostring(parsed.action or "next"),
      senderName,
      tonumber(parsed.round) or 1,
      tostring(parsed.side or "enemy"),
      parsed.timestamp,
      parsed.playStartSound and true or false,
      parsed.turnDuration,
      parsed.movementYards,
      parsed.combatId,
      parsed.spellRanges
    )

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_COMBAT_SETTINGS) or "MJ_COMBAT_SETTINGS") then
    local state = I.ensure_combat_state()
    if state.active and Core.Text.player_names_equal(parsed.sender, sender)
        and I.normalize_player_name_key(sender) == I.normalize_player_name_key(state.startedBy) then
      if parsed.combatId and parsed.combatId ~= state.combatId then return end
      UI.ApplyCombatSpellRanges(parsed.combatId, parsed.timestamp, parsed.spellRanges)
      state.turnDuration = math.max(1, math.min(999, tonumber(parsed.turnDuration) or 6))
      state.movementYards = Core.Movement.clamp_yards(parsed.movementYards)
      if UI.RefreshMovementBudget then UI.RefreshMovementBudget() end
      UI.NotifyCombatModalRefresh()
    end

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_COMBAT_PLAYERS_SYNC) or "MJ_COMBAT_PLAYERS_SYNC") then
    local state = I.ensure_combat_state()
    if not Core.Text.player_names_equal(parsed.sender, sender)
        or state.active and not Core.Text.player_names_equal(state.startedBy, sender) then return end
    local csv = parsed.playersCsv
    if parsed.version == "2" then
      local part, count = parsed.part, parsed.count
      if not part or not count or part ~= math.floor(part) or count ~= math.floor(count) or part < 1 or part > count or count > 40
          or type(parsed.syncId) ~= "string" or #parsed.syncId > 40 or not parsed.syncId:match("^%d+%-%d+$")
          or not Core.Text.player_names_equal(parsed.sender, sender)
          or state.active and (not Core.Text.player_names_equal(state.startedBy, sender) or parsed.combatId ~= state.combatId) then return end
      local batch = playerSyncBatch
      if not batch or batch.id ~= parsed.syncId or batch.sender ~= sender or batch.combatId ~= parsed.combatId or GetTime() - batch.at > 10 then
        batch = { id = parsed.syncId, sender = sender, combatId = parsed.combatId, parts = {}, count = count, received = 0, at = GetTime() }
        playerSyncBatch = batch
      end
      if batch.count ~= count or batch.parts[part] then return end
      batch.parts[part], batch.received = csv, batch.received + 1
      if batch.received < count then return end
      csv = table.concat(batch.parts, ",")
    end
    state.trackedPlayers = I.split_csv_names(csv)
    UI.NotifyCombatModalRefresh()

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_PLAYER_TURN_PLAYED) or "MJ_PLAYER_TURN_PLAYED") then
    I.mark_combat_player_played(parsed.playerName or sender, parsed.round, parsed.side)
    UI.NotifyCombatModalRefresh()

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_PLAYER_MOVEMENT) or "MJ_PLAYER_MOVEMENT") then
    local playerName = parsed.playerName or sender
    local key = I.normalize_player_name_key(playerName)
    if key then
      UI.playerMovementStates = UI.playerMovementStates or {}
      UI.playerMovementStates[key] = {
        player_name = tostring(playerName or key),
        remainingPercent = tonumber(parsed.remainingPercent) or 0,
        budgetPercent = tonumber(parsed.budgetPercent) or 100,
        rolled = parsed.rolled and true or false,
        exceeded = parsed.exceeded and true or false,
        round = tonumber(parsed.round) or 0,
        side = tostring(parsed.side or "enemy"),
        timestamp = tonumber(parsed.timestamp) or GetTime(),
      }
      UI.NotifyCombatModalRefresh()
    end

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_PLAYER_MOVEMENT_ALERT) or "MJ_PLAYER_MOVEMENT_ALERT") then
    if not I.getState() or not I.getState().mj_enabled then
      return
    end
    local playerName = tostring(parsed.playerName or sender or I.l_get("shell_player_mode"))
    local displayName = (I.get_display_name_for and I.get_display_name_for(playerName)) or playerName
    local sideLabel = I.get_combat_side_label(parsed.side)
    local alertText = string.format(
      I.l_get("mj_movement_alert"),
      displayName,
      tonumber(parsed.movedPercent) or 0,
      tonumber(parsed.budgetPercent) or 100,
      tonumber(parsed.round) or 0,
      sideLabel
    )
    if parsed.movedYards and parsed.allowedYards then
      alertText = string.format(I.l_get("marker_movement_alert"), displayName,
        parsed.movedYards, parsed.allowedYards, tonumber(parsed.round) or 0, sideLabel)
    end
    I.print_resolution_for_local_context(alertText)
    I.push_combat_history_event("movement_alert", alertText, {
      actor = playerName,
      round = parsed.round,
      side = parsed.side,
    })

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_RAND_TURN_ALERT) or "MJ_RAND_TURN_ALERT") then
    if not I.getState() or not I.getState().mj_enabled then
      return
    end
    local approvalId = tostring(parsed.approvalId or "")
    if approvalId == "" then
      return
    end
    UI.pendingMJRequests[approvalId] = {
      id = approvalId,
      kind = "turn_gate",
      sender = tostring(parsed.sender or sender or "Player"),
      randName = tostring(parsed.randName or "Rand"),
      min = tonumber(parsed.min) or 1,
      max = tonumber(parsed.max) or 100,
      randRole = tostring(parsed.randRole or "offensive"),
      time = GetTime(),
    }
    if UI.ShowMJNotification then
      UI.ShowMJNotification(approvalId)
    end

  elseif msgType == ((Core.Protocol and Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_RAND_TURN_DECISION) or "MJ_RAND_TURN_DECISION") then
    local approvalId = tostring(parsed.approvalId or "")
    if approvalId == "" then
      return
    end
    local pending = UI.pendingTurnGateRequests and UI.pendingTurnGateRequests[approvalId]
    if not pending then
      return
    end
    local combat = UI.GetCombatState()
    if not combat.active or not Core.Text.player_names_equal(parsed.mjName, sender)
        or not Core.Text.player_names_equal(combat.startedBy, sender) then return end
    if (pending.spell or pending.randDamage) and not UI.IsSpellMJPeer(sender) then return end
    UI.pendingTurnGateRequests[approvalId] = nil
    if not parsed.approved then
      I.print_resolution_for_local_context(I.l_get("combat_validation_refused"))
      return
    end

    local requestId = UI.SendRandRequest(
      pending.min,
      pending.max,
      pending.randName,
      pending.randInfo,
      pending.randRole,
      pending.mobName,
      pending.mobId,
      pending.mobSyncId,
      pending.isBehindAttack,
      true,
      true,
      pending.comboWithRequestId,
      pending.comboWithSender,
      approvalId,
      pending.noDodgeAttack,
      pending.noDefenseAttack,
      pending.spell,
      pending.randDamage
    )
    if requestId then
      UI.MarkCurrentPlayerTurnPlayed()
      announce_local_rand_roll(pending.randName)
      local context = { name = pending.randName, offensive = true, targetKey = pending.mobId and "mob:" .. pending.mobId }
      if UI.RollPlayerAction then
        UI.RollPlayerAction(pending.min, pending.max, context, true,
          pending.mobId and { kind = "mob", id = tostring(pending.mobId), name = pending.mobName })
      elseif UI.RollWithStatuses then UI.RollWithStatuses(pending.min, pending.max, context)
      else RandomRoll(pending.min, pending.max) end
    end
  end
end

-- -----------------------------------------------------------------------------
-- Accès des autres modules aux données du groupe
-- -----------------------------------------------------------------------------

I.announce_local_rand_roll = announce_local_rand_roll

I.get_addon_send_channel = get_addon_send_channel

I.get_adjusted_crit_threshold = get_adjusted_crit_threshold

I.is_synced_mob_list_ready = is_synced_mob_list_ready

I.resolve_pending_request_selected_mob_id = resolve_pending_request_selected_mob_id
