local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, W, S, R = UI._internals, UI.Widgets, Core.Spells, Core.Resources
local L = _G.EasySanaluneLocale.get
local manager, editor, picker
local bonusButtons = {}

local function book()
  return S.get_list(I.getState())
end

local function input(parent, width, maxLetters)
  local box = _G.StdUi:SimpleEditBox(parent, width, 24, "")
  box:SetMaxLetters(maxLetters)
  W.EditBox(box)
  return box
end

local function dialog(name, key, width, height, level)
  local frame = I.create_themed_draggable_modal(name, width, height, level, key, true)
  frame.title = W.Label(frame, "", 14, true)
  frame.title:SetPoint("TOPLEFT", 14, -12)
  W.CloseButton(frame)

  return frame
end

local function resource_row(content)
  local row = CreateFrame("Frame", nil, content, "BackdropTemplate")
  W.Panel(row, true)
  return row
end

local function position_resource_row(row, content, y)
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", 4, -y)
  row:SetPoint("RIGHT", content, "RIGHT", -4, 0)
end

local function show_choice(title, choices, callback)
  if not picker then
    picker = dialog("EasySanaluneResourceChoice", "resource_choice", 426, math.min(380, UIParent:GetHeight() - 28), 330)
    picker.title:SetPoint("TOPRIGHT", -38, -12)
    picker.title:SetWordWrap(false)
    picker.scroll, picker.content = W.ScrollArea(picker, -42, 12)
    picker.rows = {}
  end
  picker.title:SetText(title)
  for index, option in ipairs(choices) do
    local button = picker.rows[index]
    if not button then
      button = W.NewButton(picker.content, "")
      button:SetHeight(24)
      position_resource_row(button, picker.content, (index - 1) * 32)
      button.text:ClearAllPoints()
      button.text:SetPoint("TOPLEFT", 10, -2)
      button.text:SetPoint("BOTTOMRIGHT", -10, 2)
      button.text:SetJustifyH("LEFT")
      button.text:SetWordWrap(false)
      picker.rows[index] = button
    end
    button:SetText(I.escape_chat_message(option.label))
    button:SetScript("OnClick", function()
      picker:Hide()
      callback(option.key)
    end)
    button:Show()
  end
  for index = #choices + 1, #picker.rows do picker.rows[index]:Hide() end
  picker.content:SetHeight(math.max(30, #choices * 32))
  picker.scroll.scrollBar:SetValue(0)
  picker:Show()
  return picker
end

function UI.OpenSpellResourcePicker(owner, callback)
  local choices = { { key = "", label = L("spell_resource_none") } }
  for _, resource in ipairs(owner.resources or {}) do
    choices[#choices + 1] = { key = resource.id, label = resource.name }
  end
  return show_choice(L("spell_resource_gain"), choices, callback)
end

local sharedPicker
function UI.OpenSharedCooldownPicker(owner, excluded, selected, callback)
  if not sharedPicker then
    local modal = dialog("EasySanaluneSharedCooldownChoice", "shared_cooldown_choice", 560, math.min(480, UIParent:GetHeight() - 28), 330)
    sharedPicker = modal
    modal.title:SetPoint("TOPRIGHT", -38, -12)
    modal.search = input(modal, 320, 80); modal.search:SetPoint("TOPLEFT", 14, -42)
    modal.clear = W.NewButton(modal, L("spell_shared_cooldown_clear"), 192, function()
      modal.selected = {}; modal:Refresh()
    end)
    modal.clear:SetPoint("TOPRIGHT", -14, -42)
    modal.scroll, modal.content = W.ScrollArea(modal, -78, 55)
    modal.rows = {}
    function modal:Refresh()
      local count, y, query = 0, 0, string.lower(self.search:GetText())
      for _, spell in ipairs(self.owner) do
        if spell.kind == "active" and not S.is_builtin(spell) and spell.id ~= self.excluded
            and (query == "" or string.find(string.lower(spell.name), query, 1, true)) then
          count = count + 1
          local row = self.rows[count]
          if not row then
            row = _G.StdUi:Checkbox(self.content, ""); W.Checkbox(row)
            row.OnValueChanged = function(self, checked) modal.selected[self.spellId] = checked or nil end
            self.rows[count] = row
          end
          row.spellId = spell.id
          row:ClearAllPoints(); row:SetPoint("TOPLEFT", 6, -y); row:SetPoint("RIGHT", self.content, "RIGHT", -6, 0)
          row:SetText(I.escape_chat_message(spell.name)); row.text:SetWordWrap(true); row.text:SetHeight(0)
          local height = math.max(28, row.text:GetStringHeight() + 8)
          row:SetHeight(height); row.text:SetHeight(height - 8)
          row:SetChecked(self.selected[spell.id] == true, true); row:Show(); y = y + height + 4
        end
      end
      for index = count + 1, #self.rows do self.rows[index]:Hide() end
      self.content:SetHeight(math.max(32, y))
    end
    modal.search:HookScript("OnTextChanged", function() if modal.owner then modal.scroll.scrollBar:SetValue(0); modal:Refresh() end end)
    modal.save = W.NewButton(modal, L("common_save"), 120, function()
      local result = {}; for id, checked in pairs(modal.selected) do if checked then result[id] = true end end
      modal:Hide(); modal.callback(result)
    end, true)
    modal.save:SetPoint("BOTTOMRIGHT", -14, 14)
    W.NewButton(modal, L("common_cancel"), 120, function() modal:Hide() end):SetPoint("RIGHT", modal.save, "LEFT", -8, 0)
    modal:HookScript("OnHide", function() modal.search:ClearFocus() end)
  end
  sharedPicker.owner, sharedPicker.excluded, sharedPicker.callback, sharedPicker.selected = owner, excluded, callback, {}
  for id, checked in pairs(selected or {}) do if checked then sharedPicker.selected[id] = true end end
  sharedPicker.title:SetText(L("spell_shared_cooldown")); sharedPicker.search:SetText("")
  sharedPicker:Refresh(); sharedPicker.scroll.scrollBar:SetValue(0); sharedPicker:Show()
  return sharedPicker
end

local function options(keys, label)
  local entries = {}
  for _, key in ipairs(keys) do entries[#entries + 1] = { key = key, label = label(key) } end
  return entries
end

local function event_options()
  return options(R.EVENTS, function(event) return L("resource_event_" .. event) end)
end

local function perk_options()
  local entries = {
    { key = "rear_dodge", label = L("resource_perk_rear_dodge") },
    { key = "extra_attack", label = L("resource_perk_extra_attack") },
    { key = "hp_regen", label = L("resource_perk_hp_regen") },
  }
  for _, key in ipairs(R.PROTECTION_PERKS) do
    entries[#entries + 1] = { key = key, label = L("damage_" .. key) }
  end
  for _, stat in ipairs(UI.Buffs.GetSpellStatOptions()) do
    if stat.key ~= "dodge_back_percent" and stat.key ~= "hp_regen" and stat.key ~= "rdb" then
      entries[#entries + 1] = { key = stat.key, label = stat.label }
    end
  end
  return entries
end

function UI.ResourcePerkText(kind, value)
  local label = kind
  if kind == "dodge_back_percent" then label = L("spell_stat_dodge_back") end
  for _, option in ipairs(perk_options()) do if option.key == kind then label = option.label; break end end
  if kind == "extra_attack" then return label end
  return label .. (kind == "rear_dodge" and " " .. tostring(value) or string.format(" %+d", value))
end

local function duration_text(item)
  if item.duration == "turns" then
    local turns = item.turns or math.max(0, item.expires - ((R.combat and R.combat.round) or 0))
    return L("resource_spend_turns", turns)
  end
  return L("modifier_duration_" .. (item.duration or "combat"))
end

local function bonus_row(content)
  local row = resource_row(content)
  row.name = W.Label(row, "", 11, true)
  row.name:SetPoint("TOPLEFT", 10, -8)
  row.name:SetPoint("TOPRIGHT", -134, -8)
  row.detail = W.Label(row, "", 10)
  row.detail:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
  row.detail:SetPoint("TOPRIGHT", row.name, "BOTTOMRIGHT", 0, -3)
  return row
end

local function set_bonus_row_text(row, name, detail)
  row.name:SetHeight(0)
  row.name:SetText(name)
  row.name:SetHeight(math.max(16, row.name:GetStringHeight()))
  row.detail:SetHeight(0)
  row.detail:SetText(detail)
  row.detail:SetHeight(math.max(14, row.detail:GetStringHeight()))
  row:SetHeight(math.max(56, row.name:GetHeight() + row.detail:GetHeight() + 19))
end

local spendPicker
function UI.RefreshResourceSpending()
  local modal = spendPicker
  if not modal or not modal:IsShown() then return end
  if modal.owner ~= book() or R.find(modal.owner, modal.resource.id) ~= modal.resource then modal:Hide(); return end
  modal.title:SetText(I.escape_chat_message(modal.resource.name))
  local y = 0
  for index, spend in ipairs(modal.resource.spends or {}) do
    local row = modal.rows[index]
    if not row then
      row = bonus_row(modal.content)
      row.buy = W.NewButton(row, L("resource_spend_buy"), 112, function()
        if modal.owner ~= book() then return end
        local ok, reason = UI.PurchaseResourceBuff(modal.resource, row.spend)
        modal.error:SetText(ok and "" or L(reason))
      end, true)
      row.buy:SetHeight(24)
      row.buy:SetPoint("RIGHT", -10, 0)
      row.buy:HookScript("OnEnter", function(self)
        UI.Tooltip:SetOwner(self, "ANCHOR_RIGHT")
        UI.Tooltip:SetThemeText(row.buyHint, "ACCENT")
        UI.Tooltip:Show()
      end)
      row.buy:HookScript("OnLeave", function() UI.Tooltip:Hide() end)
      modal.rows[index] = row
    end
    row.spend = spend
    position_resource_row(row, modal.content, y)
    set_bonus_row_text(row, UI.ResourcePerkText(spend.kind, spend.value),
      L("resource_spend_detail", spend.cost, duration_text(spend)))
    local allowed, reason = R.can_spend(modal.owner, modal.resource, spend, UI.GetCombatState())
    row.buy:SetEnabled(allowed)
    row.buyHint = allowed and L("resource_spend_purchase_hint") or L(reason)
    row:Show()
    y = y + row:GetHeight() + 8
  end
  for index = #(modal.resource.spends or {}) + 1, #modal.rows do modal.rows[index]:Hide() end
  modal.content:SetHeight(math.max(32, y))
end

function UI.OpenResourceSpendPicker(resource)
  if R.find(book(), resource.id) ~= resource then return end
  if not spendPicker then
    local modal = dialog("EasySanaluneResourceSpending", "resource_spending", 614, math.min(460, UIParent:GetHeight() - 28), 315)
    spendPicker = modal; modal.title:SetPoint("TOPRIGHT", -38, -12)
    modal.title:SetWordWrap(false)
    local hint = W.Label(modal, L("resource_spend_purchase_hint"), 11)
    hint:SetPoint("TOPLEFT", 14, -40); hint:SetPoint("TOPRIGHT", -30, -40); hint:SetHeight(36)
    hint:SetJustifyV("TOP")
    modal.scroll, modal.content = W.ScrollArea(modal, -84, 48); modal.rows = {}
    modal.error = W.Label(modal, "", 11, true)
    modal.error:SetPoint("BOTTOMLEFT", 14, 12); modal.error:SetPoint("BOTTOMRIGHT", -30, 12); modal.error:SetHeight(24)
  end
  spendPicker.owner, spendPicker.resource = book(), resource
  spendPicker.error:SetText(""); spendPicker:Show(); UI.RefreshResourceSpending(); spendPicker.scroll.scrollBar:SetValue(0)
end

local function spell_options(owner)
  local entries = {}
  for _, spell in ipairs(owner) do
    if spell.kind == "active" and not S.is_builtin(spell) then entries[#entries + 1] = { key = spell.id, label = spell.name } end
  end
  return entries
end

local columns = {
  rules = {
    { key = "event", label = "resource_event", width = 268, choices = event_options },
    { key = "every", label = "resource_every", width = 114 },
    { key = "gain", label = "resource_gain", width = 114 },
  },
  tiers = {
    { key = "kind", label = "resource_perk", width = 268, choices = perk_options },
    { key = "low", label = "resource_low", width = 73 },
    { key = "high", label = "resource_high", width = 73 },
    { key = "value", label = "resource_value", width = 73 },
  },
  links = {
    { key = "spell", label = "resource_spell", width = 334, choices = spell_options },
    { key = "need", label = "resource_need", width = 81 },
    { key = "cost", label = "resource_cost", width = 81 },
  },
  spends = {
    { key = "kind", label = "resource_perk", width = 268, choices = perk_options },
    { key = "cost", label = "resource_cost", width = 114 },
    { key = "value", label = "resource_value", width = 114 },
  },
}

local rowHeights = { rules = 114, tiers = 114, links = 64, spends = 114 }
local conditionLeft = { left = 10, width = 124, gap = 12 }
local conditionRight = { left = 294, width = 124, gap = 12 }

local function place_field(parent, control, label, x, y)
  local caption = W.Label(parent, L(label), 10)
  caption:SetPoint("TOPLEFT", x, y + 16)
  control:SetPoint("TOPLEFT", x, y)
  return caption
end

local function choice_label(column, owner, value)
  -- Les anciens paliers d’esquive de dos restent modifiables avec leur valeur additive.
  if column.key == "kind" and value == "dodge_back_percent" then return L("spell_stat_dodge_back") end
  for _, option in ipairs(column.choices(owner)) do
    if option.key == value then return option.label end
  end
  return L("resource_choose")
end

local function build_editor_row(modal, tab, index)
  local row = resource_row(modal.content)
  local rowHeight = rowHeights[tab]
  position_resource_row(row, modal.content, (index - 1) * rowHeight)
  row:SetHeight(rowHeight - 8)
  row.widgets = {}
  local x = 10
  for _, column in ipairs(columns[tab]) do
    local control
    if column.choices then
      control = W.NewButton(row, "", column.width, function()
        local item, draft = row.item, modal.draft
        show_choice(L(column.label), column.choices(modal.owner), function(value)
          if modal.draft ~= draft or not modal:IsShown() or row.item ~= item then return end
          item[column.key] = value
          modal:Refresh()
        end)
      end)
      control:SetHeight(24)
    else
      control = input(row, column.width, 8)
      control:HookScript("OnTextChanged", function(self, userInput)
        if userInput and row.item then row.item[column.key] = self:GetText() end
      end)
    end
    local caption = place_field(row, control, column.label, x, -24)
    if column.key == "value" then row.valueLabel = caption end
    x = x + column.width + 8
    row.widgets[column.key] = control
  end
  if tab ~= "links" then
    row.condition = UI.BuildHPCondition(row, -73, function(key, value)
      if row.item then row.item.condition = row.item.condition or {}; row.item.condition[key] = value end
    end, false, conditionLeft)
  end
  if tab == "rules" then
    row.pointCondition = UI.BuildHPCondition(row, -73, function(key, value)
      if row.item then row.item[key] = value end
    end, true, conditionRight)
  end
  if tab == "spends" then
    row.duration = W.NewButton(row, "", 164, function()
      local following = { manual = "combat", combat = "turns", turns = "manual" }
      row.item.duration = following[row.item.duration or "combat"]
      if row.item.duration == "turns" and not row.item.turns then row.item.turns = 1 end
      modal:Refresh()
    end)
    row.duration:SetHeight(24)
    place_field(row, row.duration, "resource_spend_duration", 294, -73)
    row.turns = input(row, 84, 2)
    row.turnsLabel = place_field(row, row.turns, "resource_spend_turns_label", 470, -73)
    W.Tooltip(row.turns, L("modifier_turns_hint"))
    row.turns:HookScript("OnTextChanged", function(self, user) if user and row.item then row.item.turns = self:GetText() end end)
  end
  row.remove = W.NewButton(row, "×", 29, function()
    table.remove(modal.draft[tab], index)
    modal:Refresh()
  end)
  row.remove:SetHeight(24)
  row.remove:SetPoint("TOPRIGHT", -10, -24)
  W.Tooltip(row.remove, L("common_delete"))
  return row
end

function UI.OpenResourceEditor(current)
  local owner = book()
  if not current and #(owner.resources or {}) >= R.MAX_RESOURCES then return end
  if not editor then
    local modal = dialog("EasySanaluneResourceEditor", "resource_editor", 614, math.min(586, UIParent:GetHeight() - 28), 285)
    editor = modal
    modal.name = input(modal, 570, 80)
    place_field(modal, modal.name, "resource_name", 14, -56)
    modal.maximum = input(modal, 182, 7)
    place_field(modal, modal.maximum, "resource_maximum", 14, -107)
    modal.hpCondition = UI.BuildHPCondition(modal, -107, nil, false, { left = 208, width = 182, gap = 12 })
    modal.scroll, modal.content = W.ScrollArea(modal, -231, 82)
    modal.rows, modal.tabs = {}, {}
    modal.hint = W.Label(modal, "", 11)
    modal.hint:SetPoint("TOPLEFT", 14, -183)
    modal.hint:SetWidth(570)
    modal.hint:SetHeight(42)
    modal.hint:SetJustifyV("TOP")
    modal.error = W.Label(modal, "", 11, true)
    modal.error:SetPoint("BOTTOMLEFT", 14, 52)
    modal.error:SetPoint("BOTTOMRIGHT", -14, 52)
    modal.error:SetHeight(24)
    modal.add = W.NewButton(modal, "", 162, function()
      local list = modal.draft[modal.tab]
      if #list >= R.MAX_RULES then return end
      local maximum = tonumber(modal.maximum:GetText()) or modal.draft.maximum
      local defaults = {
        rules = { event = "attack_crit", every = 1, gain = 1 },
        tiers = { kind = "movement_speed", low = 1, high = maximum, value = 25 },
        links = { spell = "", need = maximum, cost = 0 },
        spends = modal.tab == "spends" and R.spend_draft(modal.draft) or nil,
      }
      list[#list + 1] = defaults[modal.tab]
      modal:Refresh()
      modal.scroll.scrollBar:SetValue(math.max(0, modal.content:GetHeight() - modal.scroll.scrollFrame:GetHeight()))
    end)
    modal.add:SetPoint("BOTTOMLEFT", 14, 14)
    local sections = { "rules", "tiers", "spends", "links" }
    local hints = { rules = "resource_rule_hint", tiers = "resource_tier_hint", links = "resource_link_hint", spends = "resource_spend_hint" }
    local labels = { rules = "resource_add_rule", tiers = "resource_add_tier", links = "resource_add_link", spends = "resource_add_spend" }
    for index, tab in ipairs(sections) do
      modal.rows[tab] = {}
      local button = W.NewButton(modal, L("resource_" .. tab), 135, function()
        modal.tab = tab
        modal:Refresh()
        modal.scroll.scrollBar:SetValue(0)
      end)
      button:SetPoint("TOPLEFT", 14 + (index - 1) * 145, -145)
      modal.tabs[tab] = button
    end
    function modal:Refresh()
      local tab, rows = self.tab, self.rows[self.tab]
      for _, item in ipairs(sections) do
        W.Button(self.tabs[item], tab == item)
        for _, row in ipairs(self.rows[item]) do row:Hide() end
      end
      self.hint:SetText(L(hints[tab]))
      local list = self.draft[tab]
      self.add:SetText(L(labels[tab]))
      self.add:SetEnabled(#list < R.MAX_RULES and (tab ~= "links" or #spell_options(self.owner) > 0))
      for index, item in ipairs(list) do
        local row = rows[index] or build_editor_row(self, tab, index)
        rows[index], row.item = row, item
        for _, column in ipairs(columns[tab]) do
          local control = row.widgets[column.key]
          local value = item[column.key]
          if column.choices then control:SetText(I.escape_chat_message(choice_label(column, self.owner, value)))
          else control:SetText(value ~= nil and tostring(value) or "") end
        end
        if row.condition then row.condition:Set(item.condition) end
        if row.pointCondition then row.pointCondition:Set(item) end
        if row.valueLabel then
          local hasValue = item.kind ~= "extra_attack"
          row.widgets.value:SetShown(hasValue)
          row.valueLabel:SetShown(hasValue)
        end
        if tab == "spends" then
          row.duration:SetText(L("modifier_duration_" .. (item.duration or "combat")))
          local hasTurns = item.duration == "turns"
          row.turns:SetShown(hasTurns); row.turnsLabel:SetShown(hasTurns); row.turns:SetText(tostring(item.turns or 1))
        end
        row:Show()
      end
      self.content:SetHeight(math.max(32, #list * rowHeights[tab]))
    end
    local save = W.NewButton(modal, L("common_save"), 122, function()
      if book() ~= modal.owner then modal.error:SetText(L("resource_profile_changed")); return end
      local draft, original = modal.draft, modal.original
      draft.name, draft.maximum = modal.name:GetText(), modal.maximum:GetText()
      draft.condition = modal.hpCondition:Get()
      if not draft.condition then modal.error:SetText(L("modifier_condition_invalid")); return end
      draft.points = original and original.points or 0
      for _, rule in ipairs(draft.rules) do
        local previous = modal.ruleSources[rule]
        local unchanged = previous and previous.event == rule.event and previous.every == tonumber(rule.every)
        rule.progress = unchanged and previous.progress or 0
      end
      local clean = R.normalize(draft)
      if not clean then modal.error:SetText(L("resource_invalid")); return end
      local list = modal.owner.resources or {}
      if original then
        local found = false
        for _, resource in ipairs(list) do if resource == original then found = true; break end end
        if not found then modal.error:SetText(L("resource_profile_changed")); return end
        for key, value in pairs(clean) do original[key] = value end
      elseif #list < R.MAX_RESOURCES then
        list[#list + 1] = clean
        modal.owner.resources = list
      else return end
      modal:Hide()
      UI.ResourceChanged(modal.owner)
    end, true)
    save:SetPoint("BOTTOMRIGHT", -14, 14)
    W.NewButton(modal, L("common_cancel"), 116, function() modal:Hide() end):SetPoint("RIGHT", save, "LEFT", -8, 0)
    modal:HookScript("OnHide", function()
      modal.name:ClearFocus()
      modal.maximum:ClearFocus(); modal.hpCondition:ClearFocus()
      for _, rows in pairs(modal.rows) do
        for _, row in ipairs(rows) do
          if row.condition then row.condition:ClearFocus() end
          if row.turns then row.turns:ClearFocus() end
          for _, widget in pairs(row.widgets) do if widget.ClearFocus then widget:ClearFocus() end end
        end
      end
      if picker then picker:Hide() end
    end)
  end
  editor.owner, editor.original, editor.tab = owner, current, "rules"
  editor.draft = current and R.normalize(current) or R.draft(owner)
  editor.ruleSources = {}
  if current then
    for index, rule in ipairs(editor.draft.rules) do editor.ruleSources[rule] = current.rules[index] end
  end
  editor.title:SetText(L(current and "resource_edit" or "resource_new"))
  editor.name:SetText(editor.draft.name)
  editor.maximum:SetText(tostring(editor.draft.maximum))
  editor.hpCondition:Set(editor.draft.condition)
  editor.error:SetText("")
  editor:Refresh()
  editor.scroll.scrollBar:SetValue(0)
  editor:Show()
end

local managerRowStride = 84

local function manager_row(view, index)
  local sideWidth, amountWidth, gap = 36, 62, 8
  local row = resource_row(view.content)
  position_resource_row(row, view.content, (index - 1) * managerRowStride)
  row:SetHeight(managerRowStride - 8)
  row.name = W.Label(row, "", 12, true)
  row.name:SetPoint("TOPLEFT", 10, -12)
  row.name:SetWordWrap(false)
  row.bar = CreateFrame("StatusBar", nil, row)
  row.bar:SetPoint("TOPLEFT", 10, -44)
  row.bar:SetHeight(20)
  row.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  UI.Theme:Color(row.bar, "SetStatusBarColor", "RESOURCE_BAR")
  row.value = W.Label(row.bar, "", 11, true)
  row.value:SetPoint("CENTER", row.bar)
  row.remove = W.NewButton(row, "×", sideWidth, function()
    local popup = W.ShowConfirmation("EASYSANALUNE_DELETE_RESOURCE", I.escape_chat_message(row.resource.name))
    if popup then popup.data = { owner = view.owner, resource = row.resource } end
  end)
  row.remove:SetHeight(24)
  row.remove:SetPoint("TOPRIGHT", -10, -8)
  W.Tooltip(row.remove, L("common_delete"))
  row.edit = W.NewButton(row, L("common_edit"), sideWidth + gap + amountWidth, function() UI.OpenResourceEditor(row.resource) end)
  row.edit:SetHeight(24)
  row.edit:SetPoint("RIGHT", row.remove, "LEFT", -gap, 0)
  row.purchase = W.NewButton(row, L("resource_spend_buy"), 112, function() UI.OpenResourceSpendPicker(row.resource) end)
  row.purchase:SetHeight(24)
  row.purchase:SetPoint("RIGHT", row.edit, "LEFT", -gap, 0)
  row.amount = input(row, amountWidth, 7)
  row.amount:SetJustifyH("CENTER")
  W.Tooltip(row.amount, L("resource_amount"))
  local function change(direction)
    if not row.resource or view.owner ~= book() then return end
    local value = tonumber(row.amount:GetText())
    if not value or value < 1 or value > R.MAX_POINTS or value ~= math.floor(value) then I.l_print("resource_amount_invalid"); return end
    R.change(row.resource, value * direction)
    UI.ResourceChanged(view.owner)
  end
  local plus = W.NewButton(row, "+", sideWidth, function() change(1) end)
  plus:SetHeight(24)
  plus:SetPoint("TOPRIGHT", row.remove, "BOTTOMRIGHT", 0, -10)
  row.amount:SetPoint("RIGHT", plus, "LEFT", -gap, 0)
  local minus = W.NewButton(row, "−", sideWidth, function() change(-1) end)
  minus:SetHeight(24)
  minus:SetPoint("RIGHT", row.amount, "LEFT", -gap, 0)
  row.bar:SetPoint("RIGHT", minus, "LEFT", -gap, 0)
  return row
end

function UI.RefreshResourceUI()
  UI.RefreshResourceSpending()
  local bonus = UI.GetResourceBonusAttack()
  for _, button in ipairs(bonusButtons) do
    button:SetShown(bonus ~= nil)
    button:SetEnabled(bonus ~= nil and not bonus.reserved)
    button:SetText(L(bonus and (bonus.reserved and "resource_extra_pending" or bonus.armed and "resource_extra_cancel") or "resource_extra_button"))
  end
  if not manager or not manager:IsShown() then return end
  local owner = book()
  manager.owner = owner
  local state = I.getState()
  manager.title:SetText(I.escape_chat_message(L("resource_profile", state.profiles[state.profile_index])))
  local resources = owner.resources or {}
  for index, resource in ipairs(resources) do
    local row = manager.rows[index] or manager_row(manager, index)
    manager.rows[index] = row
    if row.resource ~= resource then row.amount:SetText("1") end
    row.resource = resource
    row.name:SetText(I.escape_chat_message(resource.name))
    local hasSpends = #(resource.spends or {}) > 0
    row.purchase:SetShown(hasSpends)
    row.name:SetPoint("TOPRIGHT", hasSpends and row.purchase or row.edit, "TOPLEFT", -12, -4)
    row.value:SetText(L("resource_points", resource.points, resource.maximum))
    row.bar:SetMinMaxValues(0, resource.maximum)
    row.bar:SetValue(resource.points)
    row:Show()
  end
  for index = #resources + 1, #manager.rows do manager.rows[index]:Hide() end
  local buffs, y = R.active_buffs(owner), #resources * managerRowStride
  manager.empty:SetShown(#resources == 0 and #buffs == 0)
  manager.buffHeading:SetShown(#buffs > 0)
  if #buffs > 0 then
    manager.buffHeading:ClearAllPoints()
    manager.buffHeading:SetPoint("TOPLEFT", 4, -y - 4)
    y = y + 28
  end
  for index, entry in ipairs(buffs) do
    local row = manager.buffRows[index]
    if not row then
      row = bonus_row(manager.content)
      row.remove = W.NewButton(row, L("resource_buff_remove"), 112, function()
        if manager.owner == book() then UI.RemoveResourceBuff(row.key) end
      end)
      row.remove:SetHeight(24)
      row.remove:SetPoint("RIGHT", -10, 0)
      manager.buffRows[index] = row
    end
    row.key = entry.key
    position_resource_row(row, manager.content, y)
    set_bonus_row_text(row, I.escape_chat_message(entry.buff.title) .. " · " .. UI.ResourcePerkText(entry.buff.kind, entry.buff.value),
      duration_text(entry.buff))
    row:Show(); y = y + row:GetHeight() + 8
  end
  for index = #buffs + 1, #manager.buffRows do manager.buffRows[index]:Hide() end
  manager.content:SetHeight(math.max(48, y))
end

function UI.OpenResources()
  if not manager then
    local view = dialog("EasySanaluneResources", "resources", 614, math.min(494, UIParent:GetHeight() - 24), 245)
    manager = view
    view.rows, view.buffRows = {}, {}
    local add = W.NewButton(view, L("resource_new"), 146, function() UI.OpenResourceEditor() end, true)
    add:SetPoint("TOPRIGHT", -38, -6)
    add:SetFrameLevel(view:GetFrameLevel() + 12)
    view.title:SetPoint("TOPRIGHT", add, "TOPLEFT", -12, -6)
    view.title:SetWordWrap(false)
    view.scroll, view.content = W.ScrollArea(view, -42, 12)
    view.empty = W.Label(view.content, L("resource_empty"), 11)
    view.empty:SetPoint("TOPLEFT", 4, -8)
    view.buffHeading = W.Label(view.content, L("resource_buffs_active"), 12, true)
    StaticPopupDialogs.EASYSANALUNE_DELETE_RESOURCE = {
      text = L("resource_delete_confirm"), button1 = L("common_delete"), button2 = L("common_cancel"),
      timeout = 0, whileDead = true, hideOnEscape = false, preferredIndex = 3,
      OnAccept = function(self)
        local data = self.data
        if not data or data.owner ~= book() then return end
        if R.remove(data.owner, data.resource) then UI.ResourceChanged(data.owner) end
      end,
    }
  end
  local owner = book()
  if R.sync_buffs(owner, UI.GetCombatState()) then UI.ResourceChanged(owner) end
  manager:Show()
  UI.RefreshResourceUI()
  manager.scroll.scrollBar:SetValue(0)
end

function UI.BuildResourceButtons(parent)
  local entry = W.NewButton(parent, L("resource_title"), 103, UI.OpenResources)
  local extra = W.NewButton(parent, L("resource_extra_button"), 175, UI.ToggleResourceBonusAttack, true)
  bonusButtons[#bonusButtons + 1] = extra
  UI.RefreshResourceUI()
  return entry, extra
end
