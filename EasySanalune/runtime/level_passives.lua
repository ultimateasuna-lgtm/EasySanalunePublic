local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, C, D = UI._internals, Core.Spells, Core.Conditions, Core.Damage
local L = _G.EasySanaluneLocale.get
local rangeSquared = (10 / 0.9144)^2
local reserveTime, rollTime = 24, 16
local activation, attacks, delivery, serial = nil, {}, nil, 0
local receiptCombat, receipts
local offerModal, offer_next

local proactivityModal

local function turn_passive(combat)
  if not combat.active or combat.side ~= "ally" or I.getState().mj_enabled then return end
  local book = S.get_list(I.getState())
  if Core.LevelPassives.choice(book, 80) == "proactivity" then return book, "proactivity" end
  if Core.LevelPassives.choice(book, 30) == "double_action" and Core.LevelPassives.choice(book, 50) ~= "perfection" then
    return book, "double_action"
  end
end

local function perfection_book(combat)
  if not combat.active or combat.side ~= "ally" or I.getState().mj_enabled then return end
  local book = S.get_list(I.getState())
  if Core.LevelPassives.choice(book, 30) == "double_action" and Core.LevelPassives.choice(book, 50) == "perfection" then
    return book
  end
end

function UI.ProactivityMovementMultiplier(combat)
  local book, passive = turn_passive(combat)
  local conditions = book and book.combatConditions
  local choice = conditions and conditions.combatId == tostring(combat.combatId) and conditions[passive]
  if choice and choice.phase == C.phase(combat) then
    if choice.mode == "actions" then return 0 end
    if choice.mode == "move" and passive == "proactivity" then return 1.5 end
  end
  return 1
end

local function current_double_action()
  local combat = UI.GetCombatState()
  local book, passive = turn_passive(combat)
  local perfected = perfection_book(combat)
  local hasProactivity = passive == "proactivity"
  if perfected then book, passive = perfected, "perfection" end
  if not book then return end
  local conditions, phase = C.state(book, combat), C.phase(combat)
  local choice, proactivity = conditions[passive], conditions.proactivity
  if perfected then
    if hasProactivity and (not proactivity or proactivity.phase ~= phase) then return nil, "proactivity" end
    if not choice or choice.phase ~= phase then
      choice = { phase = phase }
      conditions.perfection = choice
    elseif choice.mode then
      -- Les anciennes fiches n'auraient pas mémorisé la cible de la deuxième action en mode Changer de cible.
      if (choice.spent or 0) >= 2 and choice.mode == "streak" then choice.secondTarget = choice.target end
      choice.mode = nil
    end
  end
  if not choice or choice.phase ~= phase then return nil, passive end
  local extra = passive == "perfection" and proactivity and proactivity.phase == phase and proactivity.mode == "actions" and 2 or 0
  if choice.mode ~= "normal" and (passive ~= "proactivity" or choice.mode == "actions") then
    return choice, passive, extra
  end
end

function UI.DoubleActionTarget(mobId, targets)
  local function mob_key(id)
    local roster = UI.GetSpellMobRoster and UI.GetSpellMobRoster()
    local mob = roster and roster[tonumber(id)]
    local target = UI.GetTargetedSpellMob and UI.GetTargetedSpellMob()
    local guid = target and target.id == tostring(id) and target.npcUnitGuid or mob and mob.npc_unit_guid
    return "mob:" .. tostring(guid or id)
  end
  if mobId then return mob_key(mobId) end
  if not targets then return nil end
  local keys = {}
  for _, target in ipairs(targets) do
    keys[#keys + 1] = target.kind == "mob" and mob_key(target.id) or target.kind .. ":" .. target.id
  end
  if #keys == 0 then return "player:" .. tostring(UnitGUID("player") or "") end
  table.sort(keys)
  return table.concat(keys, ";")
end

function UI.CanSpendDoubleAction(targetKey, choosingTarget, personal)
  local choice, passive, extra = current_double_action()
  if not choice then
    if passive then I.l_print("level_double_action_choose"); return false end
    return true
  end
  local spent = choice.spent or 0
  local limit = choice.mode == "move" and 1 or 2
  local sameTarget = passive == "perfection" and choice.target and choice.target == choice.secondTarget
  if sameTarget and choice.results and choice.results[1] == true and choice.results[2] == true then limit = 3 end
  local waiting = sameTarget and spent == 2 and choice.results
    and choice.results[1] ~= false and choice.results[2] ~= false
    and (choice.results[1] == nil or choice.results[2] == nil)
  if waiting or spent >= limit + extra or UI.spellTransfers and next(UI.spellTransfers.outgoing) then
    I.l_print(waiting and "level_perfection_waiting" or "level_double_action_limit")
    return false
  end
  if (passive == "double_action" and spent == 1 and not personal or passive == "perfection" and spent == 2 and limit == 3)
      and not choosingTarget and (not targetKey or targetKey ~= choice.target) then
    I.l_print("level_double_action_same_target")
    return false
  end
  return true, (spent == 1 and passive == "double_action" or spent == 2 and limit == 3) and "no_crit" or "track"
end

function UI.MarkDoubleActionSpent(targetKey, requestId)
  local choice = current_double_action()
  if not choice then return end
  local index = (choice.spent or 0) + 1
  choice.spent = index
  if index == 1 then choice.target = targetKey end
  if index == 2 then choice.secondTarget = targetKey end
  choice.requests, choice.results = choice.requests or {}, choice.results or {}
  if requestId then choice.requests[requestId] = index else choice.results[index] = false end
end

function UI.SendDoubleActionResult(request, critical)
  if not request or request.doubleAction ~= "track" then return end
  local id = tostring(UI.GetCombatState().combatId)
  local packet = S.encode_fields({ "DOUBLE_ACTION_RESULT", "1", id, request.id, critical and "1" or "0" })
  UI.SendSpellPacket(packet, request.sender)
  C_Timer.After(0.7, function()
    if tostring(UI.GetCombatState().combatId) == id then UI.SendSpellPacket(packet, request.sender) end
  end)
end

function UI.HandleDoubleActionResult(message, channel, sender)
  if message:sub(1, 21) ~= "DOUBLE_ACTION_RESULT|" then return false end
  if channel ~= "WHISPER" or not UI.IsSpellMJPeer(sender) then return true end
  local fields = S.decode_fields(message)
  local choice = current_double_action()
  local index = choice and choice.requests and choice.requests[fields[4]]
  if #fields == 5 and fields[2] == "1" and fields[3] == tostring(UI.GetCombatState().combatId)
      and index and choice.results[index] == nil and (fields[5] == "1" or fields[5] == "0") then
    choice.results[index] = fields[5] == "1"
  end
  return true
end

local function confirm_turn_choice(conditions, passive, phase, mode)
  conditions[passive] = { phase = phase, mode = mode }
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  if proactivityModal then proactivityModal:Hide() end
  if UI.RefreshMovementBudget then UI.RefreshMovementBudget() end
  if UI.ReportCombatEvent then
    local name = I.escape_chat_message(I.local_display_name(UnitName("player")))
    UI.ReportCombatEvent(L("level_" .. passive .. "_chosen_" .. mode, name), "spell_effect", nil, true)
  end
end

local function choose_proactivity(mode)
  local combat = UI.GetCombatState()
  local book, passive = turn_passive(combat)
  if not book or proactivityModal.book ~= book or proactivityModal.passive ~= passive or proactivityModal.combatId ~= tostring(combat.combatId)
      or proactivityModal.phase ~= C.phase(combat) or passive == "proactivity" and UI.HasPlayedCurrentCombatTurn(combat) then return end
  local conditions = C.state(book, combat)
  if conditions[passive] and conditions[passive].phase == proactivityModal.phase then return end
  confirm_turn_choice(conditions, passive, proactivityModal.phase, mode)
  UI.SyncProactivity(combat)
end

function UI.SyncProactivity(combat)
  local book, passive = turn_passive(combat)
  if not book or UI.IsActorUnconscious and UI.IsActorUnconscious(book) then
    if proactivityModal then proactivityModal:Hide() end
    return
  end
  local conditions, phase = C.state(book, combat), C.phase(combat)
  local choice = conditions[passive]
  if passive == "proactivity" and UI.HasPlayedCurrentCombatTurn(combat) then
    if passive == "proactivity" and choice and choice.phase == phase and choice.mode == "move" then
      confirm_turn_choice(conditions, passive, phase, "normal")
    elseif not choice or choice.phase ~= phase then
      conditions[passive] = { phase = phase, mode = "normal" }
    end
    if proactivityModal then proactivityModal:Hide() end
    return
  end
  if choice and choice.phase == phase then
    if proactivityModal then proactivityModal:Hide() end
    return
  end
  if not proactivityModal then
    local W = UI.Widgets
    local modal = I.create_themed_draggable_modal("EasySanaluneProactivity", 448, 132, 285, "proactivity", true)
    modal.title = W.Label(modal, "", 14, true)
    modal.title:SetPoint("TOPLEFT", 14, -12)
    modal.choiceText = W.Label(modal, "", 12)
    modal.choiceText:SetPoint("TOPLEFT", 14, -40)
    modal.choiceText:SetPoint("TOPRIGHT", -14, -40)
    modal.actionsButton = W.NewButton(modal, "", 194, function() choose_proactivity("actions") end)
    modal.actionsButton:SetPoint("BOTTOMLEFT", 14, 14)
    modal.moveButton = W.NewButton(modal, "", 194, function() choose_proactivity("move") end, true)
    modal.moveButton:SetPoint("BOTTOMRIGHT", -14, 14)
    proactivityModal = modal
  end
  proactivityModal.title:SetText(L("level_passive_" .. passive))
  proactivityModal.choiceText:SetText(L("level_" .. passive .. "_prompt"))
  proactivityModal.actionsButton:SetText(L("level_" .. passive .. "_actions"))
  proactivityModal.moveButton:SetText(L("level_" .. passive .. "_move"))
  proactivityModal.book, proactivityModal.combatId, proactivityModal.phase = book, tostring(combat.combatId), phase
  proactivityModal.passive = passive
  if not proactivityModal:IsShown() then
    I.apply_modal_position(proactivityModal, "proactivity")
    proactivityModal:Show()
  end
end

local rerollQueue, rerollModal, currentReroll = {}, nil, nil
local show_next_reroll

local function reroll_remaining(book, state, enemy)
  local passives = Core.LevelPassives
  local limit = (passives.choice(book, 20) == "reroll_1" and 1 or 0)
    + (passives.choice(book, 60) == "reroll_2" and 1 or 0)
  return limit - (state.defenseRerolls and state.defenseRerolls[enemy] or 0)
end

local function valid_reroll(job)
  local combat = UI.GetCombatState()
  return combat.active and tostring(combat.combatId) == job.combatId
    and job.valid()
end

local function finish_reroll(job, roll, context)
  if currentReroll ~= job then return end
  currentReroll = nil
  rerollModal:Hide()
  if valid_reroll(job) then
    if roll ~= nil then
      local used = job.state.defenseRerolls or {}
      job.state.defenseRerolls = used
      used[job.enemy] = (used[job.enemy] or 0) + 1
      _G.EASY_SANALUNE_SAVED_STATE = I.getState()
    end
    job.done(roll, context)
  end
  show_next_reroll()
end

local function accept_reroll()
  local job = currentReroll
  if not job or job.rolling then return end
  local kind = job.kind
  local function can_roll()
    return currentReroll == job and valid_reroll(job) and job.book == S.get_list(I.getState())
      and reroll_remaining(job.book, job.state, job.enemy) > 0 and UI.CanActorDefend(job.book, kind)
  end
  if not can_roll() then finish_reroll(job); return end
  job.rolling = true
  rerollModal:Hide()
  -- Le jet dédié ne peut pas être attribué à une autre attaque en attente.
  job.context = {
    book = job.book, name = kind, kind = kind, targetKey = job.actor, canRoll = can_roll,
    onLaunch = function() job.launched = true end,
    onResult = function(roll, context)
      if can_roll() then finish_reroll(job, roll, context) else finish_reroll(job) end
    end,
  }
  UI.RollWithStatuses(job.low, job.high, job.context)
  C_Timer.After(20, function() finish_reroll(job) end)
end

show_next_reroll = function()
  if currentReroll then return end
  local job = table.remove(rerollQueue, 1)
  while job and (not valid_reroll(job) or reroll_remaining(job.book, job.state, job.enemy) <= 0) do
    if valid_reroll(job) then
      C_Timer.After(0, job.done)
    end
    job = table.remove(rerollQueue, 1)
  end
  if not job then return end
  if not rerollModal then
    local W = UI.Widgets
    local modal = I.create_themed_draggable_modal("EasySanaluneFailedDefenseReroll", 430, 135, 285, "failed_defense_reroll", true)
    modal.text = W.Label(modal, "", 12, true)
    modal.text:SetPoint("TOPLEFT", 14, -14)
    modal.text:SetPoint("TOPRIGHT", -14, -14)
    modal.text:SetHeight(60)
    local function decline() if currentReroll and not currentReroll.rolling then finish_reroll(currentReroll) end end
    W.NewButton(modal, L("level_reroll_accept"), 188, accept_reroll, true):SetPoint("BOTTOMLEFT", 14, 14)
    W.NewButton(modal, L("level_reroll_decline"), 188, decline):SetPoint("BOTTOMRIGHT", -14, 14)
    modal:HookScript("OnHide", decline)
    rerollModal = modal
  end
  currentReroll = job
  rerollModal.text:SetText(L("level_reroll_offer", I.escape_chat_message(job.request.mobName), reroll_remaining(job.book, job.state, job.enemy)))
  I.apply_modal_position(rerollModal, "failed_defense_reroll")
  rerollModal:Show()
  C_Timer.After(20, function() if not job.rolling then finish_reroll(job) end end)
end

local function prepare_reroll(book, request, kind, low, high, valid, done)
  local combat = UI.GetCombatState()
  if not request or not combat.active or not UI.SpellSamePlayer(combat.startedBy, request.attacker or request.mjName)
      or not request.mobName or request.mobName == "" or not book or book ~= S.get_list(I.getState())
      or not low or low < 1 or not high or not UI.CanActorDefend(book, kind) then return end
  local actor = request.mobId and ("mob:" .. request.mobId) or UI.StatusRequestActor(request, true)
  local enemy = actor and actor:match("^mob:") and actor or "nom:" .. request.mobName
  local state = C.state(book, combat)
  if reroll_remaining(book, state, enemy) <= 0 then return end
  return { request = request, book = book, state = state, combatId = tostring(combat.combatId), actor = actor,
    enemy = enemy, kind = kind, low = low, high = high, valid = valid, done = done }
end

local function enqueue_reroll(job)
  rerollQueue[#rerollQueue + 1] = job
  show_next_reroll()
end

function UI.OfferVigilanceReroll(book, attack, kind, low, high, valid, done)
  local job = prepare_reroll(book, attack, kind, low, high, valid, done)
  if not job then return false end
  enqueue_reroll(job)
  return job
end

function UI.CancelUnlaunchedDefenseReroll(job)
  if not job or job.launched then return end
  if currentReroll == job then
    local contextModal = UI.STATUS_ROLL_CONTEXT
    if job.context and contextModal and contextModal.context == job.context then contextModal:Hide() end
    finish_reroll(job)
    return
  end
  for index, queued in ipairs(rerollQueue) do
    if queued == job then
      table.remove(rerollQueue, index)
      if valid_reroll(job) then job.done() end
      return
    end
  end
end

function UI.OfferFailedDefenseReroll(request, resolution)
  if not request or request.defenseCombatId ~= tostring(UI.GetCombatState().combatId)
      or resolution.failureRerollDeclined or resolution.defenderMin < 1 then return false end
  local id = request.id
  local function valid()
    return UI.pendingPlayerDefenseRequests[id] == request and UI.pendingPlayerResolutions[id] == resolution
  end
  local function done(roll)
    if not valid() then return end
    resolution.failureReroll = nil
    if roll ~= nil then
      resolution.defenderRoll.roll = math.max(resolution.defenderRoll.roll, roll)
      resolution.failureRerollUsed = true
    else resolution.failureRerollDeclined = true end
    UI.TryResolvePlayerDefense(id)
  end
  local original = resolution.defenderRoll
  local job = prepare_reroll(resolution.defendingProfile, request, resolution.defenderRandType,
    original.min or resolution.defenderMin, original.max or resolution.defenderMax, valid, done)
  if not job then return false end
  resolution.failureReroll = job
  enqueue_reroll(job)
  return true
end

function UI.LevelInterventionStatus(book, combat)
  combat = combat or UI.GetCombatState()
  local conditions = book.combatConditions
  local saved = combat.active and type(conditions) == "table"
    and conditions.combatId == tostring(combat.combatId) and conditions.intervention
  if type(saved) == "table" and type(saved.phase) == "number" and type(saved.targets) == "table"
      and C.phase(combat) >= saved.phase and C.phase(combat) < saved.phase + 2 then
    return saved
  end
end

local function ally_unit(target)
  local unit = UI.SpellGroupUnit(target.name)
  return unit and UnitGUID(unit) == target.id and not UnitIsUnit(unit, "player") and unit or nil
end

local function within_range(unit)
  if not UnitPosition then return true end
  local x, y, z, map = UnitPosition("player")
  local ax, ay, az, allyMap = UnitPosition(unit)
  -- Certaines positions sont masquées par le client. Le joueur confirme alors la portée en jeu.
  if not (x and y and ax and ay) then return true end
  return map == allyMap and (x - ax)^2 + (y - ay)^2 + ((z or 0) - (az or 0))^2 < rangeSquared
end

function UI.LevelInterventionNames(targets)
  local names = {}
  for _, target in ipairs(targets) do names[#names + 1] = I.escape_chat_message(target.name) end
  return table.concat(names, ", ")
end

local function refresh()
  if UI.Spells and UI.Spells.Refresh then UI.Spells.Refresh() end
end

local function announce(key, target, name, ...)
  local caster = I.local_display_name(UnitName("player"))
  UI.ReportCombatEvent(L(key, caster, name, ...), "spell_effect", target, true)
  refresh()
end

function UI.ObserveLevelInterventionAttack(attack, sender)
  local book, combat = S.get_list(I.getState()), UI.GetCombatState()
  local current = UI.LevelInterventionStatus(book, combat)
  if current ~= activation then activation, attacks = current, {} end
  if not current or current.spent or not S.intervention(book) or not attack or not attack.requestId
      or attack.noDefenseAttack or attacks[attack.requestId] or not UI.SpellSamePlayer(combat.startedBy, sender)
      or not UI.SpellSamePlayer(attack.mjName, sender) then return end
  for _, target in ipairs(current.targets) do
    if UI.SpellSamePlayer(target.name, attack.target) then
      serial = serial + 1
      local key = attack.attackType == "ATK_MAG" and "spell_damage_magic" or "spell_damage_physical"
      local mobName = attack.mobName or ""
      local source = mobName ~= "" and mobName or sender
      attacks[attack.requestId] = { id = attack.requestId, target = target, sequence = serial,
        attacker = sender, mobName = mobName,
        name = L("level_intervention_attack", I.escape_chat_message(target.name), I.escape_chat_message(source), L(key)) }
      offer_next()
      break
    end
  end
end

function UI.LevelInterventionBusy(current)
  return current and delivery and delivery.activation == current
end

local function packet(verb, job, value)
  return S.encode_fields({ "LEVEL_INTERVENTION", "1", verb, job.combatId, job.attackId, job.token, value })
end

local function can_react(job)
  return delivery == job and job.book == S.get_list(I.getState()) and S.intervention(job.book)
    and job.activation == UI.LevelInterventionStatus(job.book) and not job.activation.spent
    and ally_unit(job.target) and UI.CanActorDefend(job.book, job.defense)
    and not UI.ActorMovementBlocked(job.book)
end

local function finish_delivery(job, notice, cancel)
  if delivery ~= job then return end
  delivery = nil
  if offerModal and offerModal.job == job then
    offerModal.job = nil
    offerModal:Hide()
  end
  if cancel then UI.SendSpellPacket(packet("cancel", job), job.target.name) end
  if notice then I.l_print(notice) end
  refresh()
  C_Timer.After(0, offer_next)
end

local function transmit(job, verb, value, attempt)
  if delivery ~= job or job.stage ~= verb then return end
  local combat = UI.GetCombatState()
  if not combat.active or tostring(combat.combatId) ~= job.combatId or verb == "reserve" and not can_react(job) then
    finish_delivery(job, "level_intervention_stale", verb == "reserve")
    return
  end
  if attempt > 4 or not UI.SendSpellPacket(packet(verb, job, value), job.target.name) then
    finish_delivery(job, "level_intervention_unconfirmed", verb == "reserve")
    return
  end
  C_Timer.After(1, function() transmit(job, verb, value, attempt + 1) end)
end

local function roll_defense(job)
  if not can_react(job) then finish_delivery(job, "level_intervention_stale", true); return end
  job.stage = "roll"
  local name = Core.MJ.get_defense_rand_name(job.defense)
  local low, high = UI.GetPlayerDefenseRange(job.defense)
  local context = { book = job.book, name = name, kind = job.defense,
    targetKey = UI.StatusRequestActor(job.attack, true), canRoll = function() return can_react(job) end }
  context.onResult = function(roll, rollContext)
    if not can_react(job) then finish_delivery(job, "level_intervention_stale", true); return end
    local bonus = UI.Buffs.GetTotalBonusForRand(name)
    local total = UI.AdjustStatusTotal(job.book, roll + (tonumber(bonus) or 0), rollContext)
    -- Dépenser avant l’envoi : un accusé perdu ou un rechargement ne rend pas la réaction.
    job.activation.spent = true
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
    job.score = math.max(-1000000, math.min(1000000, total))
    job.stage = "result"
    refresh()
    transmit(job, "result", job.score, 1)
  end
  I.l_print("level_intervention_roll", I.escape_chat_message(job.target.name))
  UI.RollWithStatuses(low, high, context)
  C_Timer.After(job.automatic and 11 or rollTime, function()
    if job.stage == "roll" then finish_delivery(job, "level_intervention_unconfirmed", true) end
  end)
end

local function reserve_attack(book, current, attack, kind, automatic)
  local spell = S.intervention(book)
  if delivery or current ~= UI.LevelInterventionStatus(book) or current.spent or attacks[attack.id] ~= attack
      or book ~= S.get_list(I.getState()) or not spell or not ally_unit(attack.target)
      or not UI.CheckSpellControl(book, spell) or not UI.CanActorDefend(book, kind) then
    I.l_print("level_intervention_stale")
    return
  end
  local blocked, reason = UI.ActorMovementBlocked(book)
  if blocked then I.l_print(reason); return end
  if not UI.IsAddonCompatible(attack.target.name) then
    I.l_print("addon_update_required", I.escape_chat_message(attack.target.name))
    return
  end
  serial = serial + 1
  local job = { activation = current, book = book, attackId = attack.id, attack = attack,
    target = attack.target, defense = kind, combatId = tostring(UI.GetCombatState().combatId), stage = "reserve",
    automatic = automatic,
    token = ("i%d-%d-%d"):format(GetServerTime(), math.floor(GetTime() * 1000), serial) }
  delivery = job
  refresh()
  transmit(job, "reserve", kind, 1)
end

local function decline(job)
  if not job or delivery ~= job then return end
  job.attack.declined = true
  finish_delivery(job, nil, true)
end

local function show_offer(job)
  if not can_react(job) then decline(job); return end
  job.stage = "offer"
  if not offerModal then
    local W = UI.Widgets
    local modal = I.create_themed_draggable_modal("EasySanaluneInterventionOffer", 430, 150, 285, "intervention_offer", true)
    W.Label(modal, L("level_passive_intervention"), 14, true):SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(modal)
    modal.attack = W.Label(modal, "", 12)
    modal.attack:SetPoint("TOPLEFT", 14, -40)
    modal.attack:SetPoint("TOPRIGHT", -14, -40)
    modal.attack:SetWordWrap(true)
    modal:HookScript("OnHide", function(self) if self.job then decline(self.job) end end)
    local function accept(kind)
      local current = modal.job
      if not current then return end
      current.defense = kind
      if not can_react(current) then decline(current); return end
      modal.job = nil
      modal:Hide()
      roll_defense(current)
    end
    modal.physical = W.NewButton(modal, L("level_intervention_yes_physical"), 194, function() accept("PHY_DEF") end, true)
    modal.physical:SetPoint("BOTTOMLEFT", 14, 49)
    modal.magic = W.NewButton(modal, L("level_intervention_yes_magic"), 194, function() accept("MAG_DEF") end, true)
    modal.magic:SetPoint("BOTTOMRIGHT", -14, 49)
    W.NewButton(modal, L("level_intervention_no"), 168, function() decline(modal.job) end):SetPoint("BOTTOM", 0, 14)
    offerModal = modal
  end
  offerModal.job = job
  offerModal.attack:SetText(job.attack.name)
  offerModal.physical:SetEnabled(UI.CanActorDefend(job.book, "PHY_DEF"))
  offerModal.magic:SetEnabled(UI.CanActorDefend(job.book, "MAG_DEF"))
  I.apply_modal_position(offerModal, "intervention_offer")
  offerModal:Show()
  C_Timer.After(8, function() if job.stage == "offer" then decline(job) end end)
end

offer_next = function()
  if delivery then return end
  local book = S.get_list(I.getState())
  local current = UI.LevelInterventionStatus(book)
  local spell = S.intervention(book)
  if not current or current ~= activation or current.spent or not spell
      or not UI.CheckSpellControl(book, spell, true) or UI.ActorMovementBlocked(book) then return end
  local kind = UI.CanActorDefend(book, "PHY_DEF") and "PHY_DEF"
    or UI.CanActorDefend(book, "MAG_DEF") and "MAG_DEF"
  if not kind then return end
  local nextAttack
  for _, attack in pairs(attacks) do
    if not attack.offered and not attack.declined and ally_unit(attack.target) and UI.IsAddonCompatible(attack.target.name)
        and (not nextAttack or attack.sequence < nextAttack.sequence) then nextAttack = attack end
  end
  if nextAttack then
    nextAttack.offered = true
    reserve_attack(book, current, nextAttack, kind, true)
  end
end

local function choose_reaction(book, current)
  if UI.LevelInterventionBusy(current) then I.l_print("level_intervention_busy"); return false end
  local options, counts = {}, {}
  if activation == current then
    for _, attack in pairs(attacks) do
      if not attack.declined and ally_unit(attack.target) then
        options[#options + 1] = { id = attack.id, name = attack.name, attack = attack }
        counts[attack.name] = (counts[attack.name] or 0) + 1
      end
    end
  end
  if #options == 0 then I.l_print("level_intervention_no_attack"); return false end
  table.sort(options, function(a, b) return a.attack.sequence < b.attack.sequence end)
  local positions = {}
  for _, choice in ipairs(options) do
    if counts[choice.name] > 1 then
      positions[choice.name] = (positions[choice.name] or 0) + 1
      choice.name = L("level_intervention_attack_number", choice.name, positions[choice.name])
    end
  end
  return UI.OpenSpellTargetPicker(L("level_intervention_pick"), options, function(targets)
    local attack = targets[1].attack
    local defenses = {}
    for _, kind in ipairs({ "PHY_DEF", "MAG_DEF" }) do
      if UI.CanActorDefend(book, kind) then defenses[#defenses + 1] = { id = kind, name = Core.MJ.get_defense_rand_name(kind) } end
    end
    if #defenses == 0 then I.l_print("level_intervention_no_defense"); return end
    if #defenses == 1 then reserve_attack(book, current, attack, defenses[1].id); return end
    UI.OpenSpellTargetPicker(L("level_intervention_defense"), defenses, function(selected)
      reserve_attack(book, current, attack, selected[1].id)
    end)
  end)
end

function UI.LevelInterventionDefense(request)
  local score, names, visited = 0, {}, {}
  while request and not visited[request] do
    visited[request] = true
    for _, help in pairs(request.interventions or {}) do
      if help.waiting then return nil end
      if help.score then
        score = score + help.score
        names[#names + 1] = help.name
      end
    end
    request = UI.pendingPlayerDefenseRequests[request.comboWithRequestId]
  end
  if #names == 0 then return 0 end
  table.sort(names)
  return score, table.concat(names, ", ")
end

local function resume_defenses(id)
  -- Une intervention sur un maillon peut aussi retarder la résolution du combo.
  for pending, resolution in pairs(UI.pendingPlayerResolutions) do
    if pending ~= id and resolution.waitingForIntervention then UI.TryResolvePlayerDefense(pending) end
  end
  UI.TryResolvePlayerDefense(id)
end

function UI.HandleLevelInterventionMessage(message, channel, sender)
  if message:sub(1, 19) ~= "LEVEL_INTERVENTION|" then return false end
  if channel ~= "WHISPER" or #message > 255 then return true end
  local unit, combat = UI.SpellGroupUnit(sender), UI.GetCombatState()
  local f = S.decode_fields(message)
  local verb, id, attackId, token, value = f[3], f[4], f[5], f[6], f[7]
  if not unit or UnitIsUnit(unit, "player") or not combat.active or f[2] ~= "1" or id ~= tostring(combat.combatId)
      or not attackId or attackId == "" or not token or #token > 44 or not token:match("^i%d+%-%d+%-%d+$") then return true end
  local job = delivery
  if verb == "ready" or verb == "done" or verb == "refused" then
    if #f ~= 6 or not job or job.combatId ~= id or job.attackId ~= attackId or job.token ~= token
        or UnitGUID(unit) ~= job.target.id then return true end
    if verb == "ready" and job.stage == "reserve" then
      if job.automatic then show_offer(job) else roll_defense(job) end
    elseif verb == "done" and job.stage == "result" then
      finish_delivery(job)
      announce("level_intervention_result", job.target.name, I.escape_chat_message(job.target.name), job.score)
    elseif verb == "refused" then
      attacks[attackId] = nil
      finish_delivery(job, "level_intervention_stale")
    end
    return true
  end
  if verb ~= "reserve" and verb ~= "result" and verb ~= "cancel" then return true end
  if #f ~= (verb == "cancel" and 6 or 7) then return true end
  local guid = UnitGUID(unit)
  if not guid then return true end
  if receiptCombat ~= id then receiptCombat, receipts = id, {} end
  local receipt = guid .. "|" .. attackId .. "|" .. token
  local request = UI.pendingPlayerDefenseRequests[attackId]
  local function reply(kind)
    UI.SendSpellPacket(packet(kind, { combatId = id, attackId = attackId, token = token }), sender)
  end
  if receipts[receipt] then
    if verb ~= "cancel" then reply("done") end
    return true
  end
  if not request and UI.completedPlayerDefenses[attackId] == id then reply("refused"); return true end
  if not request or request.defenseCombatId ~= id or request.noDefenseAttack
      or not UI.SpellSamePlayer(request.attacker, combat.startedBy) then return true end
  local help = request.interventions and request.interventions[guid]
  if verb == "reserve" then
    if value ~= "PHY_DEF" and value ~= "MAG_DEF" then return true end
    if help then
      reply(help.waiting and help.token == token and "ready" or "refused")
      return true
    end
    request.interventions = request.interventions or {}
    help = { token = token, waiting = true, name = I.escape_chat_message(I.local_display_name(sender)) }
    request.interventions[guid] = help
    reply("ready")
    I.l_print("level_intervention_waiting", help.name)
    C_Timer.After(reserveTime, function()
      if UI.pendingPlayerDefenseRequests[attackId] == request and help.waiting then
        help.waiting = nil
        resume_defenses(attackId)
      end
    end)
  elseif help and help.token == token then
    if not help.waiting then reply("refused"); return true end
    local score = verb == "result" and D.reduction(value)
    if verb == "result" and score == nil then return true end
    help.waiting = nil
    if score then
      help.score, receipts[receipt] = score, true
      reply("done")
    end
    resume_defenses(attackId)
  end
  return true
end

function UI.CastLevelIntervention()
  local book, combat = S.get_list(I.getState()), UI.GetCombatState()
  local spell = S.intervention(book)
  if not spell then return false end
  if not combat.active then I.l_print("spell_combat_required"); return false end
  if not UI.CheckSpellControl(book, spell) then return false end

  local current = UI.LevelInterventionStatus(book, combat)
  if current then
    if current.spent then I.l_print("level_intervention_spent"); return false end
    return choose_reaction(book, current)
  end

  if combat.side ~= "ally" then I.l_print("level_intervention_turn"); return false end
  local candidates = {}
  for _, target in ipairs(UI.GetSpellTargetCandidates("ally", UnitName("player")) or {}) do
    local unit = ally_unit(target)
    if unit and within_range(unit) then candidates[#candidates + 1] = target end
  end
  local count = Core.LevelPassives.intervention_targets(book)
  if #candidates < count then I.l_print("level_intervention_unavailable", count); return false end
  local phase = { combatId = tostring(combat.combatId), round = combat.round, side = combat.side }
  return UI.OpenSpellTargetPicker(L("level_intervention_choose", count), candidates, function(targets)
    if book ~= S.get_list(I.getState()) or not UI.SpellPhaseMatches(phase) or UI.LevelInterventionStatus(book)
        or Core.LevelPassives.intervention_targets(book) ~= count or #targets ~= count then
      I.l_print("level_intervention_stale")
      return
    end
    if not UI.CheckSpellControl(book, spell) then return end
    for _, target in ipairs(targets) do
      local unit = ally_unit(target)
      if not unit or not within_range(unit) then I.l_print("spell_target_changed"); return end
    end
    local activeCombat = UI.GetCombatState()
    C.state(book, activeCombat).intervention = { phase = C.phase(activeCombat), targets = targets }
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
    UI.MarkCurrentPlayerTurnPlayed()
    announce("level_intervention_announce", nil, UI.LevelInterventionNames(targets))
  end, count)
end
