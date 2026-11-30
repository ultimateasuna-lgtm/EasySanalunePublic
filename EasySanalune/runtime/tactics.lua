local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, D, C = UI._internals, Core.Spells, Core.Damage, Core.Conditions
local L = _G.EasySanaluneLocale.get
local mirrors, sent, pending, receipts, choices, prompts = {}, {}, {}, {}, {}, {}
local combatId, serial, revision = nil, 0, 0
local epoch = GetServerTime() * 1000 + math.floor((GetTime() % 1) * 1000)
local syncing = false
local releases = {}

local function owner()
  return I.getState().mj_enabled and UI.SpellSamePlayer(UI.GetCombatState().startedBy, UnitName("player"))
end

local function next_id()
  serial = serial + 1
  return "t" .. GetServerTime() .. "-" .. serial
end

local function sync()
  local combat = UI.GetCombatState()
  local id = combat.active and tostring(combat.combatId or "") or nil
  if combatId ~= id then
    combatId, mirrors, sent, pending, receipts, choices, prompts = id, {}, {}, {}, {}, {}, {}, {}
    releases = {}
  end
  return combat
end

function UI.ActorKey(book)
  for id, mob in pairs(I.getState().mj_mobs or {}) do
    if book == mob then return owner() and "mob:" .. id or nil end
  end
  if book == S.get_list(I.getState()) then return UnitGUID("player") end
end

local function local_actor(key)
  local id = type(key) == "string" and key:match("^mob:(%d+)$")
  if id then return owner() and I.getState().mj_mobs[tonumber(id)], "enemy" end
  if key == UnitGUID("player") then return S.get_list(I.getState()), "ally" end
end

local function actor_name(key)
  if type(key) ~= "string" then return end
  local mobId = key:match("^mob:(%d+)$")
  if mobId then
    local source = owner() and I.getState().mj_mobs
    if not source then
      local synced = UI.GetSyncedMobState()
      source = synced and synced.complete and UI.SpellSamePlayer(synced.sender, UI.GetSpellMJ()) and synced.mobs
    end
    local mob = source and source[tonumber(mobId)]
    return mob and mob.name
  end
  for _, target in ipairs(UI.GetSpellTargetCandidates("all_allies", UnitName("player")) or {}) do
    if target.id == key then return target.name end
  end
end

local function relay(packet)
  for _, target in ipairs(UI.GetSpellTargetCandidates("all_allies", UnitName("player")) or {}) do
    if target.id ~= UnitGUID("player") then UI.SendSpellPacket(packet, target.name) end
  end
end

local function refresh()
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  if UI.RefreshSpellModifiers then UI.RefreshSpellModifiers() end
  if UI.RefreshCharacterVitality then UI.RefreshCharacterVitality() end
  if UI.RefreshPlayerDefenseQueue then UI.RefreshPlayerDefenseQueue() end
end

function UI.GetActorConditions(key)
  local combat = sync()
  local book = local_actor(key)
  if book then
    local state = C.state(book, combat)
    return state, UI.IsActorUnconscious(book)
  end
  local record = mirrors[key]
  if record and record.combatId == combatId then
    return record, record.unconscious
  end
end

function UI.ConditionsStatusText(key)
  local saved, unconscious = UI.GetActorConditions(key)
  if unconscious then return L("vitality_unconscious") end
  local labels = {}
  if saved and saved.proneUntil then labels[#labels + 1] = L("condition_prone") end
  if saved and saved.grapple then labels[#labels + 1] = L("condition_grapple") .. " " .. saved.grapple.progress .. "/" .. saved.grapple.required end
  local book = UI.GetStatusTarget and UI.GetStatusTarget(key)
  if book and UI.ActorStatusLabels then
    for _, text in ipairs(UI.ActorStatusLabels(book)) do
      local found = false
      for _, previous in ipairs(labels) do if previous == text or previous:sub(1, #text) == text then found = true end end
      if not found then labels[#labels + 1] = text end
    end
  end
  if #labels > 2 then return labels[1] .. " · " .. labels[2] .. " (+" .. (#labels - 2) .. ")" end
  return #labels > 0 and table.concat(labels, " · ") or nil
end

function UI.IsActorGrappled(book)
  local saved = C.state(book, UI.GetCombatState())
  return saved and saved.grapple ~= nil or false
end

function UI.CanActorDodge(book)
  return C.can_dodge(book, UI.GetCombatState()) and (not UI.CanActorDefend or UI.CanActorDefend(book, "DODGE"))
end

local function accept_state(key, state, packet)
  local previous = mirrors[key]
  if previous and (previous.epoch > state.epoch or previous.epoch == state.epoch and previous.revision >= state.revision) then return false end
  mirrors[key] = state
  if state.unconscious and UI.CancelIncantationsTargeting then UI.CancelIncantationsTargeting(key) end
  if owner() and packet then relay(packet) end
  return true
end

function UI.PublishActorConditions(book, force)
  local combat = sync()
  if not combat.active then return end
  local key = UI.ActorKey(book)
  if not key then return end
  local saved = C.state(book, combat) or {}
  local g = saved.grapple or {}
  local defenses = book.damageDefenses or book.damage_defenses
  local fields = { "TACTIC_STATE", "1", combatId, key, epoch, 0, UI.IsActorUnconscious(book) and "1" or "0",
    saved.proneUntil or "", g.holder or "", "", g.required or 1, g.progress or 0,
    D.control_threshold(defenses, { "physique" }) }
  fields[2], fields[14] = "2", saved.standRound or ""
  local signature = S.encode_fields(fields)
  local changed = sent[key] ~= signature
  if not force and not changed then return end
  sent[key], revision = signature, revision + 1
  fields[6] = revision
  local packet = S.encode_fields(fields)
  if #packet > 255 then return end
  accept_state(key, { combatId = combatId, epoch = epoch, revision = revision, unconscious = fields[7] == "1",
    proneUntil = saved.proneUntil, grapple = saved.grapple, rank = fields[13], standRound = saved.standRound })
  local destination, id = UI.GetSpellMJ(), combatId
  for attempt = 0, 2 do
    C_Timer.After(attempt * 0.6, function()
      if sync().active and combatId == id then
        if owner() then relay(packet) elseif destination then UI.SendSpellPacket(packet, destination) end
      end
    end)
  end
  if fields[7] == "1" and owner() and UI.SyncTactics then UI.SyncTactics() end
  return changed
end

function UI.SetActorProne(book, id)
  local combat = sync()
  local _, side = local_actor(UI.ActorKey(book))
  if C.prone(book, id or next_id(), combat, side or "ally") then
    UI.PublishActorConditions(book); refresh(); return true
  end
  return false
end

function UI.ApplyTacticEffect(book, offer)
  local kind, combat = offer.action.tactic, sync()
  if not kind or UI.IsActorUnconscious(book) or Core.Statuses and kind ~= "stand" and Core.Statuses.immune(book, "physical", UI.GetCombatState()) then return false end
  local applied
  if kind == "stand" then applied = C.stand(book, offer.id, combat)
  elseif UI.ApplyControlStacks(book, offer, "tactic:" .. kind, { "physique" }) then
    if kind == "prone" then return UI.SetActorProne(book, offer.id)
    elseif kind == "grapple" and offer.sourceId ~= UI.ActorKey(book) then
      applied = C.grapple(book, offer.id, offer.sourceId, offer.sender, offer.action.casterPhysicalRank, combat)
    end
  end
  if applied then UI.PublishActorConditions(book); if UI.PublishActorStatuses then UI.PublishActorStatuses(book) end; refresh() end
  return applied or false
end

local function notice(key, ...)
  I.l_print("mj_resolution_text", I.escape_chat_message(L(key, ...)))
end

local function apply_change(key, id, op, holder)
  local book = local_actor(key)
  if not book then return false end
  local ok, count, required, freed
  if op == "stand" and not UI.IsActorUnconscious(book) then ok = C.stand(book, id, sync())
  elseif op == "escape" then ok, count, required, freed = C.escape(book, id, holder, sync())
  elseif op == "release" then ok = C.release(book, id, holder, sync()) end
  if ok then
    UI.PublishActorConditions(book)
    if op == "escape" then notice(freed and "tactic_escaped" or "tactic_escape_progress", actor_name(key) or key, count, required) end
    refresh()
  end
  return ok or false
end

local function change(key, op, holder, callback)
  local id = next_id()
  if local_actor(key) then callback(apply_change(key, id, op, holder)); return end
  local name = actor_name(key)
  if not name or not UI.IsAddonCompatible(name) then I.l_print("addon_update_required"); callback(false); return end
  local combat = sync()
  local version = UI.IsAddonCompatible(name) and "2" or "1"
  local job = { combatId = combatId, round = combat.round, side = combat.side, key = key, op = op, callback = callback, name = name, version = version }
  pending[id] = job
  local packet = S.encode_fields({ "TACTIC_CHANGE", version, id, combatId, combat.round, combat.side, key, op, holder or "" })
  local function send(attempt)
    if pending[id] ~= job or not UI.SpellPhaseMatches(job) then return end
    if attempt > 3 then notice("tactic_delivery_pending", name); return end
    UI.SendSpellPacket(packet, name)
    C_Timer.After(1.2, function() send(attempt + 1) end)
  end
  send(1)
end

local chooser
local function choose(title, candidates, callback, phase, cancelLabel)
  if not chooser then
    local W = UI.Widgets
    chooser = I.create_themed_draggable_modal("EasySanaluneTacticalChoice", 470, 360, 300, "tactical_choice", true)
    chooser.title = W.Label(chooser, "", 14, true)
    chooser.title:SetPoint("TOPLEFT", 14, -12); chooser.title:SetWidth(438); chooser.title:SetHeight(46)
    chooser.scroll, chooser.content = W.ScrollArea(chooser, -68, 56)
    chooser.rows = {}
    local function cancel()
      local fn = chooser.callback; chooser.callback = nil; chooser:Hide()
      if fn then fn(nil) end
    end
    W.CloseButton(chooser, cancel)
    chooser.cancel = W.NewButton(chooser, L("common_cancel"), 200, cancel)
    chooser.cancel:SetPoint("BOTTOMLEFT", 14, 14)
    UI.TACTICAL_PROMPT = chooser
  end
  if chooser:IsShown() then return false end
  chooser.title:SetText(I.escape_chat_message(title)); chooser.callback, chooser.phase = callback, phase
  chooser.cancel:SetText(cancelLabel or L("common_cancel"))
  for index, item in ipairs(candidates) do
    local row = chooser.rows[index]
    if not row then
      row = UI.Widgets.NewButton(chooser.content, "", 422)
      row:SetPoint("TOPLEFT", 4, -4 - (index - 1) * 34)
      row:SetPoint("RIGHT", chooser.content, "RIGHT", -6, 0)
      chooser.rows[index] = row
    end
    row:SetText(I.escape_chat_message(item.name))
    row:SetScript("OnClick", function()
      if not UI.SpellPhaseMatches(chooser.phase) then chooser:Hide(); chooser.callback = nil; return end
      local fn = chooser.callback; chooser.callback = nil; chooser:Hide(); if fn then fn(item) end
    end)
    row:Show()
  end
  for index = #candidates + 1, #chooser.rows do chooser.rows[index]:Hide() end
  chooser.content:SetHeight(math.max(40, #candidates * 34 + 8))
  chooser.scroll.scrollBar:SetValue(0)
  chooser:Show()
  return true
end

local function victims(holder, source)
  local result, own = {}, UI.GetActorConditions(source)
  for key in pairs(mirrors) do
    local record, unconscious = UI.GetActorConditions(key)
    if record and record.grapple and record.grapple.holder == holder and actor_name(key) and not unconscious
        and (not own or not own.grapple or key == source) then
      result[#result + 1] = { key = key, name = actor_name(key) or key }
    end
  end
  table.sort(result, function(a, b) return a.name < b.name end)
  return result
end

function UI.OfferEscapeConversion(target, source, callback)
  local combat = sync()
  if not owner() then return false end
  local holder = target.kind == "mob" and "mob:" .. target.id or target.id
  local unit = not source.mobCaster and UI.SpellGroupUnit(source.sender)
  local sourceKey = source.mobCaster and "mob:" .. source.casterMobId or unit and UnitGUID(unit)
  if not sourceKey then return false end
  UI.SyncTactics()
  local candidates = victims(holder, sourceKey)
  if #candidates == 0 then return false end
  local phase = { combatId = combatId, round = combat.round, side = combat.side }
  local function decide(item)
    if not UI.SpellPhaseMatches(phase) then return end
    if not item then callback(false); return end
    for _, current in ipairs(victims(holder, sourceKey)) do
      if current.key == item.key then change(item.key, "escape", holder, callback); return end
    end
    callback(false)
  end
  if source.mobCaster or UI.SpellSamePlayer(source.sender, UnitName("player")) then
    return choose(L("tactic_escape_choice"), candidates, decide, phase, L("tactic_keep_attack"))
  end
  if not UI.IsAddonCompatible(source.sender) then return false end
  local id = next_id()
  local job = { phase = phase, sender = source.sender, candidates = candidates, decide = decide }
  choices[id] = job
  local packet = S.encode_fields({ "TACTIC_CHOICE", "1", id, combatId, combat.round, combat.side, holder, sourceKey })
  local function send(attempt)
    if choices[id] ~= job or not UI.SpellPhaseMatches(phase) then return end
    if attempt > 3 then notice("tactic_delivery_pending", source.sender); return end
    UI.SendSpellPacket(packet, source.sender)
    C_Timer.After(1.5, function() send(attempt + 1) end)
  end
  send(1)
  return true
end

local function stand_target(key, casterKey, callback)
  local saved, unconscious = UI.GetActorConditions(key)
  local _, casterUnconscious = UI.GetActorConditions(casterKey)
  if key == casterKey or not saved or not saved.proneUntil or unconscious or casterUnconscious then callback(false); return end
  change(key, "stand", casterKey, function(ok)
    if ok and UI.NotifyStandResult then UI.NotifyStandResult(casterKey, key) end
    callback(ok)
  end)
end

function UI.CastStandBuiltin(mobId)
  local combat = sync()
  local book = mobId and I.getState().mj_mobs[tonumber(mobId)] or S.get_list(I.getState())
  if not combat.active or not book or mobId and not owner() then I.l_print("spell_combat_required"); return false end
  if not mobId and UI.CanSpendDoubleAction and not UI.CanSpendDoubleAction(nil, true) then return false end
  local spell = S.normalize({ id = S.STAND_SPELL_ID })
  if not UI.CheckSpellControl(book, spell) then return false end
  UI.SyncTactics()
  local actorKey, candidates = UI.ActorKey(book), {}
  for key in pairs(mirrors) do
    local saved, unconscious = UI.GetActorConditions(key)
    if key ~= actorKey and actor_name(key) and saved and saved.proneUntil and not unconscious then
      local mobKey = key:match("^mob:(%d+)$")
      local target = { key = key, kind = mobKey and "mob" or "player", id = mobKey or key, name = actor_name(key) }
      local ok, reason, source, unit = UI.CheckSpellRange(spell, target, mobId and book or nil, true)
      if ok or reason == "unknown" and source and unit then candidates[#candidates + 1] = target end
    end
  end
  if #candidates == 0 then I.l_print("tactic_stand_empty"); return false end
  local phase = { combatId = combatId, round = combat.round, side = combat.side }
  return choose(L("tactic_stand"), candidates, function(item)
    if not item or not UI.SpellPhaseMatches(phase) then return end
    local function stand(ok)
      if not ok or not UI.SpellPhaseMatches(phase) or not UI.CheckSpellControl(book, spell) then return end
      local actionTarget = UI.DoubleActionTarget and UI.DoubleActionTarget(nil, { item })
      if not mobId and UI.CanSpendDoubleAction and not UI.CanSpendDoubleAction(actionTarget) then return end
      local function spend_action()
        if UI.MarkDoubleActionSpent then UI.MarkDoubleActionSpent(actionTarget) end
        UI.MarkCurrentPlayerTurnPlayed()
      end
      if owner() then
        stand_target(item.key, actorKey, function(applied)
          if applied and not mobId then spend_action() end
        end)
      else
        local id, mj = next_id(), UI.GetSpellMJ()
        if not mj or not UI.IsAddonCompatible(mj) then I.l_print("addon_update_required"); return end
        local version = "2"
        local job = { combatId = combatId, round = combat.round, side = combat.side, name = mj, key = item.key, op = "stand_request", version = version,
          callback = function(applied)
            if applied then spend_action() end
          end }
        pending[id] = job
        local packet = S.encode_fields({ "TACTIC_STAND", version, id, combatId, combat.round, combat.side, item.key })
        local function send(attempt)
          if pending[id] ~= job or not UI.SpellPhaseMatches(job) then return end
          if attempt > 3 then notice("tactic_delivery_pending", mj); return end
          UI.SendSpellPacket(packet, mj)
          C_Timer.After(1.2, function() send(attempt + 1) end)
        end
        send(1)
      end
    end
    local checked = UI.CheckSpellRanges(spell, { item }, mobId and book or nil, stand)
    if checked == true then stand(true) end
  end, phase)
end

function UI.SyncTactics()
  if syncing then return end
  syncing = true
  local combat = sync()
  if combat.active then
    local changed = UI.PublishActorConditions(S.get_list(I.getState()))
    if owner() then
      for _, mob in pairs(I.getState().mj_mobs or {}) do
        if UI.PublishActorConditions(mob) then changed = true end
      end
    end
    if changed then refresh() end
    -- Une lutte cesse dès que son détenteur devient inconscient ou disparaît.
    if owner() then
      for key, record in pairs(mirrors) do
        local g = record.grapple
        if g then
          local _, unconscious = UI.GetActorConditions(g.holder)
          local phase = C.phase(combat)
          if (unconscious or not actor_name(g.holder)) and releases[key] ~= phase then
            releases[key] = phase
            change(key, "release", g.holder, function(ok) if ok then releases[key] = nil end end)
          end
        end
      end
    end
    local phase = C.phase(combat)
    if sent.queryPhase ~= phase then
      sent.queryPhase = phase
      local mj = UI.GetSpellMJ()
      if owner() then relay(S.encode_fields({ "TACTIC_QUERY", "1", combatId }))
      elseif mj then UI.SendSpellPacket(S.encode_fields({ "TACTIC_QUERY", "1", combatId }), mj) end
    end
  end
  if chooser and chooser:IsShown() and not UI.SpellPhaseMatches(chooser.phase) then
    chooser.callback = nil; chooser:Hide()
  end
  syncing = false
  if UI.SyncProneTurnChoice then UI.SyncProneTurnChoice() end
end

function UI.HandleTacticsMessage(message, channel, sender)
  if message:sub(1, 7) ~= "TACTIC_" then return false end
  local combat = sync()
  if channel ~= "WHISPER" or #message > 255 or not combat.active or not UI.SpellGroupUnit(sender) then return true end
  local f = S.decode_fields(message)
  if f[2] ~= "1" and f[2] ~= "2" then return true end
  local kind = f[1]
  if kind == "TACTIC_QUERY" then
    if #f ~= 3 or f[3] ~= combatId then return true end
    if owner() then
      UI.PublishActorConditions(S.get_list(I.getState()), true)
      for _, mob in pairs(I.getState().mj_mobs or {}) do UI.PublishActorConditions(mob, true) end
      for _, record in pairs(mirrors) do if record.packet then UI.SendSpellPacket(record.packet, sender) end end
    elseif UI.IsSpellMJPeer(sender) then UI.PublishActorConditions(S.get_list(I.getState()), true) end
    return true
  elseif kind == "TACTIC_STATE" then
    local stamp, rev, untilPhase, req, progress, rank = tonumber(f[5]), D.amount(f[6]), f[8] == "" and nil or D.amount(f[8]), D.amount(f[11]), D.amount(f[12]), D.amount(f[13])
    local senderKey = UnitGUID(UI.SpellGroupUnit(sender))
    if #f ~= (f[2] == "2" and 14 or 13) or f[2] == "2" and f[14] ~= "" and not D.amount(f[14]) or f[3] ~= combatId or #f[4] > 80 or not stamp or stamp < 0 or stamp > 9007199254740991 or stamp ~= math.floor(stamp) or not rev or rev == 0 or not f[7]:match("^[01]$")
        or f[8] ~= "" and not untilPhase or not req or req < 1 or req > 3 or not progress or progress >= req
        or not rank or rank < 1 or rank > 3 or #f[9] > 80 or #f[10] > 80
        or (owner() and f[4] ~= senderKey or not owner() and not UI.IsSpellMJPeer(sender)) then return true end
    if f[4] == UnitGUID("player") then return true end
    local record = { combatId = combatId, epoch = stamp, revision = rev, unconscious = f[7] == "1", proneUntil = untilPhase and 0 or nil,
      standRound = f[2] == "2" and tonumber(f[14]) or nil,
      grapple = f[9] ~= "" and { holder = f[9], required = req, progress = progress } or nil, rank = rank, packet = message }
    if accept_state(f[4], record, message) then
      if owner() and record.unconscious then UI.SyncTactics() end
      refresh()
    end
    return true
  end
  local id = f[3]
  if not id or not id:match("^t%d+%-%d+$") or #id > 40 or f[4] ~= combatId then return true end
  if kind == "TACTIC_ACK" then
    local job = pending[id]
    local valid = job and job.version == f[2] and (f[2] == "1" and #f == 5 or f[2] == "2" and #f == 7 and f[6] == job.op and f[7] == job.key)
    if valid and f[5]:match("^[01]$") and UI.SpellSamePlayer(job.name, sender) then
      pending[id] = nil
      if UI.SpellPhaseMatches(job) then job.callback(f[5] == "1") end
    end
    return true
  end
  local phase = { combatId = f[4], round = tonumber(f[5]), side = f[6] }
  if not UI.SpellPhaseMatches(phase) then return true end
  if kind == "TACTIC_CHANGE" then
    if #f ~= 9 or not UI.IsSpellMJPeer(sender) or f[7] ~= UnitGUID("player")
        or not ({ stand = true, escape = true, release = true })[f[8]] or #f[9] > 80 then return true end
    local receiptKey = "change:" .. UnitGUID(UI.SpellGroupUnit(sender)) .. ":" .. id
    if not receipts[receiptKey] then
      local ok = apply_change(f[7], id, f[8], f[9])
      local ack = { "TACTIC_ACK", f[2], id, combatId, ok and "1" or "0" }
      if f[2] == "2" then ack[6], ack[7] = f[8], f[7] end
      receipts[receiptKey] = S.encode_fields(ack)
    end
    UI.SendSpellPacket(receipts[receiptKey], sender)
  elseif kind == "TACTIC_STAND" then
    if #f ~= 7 or not owner() or #f[7] > 80 then return true end
    local receiptKey = "stand:" .. UnitGUID(UI.SpellGroupUnit(sender)) .. ":" .. id
    if receipts[receiptKey] then
      if receipts[receiptKey] ~= true then UI.SendSpellPacket(receipts[receiptKey], sender) end
      return true
    end
    receipts[receiptKey] = true
    stand_target(f[7], UnitGUID(UI.SpellGroupUnit(sender)), function(ok)
      local ack = { "TACTIC_ACK", f[2], id, combatId, ok and "1" or "0" }
      if f[2] == "2" then ack[6], ack[7] = "stand_request", f[7] end
      receipts[receiptKey] = S.encode_fields(ack)
      UI.SendSpellPacket(receipts[receiptKey], sender)
    end)
  elseif kind == "TACTIC_CHOICE" then
    if #f ~= 8 or not UI.IsSpellMJPeer(sender) or #f[7] > 80 or #f[8] > 80 then return true end
    if prompts[id] then if type(prompts[id]) == "string" then UI.SendSpellPacket(prompts[id], sender) end; return true end
    local opened = choose(L("tactic_escape_choice"), victims(f[7], f[8]), function(item)
      prompts[id] = S.encode_fields({ "TACTIC_DECISION", "1", id, combatId, phase.round, phase.side, item and item.key or "" })
      for attempt = 0, 2 do C_Timer.After(attempt * 0.6, function() if UI.SpellPhaseMatches(phase) then UI.SendSpellPacket(prompts[id], sender) end end) end
    end, phase, L("tactic_keep_attack"))
    if opened then prompts[id] = true end
  elseif kind == "TACTIC_DECISION" then
    local job = choices[id]
    if #f ~= 7 or not owner() or not job or not UI.SpellSamePlayer(sender, job.sender) then return true end
    if f[7] == "" then choices[id] = nil; job.decide(nil)
    else
      for _, item in ipairs(job.candidates) do if item.key == f[7] then choices[id] = nil; job.decide(item); break end end
    end
  end
  return true
end

function UI.AddConditionRows(parent, target, targetName, addRow)
  local labels, flags = {}, Core.Statuses and Core.Statuses.flags(target, UI.GetCombatState()) or {}
  if UI.IsActorUnconscious(target) then flags.unconscious = 1 end
  if Core.Statuses then
    for _, id in ipairs(Core.Statuses.ORDER) do
      if flags[id] then
        local record = Core.Statuses.records(target)[id]
        local text = Core.Statuses.DEFS[id].name
        if id == "slowed" then text = text .. " " .. flags[id] .. "%" end
        if record and (record.remaining or 0) > 0 then text = text .. " · " .. record.remaining .. " tour(s)" end
        labels[#labels + 1] = { text = text, id = id, record = record }
      end
    end
  else
    local saved = C.state(target, UI.GetCombatState())
    if UI.IsActorUnconscious(target) then labels[#labels + 1] = { text = L("vitality_unconscious") } end
    if saved and saved.proneUntil then labels[#labels + 1] = { text = L("condition_prone") } end
    if saved and saved.grapple then labels[#labels + 1] = { text = L("condition_grapple") } end
  end
  for _, label in ipairs(labels) do
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Widgets.Panel(row, true)
    local text = UI.Widgets.Label(row, I.escape_chat_message(targetName .. " · " .. label.text), 11, true)
    text:SetPoint("TOPLEFT", 8, -6); text:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -6); text:SetHeight(34)
    local details = UI.StatusDescription and UI.StatusDescription(label.id) or ""
    if label.record then
      for _, extra in ipairs({ label.record.source or "", label.record.notes or "" }) do
        if extra ~= "" then details = details ~= "" and (details .. "\n" .. extra) or extra end
      end
    end
    if details ~= "" then UI.Widgets.Tooltip(row, I.escape_chat_message(details)) end
    row:SetHeight(48)
    addRow(row)
  end
end
