local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, W, M, S = UI._internals, UI.Widgets, Core.Modifiers, Core.Spells
local L = _G.EasySanaluneLocale.get
local manager, editor, picker
local function modal(name, title, width, height, level)
  local frame = I.create_themed_draggable_modal(name, width, math.min(height, UIParent:GetHeight() - 28), level, name, true)
  frame.title = W.Label(frame, title, 14, true); frame.title:SetPoint("TOPLEFT", 14, -12)
  W.CloseButton(frame)
  return frame
end
local function input(parent, width, text, x, y, limit)
  local box = _G.StdUi:SimpleEditBox(parent, width, 24, text or "")
  box:SetPoint("TOPLEFT", x, y); box:SetMaxLetters(limit or 8); W.EditBox(box)
  return box
end
local function target_book(target)
  if target.kind == "mob" then return I.getState().mj_mobs[tonumber(target.id)] end
  if target.id == UnitGUID("player") then return S.get_list(I.getState()) end
end
local function display()
  local view = manager
  if not view or not view:IsShown() then return end
  local current, editable = view.snapshot, not view.readOnly and UI.CanManageGMModifiers()
  view.target:SetText(I.escape_chat_message(view.selected and view.selected.name or L("modifier_choose_target")))
  view.target:SetEnabled(not view.readOnly and not view.busy)
  view.add:SetEnabled(editable and not view.busy and current ~= nil)
  view.refresh:SetEnabled(not view.busy)
  view.summary:SetText(current and current.summary or "")
  local entries = current and current.saved.entries or {}
  local y = 0
  for index, entry in ipairs(entries) do
    local row = view.rows[index]
    if not row then
      row = CreateFrame("Frame", nil, view.content, "BackdropTemplate"); W.Panel(row, true)
      row:SetPoint("TOPLEFT", 3, -(index - 1) * 94); row:SetPoint("RIGHT", view.content, "RIGHT", -3, 0); row:SetHeight(88)
      row.name = W.Label(row, "", 12, true); row.name:SetPoint("TOPLEFT", 8, -6); row.name:SetPoint("TOPRIGHT", -174, -6); row.name:SetHeight(19); row.name:SetWordWrap(false)
      row.details = W.Label(row, "", 10); row.details:SetPoint("TOPLEFT", 8, -31); row.details:SetPoint("TOPRIGHT", -8, -31); row.details:SetHeight(48)
      row.edit = W.NewButton(row, L("common_edit"), 78, function() UI.OpenGMModifierEditor(row.entry) end); row.edit:SetPoint("TOPRIGHT", -88, -3)
      row.remove = W.NewButton(row, L("common_delete"), 78, function()
        local selected, snapshot, entry = view.selected, view.snapshot, row.entry
        if view.busy or not editable then return end
        view.busy = true; display()
        local sent = UI.RequestGMModifiers(selected, "remove", snapshot, entry, nil, function(result)
          if view.selected ~= selected then return end
          view.busy = false
          if result.saved then view.snapshot = result end
          view.message:SetText(L("modifier_result_" .. result.status)); display()
        end)
        if not sent then view.busy = false; view.message:SetText(L("modifier_result_timeout")); display() end
      end); row.remove:SetPoint("TOPRIGHT", -6, -3)
      view.rows[index] = row
    end
    row.entry = entry
    row.name:SetText(I.escape_chat_message(entry.name))
    local duration = entry.expires and L("modifier_remaining", math.max(0, entry.expires - UI.GetCombatState().round)) or L(entry.combatId and "spell_duration_combat" or "modifier_until_removed")
    row.details:SetText(I.escape_chat_message(duration .. " · " .. UI.ModifierSummary(entry.modifiers)))
    local detailHeight = math.max(18, row.details:GetStringHeight())
    row.details:SetHeight(detailHeight)
    row:SetHeight(math.max(88, 39 + detailHeight))
    row:ClearAllPoints(); row:SetPoint("TOPLEFT", 3, -y); row:SetPoint("RIGHT", view.content, "RIGHT", -3, 0)
    y = y + row:GetHeight() + 6
    row.edit:SetShown(editable); row.remove:SetShown(editable)
    row.edit:SetEnabled(not view.busy); row.remove:SetEnabled(not view.busy); row:Show()
  end
  for index = #entries + 1, #view.rows do view.rows[index]:Hide() end
  view.empty:SetShown(current ~= nil and #entries == 0)
  view.content:SetHeight(math.max(40, y))
end
local function select_target(target)
  local view = manager
  if view.busy then return end
  view.selected, view.snapshot, view.busy = target, nil, true
  view.message:SetText(L("modifier_loading")); display()
  local book = target_book(target)
  if view.readOnly and book then
    view.snapshot = { saved = M.normalize_manual(book.gmModifiers), summary = UI.EffectiveStatsText(book) }
    view.busy = false; view.message:SetText(""); display(); return
  end
  local sent = UI.RequestGMModifiers(target, "get", nil, nil, nil, function(result)
    if view.selected ~= target then return end
    view.busy = false
    if result.saved then view.snapshot = result end
    view.message:SetText(result.status == "ok" and "" or L("modifier_result_" .. result.status)); display()
  end)
  if not sent then view.busy = false; view.message:SetText(L("modifier_result_timeout")); display() end
end
local function choose_target()
  if not picker then
    picker = modal("EasySanaluneGMModifierTargets", L("modifier_choose_target"), 430, 500, 325)
    picker.scroll, picker.content = W.ScrollArea(picker, -44, 12); picker.rows = {}
  end
  local choices = UI.GetSpellTargetCandidates("all_allies", UnitName("player")) or {}
  for id, mob in pairs(I.getState().mj_mobs or {}) do choices[#choices + 1] = { kind = "mob", id = tostring(id), name = mob.name } end
  table.sort(choices, function(a, b) if a.kind ~= b.kind then return a.kind < b.kind end; return a.name < b.name end)
  for index, target in ipairs(choices) do
    local button = picker.rows[index] or W.NewButton(picker.content, "", 360)
    picker.rows[index] = button
    button:SetPoint("TOPLEFT", 6, -(index - 1) * 34); button:SetPoint("RIGHT", picker.content, "RIGHT", -6, 0)
    button:SetText(I.escape_chat_message((target.kind == "mob" and L("mj_player_prompt_mob") .. " " or "") .. target.name))
    button:SetScript("OnClick", function() picker:Hide(); select_target(target) end); button:Show()
  end
  for index = #choices + 1, #picker.rows do picker.rows[index]:Hide() end
  picker.content:SetHeight(math.max(32, #choices * 34)); picker.scroll.scrollBar:SetValue(0); picker:Show()
  UI.GM_MODIFIER_TARGETS = picker
end
function UI.OpenGMModifierEditor(entry)
  local view = manager
  if not view or not view.snapshot or view.busy or view.readOnly or not UI.CanManageGMModifiers() then return end
  if not editor then
    editor = modal("EasySanaluneGMModifierEditor", L("modifier_edit"), 580, 670, 305)
    editor.scroll, editor.content = W.ScrollArea(editor, -44, 84)
    local content = editor.content
    W.Label(content, L("modifier_name"), 11):SetPoint("TOPLEFT", 10, -6)
    editor.name = input(content, 360, "", 10, -26, 80)
    local hint = W.Label(content, L("modifier_values_hint"), 10); hint:SetPoint("TOPLEFT", 10, -61); hint:SetPoint("RIGHT", content, "RIGHT", -10, 0); hint:SetHeight(38)
    editor.durationButtons = {}
    for index, kind in ipairs({ "manual", "combat", "turns" }) do
      local button = W.NewButton(content, L("modifier_duration_" .. kind), 162, function()
        editor.duration = kind; editor:RefreshDuration()
      end)
      button:SetPoint("TOPLEFT", 10 + (index - 1) * 170, -105); editor.durationButtons[kind] = button
    end
    editor.turns = input(content, 60, "1", 10, -142, 2)
    editor.turnsLabel = W.Label(content, L("modifier_turns_hint"), 10); editor.turnsLabel:SetPoint("TOPLEFT", 82, -147); editor.turnsLabel:SetWidth(418)
    function editor:RefreshDuration()
      for kind, button in pairs(self.durationButtons) do W.Button(button, kind == self.duration) end
      self.turns:SetShown(self.duration == "turns"); self.turnsLabel:SetShown(self.duration == "turns")
    end
    editor.stats = {}
    for index, option in ipairs(UI.Buffs.GetSpellStatOptions()) do
      local y = -186 - (index - 1) * 31
      local label = W.Label(content, option.label, 11); label:SetPoint("TOPLEFT", 10, y - 5); label:SetWidth(392)
      editor.stats[option.key] = input(content, 82, "", 424, y, 6)
    end
    content:SetHeight(200 + #UI.Buffs.GetSpellStatOptions() * 31)
    editor.error = W.Label(editor, "", 10, true); editor.error:SetPoint("BOTTOMLEFT", 14, 50); editor.error:SetWidth(540); editor.error:SetHeight(28)
    editor.save = W.NewButton(editor, L("common_save"), 145, function()
      if view.selected ~= editor.target or view.busy then editor.error:SetText(L("modifier_result_stale")); return end
      local action = { modifiers = {} }
      for _, option in ipairs(UI.Buffs.GetSpellStatOptions()) do
        local raw = editor.stats[option.key]:GetText():match("^%s*(.-)%s*$")
        if raw ~= "" and raw ~= "0" then action.modifiers[#action.modifiers + 1] = { stat = option.key, value = raw } end
      end
      action = Core.SpellActions.normalize(action)
      local name = Core.Text.trim(editor.name:GetText())
      if not action or #action.modifiers == 0 or name == "" or #name > 80 or name:find("[%c|]") then editor.error:SetText(L("modifier_result_invalid")); return end
      local duration = editor.duration == "turns" and editor.turns:GetText() or editor.duration
      if editor.duration == "turns" and not M.integer(duration, 1, 99) then editor.error:SetText(L("modifier_result_invalid")); return end
      local record = { id = editor.original and editor.original.id, name = name, modifiers = action.modifiers }
      view.busy = true; editor.save:Disable(); display()
      local target = editor.target
      local sent = UI.RequestGMModifiers(target, "set", editor.snapshot, record, duration, function(result)
        view.busy = false; editor.save:Enable()
        if view.selected ~= target then return end
        if result.saved then view.snapshot = result end
        view.message:SetText(L("modifier_result_" .. result.status))
        if result.status == "ok" then editor:Hide()
        else editor.error:SetText(L("modifier_result_" .. result.status)); if result.saved then editor.snapshot = result end end
        display()
      end)
      if not sent then view.busy = false; editor.save:Enable(); editor.error:SetText(L("modifier_result_timeout")); display() end
    end, true); editor.save:SetPoint("BOTTOMRIGHT", -14, 14)
    W.NewButton(editor, L("common_cancel"), 135, function() editor:Hide() end):SetPoint("BOTTOMLEFT", 14, 14)
    editor:HookScript("OnHide", function() editor.name:ClearFocus(); editor.turns:ClearFocus(); for _, box in pairs(editor.stats) do box:ClearFocus() end end)
    UI.GM_MODIFIER_EDITOR = editor
  end
  editor.target, editor.original = view.selected, entry
  editor.snapshot = { token = view.snapshot.token, saved = M.normalize_manual(view.snapshot.saved), summary = view.snapshot.summary }
  editor.name:SetText(entry and entry.name or "")
  local values = {}; for _, mod in ipairs(entry and entry.modifiers or {}) do values[mod.stat] = mod.value end
  for key, box in pairs(editor.stats) do box:SetText(values[key] and tostring(values[key]) or "") end
  editor.duration = entry and (entry.expires and "turns" or entry.combatId and "combat") or "manual"
  editor.turns:SetText(tostring(entry and entry.expires and math.max(1, entry.expires - UI.GetCombatState().round) or 1))
  editor.error:SetText(""); editor.save:Enable(); editor:RefreshDuration(); editor.scroll.scrollBar:SetValue(0); editor:Show()
end
function UI.RefreshGMModifierUI()
  if manager and manager:IsShown() and manager.selected then
    local book = target_book(manager.selected)
    if book and manager.snapshot then
      manager.snapshot.saved = M.normalize_manual(book.gmModifiers)
      manager.snapshot.summary = UI.EffectiveStatsText(book)
    end
  end
  display()
end
function UI.OpenGMModifierManager(book, readOnly)
  if not readOnly and not UI.CanManageGMModifiers() then return end
  if not manager then
    manager = modal("EasySanaluneGMModifiers", L("modifier_manager"), 600, 620, 270)
    manager.rows = {}
    manager.target = W.NewButton(manager, "", 360, choose_target); manager.target:SetPoint("TOPLEFT", 14, -43)
    manager.refresh = W.NewButton(manager, L("modifier_refresh"), 160, function() if manager.selected and not manager.busy then select_target(manager.selected) end end)
    manager.refresh:SetPoint("TOPRIGHT", -14, -43)
    manager.summary = W.Label(manager, "", 10); manager.summary:SetPoint("TOPLEFT", 14, -79); manager.summary:SetPoint("TOPRIGHT", -14, -79); manager.summary:SetHeight(46)
    manager.scroll, manager.content = W.ScrollArea(manager, -133, 84)
    manager.empty = W.Label(manager.content, L("modifier_empty"), 11); manager.empty:SetPoint("TOPLEFT", 10, -8)
    manager.message = W.Label(manager, "", 10, true); manager.message:SetPoint("BOTTOMLEFT", 14, 50); manager.message:SetWidth(560); manager.message:SetHeight(28)
    manager.add = W.NewButton(manager, L("modifier_add"), 180, function() UI.OpenGMModifierEditor() end, true); manager.add:SetPoint("BOTTOMRIGHT", -14, 14)
    manager:HookScript("OnHide", function() if picker then picker:Hide() end; if editor then editor:Hide() end end)
    UI.GM_MODIFIER_MANAGER = manager
  end
  if manager.busy then manager:Show(); return end
  manager.readOnly = readOnly == true
  manager.add:SetShown(not manager.readOnly); manager:Show()
  local target = { kind = "player", id = UnitGUID("player"), name = UnitName("player") }
  if book then for id, mob in pairs(I.getState().mj_mobs or {}) do if book == mob then target = { kind = "mob", id = tostring(id), name = mob.name }; break end end end
  select_target(target); manager.scroll.scrollBar:SetValue(0)
end
