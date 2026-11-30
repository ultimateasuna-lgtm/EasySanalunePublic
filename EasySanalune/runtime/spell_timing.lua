-- Suivi des incantations du combat et confirmation du lanceur à chaque tour de son camp.

local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, T = UI._internals, Core.Spells, Core.SpellTiming
local L = _G.EasySanaluneLocale.get
local timing, scheduled = T.new(), false

local function timing_context(combat)
  if combat.active then return combat end
  local seconds = Core.SpellActions.PEACEFUL_TURN_SECONDS
  return { active = true, peaceful = true, combatId = "peaceful", side = "ally", startSide = "ally",
    round = 1, phase = GetTime() * 2 / seconds }
end

local function refresh()
  if UI.Spells and UI.Spells.Refresh then UI.Spells.Refresh() end
  if UI.MOB_SPELL_BOOK and UI.MOB_SPELL_BOOK:IsShown() then UI.MOB_SPELL_BOOK:Refresh() end
  if UI.RefreshCastContinuationPrompt then UI.RefreshCastContinuationPrompt() end
end

local function find_spell(book, id)
  for _, spell in ipairs(book) do if spell.id == id then return spell end end
end

local function cast_context_valid(cast)
  local state, payload = I.getState(), cast.payload
  if payload.mobCast then
    local mob = state.mj_mobs[payload.mobId]
    return mob == payload.mob and cast.book == mob and find_spell(mob.spells or {}, cast.spell.id) ~= nil
  end
  local book = S.get_list(state)
  return cast.book == book and find_spell(book, cast.spell.id) ~= nil
end

local function selected_mob(request)
  local state, combat = I.getState(), UI.GetCombatState()
  local own = state.mj_enabled and UI.SpellSamePlayer(combat.startedBy, UnitName("player"))
  local synced = not own and UI.GetSyncedMobState()
  if not own and (not synced or not synced.complete or not UI.SpellSamePlayer(synced.sender, UI.GetSpellMJ())) then return end
  for id, mob in pairs((own and state.mj_mobs or synced and synced.mobs) or {}) do
    if tostring(mob.id or id) == tostring(request.mobId) and mob.name == request.mobName then
      return mob, own, synced and synced.syncId or ""
    end
  end
end

function UI.GetSpellTimingStatus(book, spell)
  if UI.CheckSpellControl then
    local allowed, remaining, reason = UI.CheckSpellControl(book, spell, true)
    if not allowed then return reason or "silenced", remaining end
  end
  local kind, remaining, cast = T.status(timing, book, spell.id, timing_context(UI.GetCombatState()))
  if cast and cast.sending then return "sending", 0 end
  if kind then return kind, remaining end
  for _, transfer in pairs(UI.spellTransfers.outgoing) do
    if transfer.profileList == book and transfer.spellId == spell.id then return "sending", 0 end
  end
end

function UI.CheckSpellTiming(book, spell, released)
  if UI.CheckSpellControl and not UI.CheckSpellControl(book, spell) then return false end
  local combat = timing_context(UI.GetCombatState())
  local kind, remaining, cast = T.status(timing, book, spell.id, combat)
  if released and cast == released and cast.sending and remaining == 0 and cast.side == combat.side and (combat.peaceful or T.confirmed(cast, combat)) then return true end
  if released then I.l_print("spell_follow_stale"); return false end
  if kind then
    I.l_print(kind == "casting" and "spell_cast_busy" or "spell_cooldown_busy", I.escape_chat_message(spell.name), remaining)
    return false
  end
  return true
end

function UI.QueueSpellIncantation(data, request)
  local spell, book, combat = S.normalize(data.spell), data.profileList or S.get_list(I.getState()), UI.GetCombatState()
  local mob, own
  if spell.targeting or spell.damageType == "support" then
    if not UI.ValidateSpellTargets(spell, UnitName("player")) then I.l_print("spell_target_changed"); return false end
  else
    mob, own = selected_mob(request)
    if not mob then I.l_print("spell_target_changed"); return false end
  end
  local visited = {}
  for id, value in pairs(data.visited or {}) do visited[id] = value end
  local payload = { request = request, mj = UI.GetSpellMJ(), mob = own and mob or nil, actorSide = "ally",
    bonus = data.bonus, statName = data.statName, depth = data.depth, visited = visited, npcUnitGuid = data.npcUnitGuid, asterism = data.asterism }
  local cast = T.queue(timing, book, spell, combat, payload)
  if not cast then return false end
  UI.PublishIncantation(cast, true)
  if request.doubleAction and UI.MarkDoubleActionSpent then UI.MarkDoubleActionSpent(data.doubleActionTarget) end
  UI.MarkCurrentPlayerTurnPlayed()
  I.l_print("spell_cast_started", I.escape_chat_message(spell.name), spell.castTurns, cast.round,
    I.l_get(cast.side == "ally" and "mj_combat_side_ally" or "mj_combat_side_enemy"))
  refresh()
  return true
end

local function cancel(cast, reason)
  if T.cancel(timing, cast) then
    if not cast.payload.peaceful then UI.PublishIncantation(cast, false) end
    I.l_print("spell_cast_cancelled", I.escape_chat_message(cast.spell.name), L(reason))
  end
end

function UI.QueuePeacefulSpell(book, spell, launch)
  local cast = T.queue(timing, book, spell, timing_context(UI.GetCombatState()), { peaceful = true, launch = launch })
  if not cast then return false end
  local seconds = spell.castTurns * Core.SpellActions.PEACEFUL_TURN_SECONDS
  I.l_print("spell_peaceful_cast_started", I.escape_chat_message(spell.name), seconds)
  refresh()
  return true
end

local function targets_key(cast, key)
  local payload = cast.payload
  if payload.mobCast and payload.target then
    local target = payload.target
    if (target.kind == "mob" and "mob:" .. target.id or target.id) == key then return true end
  end
  for _, target in ipairs(cast.spell.castTargets or {}) do
    if (target.kind == "mob" and "mob:" .. target.id or target.id) == key then return true end
  end
  local request = payload.request
  return not payload.mobCast and cast.spell.damageType ~= "support" and request and "mob:" .. tostring(request.mobId) == key
end

function UI.CancelIncantationsTargeting(key)
  local combat, selected = UI.GetCombatState(), {}
  if not combat.active then return end
  T.sync(timing, combat)
  for _, saved in pairs(timing.books) do
    for _, cast in pairs(saved.casts) do
      if not cast.sending and targets_key(cast, key) then selected[#selected + 1] = cast end
    end
  end
  for _, cast in ipairs(selected) do
    cancel(cast, "tactic_target_unconscious")
    T.cooldown(timing, cast.book, cast.spell, combat)
  end
  if #selected > 0 then refresh() end
end

local function unconscious_target(cast)
  if not UI.GetActorConditions then return end
  local keys = {}
  local payload = cast.payload
  if payload.mobCast and payload.target then
    local target = payload.target
    keys[#keys + 1] = target.kind == "mob" and "mob:" .. target.id or target.id
  elseif cast.spell.damageType ~= "support" and payload.request then keys[#keys + 1] = "mob:" .. tostring(payload.request.mobId) end
  for _, target in ipairs(cast.spell.castTargets or {}) do keys[#keys + 1] = target.kind == "mob" and "mob:" .. target.id or target.id end
  for _, key in ipairs(keys) do
    local _, unconscious = UI.GetActorConditions(key)
    if unconscious then return key end
  end
end

function UI.CancelActorIncantations(book, reason)
  local cancelled = false
  for _, cast in ipairs(UI.GetActiveIncantations(book)) do cancel(cast, reason); cancelled = true end
  if cancelled then refresh() end
end

function UI.GetActiveIncantations(book)
  T.sync(timing, timing_context(UI.GetCombatState()))
  local saved, result = timing.books[book], {}
  for _, cast in pairs(saved and saved.casts or {}) do if not cast.sending then result[#result + 1] = cast end end
  table.sort(result, function(a, b) return a.serial < b.serial end)
  return result
end

function UI.RefreshIncantationMetadata(book)
  for _, cast in ipairs(UI.GetActiveIncantations(book)) do UI.PublishIncantation(cast, true) end
end

function UI.FindIncantationToken(token)
  T.sync(timing, UI.GetCombatState())
  for book, saved in pairs(timing.books) do
    if book == S.get_list(I.getState()) then
    for _, cast in pairs(saved.casts) do if cast.controlToken == token and not cast.sending then return cast end end
    end
  end
end

function UI.ApplyIncantationHit(cast, amount)
  T.sync(timing, UI.GetCombatState())
  if not Core.Damage.amount(amount) or amount == 0 or not cast or not T.contains(timing, cast) or cast.sending then return false, 0, 1, false end
  local threshold = Core.Control.interrupt_cost(cast.book, cast.payload.mobCast)
  if amount < threshold then return false, 0, threshold, false end
  cancel(cast, "control_interrupt_reason")
  refresh()
  return true, threshold, threshold, true
end

function UI.CancelSilencedIncantations(book)
  for _, cast in ipairs(UI.GetActiveIncantations(book)) do
    if not UI.CheckSpellControl(book, cast.spell, true) then cancel(cast, "control_silence_reason") end
  end
  refresh()
end

function UI.QueueMobSpellIncantation(id, mob, spell, target)
  local combat = UI.GetCombatState()
  local cast = T.queue(timing, mob, spell, combat, { mobCast = true, mobId = id, mob = mob, target = target, actorSide = "enemy",
    targetMob = target and target.kind == "mob" and I.getState().mj_mobs[tonumber(target.id)] or nil })
  if not cast then return false end
  I.l_print("spell_cast_started", I.escape_chat_message(mob.name .. " : " .. spell.name), spell.castTurns, cast.round,
    I.l_get(cast.side == "ally" and "mj_combat_side_ally" or "mj_combat_side_enemy"))
  refresh()
  return true
end

local function release_ready()
  scheduled = false
  local combat, state = UI.GetCombatState(), I.getState()
  local book = S.get_list(state)
  if next(UI.spellTransfers.outgoing) then return end
  for _, cast in ipairs(T.due(timing, combat)) do
    local payload, spell = cast.payload, cast.spell
    if not T.confirmed(cast, combat) then
      -- Le temps écoulé ne vaut pas accord du lanceur.
    elseif payload.mobCast then
      local mob = state.mj_mobs[payload.mobId]
      local target = payload.target
      if mob ~= payload.mob or not find_spell(mob.spells, spell.id)
          or target and target.kind == "mob" and state.mj_mobs[tonumber(target.id)] ~= payload.targetMob then
        cancel(cast, "spell_cast_target_lost")
      elseif not UI.CheckSpellControl(mob, spell) then cancel(cast, "control_silence_reason")
      else
        cast.sending = true
        if not UI.CastMobSpell(payload.mobId, spell, target, cast) then cancel(cast, "spell_cast_send_failed") end
      end
    elseif not UI.CheckSpellControl(cast.book, spell) then
      cancel(cast, "control_silence_reason")
    elseif cast.book ~= book or not find_spell(book, spell.id) or not IsInGroup()
        or not UI.SpellSamePlayer(payload.mj, UI.GetSpellMJ()) then
      cancel(cast, "spell_cast_context_changed")
    else
      local request, valid = payload.request, true
      local syncId = request.mobSyncId
      if spell.targeting or spell.damageType == "support" then
        valid = UI.ValidateSpellTargets(spell, UnitName("player"))
      else
        local mob, own, currentSyncId = selected_mob(request)
        valid = mob and (not payload.mob or own and payload.mob == mob)
        syncId = currentSyncId
      end
      if not valid then
        cancel(cast, "spell_cast_target_lost")
      elseif UI.CheckResourceSpell and not UI.CheckResourceSpell(book, spell.id) then
        cancel(cast, "spell_cast_send_failed")
      else
        local data = { spell = spell, profileList = book, bonus = payload.bonus, statName = payload.statName,
          depth = payload.depth, visited = payload.visited, timedCast = cast, npcUnitGuid = payload.npcUnitGuid, asterism = payload.asterism,
          origin = { combatId = tostring(combat.combatId or ""), round = combat.round, side = combat.side } }
        cast.sending = true
        UI.PublishIncantation(cast, false)
        UI.SendRandRequest(request.min, request.max, request.randName, spell.description, "offensive",
          request.mobName, request.mobId, syncId, request.isBehindAttack, true, true, nil, nil, nil,
          request.noDodgeAttack, request.noDefenseAttack, data)
        if cast.transferId then
          I.l_print("spell_cast_released", I.escape_chat_message(spell.name))
          refresh()
          return
        end
        if cast.awaitingRange then return end
        cancel(cast, "spell_cast_send_failed")
      end
    end
  end
  refresh()
end

local continuation
function UI.RefreshCastContinuationPrompt()
  local combat = UI.GetCombatState()
  if continuation and continuation:IsShown() then
    local item = continuation.item
    if item and T.contains(timing, item.cast) and item.round == combat.round and item.side == combat.side
        and not item.cast.sending and not T.confirmed(item.cast, combat)
        and cast_context_valid(item.cast)
        and not (UI.IsActorUnconscious and UI.IsActorUnconscious(item.cast.book)) then return end
    continuation.item = nil
    continuation:Hide()
  end
  if not combat.active then return end
  local cast
  for _, candidate in ipairs(T.continuations(timing, combat)) do
    if not cast_context_valid(candidate) then cancel(candidate, "spell_cast_context_changed")
    elseif UI.IsActorUnconscious and UI.IsActorUnconscious(candidate.book) then cancel(candidate, "vitality_cast_cancelled")
    else cast = candidate; break end
  end
  if not cast or UI.IsActorUnconscious and UI.IsActorUnconscious(cast.book) then return end
  if not continuation then
    local W = UI.Widgets
    continuation = I.create_themed_draggable_modal("EasySanaluneCastContinuation", 510, 205, 350, "cast_continuation", true)
    W.Label(continuation, L("cast_continue_title"), 14, true):SetPoint("TOPLEFT", 14, -12)
    continuation.text = W.Label(continuation, "", 12)
    continuation.text:SetPoint("TOPLEFT", 14, -46)
    continuation.text:SetPoint("RIGHT", continuation, "RIGHT", -14, 0)
    continuation.text:SetHeight(100)
    local function choose(keep)
      local item = continuation.item
      if not item then return end
      local current = UI.GetCombatState()
      if item.round ~= current.round or item.side ~= current.side or not T.contains(timing, item.cast) then
        UI.RefreshCastContinuationPrompt(); return
      end
      if not cast_context_valid(item.cast) then UI.RefreshCastContinuationPrompt(); return end
      continuation.item = nil
      continuation:Hide()
      if not keep then cancel(item.cast, "cast_stopped_reason")
      elseif UI.CheckSpellControl(item.cast.book, item.cast.spell) then
        T.confirm(timing, item.cast, current)
        I.l_print("cast_continued", I.escape_chat_message(item.cast.spell.name))
      else cancel(item.cast, "spell_cast_context_changed") end
      UI.SyncSpellTiming(current)
    end
    W.CloseButton(continuation, function() choose(false) end)
    W.NewButton(continuation, L("cast_stop"), 180, function() choose(false) end):SetPoint("BOTTOMLEFT", 14, 14)
    W.NewButton(continuation, L("cast_continue"), 284, function() choose(true) end, true):SetPoint("BOTTOMRIGHT", -14, 14)
    UI.CAST_CONTINUATION_PROMPT = continuation
  end
  continuation.item = { cast = cast, round = combat.round, side = combat.side }
  local caster = cast.payload.mobCast and cast.payload.mob.name or UnitName("player")
  local remaining = math.max(0, cast.round - combat.round)
  continuation.text:SetText(I.escape_chat_message(L("cast_continue_question", caster, cast.spell.name, remaining)))
  local height = math.max(100, continuation.text:GetStringHeight() + 6)
  continuation.text:SetHeight(height)
  continuation:SetHeight(height + 105)
  continuation:Show()
end

function UI.SyncSpellTiming(combat)
  local context = timing_context(combat)
  T.sync(timing, context)
  if not combat.active then
    for _, cast in ipairs(T.due(timing, context)) do
      cast.sending = true
      if not cast_context_valid(cast) or not cast.payload.launch(cast) then cancel(cast, "spell_cast_send_failed") end
    end
    refresh()
    return
  end
  local keys = {}
  for _, saved in pairs(timing.books) do
    for _, cast in pairs(saved.casts) do
      local key = unconscious_target(cast)
      if key then keys[key] = true end
    end
  end
  for key in pairs(keys) do UI.CancelIncantationsTargeting(key) end
  UI.RefreshCastContinuationPrompt()
  local ready = false
  for _, cast in ipairs(T.due(timing, combat)) do if T.confirmed(cast, combat) then ready = true; break end end
  if not scheduled and ready then
    scheduled = true
    -- Laisser le temps à la nouvelle phase d'arriver aussi sur le client du MJ.
    C_Timer.After(0.25, release_ready)
  end
  refresh()
end

function UI.SpellTimingAccepted(book, spell, cast)
  if cast then
    T.cancel(timing, cast)
    if not cast.payload.peaceful then UI.PublishIncantation(cast, false) end
  end
  local combat = UI.GetCombatState()
  T.cooldown(timing, book, spell, timing_context(combat))
  if combat.active then UI.SyncSpellTiming(combat) else refresh() end
end

function UI.SpellTimingFailed(cast)
  if cast then cancel(cast, "spell_cast_send_failed") end
  UI.SyncSpellTiming(UI.GetCombatState())
end

if C_Timer and C_Timer.NewTicker then
  C_Timer.NewTicker(1, function()
    local combat = UI.GetCombatState()
    if combat.active then return end
    local state = I.getState()
    if not state then return end
    local changed = Core.CombatEffects.sync(combat, state)
    if UI.TickPeriodicSpellEffects(combat) then changed = true end
    for _, book in ipairs(state.profile_spells or {}) do
      local _, expired = Core.Statuses.sync(book, combat, "ally")
      if expired then changed = true end
    end
    if changed then UI.RefreshSpellModifiers() end
    UI.ClearExpiredSpellChecks()
    if timing.combatId ~= "peaceful" then return end
    local busy = false
    for book, saved in pairs(timing.books) do
      if next(saved.casts) or next(saved.cooldowns) then busy = true
      else timing.books[book] = nil end
    end
    if busy then
      UI.SyncSpellTiming(combat)
      -- Les recharges doivent aussi expirer quand le module Sorts est fermé.
      local context = timing_context(combat)
      for book, saved in pairs(timing.books) do
        for id in pairs(saved.cooldowns) do T.status(timing, book, id, context) end
      end
    end
  end)
end
