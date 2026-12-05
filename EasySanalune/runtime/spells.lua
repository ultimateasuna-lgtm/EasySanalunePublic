local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, D, R = UI._internals, Core.Spells, Core.Damage, Core.Resources
local L = _G.EasySanaluneLocale.get
local N = { serial = 0, incoming = {}, outgoing = {}, completed = {}, capabilities = {}, casts = {}, results = {}, finished = {} }
UI.spellTransfers = N
local MAX_BYTES, MAX_PARTS, TTL = 20000, 120, 90
local asterisms = {
  { "balance", "medium", "asterism_balance" }, { "arrow", "medium", "asterism_arrow" },
  { "tower", "medium", "asterism_tower" }, { "spear", "short", "asterism_all_enemies" },
  { "trunk", "short", "asterism_all_allies" }, { "ewer", "medium", "asterism_everyone" },
}
local asterismPrompt
local peacefulAsterisms = setmetatable({}, { __mode = "k" })

local function group_unit(name, allowSolo)
  if not (IsInGroup() or allowSolo) or type(name) ~= "string" or name == "" then return nil end
  local short, namedRealm = name:match("^([^%-]+)%-(.+)$")
  local units = IsInRaid() and {} or { "player" }
  local prefix = IsInRaid() and "raid" or "party"
  local count = IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
  for index = 1, count do units[#units + 1] = prefix .. index end
  local match
  for _, unit in ipairs(units) do
    local member, realm = UnitFullName(unit)
    if member and UnitIsConnected(unit) then
      local matches = name == member
      if short == member then
        if not realm or realm == "" then realm = GetRealmName() end
        matches = realm and realm:gsub("[%s%-']", ""):lower() == namedRealm:gsub("[%s%-']", ""):lower()
      end
      if matches then
        if match then return nil end
        match = unit
      end
    end
  end
  return match
end

local function same_player(a, b)
  local unit = group_unit(a)
  return unit and unit == group_unit(b)
end

local combatWasActive, peacefulSince, peacefulEpoch = false, 0, 0

function UI.SpellPeacefulUnit(name)
  -- L'appartenance au groupe fait foi même si le client affiche une faction adverse.
  return group_unit(name, true)
end

function UI.SyncPeacefulSpellPhase(combat)
  if combat.active ~= combatWasActive then
    N.peacefulRoll = nil
    wipe(peacefulAsterisms)
    if asterismPrompt and asterismPrompt.peaceful then asterismPrompt:Hide() end
    peacefulSince, peacefulEpoch = GetServerTime(), peacefulEpoch + 1
    combatWasActive = combat.active
  end
end

function UI.GetPeacefulSpellEpoch() return peacefulEpoch end

function UI.SpellPeacefulPhase(record)
  if UI.GetCombatState().active or record.mj and not UI.SpellPeacefulUnit(record.mj) then return false end
  if record.epoch ~= nil then return record.epoch == peacefulEpoch end
  return record.stamp and record.stamp > peacefulSince
end

function UI.IsPeacefulSpell(spell)
  local A = Core.SpellActions
  local mode, targeting = spell.targetMode, spell.targeting
  if spell.kind ~= "active" or spell.damageType ~= "support" or S.is_builtin(spell) or D.spell_has_damage(spell) then return false end
  if targeting then
    local filter = targeting.filter
    if filter == "enemies" or filter == "everyone" then return false end
  elseif not A.is_personal(mode) and mode ~= "ally" and mode ~= "all_allies" and mode ~= "random_ally" and mode ~= "none" then return false end
  local beneficial = not targeting and mode == "asterism_draw"
  for _, outcome in ipairs(S.OUTCOMES) do
    local action = spell.actions[outcome]
    if not A.peaceful(action) then return false end
    beneficial = beneficial or action.heal or action.hot or action.rdb or action.dispel
      or action.statuses or action.selfStatuses or action.resourceGain or #action.modifiers > 0
  end
  return not not beneficial
end

local function phase_matches(record)
  if record.peaceful then return UI.SpellPeacefulPhase(record) end
  local state = UI.GetCombatState()
  return state.active and tostring(state.combatId or "") == record.combatId
    and state.round == record.round and state.side == record.side
end
local function prune()
  local now = GetTime()
  for _, cache in ipairs({ N.incoming, N.completed, N.casts, N.finished }) do
    local lifetime = (cache == N.casts or cache == N.finished) and 600 or TTL
    for id, record in pairs(cache) do if now - record.at > lifetime then cache[id] = nil end end
  end
end
local function pack(fields)
  local result = {}
  for _, value in ipairs(fields) do result[#result + 1] = tostring(#value) .. ":" .. value end
  return table.concat(result)
end
local function unpack_fields(payload)
  local fields, cursor = {}, 1
  for index = 1, 6 do
    local start, finish, length = payload:find("^(%d+):", cursor)
    length = tonumber(length)
    if not start or not length or length > MAX_BYTES or finish + length > #payload then return nil end
    fields[index] = payload:sub(finish + 1, finish + length)
    cursor = finish + length + 1
  end
  return cursor == #payload + 1 and fields or nil
end
local function send(message, recipient)
  local unit = group_unit(recipient, true)
  if #message > 255 or not unit then return false end
  if UnitIsUnit(unit, "player") then
    -- WoW ne renvoie pas les messages de groupe à leur auteur. Un MJ peut aussi lancer un sort.
    UI.HandleSpellMessage(message, "WHISPER", UnitName("player"))
  else
    C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, message, "WHISPER", recipient)
  end
  return true
end
UI.SpellGroupUnit, UI.SpellSamePlayer, UI.SpellPhaseMatches, UI.SendSpellPacket = group_unit, same_player, phase_matches, send

function UI.MarkSpellSupport(sender, enabled, version, targeting)
  local unit = group_unit(sender)
  local guid = unit and UnitGUID(unit)
  version = tonumber(version)
  if not version or version < 0 or version > 1000000 or version ~= math.floor(version) then version = 0 end
  if guid then N.capabilities[guid] = { version = version, mj = enabled and sender or nil, targeting = targeting == true } end
end

function UI.GetAddonNetworkVersion(name)
  local unit = group_unit(name, true)
  if not unit then return 0 end
  if unit == "player" or UnitIsUnit(unit, "player") then return Core.NETWORK_VERSION end
  local peer = N.capabilities[UnitGUID(unit)]
  return peer and peer.version or 0
end

function UI.IsAddonCompatible(name)
  return UI.GetAddonNetworkVersion(name) >= Core.NETWORK_VERSION
end

function UI.SupportsConfiguredSpellTargets(name)
  local unit = UI.SpellPeacefulUnit(name)
  if unit == "player" or unit and UnitIsUnit(unit, "player") then return true end
  local peer = unit and N.capabilities[UnitGUID(unit)]
  return peer and peer.targeting and peer.version >= Core.NETWORK_VERSION or false
end

function UI.GetSpellMJ()
  local synced = UI.GetSyncedMobState and UI.GetSyncedMobState() or UI.syncedMobState
  local combat = UI.GetCombatState()
  local recipient = combat.startedBy or synced and synced.complete and synced.sender
  local unit = recipient and group_unit(recipient)
  if not unit then return nil end
  if combat.startedBy and not same_player(combat.startedBy, recipient) then return nil end
  if same_player(recipient, UnitName("player")) and I.getState().mj_enabled then return recipient end
  local peer = N.capabilities[UnitGUID(unit)]
  return peer and peer.version >= 5 and peer.mj or nil
end

function UI.IsSpellMJPeer(sender)
  return same_player(sender, UI.GetSpellMJ())
end

local function fail_transfer(transfer, errorKey)
  if N.outgoing[transfer.id] ~= transfer then return end
  N.outgoing[transfer.id] = nil
  N.casts[transfer.requestId] = nil
  if transfer.bonusAttack then UI.SettleResourceBonusAttack(transfer.bonusAttack, false) end
  if UI.SpellTimingFailed then UI.SpellTimingFailed(transfer.timedCast) end
  if errorKey ~= false then I.l_print(errorKey or "spell_send_failed") end
end
local function transmit(transfer, attempt, index)
  if N.outgoing[transfer.id] ~= transfer then return end
  if not phase_matches(transfer) or not group_unit(transfer.recipient) then fail_transfer(transfer); return end
  if index > #transfer.parts then
    C_Timer.After(2, function()
      if N.outgoing[transfer.id] ~= transfer then return end
      if attempt >= 3 then fail_transfer(transfer) else transmit(transfer, attempt + 1, 1) end
    end)
    return
  end
  send(table.concat({ "SPELL_DATA", "1", transfer.id, index, #transfer.parts, transfer.parts[index] }, "|"), transfer.recipient)
  C_Timer.After(0.12, function() transmit(transfer, attempt, index + 1) end)
end

local function can_send_spell(version)
  if version >= Core.NETWORK_VERSION then return true end
  I.l_print("addon_update_required")
  return false
end

function UI.SendSpellRequest(requestId, requestMessage, data, onAccepted, bonusAttack)
  prune()
  if next(N.outgoing) then I.l_print("spell_sending"); return false end
  local recipient, combat = UI.GetSpellMJ(), UI.GetCombatState()
  if not recipient then I.l_print("spell_mj_required"); return false end
  if not combat.active then I.l_print("spell_combat_required"); return false end
  local spell = type(data) == "table" and S.normalize(data.spell)
  local bonus = type(data) == "table" and tonumber(data.bonus)
  if not spell or S.is_retired(spell) or spell.kind ~= "active" or not bonus or bonus ~= math.floor(bonus) or math.abs(bonus) > 1000000 then return false end
  if data.profileList and data.profileList ~= S.get_list(I.getState()) or data.origin and not phase_matches(data.origin) then
    I.l_print("spell_follow_stale"); return false
  end
  if data.asterism and (Core.Conditions.state(data.profileList, combat).asterism ~= data.asterism
      or data.asterism.remaining < 1) then I.l_print("asterism_required"); return false end
  if UI.CheckSpellTiming and not UI.CheckSpellTiming(S.get_list(I.getState()), spell, data.timedCast) then return false end
  if spell.damageType == "support" then spell.supportRanges = spell.supportRanges or Core.Support.get(I.getState()) end
  spell.damageBonus = Core.Modifiers.damage_bonus(S.get_list(I.getState()), spell)
  spell.casterPhysicalRank = D.control_threshold(D.profile_defenses(I.getState()), { "physique" })
  local parsedRequest = Core.Protocol.parse_message(requestMessage)
  if not parsedRequest then return false end
  local cast = { low = parsedRequest.min, high = parsedRequest.max, spell = S.normalize(spell), requestId = requestId, recipient = recipient, at = GetTime(),
    combatId = tostring(combat.combatId or ""), round = combat.round, side = combat.side,
    profileList = S.get_list(I.getState()), depth = data.depth or 0, visited = data.visited or {}, sequence = 0,
    asterism = data.asterism }
  cast.visited[spell.id] = true
  spell.description, spell.effects = "", {}
  local peerVersion = UI.GetAddonNetworkVersion(recipient)
  local encoded = S.serialize(spell, peerVersion < S.RESOURCE_GAIN_VERSION, true)
  if not can_send_spell(peerVersion) then return false end
  if spell.targeting and not UI.SupportsConfiguredSpellTargets(recipient) then I.l_print("spell_targeting_update"); return false end
  local payload = pack({ tostring(combat.combatId or ""), tostring(combat.round), combat.side,
    requestMessage, tostring(bonus), encoded })
  local parts = S.split_payload(payload, 170)
  if #payload > MAX_BYTES or not parts or #parts > MAX_PARTS then I.l_print("spell_send_failed"); return false end
  if UI.CheckResourceSpell and not UI.CheckResourceSpell(cast.profileList, spell.id) then return false end
  if spell.castTurns > 0 and not data.timedCast then
    return UI.QueueSpellIncantation(data, parsedRequest)
  end
  N.serial = N.serial + 1
  local id = tostring(GetServerTime()) .. "-" .. tostring(N.serial)
  local transfer = { id = id, requestId = requestId, recipient = recipient, parts = parts, onAccepted = onAccepted,
    combatId = tostring(combat.combatId or ""), round = combat.round, side = combat.side,
    profileList = cast.profileList, spellId = spell.id, timedCast = data.timedCast }
  if bonusAttack and not UI.ReserveResourceBonusAttack(bonusAttack) then return false end
  transfer.bonusAttack = bonusAttack
  N.casts[requestId] = cast
  N.outgoing[id] = transfer
  if data.timedCast then data.timedCast.transferId = id end
  if UI.TrackResourceAttack then UI.TrackResourceAttack(requestId, recipient, bonusAttack) end
  if D.spell_has_damage(spell) then
    UI.TrackDamageCast(requestId, recipient, spell.name, cast.profileList, UI.StatusSpellNature and UI.StatusSpellNature(spell))
  end
  I.l_print("spell_sending")
  transmit(transfer, 1, 1)
  if UI.Spells and UI.Spells.Refresh then UI.Spells.Refresh() end
  return true
end

function UI.HandleSpellMessage(message, channel, sender)
  if UI.HandleMobLibraryMessage and UI.HandleMobLibraryMessage(message, channel, sender) then return true end
  if UI.HandleDoubleActionResult and UI.HandleDoubleActionResult(message, channel, sender) then return true end
  if UI.HandleVigilanceMessage and UI.HandleVigilanceMessage(message, channel, sender) then return true end
  if UI.HandleLevelInterventionMessage and UI.HandleLevelInterventionMessage(message, channel, sender) then return true end
  if UI.HandleProneMessage and UI.HandleProneMessage(message, channel, sender) then return true end
  if UI.HandleCombatNotificationMessage and UI.HandleCombatNotificationMessage(message, channel, sender) then return true end
  if UI.HandleGMModifierMessage and UI.HandleGMModifierMessage(message, channel, sender) then return true end
  if UI.HandleStatusMessage and UI.HandleStatusMessage(message, channel, sender) then return true end
  if UI.HandleTacticsMessage and UI.HandleTacticsMessage(message, channel, sender) then return true end
  if UI.HandleControlMessage and UI.HandleControlMessage(message, channel, sender) then return true end
  if UI.HandleResourceMessage and UI.HandleResourceMessage(message, channel, sender) then return true end
  if UI.HandleMobActionMessage and UI.HandleMobActionMessage(message, channel, sender) then return true end
  if UI.HandleDamageMessage and UI.HandleDamageMessage(message, channel, sender) then return true end
  if UI.HandleSpellActionMessage and UI.HandleSpellActionMessage(message, channel, sender) then return true end
  if UI.HandleSpellResultMessage(message, channel, sender) then return true end
  local rejected = message:match("^SPELL_TARGET_CHANGED|1|([%w%-]+)$")
  if rejected then
    local transfer = N.outgoing[rejected]
    if channel == "WHISPER" and transfer and same_player(sender, transfer.recipient) then
      fail_transfer(transfer, "spell_target_changed")
    end
    return true
  end
  if message:sub(1, 12) == "SPELL_ACK|1|" then
    if channel ~= "WHISPER" or #message > 255 or not group_unit(sender) then return true end
    local id = message:match("^SPELL_ACK|1|([%w%-]+)$")
    local transfer = id and N.outgoing[id]
    if transfer and same_player(sender, transfer.recipient) then
      local cast = N.casts[transfer.requestId]
      if phase_matches(transfer) and cast and cast.profileList == S.get_list(I.getState()) then
        if UI.PayResourceSpell and not UI.PayResourceSpell(cast.profileList, cast.spell.id) then
          fail_transfer(transfer, false)
          return true
        end
        N.outgoing[id] = nil
        cast.accepted = true
        if cast.asterism then
          cast.asterism.remaining = cast.asterism.remaining - 1
          if cast.asterism.remaining == 0 then
            local conditions = Core.Conditions.state(cast.profileList, UI.GetCombatState())
            if conditions.asterism == cast.asterism then conditions.asterism = nil end
            I.l_print("asterism_expired")
          else
            I.l_print("asterism_remaining", cast.asterism.remaining)
          end
        end
        if UI.SpellTimingAccepted then UI.SpellTimingAccepted(cast.profileList, cast.spell, transfer.timedCast) end
        if transfer.bonusAttack then UI.SettleResourceBonusAttack(transfer.bonusAttack, true) end
        transfer.onAccepted()
      else fail_transfer(transfer) end
    end
    return true
  end
  if message:sub(1, 11) ~= "SPELL_DATA|" then return false end
  local senderUnit = group_unit(sender)
  local senderKey = senderUnit and UnitGUID(senderUnit)
  if channel ~= "WHISPER" or #message > 255 or not senderKey or not I.getState().mj_enabled then return true end
  local combat = UI.GetCombatState()
  if not combat.active or not same_player(combat.startedBy, UnitName("player")) then return true end
  local id, part, count, data = message:match("^SPELL_DATA|1|([%w%-]+)|(%d+)|(%d+)|(.*)$")
  part, count = tonumber(part), tonumber(count)
  if not id or #id > 40 or not part or not count or count < 1 or count > MAX_PARTS
      or part < 1 or part > count or #data > 170 or #data == 0 then return true end
  prune()
  local cacheKey = senderKey .. ":" .. id
  local completed = N.completed[cacheKey]
  if completed then
    if phase_matches(completed) then send("SPELL_ACK|1|" .. id, sender) end
    return true
  end
  local completedCount = 0
  for _ in pairs(N.completed) do completedCount = completedCount + 1 end
  if completedCount >= 256 then return true end
  local record = N.incoming[cacheKey]
  if not record then
    local total, own = 0, 0
    for _, value in pairs(N.incoming) do total = total + 1; if value.sender == senderKey then own = own + 1 end end
    if total >= 64 or own >= 4 then return true end
    record = { at = GetTime(), sender = senderKey, parts = {}, count = count, size = 0, received = 0 }
    N.incoming[cacheKey] = record
  end
  if record.count ~= count then return true end
  if record.parts[part] then return true end
  record.parts[part], record.size, record.received = data, record.size + #data, record.received + 1
  if record.size > MAX_BYTES then N.incoming[cacheKey] = nil; return true end
  if record.received ~= count then return true end
  N.incoming[cacheKey] = nil
  local fields = unpack_fields(table.concat(record.parts))
  if not fields then return true end
  local phase = { combatId = fields[1], round = tonumber(fields[2]), side = fields[3], at = GetTime() }
  if not phase_matches(phase) then return true end
  local request, bonus, spell = Core.Protocol.parse_message(fields[4]), tonumber(fields[5]), S.deserialize(fields[6])
  if not request or request.type ~= "RAND_REQUEST" or not same_player(request.sender, sender)
      or not request.requestId or #request.requestId > 120 or not spell or S.is_retired(spell) or spell.kind ~= "active"
      or not bonus or bonus ~= math.floor(bonus) or math.abs(bonus) > 1000000
      or not request.min or not request.max or request.min < 1 or request.max < request.min or request.max > 1000000
      or (request.comboWithRequestId or "") ~= "" then return true end
  if spell.damageType == "support" and not Core.Support.validate(spell.supportRanges) then return true end
  if (spell.targeting or spell.damageType == "support") and not UI.ValidateSpellTargets(spell, sender) then
    send("SPELL_TARGET_CHANGED|1|" .. id, sender)
    return true
  end
  local mob = I.getState().mj_mobs and I.getState().mj_mobs[tonumber(request.mobId)]
  if not spell.targeting and spell.damageType ~= "support" and (not mob or mob.name ~= request.mobName) then return true end
  local previous = UI.pendingMJRequests[request.requestId]
  if previous and (not same_player(previous.sender, sender) or not previous.turnApproved) then return true end
  UI.OnAddonMessage(I.ADDON_CHANNEL, fields[4], "WHISPER", sender, { spell = spell, bonus = bonus })
  local accepted = UI.pendingMJRequests[request.requestId]
  if not accepted or not accepted.spell then return true end
  accepted.spellPhase = phase
  local fixed = Core.SpellActions.fixed_attack_defense(spell)
  if fixed and not spell.targeting then
    spell.castTargets = { { kind = "mob", id = tostring(request.mobId), name = mob.name } }
  end
  accepted.spellMobTargets = {}
  for _, target in ipairs(spell.castTargets or {}) do
    if target.kind == "mob" then accepted.spellMobTargets[target.id] = I.getState().mj_mobs[tonumber(target.id)] end
  end
  N.completed[cacheKey] = phase
  send("SPELL_ACK|1|" .. id, sender)
  if fixed then UI.ResolveConfiguredSpellAttack(accepted) end
  return true
end

function UI.CastSpell(entry, chain)
  if S.is_retired(entry) then return false end
  if S.is_report(entry) then return not chain and UI.RequestCombatDamageReport() or false end
  if S.is_intervention(entry) then return not chain and UI.CastLevelIntervention() or false end
  if entry.id == S.STAND_SPELL_ID then return not chain and UI.CastStandBuiltin() or false end
  local spell = S.normalize(entry)
  if not spell or spell.kind ~= "active" then return false end
  local combat = UI.GetCombatState()
  local peaceful = not combat.active
  if peaceful and not UI.IsPeacefulSpell(spell) then I.l_print("spell_peaceful_required"); return false end
  local book = S.get_list(I.getState())
  if not peaceful and UI.CastRageAttack and UI.ActorStatusFlags(book).enraged then return UI.CastRageAttack(book) end
  if UI.CheckSpellTiming and not UI.CheckSpellTiming(book, spell) then return false end
  if UI.CheckResourceSpell and not UI.CheckResourceSpell(book, spell.id) then return false end
  for _, action in pairs(spell.actions) do
    if action.resourceGain and not R.find(book, action.resourceGain.id) then action.resourceGain = nil end
  end
  local mj
  if not peaceful then
    if not IsInGroup() then I.l_print("mj_group_required"); return false end
    mj = UI.GetSpellMJ()
    if not mj then I.l_print("spell_mj_required"); return false end
  end
  if next(N.outgoing) then I.l_print("spell_sending"); return false end
  local support = spell.damageType == "support"
  local damaging = D.spell_has_damage(spell)
  if damaging and #spell.damageTags == 0 then I.l_print("damage_tags_required"); return false end
  if mj and not can_send_spell(UI.GetAddonNetworkVersion(mj)) then return false end
  local statName, low, high
  if spell.damageType == "custom" then
    local rand = Core.find_rand_id(I.getState().CHARS, spell.customRandId)
    if not rand then I.l_print("spell_custom_rand_missing"); return false end
    statName = rand.name
    low, high = Core.parse_command(rand.command)
    if not low or not high then low, high = Core.parse_command(rand.info) end
  else
    local basicAttacks = _G.EasySanaluneStateLib.DEF_STATE.CHARS[1].items
    statName = basicAttacks[support and 3 or spell.damageType == "physical" and 1 or 2].name
    local _, min, max = UI.FindDefaultRandByName(statName)
    low, high = min, max
  end
  if not low or not high then I.l_print("spell_attack_missing"); return false end
  local adjustedLow, adjustedHigh, bonus = UI.Buffs.ApplyBonusToRange(statName, low, high, support and "support" or "offensive")
  if support then low, high, bonus = adjustedLow, adjustedHigh, 0 end
  if support then spell.supportRanges = Core.Support.get(I.getState()) end
  local asterism
  if support and not spell.targeting and spell.targetMode == "asterism_use" then
    asterism = Core.Conditions.state(book, combat).asterism
    local variant = asterism and asterisms[asterism.index]
    if not variant or asterism.remaining < 1 then I.l_print("asterism_required"); return false end
    spell.range, spell.targetMode = variant[2], variant[3]
  end
  local data = { spell = spell, bonus = tonumber(bonus) or 0, statName = statName,
    profileList = book, depth = chain and chain.depth or 0, visited = chain and chain.visited or {},
    asterism = asterism,
    origin = { peaceful = peaceful, epoch = peacefulEpoch, combatId = tostring(combat.combatId or ""),
      round = combat.round, side = combat.side } }
  local label = L("spell_roll_label", spell.name, spell.damageType == "custom" and statName or L("spell_damage_" .. spell.damageType))
  local function launch(targets, center)
    if data.profileList ~= S.get_list(I.getState()) or not phase_matches(data.origin) then I.l_print("spell_follow_stale"); return end
    spell.castTargets, spell.castCenter = targets or {}, center
    if peaceful then
      return UI.LaunchPeacefulSpell(data, low, high, label)
    end
    UI.SendRandRequest(low, high, label, spell.description, "offensive", nil, nil, nil, false, support or spell.targeting ~= nil, false, nil, nil, nil, false, false, data)
  end
  if spell.targeting then
    if mj and not UI.SupportsConfiguredSpellTargets(mj) then I.l_print("spell_targeting_update"); return false end
    return UI.ChooseConfiguredSpellTargets(spell, UnitName("player"), nil, launch)
  end
  if support then return UI.ChooseSpellTargets(spell, launch) end
  launch({})
  return true
end

-- Associer le jet système à la demande déjà reçue par le MJ, même si sa défense arrive bien plus tard.
function UI.CaptureSpellRoll(roll)
  if not roll or not I.getState().mj_enabled then return nil end
  local chosen
  for _, request in pairs(UI.pendingMJRequests) do
    if request.spell and (not request.spellPhase or phase_matches(request.spellPhase))
        and not request.spellRoll and request.min == roll.min and request.max == roll.max
        and request.time <= roll.time and roll.time - request.time < 120 and same_player(request.sender, roll.roller)
        and (not chosen or request.time < chosen.time or request.time == chosen.time and request.id < chosen.id) then
      chosen = request
    end
  end
  if not chosen then return nil end
  chosen.spellRoll, roll.spellRequestId = roll, chosen.id
  if chosen.spell.damageType == "support" then
    UI.ResolveSupportSpell(chosen)
    return chosen.id
  end
  if chosen.spell.targeting then
    UI.ResolveConfiguredSpellAttack(chosen)
    return chosen.id
  end
  local resolution = UI.pendingResolutions[chosen.id]
  if resolution then
    resolution.attackerRoll = roll
    UI.TryResolve(chosen.id)
  end
  return chosen.id
end

function UI.NotifySpellOutcome(request, outcome, critCount)
  if not request or not request.spell then return nil end
  local spell, combat = request.spell, UI.GetCombatState()
  local action = spell.actions and spell.actions[outcome]
  local currentCombat = combat.active and (not request.spellPhase or request.spellPhase.combatId == tostring(combat.combatId))
  local damage = currentCombat and #spell.damageTags > 0 and D.resolve_spell_hit(spell, outcome, critCount) or nil
  if damage and request.vigilanceImpact then D.double_vigilance_damage(damage) end
  local manualEffect = spell.outcomes[outcome] or ""
  if damage then manualEffect = D.without_damage_instructions(manualEffect) end
  local conversion, conversionKind, cost = S.compendium_conversion(spell)
  local conversionBudget
  if conversion and currentCombat and outcome ~= "failure" and outcome ~= "critical_failure" then
    conversionBudget = damage and damage.target or 0
    manualEffect = ""
    if conversion.manual and conversionBudget >= cost then
      local key = "compendium_" .. conversionKind .. "_effect"
      manualEffect = conversionKind == "move" and L(key, cost, cost * 2) or L(key)
    end
  end
  if conversion then damage = nil end
  if not request.mobCaster and not request.peaceful and not request.secondaryTarget then UI.SendSpellResult(request, outcome) end
  local sections = {}
  if request.vigilanceImpact then
    sections[#sections + 1] = L("vigilance_impact", I.escape_chat_message(request.vigilanceImpact))
  end
  if conversionBudget ~= nil then
    if cost and conversionBudget < cost then sections[#sections + 1] = L("compendium_insufficient", conversionBudget, cost)
    else sections[#sections + 1] = L("compendium_budget", conversionBudget) end
  elseif manualEffect ~= "" then sections[#sections + 1] = manualEffect end
  if damage and damage.target > 0 then sections[#sections + 1] = L("damage_amount_summary", damage.target) end
  if damage and damage.self > 0 then sections[#sections + 1] = L("damage_amount_self_summary", damage.self) end
  if damage and (damage.durability or 0) > 0 then sections[#sections + 1] = L("damage_durability_summary", damage.durability) end
  if damage and (damage.barrier or 0) > 0 then sections[#sections + 1] = L("damage_barrier_summary", damage.barrier) end
  if (currentCombat or request.peaceful) and not request.mobCaster and action and action.resourceGain then
    sections[#sections + 1] = L("spell_resource_result", action.resourceGain.amount)
  end
  local effect = table.concat(sections, " · ")
  if effect == "" then
    if Core.SpellActions.has(action) then
      effect = L("spell_effect_per_target")
    elseif spell.followups and spell.followups[outcome] then
      effect = L("spell_effect_followup")
    else
      effect = L("spell_no_effect")
    end
  end
  local outcomeLabel = (critCount or 0) >= 2 and L("spell_outcome_critical_count", critCount) or L("spell_outcome_" .. outcome)
  local text = L("spell_resolved", request.mobCaster and request.mobCaster.name or request.sender,
    spell.name, L("spell_damage_" .. spell.damageType), outcomeLabel, effect)
  -- Cet avis local au MJ est indépendant des réglages d’annonce au raid.
  if currentCombat and spell.damageType ~= "support" and UI.BeginCombatReport then
    request.combatReport = UI.BeginCombatReport(text)
  else
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
      if line ~= "" then I.l_print("mj_resolution_text", I.escape_chat_message(line)) end
    end
  end
  if UI.SendResourceAttackResult and currentCombat and not request.mobCaster and not request.secondaryTarget and spell.damageType ~= "support" then
    local hit = outcome ~= "failure" and outcome ~= "critical_failure"
    request.resourceOffense = { hit = hit, critical = hit and (critCount or 0) > 0 }
  end
  if UI.ResolveSpellActions then UI.ResolveSpellActions(request, outcome, damage, manualEffect, critCount, conversionBudget) end
  if request.resourceOffense and not request.resourceAwaiting then
    UI.SendResourceAttackResult(request, request.resourceOffense.hit, request.resourceOffense.critical)
  end
  if request.combatReport then UI.CompleteCombatReport(request.combatReport) end
  return text
end

function UI.NotifySpellResolved(request, hit, critCount, defCritCount)
  return UI.NotifySpellOutcome(request, S.classify(hit, critCount, defCritCount, S.has_rcc(request and request.spell)), critCount)
end

local function valid_cast(cast)
  return cast and phase_matches(cast) and cast.profileList == S.get_list(I.getState())
    and (cast.peaceful or same_player(cast.recipient, UI.GetSpellMJ()))
end

function UI.GetSpellCastProfile(requestId, mj, personalSpellId)
  local cast = N.casts[requestId]
  if cast and cast.accepted and phase_matches(cast)
      and (cast.peaceful and UI.SpellPeacefulUnit(mj) == "player" or same_player(cast.recipient, mj))
      and (not personalSpellId or (cast.spell.targeting or Core.SpellActions.is_personal(cast.spell.targetMode)) and cast.spell.id == personalSpellId) then return cast.profileList, cast end
end

local function resolve_asterism(cast, outcome)
  if not valid_cast(cast) then return end
  local conditions
  if cast.peaceful then
    conditions = peacefulAsterisms[cast.profileList] or {}
    peacefulAsterisms[cast.profileList] = conditions
  else
    conditions = Core.Conditions.state(cast.profileList, UI.GetCombatState())
  end
  if outcome == "critical_failure" then conditions.asterism = nil; return end
  if outcome == "failure" then return end
  local function draw(allowRedraw)
    if not valid_cast(cast) then return end
    if UI.pendingRand and GetTime() - (UI.pendingRand.time or 0) <= 8 then I.l_print("spell_follow_busy"); return end
    UI.pendingRand = { time = GetTime(), min = 1, max = 6, chainDepth = 1, onRolled = function(index)
      local variant = asterisms[index]
      if not valid_cast(cast) or not variant then return end
      local active = { index = index, remaining = 2 }
      conditions.asterism = active
      local name = L("asterism_" .. variant[1])
      local usage = cast.peaceful and L("asterism_drawn_peaceful") or L("asterism_remaining", active.remaining)
      local text = L("asterism_drawn", UnitName("player"), name, L("asterism_effect_" .. variant[1]),
        UI.GetSpellRangeLabel(variant[2]), usage)
      if UI.ReportCombatEvent then UI.ReportCombatEvent(text, "spell_effect", nil, true)
      else I.l_print("mj_resolution_text", I.escape_chat_message(text)) end
      if not allowRedraw then return end
      if not asterismPrompt then
        local W = UI.Widgets
        local modal = I.create_themed_draggable_modal("EasySanaluneAsterism", 370, 105, 285, "asterism", true)
        modal.title = W.Label(modal, "", 14, true)
        modal.title:SetPoint("TOPLEFT", 14, -14)
        W.NewButton(modal, L("asterism_keep"), 156, function() modal:Hide() end):SetPoint("BOTTOMLEFT", 14, 13)
        W.NewButton(modal, L("asterism_redraw"), 156, function() modal:Hide(); modal.redraw() end):SetPoint("BOTTOMRIGHT", -14, 13)
        asterismPrompt = modal
      end
      asterismPrompt.title:SetText(L("asterism_pick", name))
      asterismPrompt.redraw = function()
        if conditions.asterism == active and active.remaining == 2 then draw(false) end
      end
      asterismPrompt.peaceful = cast.peaceful
      asterismPrompt:Show()
    end }
    RandomRoll(1, 6)
  end
  if asterismPrompt then asterismPrompt:Hide() end
  draw(outcome == "critical_success" or outcome == "double_critical_success")
end

local function report_follow_roll(cast, roll, low, high, follow)
  if not valid_cast(cast) then return end
  local text = L("spell_follow_result", cast.spell.name, roll, low, high)
  local issue = S.roll_issue_text(follow.issues, roll)
  if issue then text = text .. L("spell_roll_issue_suffix", issue) end
  I.l_print("rand_reader_text", I.escape_chat_message(text))
  if cast.peaceful then return end
  local message = S.encode_fields({ "SPELL_FOLLOW_RESULT", "2", cast.requestId, roll, low, high })
  -- Le MJ peut recevoir plusieurs envois pour une même demande. Afficher l’avis une seule fois.
  for attempt = 0, 2 do
    C_Timer.After(attempt * 0.7, function() if valid_cast(cast) then send(message, cast.recipient) end end)
  end
end

function UI.LaunchSpellFollowup(cast, outcome)
  local follow = cast.spell.followups[outcome]
  if not follow then return end
  if not valid_cast(cast) then I.l_print("spell_follow_stale"); return end
  local depth = cast.depth + 1
  if depth > S.MAX_CHAIN then I.l_print("spell_follow_limit"); return end
  if follow.kind == "spell" then
    local target
    for _, spell in ipairs(cast.profileList) do if spell.id == follow.target and spell.kind == "active" then target = spell; break end end
    if not target then I.l_print("spell_follow_missing"); return end
    if cast.visited[target.id] then I.l_print("spell_follow_limit"); return end
    local visited = {}
    for id, value in pairs(cast.visited) do visited[id] = value end
    UI.CastSpell(target, { depth = depth, visited = visited })
    return
  end
  if UI.pendingRand and GetTime() - (UI.pendingRand.time or 0) <= 8 then I.l_print("spell_follow_busy"); return end
  local function onRolled(roll, low, high) report_follow_roll(cast, roll, low, high, follow) end
  if follow.kind == "rand" then
    if not UI.LaunchFollowupRand(follow.target, depth, onRolled, follow.section) then I.l_print("spell_follow_missing") end
  elseif follow.kind == "roll" then
    UI.pendingRand = { time = GetTime(), min = follow.min, max = follow.max, onRolled = onRolled, chainDepth = depth }
    if UI.RollWithStatuses then UI.RollWithStatuses(follow.min, follow.max, { book = cast.profileList, name = follow.target, localOnly = true }) else RandomRoll(follow.min, follow.max) end
  end
end

function UI.SendSpellResult(request, outcome)
  local combat = UI.GetCombatState()
  request.spellSequence = (request.spellSequence or 0) + 1
  local result = { id = request.id, recipient = request.sender, sequence = request.spellSequence,
    combatId = tostring(combat.combatId or ""), round = combat.round, side = combat.side, at = GetTime() }
  N.results[request.id] = result
  N.finished[request.id] = { request = request, outcome = outcome, phase = result, at = GetTime() }
  local message = S.encode_fields({ "SPELL_RESULT", "2", request.id, result.sequence, outcome })
  local function retry(attempt)
    if N.results[request.id] ~= result then return end
    if not phase_matches(result) or attempt > 3 then N.results[request.id] = nil; return end
    send(message, result.recipient)
    C_Timer.After(1, function() retry(attempt + 1) end)
  end
  retry(1)
end

function UI.HandleSpellResultMessage(message, channel, sender)
  local kind = message:match("^([^|]+)|")
  if kind ~= "SPELL_RESULT" and kind ~= "SPELL_RESULT_ACK" and kind ~= "SPELL_FOLLOW_RESULT" then return false end
  if channel ~= "WHISPER" or #message > 255 or not group_unit(sender) then return true end
  local fields = S.decode_fields(message)
  if fields[2] ~= "2" then return true end
  local id = fields[3]
  if kind == "SPELL_RESULT_ACK" then
    local result = N.results[id]
    if #fields == 4 and result and result.sequence == tonumber(fields[4]) and same_player(sender, result.recipient) then N.results[id] = nil end
  elseif kind == "SPELL_FOLLOW_RESULT" then
    local finished = N.finished[id]
    if #fields ~= 6 or not finished or finished.reported or not phase_matches(finished.phase)
        or not I.getState().mj_enabled or not same_player(sender, finished.request.sender) then return true end
    local follow = finished.request.spell.followups[finished.outcome]
    local roll, low, high = tonumber(fields[4]), tonumber(fields[5]), tonumber(fields[6])
    if not follow or follow.kind ~= "rand" and follow.kind ~= "roll" or not roll or not low or not high
        or low < 1 or high > 1000000 or high < low or roll < low or roll > high
        or roll ~= math.floor(roll) or low ~= math.floor(low) or high ~= math.floor(high)
        or follow.kind == "roll" and (low ~= follow.min or high ~= follow.max) then return true end
    finished.reported = true
    local text = L("spell_follow_mj_result", sender, finished.request.spell.name,
      follow.kind == "rand" and follow.target or L("spell_follow_roll"), roll, low, high)
    local issue = S.roll_issue_text(follow.issues, roll)
    if issue then text = text .. L("spell_roll_issue_suffix", issue) end
    I.l_print("mj_resolution_text", I.escape_chat_message(text))
    I.record_action_history({ kind = "spell_follow", actor = sender, resultText = I.escape_chat_message(text) })
  else
    local cast, sequence, outcome = N.casts[id], tonumber(fields[4]), fields[5]
    local known = false
    for _, value in ipairs(S.OUTCOMES) do if value == outcome then known = true end end
    if #fields ~= 5 or not cast or not cast.accepted or not sequence or sequence < 1 or sequence ~= math.floor(sequence)
        or not known or not same_player(sender, cast.recipient) then return true end
    -- Confirmer les renvois sans attribuer le gain ni lancer le suivi une seconde fois.
    send(S.encode_fields({ "SPELL_RESULT_ACK", "2", id, sequence }), sender)
    if sequence <= cast.sequence or cast.done then return true end
    cast.sequence = sequence
    cast.done = true
    local action = cast.spell.actions and cast.spell.actions[outcome]
    local gain = action and action.resourceGain
    local combat = UI.GetCombatState()
    if gain and combat.active and cast.combatId == tostring(combat.combatId or "") and UI.IsSpellMJPeer(sender) then
      UI.GrantSpellResource(cast.profileList, gain)
    end
    if not valid_cast(cast) then I.l_print("spell_follow_stale"); return true end
    C_Timer.After(0.05, function()
      if not cast.spell.targeting and cast.spell.targetMode == "asterism_draw" then resolve_asterism(cast, outcome)
      else
        if cast.asterism and outcome == "critical_failure" and valid_cast(cast) then
          local conditions = Core.Conditions.state(cast.profileList, UI.GetCombatState())
          if conditions.asterism == cast.asterism then
            conditions.asterism = nil
            I.l_print("asterism_dispelled")
          end
        end
        UI.LaunchSpellFollowup(cast, outcome)
      end
    end)
  end
  return true
end

function UI.LaunchPeacefulSpell(data, low, high, label)
  local spell, book, origin = data.spell, data.profileList, data.origin
  local function valid()
    return phase_matches(origin) and book == S.get_list(I.getState()) and UI.ValidateSpellTargets(spell, UnitName("player"))
  end
  local function launch(released)
    if not valid() then I.l_print("spell_target_changed"); return false end
    for _, target in ipairs(spell.castTargets) do
      if not UI.IsAddonCompatible(target.name) or spell.targeting and not UI.SupportsConfiguredSpellTargets(target.name) then
        I.l_print("addon_update_required"); return false
      end
    end
    local function roll()
      local function can_roll()
        return valid() and UI.CheckSpellTiming(book, spell, released) and UI.CheckResourceSpell(book, spell.id)
      end
      if not can_roll() then return false end
      if UI.pendingRand and GetTime() - (UI.pendingRand.time or 0) <= 8
          or N.peacefulRoll and GetTime() - N.peacefulRoll.at <= 12 then
        I.l_print("spell_follow_busy")
        return false
      end
      if not released and spell.castTurns > 0 then return UI.QueuePeacefulSpell(book, spell, launch) end
      local player = UnitName("player")
      local cast
      local started = UI.RollWithStatuses(low, high, { book = book, name = data.statName, kind = "SOUT", offensive = true,
        canRoll = can_roll,
        onLaunch = function()
          if not UI.PayResourceSpell(book, spell.id) then return end
          UI.SpellTimingAccepted(book, spell, released)
          prune()
          N.serial = N.serial + 1
          local id = "peace:" .. tostring(GetServerTime()) .. ":" .. N.serial
          cast = { id = id, requestId = id, spell = spell, sender = player, recipient = player, profileList = book,
            peaceful = true, epoch = origin.epoch, at = GetTime(), accepted = true, depth = data.depth, visited = {} }
          for visited in pairs(data.visited) do cast.visited[visited] = true end
          cast.visited[spell.id] = true
          N.casts[id], N.peacefulRoll = cast, cast
        end,
        onResult = function(result)
          if N.peacefulRoll == cast then N.peacefulRoll = nil end
          if not cast or not valid() or not valid_cast(cast) then I.l_print("spell_follow_stale"); return end
          UI.ResolveSupportSpell({ id = cast.id, peaceful = true, epoch = origin.epoch, spell = spell, sender = player,
            randName = label, spellRoll = { roll = result } })
        end })
      if released and started then
        C_Timer.After(20, function()
          if not cast and phase_matches(origin) then UI.SpellTimingFailed(released) end
        end)
      end
      return started
    end
    local checked = UI.CheckSpellRanges(spell, spell.targeting and UI.GetConfiguredSpellRangeTargets(spell) or spell.castTargets, nil, function(ok)
      if not (ok and roll()) and released then UI.SpellTimingFailed(released) end
    end)
    if checked == nil then return true end
    return checked and roll()
  end
  return launch()
end

function UI.ResolveSupportSpell(request)
  local roll = request.spellRoll and request.spellRoll.roll
  if not roll then return end
  if UI.AdjustStatusTotal then
    local key = UI.StatusRequestActor(request)
    local book = key and UI.GetStatusTarget(key)
    if book then roll = UI.AdjustStatusTotal(book, roll, { name = request.randName, kind = "SOUT", offensive = true }) end
  end
  local outcome = Core.Support.classify(roll, request.spell.supportRanges)
  if not outcome then return end
  local critCount = outcome == "double_critical_success" and 2 or outcome == "critical_success" and 1 or 0
  if request.doubleAction == "no_crit" and critCount > 0 then outcome, critCount = "success", 0 end
  if not request.peaceful and UI.SendDoubleActionResult then UI.SendDoubleActionResult(request, critCount > 0) end
  if outcome == "double_critical_success" and not S.has_rcc(request.spell) then outcome = "critical_success" end
  local cast = request.peaceful and N.casts[request.id]
  if cast then cast.outcome = outcome end
  local text = UI.NotifySpellOutcome(request, outcome, critCount)
  local detail = L("spell_support_roll", roll)
  I.record_action_history({ kind = "spell_support", actor = request.sender, randName = request.randName,
    attackRoll = roll, attackTotal = roll,
    resultText = I.escape_chat_message(text .. "\n" .. detail) })
  if valid_cast(cast) then
    local gain = request.spell.actions[outcome].resourceGain
    if gain then UI.GrantSpellResource(cast.profileList, gain) end
    C_Timer.After(0.05, function()
      if not valid_cast(cast) then return end
      if not cast.spell.targeting and cast.spell.targetMode == "asterism_draw" then resolve_asterism(cast, outcome)
      else UI.LaunchSpellFollowup(cast, outcome) end
    end)
  end
  UI.pendingMJRequests[request.id] = nil
  if UI.activeModule == "MJ" and UI.RefreshMJPanel then UI.RefreshMJPanel() end
end
