-- Association des jets système aux demandes de combat et résolution des attaques et combos.

local UI = _G.EasySanaluneUI
local I = UI._internals
local Core = _G.EasySanaluneCore

local ROLL_BUFFER_MAX = 20
local ROLL_BUFFER_EXPIRY = 15

local function add_roll_to_buffer(roller, roll, rMin, rMax)
  if Core.CombatSession and Core.CombatSession.add_roll then
    Core.CombatSession.add_roll(I.COMBAT_SESSION, roller, roll, rMin, rMax, GetTime(), ROLL_BUFFER_MAX)
    return
  end
  table.insert(UI.rollBuffer, 1, {
    roller = roller,
    roll = roll,
    min = rMin,
    max = rMax,
    time = GetTime(),
  })
  while #UI.rollBuffer > ROLL_BUFFER_MAX do
    table.remove(UI.rollBuffer)
  end
end

UI.pendingResolutions = I.COMBAT_SESSION.pendingResolutions

function UI.StartResolution(requestId, defenderRandType, defMin, defMax)
  local request = UI.pendingMJRequests[requestId]
  local mob = request and I.getState().mj_mobs[tonumber(request.selectedMobId or request.mobId)]
  if mob and UI.CanActorDefend and not UI.CanActorDefend(mob, defenderRandType) then return end
  if Core.CombatSession and Core.CombatSession.start_mj_resolution then
    Core.CombatSession.start_mj_resolution(
      I.COMBAT_SESSION,
      requestId,
      I.getState(),
      defenderRandType,
      defMin,
      defMax,
      GetTime(),
      UnitName("player") or "MJ",
      function(name)
        return Ambiguate(tostring(name), "short")
      end
    )
    return
  end
end

UI.ComputeResolution = Core.Resolution.compute

I.extract_bonus_from_label = function(text)
  if Core.Resolution and Core.Resolution.extract_bonus_from_label then
    return Core.Resolution.extract_bonus_from_label(text)
  end
  local raw = tostring(text or "")
  local bonus = string.match(raw, "%(([%+%-]%d+)%)")
  return tonumber(bonus) or 0
end

I.strip_bonus_from_rand_name = function(text)
  local raw = tostring(text or "")
  raw = string.gsub(raw, "%s*%([%+%-]%d+%)%s*$", "")
  raw = string.gsub(raw, "^%s+", "")
  raw = string.gsub(raw, "%s+$", "")
  return raw
end

I.infer_rand_role_from_name = function(text)
  local raw = I.strip_bonus_from_rand_name and I.strip_bonus_from_rand_name(text) or tostring(text or "")
  raw = Core.Text.normalize_name(raw)

  if raw == "soutien" or raw == "support" or raw == "sout" then
    return "support"
  end
  if raw == "defense physique" or raw == "defense magique" or raw == "esquive" or raw == "dodge" then
    return "defensive"
  end
  return "offensive"
end

I.normalize_rand_role = function(value, fallbackName)
  local key = string.lower(tostring(value or ""))
  key = string.gsub(key, "^%s+", "")
  key = string.gsub(key, "%s+$", "")
  if key == "sout" then
    return "support"
  end
  if key == "offensive" or key == "support" or key == "defensive" then
    return key
  end
  if I.infer_rand_role_from_name then
    return I.infer_rand_role_from_name(fallbackName)
  end
  return "offensive"
end

local function get_defense_rand_name(defenderRandType)
  if Core.MJ and Core.MJ.get_defense_rand_name then
    return Core.MJ.get_defense_rand_name(defenderRandType)
  end
  return "Esquive"
end

UI.FormatResolutionText = Core.Resolution.format_text

function UI.AnnounceResolution(text)
  if not text or text == "" then return end
  if I.getState() and I.getState().resolution_private_print then
    I.print_resolution_for_local_context(text)
    return
  end
  if I.getState() and I.getState().raid_announce and IsInRaid() then
    ---@diagnostic disable-next-line:deprecated
    SendChatMessage(Core.Text.utf8_prefix(I.escape_chat_message(text), 255), "RAID")
  elseif I.getState() and I.getState().raid_announce and IsInGroup() then
    ---@diagnostic disable-next-line:deprecated
    SendChatMessage(Core.Text.utf8_prefix(I.escape_chat_message(text), 255), "PARTY")
  end
end

function UI.SendResolutionAddonMessage(requestId, text)
  local channel = I.get_addon_send_channel()
  if not channel then return end
  local mjName = UnitName("player") or "MJ"
  local msg = nil
  if Core.Protocol and Core.Protocol.build_rand_resolve then
    msg = Core.Protocol.build_rand_resolve(requestId, mjName, text, GetTime())
  else
    msg = "RAND_RESOLVE|" .. requestId .. "|" .. mjName .. "|" .. text .. "|" .. tostring(GetTime())
  end
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, channel)
end

function UI.SendPlayerDefenseResolutionAddonMessage(requestId, text)
  local channel = I.get_addon_send_channel()
  if not channel then return end
  local defenderName = I.get_player_display_name()
  local msg = nil
  if Core.Protocol and Core.Protocol.build_mj_attack_resolve then
    msg = Core.Protocol.build_mj_attack_resolve(requestId, defenderName, text, GetTime())
  else
    msg = "MJ_ATTACK_RESOLVE|" .. requestId .. "|" .. defenderName .. "|" .. text .. "|" .. tostring(GetTime())
  end
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, channel)
end

local function send_private_resolution_addon_message(msgType, requestId, senderName, text, targetA, targetB)
  local senderShort = Ambiguate(tostring(UnitName("player") or ""), "short")
  local msg = nil
  if Core.Protocol and Core.Protocol.build_rand_resolve and Core.Protocol.build_mj_attack_resolve then
    if msgType == ((Core.Protocol.TYPES and Core.Protocol.TYPES.MJ_ATTACK_RESOLVE) or "MJ_ATTACK_RESOLVE") then
      msg = Core.Protocol.build_mj_attack_resolve(requestId, senderName, text, GetTime())
    else
      msg = Core.Protocol.build_rand_resolve(requestId, senderName, text, GetTime())
    end
  else
    msg = msgType .. "|" .. requestId .. "|" .. tostring(senderName or "") .. "|" .. tostring(text or "") .. "|" .. tostring(GetTime())
  end
  local sent = {}

  local function send_to(target)
    local raw = tostring(target or "")
    raw = string.gsub(raw, "^%s+", "")
    raw = string.gsub(raw, "%s+$", "")
    if raw == "" then
      return
    end

    local short = Ambiguate(raw, "short")
    if short == "" then
      return
    end
    if short == senderShort then
      return
    end
    if sent[short] then
      return
    end

    sent[short] = true
    C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, "WHISPER", raw)
  end

  send_to(targetA)
  send_to(targetB)
end

-- excludeSet contient les jets déjà utilisés dans le combo.
local function resolve_combo_roll_value(comboRequestId, currentRequestId, pendingRequestMap, pendingResolutionMap, recentRequestMap, callerData, excludeSet)
  local comboId = tostring(comboRequestId or "")
  if comboId == "" or comboId == tostring(currentRequestId or "") then
    return nil, nil, nil
  end

  local comboReq = pendingRequestMap and pendingRequestMap[comboId] or nil
  if not comboReq and type(recentRequestMap) == "table" then
    comboReq = recentRequestMap[comboId]
  end
  if not comboReq and type(callerData) == "table" and callerData.comboAttackerMin then
    comboReq = {
      min = callerData.comboAttackerMin,
      max = callerData.comboAttackerMax,
      sender = callerData.comboWithSender,
      attacker = callerData.comboWithSender,
      time = callerData.comboAttackerTime or 0,
    }
  end
  if not comboReq then
    return nil, nil, nil
  end

  local comboRollValue = nil
  local foundEntry = nil
  if comboReq.attackerRoll and (not excludeSet or not excludeSet[comboReq.attackerRoll]) then
    foundEntry = comboReq.attackerRoll
    comboRollValue = tonumber(foundEntry.roll)
  end
  if not comboRollValue and type(pendingResolutionMap) == "table" then
    local comboResolution = pendingResolutionMap[comboId]
    if comboResolution and comboResolution.attackerRoll and comboResolution.attackerRoll.roll then
      comboRollValue = tonumber(comboResolution.attackerRoll.roll)
    end
  end

  if not comboRollValue then
    local comboActor = comboReq.sender or comboReq.attacker or comboReq.mjName
    local comboShort = Ambiguate(tostring(comboActor or ""), "short")
    -- Inclure la borne supérieure lorsque plusieurs événements arrivent au même instant.
    local currentReq = pendingRequestMap and pendingRequestMap[tostring(currentRequestId or "")] or nil
    local upperTimeBound = currentReq and tonumber(currentReq.time) or nil
    for i = 1, #(UI.rollBuffer or {}) do
      local entry = UI.rollBuffer[i]
      if entry
        and (not excludeSet or not excludeSet[entry])
        and (not entry.playerAttackRequestId or entry.playerAttackRequestId == comboId)
        and entry.roller
        and entry.min == comboReq.min
        and entry.max == comboReq.max
        and (not upperTimeBound or (tonumber(entry.time) or 0) <= upperTimeBound)
        and Ambiguate(tostring(entry.roller), "short") == comboShort then
        comboRollValue = tonumber(entry.roll)
        foundEntry = entry
        break
      end
    end
  end

  return comboRollValue, comboReq, foundEntry
end

local function vigilance_crit(first, second)
  return first and first > 0 and second > 0 and math.max(first, second) or 0
end

function UI.StartMobSemiVigilance(requestId, choice)
  local request = UI.pendingMJRequests[requestId]
  if not request then return end
  local res = Core.CombatSession.start_mj_resolution(I.COMBAT_SESSION, requestId, I.getState(), choice.defense, 0, 0,
    GetTime(), UnitName("player"), function(name) return Ambiguate(tostring(name), "short") end)
  local protection = res and UI.RollMobProtection(request, res)
  if not protection then
    request.mobProtection, UI.pendingResolutions[requestId] = nil, nil
    return
  end
  res.defenderRoll = { roller = protection.name, roll = protection.raw, time = GetTime() }
  UI.TryResolve(requestId)
end

function UI.TryResolve(requestId)
  local res = UI.pendingResolutions[requestId]
  if not res then return end
  if not res.attackerRoll or not res.defenderRoll then return end

  local requestData = UI.pendingMJRequests[requestId]
  if requestData and requestData.npcTargetGuid then
    local mob = I.getState().mj_mobs[tonumber(requestData.selectedMobId or requestData.mobId)]
    if not mob or mob.npc_guid ~= requestData.npcTargetGuid then
      UI.pendingResolutions[requestId], UI.pendingMJRequests[requestId] = nil, nil
      I.l_print("spell_target_changed")
      if UI.NotifyCombatModalRefresh then UI.NotifyCombatModalRefresh() end
      return
    end
  end

  local critOff = res.attackerCritOff
  if critOff == nil then
    critOff = I.getState() and I.getState().crit_off_success or nil
  end
  local critDef = res.defenderCritDef
  local critDefReason = nil
  local attackRandName = (requestData and requestData.randName) or ""
  local attackerBonus = requestData and requestData.spell and (tonumber(requestData.spellBonus) or 0) or I.extract_bonus_from_label(attackRandName)
  local attackerCritOffFailure = tonumber(res.attackerCritOffFailure) or 0
  local attackerReason = requestData and requestData.attackerReason or nil
  if not (requestData and requestData.spell) and (not attackerReason or attackerReason == "") and UI.Buffs and UI.Buffs.GetBonusSourceText and attackerBonus ~= 0 then
    local sourceText = UI.Buffs.GetBonusSourceText(I.strip_bonus_from_rand_name(attackRandName))
    if sourceText and sourceText ~= "" then
      attackerReason = string.format("%s: %s", attackerBonus > 0 and "Bonus" or "Malus", sourceText)
    end
  end
  if requestData and requestData.isBehindAttack and res.defenderRandType == "DODGE" then
    attackerReason = I.append_reason_segment(attackerReason, I.l_get("mj_attack_back"))
  end
  local defenderBonus = tonumber(res.defenderBonus) or 0
  local attackTotal = (res.attackerRoll.roll or 0) + attackerBonus
  local defendTotal = (res.defenderRoll.roll or 0) + defenderBonus

  if requestData then
    local ancestors = type(requestData.comboAncestors) == "table" and requestData.comboAncestors or nil

    -- Les anciens formats décrivent l’ancêtre direct dans des champs séparés.
    if (not ancestors or #ancestors == 0) and tostring(requestData.comboWithRequestId or "") ~= "" then
      ancestors = {
        {
          requestId = tostring(requestData.comboWithRequestId or ""),
          sender = tostring(requestData.comboWithSender or ""),
          min = tonumber(requestData.comboAttackerMin),
          max = tonumber(requestData.comboAttackerMax),
          time = tonumber(requestData.comboAttackerTime),
          attackerCritOff = tonumber(requestData.comboAttackerCritOff),
          attackerCritOffFailure = tonumber(requestData.comboAttackerCritOffFailure) or 0,
        },
      }
    end

    if ancestors and #ancestors > 0 then
      local excludeSet = {}
      local upperTimeBound = tonumber(requestData.time)
      for i = 1, #ancestors do
        local ancestor = ancestors[i]
        local ancestorRoll = tonumber(ancestor.attackerRoll)

        if not ancestorRoll and UI.pendingResolutions then
          local resn = UI.pendingResolutions[tostring(ancestor.requestId or "")]
          if resn and resn.attackerRoll and resn.attackerRoll.roll then
            ancestorRoll = tonumber(resn.attackerRoll.roll)
          end
        end

        if not ancestorRoll then
          local ancestorShort = Ambiguate(tostring(ancestor.sender or ""), "short")
          for j = 1, #(UI.rollBuffer or {}) do
            local entry = UI.rollBuffer[j]
            if entry and not excludeSet[entry]
              and entry.roller
              and entry.min == ancestor.min
              and entry.max == ancestor.max
              and (not upperTimeBound or (tonumber(entry.time) or 0) <= upperTimeBound)
              and Ambiguate(tostring(entry.roller), "short") == ancestorShort then
              ancestorRoll = tonumber(entry.roll)
              excludeSet[entry] = true
              break
            end
          end
        end

        local ancCritOff = tonumber(ancestor.attackerCritOff)
        if ancCritOff ~= nil then
          local cur = tonumber(critOff)
          if cur == nil or ancCritOff > cur then
            critOff = ancCritOff
          end
        end
        local ancCritOffFailure = tonumber(ancestor.attackerCritOffFailure) or 0
        if ancCritOffFailure > attackerCritOffFailure then
          attackerCritOffFailure = ancCritOffFailure
        end

        ancestor.usedInResolution = ancestorRoll ~= nil
        if ancestorRoll then
          ancestorRoll = ancestorRoll + (tonumber(ancestor.attackerBonus) or 0)
          attackTotal = attackTotal + ancestorRoll
          local ancName = tostring(ancestor.sender or "allie")
          if ancName == "" then ancName = "allie" end
          attackerReason = I.append_reason_segment(attackerReason, string.format(I.l_get("combat_combo_bonus"), ancName, ancestorRoll))
        end
      end
    end
  end

  if UI.ModifyStatusResolution then attackTotal, defendTotal, critOff = UI.ModifyStatusResolution(res, requestData, false, attackTotal, defendTotal, critOff) end
  if res.defenderRandType == "DODGE" and requestData and requestData.isBehindAttack then
    local dodgeBackPercent = I.clamp_percent(res.defenderDodgeBackPercent, 50)
    defendTotal = math.floor(defendTotal * dodgeBackPercent / 100)
  end

  local defenderCritFailure = res.defenderCritDefFailure
  local protection = UI.RollMobProtection and UI.RollMobProtection(requestData, res)
  if protection then
    if protection.kind == "semi" then
      defendTotal, critDef, defenderCritFailure = protection.total, protection.crit, protection.critFailure
    else
      defendTotal = defendTotal + protection.total
      if protection.kind ~= "intervention" then critDef = vigilance_crit(critDef, protection.crit) end
    end
    critDefReason = I.l_get("mj_protection_rolled", UI.MobProtectionLabel(protection.kind),
      I.escape_chat_message(protection.name), protection.raw, protection.total)
  end
  if requestData and requestData.reduceDefenderCritFailure then
    defenderCritFailure = Core.LevelPassives.reduce_failure(defenderCritFailure)
  end
  if I.is_crit_debug_enabled() then
    local effectiveCritOff, effectiveCritDef = Core.Resolution.effective_crit_thresholds(
      critOff,
      critDef,
      attackerCritOffFailure,
      defenderCritFailure
    )
    I.print_private_debug_text(string.format(
      I.l_get("debug_crit_mj"),
      tostring(requestId),
      tonumber(attackTotal) or 0,
      tonumber(defendTotal) or 0,
      (tonumber(attackTotal) or 0) - (tonumber(defendTotal) or 0),
      tostring(tonumber(critOff) or 0),
      tostring(tonumber(defenderCritFailure) or 0),
      tostring(effectiveCritOff or "nil"),
      tostring(tonumber(critDef) or 0),
      tostring(tonumber(attackerCritOffFailure) or 0),
      tostring(effectiveCritDef or "nil")
    ))
  end

  local hit, diff, critCount, defCritCount = UI.ComputeResolution(
    attackTotal, defendTotal, critOff, critDef, attackerCritOffFailure, defenderCritFailure)
  if requestData and requestData.doubleAction == "no_crit" then critCount = 0 end
  if attackTotal == defendTotal then
    local tieText = string.format(
      I.l_get("combat_tie_reroll"),
      tonumber(attackTotal) or 0,
      tonumber(defendTotal) or 0,
      tostring(res.attacker or "Attaquant"),
      tostring(res.mobName or res.defender or "Defenseur")
    )
    if critDefReason then tieText = critDefReason .. " · " .. tieText end
    local isPublicTie = not (I.getState() and I.getState().resolution_private_print)
      and (I.getState() and I.getState().raid_announce) and (IsInRaid() or IsInGroup())
    UI.AnnounceResolution(tieText)
    if isPublicTie then
      UI.SendResolutionAddonMessage(requestId, "")
    elseif I.getState() and I.getState().resolution_private_print then
      local mjName = UnitName("player") or "MJ"
      send_private_resolution_addon_message("RAND_RESOLVE", requestId, mjName, tieText, res.attacker, res.defender)
    else
      UI.SendResolutionAddonMessage(requestId, tieText)
    end
    if requestData and requestData.spell then requestData.spellRoll = nil end
    res.attackerRoll = nil
    res.defenderRoll = nil
    if protection and protection.kind == "semi" then
      requestData.mobProtection = nil
    elseif protection and protection.kind ~= "intervention" then
      requestData.mobProtection.result = nil
    end
    return
  end
  local redirected = hit and protection and protection.kind ~= "intervention"
  if UI.NotifyStatusAttack and res.defendingMobId then
    UI.NotifyStatusAttack({kind="mob",id=tostring(res.defendingMobId),name=res.mobName}, requestId, hit and not redirected)
    if redirected then UI.NotifyStatusAttack(protection.target, requestId, true) end
  end
  local text = UI.FormatResolutionText(
    res.attacker, res.mobName,
    res.attackerRoll.roll, res.defenderRoll.roll,
    attackTotal, defendTotal,
    hit, diff, critCount, defCritCount,
    attackerReason)
  if critDefReason then text = critDefReason .. " · " .. text end
  if redirected then
    requestData.vigilanceTarget = protection.target
    requestData.vigilanceMob = protection.mob
    requestData.vigilanceImpact = protection.name
    res.vigilanceTarget, res.vigilanceMob = protection.target, protection.mob
    text = text .. " · " .. I.l_get("vigilance_impact", I.escape_chat_message(protection.name))
  end

  local isPublicAnnounce = not (I.getState() and I.getState().resolution_private_print)
    and (I.getState() and I.getState().raid_announce) and (IsInRaid() or IsInGroup())
  UI.AnnounceResolution(text)
  if isPublicAnnounce then
    UI.SendResolutionAddonMessage(requestId, "")
  elseif I.getState() and I.getState().resolution_private_print then
    local mjName = UnitName("player") or "MJ"
    send_private_resolution_addon_message("RAND_RESOLVE", requestId, mjName, text, res.attacker, res.defender)
    UI.SendResolutionAddonMessage(requestId, "")
  else
    UI.SendResolutionAddonMessage(requestId, text)
  end

  UI.ResolveRandDamage(requestData, res, hit, critCount, defCritCount)
  if UI.SendDoubleActionResult then UI.SendDoubleActionResult(requestData, hit and critCount > 0) end
  local spellText = UI.NotifySpellResolved and UI.NotifySpellResolved(requestData, hit, critCount, defCritCount)
  I.record_action_history({
    kind = "mj_resolution",
    actor = res.attacker,
    target = res.defender,
    mobName = res.mobName,
    randName = attackRandName,
    attackRoll = res.attackerRoll.roll,
    defendRoll = res.defenderRoll.roll,
    attackTotal = attackTotal,
    defendTotal = defendTotal,
    resultText = spellText and (text .. "\n" .. I.escape_chat_message(spellText)) or text,
    isBehindAttack = requestData and requestData.isBehindAttack and true or false,
    replay = requestData and {
      kind = "rand_request",
      sender = requestData.sender,
      randName = requestData.randName,
      min = requestData.min,
      max = requestData.max,
      attackerCritOff = requestData.attackerCritOff,
      attackerCritDef = requestData.attackerCritDef,
      attackerCritOffFailure = requestData.attackerCritOffFailure,
      reduceDefenderCritFailure = requestData.reduceDefenderCritFailure,
      attackerReason = requestData.attackerReason,
      spell = requestData.spell and Core.Spells.normalize(requestData.spell),
      spellBonus = requestData.spellBonus,
      randDamage = requestData.randDamage,
      damageCombatId = requestData.damageCombatId,
      mobName = requestData.mobName,
      mobSyncId = requestData.mobSyncId,
      mobId = requestData.mobId,
      isBehindAttack = requestData.isBehindAttack,
      comboWithRequestId = requestData.comboWithRequestId,
      comboWithSender = requestData.comboWithSender,
    } or nil,
  })

  if type(UI.recentMobAttackRequests) == "table" then
    UI.recentMobAttackRequests[requestId] = nil
  end
  UI.pendingResolutions[requestId] = nil
  UI.pendingMJRequests[requestId] = nil
end

-- Retrouver la défense du joueur même si son rand porte une variante du nom utilisé par le MJ.
local PLAYER_DEFENSE_RAND_NAME_ALIASES = {
  PHY_DEF = { "Défense physique", "Defense physique", "Def phys", "Déf phys", "Def physique", "Déf physique" },
  MAG_DEF = { "Défense magique", "Defense magique", "Def mag", "Déf mag", "Def magique", "Déf magique" },
  DODGE = { "Esquive", "Dodge" },
}

function UI.GetPlayerDefenseRange(defenderRandType)
  if defenderRandType == "DODGE" and Core.has_heavy_armor_penalty(I.getState()) then return 1, 50 end
  local primary = get_defense_rand_name(defenderRandType)
  local _, eMin, eMax = UI.FindDefaultRandByName(primary)
  if eMin and eMax then
    return eMin, eMax
  end
  -- Vérifier aussi les noms abrégés avant de proposer le jet par défaut.
  local aliases = PLAYER_DEFENSE_RAND_NAME_ALIASES[defenderRandType]
  if type(aliases) == "table" then
    for i = 1, #aliases do
      local alias = aliases[i]
      if alias and alias ~= primary then
        local _, aMin, aMax = UI.FindDefaultRandByName(alias)
        if aMin and aMax then
          return aMin, aMax
        end
      end
    end
  end
  return 1, 100
end

function UI.StartPlayerDefenseResolution(requestId, defenderRandType, defMin, defMax)
  if UI.CanActorDefend and not UI.CanActorDefend(Core.Spells.get_list(I.getState()), defenderRandType) then return end
  if Core.CombatSession and Core.CombatSession.start_player_defense_resolution then
    Core.CombatSession.start_player_defense_resolution(
      I.COMBAT_SESSION,
      requestId,
      I.getState(),
      defenderRandType,
      defMin,
      defMax,
      GetTime(),
      UnitName("player") or "Player",
      function(name)
        return Ambiguate(tostring(name), "short")
      end
    )
    local resolution = UI.pendingPlayerResolutions[requestId]
    if resolution then resolution.defendingProfile = Core.Spells.get_list(I.getState()) end
    return
  end
end

function UI.StartSemiVigilanceDefense(requestId, vigilance)
  local res = Core.CombatSession.start_player_defense_resolution(
    I.COMBAT_SESSION, requestId, I.getState(), vigilance.defense, 0, 0, GetTime(), UnitName("player"),
    function(name) return Ambiguate(tostring(name), "short") end)
  if not res then return end
  res.defendingProfile = Core.Spells.get_list(I.getState())
  res.defenderRoll = { roller = vigilance.name, roll = vigilance.raw, time = GetTime() }
end

function UI.TryResolvePlayerDefense(requestId)
  local res = UI.pendingPlayerResolutions[requestId]
  if not res or res.offeringVigilanceRerolls then return end
  if not res.attackerRoll or not res.defenderRoll then return end
  local requestData = UI.pendingPlayerDefenseRequests[requestId]
  local vigilance = requestData and requestData.vigilance
  if vigilance and vigilance.waiting then return end
  if vigilance and vigilance.total == nil then vigilance = nil end
  local semi = vigilance and vigilance.kind == "semi"
  local combined = vigilance and not semi
  if not combined and (res.failureReroll or vigilance and vigilance.retry) then return end

  local interventionBonus, interventionNames = 0, nil
  if UI.LevelInterventionDefense then
    interventionBonus, interventionNames = UI.LevelInterventionDefense(requestData)
    res.waitingForIntervention = interventionBonus == nil or nil
    if res.waitingForIntervention then return end
  end

  local critOff = res.attackerCritOff
  local critDef = res.defenderCritDef
  critDef = select(1, I.get_adjusted_crit_threshold("crit_def_success", critDef)) or critDef
  local critDefFailure = res.defenderCritDefFailure
  if semi then
    critDef, critDefFailure = vigilance.crit, vigilance.critFailure
  elseif vigilance then
    critDef = vigilance_crit(critDef, vigilance.crit)
  end
  local attackerBonus = tonumber(requestData and requestData.attackerBonus) or 0
  local defenderBonus = 0
  local attackerReason = nil
  local defenderReason = nil
  if not semi and UI.Buffs and UI.Buffs.GetTotalBonusForRand then
    local defenseRandName = get_defense_rand_name(res.defenderRandType)
    local totalBonus = UI.Buffs.GetTotalBonusForRand(defenseRandName)
    defenderBonus = tonumber(totalBonus) or 0
    if UI.Buffs.GetBonusSourceText then
      local sourceText = UI.Buffs.GetBonusSourceText(defenseRandName)
      if sourceText and sourceText ~= "" and defenderBonus ~= 0 then
        defenderReason = string.format("%s: %s", defenderBonus > 0 and "Bonus" or "Malus", sourceText)
      end
    end
  end

  local attackerCritOffFailure = tonumber(res.attackerCritOffFailure) or 0
  local attackTotal = (res.attackerRoll.roll or 0) + attackerBonus
  local defendTotal = (res.defenderRoll.roll or 0) + defenderBonus

  -- Mémoriser les jets utilisés pour les retirer après une résolution réussie.
  local usedBufferEntries, comboMobAttacks = {}, {}
  if res.attackerRoll then
    usedBufferEntries[res.attackerRoll] = true
  end

  if requestData then
    -- Toute entrée ajoutée à excludeSet figure aussi dans usedBufferEntries.
    local excludeSet = usedBufferEntries

    -- Remonter chaque lien jusqu’au début du combo.
    local chainId = tostring(requestData.comboWithRequestId or "")
    local visitedChain = {}
    local comboNameParts = {}
    while chainId ~= "" and not visitedChain[chainId] do
      visitedChain[chainId] = true
      local comboRollValue, comboReq, usedEntry = resolve_combo_roll_value(
        chainId,
        requestId,
        UI.pendingPlayerDefenseRequests,
        UI.pendingPlayerResolutions,
        UI.recentMjAttackRequests,
        requestData,
        excludeSet
      )

      local comboResolution = UI.pendingPlayerResolutions and UI.pendingPlayerResolutions[chainId] or nil
      local comboCritOff = nil
      if type(comboReq) == "table" then
        comboCritOff = tonumber(comboReq.attackerCritOff)
      end
      if comboCritOff == nil and type(comboResolution) == "table" then
        comboCritOff = tonumber(comboResolution.attackerCritOff)
      end
      if comboCritOff ~= nil then
        local currentCritOff = tonumber(critOff)
        if currentCritOff == nil or comboCritOff > currentCritOff then
          critOff = comboCritOff
        end
      end

      local comboCritOffFailure = nil
      if type(comboReq) == "table" then
        comboCritOffFailure = tonumber(comboReq.attackerCritOffFailure)
      end
      if comboCritOffFailure == nil and type(comboResolution) == "table" then
        comboCritOffFailure = tonumber(comboResolution.attackerCritOffFailure)
      end
      if comboCritOffFailure ~= nil then
        attackerCritOffFailure = math.max(attackerCritOffFailure, comboCritOffFailure)
      end

      if comboRollValue then
        if comboReq and comboReq.managedMobAttack then comboMobAttacks[#comboMobAttacks + 1] = comboReq end
        if usedEntry then
          excludeSet[usedEntry] = true
        end
        comboRollValue = comboRollValue + (tonumber(comboReq and comboReq.attackerBonus) or 0)
        attackTotal = attackTotal + comboRollValue
        local comboName = tostring((type(comboReq) == "table" and comboReq.mobName) or requestData.comboWithSender or "allie")
        comboNameParts[#comboNameParts + 1] = string.format("%s (+%d)", comboName, comboRollValue)
      end

      chainId = (type(comboReq) == "table") and tostring(comboReq.comboWithRequestId or "") or ""
    end

    if #comboNameParts > 0 then
      attackerReason = I.append_reason_segment(attackerReason, "Combo: " .. table.concat(comboNameParts, ", "))
    end
  end

  if Core.LevelPassives and Core.LevelPassives.choice(Core.Spells.get_list(I.getState()), 70) == "protection_70" then
    attackerCritOffFailure = Core.LevelPassives.reduce_failure(attackerCritOffFailure)
  end
  if UI.ModifyStatusResolution then attackTotal, defendTotal, critOff = UI.ModifyStatusResolution(res, requestData, true, attackTotal, defendTotal, critOff) end
  if semi then defendTotal = vigilance.total end
  if res.defenderRandType == "DODGE" and requestData and requestData.isBehindAttack then
    local dodgeBackPercent = Core.Spells.dodge_back_percent(I.getState())
    defendTotal = math.floor(defendTotal * dodgeBackPercent / 100)
    defenderReason = I.append_reason_segment(defenderReason, string.format(I.l_get("combat_behind_dodge"), dodgeBackPercent))
  end
  if interventionNames then
    defendTotal = defendTotal + interventionBonus
    defenderReason = I.append_reason_segment(defenderReason, I.l_get("level_intervention_bonus", interventionNames, interventionBonus))
  end
  if vigilance then
    if not semi then defendTotal = defendTotal + vigilance.total end
    local key = semi and "vigilance_defense_instead" or "vigilance_defense_bonus"
    defenderReason = I.append_reason_segment(defenderReason, I.l_get(key, I.escape_chat_message(vigilance.name), vigilance.total, critDef))
  end

  if I.is_crit_debug_enabled() then
    local effectiveCritOff, effectiveCritDef = Core.Resolution.effective_crit_thresholds(
      critOff,
      critDef,
      attackerCritOffFailure,
      critDefFailure
    )
    I.print_private_debug_text(string.format(
      I.l_get("debug_crit_defense"),
      tostring(requestId),
      tonumber(attackTotal) or 0,
      tonumber(defendTotal) or 0,
      (tonumber(attackTotal) or 0) - (tonumber(defendTotal) or 0),
      tostring(tonumber(critOff) or 0),
      tostring(tonumber(critDefFailure) or 0),
      tostring(effectiveCritOff or "nil"),
      tostring(tonumber(critDef) or 0),
      tostring(tonumber(attackerCritOffFailure) or 0),
      tostring(effectiveCritDef or "nil")
    ))
  end

  local hit, diff, critCount, defCritCount = UI.ComputeResolution(
    attackTotal, defendTotal, critOff, critDef, attackerCritOffFailure, critDefFailure)
  if combined and (res.failureReroll or vigilance.retry) then
    if defendTotal <= attackTotal then return end
    -- Une réussite suffit à fermer les propositions dont le jet n’est pas encore parti.
    res.offeringVigilanceRerolls = true
    UI.CancelUnlaunchedDefenseReroll(res.failureReroll)
    UI.CancelVigilanceReroll(requestData, vigilance)
    res.offeringVigilanceRerolls = nil
    if res.failureReroll or vigilance.retry then return end
  end
  if attackTotal == defendTotal then
    local tieText = string.format(
      I.l_get("combat_tie_reroll"),
      tonumber(attackTotal) or 0,
      tonumber(defendTotal) or 0,
      tostring(res.mobName or res.attacker or "Attaquant"),
      I.local_display_name(res.defender or "Defenseur")
    )
    local isPublicTie = not (I.getState() and I.getState().resolution_private_print)
      and (I.getState() and I.getState().raid_announce) and (IsInRaid() or IsInGroup())
    UI.AnnounceResolution(tieText)
    if isPublicTie then
      UI.SendPlayerDefenseResolutionAddonMessage(requestId, "")
    elseif I.getState() and I.getState().resolution_private_print then
      local defenderName = I.get_player_display_name()
      send_private_resolution_addon_message("MJ_ATTACK_RESOLVE", requestId, defenderName, tieText, res.attacker, res.defender)
    else
      UI.SendPlayerDefenseResolutionAddonMessage(requestId, tieText)
    end
    res.attackerRoll = nil
    res.defenderRoll = nil
    if requestData then requestData.attackerRoll, requestData.defenseRolling = nil, nil end
    if vigilance then
      UI.pendingPlayerResolutions[requestId], requestData.vigilance = nil, nil
      UI.BeginVigilanceDefense(requestData)
    end
    if UI.ShowPlayerDefensePrompt then UI.ShowPlayerDefensePrompt(requestId) end
    return
  end

  if hit then
    if vigilance then
      -- Lancer les deux propositions avant qu’une réponse puisse clore l’attaque.
      res.offeringVigilanceRerolls = true
      if not semi then UI.OfferFailedDefenseReroll(requestData, res) end
      UI.RequestVigilanceReroll(requestData, vigilance)
      res.offeringVigilanceRerolls = nil
      if res.failureReroll or vigilance.retry then return end
    elseif UI.OfferFailedDefenseReroll and UI.OfferFailedDefenseReroll(requestData, res) then return end
  end
  if res.failureRerollUsed or semi and vigilance.rerolled then
    defenderReason = I.append_reason_segment(defenderReason, I.l_get("level_reroll_kept", res.defenderRoll.roll))
  end
  if UI.ApplyStatusAttack then
    UI.ApplyStatusAttack(res.defendingProfile or Core.Spells.get_list(I.getState()), requestId, hit and not vigilance)
  end
  local attackerName = (res.mobName and res.mobName ~= "") and res.mobName or (res.attacker or "Mob")
  local text = UI.FormatResolutionText(
    attackerName, I.local_display_name(res.defender),
    res.attackerRoll.roll, res.defenderRoll.roll,
    attackTotal, defendTotal,
    hit, diff, critCount, defCritCount,
    attackerReason, defenderReason)
  if hit and vigilance then
    text = text .. " · " .. I.l_get("vigilance_impact", I.escape_chat_message(vigilance.name))
  end

  local isPublicAnnounce = not (I.getState() and I.getState().resolution_private_print)
    and (I.getState() and I.getState().raid_announce) and (IsInRaid() or IsInGroup())
  UI.AnnounceResolution(text)
  if isPublicAnnounce then
    I.record_action_history({
      kind = "mj_attack_result",
      actor = UnitName("player") or "Player",
      resultText = text,
    })
    UI.SendPlayerDefenseResolutionAddonMessage(requestId, "")
  elseif I.getState() and I.getState().resolution_private_print then
    local defenderName = I.get_player_display_name()
    send_private_resolution_addon_message("MJ_ATTACK_RESOLVE", requestId, defenderName, text, res.attacker, res.defender)
  else
    UI.SendPlayerDefenseResolutionAddonMessage(requestId, text)
  end

  if not hit and requestData and UI.RecordResourceDefense then
    UI.RecordResourceDefense(requestId, res.defendingProfile, res.attacker, defCritCount > 0)
  end
  if UI.ReportMobAttackResult then
    for index = #comboMobAttacks, 1, -1 do
      UI.ReportMobAttackResult(comboMobAttacks[index], hit, critCount, defCritCount, res.defendingProfile,
        hit and vigilance and requestId, hit and vigilance and vigilance.key)
    end
    UI.ReportMobAttackResult(requestData, hit, critCount, defCritCount, res.defendingProfile,
      hit and vigilance and requestId, hit and vigilance and vigilance.key)
  end

  -- Retirer le jet principal et ceux du combo pour éviter leur réemploi lors d’une autre résolution.
  for i = #(UI.rollBuffer or {}), 1, -1 do
    if usedBufferEntries[UI.rollBuffer[i]] then
      table.remove(UI.rollBuffer, i)
    end
  end

  -- Retirer tous les maillons du combo résolu par cette défense.
  if requestData then
    local chainCleanId = tostring(requestData.comboWithRequestId or "")
    local cleanVisited = {}
    while chainCleanId ~= "" and not cleanVisited[chainCleanId] do
      cleanVisited[chainCleanId] = true
      local chainEntry = type(UI.pendingPlayerDefenseRequests) == "table" and UI.pendingPlayerDefenseRequests[chainCleanId] or nil
      local nextId = chainEntry and tostring(chainEntry.comboWithRequestId or "") or ""
      if type(UI.pendingPlayerDefenseRequests) == "table" then
        UI.completedPlayerDefenses[chainCleanId] = chainEntry and chainEntry.defenseCombatId or false
        UI.pendingPlayerDefenseRequests[chainCleanId] = nil
      end
      if type(UI.pendingPlayerResolutions) == "table" then
        UI.pendingPlayerResolutions[chainCleanId] = nil
      end
      chainCleanId = nextId
    end
  end
  UI.pendingPlayerResolutions[requestId] = nil
  UI.completedPlayerDefenses[requestId] = requestData and requestData.defenseCombatId or false
  UI.pendingPlayerDefenseRequests[requestId] = nil
  if UI.RefreshPlayerDefenseQueue then UI.RefreshPlayerDefenseQueue() end
end

function UI.ReplayActionHistoryEntry(entry)
  local replay = entry and entry.replay
  if type(replay) ~= "table" then
    return false
  end

  if replay.kind == "rand_request" then
    local sender = tostring(replay.sender or "Player")
    local requestId = nil
    if Core.CombatSession and Core.CombatSession.next_rand_request_id then
      requestId = Core.CombatSession.next_rand_request_id(I.COMBAT_SESSION, sender)
    else
      I.COMBAT_SESSION.mjRequestCounter = (tonumber(I.COMBAT_SESSION.mjRequestCounter) or 0) + 1
      requestId = tostring(sender) .. "_" .. tostring(I.COMBAT_SESSION.mjRequestCounter)
    end

    UI.pendingMJRequests[requestId] = {
      id = requestId,
      sender = sender,
      randName = replay.randName,
      min = replay.min,
      max = replay.max,
      attackerCritOff = replay.attackerCritOff,
      attackerCritDef = replay.attackerCritDef,
      attackerCritOffFailure = replay.attackerCritOffFailure,
      reduceDefenderCritFailure = replay.reduceDefenderCritFailure,
      attackerReason = replay.attackerReason,
      spell = replay.spell and Core.Spells.normalize(replay.spell),
      spellBonus = replay.spellBonus,
      randDamage = Core.Damage.normalize_rand(replay.randDamage),
      damageCombatId = replay.damageCombatId,
      mobName = replay.mobName,
      mobSyncId = replay.mobSyncId,
      mobId = replay.mobId,
      isBehindAttack = replay.isBehindAttack and true or false,
      comboWithRequestId = replay.comboWithRequestId,
      comboWithSender = replay.comboWithSender,
      time = GetTime(),
      selectedMobId = I.resolve_pending_request_selected_mob_id(I.getState(), replay.mobId, replay.mobName),
    }
    if UI.ShowMJNotification then
      UI.ShowMJNotification(requestId)
    end
    return true
  end

  if replay.kind == "mj_attack_request" then
    local requestId = UI.SendMJAttackRequest(
      replay.target,
      replay.attackType,
      replay.min,
      replay.max,
      replay.mobName,
      replay.critOff,
      replay.critDef,
      replay.isBehindAttack,
      replay.critOffFailure,
      replay.preferMobCombo,
      replay.noDodgeAttack,
      replay.noDefenseAttack,
      replay.mobId,
      replay.spell,
      replay.vigilanceExclusion
    )
    if requestId then
      if UI.RollWithStatuses then UI.RollWithStatuses(replay.min, replay.max, { name = replay.randName, offensive = true }) else RandomRoll(replay.min, replay.max) end
      return true
    end
  end

  return false
end

-- -----------------------------------------------------------------------------
-- Réception des jets de dés
-- -----------------------------------------------------------------------------
local mjRollListenerFrame = CreateFrame("Frame")
mjRollListenerFrame:RegisterEvent("CHAT_MSG_SYSTEM")
mjRollListenerFrame:SetScript("OnEvent", function(_, _, message)
  local roller, roll, rMin, rMax = I.parse_roll_message(message)
  if not roller then return end

  if UI.FilterConditionRoll then roll = UI.FilterConditionRoll(roller, roll, rMin, rMax, "resolver"); if roll == nil then return end end
  add_roll_to_buffer(roller, roll, rMin, rMax)

  local shortRoller = Ambiguate(tostring(roller), "short")
  local myName = Ambiguate(UnitName("player") or "", "short")

  -- Tout jet du joueur local en combat marque son tour comme joué, quelle que soit son origine.
  -- Marquer de nouveau le même tour est sans effet.
  if shortRoller == myName then
    local combatState = UI.combatState
    if combatState and combatState.active then
      I.mark_combat_player_played(myName, combatState.round, combatState.side)
      if UI.MarkMovementRolled then
        UI.MarkMovementRolled(rMin, rMax)
      end
      if UI.NotifyCombatModalRefresh then
        UI.NotifyCombatModalRefresh()
      end
    end
  end

  local function pick_oldest_matching_resolution(resolutionMap, matcher)
    local chosenId = nil
    local chosenStart = nil
    for requestId, res in pairs(resolutionMap or {}) do
      if matcher(res) then
        local startedAt = tonumber(res and res.startTime) or 0
        local sequence = tonumber(res and (res.rollSequence or res.sequence)) or 0
        local previous = chosenId and resolutionMap[chosenId]
        local previousSequence = tonumber(previous and (previous.rollSequence or previous.sequence)) or 0
        if chosenId == nil or startedAt < chosenStart or startedAt == chosenStart and sequence < previousSequence then
          chosenId = requestId
          chosenStart = startedAt
        end
      end
    end
    return chosenId
  end

  if I.getState() and I.getState().mj_enabled then
    local rageClaim = UI.CaptureStatusRageRoll and UI.CaptureStatusRageRoll(UI.rollBuffer[1])
    local spellClaim = rageClaim or UI.CaptureSpellSaveRoll(UI.rollBuffer[1]) or UI.CaptureSpellRoll(UI.rollBuffer[1])
    local attackerReqId = not spellClaim and pick_oldest_matching_resolution(UI.pendingResolutions, function(res)
      if not res or res.attackerRoll then
        return false
      end
      local attackerShort = Ambiguate(tostring(res.attacker or ""), "short")
      return shortRoller == attackerShort and rMin == res.attackerMin and rMax == res.attackerMax
    end)
    if attackerReqId then
      local res = UI.pendingResolutions[attackerReqId]
      if res then
        res.attackerRoll = { roller = roller, roll = roll, min = rMin, max = rMax, time = GetTime() }
        UI.TryResolve(attackerReqId)
      end
    end

    local defenderReqId = not spellClaim and pick_oldest_matching_resolution(UI.pendingResolutions, function(res)
      if not res or res.defenderRoll then
        return false
      end
      return shortRoller == myName and rMin == res.defenderMin and rMax == res.defenderMax
    end)
    if defenderReqId then
      local res = UI.pendingResolutions[defenderReqId]
      if res then
        res.defenderRoll = { roller = roller, roll = roll, min = rMin, max = rMax, time = GetTime() }
        UI.TryResolve(defenderReqId)
      end
    end
  end

  local attackRequestId = pick_oldest_matching_resolution(UI.pendingPlayerDefenseRequests, function(req)
    return req and not req.attackerRoll and shortRoller == Ambiguate(tostring(req.attacker or ""), "short")
      and rMin == req.min and rMax == req.max
  end)
  if attackRequestId then
    local request, entry = UI.pendingPlayerDefenseRequests[attackRequestId], UI.rollBuffer[1]
    request.attackerRoll, entry.playerAttackRequestId = entry, attackRequestId
    local waiting = UI.pendingPlayerResolutions[attackRequestId]
    if waiting then waiting.attackerRoll = entry; UI.TryResolvePlayerDefense(attackRequestId) end
  end

  local playerAttackerReqId = not attackRequestId and pick_oldest_matching_resolution(UI.pendingPlayerResolutions, function(res)
    if not res or res.attackerRoll then
      return false
    end
    local attackerShort = Ambiguate(tostring(res.attacker or ""), "short")
    return shortRoller == attackerShort and rMin == res.attackerMin and rMax == res.attackerMax
  end)
  if playerAttackerReqId then
    local res = UI.pendingPlayerResolutions[playerAttackerReqId]
    if res then
      res.attackerRoll = { roller = roller, roll = roll, min = rMin, max = rMax, time = GetTime() }
      UI.TryResolvePlayerDefense(playerAttackerReqId)
    end
  end

  local playerDefenderReqId = pick_oldest_matching_resolution(UI.pendingPlayerResolutions, function(res)
    if not res or res.defenderRoll then
      return false
    end
    return shortRoller == myName and rMin == res.defenderMin and rMax == res.defenderMax
  end)
  if playerDefenderReqId then
    local res = UI.pendingPlayerResolutions[playerDefenderReqId]
    if res then
      res.defenderRoll = { roller = roller, roll = roll, min = rMin, max = rMax, time = GetTime() }
      local request = UI.pendingPlayerDefenseRequests[playerDefenderReqId]
      if request then request.defenseRolling = nil end
      UI.TryResolvePlayerDefense(playerDefenderReqId)
    end
  end
end)
