local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, D, A = UI._internals, Core.Spells, Core.Damage, Core.SpellActions
local L = _G.EasySanaluneLocale.get

local combatId, serial
local attacks, reports = {}, {}

local function sync()
  local combat = UI.GetCombatState()
  local id = combat.active and tostring(combat.combatId or "") or nil
  if id ~= combatId then combatId, attacks, reports = id, {}, {} end
  return combat
end

local function owns_combat(combat)
  return combat.active and I.getState().mj_enabled and UI.SpellSamePlayer(combat.startedBy, UnitName("player"))
end

local function lookup(id)
  return (I.getState().mj_mobs or {})[tonumber(id)]
end

local function request_for(mobId, mob, spell, targets)
  local combat = UI.GetCombatState()
  spell = S.normalize(spell)
  spell.damageBonus = Core.Modifiers.damage_bonus(mob, spell)
  local mobTargets = {}
  for _, target in ipairs(targets) do
    if target.kind == "mob" then mobTargets[target.id] = lookup(target.id) end
  end
  spell.castTargets = targets
  return { mobCaster = mob, casterMobId = mobId, spell = spell, sender = UnitName("player"), spellMobTargets = mobTargets,
    spellPhase = { combatId = tostring(combat.combatId or ""), round = combat.round, side = combat.side } }
end

local function finish(request, outcome, critCount)
  if lookup(request.casterMobId) ~= request.mobCaster then return end
  local text = UI.NotifySpellOutcome(request, outcome, critCount)
  if text and not request.combatReport then I.record_action_history({ kind = "spell_effect", actor = request.mobCaster.name, resultText = I.escape_chat_message(text) }) end
end

function UI.PrepareMobAttack(id, mobId, key, name, entry)
  local mob = lookup(mobId)
  local spell = entry and S.normalize(entry) or mob and Core.MJ.basic_attack(mob, key)
  if not spell then return nil end
  if not mob or not owns_combat(sync()) then I.l_print("spell_combat_required"); return false end
  if UI.CheckSpellControl and not UI.CheckSpellControl(mob, spell) then return false end
  local unit = UI.SpellGroupUnit(name)
  local guid = unit and UnitGUID(unit)
  if not guid or not UI.IsAddonCompatible(name) then
    I.l_print("addon_update_required", I.escape_chat_message(name))
    return false
  end
  local request = request_for(mobId, mob, spell, { { kind = "player", id = guid, name = name } })
  request.id, request.mobDefenseId = id, id
  attacks[id] = request
  return spell.name
end

function UI.CancelManagedMobAttack(id)
  attacks[id] = nil
end

function UI.ReportMobAttackResult(request, hit, critCount, defCritCount, profileList, vigilanceHead, vigilanceKey)
  local ability = request and request.managedMobAttack
  if not ability or not sync().active then return end
  local id, mj = request.id or request.requestId, request.attacker or request.mjName
  if not id or reports[id] or not UI.IsSpellMJPeer(mj) or request.mobAttackCombatId ~= combatId then return end
  if not vigilanceHead then UI.TrackDamageCast(id, mj, ability, profileList) end
  local outbound = { mj = mj, combatId = combatId }
  local packet = S.encode_fields({ "MOB_RESULT", "1", id, combatId, hit and "1" or "0", critCount, defCritCount, vigilanceHead or nil, vigilanceKey or nil })
  reports[id] = outbound
  local function retry(attempt)
    if not sync().active or reports[id] ~= outbound or combatId ~= outbound.combatId then return end
    if attempt > 3 then
      reports[id] = nil
      I.l_print("mj_mob_result_unconfirmed")
      return
    end
    UI.SendSpellPacket(packet, mj)
    C_Timer.After(1.2, function() retry(attempt + 1) end)
  end
  retry(1)
end

function UI.HandleMobActionMessage(message, channel, sender)
  local kind = message:match("^([^|]+)|")
  if kind ~= "MOB_RESULT" and kind ~= "MOB_RESULT_ACK" then return false end
  if channel ~= "WHISPER" or #message > 255 then return true end
  local combat = sync()
  local f = S.decode_fields(message)
  if not combat.active or f[2] ~= "1" or f[4] ~= combatId then return true end
  local id = f[3]
  if kind == "MOB_RESULT_ACK" then
    local report = reports[id]
    if #f == 4 and report and UI.SpellSamePlayer(sender, report.mj) then reports[id] = nil end
    return true
  end
  local request = attacks[id]
  local crit, defCrit = D.amount(f[6]), D.amount(f[7])
  local unit = UI.SpellGroupUnit(sender)
  if (#f ~= 7 and #f ~= 9) or not request or not owns_combat(combat) or not unit or UnitGUID(unit) ~= request.spell.castTargets[1].id
      or (f[5] ~= "1" and f[5] ~= "0") or not crit or not defCrit or crit > 5 or defCrit > 5
      or f[5] == "1" and defCrit ~= 0 or f[5] == "0" and crit ~= 0 then return true end
  if not request.resultReceived then
    if #f == 9 then
      if f[5] ~= "1" then return true end
      local protector = UI.VigilanceMobTarget(f[8], f[9], id, sender)
      if not protector then return true end
      request.vigilanceTarget, request.vigilanceImpact = protector, protector.name
    end
    request.resultReceived = true
    finish(request, S.classify(f[5] == "1", crit, defCrit, S.has_rcc(request.spell)), crit)
  end
  UI.SendSpellPacket(S.encode_fields({ "MOB_RESULT_ACK", "1", id, combatId }), sender)
  return true
end

function UI.MobSpellNeedsTarget(spell)
  if spell.targeting or spell.damageType ~= "support" then return true end
  for _, key in ipairs(S.OUTCOMES) do
    local hit = D.spell_hit(spell, key)
    if A.has_target(spell.actions[key]) or D.has_target_hit(hit) then return true end
  end
  return false
end

function UI.CastMobSpell(mobId, entry, target, released, rangeChecked)
  if S.is_retired(entry) then return false end
  local combat, mob = sync(), lookup(mobId)
  if not mob or not owns_combat(combat) then I.l_print("spell_combat_required"); return false end
  if UI.CastRageAttack and UI.ActorStatusFlags(mob).enraged and not released then return UI.CastRageAttack(mob) end
  local spell = S.normalize(entry)
  if not spell or spell.kind ~= "active" or spell.damageType == "custom" then return false end
  if spell.id == S.STAND_SPELL_ID then return UI.CastStandBuiltin(mobId) end
  if not UI.CheckSpellTiming(mob, spell, released) then return false end
  if D.spell_has_damage(spell) and #spell.damageTags == 0 then I.l_print("damage_tags_required"); return false end
  local support, fixed = spell.damageType == "support", A.fixed_attack_defense(spell)
  if spell.targeting then
    spell.castTargets, spell.castCenter = target and target.targets or {}, target and target.center
    if not UI.ValidateConfiguredSpellTargets(spell, UnitName("player"), mob) then I.l_print("spell_target_changed"); return false end
    for _, chosen in ipairs(spell.castTargets) do
      if chosen.kind == "player" and not UI.SupportsConfiguredSpellTargets(chosen.name) then
        I.l_print("spell_targeting_update"); return false
      end
    end
    if not rangeChecked then
      local checked = UI.CheckSpellRanges(spell, UI.GetConfiguredSpellRangeTargets(spell), mob, function(ok)
        if not ok or lookup(mobId) ~= mob or not UI.CastMobSpell(mobId, entry, target, released, true) then
          if released then UI.SpellTimingFailed(released) end
        end
      end)
      if checked == nil then return true end
      if not checked then return false end
    end
  end
  local targetUnit = target and target.kind == "player" and UI.SpellGroupUnit(target.name)
  if target and target.kind == "player" and (not targetUnit or UnitGUID(targetUnit) ~= target.id
      or not UI.IsAddonCompatible(target.name)) then
    I.l_print("addon_update_required", I.escape_chat_message(target.name))
    return false
  end
  if not spell.targeting and (not target and UI.MobSpellNeedsTarget(spell) or target and (target.kind ~= "mob" and target.kind ~= "player"
      or target.kind == "mob" and not lookup(target.id))) then
    I.l_print("spell_target_changed"); return false
  end
  if not spell.targeting and target and spell.range and not rangeChecked then
    local checked = UI.CheckSpellRanges(spell, { target }, mob, function(ok)
      if not ok or lookup(mobId) ~= mob or not UI.CastMobSpell(mobId, entry, target, released, true) then
        if released then UI.SpellTimingFailed(released) end
      end
    end)
    if checked == nil then return true end
    if not checked then return false end
  end
  if UI.pendingRand and GetTime() - (UI.pendingRand.time or 0) <= 8 then I.l_print("spell_follow_busy"); return false end
  if spell.castTurns > 0 and not released then return UI.QueueMobSpellIncantation(mobId, mob, spell, target) end
  if fixed then
    local request = request_for(mobId, mob, spell, spell.targeting and spell.castTargets or target and { target } or {})
    serial = (serial or 0) + 1
    request.id = "mob-fixed-" .. tostring(serial)
    UI.SpellTimingAccepted(mob, spell, released)
    UI.ResolveConfiguredSpellAttack(request)
    return true
  end
  if not support and not spell.targeting then
    if not targetUnit then return false end
    local key = spell.damageType == "magic" and "ATK_MAG" or "ATK_PHY"
    local low, high = Core.parse_command(mob.rands and mob.rands[key] or "1-100")
    if not low then I.l_print("spell_attack_missing"); return false end
    local id = UI.SendMJAttackRequest(target.name, key, low, high, mob.name, mob.crit_off_success, mob.crit_def_success,
      false, mob.crit_off_failure_visual, false, false, false, mobId, spell)
    if not id then return false end
    UI.SpellTimingAccepted(mob, spell, released)
    if UI.RollWithStatuses then UI.RollWithStatuses(low, high, { book = mob, name = spell.name, kind = key, offensive = true, targetKey = target and target.id }) else RandomRoll(low, high) end
    return true
  end
  local kind = support and "SOUT" or spell.damageType == "magic" and "ATK_MAG" or "ATK_PHY"
  local low, high = Core.parse_command((support and mob.support_text or mob.rands and mob.rands[kind]) or "1-100")
  if not low then I.l_print("spell_attack_missing"); return false end
  local request = request_for(mobId, mob, spell, spell.targeting and spell.castTargets or target and { target } or {})
  serial = (serial or 0) + 1
  request.id = "mob-support-" .. tostring(serial)
  local ranges = Core.Support.validate(spell.supportRanges or mob.support_ranges) or Core.Support.get(I.getState())
  local bonus = Core.CombatEffects.mob_bonus(mob, kind)
  request.attackerCritOff = Core.CombatEffects.mob_crit(mob, "crit_off_success", mob.crit_off_success)
  request.attackerCritOffFailure = mob.crit_off_failure_visual
  UI.pendingRand = { time = GetTime(), min = low, max = high, onRolled = function(roll)
    if not UI.SpellPhaseMatches(request.spellPhase) or lookup(mobId) ~= mob then return end
    if not support then
      request.spellRoll, request.spellBonus = { roll = roll }, bonus
      UI.ResolveConfiguredSpellAttack(request)
      return
    end
    local total = math.max(1, math.min(1000000, UI.AdjustStatusTotal and UI.AdjustStatusTotal(mob, roll + bonus, { name = spell.name, kind = kind, offensive = true }) or roll + bonus))
    local outcome = Core.Support.classify(total, ranges)
    if not outcome then return end
    local critCount = outcome == "double_critical_success" and 2 or outcome == "critical_success" and 1 or 0
    if critCount == 2 and not S.has_rcc(spell) then outcome = "critical_success" end
    request.spellRoll = { roll = total }
    finish(request, outcome, critCount)
  end }
  UI.SpellTimingAccepted(mob, spell, released)
  if UI.RollWithStatuses then UI.RollWithStatuses(low, high, { book = mob, name = spell.name, kind = kind, offensive = true }) else RandomRoll(low, high) end
  return true
end
