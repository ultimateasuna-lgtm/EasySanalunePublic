local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local W = UI.Widgets
local I, S, E, D = UI._internals, Core.Spells, Core.Statuses, Core.Damage
local serial, fragments, requests, received, outgoing = 0, {}, {}, {}, {}
local L = _G.EasySanaluneLocale.get
local function owns()
  return I.getState().mj_enabled and UI.SpellSamePlayer(UI.GetCombatState().startedBy, UnitName("player"))
end
local function id() serial = serial + 1; return "rg" .. GetServerTime() .. "-" .. serial end
local function start(request)
  requests[request.id] = request
  UI.pendingMJRequests[request.id] = { id = request.id, kind = "status_rage", sender = request.sender, time = GetTime(), randName = request.spell.name }
  C_Timer.After(12, function()
    if requests[request.id] == request then requests[request.id], UI.pendingMJRequests[request.id] = nil, nil end
  end)
end
local function target_valid(target)
  if target.kind == "mob" then
    local mob = I.getState().mj_mobs[tonumber(target.id)]
    return mob and mob.name == target.name
  end
  local unit = UI.SpellGroupUnit(target.name)
  return unit and UnitGUID(unit) == target.id and UI.IsAddonCompatible(target.name)
end
function UI.CastRageAttack(book)
  local combat = UI.GetCombatState()
  local _, index, side, sourceKey = UI.StatusEntity(book)
  if index and book ~= S.get_list(I.getState()) then return false end
  if not combat.active or combat.side ~= side or not E.flags(book, combat).enraged or UI.IsActorUnconscious(book) then return false end
  local pendingKey = tostring(combat.combatId) .. ":" .. combat.round .. ":" .. combat.side
  if E.saved(book).rageRound == combat.round or E.saved(book).ragePending == pendingKey then return false end
  local pool, errorKey = UI.GetSpellTargetCandidates("everyone", UnitName("player"))
  if not pool then I.l_print(errorKey or "spell_target_empty"); return false end
  local candidates = {}
  for _, target in ipairs(pool) do
    local key = target.kind == "mob" and "mob:" .. target.id or target.id
    if key ~= sourceKey and not (not index and target.id == UnitGUID("player")) then candidates[#candidates + 1] = target end
  end
  if #candidates == 0 then I.l_print("spell_target_empty"); return false end
  local target = candidates[math.random(1, #candidates)]
  local spell, low, high, crit, casterMobId, bonus
  if index then
    for _, entry in ipairs(book) do if entry.id == "base-attack-physical" then spell = S.normalize(entry); break end end
    local _, a, b = UI.FindDefaultRandByName("Attaque physique"); low, high = a or 1, b or 100
    crit = I.getState().crit_off_success
    if I.get_adjusted_crit_threshold then crit = select(1, I.get_adjusted_crit_threshold("crit_off_success", crit)) or crit end
    bonus = UI.Buffs.GetTotalBonusForRand("Attaque physique", "offensive") or 0
  else
    local key = sourceKey and sourceKey:match("^mob:(%d+)$")
    casterMobId = tonumber(key)
    spell = Core.MJ.basic_attack(book, "ATK_PHY")
    low, high = Core.parse_command(book.rands and book.rands.ATK_PHY or "1-100")
    crit = Core.CombatEffects.mob_crit(book, "crit_off_success", book.crit_off_success)
    bonus = Core.CombatEffects.mob_bonus(book, "ATK_PHY")
  end
  if not spell or not low or not UI.CheckSpellControl(book, spell) then return false end
  spell.damageBonus = Core.Modifiers.damage_bonus(book, spell)
  local request = { id = id(), sender = UnitName("player"), spell = spell, min = low, max = high, crit = crit, bonus = bonus,
    target = target, sourceKey = sourceKey, book = book, casterMobId = casterMobId, time = GetTime(),
    combatId = tostring(combat.combatId), round = combat.round, side = combat.side, rageAttack = true }
  E.saved(book).ragePending = pendingKey
  local function launch()
    if not UI.SpellPhaseMatches(request) or not E.flags(book, combat).enraged or E.saved(book).rageRound == combat.round then return end
    E.saved(book).ragePending = nil
    E.saved(book).rageRound, E.saved(book).rageTarget = combat.round, target.kind == "mob" and "mob:" .. target.id or target.id
    I.l_print("status_rage_target", spell.name, target.name)
    if index then UI.MarkCurrentPlayerTurnPlayed() end
    UI.RollWithStatuses(low, high, { book = book, name = spell.name, kind = "ATK_PHY", offensive = true,
      targetKey = target.kind == "mob" and "mob:" .. target.id or target.id })
  end
  if owns() then start(request); launch(); return true end
  local mj = UI.GetSpellMJ()
  if not mj or not UI.IsAddonCompatible(mj) then E.saved(book).ragePending = nil; I.l_print("addon_update_required"); return false end
  outgoing[request.id] = { request = request, launch = launch, recipient = mj }
  local payload = S.encode_fields({ request.combatId, request.round, request.side, sourceKey, target.kind, target.id, target.name,
    low, high, crit or 0, S.serialize(spell), bonus or 0 })
  local parts = S.split_payload(payload, 166)
  local function send(attempt)
    if not outgoing[request.id] or not UI.SpellPhaseMatches(request) then return end
    if attempt > 3 then I.l_print("status_roll_failed"); return end
    for part, chunk in ipairs(parts) do
      C_Timer.After((part - 1) * 0.04, function()
        if outgoing[request.id] then UI.SendSpellPacket(table.concat({ "STATUS_RAGE", "1", request.id, part, #parts, chunk }, "|"), mj) end
      end)
    end
    C_Timer.After(2, function() send(attempt + 1) end)
  end
  send(1)
  return true
end
function UI.CaptureStatusRageRoll(roll)
  if not owns() then return end
  local selected
  for _, request in pairs(requests) do
    if UI.SpellPhaseMatches(request) and UI.SpellSamePlayer(request.sender, roll.roller) and request.min == roll.min and request.max == roll.max
        and roll.time >= request.time and (not selected or request.time < selected.time) then selected = request end
  end
  if not selected then return end
  requests[selected.id], UI.pendingMJRequests[selected.id] = nil, nil
  if not target_valid(selected.target) then I.l_print("spell_target_changed"); return selected.id end
  local book = selected.book or UI.GetStatusTarget(selected.sourceKey)
  local total = UI.AdjustStatusTotal(book, roll.roll + (selected.bonus or 0), { name = selected.spell.name, kind = "ATK_PHY", offensive = true,
    targetKey = selected.target.kind == "mob" and "mob:" .. selected.target.id or selected.target.id })
  total = total + (selected.target.kind == "mob" and E.attack_bonus(I.getState().mj_mobs[tonumber(selected.target.id)], UI.GetCombatState(), selected.spell.damageTags) or 0)
  local action = Core.SpellActions.normalize(selected.spell.actions.success)
  action.defense = { stat = "ANY", threshold = math.max(-1000000, math.min(1000000, total)) }
  local spell = S.normalize({ id = "rage-physical", name = selected.spell.name, damageType = "support", damageTags = selected.spell.damageTags,
    targetMode = "everyone", castTargets = { selected.target }, actions = { success = action } })
  local request = { id = selected.id, sender = selected.sender, spell = spell, spellRoll = { roll = total },
    rageAttack = { spell = selected.spell, crit = selected.crit, attack = total, sourceKey = selected.sourceKey },
    casterMobId = selected.casterMobId, mobCaster = selected.casterMobId and I.getState().mj_mobs[selected.casterMobId],
    spellPhase = { combatId = selected.combatId, round = selected.round, side = selected.side } }
  UI.ResolveSpellActions(request, "success", D.resolve_spell_hit(selected.spell, "success", 0), "", 0)
  return selected.id
end
local prompt
function UI.ShowRagePrompt(book)
  local combat = UI.GetCombatState()
  if prompt and prompt:IsShown() and (not combat.active or not E.flags(prompt.book, combat).enraged or E.saved(prompt.book).rageRound == combat.round) then prompt:Hide() end
  local _, index, side = UI.StatusEntity(book)
  if index and book ~= S.get_list(I.getState()) then return end
  if not combat.active or side ~= combat.side or not E.flags(book, combat).enraged or E.saved(book).rageRound == combat.round or UI.IsActorUnconscious(book) then return end
  local saved = E.saved(book)
  local key = tostring(combat.combatId) .. ":" .. combat.round
  if saved.ragePrompt == key then return end
  if prompt and prompt:IsShown() then return end
  if not prompt then
    prompt = I.create_themed_draggable_modal("EasySanaluneRage", 490, 210, 350, "status_rage", true)
    W.Label(prompt, L("status_rage_title"), 14, true):SetPoint("TOPLEFT", 14, -12)
    local text = W.Label(prompt, L("status_rage"), 12); text:SetPoint("TOPLEFT", 14, -48); text:SetWidth(462); text:SetHeight(84)
    W.CloseButton(prompt)
    prompt.attack = W.NewButton(prompt, L("status_rage_attack"), 460, function()
      local target = prompt.book
      prompt:Hide(); UI.CastRageAttack(target)
    end, true)
    prompt.attack:SetPoint("BOTTOMLEFT", 14, 14)
    UI.STATUS_RAGE_PROMPT = prompt
  end
  saved.ragePrompt, prompt.book = key, book
  prompt:Show()
end
function UI.HandleRageMessage(message, channel, sender)
  if message:sub(1, 12) ~= "STATUS_RAGE|" and message:sub(1, 16) ~= "STATUS_RAGE_ACK|" then return false end
  if channel ~= "WHISPER" or #message > 255 or not UI.SpellGroupUnit(sender) then return true end
  if message:sub(1, 16) == "STATUS_RAGE_ACK|" then
    local f = S.decode_fields(message)
    local job = outgoing[f[3]]
    if #f == 4 and f[2] == "1" and job and UI.SpellSamePlayer(sender, job.recipient) and f[4] == job.request.combatId then
      outgoing[f[3]] = nil; job.launch()
    end
    return true
  end
  if not owns() then return true end
  local batches = 0
  for key, value in pairs(fragments) do if GetTime() - value.at > 20 then fragments[key] = nil else batches = batches + 1 end end
  if batches >= 64 then return true end
  local batchId, part, count, chunk = message:match("^STATUS_RAGE|1|(rg%d+%-%d+)|(%d+)|(%d+)|(.+)$")
  part, count = tonumber(part), tonumber(count)
  if not batchId or #batchId > 40 or not part or not count or count > 120 or part < 1 or part > count or #chunk > 166 then return true end
  local key = UnitGUID(UI.SpellGroupUnit(sender)) .. ":" .. batchId
  local combat = UI.GetCombatState()
  if received[key] then
    if UI.SpellPhaseMatches(received[key]) then UI.SendSpellPacket(S.encode_fields({ "STATUS_RAGE_ACK", "1", batchId, received[key].combatId }), sender) end
    return true
  end
  local batch = fragments[key]
  if not batch then batch = { count = count, total = 0, parts = {}, at = GetTime() }; fragments[key] = batch end
  if batch.count ~= count or batch.parts[part] then return true end
  batch.parts[part], batch.total = chunk, batch.total + 1
  if batch.total < count then return true end
  fragments[key] = nil
  local f = S.decode_fields(table.concat(batch.parts))
  local phase = { combatId = f[1], round = tonumber(f[2]), side = f[3] }
  if #f ~= 12 or not UI.SpellPhaseMatches(phase) or f[4] ~= UnitGUID(UI.SpellGroupUnit(sender)) or #f[7] > 160 then return true end
  local target = Core.SpellActions.normalize_targets({ { kind = f[5], id = f[6], name = f[7] } })
  local low, high, crit, spell, bonus = D.amount(f[8]), D.amount(f[9]), D.amount(f[10]), S.deserialize(f[11]), D.reduction(f[12])
  if not target or not low or low < 1 or not high or high < low or not crit or not bonus or not spell or spell.damageType ~= "physical" or spell.id ~= "base-attack-physical" then return true end
  local book = UI.GetStatusTarget(f[4])
  if not book or not E.flags(book, combat).enraged or not target_valid(target[1]) then return true end
  local req = { id = id(), sender = sender, sourceKey = f[4], spell = spell, min = low, max = high, crit = crit > 0 and crit or nil, bonus = bonus,
    target = target[1], time = GetTime(), combatId = phase.combatId, round = phase.round, side = phase.side }
  received[key] = phase; start(req)
  UI.SendSpellPacket(S.encode_fields({ "STATUS_RAGE_ACK", "1", batchId, phase.combatId }), sender)
  return true
end
