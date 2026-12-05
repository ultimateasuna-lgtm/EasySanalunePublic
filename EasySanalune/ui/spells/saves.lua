local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, W = UI._internals, UI.Widgets
local L = _G.EasySanaluneLocale.get

local function detail(offer)
  local lines = {}
  if offer.effect ~= "" then lines[#lines + 1] = offer.effect end
  local summary = UI.SpellActionText(offer.action)
  if summary ~= "" then lines[#lines + 1] = summary end
  if #offer.action.modifiers > 0 or offer.action.rdb then lines[#lines + 1] = UI.SpellDurationText(offer.action, offer.peaceful) end
  return I.escape_chat_message(table.concat(lines, "\n"))
end

function UI.ShowSpellSavePrompt()
  local current
  for _, record in pairs(UI.spellActionState.inbox) do
    if not record.cancelled and not record.result and not record.rolling and record.profileList == Core.Spells.get_list(I.getState()) and UI.SpellPhaseMatches(record)
        and (not current or record.time < current.time or record.time == current.time and record.sequence < current.sequence) then current = record end
  end
  local modal = UI.SPELL_SAVE_PROMPT
  if not current then if modal then modal:Hide() end; return end
  if modal and modal:IsShown() and modal.currentId == current.id then if modal.RefreshAvailability then modal:RefreshAvailability() end; return end
  if not modal then
    modal = I.create_themed_draggable_modal("EasySanaluneSpellSavePrompt", 460, 330, 280, "spell_save_prompt", true)
    modal.heading = W.Label(modal, "", 14, true)
    modal.heading:SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(modal)
    modal.info = W.Label(modal, "", 12, true)
    modal.info:SetPoint("TOPLEFT", 16, -42); modal.info:SetWidth(424); modal.info:SetHeight(54)
    modal.scroll, modal.content = W.ScrollArea(modal, -103, 94)
    modal.detail = W.Label(modal.content, "", 12)
    modal.detail:SetPoint("TOPLEFT", 6, -5); modal.detail:SetPoint("TOPRIGHT", modal.content, "TOPRIGHT", -6, -5); modal.detail:SetWordWrap(true)
    modal.hint = W.Label(modal, "", 11)
    modal.hint:SetPoint("BOTTOMLEFT", 16, 48); modal.hint:SetWidth(426); modal.hint:SetHeight(38)
    modal.roll = W.NewButton(modal, L("spell_resist"), 202, function()
      if UI.RollPlayerSpellSave(modal.currentId, modal.saveKind) then UI.ShowSpellSavePrompt() end
    end)
    modal.roll:SetPoint("BOTTOMLEFT", 16, 14)
    modal.pass = W.NewButton(modal, L("spell_allow"), 202, function() UI.AcceptPlayerSpellEffect(modal.currentId) end, true)
    modal.pass:SetPoint("BOTTOMRIGHT", -16, 14)

    UI.SPELL_SAVE_PROMPT = modal
  end
  modal.currentId = current.id
  modal.saveKind = current.stat == "ANY" and (current.sourceNature == "physical" and "PHY_DEF" or "MAG_DEF") or current.stat
  function modal:RefreshAvailability()
    local record = UI.spellActionState.inbox[self.currentId]
    if not record then return end
    self.pass:SetShown(not record.attackDefense or record.stat == "ANY")
    if record.stat == "ANY" then
      self.roll:SetText(L("spell_save_" .. self.saveKind))
      self.pass:SetText(L("spell_save_DODGE"))
      self.pass:SetScript("OnClick", function() UI.RollPlayerSpellSave(self.currentId, "DODGE") end)
      self.roll:SetEnabled(UI.CanActorDefend(record.profileList, self.saveKind))
      self.pass:SetEnabled(UI.CanActorDefend(record.profileList, "DODGE"))
    else
      self.roll:SetText(L("spell_save_" .. self.saveKind)); self.pass:SetText(L("spell_allow"))
      self.roll:SetEnabled(not UI.CanActorDefend or UI.CanActorDefend(record.profileList, record.stat)); self.pass:Enable()
      self.pass:SetScript("OnClick", function() UI.AcceptPlayerSpellEffect(self.currentId) end)
    end
    if UI.AutoFailSpellSave then UI.AutoFailSpellSave(self.currentId) end
  end
  modal:RefreshAvailability()
  if current.result then return end
  modal.heading:SetText(L(current.attackDefense and "spell_attack_defense_title" or "spell_save_prompt_title"))
  modal.info:SetText(I.escape_chat_message(L("spell_offer_from", current.sender, current.spellName)))
  modal.detail:SetText(detail(current))
  modal.content:SetHeight(math.max(44, modal.detail:GetStringHeight() + 14))
  modal.scroll.scrollBar:SetValue(0)
  local hint = current.fixed and "spell_offer_fixed" or current.attackDefense and "spell_offer_attack" or "spell_offer_opposed"
  modal.hint:SetText(L(hint, L("spell_save_" .. current.stat), current.threshold))
  I.apply_modal_position(modal, "spell_save_prompt"); modal:Show()
end

function UI.BuildSpellSaveRow(content, job, yOffset, delivery)
  local row = CreateFrame("Frame", nil, content, "BackdropTemplate")
  row:SetPoint("TOPLEFT", 2, yOffset); row:SetPoint("RIGHT", content, "RIGHT", -2, 0); row:SetHeight(90)
  W.Panel(row, true)
  row.info = W.Label(row, I.escape_chat_message(job.spellName .. " — " .. job.target.name), 11, true)
  row.info:SetPoint("TOPLEFT", 8, -6); row.info:SetPoint("RIGHT", row, "RIGHT", -8, 0); row.info:SetHeight(27)
  local pendingText = job.fixed and "spell_save_pending" or job.preliminary and "spell_attack_pending" or "spell_opposed_pending"
  local status = job.defense and L(pendingText,
    L("spell_save_" .. job.defense.stat), job.defense.threshold) or L("spell_delivery_pending")
  row.detail = W.Label(row, status, 11)
  row.detail:SetPoint("TOPLEFT", 8, -36); row.detail:SetPoint("RIGHT", row, "RIGHT", -8, 0)
  row:EnableMouse(true)
  W.Tooltip(row, detail(job))
  if delivery then
    row.detail:SetText(L("spell_delivery_pending"))
    row.action = W.NewButton(row, L("spell_save_resend"), 146, function() UI.RetrySpellDecision(job.id) end, true)
    row.action:SetPoint("BOTTOMLEFT", 8, 6)
    return row, 94
  end
  local actionText = "spell_save_resend"
  if job.target.kind == "mob" then
    actionText = job.preliminary and job.defense.stat ~= "ANY" and ("spell_save_" .. job.defense.stat) or "spell_resist"
  end
  row.action = W.NewButton(row, L(actionText), 114, function()
    if job.target.kind == "mob" then UI.RollMobSpellSave(job.id) else job.ack = nil; UI.RequestSpellSave(job) end
  end, true)
  row.action:SetPoint("BOTTOMLEFT", 8, 6)
  local prev = row.action
  if job.target.kind == "mob" and job.optional and job.defense then
    row.pass = W.NewButton(row, L("spell_allow"), 102, function() UI.AcceptMobSpellEffect(job.id) end)
    row.pass:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    prev = row.pass
  end
  row.cancel = W.NewButton(row, L("common_cancel"), 64, function() UI.CancelSpellSave(job.id) end)
  row.cancel:SetPoint("LEFT", prev, "RIGHT", 4, 0)
  row.spellSaveId = job.id
  return row, 94
end

-- La liste des buffs du joueur et celle des effets du mob partagent les mêmes lignes.
function UI.AddActiveSpellRows(parent, target, targetName, addRow)
  if UI.AddConditionRows then UI.AddConditionRows(parent, target, targetName, addRow) end
  local records = Core.CombatEffects.records(target)
  if not records then return end
  local keys = {}
  for key in pairs(records) do keys[#keys + 1] = key end
  table.sort(keys)
  for _, key in ipairs(keys) do
    local effect = records[key]
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    W.Panel(row, true)
    row:SetHeight(46)
    local remove = W.NewButton(row, L("spell_effect_remove"), 66, function()
      if Core.CombatEffects.remove(target, key, effect) then UI.RefreshSpellModifiers() end
    end)
    row.remove = remove
    remove:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    local title = W.Label(row, I.escape_chat_message(L("spell_active_on", targetName, effect.title)), 11, true)
    title:SetPoint("TOPLEFT", 8, -4); title:SetPoint("TOPRIGHT", row, "TOPRIGHT", -78, -4); title:SetHeight(16); title:SetWordWrap(false)
    local expires = effect.expires and L("spell_expires_round", effect.expires) or L("spell_duration_combat")
    if effect.peaceful then
      expires = effect.expires and L("spell_duration_seconds", math.max(0, effect.expires - GetServerTime())) or L("spell_duration_next_combat")
    end
    local summary = effect.barrier and L("spell_rdb_active", effect.barrier, effect.barrier_max)
      or UI.SpellActionText({ modifiers = effect.modifiers })
    if effect.silence then summary = L("control_silence_" .. (effect.silenceType or "magic") .. "_summary", effect.silence) end
    if effect.dot or effect.hot then
      local step = effect.peaceful and Core.SpellActions.PEACEFUL_TURN_SECONDS or 1
      local remaining = math.floor((effect.lastRound - effect.nextRound) / step) + 1
      summary = effect.dot and L("spell_dot_remaining", UI.DotTypeLabel(effect.dot.type), effect.dot.minAmount, effect.dot.maxAmount, remaining)
        or L("spell_hot_remaining", effect.hot.minAmount, effect.hot.maxAmount, remaining)
      if effect.dot and effect.dot.durabilityOnly then summary = summary .. " - " .. L("spell_dot_durability_only") end
      if effect.peaceful then
        expires = effect.lastRound == -1 and L("spell_duration_next_combat")
          or L("spell_duration_seconds", math.max(0, effect.lastRound - GetServerTime()))
      else expires = L("spell_expires_round", effect.lastRound) end
    end
    local line = W.Label(row, expires .. " · " .. summary, 10)
    line:SetPoint("TOPLEFT", 8, -24); line:SetPoint("TOPRIGHT", row, "TOPRIGHT", -78, -24); line:SetHeight(16); line:SetWordWrap(false)
    row:EnableMouse(true)
    W.Tooltip(row, I.escape_chat_message(effect.source .. " — " .. effect.title .. "\n" .. summary .. "\n" .. expires))
    addRow(row)
  end
end
