local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, D, C = UI._internals, Core.Spells, Core.Damage, Core.Control
local L = _G.EasySanaluneLocale.get
local serial, combatId = 0, nil
local remote, choices, hits, receipts, prompts = {}, {}, {}, {}, {}
local latest = {}
local resetSent, latestReset

local function owner()
  return I.getState().mj_enabled and UI.SpellSamePlayer(UI.GetCombatState().startedBy, UnitName("player"))
end

local function sync()
  local combat = UI.GetCombatState()
  local id = combat.active and tostring(combat.combatId or "") or nil
  if combatId ~= id then
    combatId, remote, choices, hits, receipts, prompts, latest = id, {}, {}, {}, {}, {}, {}, {}
    resetSent, latestReset = nil, {}
    local state = I.getState()
    for _, book in pairs(state.profile_spells or {}) do
      if not id or book.combatControl and book.combatControl.combatId ~= id then book.combatControl = nil end
    end
    for _, mob in pairs(state.mj_mobs or {}) do
      if not id or mob.combatControl and mob.combatControl.combatId ~= id then mob.combatControl = nil end
    end
  end
  return combat
end

local function next_id(prefix)
  serial = serial + 1
  return prefix .. GetServerTime() .. "-" .. serial
end

local function publish_reset()
  if resetSent or not combatId then return end
  local mj = UI.GetSpellMJ()
  if not mj then return end
  resetSent = next_id("r")
  local id, token = combatId, resetSent
  local packet = S.encode_fields({ "CONTROL_RESET", "1", id, token })
  for attempt = 0, 2 do
    C_Timer.After(attempt * 0.6, function()
      if combatId == id and resetSent == token then UI.SendSpellPacket(packet, mj) end
    end)
  end
end

local function limited_packet(fields, labels)
  local packet = S.encode_fields(fields)
  while #packet > 255 do
    local longest
    for _, index in ipairs(labels) do
      if #fields[index] > 0 and (not longest or #fields[index] > #fields[longest]) then longest = index end
    end
    if not longest then return end
    fields[longest] = Core.Text.utf8_prefix(fields[longest], #fields[longest] - 1)
    packet = S.encode_fields(fields)
  end
  return packet
end

local function notice(key, ...)
  local text = L(key, ...)
  I.l_print("mj_resolution_text", I.escape_chat_message(text))
  I.record_action_history({ kind = "spell_effect", resultText = I.escape_chat_message(text) })
end

function UI.ApplyControlStacks(target, offer, key, tags, nature, points)
  local combat = sync()
  local defenses = target.damageDefenses or target.damage_defenses
  local applied, count, threshold = C.contribute(target, defenses, key, tags,
    points or offer.action.controlStacks or C.stacks(offer.action.damage), offer, combat, nature)
  if not applied and count > 0 then
    if offer.combatReport then UI.AddCombatReport(offer.combatReport, L("control_stack_progress", offer.spellName, count, threshold))
    else notice("control_stack_progress", offer.spellName, count, threshold) end
  end
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  return applied
end

function UI.CheckSpellControl(book, spell, quiet)
  local combat = sync()
  if UI.IsActorUnconscious and UI.IsActorUnconscious(book) then
    if not quiet then I.l_print("vitality_cannot_cast", I.escape_chat_message(spell.name)) end
    return false, 0, "unconscious"
  end
  Core.CombatEffects.sync(combat, I.getState())
  if Core.Statuses then
    local allowed, reason = Core.Statuses.can_spell(book, spell, combat)
    if not allowed then
      if not quiet then I.l_print("status_cannot_act", I.escape_chat_message(spell.name)) end
      return false, 0, reason == "silenced" and "silenced" or "status"
    end
  end
  local remaining = C.silence_remaining(book, combat, spell)
  if Core.Statuses and Core.Statuses.flags(book, combat).grapple and (spell.id == "base-attack-physical" or spell.id == "mob-basic-physical" or spell.basicPhysical) then remaining = 0 end
  if remaining > 0 then
    if not quiet then I.l_print("control_cast_silenced", I.escape_chat_message(spell.name), remaining) end
    return false, remaining
  end
  return true
end

function UI.PublishIncantation(cast, active)
  local combat = sync()
  if not combat.active or cast.payload.mobCast then return end
  publish_reset()
  cast.controlToken = cast.controlToken or next_id("c")
  cast.controlRevision = (cast.controlRevision or 0) + 1
  local mj = UI.GetSpellMJ()
  if not mj then return end
  local tags = C.spell_tags(cast.spell)
  local packet = limited_packet({ "CONTROL_CAST", "1", combatId, cast.controlToken, cast.controlRevision,
    active and "1" or "0", D.encode_tags(tags), C.interrupt_cost(cast.book, false),
    Core.Text.utf8_prefix(cast.spell.name, 65), cast.readyPhase }, { 9 })
  if not packet then return end
  for attempt = 0, 2 do
    C_Timer.After(attempt * 0.6, function()
      if sync().active and combatId == cast.combatId then UI.SendSpellPacket(packet, mj) end
    end)
  end
end

local function target_cast(target)
  if target.kind == "mob" then
    local mob = I.getState().mj_mobs[tonumber(target.id)]
    return mob and UI.GetActiveIncantations(mob)[1]
  end
  local unit = UI.SpellGroupUnit(target.name)
  if not unit or UnitGUID(unit) ~= target.id then return end
  if UnitIsUnit(unit, "player") then
    return UI.GetActiveIncantations(S.get_list(I.getState()))[1]
  end
  local selected
  for _, cast in pairs(remote[target.id] or {}) do
    if not selected or cast.token < selected.token then selected = cast end
  end
  return selected
end

local function hit_cast(target, expected, amount, callback, immediate)
  local current = target_cast(target)
  if expected.remote then current = remote[target.id] and remote[target.id][expected.token]
  elseif current and current.book == expected.book then current = expected end
  if not current then callback(false); return end
  expected = current
  if not expected.remote then
    local valid, count, threshold, interrupted = UI.ApplyIncantationHit(expected, amount)
    if valid then notice(interrupted and "control_interrupted" or "control_interrupt_progress", target.name, count, threshold) end
    callback(valid)
    return
  end
  local id, combat = next_id("h"), sync()
  local job = { target = target, callback = callback, combatId = combatId, cast = expected }
  hits[id] = job
  local packet = S.encode_fields({ "CONTROL_HIT", "1", id, combatId, expected.token, amount, combat.round, combat.side })
  local function send(attempt)
    if hits[id] ~= job or combatId ~= job.combatId then return end
    if attempt > 3 then
      if immediate then hits[id] = nil; callback(nil)
      else I.l_print("control_delivery_failed") end
      return
    end
    UI.SendSpellPacket(packet, target.name)
    C_Timer.After(1, function() send(attempt + 1) end)
  end
  send(1)
end

local promptQueue, modal = {}, nil
local show_next
function UI.ShowInterruptConversion(data, callback)
  promptQueue[#promptQueue + 1] = { data = data, callback = callback }
  show_next()
end

show_next = function()
  if modal and modal:IsShown() then return end
  local item = table.remove(promptQueue, 1)
  if not item then return end
  if not UI.SpellPhaseMatches(item.data) then show_next(); return end
  if not modal then
    local W = UI.Widgets
    modal = I.create_themed_draggable_modal("EasySanaluneInterruptChoice", 510, 205, 350, "interrupt_choice", true)
    W.Label(modal, L("control_interrupt_title"), 14, true):SetPoint("TOPLEFT", 14, -12)
    modal.text = W.Label(modal, "", 12)
    modal.text:SetPoint("TOPLEFT", 14, -46)
    modal.text:SetPoint("RIGHT", modal, "RIGHT", -14, 0)
    modal.text:SetHeight(100)
    local function choose(value)
      local current = modal.item
      modal.item = nil
      modal:Hide()
      if current and UI.SpellPhaseMatches(current.data) then current.callback(value) end
      show_next()
    end
    W.CloseButton(modal, function() choose(false) end)
    W.NewButton(modal, L("control_keep_damage"), 204, function() choose(false) end):SetPoint("BOTTOMLEFT", 14, 14)
    W.NewButton(modal, L("control_convert"), 252, function() choose(true) end, true):SetPoint("BOTTOMRIGHT", -14, 14)
    UI.INTERRUPT_PROMPT = modal
  end
  modal.item = item
  modal.text:SetText(I.escape_chat_message(L("control_interrupt_question", item.data.targetName, item.data.castName,
    item.data.threshold)))
  local height = math.max(100, modal.text:GetStringHeight() + 6)
  modal.text:SetHeight(height)
  modal:SetHeight(height + 105)
  modal:Show()
end

function UI.OfferInterruptConversion(target, source, amount, label, callback, immediate)
  local combat = sync()
  if not owner() or not D.amount(amount) then return false end
  local cast = target_cast(target)
  if not cast then return false end
  local threshold = cast.remote and cast.threshold or C.interrupt_cost(cast.book, target.kind == "mob")
  if amount < threshold then return false, threshold end
  if immediate then hit_cast(target, cast, threshold, callback, true); return true end
  local data = { combatId = combatId, round = combat.round, side = combat.side, targetName = target.name,
    castName = cast.remote and cast.name or cast.spell.name, amount = amount, threshold = threshold }
  local function decide(convert)
    if not UI.SpellPhaseMatches(data) then return end
    if convert then hit_cast(target, cast, threshold, callback) else callback(false) end
  end
  if source.mobCaster or UI.SpellSamePlayer(source.sender, UnitName("player")) then
    UI.ShowInterruptConversion(data, decide)
  else
    if not UI.IsAddonCompatible(source.sender) then I.l_print("addon_update_required"); return false end
    local id = next_id("i")
    local job = { sender = source.sender, decide = decide, data = data }
    choices[id] = job
    local packet = limited_packet({ "CONTROL_CHOICE", "1", id, combatId, combat.round, combat.side,
      Core.Text.utf8_prefix(target.name, 48), Core.Text.utf8_prefix(data.castName, 48), amount, threshold }, { 7, 8 })
    if not packet then choices[id] = nil; return false end
    local function send(attempt)
      if choices[id] ~= job or not UI.SpellPhaseMatches(data) then return end
      if attempt > 3 then I.l_print("control_choice_pending"); return end
      UI.SendSpellPacket(packet, source.sender)
      C_Timer.After(1.5, function() send(attempt + 1) end)
    end
    send(1)
  end
  return true
end

function UI.SyncControls(combat)
  sync()
  publish_reset()
  if modal and modal:IsShown() and not UI.SpellPhaseMatches(modal.item.data) then
    modal.item = nil; modal:Hide(); show_next()
  end
end

function UI.HandleControlMessage(message, channel, sender)
  if message:sub(1, 8) ~= "CONTROL_" then return false end
  local combat = sync()
  if channel ~= "WHISPER" or #message > 255 or not combat.active or not UI.SpellGroupUnit(sender) then return true end
  local f = S.decode_fields(message)
  local kind, id = f[1], f[3]
  if f[2] ~= "1" then return true end
  if kind == "CONTROL_RESET" then
    if #f ~= 4 or not owner() or f[3] ~= combatId or #f[4] > 40 then return true end
    local stamp, sequence = f[4]:match("^r(%d+)%-(%d+)$")
    stamp, sequence = tonumber(stamp), tonumber(sequence)
    if not stamp or not sequence then return true end
    local guid = UnitGUID(UI.SpellGroupUnit(sender))
    local previous = latestReset[guid]
    if previous and (previous.stamp > stamp or previous.stamp == stamp and previous.sequence >= sequence) then return true end
    latestReset[guid] = { stamp = stamp, sequence = sequence }
    remote[guid] = {}
    local prefix = guid .. ":"
    for key in pairs(latest) do if key:sub(1, #prefix) == prefix then latest[key] = nil end end
    return true
  end
  if kind == "CONTROL_CAST" then
    local revision, tags, threshold, ready = D.amount(f[5]), D.decode_tags(f[7]), D.amount(f[8]), D.amount(f[10])
    if #f ~= 10 or not owner() or f[3] ~= combatId or not f[4]:match("^c%d+%-%d+$") or #f[4] > 40
        or not revision or revision == 0 or not tags or #tags == 0 or not threshold or threshold < 1 or threshold > 3
        or not ready or #f[9] > 160 or not f[6]:match("^[01]$") then return true end
    local guid = UnitGUID(UI.SpellGroupUnit(sender))
    local key = guid .. ":" .. f[4]
    if revision <= (latest[key] or 0) then return true end
    latest[key] = revision
    remote[guid] = remote[guid] or {}
    remote[guid][f[4]] = f[6] == "1" and { remote = true, token = f[4], name = f[9], tags = tags, threshold = threshold, readyPhase = ready } or nil
    return true
  end
  if not id or #id > 40 or f[4] ~= combatId then return true end
  if kind == "CONTROL_CHOICE" then
    local amount, threshold = D.amount(f[9]), D.amount(f[10])
    local data = { combatId = f[4], round = tonumber(f[5]), side = f[6], targetName = f[7], castName = f[8], amount = amount, threshold = threshold }
    if #f ~= 10 or not id:match("^i%d+%-%d+$") or not UI.IsSpellMJPeer(sender) or not amount or amount == 0
        or not threshold or threshold < 1 or threshold > 3 or #f[7] > 160 or #f[8] > 160 or not UI.SpellPhaseMatches(data) then return true end
    local existing = prompts[id]
    if existing then
      if existing.packet then UI.SendSpellPacket(existing.packet, sender) end
      return true
    end
    local record = {}
    prompts[id] = record
    UI.ShowInterruptConversion(data, function(convert)
      record.packet = S.encode_fields({ "CONTROL_DECISION", "1", id, combatId, convert and "1" or "0" })
      for attempt = 0, 2 do
        C_Timer.After(attempt * 0.6, function() if UI.SpellPhaseMatches(data) then UI.SendSpellPacket(record.packet, sender) end end)
      end
    end)
  elseif kind == "CONTROL_DECISION" then
    local job = choices[id]
    if #f == 5 and owner() and job and UI.SpellSamePlayer(sender, job.sender) and f[5]:match("^[01]$") then
      choices[id] = nil; job.decide(f[5] == "1")
    end
  elseif kind == "CONTROL_HIT" then
    local amount = D.amount(f[6])
    local phase = { combatId = f[4], round = tonumber(f[7]), side = f[8] }
    if #f ~= 8 or not id:match("^h%d+%-%d+$") or not UI.IsSpellMJPeer(sender) or not amount or amount == 0
        or not f[5]:match("^c%d+%-%d+$") or not UI.SpellPhaseMatches(phase) then return true end
    if receipts[id] then UI.SendSpellPacket(receipts[id], sender); return true end
    local cast = UI.FindIncantationToken(f[5])
    local valid, count, threshold, interrupted = UI.ApplyIncantationHit(cast, amount)
    if valid then notice(interrupted and "control_interrupted" or "control_interrupt_progress", UnitName("player"), count, threshold) end
    receipts[id] = S.encode_fields({ "CONTROL_HIT_ACK", "1", id, combatId, valid and "1" or "0", count or 0, threshold or 1, interrupted and "1" or "0" })
    UI.SendSpellPacket(receipts[id], sender)
  elseif kind == "CONTROL_HIT_ACK" then
    local job, count, threshold = hits[id], D.amount(f[6]), D.amount(f[7])
    if #f == 8 and job and owner() and UI.SpellSamePlayer(sender, job.target.name) and f[5]:match("^[01]$")
        and count and threshold and threshold >= 1 and threshold <= 3 and count <= threshold and f[8]:match("^[01]$") then
      hits[id] = nil
      if f[5] == "1" then
        notice(f[8] == "1" and "control_interrupted" or "control_interrupt_progress", job.target.name, count, threshold)
        if f[8] == "1" and remote[job.target.id] then remote[job.target.id][job.cast.token] = nil end
      end
      job.callback(f[5] == "1")
    end
  end
  return true
end
