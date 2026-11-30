local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, C, M = UI._internals, Core.Spells, Core.Conditions, Core.Modifiers
local L = _G.EasySanaluneLocale.get

local combatId, invitation, incomingOffer, offeredReaction
local attacks, reactions, proofs = {}, {}, {}
local serial = 0
local invitationModal, reactionModal
local show_next_reaction

local function sync()
  local combat = UI.GetCombatState()
  local id = combat.active and tostring(combat.combatId) or nil
  if id ~= combatId then
    combatId, invitation, incomingOffer, offeredReaction = id, nil, nil, nil
    attacks, reactions, proofs = {}, {}, {}
    if invitationModal then invitationModal:Hide() end
    if reactionModal then reactionModal:Hide() end
  end
  return combat
end

local function token()
  serial = serial + 1
  return ("v%d-%d-%d"):format(GetServerTime(), math.floor(GetTime() * 1000), serial)
end

local function valid_token(value)
  return value and #value <= 40 and value:match("^v%d+%-%d+%-%d+$")
end

local function send(recipient, verb, ref, key, ...)
  return UI.SendSpellPacket(S.encode_fields({ "VIGILANCE", "1", verb, combatId, ref, key, ... }), recipient)
end

local function active_passive(book, id, kind)
  if book ~= S.get_list(I.getState()) then return end
  for _, spell in ipairs(book) do
    if spell.id == id and spell.kind == "passive" and spell.vigilance == kind and spell.enabled
        and M.active(spell.condition, I.getState()) then return spell end
  end
end

local function links(book)
  local state = book and book.combatConditions
  if combatId and type(state) == "table" and state.combatId == combatId then return state end
end

local function peer_guid(name)
  local unit = UI.SpellGroupUnit(name)
  return unit and not UnitIsUnit(unit, "player") and UnitGUID(unit) or nil
end

local function refresh()
  if UI.Spells and UI.Spells.Refresh then UI.Spells.Refresh() end
end

local function save()
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  refresh()
end

local function release(link)
  local id = combatId
  for attempt = 0, 2 do
    C_Timer.After(attempt, function()
      if id == combatId then send(link.name, "release", "-", link.key) end
    end)
  end
end

function UI.VigilanceDesignation(book, spell)
  sync()
  local state = links(book)
  local link = state and state.vigilanceOut
  if link and link.spellId == spell.id and link.kind == spell.vigilance then return link end
end

function UI.CanDesignateVigilance(book, spell)
  return sync().active and active_passive(book, spell.id, spell.vigilance) ~= nil
end

function UI.RefreshVigilanceDesignation()
  sync()
  local book = S.get_list(I.getState())
  local state = links(book)
  if not state then return end
  local outgoing, incoming = state.vigilanceOut, state.vigilanceIn
  if outgoing then
    local present
    for _, spell in ipairs(book) do
      if spell.id == outgoing.spellId and spell.kind == "passive" and spell.vigilance == outgoing.kind and spell.enabled then
        present = true; break
      end
    end
    if not present then state.vigilanceOut = nil; release(outgoing) end
  end
  if incoming and S.has_vigilance(book) then state.vigilanceIn = nil; release(incoming) end
end

function UI.DesignateVigilance(book, spell)
  if not UI.CanDesignateVigilance(book, spell) then return false end
  local id = combatId
  local candidates = {}
  local current = UI.VigilanceDesignation(book, spell)
  for _, ally in ipairs(UI.GetSpellTargetCandidates("ally", UnitName("player")) or {}) do
    if peer_guid(ally.name) == ally.id and (not current or current.guid ~= ally.id) and UI.IsAddonCompatible(ally.name) then
      candidates[#candidates + 1] = ally
    end
  end
  if #candidates == 0 then I.l_print("vigilance_no_ally"); return false end
  return UI.OpenSpellTargetPicker(L("vigilance_choose"), candidates, function(selected)
    if not UI.CanDesignateVigilance(book, spell) or combatId ~= id then return end
    local ally = selected[1]
    if not ally or peer_guid(ally.name) ~= ally.id then return end
    if invitation then release(invitation) end
    local job = { name = ally.name, guid = ally.id, key = token(), kind = spell.vigilance, book = book, spellId = spell.id }
    invitation = job
    local function retry(attempt)
      if combatId ~= id or invitation ~= job then return end
      if attempt > 10 then invitation = nil; release(job); I.l_print("vigilance_unconfirmed"); return end
      send(job.name, "invite", "-", job.key, job.kind)
      C_Timer.After(2, function() retry(attempt + 1) end)
    end
    retry(1)
  end, 1)
end

local function display(name)
  return I.escape_chat_message(I.local_display_name(name))
end

local function invitation_choice(accept)
  local job = incomingOffer
  if not job then return end
  if job.answer then invitationModal:Hide(); return end
  local combat = sync()
  local state = combat.active and C.state(job.book, combat)
  if not state or incomingOffer ~= job then return end
  accept = accept and job.book == S.get_list(I.getState()) and not S.has_vigilance(job.book)
    and not state.vigilanceIn and peer_guid(job.name) == job.guid
  job.answer = accept and "accept" or "refuse"
  if accept then
    state.vigilanceIn = { name = job.name, guid = job.guid, key = job.key, kind = job.kind }
    save()
  end
  send(job.name, job.answer, "-", job.key)
  invitationModal:Hide()
end

local function show_invitation(job)
  if not invitationModal then
    local W = UI.Widgets
    local modal = I.create_themed_draggable_modal("EasySanaluneVigilanceInvitation", 430, 135, 285, "vigilance_invitation", true)
    local text = W.Label(modal, "", 12, true)
    text:SetPoint("TOPLEFT", 14, -14)
    text:SetPoint("RIGHT", -14, 0)
    text:SetHeight(60)
    modal.text = text
    W.NewButton(modal, L("vigilance_accept"), 178, function() invitation_choice(true) end, true):SetPoint("BOTTOMLEFT", 14, 14)
    W.NewButton(modal, L("vigilance_refuse"), 178, function() invitation_choice(false) end):SetPoint("BOTTOMRIGHT", -14, 14)
    invitationModal = modal
  end
  invitationModal.text:SetText(L("vigilance_invitation", display(job.name), L("vigilance_" .. job.kind)))
  I.apply_modal_position(invitationModal, "vigilance_invitation")
  invitationModal:Show()
end

local function eligible(attack)
  return attack and not attack.noDefenseAttack and not attack.vigilanceExclusion
end

local function attack_chain(id, target)
  local chain, seen = {}, {}
  while id and id ~= "" do
    local attack = attacks[id]
    if seen[id] or not eligible(attack) or not UI.SpellSamePlayer(attack.target, target) then return end
    chain[#chain + 1], seen[id] = attack, true
    id = attack.comboWithRequestId
  end
  return chain
end

function UI.ObserveVigilanceAttack(attack, sender)
  local combat = sync()
  if not combat.active or not attack or not attack.requestId or not attack.target
      or not UI.SpellSamePlayer(combat.startedBy, sender) or not UI.SpellSamePlayer(attack.mjName, sender)
      or not UI.IsAddonCompatible(sender) then return end
  if not attacks[attack.requestId] then attacks[attack.requestId] = attack end
end

function UI.VigilanceMobTarget(head, key, id, target)
  sync()
  local proof = proofs[head] and proofs[head][key]
  local unit = proof and UI.SpellGroupUnit(proof.name)
  if not unit or not UI.IsAddonCompatible(proof.name) or UnitGUID(unit) ~= proof.guid then return end
  for _, attack in ipairs(attack_chain(head, target) or {}) do
    if attack.requestId == id then return { kind = "player", id = proof.guid, name = proof.name } end
  end
end

local function resume(request)
  if not UI.pendingPlayerResolutions[request.id] and UI.ShowPlayerDefensePrompt then
    UI.ShowPlayerDefensePrompt(request.id)
  end
  if UI.RefreshPlayerDefenseQueue then UI.RefreshPlayerDefenseQueue() end
  UI.TryResolvePlayerDefense(request.id)
end

function UI.RequestVigilanceReroll(request, wait)
  sync()
  if not combatId or request.defenseCombatId ~= combatId or wait.retryClosed or (wait.retryCount or 0) >= 2 then return false end
  local retry = token()
  wait.retry, wait.retryCount = retry, (wait.retryCount or 0) + 1
  local id = combatId
  local function transmit(attempt)
    if id ~= combatId or UI.pendingPlayerDefenseRequests[request.id] ~= request or wait.retry ~= retry then return end
    if attempt > 22 or not send(wait.name, wait.retryCancel and "retry_cancel" or "retry", request.id, wait.key, retry) then
      wait.retry, wait.retryClosed = nil, true
      C_Timer.After(0, function() resume(request) end)
      return
    end
    C_Timer.After(2, function() transmit(attempt + 1) end)
  end
  transmit(1)
  return true
end

function UI.CancelVigilanceReroll(request, wait)
  if wait.retry and not wait.retryCancel then
    wait.retryCancel = true
    send(wait.name, "retry_cancel", request.id, wait.key, wait.retry)
  end
end

function UI.BeginVigilanceDefense(request)
  sync()
  if request.vigilance or request.defenseCombatId ~= combatId or not combatId
      or UI.pendingPlayerResolutions[request.id] then return false end
  local chain = attack_chain(request.id, UnitName("player"))
  if not chain then return false end
  local book = S.get_list(I.getState())
  local state = links(book)
  local link = state and state.vigilanceIn
  if not link or S.has_vigilance(book) or peer_guid(link.name) ~= link.guid or not UI.IsAddonCompatible(link.name) then return false end
  local id = combatId
  local wait = { name = link.name, guid = link.guid, kind = link.kind, key = token(), linkKey = link.key, waiting = true, book = book }
  request.vigilance = wait
  for index = 2, #chain do
    local ancestorId = chain[index].requestId
    local ancestor = UI.pendingPlayerDefenseRequests[ancestorId]
    if ancestor and not UI.pendingPlayerResolutions[ancestorId] then
      ancestor.vigilanceCoveredBy = request.id
    end
  end
  local function retry(attempt)
    if UI.pendingPlayerDefenseRequests[request.id] ~= request or request.vigilance ~= wait or not wait.waiting then return end
    if id ~= combatId or id ~= (UI.GetCombatState().active and tostring(UI.GetCombatState().combatId)) then return end
    if UI.pendingPlayerDefenseRequests[request.vigilanceCoveredBy] then wait.waiting = nil; return end
    if attempt > 12 or book ~= S.get_list(I.getState()) or not send(link.name, "ask", request.id, wait.key, link.key) then
      wait.waiting = nil
      if attempt > 1 then resume(request) end
      return
    end
    C_Timer.After(2, function() retry(attempt + 1) end)
  end
  retry(1)
  return wait.waiting == true
end

local function may_react(job, defense)
  return sync().active and GetTime() < job.expires and peer_guid(job.name) == job.guid
    and links(job.book) and links(job.book).vigilanceOut == job.link
    and active_passive(job.book, job.link.spellId, job.link.kind)
    and (not defense or UI.CanActorDefend(job.book, defense))
end

local function send_reply(job)
  if job.stage == "result" then
    send(job.name, "result", job.id, job.key, job.defense, job.raw, job.total, job.crit, job.critFailure)
  elseif job.stage == "pass" then send(job.name, "pass", job.id, job.key) end
end

local function finish_reaction(job, stage)
  job.stage = stage
  if offeredReaction == job then
    offeredReaction = nil
    if reactionModal then reactionModal:Hide() end
  end
  send_reply(job)
  show_next_reaction()
end

local function choose_reaction(defense)
  local job = offeredReaction
  if not job then return end
  if not defense or not may_react(job, defense) then finish_reaction(job, "pass"); return end
  job.defense, job.stage = defense, "roll"
  if reactionModal then reactionModal:Hide() end
  local name = Core.MJ.get_defense_rand_name(defense)
  local low, high = UI.GetPlayerDefenseRange(defense)
  job.low, job.high = low, high
  local context = { book = job.book, name = name, kind = defense, targetKey = UI.StatusRequestActor(job.chain[1], true) }
  context.canRoll = function() return job.stage == "roll" and may_react(job, defense) end
  context.onResult = function(roll, rollContext)
    if not context.canRoll() then return end
    local bonus = tonumber(UI.Buffs.GetTotalBonusForRand(name)) or 0
    local state = I.getState()
    job.raw = roll
    job.total = math.max(-1000000, math.min(1000000, UI.AdjustStatusTotal(job.book, roll + bonus, rollContext)))
    job.crit = select(1, I.get_adjusted_crit_threshold("crit_def_success", tonumber(state.crit_def_success))) or 0
    job.critFailure = tonumber(state.crit_def_failure_visual) or 0
    local mj = UI.GetSpellMJ()
    if not mj then finish_reaction(job, "pass"); return end
    for _, attack in ipairs(job.chain) do
      if attack.managedMobAttack then UI.TrackDamageCast(attack.requestId, mj, attack.managedMobAttack, job.book) end
    end
    -- Le MJ confirme que le protecteur accepte de recevoir les effets de cette attaque.
    job.stage = "claim"
    local function claim()
      if job.stage ~= "claim" then return end
      if not may_react(job, defense) then finish_reaction(job, "pass"); return end
      send(mj, "claim", job.id, job.key)
      C_Timer.After(1, claim)
    end
    claim()
  end
  UI.RollWithStatuses(low, high, context)
end

local function answer_retry(job, key, receipt)
  if receipt.done then
    if receipt.raw ~= nil then send(job.name, "rerolled", job.id, job.key, key, receipt.raw, receipt.total)
    else send(job.name, "retry_pass", job.id, job.key, key) end
  end
end

local function receive_retry(job, key, cancel)
  job.retries = job.retries or {}
  local previous = job.retries[key]
  if previous then
    if cancel and not previous.done then UI.CancelUnlaunchedDefenseReroll(previous.offer)
    else answer_retry(job, key, previous) end
    return
  end
  if job.pendingRetry or (job.retryCount or 0) >= 2 then return end
  local receipt, id = {}, combatId
  job.retries[key], job.pendingRetry = receipt, receipt
  job.retryCount = (job.retryCount or 0) + 1
  local deadline = GetTime() + 41
  local function valid()
    return combatId == id and reactions[job.key] == job and GetTime() < deadline
      and peer_guid(job.name) == job.guid and job.book == S.get_list(I.getState())
  end
  local function done(roll, context)
    if receipt.done then return end
    receipt.done, job.pendingRetry = true, nil
    if roll ~= nil then
      local name = Core.MJ.get_defense_rand_name(job.defense)
      local bonus = tonumber(UI.Buffs.GetTotalBonusForRand(name)) or 0
      local total = math.max(-1000000, math.min(1000000, UI.AdjustStatusTotal(job.book, roll + bonus, context)))
      if total > job.total or total == job.total and roll > job.raw then job.raw, job.total = roll, total end
      receipt.raw, receipt.total = job.raw, job.total
    end
    if combatId == id then answer_retry(job, key, receipt) end
  end
  if not cancel then
    receipt.offer = UI.OfferVigilanceReroll(job.book, job.chain[1], job.defense, job.low, job.high, valid, done)
  end
  if receipt.offer then
    C_Timer.After(41, function() done() end)
  else
    done()
  end
end

show_next_reaction = function()
  if offeredReaction then return end
  local nextJob
  for _, job in pairs(reactions) do
    if job.stage == "queued" and GetTime() < job.expires and (not nextJob or job.sequence < nextJob.sequence) then
      nextJob = job
    end
  end
  if not nextJob then return end
  offeredReaction = nextJob
  local physical, magic = may_react(nextJob, "PHY_DEF"), may_react(nextJob, "MAG_DEF")
  if not physical and not magic then finish_reaction(nextJob, "pass"); return end
  if not reactionModal then
    local W = UI.Widgets
    local modal = I.create_themed_draggable_modal("EasySanaluneVigilanceReaction", 430, 160, 285, "vigilance_reaction", true)
    local text = W.Label(modal, "", 12, true)
    text:SetPoint("TOPLEFT", 14, -13)
    text:SetPoint("RIGHT", -14, 0)
    text:SetHeight(66)
    modal.text = text
    modal.physical = W.NewButton(modal, L("vigilance_physical"), 192, function() choose_reaction("PHY_DEF") end, true)
    modal.physical:SetPoint("BOTTOMLEFT", 14, 48)
    modal.magic = W.NewButton(modal, L("vigilance_magic"), 192, function() choose_reaction("MAG_DEF") end, true)
    modal.magic:SetPoint("BOTTOMRIGHT", -14, 48)
    W.NewButton(modal, L("vigilance_pass"), 152, function() choose_reaction() end):SetPoint("BOTTOM", 0, 14)
    reactionModal = modal
  end
  nextJob.stage = "offered"
  local attack = nextJob.chain[1]
  local source = attack.mobName ~= "" and attack.mobName or attack.mjName
  reactionModal.text:SetText(L("vigilance_reaction", L("vigilance_" .. nextJob.link.kind), display(nextJob.name), display(source)))
  reactionModal.physical:SetEnabled(physical and true or false)
  reactionModal.magic:SetEnabled(magic and true or false)
  I.apply_modal_position(reactionModal, "vigilance_reaction")
  reactionModal:Show()
end

local function receive_invitation(book, state, sender, guid, key, kind)
  if not S.vigilance_kind(kind) then return end
  local link = state and state.vigilanceIn
  if link and link.key == key and link.guid == guid then send(sender, "accept", "-", key); return end
  if incomingOffer and incomingOffer.key == key and incomingOffer.guid == guid then
    if incomingOffer.answer then send(sender, incomingOffer.answer, "-", key) end
    return
  end
  if S.has_vigilance(book) or link or incomingOffer and not incomingOffer.answer then
    send(sender, "refuse", "-", key); return
  end
  local job = { name = sender, guid = guid, key = key, kind = kind, book = book }
  incomingOffer = job
  show_invitation(job)
  C_Timer.After(19, function()
    if incomingOffer == job and not job.answer then invitation_choice(false) end
  end)
end

function UI.HandleVigilanceMessage(message, channel, sender)
  if message:sub(1, 10) ~= "VIGILANCE|" then return false end
  local combat = sync()
  local f = S.decode_fields(message)
  local verb, id, key = f[3], f[5], f[6]
  if channel ~= "WHISPER" or #message > 255 or not combatId or f[2] ~= "1" or f[4] ~= combatId
      or not id or id == "" or not valid_token(key) or not UI.IsAddonCompatible(sender) then return true end
  local fromMJ = UI.IsSpellMJPeer(sender)
  local guid = peer_guid(sender)
  if fromMJ and verb == "claim" and UI.SpellSamePlayer(sender, UnitName("player")) then guid = UnitGUID("player") end
  if not guid and verb ~= "proof" then return true end
  local book = S.get_list(I.getState())
  local state = links(book)
  if verb == "invite" and #f == 7 and id == "-" then
    receive_invitation(book, state, sender, guid, key, f[7])
  elseif (verb == "accept" or verb == "refuse") and #f == 6 and id == "-" then
    local job = invitation
    if job and job.guid == guid and job.key == key then
      invitation = nil
      if verb == "accept" and active_passive(job.book, job.spellId, job.kind) then
        state = C.state(job.book, combat)
        local old = state.vigilanceOut
        state.vigilanceOut = { name = sender, guid = guid, key = key, kind = job.kind, spellId = job.spellId }
        if old then release(old) end
        save()
        I.l_print("vigilance_confirmed", display(sender))
      elseif verb == "accept" then release(job)
      else I.l_print("vigilance_refused", display(sender)) end
    elseif verb == "accept" then
      local outgoing = state and state.vigilanceOut
      if not (outgoing and outgoing.guid == guid and outgoing.key == key) then release({ name = sender, key = key }) end
    end
  elseif verb == "release" and #f == 6 and id == "-" then
    if incomingOffer and incomingOffer.guid == guid and incomingOffer.key == key then
      incomingOffer = nil
      if invitationModal then invitationModal:Hide() end
    end
    if state then
      for _, field in ipairs({ "vigilanceIn", "vigilanceOut" }) do
        local link = state[field]
        if link and link.guid == guid and link.key == key then state[field] = nil; save() end
      end
    end
    for _, request in pairs(UI.pendingPlayerDefenseRequests) do
      local wait = request.vigilance
      if wait and wait.waiting and wait.guid == guid and wait.linkKey == key then
        wait.waiting = nil
        resume(request)
      end
    end
  elseif verb == "ask" and #f == 7 then
    local reaction = reactions[key]
    if reaction then
      if reaction.id == id and reaction.guid == guid then send_reply(reaction) end
      return true
    end
    if not attacks[id] then return true end
    local link = state and state.vigilanceOut
    local chain = attack_chain(id, sender)
    if not link or link.key ~= f[7] or link.guid ~= guid then
      if not invitation or invitation.key ~= f[7] or invitation.guid ~= guid then
        send(sender, "pass", id, key)
      end
      return true
    end
    if not chain or not active_passive(book, link.spellId, link.kind) then
      send(sender, "pass", id, key); return true
    end
    serial = serial + 1
    local job = { name = sender, guid = guid, book = book, id = id, key = key, link = link, chain = chain,
      stage = "queued", sequence = serial, expires = GetTime() + 21 }
    reactions[key] = job
    -- Une défense contre un combo couvre les attaques précédentes déjà proposées.
    if #chain > 1 then
      local ancestors = {}
      for index = 2, #chain do ancestors[chain[index].requestId] = true end
      for _, previous in pairs(reactions) do
        if previous.guid == guid and ancestors[previous.id] and previous.stage ~= "pass" and previous.stage ~= "result" then
          previous.stage = "pass"
          if offeredReaction == previous then
            offeredReaction = nil
            if reactionModal then reactionModal:Hide() end
          end
          send_reply(previous)
        end
      end
    end
    C_Timer.After(21, function()
      if reactions[key] == job and job.stage ~= "result" and job.stage ~= "pass" then finish_reaction(job, "pass") end
    end)
    show_next_reaction()
  elseif verb == "claim" and #f == 6 and UI.IsSpellMJPeer(UnitName("player")) then
    local attack = attacks[id]
    if not attack or UI.SpellSamePlayer(attack.target, sender) or not attack_chain(id, attack.target) then return true end
    proofs[id] = proofs[id] or {}
    local proof = proofs[id][key]
    if proof and proof.guid ~= guid then return true end
    proofs[id][key] = { name = sender, guid = guid }
    send(sender, "proof", id, key)
  elseif verb == "proof" and #f == 6 and fromMJ then
    local job = reactions[key]
    if job and job.id == id and job.stage == "claim" then finish_reaction(job, "result") end
  elseif (verb == "retry" or verb == "retry_cancel") and #f == 7 and valid_token(f[7]) then
    local job = reactions[key]
    if job and job.id == id and job.guid == guid and job.stage == "result" then
      receive_retry(job, f[7], verb == "retry_cancel")
    end
  elseif (verb == "retry_pass" and #f == 7) or (verb == "rerolled" and #f == 9) then
    local request = UI.pendingPlayerDefenseRequests[id]
    local wait = request and request.vigilance
    local resolution = UI.pendingPlayerResolutions[id]
    if not wait or not wait.retry or wait.retry ~= f[7] or wait.guid ~= guid
        or wait.key ~= key or not resolution then return true end
    if verb == "rerolled" then
      local raw, total = Core.Damage.amount(f[8]), Core.Damage.reduction(f[9])
      if not raw or not total or total < wait.total then return true end
      wait.raw, wait.total, wait.rerolled = raw, total, true
      if wait.kind == "semi" then resolution.defenderRoll.roll = raw end
    else wait.retryClosed = true end
    wait.retry, wait.retryCancel = nil, nil
    resume(request)
  elseif (verb == "pass" and #f == 6) or (verb == "result" and #f == 11) then
    local request = UI.pendingPlayerDefenseRequests[id]
    local wait = request and request.vigilance
    if not wait or not wait.waiting or wait.guid ~= guid or wait.key ~= key or wait.book ~= book then return true end
    if verb == "result" then
      local raw, total = Core.Damage.amount(f[8]), Core.Damage.reduction(f[9])
      local crit, failure = Core.Damage.amount(f[10]), Core.Damage.amount(f[11])
      if (f[7] ~= "PHY_DEF" and f[7] ~= "MAG_DEF") or not raw or not total or not crit or not failure then return true end
      if not state or not state.vigilanceIn or state.vigilanceIn.key ~= wait.linkKey then return true end
      wait.defense, wait.raw, wait.total, wait.crit, wait.critFailure = f[7], raw, total, crit, failure
    end
    wait.waiting = nil
    if wait.total and wait.kind == "semi" then UI.StartSemiVigilanceDefense(id, wait) end
    resume(request)
  end
  return true
end
