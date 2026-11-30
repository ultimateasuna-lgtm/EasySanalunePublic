local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, C = UI._internals, Core.Spells, Core.Conditions
local L = _G.EasySanaluneLocale.get
local serial, combatId = 0, nil
local pending, received = {}, {}
local modal

local function owner()
  return I.getState().mj_enabled and UI.SpellSamePlayer(UI.GetCombatState().startedBy, UnitName("player"))
end
local function sync()
  local combat = UI.GetCombatState()
  local id = combat.active and tostring(combat.combatId or "") or nil
  if id ~= combatId then combatId, pending, received = id, {}, {} end
  return combat
end
local function token()
  serial = serial + 1
  return "p" .. GetServerTime() .. "-" .. serial
end
local function name_for(key)
  if key == UnitGUID("player") then return UnitName("player") end
  local mj = UI.GetCombatState().startedBy
  local unit = mj and UI.SpellGroupUnit(mj)
  if unit and UnitGUID(unit) == key then return mj end
  for _, target in ipairs(UI.GetSpellTargetCandidates("all_allies", UnitName("player")) or {}) do
    if target.id == key then return target.name end
  end
  local mobId = type(key) == "string" and key:match("^mob:(%d+)$")
  local source = owner() and I.getState().mj_mobs or UI.GetSyncedMobState() and UI.GetSyncedMobState().mobs
  local mob = mobId and source and source[tonumber(mobId)]
  if mob then return mob.name end
  return "?"
end
local function send(packet, target, id)
  local key = target .. ":" .. id
  local job = { combatId = combatId }
  pending[key] = job
  local function attempt(number)
    sync()
    if combatId ~= job.combatId or pending[key] ~= job then return end
    if number > 3 then pending[key] = nil; I.l_print("tactic_delivery_pending", I.escape_chat_message(target)); return end
    UI.SendSpellPacket(packet, target)
    C_Timer.After(1.2, function() attempt(number + 1) end)
  end
  attempt(1)
end
local function display(event, source, target)
  local key = event == "stood" and "tactic_stood" or event == "rose" and "tactic_self_stood" or "tactic_stayed_prone"
  local text = L(key, name_for(source), name_for(target))
  UI.ReportCombatEvent(text, "spell_effect", name_for(target), false)
end
local function announce(event, source, target)
  local combat = sync()
  if not owner() or not combat.active then return end
  display(event, source, target)
  local id = token()
  local packet = S.encode_fields({ "PRONE_EVENT", "2", id, combatId, combat.round, event, source, target })
  for _, member in ipairs(UI.GetSpellTargetCandidates("all_allies", UnitName("player")) or {}) do
    if member.id ~= UnitGUID("player") and (event ~= "stood" or member.id == source or member.id == target) then
      send(packet, member.name, id)
    end
  end
end
function UI.NotifyStandResult(source, target) announce("stood", source, target) end

local function valid_choice(choice)
  local state, combat = I.getState(), sync()
  return choice and combat.active and combat.side == "ally" and UI.SpellPhaseMatches(choice)
    and S.get_list(state) == choice.book and UI.ActorKey(choice.book) == choice.key
    and not UI.IsActorUnconscious(choice.book) and Core.Statuses.flags(choice.book, combat).prone
end

function UI.SyncProneTurnChoice()
  local combat = sync()
  if modal and modal:IsShown() and not valid_choice(modal.choice) then modal.choice = nil; modal:Hide() end
  if not combat.active or combat.side ~= "ally" then return end
  local book = S.get_list(I.getState())
  local saved = C.state(book, combat)
  local phase = C.phase(combat)
  if not saved or saved.standChoicePhase == phase or saved.standRound == combat.round or UI.IsActorUnconscious(book)
      or not Core.Statuses.flags(book, combat).prone or saved.proneNextPhase and phase < saved.proneNextPhase then return end
  if modal and modal:IsShown() then return end
  if not modal then
    local W = UI.Widgets
    modal = I.create_themed_draggable_modal("EasySanaluneProneTurnChoice", 520, 210, 350, "prone_turn_choice", true)
    modal.title = W.Label(modal, L("tactic_self_stand_title"), 14, true)
    modal.title:SetPoint("TOPLEFT", 14, -12); modal.title:SetWidth(470)
    modal.text = W.Label(modal, L("tactic_self_stand_question"), 12)
    modal.text:SetPoint("TOPLEFT", 14, -46); modal.text:SetWidth(492); modal.text:SetWordWrap(true)
    local function decide(stand)
      local choice = modal.choice
      if not valid_choice(choice) then modal.choice = nil; modal:Hide(); return end
      local current = C.state(choice.book, UI.GetCombatState())
      current.standChoicePhase = C.phase(UI.GetCombatState())
      modal.choice = nil; modal:Hide()
      local id = token()
      if stand then
        if not C.stand(choice.book, id, UI.GetCombatState()) then return end
        current.standRound = choice.round
        UI.PublishActorConditions(choice.book)
        if UI.PublishActorStatuses then UI.PublishActorStatuses(choice.book) end
        if UI.MarkMovementRolled then UI.MarkMovementRolled() end
        UI.MarkCurrentPlayerTurnPlayed()
        if UI.RefreshMovementBudget then UI.RefreshMovementBudget() end
      end
      _G.EASY_SANALUNE_SAVED_STATE = I.getState()
      if UI.RefreshSpellModifiers then UI.RefreshSpellModifiers() end
      if owner() then announce(stand and "rose" or "stayed", choice.key, choice.key)
      else
        local mj = UI.GetSpellMJ()
        if mj then send(S.encode_fields({ "PRONE_DECISION", "2", id, combatId, choice.round, choice.side, stand and "1" or "0" }), mj, id) end
      end
    end
    modal.yes = W.NewButton(modal, L("tactic_self_stand_yes"), 236, function() decide(true) end)
    modal.yes:SetPoint("BOTTOMLEFT", 14, 14)
    modal.no = W.NewButton(modal, L("tactic_self_stand_no"), 236, function() decide(false) end)
    modal.no:SetPoint("BOTTOMRIGHT", -14, 14)
    W.CloseButton(modal, function() decide(false) end)
    UI.PRONE_TURN_PROMPT = modal
  end
  modal.choice = { combatId = combatId, round = combat.round, side = combat.side, book = book, key = UI.ActorKey(book) }
  modal.text:SetHeight(0)
  local height = math.max(64, math.ceil(modal.text:GetStringHeight()))
  modal.text:SetHeight(height); modal:SetHeight(height + 110)
  modal:Show()
end

function UI.HandleProneMessage(message, channel, sender)
  if message:sub(1, 6) ~= "PRONE_" then return false end
  local combat = sync()
  local unit = UI.SpellGroupUnit(sender)
  if channel ~= "WHISPER" or #message > 255 or not combat.active or not unit then return true end
  local guid = UnitGUID(unit)
  if not guid then return true end
  local f = S.decode_fields(message)
  if f[2] ~= "2" or not f[3] or #f[3] > 40 or not f[3]:match("^p%d+%-%d+$") or f[4] ~= combatId then return true end
  if f[1] == "PRONE_ACK" then
    if #f ~= 4 then return true end
    for key in pairs(pending) do
      local target, id = key:match("^(.*):(p%d+%-%d+)$")
      if id == f[3] and UI.SpellSamePlayer(target, sender) then pending[key] = nil end
    end
    return true
  end
  local key = f[1] .. ":" .. guid .. ":" .. f[3]
  local ack = S.encode_fields({ "PRONE_ACK", "2", f[3], combatId })
  if received[key] then UI.SendSpellPacket(ack, sender); return true end
  if f[1] == "PRONE_EVENT" then
    if #f ~= 8 or not UI.IsSpellMJPeer(sender) or not Core.Damage.amount(f[5]) or tonumber(f[5]) < 1 or tonumber(f[5]) > combat.round
        or not ({ stood = true, rose = true, stayed = true })[f[6]] or #f[7] > 80 or #f[8] > 80 then return true end
    received[key] = true
    display(f[6], f[7], f[8])
  elseif f[1] == "PRONE_DECISION" then
    local phase = { combatId = f[4], round = tonumber(f[5]), side = f[6] }
    if #f ~= 7 or not owner() or f[6] ~= "ally" or not UI.SpellPhaseMatches(phase) or not f[7]:match("^[01]$") then return true end
    local actor = UnitGUID(unit)
    local state, unconscious = UI.GetActorConditions(actor)
    if not state or unconscious or not state.proneUntil and not (f[7] == "1" and state.standRound == combat.round) then return true end
    received[key] = true
    announce(f[7] == "1" and "rose" or "stayed", actor, actor)
  else return true end
  UI.SendSpellPacket(ack, sender)
  return true
end
