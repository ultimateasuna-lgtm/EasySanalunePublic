local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, W, S, D, MJ = UI._internals, UI.Widgets, Core.Spells, Core.Damage, Core.MJ
local L = _G.EasySanaluneLocale.get

local function get_mob(id)
  return id and I.getState().mj_mobs[id]
end

local function make_modal(name, key, width, height, level)
  local modal = I.create_themed_draggable_modal(name, width, height, level, key, true)
  modal.heading = W.Label(modal, "", 14, true)
  modal.heading:SetPoint("TOPLEFT", 14, -12)
  modal.heading:SetPoint("TOPRIGHT", -42, -12)
  modal.heading:SetHeight(20)
  modal.heading:SetWordWrap(false)
  W.CloseButton(modal)

  return modal
end


local shareModal, exportModal

local function show_mob_export(text)
  if not exportModal then
    local modal = make_modal("EasySanaluneMobExport", "mj_mob_export", 502, 242, 285)
    modal.heading:SetText(L("mj_library_export"))
    local hint = W.Label(modal, L("mj_library_export_hint"), 11)
    hint:SetPoint("TOPLEFT", 14, -43)
    hint:SetPoint("TOPRIGHT", -14, -43)
    hint:SetHeight(32)
    hint:SetWordWrap(true)
    modal.box = W.MultiLineBox(modal, 474, 144, 0)
    modal.box:SetPoint("TOPLEFT", 14, -80)
    exportModal = modal
  end
  exportModal.box:SetText(text)
  I.apply_modal_position(exportModal, "mj_mob_export")
  exportModal:Show()
  exportModal.box.editBox:SetFocus()
  exportModal.box.editBox:HighlightText()
end

local function mob_share_payload(mobs)
  if #mobs == 0 then I.l_print("mj_library_group_empty"); return nil end
  local payload = MJ.encode_mob_share(mobs)
  if not payload then I.l_print("mj_library_too_large") end
  return payload
end

local function open_library_share(names, getMobs, initialScope, groupOnly)
  if not shareModal then
    local modal = make_modal("EasySanaluneMobShare", "mj_mob_share", 420, 272, 280)
    modal.heading:SetText(L("mj_library_title"))
    modal.scopes = {}
    local function select_scope(scope)
      modal.scope = scope
      for key, button in pairs(modal.scopes) do W.Button(button, key == scope) end
    end
    modal.SelectScope = select_scope
    for _, key in ipairs({ "mob", "subcategory", "category" }) do
      local scope = key
      local button = W.NewButton(modal, "", 392, function() select_scope(scope) end)
      button.text:SetWordWrap(false)
      modal.scopes[scope] = button
    end
    modal.recipientLabel = W.Label(modal, L("mj_library_recipient"), 11)
    modal.recipient = I.getStdUi():SimpleEditBox(modal, 392, 24, "")
    modal.recipient:SetPoint("TOPLEFT", modal.recipientLabel, "TOPLEFT", 0, -18)
    W.EditBox(modal.recipient)
    modal.recipient:SetMaxLetters(80)
    local hint = W.Label(modal, L("mj_library_recipient_hint"), 11)
    hint:SetPoint("TOPLEFT", modal.recipient, "BOTTOMLEFT", 0, -9)
    hint:SetPoint("TOPRIGHT", modal.recipient, "BOTTOMRIGHT", 0, -9)
    hint:SetHeight(36)
    hint:SetWordWrap(true)
    local function share(online)
      if not I.getState().mj_enabled then return end
      local mobs = modal.getMobs(modal.scope)
      local payload = mob_share_payload(mobs)
      if not payload then return end
      if online then
        if UI.SendMobLibrary(Core.Text.trim(modal.recipient:GetText()), payload, #mobs) then modal:Hide() end
      else
        modal:Hide()
        show_mob_export(payload)
      end
    end
    W.NewButton(modal, L("mj_library_send"), 132, function() share(true) end, true):SetPoint("BOTTOMRIGHT", -14, 14)
    W.NewButton(modal, L("mj_library_export"), 132, function() share(false) end):SetPoint("BOTTOMLEFT", 14, 14)
    shareModal = modal
  end
  shareModal.getMobs = getMobs
  local offset = 38
  for _, scope in ipairs({ "mob", "subcategory", "category" }) do
    local button = shareModal.scopes[scope]
    local shown = not groupOnly or scope == initialScope
    button:SetShown(shown)
    if shown then
      local count = #getMobs(scope)
      button:SetText(count > 0 and I.escape_chat_message(L("mj_library_scope_" .. scope, names[scope], count))
        or L("mj_library_no_" .. scope))
      button:SetEnabled(count > 0 and not groupOnly)
      button:ClearAllPoints()
      button:SetPoint("TOPLEFT", 14, -offset)
      offset = offset + 29
    end
  end
  shareModal.recipientLabel:ClearAllPoints()
  shareModal.recipientLabel:SetPoint("TOPLEFT", 14, -offset - 8)
  shareModal:SetHeight(offset + 147)
  shareModal.SelectScope(initialScope)
  shareModal.recipient:SetText("")
  I.apply_modal_position(shareModal, "mj_mob_share")
  shareModal:Show()
end

function UI.OpenMobLibraryShare(id)
  local mob = get_mob(id)
  if not mob then I.l_print("mj_no_mob_selected"); return end
  open_library_share({ mob = mob.name, category = mob.category, subcategory = mob.subcategory }, function(scope)
    local state = I.getState()
    if state.mj_mobs[id] ~= mob then return {} end
    return MJ.mob_share_selection(state.mj_mobs, id, scope)
  end, "mob")
end

function UI.OpenMobGroupShare(category, subcategory, export)
  local function getMobs()
    return MJ.mob_group_selection(I.getState().mj_mobs, category, subcategory)
  end
  if export then
    local payload = mob_share_payload(getMobs())
    if not payload then return false end
    show_mob_export(payload)
  else
    if #getMobs() == 0 then I.l_print("mj_library_group_empty"); return false end
    local scope = subcategory and "subcategory" or "category"
    open_library_share({ [scope] = subcategory or category }, getMobs, scope, true)
  end
  return true
end

function UI.PromptMobLibrary(sender, count, callback)
  local key = "EASYSANALUNE_MOB_SHARE"
  if not StaticPopupDialogs[key] then
    StaticPopupDialogs[key] = {
      text = L("mj_library_offer"), button1 = L("common_import"), button2 = L("common_cancel"),
      OnAccept = function(_, done) done(true) end, OnCancel = function(_, done) done(false) end,
    }
  end
  return W.ShowConfirmation(key, I.escape_chat_message(sender), count, callback)
end

local groupEditor

function UI.OpenMobGroupEditor(parent, confirm, currentName, remove, share)
  if not groupEditor then
    local modal = make_modal("EasySanaluneMobGroupEditor", "mj_mob_group_editor", 386, 134, 280)
    local input = I.getStdUi():SimpleEditBox(modal, 358, 24, "")
    input:SetPoint("TOPLEFT", 14, -43)
    if input.SetMaxBytes then input:SetMaxBytes(MJ.MAX_CATEGORY_BYTES) end
    W.EditBox(input)
    modal.input = input
    local function save()
      local name = MJ.mob_category(input:GetText())
      if not name then I.l_print("mj_mob_group_name_required"); return end
      if modal.confirm(name) then modal:Hide() end
    end
    input:SetScript("OnEnterPressed", save)
    modal.save = W.NewButton(modal, L("common_save"), 122, save, true)
    modal.save:SetPoint("BOTTOMRIGHT", -14, 14)
    modal.removeButton = W.NewButton(modal, L("common_delete"), 122, function()
      local key = "EASYSANALUNE_MOB_GROUP_DELETE"
      StaticPopupDialogs[key] = StaticPopupDialogs[key] or {
        text = "%s", button1 = L("common_delete"), button2 = L("common_cancel"),
        OnAccept = function(_, done) done() end,
      }
      local deleteGroup = modal.removeGroup
      W.ShowConfirmation(key, modal.deleteText, nil, function()
        if deleteGroup() and modal.removeGroup == deleteGroup then modal:Hide() end
      end)
    end)
    modal.removeButton:SetPoint("BOTTOMLEFT", 14, 14)
    modal.shareButton = W.NewButton(modal, L("mj_library_share"), 122, function()
      if modal.share(false) then modal:Hide() end
    end)
    modal.shareButton:SetPoint("TOPLEFT", 14, -79)
    modal.exportButton = W.NewButton(modal, L("mj_library_export"), 122, function()
      if modal.share(true) then modal:Hide() end
    end)
    modal.exportButton:SetPoint("TOPRIGHT", -14, -79)
    groupEditor = modal
  end
  groupEditor.confirm = confirm
  groupEditor.removeGroup = remove
  groupEditor.share = share
  groupEditor.removeButton:SetShown(remove ~= nil)
  groupEditor.shareButton:SetShown(share ~= nil)
  groupEditor.exportButton:SetShown(share ~= nil)
  groupEditor:SetHeight(share and 168 or 134)
  groupEditor.save:SetText(L(currentName and "mj_mob_group_rename" or "common_save"))
  if currentName then
    groupEditor.heading:SetText(I.escape_chat_message(L("mj_mob_group_edit", currentName)))
    groupEditor.deleteText = I.escape_chat_message(L(parent and "mj_mob_subcategory_delete_confirm"
      or "mj_mob_category_delete_confirm", currentName, parent))
  else
    groupEditor.heading:SetText(parent and I.escape_chat_message(L("mj_mob_new_subcategory_title", parent))
      or L("modal_new_section_title"))
  end
  groupEditor.input:SetText(currentName or "")
  I.apply_modal_position(groupEditor, "mj_mob_group_editor")
  groupEditor:Show()
  groupEditor.input:SetFocus()
  groupEditor.input:HighlightText()
end

local function mob_label(mob)
  local text = L("mj_mob_target_label", mob.name, mob.hit_points, mob.max_hit_points)
  if UI.IsActorUnconscious and UI.IsActorUnconscious(mob) then text = text .. " · " .. L("vitality_unconscious") end
  return text
end

function UI.MobAttackSummary(mob)
  if not mob then return "" end
  local function summary(key)
    local value = MJ.normalize_attack(mob.attacks and mob.attacks[key], key)
    return value.amount > 0 and L("mj_mob_attack_damage", value.amount) or L("mj_mob_attack_none")
  end
  return L("mj_mob_attack_summary", summary("ATK_PHY"), summary("ATK_MAG"))
end

local picker
local function choose(title, choices, onSelect, empty, onEmpty)
  if not picker then
    local modal = make_modal("EasySanaluneMobPicker", "mj_mob_picker", 448, 385, 270)
    modal.scroll, modal.content = W.ScrollArea(modal, -46, 54)
    modal.empty = W.Label(modal.content, "", 11)
    modal.empty:SetPoint("TOPLEFT", 10, -7)
    modal.empty:SetPoint("TOPRIGHT", -10, -7)
    modal.empty:SetHeight(32)
    modal.edit = W.NewButton(modal, L("mj_mob_spells"), 154, function()
      modal:Hide()
      if modal.onEmpty then modal.onEmpty() end
    end, true)
    modal.edit:SetPoint("BOTTOMLEFT", 14, 14)
    W.NewButton(modal, L("common_cancel"), 120, function() modal:Hide() end):SetPoint("BOTTOMRIGHT", -14, 14)
    modal.buttons = {}
    picker = modal
  end
  picker.heading:SetText(I.escape_chat_message(title))
  picker.empty:SetText(empty or L("mj_mob_target_empty"))
  picker.empty:SetShown(#choices == 0)
  picker.onEmpty = onEmpty
  picker.edit:SetShown(#choices == 0 and onEmpty ~= nil)
  for index, choice in ipairs(choices) do
    local button = picker.buttons[index]
    if not button then
      button = W.NewButton(picker.content, "", 380)
      button:SetPoint("TOPLEFT", 6, -(index - 1) * 32)
      button:SetPoint("RIGHT", picker.content, "RIGHT", -6, 0)
      picker.buttons[index] = button
    end
    button:SetText(I.escape_chat_message(choice.label))
    button:SetScript("OnClick", function()
      picker:Hide()
      onSelect(choice)
    end)
    button:Show()
  end
  for index = #choices + 1, #picker.buttons do picker.buttons[index]:Hide() end
  picker.content:SetHeight(math.max(40, #choices * 32))
  picker.scroll.scrollBar:SetValue(0)
  picker:Show()
end

function UI.OpenMobCategoryPicker(onSelect)
  local state = I.getState()
  local choices = { { label = L("mj_mob_uncategorized"), category = "", subcategory = "" } }
  local category, subcategory
  for _, entry in ipairs(MJ.mob_catalog(state.mj_mobs, state.mj_mob_categories, state.mj_mob_group_order)) do
    if entry.category ~= "" then
      if category ~= entry.category then
        category, subcategory = entry.category, ""
        choices[#choices + 1] = { label = category, category = category, subcategory = "" }
      end
      if subcategory ~= entry.subcategory then
        subcategory = entry.subcategory
        choices[#choices + 1] = { label = category .. " › " .. subcategory, category = category, subcategory = subcategory }
      end
    end
  end
  choose(L("mj_mob_choose_category"), choices, onSelect)
end

local function mob_choices()
  local list = {}
  for id, mob in pairs(I.getState().mj_mobs) do
    list[#list + 1] = { id = tostring(id), kind = "mob", name = mob.name, mob = mob, label = mob_label(mob) }
  end
  table.sort(list, function(a, b)
    if a.name == b.name then return tonumber(a.id) < tonumber(b.id) end
    return a.name < b.name
  end)
  return list
end

function UI.OpenActiveMobPicker(callback)
  choose(L("mj_choose_mob"), mob_choices(), function(choice)
    local id = tonumber(choice.id)
    if get_mob(id) == choice.mob then callback(id) end
  end, L("mj_mob_list_empty"))
end

local attackEditor
function UI.OpenMobDamageEditor(id)
  local mob = get_mob(id)
  if not mob then I.l_print("mj_no_mob_selected"); return end
  if not attackEditor then
    local modal = make_modal("EasySanaluneMobDamage", "mj_mob_damage", 526, 314, 270)
    modal.inputs = {}
    local hint = W.Label(modal, L("mj_mob_attack_hint"), 11)
    hint:SetPoint("TOPLEFT", 14, -43)
    hint:SetPoint("TOPRIGHT", -14, -43)
    hint:SetHeight(34)
    for index, key in ipairs({ "ATK_PHY", "ATK_MAG" }) do
      local y = -89 - (index - 1) * 84
      local fields = {}
      W.Label(modal, L(key == "ATK_PHY" and "spell_damage_physical" or "spell_damage_magic"), 12, true):SetPoint("TOPLEFT", 14, y)
      fields.amount = _G.StdUi:SimpleEditBox(modal, 78, 24, "")
      W.EditBox(fields.amount)
      fields.amount:SetMaxLetters(7)
      fields.amount:SetPoint("TOPLEFT", 14, y - 20)
      fields.tags = W.NewButton(modal, "", 248, function()
        local edited = modal.mob
        UI.OpenDamageTags(fields.selected, function(tags)
          if modal.mob ~= edited or not modal:IsShown() then return end
          fields.selected = tags
          fields.tags:SetText(UI.DamageTagButtonText(tags))
        end)
      end)
      fields.tags:SetPoint("TOPLEFT", 106, y - 20)
      fields.armor = _G.StdUi:Checkbox(modal, L("damage_pierce_armor"))
      fields.barrier = _G.StdUi:Checkbox(modal, L("damage_pierce_barrier"))
      W.Checkbox(fields.armor)
      W.Checkbox(fields.barrier)
      fields.armor:SetPoint("TOPLEFT", 14, y - 52)
      fields.barrier:SetPoint("TOPLEFT", 174, y - 52)
      modal.inputs[key] = fields
    end
    local save = W.NewButton(modal, L("common_save"), 120, function()
      if get_mob(modal.id) ~= modal.mob then modal:Hide(); return end
      local values = {}
      for key, fields in pairs(modal.inputs) do
        local raw = Core.Text.trim(fields.amount:GetText())
        local amount = raw == "" and 0 or D.amount(raw)
        if not amount then I.l_print("damage_invalid"); return end
        if amount > 0 and #fields.selected == 0 then I.l_print("damage_tags_required"); return end
        values[key] = MJ.normalize_attack({ amount = amount, tags = fields.selected,
          pierceArmor = fields.armor:GetChecked() and true or false,
          pierceBarrier = fields.barrier:GetChecked() and true or false }, key)
      end
      modal.mob.attacks = values
      _G.EASY_SANALUNE_SAVED_STATE = I.getState()
      modal:Hide()
      UI.RefreshMJPanel()
    end, true)
    save:SetPoint("BOTTOMRIGHT", -14, 14)
    W.NewButton(modal, L("common_cancel"), 120, function() modal:Hide() end):SetPoint("RIGHT", save, "LEFT", -8, 0)
    modal:HookScript("OnHide", function()
      for _, fields in pairs(modal.inputs) do fields.amount:ClearFocus() end
      UI.HideDamageTags()
    end)
    attackEditor = modal
  end
  attackEditor.heading:SetText(I.escape_chat_message(L("mj_mob_attacks") .. " · " .. mob.name))
  attackEditor.id, attackEditor.mob = id, mob
  for key, fields in pairs(attackEditor.inputs) do
    local config = MJ.normalize_attack(mob.attacks and mob.attacks[key], key)
    fields.amount:SetText(tostring(config.amount))
    fields.selected = config.tags
    fields.tags:SetText(UI.DamageTagButtonText(config.tags))
    fields.armor:SetChecked(config.pierceArmor)
    fields.barrier:SetChecked(config.pierceBarrier)
  end
  attackEditor:Show()
end

local function can_cast(spell)
  return spell.kind == "active" and spell.damageType ~= "custom"
end

local function spell_label(mob, spell)
  local label = spell.name .. " · " .. L("spell_damage_" .. spell.damageType)
  local kind, remaining = UI.GetSpellTimingStatus(mob, spell)
  if kind == "casting" then label = label .. " · " .. L("spell_cast_remaining", remaining)
  elseif kind == "cooldown" then label = label .. " · " .. L("spell_cooldown_remaining", remaining)
  elseif kind == "silenced" then label = label .. " · " .. L("control_silenced_button", remaining) end
  if kind == "status" then label = label .. " · " .. L("status_blocked_button") end
  if kind == "unconscious" then label = label .. " · " .. L("vitality_unconscious") end
  return label
end

local function cast_spell(id, mob, spell)
  if spell.id == S.STAND_SPELL_ID then UI.CastStandBuiltin(id); return end
  local function cast(target, rangeChecked)
    if get_mob(id) ~= mob or target and target.kind == "mob" and get_mob(tonumber(target.id)) ~= target.mob then
      I.l_print("spell_target_changed")
      return
    end
    if S.compendium_conversion(spell) then UI.CastMobSpell(id, spell, target, nil, rangeChecked); return end
    for _, current in ipairs(mob.spells) do
      if current == spell then UI.CastMobSpell(id, spell, target, nil, rangeChecked); return end
    end
    I.l_print("spell_target_changed")
  end
  if spell.targeting then
    UI.ChooseConfiguredSpellTargets(S.normalize(spell), UnitName("player"), mob, function(targets, center)
      cast({ targets = targets, center = center }, true)
    end)
    return
  end
  if not UI.MobSpellNeedsTarget(spell) then cast(); return end
  local choices = spell.damageType == "support" and mob_choices() or {}
  for _, target in ipairs(UI.GetSpellTargetCandidates("ally") or {}) do
    target.label = target.name
    choices[#choices + 1] = target
  end
  choose(L("mj_mob_choose_target", spell.name), choices, cast)
end

local book
function UI.OpenMobSpellBook(id)
  local mob = get_mob(id)
  if not mob then I.l_print("mj_no_mob_selected"); return end
  S.seed_mob_actions(mob.spells)
  if not book then
    local modal = make_modal("EasySanaluneMobSpellBook", "mj_mob_spell_book", 536, 407, 205)
    modal.scroll, modal.content = W.ScrollArea(modal, -43, 55)
    modal.empty = W.Label(modal.content, L("mj_mob_spell_list_empty"), 11)
    modal.empty:SetPoint("TOPLEFT", 8, -7)
    W.NewButton(modal, L("spell_new"), 146, function()
      if get_mob(modal.id) ~= modal.mob then modal:Hide(); return end
      UI.Spells.OpenEditor(nil, modal.id, function() modal:Refresh() end)
    end, true):SetPoint("BOTTOMLEFT", 14, 14)
    W.NewButton(modal, L("common_close"), 110, function() modal:Hide() end):SetPoint("BOTTOMRIGHT", -14, 14)
    modal.rows = {}
    function modal:Refresh()
      local current = get_mob(self.id)
      if current ~= self.mob then self:Hide(); return end
      self.heading:SetText(I.escape_chat_message(L("mj_mob_spells") .. " · " .. current.name))
      for index, spell in ipairs(current.spells) do
        local row = self.rows[index]
        if not row then
          row = CreateFrame("Frame", nil, self.content, "BackdropTemplate")
          W.Panel(row, true)
          row:SetPoint("TOPLEFT", 4, -(index - 1) * 40)
          row:SetPoint("RIGHT", self.content, "RIGHT", -4, 0)
          row:SetHeight(35)
          row.delete = W.NewButton(row, L("common_delete"), 86)
          row.delete:SetPoint("RIGHT", -5, 0)
          row.edit = W.NewButton(row, L("common_edit"), 75)
          row.edit:SetPoint("RIGHT", row.delete, "LEFT", -5, 0)
          row.copy = W.NewButton(row, L("spell_copy"), 68)
          row.copy:SetPoint("RIGHT", row.edit, "LEFT", -5, 0)
          row.label = W.Label(row, "", 11)
          row.label:SetPoint("LEFT", 9, 0)
          row.label:SetPoint("RIGHT", row.copy, "LEFT", -7, 0)
          row.label:SetHeight(19)
          row.label:SetWordWrap(false)
          self.rows[index] = row
        end
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", 9, 0)
        if S.is_builtin(spell) then row.label:SetPoint("RIGHT", row, "RIGHT", -9, 0)
        else row.label:SetPoint("RIGHT", row.copy, "LEFT", -7, 0) end
        row.label:SetText(I.escape_chat_message(spell_label(current, spell)))
        row.edit:SetScript("OnClick", function()
          if get_mob(self.id) ~= current or current.spells[index] ~= spell then return end
          UI.Spells.OpenEditor(spell, self.id, function() self:Refresh() end)
        end)
        row.copy:SetShown(spell.kind == "active" and not S.is_builtin(spell))
        row.edit:SetShown(not S.is_builtin(spell))
        row.delete:SetShown(not S.is_builtin(spell))
        row.copy:SetScript("OnClick", function()
          if get_mob(self.id) ~= current or current.spells[index] ~= spell then return end
          UI.Spells.Duplicate(spell, self.id, function() self:Refresh() end)
        end)
        row.delete:SetScript("OnClick", function()
          if get_mob(self.id) ~= current or current.spells[index] ~= spell then return end
          if S.is_builtin(spell) then return end
          table.remove(current.spells, index)
          _G.EASY_SANALUNE_SAVED_STATE = I.getState()
          self:Refresh()
        end)
        row:Show()
      end
      for index = #current.spells + 1, #self.rows do self.rows[index]:Hide() end
      self.empty:SetShown(#current.spells == 0)
      self.content:SetHeight(math.max(40, #current.spells * 40))
    end
    book = modal
    UI.MOB_SPELL_BOOK = modal
  end
  book.id, book.mob = id, mob
  book:Refresh()
  book.scroll.scrollBar:SetValue(0)
  book:Show()
end

function UI.OpenMobCastPicker(id)
  local mob = get_mob(id)
  if not mob then I.l_print("mj_no_mob_selected"); return end
  S.seed_mob_actions(mob.spells)
  local spells = { { label = L("spell_filter_compendium"), compendium = true } }
  for _, spell in ipairs(mob.spells) do
    if can_cast(spell) then
      spells[#spells + 1] = { label = spell_label(mob, spell), spell = spell }
    end
  end
  choose(L("mj_choose_mob_spell") .. " · " .. mob.name, spells, function(choice)
    if not choice.compendium then cast_spell(id, mob, choice.spell); return end
    local free = {}
    for _, spell in ipairs(S.compendium_list()) do
      free[#free + 1] = { label = spell_label(mob, spell), spell = spell }
    end
    choose(L("spell_filter_compendium") .. " · " .. mob.name, free, function(selected)
      UI.Spells.CastCompendium(selected.spell, function(spell) cast_spell(id, mob, spell) end)
    end)
  end)
end
