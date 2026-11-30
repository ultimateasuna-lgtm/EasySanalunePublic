local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, W, S = UI._internals, UI.Widgets, Core.Statuses
local L = _G.EasySanaluneLocale.get
function UI.StatusDescription(id)
  if S.DEFS[id] then return L("status_hint_" .. id) end
  return ""
end

local function input(parent, width, text, x, y)
  local box = _G.StdUi:SimpleEditBox(parent, width, 24, text or "")
  box:SetPoint("TOPLEFT", x, y); W.EditBox(box)
  return box
end
local selector
function UI.OpenStatusSelector(values, callback, nature, spellSelection)
  if not selector then
    local height = math.min(700, math.max(360, UIParent:GetHeight() - 32))
    selector = I.create_themed_draggable_modal("EasySanaluneStatusSelector", 570, height, 360, "status_selector", true)
    W.Label(selector, L("status_selector_title"), 14, true):SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(selector)
    local hint = W.Label(selector, L("status_selector_hint"), 10)
    hint:SetPoint("TOPLEFT", 14, -42); hint:SetPoint("RIGHT", selector, "RIGHT", -14, 0); hint:SetHeight(42)
    selector.scroll, selector.content = W.ScrollArea(selector, -90, 86)
    selector.rows = {}
    for index, id in ipairs(S.ORDER) do
      local def = S.DEFS[id]
      local row = CreateFrame("Frame", nil, selector.content, "BackdropTemplate")
      row:SetPoint("TOPLEFT", 2, -(index - 1) * 107); row:SetPoint("RIGHT", selector.content, "RIGHT", -4, 0); row:SetHeight(103)
      W.Panel(row, true)
      row.enabled = _G.StdUi:Checkbox(row, def.name); row.enabled:SetPoint("TOPLEFT", 8, -6); row.enabled:SetWidth(245); W.Checkbox(row.enabled)
      W.Tooltip(row.enabled, UI.StatusDescription(id))
      row.nature = W.NewButton(row, "", 150, function()
        if def.nature then return end
        row.school = row.school == "magic" and "physical" or "magic"
        row.nature:SetText(L("status_nature_" .. row.school))
      end)
      row.nature:SetPoint("TOPRIGHT", -8, -5)
      row.turnsLabel = W.Label(row, L("status_turns"), 10); row.turnsLabel:SetPoint("TOPLEFT", 10, -40)
      row.turns = input(row, 50, "0", 112, -34); row.turns:SetMaxLetters(2)
      if def.turns then row.turns:Disable() end
      if def.stacks then
        local key = id == "slowed" and "status_percent" or "status_limb_count"
        row.valueLabel = W.Label(row, L(key), 10)
        row.valueLabel:SetPoint("TOPLEFT", 182, -40)
        row.value = input(row, 60, tostring(def.value or 1), 293, -34); row.value:SetMaxLetters(3)
      end
      if not def.beneficial then
        local x = def.stacks and 365 or 182
        row.stackCountLabel = W.Label(row, L("status_control_stacks"), 10)
        row.stackCountLabel:SetPoint("TOPLEFT", x, -40)
        row.stackCount = input(row, 46, "0", x + 106, -34); row.stackCount:SetMaxLetters(7)
        W.Tooltip(row.stackCount, L("status_control_stacks_hint"))
      end
      row.notes = input(row, 500, "", 10, -70); row.notes:SetPoint("RIGHT", row, "RIGHT", -10, 0); row.notes:SetMaxLetters(400)
      W.Tooltip(row.notes, L("status_note_hint") .. "\n" .. UI.StatusDescription(id))
      selector.rows[id] = row
    end
    selector.content:SetHeight(#S.ORDER * 107 + 4)
    selector.error = W.Label(selector, "", 10, true); selector.error:SetPoint("BOTTOMLEFT", 14, 48); selector.error:SetWidth(540); selector.error:SetHeight(30)
    selector.save = W.NewButton(selector, L("common_confirm"), 150, function()
      local list = {}
      for _, id in ipairs(S.ORDER) do
        local row = selector.rows[id]
        if row.enabled:GetChecked() and (not selector.selfCast or id ~= "grapple") then
          local points = row.stackCount and row.stackCount:IsShown() and Core.Text.trim(row.stackCount:GetText()) or ""
          local value = S.normalize({ id = id, turns = row.turns:GetText(), nature = row.school,
            value = row.value and row.value:GetText() or 1, notes = row.notes:GetText(),
            controlStacks = points ~= "" and points ~= "0" and points or nil })
          if not value then selector.error:SetText(L("status_invalid", S.DEFS[id].name)); return end
          list[#list + 1] = value
        end
      end
      selector:Hide(); selector.callback(list)
    end, true)
    selector.save:SetPoint("BOTTOMRIGHT", -14, 14)
    W.NewButton(selector, L("common_cancel"), 130, function() selector:Hide() end):SetPoint("BOTTOMLEFT", 14, 14)
    selector:HookScript("OnHide", function()
      for _, row in pairs(selector.rows) do
        row.turns:ClearFocus(); row.notes:ClearFocus()
        if row.value then row.value:ClearFocus() end
        if row.stackCount then row.stackCount:ClearFocus() end
      end
    end)
    UI.STATUS_SELECTOR = selector
  end
  local selected = {}
  selector.selfCast = spellSelection == "self"
  for _, v in ipairs(S.normalize_list(values) or {}) do selected[v.id] = v end
  for id, row in pairs(selector.rows) do
    local def, v = S.DEFS[id], selected[id]
    row.enabled:SetChecked(v ~= nil)
    row.enabled:SetEnabled(not selector.selfCast or id ~= "grapple")
    row.school = def.nature or v and v.nature or nature or "magic"
    row.nature:SetText(L("status_nature_" .. row.school)); row.nature:SetEnabled(def.nature == nil)
    row.turns:SetText(tostring(v and v.turns or def.turns or 0))
    if row.value then row.value:SetText(tostring(v and v.value or def.value or 1)) end
    if row.stackCount then
      row.stackCount:SetShown(not not spellSelection); row.stackCountLabel:SetShown(not not spellSelection)
      row.stackCount:SetText(tostring(v and S.control_points(v) or 0))
    end
    row.notes:SetText(v and v.notes or "")
  end
  selector.callback = callback; selector.error:SetText(""); selector.scroll.scrollBar:SetValue(0)
  selector:Show()
  return selector
end
function UI.BuildStatusActionControls(parent, editor, dispelParent)
  local panel = CreateFrame("Frame", nil, parent)
  panel:SetHeight(34)
  panel.states = W.NewButton(panel, "", 242, function()
    UI.OpenStatusSelector(editor.statuses, function(values)
      editor.statuses = values
      panel.states:SetText(L("status_spell_count", #values))
    end, editor.sourceNature, true)
  end)
  panel.states:SetPoint("TOPLEFT", 10, -2)
  panel.selfStates = W.NewButton(panel, "", 242, function()
    UI.OpenStatusSelector(editor.selfStatuses, function(values)
      editor.selfStatuses = values
      panel.selfStates:SetText(L("status_self_count", #values))
    end, editor.sourceNature, "self")
  end)
  panel.selfStates:SetPoint("LEFT", panel.states, "RIGHT", 10, 0)
  panel.dispel = W.NewButton(dispelParent or panel, "", 300, function()
    local nextSchool = { physical = "magic", magic = "both", both = "physical" }
    editor.dispelSchool = nextSchool[editor.dispelSchool] or "physical"
    panel.dispel:SetText(L("status_dispel_" .. editor.dispelSchool))
  end)
  panel.dispel:SetPoint("TOPLEFT", 10, -2)
  local hint = W.Label(dispelParent or panel, L("status_school_hint"), 10)
  hint:SetPoint("TOPLEFT", 320, -1); hint:SetWidth(180); hint:SetHeight(32)
  function panel:Load(action, damageType)
    editor.statuses = S.normalize_list(action.statuses) or {}
    editor.selfStatuses = S.normalize_list(action.selfStatuses) or {}
    editor.sourceNature = damageType == "physical" and "physical" or "magic"
    editor.dispelSchool = action.dispelSchool or editor.sourceNature
    self.states:SetText(L("status_spell_count", #editor.statuses))
    self.selfStates:SetText(L("status_self_count", #editor.selfStatuses))
    self.dispel:SetText(L("status_dispel_" .. editor.dispelSchool))
  end
  return panel
end
function UI.OpenActorStatusManager(book)
  if not UI.StatusEntity(book) then return end
  local values = {}
  for _, id in ipairs(S.ORDER) do
    local v = S.records(book)[id]
    if v then values[#values + 1] = { id = id, turns = v.remaining or v.turns, nature = v.nature, value = v.value, notes = v.notes } end
  end
  local tactical = Core.Conditions.state(book, UI.GetCombatState())
  if tactical and tactical.proneUntil then values[#values + 1] = { id = "prone", nature = "physical", turns = 0 } end
  if tactical and tactical.grapple then values[#values + 1] = { id = "grapple", nature = "physical", turns = 0 } end
  return UI.OpenStatusSelector(values, function(selected)
    local combat = UI.GetCombatState()
    local entity, _, side = UI.StatusEntity(book)
    if not entity then return end
    local ids, before = {}, {}
    for _, v in ipairs(values) do before[v.id] = v end
    for _, v in ipairs(selected) do ids[v.id] = true end
    for id in pairs(before) do
      if not ids[id] then
        S.remove(book, id)
        if tactical and id == "prone" then tactical.proneUntil = nil end
        if tactical and id == "grapple" then tactical.grapple = nil end
      end
    end
    local id = "manual" .. GetServerTime() .. ":" .. GetTime()
    for _, v in ipairs(selected) do
      if not before[v.id] or S.encode_list({ v }) ~= S.encode_list({ before[v.id] }) then
        if v.id == "prone" and combat.active then UI.SetActorProne(book, id)
        elseif v.id == "grapple" then
          I.l_print("status_grapple_needs_source")
        else
          S.remove(book, v.id)
          S.apply(book, v, { id = id, sourceId = UI.ActorKey(book) or "manual", sender = UnitName("player") }, combat, side)
        end
      end
    end
    if UI.UpdateActorVitality then UI.UpdateActorVitality(book) end
    UI.PublishActorStatuses(book); UI.PublishActorConditions(book)
    UI.CancelSilencedIncantations(book); UI.RefreshSpellModifiers()
  end, "physical")
end
local rollModal
function UI.ChooseStatusRollContext(book, context, callback)
  local flags = UI.ActorStatusFlags(book)
  local needDistance = flags.dazzled and context.distance == nil
  local needSight = flags.blind and context.nonSight == nil and not tostring(context.name or ""):lower():find("perception", 1, true)
  if not needDistance and not needSight then callback(context); return true end
  if not rollModal then
    rollModal = I.create_themed_draggable_modal("EasySanaluneStatusRollContext", 510, 245, 380, "status_roll_context", true)
    W.Label(rollModal, L("status_roll_context"), 14, true):SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(rollModal)
    rollModal.distance = {}
    for i, value in ipairs({ 0, 15, 25 }) do
      local b = W.NewButton(rollModal, L("status_range_" .. value), 151, function() rollModal.context.distance = value; rollModal:Refresh() end)
      b:SetPoint("TOPLEFT", 14 + (i - 1) * 160, -60); rollModal.distance[value] = b
    end
    rollModal.sight = W.NewButton(rollModal, L("status_use_sight"), 230, function() rollModal.context.nonSight = false; rollModal:Refresh() end)
    rollModal.sight:SetPoint("TOPLEFT", 14, -112)
    rollModal.other = W.NewButton(rollModal, L("status_other_senses"), 230, function() rollModal.context.nonSight = true; rollModal:Refresh() end)
    rollModal.other:SetPoint("TOPRIGHT", -14, -112)
    rollModal.confirm = W.NewButton(rollModal, L("common_confirm"), 180, function()
      local c, fn = rollModal.context, rollModal.callback
      rollModal:Hide(); fn(c)
    end, true)
    rollModal.confirm:SetPoint("BOTTOMRIGHT", -14, 14)
    function rollModal:Refresh()
      for value, b in pairs(self.distance) do W.Button(b, self.context.distance == value); b:SetShown(self.needDistance) end
      self.sight:SetShown(self.needSight); self.other:SetShown(self.needSight)
      W.Button(self.sight, self.context.nonSight == false); W.Button(self.other, self.context.nonSight == true)
      self.confirm:SetEnabled((not self.needDistance or self.context.distance ~= nil) and (not self.needSight or self.context.nonSight ~= nil))
    end
    UI.STATUS_ROLL_CONTEXT = rollModal
  end
  rollModal.context, rollModal.callback = context, callback
  rollModal.needDistance, rollModal.needSight = needDistance, needSight
  rollModal:Refresh(); rollModal:Show()
  return true
end
