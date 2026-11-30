-- Édition des dégâts, effets et défenses associés à une issue de sort.

local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, W, A, R = UI._internals, UI.Widgets, Core.SpellActions, Core.Resources
local L = _G.EasySanaluneLocale.get

local function edit(parent, label, x, y, maxLetters)
  local caption = W.Label(parent, label, 11)
  caption:SetPoint("TOPLEFT", x, -y)
  local box = _G.StdUi:SimpleEditBox(parent, 110, 24, "")
  box:SetPoint("TOPLEFT", x, -y - 16)
  W.EditBox(box)
  box:SetMaxLetters(maxLetters)
  return box, caption
end

local function section(parent)
  local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  W.Panel(frame, true)
  return frame
end

local function stack_panel(panel, parent, y)
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
  panel:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
  return y + panel:GetHeight()
end

local dotTypePicker
local function choose_dot_type(selected, callback)
  if not dotTypePicker then
    local name = "EasySanaluneDotType"
    local modal = I.create_themed_draggable_modal(name, 526, 57 + math.ceil(#Core.Damage.DOT_TYPES / 3) * 33, 320, "spell_dot_type", true)
    W.Label(modal, L("spell_dot_effect"), 14, true):SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(modal)
    modal.buttons = {}
    for index, kind in ipairs(Core.Damage.DOT_TYPES) do
      local button = W.NewButton(modal, UI.DotTypeLabel(kind), 160, function()
        modal:Hide()
        modal.callback(kind)
      end)
      button:SetPoint("TOPLEFT", 14 + (index - 1) % 3 * 169, -43 - math.floor((index - 1) / 3) * 33)
      modal.buttons[kind] = button
    end

    dotTypePicker = modal
  end
  dotTypePicker.callback = callback
  for kind, button in pairs(dotTypePicker.buttons) do W.Button(button, kind == selected) end
  dotTypePicker:Show()
end

function UI.OpenSpellActionEditor(outcome, value, callback, damageType, resourceBook, damageTags)
  local modal = UI.SPELL_ACTION_EDITOR
  if not modal then
    modal = I.create_themed_draggable_modal("EasySanaluneSpellActions", 560,
      math.min(690, UIParent:GetHeight() - 32), 280, "spell_action_editor", true)
    modal.title = W.Label(modal, "", 14, true)
    modal.title:SetPoint("TOPLEFT", 14, -12)
    modal.title:SetPoint("TOPRIGHT", -38, -12)
    modal.title:SetWordWrap(false)
    W.CloseButton(modal)
    modal.scroll, modal.content = W.ScrollArea(modal, -44, 78)
    local content = modal.content
    local hint = W.Label(content, L("spell_actions_hint"), 11)
    hint:SetPoint("TOPLEFT", 10, -4); hint:SetPoint("RIGHT", content, "RIGHT", -12, 0); hint:SetHeight(44)
    local general = section(content)
    W.Label(general, L("damage_title"), 12, true):SetPoint("TOPLEFT", 10, -8)
    W.Label(general, L("damage_target_amount"), 11):SetPoint("TOPLEFT", 10, -30)
    W.Label(general, L("damage_self_amount"), 11):SetPoint("TOPLEFT", 138, -30)
    modal.damage = UI.BuildDamageInputs(general, 10, 138, 264, 388, -46, true)
    modal.damage.target:SetWidth(110)
    modal.damage.self:SetWidth(110)
    local damageHint = W.Label(general, L("damage_text_hint"), 10)
    damageHint:SetPoint("TOPLEFT", 10, -80)
    damageHint:SetPoint("RIGHT", general, "RIGHT", -10, 0)
    damageHint:SetHeight(36)
    local components = UI.BuildDamageComponents(general, modal)
    local states = section(content)
    W.Label(states, L("status_manage"), 12, true):SetPoint("TOPLEFT", 10, -8)
    modal.dotEnabled = _G.StdUi:Checkbox(states, L("spell_dot_enabled"))
    modal.dotEnabled:SetPoint("TOPLEFT", 10, -28)
    W.Checkbox(modal.dotEnabled)
    modal.hotEnabled = _G.StdUi:Checkbox(states, L("spell_hot_enabled"))
    modal.hotEnabled:SetPoint("TOPLEFT", 263, -28)
    W.Checkbox(modal.hotEnabled)
    local silence = CreateFrame("Frame", nil, states)
    modal.silencePanel = silence
    modal.silenceEnabled = _G.StdUi:Checkbox(silence, L("control_silence"))
    modal.silenceEnabled:SetPoint("TOPLEFT", 10, -2)
    modal.silenceEnabled:SetWidth(240)
    W.Checkbox(modal.silenceEnabled)
    modal.silenceTypeButton = W.NewButton(silence, "", 302, function()
      local nextType = { magic = "physical", physical = "both", both = "magic" }
      modal:SelectSilenceType(nextType[modal.silenceType] or "magic")
    end)
    modal.silenceTypeButton:SetPoint("TOPLEFT", 10, -33)
    modal.silenceTurns = _G.StdUi:SimpleEditBox(silence, 70, 24, "1")
    modal.silenceTurns:SetPoint("TOPLEFT", 330, -33)
    modal.silenceTurns:SetMaxLetters(2)
    W.EditBox(modal.silenceTurns)
    modal.silenceTurnsLabel = W.Label(silence, L("control_silence_turns_short"), 11)
    modal.silenceTurnsLabel:SetPoint("TOPLEFT", 410, -38)
    modal.silenceStacks, modal.silenceStacksLabel = edit(silence, L("status_control_stacks"), 10, 67, 7)
    W.Tooltip(modal.silenceStacks, L("status_control_stacks_hint"))
    W.Tooltip(modal.silenceTypeButton, L("control_silence_hint"))
    W.Tooltip(modal.silenceTurns, L("control_silence_turns"))
    function modal:SelectSilenceType(kind)
      self.silenceType = kind
      self.silenceTypeButton:SetText(L("control_silence_" .. kind))
    end
    local protection = section(content)
    protection:SetHeight(115)
    modal.protectionPanel = protection
    W.Label(protection, L("damage_protection_title"), 12, true):SetPoint("TOPLEFT", 10, -8)
    modal.damage.durability = edit(protection, L("damage_durability_target"), 10, 30, 7)
    modal.damage.barrierDamage = edit(protection, L("damage_barrier_target"), 138, 30, 7)
    local protectionHint = W.Label(protection, L("damage_protection_hint"), 10)
    protectionHint:SetPoint("TOPLEFT", 10, -77)
    protectionHint:SetPoint("RIGHT", protection, "RIGHT", -10, 0)
    protectionHint:SetHeight(30)

    local resourcePanel = section(content)
    resourcePanel:SetHeight(58)
    W.Label(resourcePanel, L("spell_resource_gain"), 12, true):SetPoint("TOPLEFT", 10, -8)
    modal.resourceButton = W.NewButton(resourcePanel, "", 302, function()
      local owner, onSave = modal.resourceBook, modal.callback
      if not owner then return end
      modal.resourcePicker = UI.OpenSpellResourcePicker(owner, function(id)
        modal.resourcePicker = nil
        if modal:IsShown() and modal.resourceBook == owner and modal.callback == onSave then
          local amount = modal.resourceAmount:GetText()
          modal:SelectResource(id, amount ~= "" and amount or nil)
        end
      end)
    end)
    modal.resourceButton:SetHeight(24)
    modal.resourceButton:SetPoint("TOPLEFT", 10, -24)
    modal.resourceAmount, modal.resourceAmountLabel = edit(resourcePanel, L("spell_resource_amount"), 330, 8, 7)
    function modal:SelectResource(id, amount)
      local resource = self.resourceBook and R.find(self.resourceBook, id)
      self.resourceId = resource and resource.id
      self.resourceButton:SetText(resource and I.escape_chat_message(resource.name) or L("spell_resource_none"))
      self.resourceAmountLabel:SetShown(resource ~= nil)
      self.resourceAmount:SetShown(resource ~= nil)
      self.resourceAmount:SetText(resource and tostring(amount or 1) or "")
    end

    local dot = CreateFrame("Frame", nil, states)
    dot:SetHeight(147)
    W.Label(dot, L("spell_dot_effect"), 11):SetPoint("TOPLEFT", 10, -2)
    modal.dotTypeButton = W.NewButton(dot, "", 178, function()
      choose_dot_type(modal.dotType, function(kind)
        modal.dotType = kind
        modal.dotTypeButton:SetText(UI.DotTypeLabel(kind))
        modal:UpdateDotStateFields()
      end)
    end)
    modal.dotTypeButton:SetPoint("TOPLEFT", 10, -22)
    function modal:UpdateDotStateFields()
      local fixed = self.dotType == "saignement" or self.dotType == "hemorragie" or self.dotType == "feu"
      if fixed then self.dotAmount:SetText(self.dotType == "hemorragie" and "0-2" or "0-1") end
      if fixed then self.dotAmount:Disable() else self.dotAmount:Enable() end
      local blood = self.dotType == "saignement" or self.dotType == "hemorragie"
      self.dotDurabilityOnly:SetShown(not blood)
      if blood then self.dotDurabilityOnly:SetChecked(false, true) end
    end
    W.Label(dot, L("spell_dot_amount"), 11):SetPoint("TOPLEFT", 207, -2)
    W.Label(dot, L("spell_periodic_turns"), 11):SetPoint("TOPLEFT", 346, -2)
    modal.dotAmount = _G.StdUi:SimpleEditBox(dot, 100, 24, "")
    modal.dotAmount:SetPoint("TOPLEFT", 207, -23)
    modal.dotAmount:SetMaxLetters(15)
    W.EditBox(modal.dotAmount)
    modal.dotTurns = _G.StdUi:SimpleEditBox(dot, 100, 24, "")
    modal.dotTurns:SetPoint("TOPLEFT", 346, -23)
    modal.dotTurns:SetMaxLetters(2)
    W.EditBox(modal.dotTurns)
    modal.dotDurabilityOnly = _G.StdUi:Checkbox(dot, L("spell_dot_durability_only"))
    modal.dotDurabilityOnly:SetPoint("TOPLEFT", 10, -53)
    W.Checkbox(modal.dotDurabilityOnly)
    W.Tooltip(modal.dotDurabilityOnly, L("spell_dot_durability_hint"))
    modal.dotStacks = edit(dot, L("status_control_stacks"), 320, 53, 7)
    W.Tooltip(modal.dotStacks, L("status_control_stacks_hint"))
    local dotHint = W.Label(dot, L("spell_dot_hint"), 10)
    dotHint:SetPoint("TOPLEFT", 10, -102)
    dotHint:SetPoint("RIGHT", dot, "RIGHT", -10, 0)
    dotHint:SetHeight(38)
    local hot = CreateFrame("Frame", nil, states)
    hot:SetHeight(84)
    W.Label(hot, L("spell_hot_amount"), 11):SetPoint("TOPLEFT", 10, -2)
    W.Label(hot, L("spell_periodic_turns"), 11):SetPoint("TOPLEFT", 149, -2)
    modal.hotAmount = _G.StdUi:SimpleEditBox(hot, 100, 24, "")
    modal.hotAmount:SetPoint("TOPLEFT", 10, -23)
    modal.hotAmount:SetMaxLetters(15)
    W.EditBox(modal.hotAmount)
    modal.hotTurns = _G.StdUi:SimpleEditBox(hot, 100, 24, "")
    modal.hotTurns:SetPoint("TOPLEFT", 149, -23)
    modal.hotTurns:SetMaxLetters(2)
    W.EditBox(modal.hotTurns)
    local hotHint = W.Label(hot, L("spell_hot_hint"), 10)
    hotHint:SetPoint("TOPLEFT", 10, -53)
    hotHint:SetPoint("RIGHT", hot, "RIGHT", -10, 0)
    hotHint:SetHeight(26)
    local rdb = CreateFrame("Frame", nil, content)
    rdb:SetPoint("RIGHT", content, "RIGHT", 0, 0)
    rdb:SetHeight(69)
    W.Label(rdb, L("spell_rdb_amount"), 12, true):SetPoint("TOPLEFT", 10, -4)
    modal.rdbAmount = _G.StdUi:SimpleEditBox(rdb, 83, 24, "")
    modal.rdbAmount:SetPoint("TOPLEFT", 10, -29)
    modal.rdbAmount:SetMaxLetters(7)
    W.EditBox(modal.rdbAmount)
    W.Tooltip(modal.rdbAmount, L("spell_rdb_hint"))
    modal.rdbButtons = {}
    local function select_recipient(recipient)
      modal.rdbRecipient = recipient
      for key, button in pairs(modal.rdbButtons) do W.Button(button, key == recipient) end
    end
    for index, recipient in ipairs({ "self", "target" }) do
      local button = W.NewButton(rdb, L("spell_rdb_" .. recipient), 145, function() select_recipient(recipient) end)
      button:SetPoint("TOPLEFT", 105 + (index - 1) * 155, -28)
      modal.rdbButtons[recipient] = button
    end
    modal.selectRdbRecipient, modal.rdbPanel = select_recipient, rdb

    local content = CreateFrame("Frame", nil, modal.content)
    modal.actionBody = content
    content:SetPoint("TOPLEFT", modal.content, "TOPLEFT")
    content:SetPoint("RIGHT", modal.content, "RIGHT", 0, 0)
    local defense = section(content)
    modal.defensePanel = defense
    W.Label(defense, L("spell_save_heading"), 12, true):SetPoint("TOPLEFT", 10, -8)
    modal.defenseButtons = {}
    for index, kind in ipairs({ "none", "PHY_DEF", "MAG_DEF", "DODGE" }) do
      local button = W.NewButton(defense, L("spell_save_" .. kind), 121, function()
        modal.defenseType = kind
        for key, control in pairs(modal.defenseButtons) do W.Button(control, key == kind) end
        modal:UpdateExtras()
      end)
      button:SetPoint("TOPLEFT", 10 + (index - 1) * 127, -28)
      modal.defenseButtons[kind] = button
    end
    modal.threshold, modal.thresholdLabel = edit(defense, L("spell_save_threshold"), 10, 64, 7)
    local healing = section(content)
    healing:SetHeight(58)
    modal.heal = edit(healing, L("spell_heal_amount"), 10, 8, 8)
    local dispel = section(content)
    modal.dispelPanel = dispel
    W.Label(dispel, L("spell_dispel_heading"), 12, true):SetPoint("TOPLEFT", 10, -8)
    modal.dispelButtons = {}
    for index, kind in ipairs({ "none", "debuff", "buff", "all" }) do
      local button = W.NewButton(dispel, L("spell_dispel_" .. kind), 121, function()
        modal.dispelType = kind
        for key, control in pairs(modal.dispelButtons) do W.Button(control, key == kind) end
        modal:UpdateExtras()
      end)
      button:SetPoint("TOPLEFT", 10 + (index - 1) * 127, -28)
      modal.dispelButtons[kind] = button
    end
    modal.dispelDetails = CreateFrame("Frame", nil, dispel)
    modal.dispelDetails:SetPoint("TOPLEFT", 0, -62)
    modal.dispelDetails:SetPoint("RIGHT", dispel, "RIGHT", 0, 0)
    modal.dispelDetails:SetHeight(88)
    modal.dispelCount = edit(modal.dispelDetails, L("spell_dispel_count"), 10, 38, 8)
    local modifiers = section(content)
    W.Label(modifiers, L("spell_modifier_duration"), 12, true):SetPoint("TOPLEFT", 10, -8)
    modal.roundCount = _G.StdUi:SimpleEditBox(modifiers, 68, 24, "1")
    modal.roundCount:SetPoint("TOPLEFT", 434, -29); W.EditBox(modal.roundCount); modal.roundCount:SetMaxLetters(2)
    W.Tooltip(modal.roundCount, L("spell_turns_hint"))
    local function select_duration(rounds)
      modal.byRound = rounds
      W.Button(modal.durationCombat, not rounds); W.Button(modal.durationTurns, rounds)
      modal.roundCount:SetShown(rounds)
    end
    modal.durationCombat = W.NewButton(modifiers, L("spell_duration_combat"), 208, function() select_duration(false) end)
    modal.durationCombat:SetPoint("TOPLEFT", 10, -28)
    modal.durationTurns = W.NewButton(modifiers, L("spell_duration_turns"), 200, function() select_duration(true) end)
    modal.durationTurns:SetPoint("TOPLEFT", 224, -28)
    modal.selectDuration = select_duration
    W.Label(modifiers, L("spell_modifiers_heading"), 12, true):SetPoint("TOPLEFT", 10, -76)
    modal.stats = {}
    local options = UI.Buffs.GetSpellStatOptions()
    for index, option in ipairs(options) do
      local x = 10 + (index - 1) % 2 * 252
      local y = 100 + math.floor((index - 1) / 2) * 49
      modal.stats[option.key] = edit(modifiers, option.label, x, y, 6)
    end
    modifiers:SetHeight(100 + math.ceil(#options / 2) * 49)
    modal.statusControls = UI.BuildStatusActionControls and UI.BuildStatusActionControls(states, modal, modal.dispelDetails)
    function modal:UpdateExtras()
      local hasDefense = self.defenseType ~= nil and self.defenseType ~= "none"
      self.threshold:SetShown(hasDefense); self.thresholdLabel:SetShown(hasDefense)
      defense:SetHeight(hasDefense and 114 or 64)
      local hasDispel = self.dispelType ~= nil and self.dispelType ~= "none"
      self.dispelDetails:SetShown(hasDispel)
      dispel:SetHeight(hasDispel and 154 or 64)
      local bodyY = 0
      for _, panel in ipairs({ defense, healing, dispel, modifiers }) do
        bodyY = stack_panel(panel, self.actionBody, bodyY) + 8
      end
      self.baseContentHeight = bodyY
      self.actionBody:SetHeight(bodyY)
      local hasSilence = self.silenceEnabled:GetChecked() and true or false
      self.silenceTypeButton:SetShown(hasSilence)
      self.silenceTurns:SetShown(hasSilence); self.silenceTurnsLabel:SetShown(hasSilence)
      self.silenceStacks:SetShown(hasSilence); self.silenceStacksLabel:SetShown(hasSilence)
      silence:SetHeight(hasSilence and 114 or 28)
      self.hotEnabled:SetShown(self.allowHot)
      general:SetHeight(stack_panel(components, general, 126) + 8)
      local statesY = 54
      dot:SetShown(self.dotEnabled:GetChecked() and true or false)
      hot:SetShown(self.allowHot and self.hotEnabled:GetChecked() and true or false)
      if dot:IsShown() then statesY = stack_panel(dot, states, statesY) + 2 end
      if hot:IsShown() then statesY = stack_panel(hot, states, statesY) + 2 end
      statesY = stack_panel(silence, states, statesY) + 2
      if self.statusControls then statesY = stack_panel(self.statusControls, states, statesY) end
      states:SetHeight(statesY + 8)
      local y = 56
      local sections = {
        { frame = general, shown = true },
        { frame = protection, shown = true },
        { frame = resourcePanel, shown = self.resourceBook and #(self.resourceBook.resources or {}) > 0 },
        { frame = rdb, shown = self.allowRdb },
        { frame = self.actionBody, shown = true },
        { frame = states, shown = true },
      }
      for _, section in ipairs(sections) do
        local panel = section.frame
        if panel then panel:SetShown(section.shown and true or false) end
        if section.shown then
          y = stack_panel(panel, self.content, y) + 8
        end
      end
      self.content:SetHeight(y + 6)
    end
    modal.dotEnabled.OnValueChanged = function() modal:UpdateExtras() end
    modal.hotEnabled.OnValueChanged = modal.dotEnabled.OnValueChanged
    modal.silenceEnabled.OnValueChanged = modal.dotEnabled.OnValueChanged
    modal.errorLabel = W.Label(modal, "", 10, true)
    modal.errorLabel:SetPoint("BOTTOMLEFT", 14, 48); modal.errorLabel:SetWidth(526); modal.errorLabel:SetHeight(26)
    modal.save = W.NewButton(modal, L("common_save"), 140, function()
      local damage, validDamage = UI.ReadDamageInputs(modal.damage, true)
      if not validDamage then modal.errorLabel:SetText(L("damage_invalid")); return end
      local action = { modifiers = {}, turns = modal.byRound and modal.roundCount:GetText() or nil, damage = damage }
      if modal.silenceEnabled:GetChecked() then
        action.silence, action.silenceType = modal.silenceTurns:GetText(), modal.silenceType
        local points = Core.Text.trim(modal.silenceStacks:GetText())
        action.silenceStacks = points ~= "" and points ~= "0" and points or nil
      end
      if modal.dotEnabled:GetChecked() then
        local fixed = modal.dotType == "saignement" or modal.dotType == "hemorragie" or modal.dotType == "feu"
        local range
        if fixed then range = { minAmount = 0, maxAmount = modal.dotType == "hemorragie" and 2 or 1, turns = modal.dotTurns:GetText() }
        else range = Core.Damage.parse_periodic_range(modal.dotAmount:GetText(), modal.dotTurns:GetText()) end
        if range then range.type, range.durabilityOnly = modal.dotType, modal.dotDurabilityOnly:GetChecked() end
        action.dot = Core.Damage.normalize_dot(range)
        if not action.dot then modal.errorLabel:SetText(L("spell_dot_invalid")); return end
        local points = Core.Text.trim(modal.dotStacks:GetText())
        action.dotStacks = points ~= "" and points ~= "0" and points or nil
      end
      if modal.allowHot and modal.hotEnabled:GetChecked() then
        action.hot = Core.Damage.parse_periodic_range(modal.hotAmount:GetText(), modal.hotTurns:GetText())
        if not action.hot then modal.errorLabel:SetText(L("spell_hot_invalid")); return end
      end
      if modal.allowRdb then
        local raw = Core.Text.trim(modal.rdbAmount:GetText())
        local amount = raw == "" and 0 or Core.Damage.amount(raw)
        if not amount then modal.errorLabel:SetText(L("spell_actions_invalid")); return end
        if amount > 0 then action.rdb = { amount = amount, recipient = modal.rdbRecipient } end
      end
      local amount = Core.Text.trim(modal.resourceAmount:GetText())
      if modal.resourceId and amount ~= "" then
        action.resourceGain = R.normalize_gain({ id = modal.resourceId, amount = amount })
        if not action.resourceGain or not R.find(modal.resourceBook, modal.resourceId) then
          modal.errorLabel:SetText(L("spell_resource_invalid")); return
        end
      end
      local heal = modal.heal:GetText():match("^%s*(.-)%s*$")
      if heal ~= "" then action.heal = heal end
      if modal.defenseType ~= "none" then action.defense = { stat = modal.defenseType, threshold = modal.threshold:GetText() } end
      if modal.dispelType ~= "none" then action.dispel, action.dispelCount = modal.dispelType, modal.dispelCount:GetText() end
      for _, option in ipairs(UI.Buffs.GetSpellStatOptions()) do
        local raw = modal.stats[option.key]:GetText():match("^%s*(.-)%s*$")
        if raw ~= "" then action.modifiers[#action.modifiers + 1] = { stat = option.key, value = raw } end
      end
      if #(modal.statuses or {}) > 0 then action.statuses = modal.statuses end
      if #(modal.selfStatuses or {}) > 0 then action.selfStatuses = modal.selfStatuses end
      if action.dispel then action.dispelSchool = modal.dispelSchool end
      local normalized = A.normalize(action)
      if not normalized then modal.errorLabel:SetText(L("spell_actions_invalid")); return end
      modal:Hide(); modal.callback(normalized)
    end, true)
    modal.save:SetPoint("BOTTOMRIGHT", -14, 14)
    W.NewButton(modal, L("common_cancel"), 130, function() modal:Hide() end):SetPoint("RIGHT", modal.save, "LEFT", -8, 0)
    modal:HookScript("OnHide", function()
      modal.roundCount:ClearFocus(); modal.threshold:ClearFocus(); modal.heal:ClearFocus(); modal.dispelCount:ClearFocus()
      modal.damage.target:ClearFocus(); modal.damage.self:ClearFocus(); modal.rdbAmount:ClearFocus()
      modal.damage.durability:ClearFocus()
      modal.damage.barrierDamage:ClearFocus()
      modal.dotAmount:ClearFocus(); modal.dotTurns:ClearFocus()
      modal.hotAmount:ClearFocus(); modal.hotTurns:ClearFocus()
      modal.silenceTurns:ClearFocus()
      modal.silenceStacks:ClearFocus(); modal.dotStacks:ClearFocus()
      modal.resourceAmount:ClearFocus()
      if modal.resourcePicker then modal.resourcePicker:Hide(); modal.resourcePicker = nil end
      if dotTypePicker then dotTypePicker:Hide() end
      if UI.HideDamageTags then UI.HideDamageTags() end
      for _, row in ipairs(modal.damage.componentRows) do row.amount:ClearFocus() end
      for _, box in pairs(modal.stats) do box:ClearFocus() end
    end)

    UI.SPELL_ACTION_EDITOR = modal
  end
  local action = A.normalize(value) or A.normalize()
  modal.callback, modal.resourceBook = callback, resourceBook
  if modal.statusControls then modal.statusControls:Load(action, damageType) end
  local gain = action.resourceGain
  modal:SelectResource(gain and gain.id, gain and gain.amount)
  modal.allowRdb = A.allows_rdb(damageType, outcome)
  modal.allowHot = damageType == "support"
  modal.silenceEnabled:SetChecked(action.silence ~= nil)
  modal.silenceTurns:SetText(tostring(action.silence or 1))
  modal.silenceStacks:SetText(tostring(action.silenceStacks or 0))
  modal:SelectSilenceType(action.silenceType or "magic")
  modal.rdbAmount:SetText(action.rdb and tostring(action.rdb.amount) or "")
  modal.selectRdbRecipient(action.rdb and action.rdb.recipient or "target")
  modal.dotEnabled:SetChecked(action.dot ~= nil)
  modal.dotDurabilityOnly:SetChecked(action.dot and action.dot.durabilityOnly or false)
  modal.dotType = action.dot and action.dot.type
  modal.dotTypeButton:SetText(modal.dotType and UI.DotTypeLabel(modal.dotType) or L("spell_dot_choose_type"))
  modal.dotAmount:SetText(Core.Damage.format_periodic_range(action.dot))
  modal.dotTurns:SetText(action.dot and tostring(action.dot.turns) or "")
  modal.dotStacks:SetText(tostring(action.dotStacks or 0))
  modal:UpdateDotStateFields()
  local hot = modal.allowHot and action.hot
  modal.hotEnabled:SetChecked(hot and true or false)
  modal.hotAmount:SetText(Core.Damage.format_periodic_range(hot))
  modal.hotTurns:SetText(hot and tostring(hot.turns) or "")
  UI.WriteDamageInputs(modal.damage, action.damage)
  modal.damage:LoadComponents(action.damage, damageTags, damageType == "physical" and "physical" or "magic")
  modal.roundCount:SetText(tostring(action.turns or 1)); modal.selectDuration(action.turns ~= nil)
  modal.title:SetText(L("spell_actions_title", L("spell_outcome_" .. outcome)))
  modal.defenseType = action.defense and action.defense.stat or "none"
  for key, button in pairs(modal.defenseButtons) do W.Button(button, key == modal.defenseType) end
  modal.threshold:SetShown(action.defense ~= nil); modal.thresholdLabel:SetShown(action.defense ~= nil)
  modal.threshold:SetText(action.defense and tostring(action.defense.threshold) or "")
  modal.heal:SetText(action.heal and tostring(action.heal) or "")
  modal.dispelType = action.dispel or "none"
  for key, button in pairs(modal.dispelButtons) do W.Button(button, key == modal.dispelType) end
  modal.dispelCount:SetText(tostring(action.dispelCount or 1))
  for _, box in pairs(modal.stats) do box:SetText("") end
  for _, modifier in ipairs(action.modifiers) do modal.stats[modifier.stat]:SetText(tostring(modifier.value)) end
  modal:UpdateExtras()
  modal.errorLabel:SetText(""); modal.scroll.scrollBar:SetValue(0)
  I.apply_modal_position(modal, "spell_action_editor")
  modal:Show()
end
