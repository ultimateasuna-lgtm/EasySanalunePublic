-- Grimoire du module Sorts. Le même éditeur sert aux actifs des joueurs et des mobs.

local UI = _G.EasySanaluneUI
local Core = _G.EasySanaluneCore
local I, W, S = UI._internals, UI.Widgets, _G.EasySanaluneCore.Spells
local Support, D, R = Core.Support, Core.Damage, Core.Resources
local L = _G.EasySanaluneLocale.get
local P = {}
UI.Spells = P

local function current_list() return S.get_list(I.getState()) end
local function index_of(list, entry)
  for index, item in ipairs(list) do if item == entry then return index end end
end
local function changed()
  if UI.RefreshVigilanceDesignation then UI.RefreshVigilanceDesignation() end
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  if UI.RefreshSpellModifiers then UI.RefreshSpellModifiers() end
  if UI.RefreshMovementBudget then UI.RefreshMovementBudget() end
  if UI.REFRESH then UI.REFRESH() end
  P.Refresh()
end

local drag, stop_drag

function P.CancelDrag()
  if drag then stop_drag(false) end
end

local function update_drag(elapsed)
  if not drag then return end
  local panel, row = P.panel, drag.row
  if not panel:IsShown() or drag.owner ~= current_list() or row.spell ~= drag.entry
      or not index_of(drag.owner, drag.entry) then P.CancelDrag(); return end
  local viewport = panel.scroll.scrollFrame
  local x, y = GetCursorPosition()
  local scale = viewport:GetEffectiveScale()
  x, y = x / scale, y / scale
  local top, bottom, left, right = viewport:GetTop(), viewport:GetBottom(), viewport:GetLeft(), viewport:GetRight()
  drag.target, drag.valid = nil, false
  panel.dropLine:Hide()
  local previewScale = UIParent:GetEffectiveScale()
  local cursorX, cursorY = GetCursorPosition()
  panel.dragPreview:ClearAllPoints()
  panel.dragPreview:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cursorX / previewScale + 14, cursorY / previewScale + 14)
  if not top or not bottom or not left or not right or x < left or x > right or y < bottom or y > top then return end

  -- Faire défiler une longue liste sans interrompre le glissement.
  local direction = y > top - 28 and -1 or y < bottom + 28 and 1 or 0
  if direction ~= 0 and elapsed and elapsed > 0 then
    local bar = panel.scroll.scrollBar
    local low, high = bar:GetMinMaxValues()
    bar:SetValue(math.max(low, math.min(high, bar:GetValue() + direction * elapsed * 320)))
  end
  local target, after
  for _, candidate in ipairs(panel.rows) do
    if candidate:IsShown() and candidate.profileList == drag.owner and not S.is_fixed(candidate.spell) then
      local rowTop, rowBottom = candidate:GetTop(), candidate:GetBottom()
      if rowTop and rowBottom then
        target, after = candidate, y < (rowTop + rowBottom) / 2
        if not after then break end
      end
    end
  end
  if not target then return end
  local markerY = after and target:GetBottom() - 3 or target:GetTop() + 3
  if markerY < bottom - 6 or markerY > top + 6 then return end
  markerY = math.max(bottom, math.min(top - 3, markerY))
  drag.target, drag.after, drag.valid = target.spell, after, true
  panel.dropLine:ClearAllPoints()
  panel.dropLine:SetPoint("BOTTOMLEFT", viewport, "BOTTOMLEFT", 2, markerY - bottom)
  panel.dropLine:SetWidth(math.max(1, viewport:GetWidth() - 4))
  UI.Theme:Color(panel.dropLine.texture, "SetColorTexture", "ACCENT")
  panel.dropLine:Show()
end

stop_drag = function(commit)
  if not drag then return end
  if commit then update_drag(0) end
  if not drag then return end
  local current, panel = drag, P.panel
  drag = nil
  panel.dragPreview:SetScript("OnUpdate", nil)
  panel.dragPreview:Hide()
  panel.dropLine:Hide()
  current.row:SetAlpha(1)
  if commit and current.valid and current.owner == current_list()
      and S.move(current.owner, current.entry, current.target, current.after) then changed() end
end

local function start_drag(row)
  if row.profileList ~= current_list() or S.is_fixed(row.spell) or not index_of(row.profileList, row.spell) then return end
  P.CancelDrag()
  drag = { row = row, entry = row.spell, owner = row.profileList }
  row:SetAlpha(0.45)
  UI.Tooltip:Hide()
  local preview = P.panel.dragPreview
  preview.icon:SetTexture(row.spell.icon)
  preview.label:SetText(I.escape_chat_message(row.spell.name))
  preview:SetScript("OnUpdate", function(_, elapsed)
    update_drag(elapsed)
    if drag and not IsMouseButtonDown("LeftButton") then stop_drag(true) end
  end)
  preview:Show()
  update_drag(0)
end

local function input(parent, width, value)
  local edit = _G.StdUi:SimpleEditBox(parent, width, 22, value or "")
  W.EditBox(edit)
  return edit
end
local function multiline(parent, y, height, key, limit, ...)
  local label = W.Label(parent, L(key, ...), 11, true)
  label:SetPoint("TOPLEFT", 8, -y)
  local box = W.MultiLineBox(parent, 470, height, limit)
  box.label = label
  box:SetPoint("TOPLEFT", 8, -y - 20)
  box:SetPoint("RIGHT", parent, "RIGHT", -10, 0)
  return box
end

local function find_spell(id)
  for _, spell in ipairs(current_list()) do if spell.id == id then return spell end end
end

function P.OpenFollowPicker(kind, selected, excluded, callback, selectedSection)
  local picker = P.followPicker
  if not picker then
    picker = I.create_themed_draggable_modal("EasySanaluneSpellFollowPicker", 420, 380, 280, "spell_follow_picker", true)
    picker.title = W.Label(picker, "", 13, true)
    picker.title:SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(picker)
    picker.search = input(picker, 380)
    picker.search:SetPoint("TOPLEFT", 14, -40)
    W.Tooltip(picker.search, L("spell_follow_search"))
    picker.scroll, picker.content = W.ScrollArea(picker, -74, 12)
    picker.rows = {}
    picker.empty = W.Label(picker.content, L("spell_follow_empty"), 11)
    picker.empty:SetPoint("TOPLEFT", 10, -10)
    picker.empty:SetPoint("RIGHT", picker.content, "RIGHT", -10, 0)
    function picker:Refresh()
      local query, count = string.lower(self.search:GetText()), 0
      for _, option in ipairs(self.options or {}) do
        if query == "" or string.find(string.lower(option.label), query, 1, true) then
          count = count + 1
          local row = self.rows[count]
          if not row then
            row = W.NewButton(self.content, "", 340, function(button)
              local value, section = button.value, button.section
              self:Hide()
              self.callback(value, section)
            end)
            row:SetPoint("TOPLEFT", 4, -(count - 1) * 32 - 4)
            row:SetPoint("RIGHT", self.content, "RIGHT", -6, 0)
            self.rows[count] = row
          end
          row.value, row.section = option.value, option.section
          row:SetText(I.escape_chat_message(option.label))
          W.Button(row, option.value == self.selected and (type(option.value) == "table" or option.section == self.selectedSection))
          row:Show()
        end
      end
      for i = count + 1, #self.rows do self.rows[i]:Hide() end
      self.content:SetHeight(math.max(32, count * 32 + 8))
      self.empty:SetShown(count == 0)
    end
    picker.search:SetScript("OnTextChanged", function() picker.scroll.scrollBar:SetValue(0); picker:Refresh() end)
    picker:HookScript("OnHide", function() picker.search:ClearFocus() end)

    P.followPicker = picker
  end
  picker.options, picker.callback, picker.selected, picker.selectedSection = {}, callback, selected, selectedSection
  if kind == "spell" then
    for _, spell in ipairs(current_list()) do
      if spell.kind == "active" and not S.is_builtin(spell) and spell.id ~= excluded then
        picker.options[#picker.options + 1] = { value = spell.id, label = spell.name }
      end
    end
  else
    Core.each_rand(I.getState().CHARS, function(entry, section)
      if entry.type ~= "section" and entry.name then
        local label = L("spell_follow_rand_path", section ~= "" and section or L("spell_follow_uncategorized"), entry.name)
        if kind == "custom_rand" then
          local low, high = Core.parse_command(entry.command)
          if not low or not high then low, high = Core.parse_command(entry.info) end
          if not low or not high then return end
          label = label .. string.format(" (%d–%d)", low, high)
        end
        picker.options[#picker.options + 1] = { value = kind == "custom_rand" and entry or entry.name, section = section, label = label }
      end
    end)
  end
  picker.title:SetText(L("spell_follow_choose_" .. kind))
  picker.search:SetText("")
  picker.scroll.scrollBar:SetValue(0)
  picker:Refresh()
  I.apply_modal_position(picker, "spell_follow_picker")
  picker:Show()
end

-- Édition des actifs et des passifs
function P.OpenEditor(entry, mobId, onSave)
  if S.is_builtin(entry) then return end
  local mob = mobId and I.getState().mj_mobs[mobId]
  if mobId and not mob then return end
  local modal = UI.SPELL_EDITOR
  if not modal then
    modal = I.create_themed_draggable_modal("EasySanaluneSpellEditor", 570, math.min(700, math.max(400, UIParent:GetHeight() - 32)), 240, "spell_editor", true)
    I.apply_modal_position(modal, "spell_editor")
    function modal:CurrentList()
      if not self.mob then return current_list() end
      if I.getState().mj_mobs[self.mobId] == self.mob then return self.mob.spells end
    end
    modal.title = W.Label(modal, "", 14, true)
    modal.title:SetPoint("TOPLEFT", 16, -10)
    W.CloseButton(modal)
    W.Label(modal, L("spell_name")):SetPoint("TOPLEFT", 18, -40)
    modal.nameInput = input(modal, 440)
    modal.nameInput:SetPoint("TOPLEFT", 18, -60)
    modal.nameInput:SetMaxLetters(160)
    modal.iconButton = CreateFrame("Button", nil, modal)
    modal.iconButton:SetSize(44, 44)
    modal.iconButton:SetPoint("TOPRIGHT", -20, -38)
    modal.iconTexture = modal.iconButton:CreateTexture(nil, "ARTWORK")
    modal.iconTexture:SetAllPoints(modal.iconButton)
    W.Tooltip(modal.iconButton, L("spell_choose_icon"))
    modal.iconButton:SetScript("OnClick", function()
      local draft = modal.draft
      UI.OpenIconPicker(draft.icon, function(icon)
        if modal.draft ~= draft or not modal:IsShown() then return end
        draft.icon = icon or S.DEFAULT_ICON
        modal.iconTexture:SetTexture(draft.icon)
      end, S.icons, function(icon)
        if modal.draft ~= draft or not modal:IsShown() then return end
        modal.iconTexture:SetTexture(icon or draft.icon)
      end)
    end)
    modal.kindButtons = {}
    for index, kind in ipairs({ "active", "passive" }) do
      local button = W.NewButton(modal, L("spell_kind_" .. kind), 140, function()
        modal.draft.kind = kind
        modal:RefreshKind()
      end)
      button:SetPoint("TOPLEFT", 18 + (index - 1) * 150, -94)
      modal.kindButtons[kind] = button
    end
    modal.scroll, modal.content = W.ScrollArea(modal, -132, 76)
    local content = modal.content
    modal.description = multiline(content, 4, 78, "spell_description", 2000)
    modal.active = CreateFrame("Frame", nil, content)
    modal.active:SetPoint("TOPLEFT", 0, -118)
    modal.active:SetPoint("RIGHT", content, "RIGHT", 0, 0)
    modal.active:SetHeight(420)
    local function choose_custom_rand()
      local draft = modal.draft
      local chars = I.getState().CHARS
      P.OpenFollowPicker("custom_rand", Core.find_rand_id(chars, draft.customRandId), nil, function(rand)
        if modal.draft ~= draft or not modal:IsShown() or modal:CurrentList() ~= modal.profileList or I.getState().CHARS ~= chars then return end
        draft.customRandId = Core.assign_rand_id(chars, rand)
        modal:RefreshKind()
      end)
    end
    modal.damageButtons = {}
    for index, kind in ipairs({ "physical", "magic", "support", "custom" }) do
      local button = W.NewButton(modal.active, L("spell_damage_" .. kind), 124, function()
        modal.draft.damageType = kind
        modal:RefreshKind()
        if kind == "custom" then choose_custom_rand() end
      end)
      button:SetPoint("TOPLEFT", 8 + (index - 1) * 130, 0)
      W.Font(button.text, false, 11)
      modal.damageButtons[kind] = button
    end
    modal.customRollButton = W.NewButton(modal.active, "", 500, choose_custom_rand)
    modal.customRollButton:SetPoint("TOPLEFT", 8, -38)
    modal.supportRangesLabel = W.Label(modal.active, "", 10, true)
    modal.supportRangesLabel:SetPoint("TOPLEFT", 8, -38)
    modal.supportRangesLabel:SetPoint("RIGHT", modal.active, "RIGHT", -10, 0)
    modal.supportRangesLabel:SetHeight(28)
    modal.activeHint = W.Label(modal.active, "", 10)
    modal.activeHint:SetPoint("TOPLEFT", 8, -72)
    modal.activeHint:SetPoint("RIGHT", modal.active, "RIGHT", -10, 0)
    modal.activeHint:SetHeight(36)
    modal.tagsButton = W.NewButton(modal.active, "", 250, function()
      local draft = modal.draft
      UI.OpenDamageTags(draft.damageTags, function(tags)
        if modal.draft ~= draft or not modal:IsShown() or modal:CurrentList() ~= modal.profileList then return end
        draft.damageTags = tags
        modal:RefreshKind()
      end)
    end)
    modal.mentalAttack = _G.StdUi:Checkbox(modal.active, L("mj_attack_mental"))
    modal.mentalAttack:SetPoint("TOPLEFT", 273, -112)
    modal.mentalAttack:SetWidth(230)
    W.Checkbox(modal.mentalAttack)
    modal.mentalAttack.OnValueChanged = function(_, value) modal.draft.mentalAttack = value and true or nil end
    modal.rangeButton = W.NewButton(modal.active, "", 250, function()
      local draft = modal.draft
      UI.OpenSpellRangePicker(false, draft.range, function(range)
        if modal.draft ~= draft or not modal:IsShown() or modal:CurrentList() ~= modal.profileList then return end
        draft.range = range
        modal:RefreshKind()
      end)
    end)
    modal.rangeButton:SetPoint("TOPLEFT", 8, -148)
    modal.targetingButton = W.NewButton(modal.active, L("spell_target_button"), 247, function()
      local draft = modal.draft
      local legacyMode = draft.damageType == "support" and not modal.mob and draft.targetMode or nil
      UI.OpenSpellTargetingEditor(draft.targeting, function(targeting, mode)
        if modal.draft ~= draft or not modal:IsShown() or modal:CurrentList() ~= modal.profileList then return end
        draft.targeting = targeting
        if mode then draft.targetMode = mode end
        draft.castTargets, draft.castCenter = {}, nil
        modal:RefreshKind()
      end, legacyMode)
    end)
    modal.targetingButton:SetPoint("TOPLEFT", 270, -148)
    modal.timing = CreateFrame("Frame", nil, modal.active)
    modal.timing:SetPoint("TOPLEFT", 8, -182)
    modal.timing:SetPoint("RIGHT", modal.active, "RIGHT", -8, 0)
    modal.timing:SetHeight(76)
    W.Label(modal.timing, L("spell_cast_turns"), 11):SetPoint("TOPLEFT", 0, 0)
    W.Label(modal.timing, L("spell_cooldown_turns"), 11):SetPoint("TOPLEFT", 260, 0)
    modal.castTurns = input(modal.timing, 90, "0")
    modal.castTurns:SetPoint("TOPLEFT", 0, -20)
    modal.castTurns:SetMaxLetters(2)
    modal.cooldownTurns = input(modal.timing, 90, "0")
    modal.cooldownTurns:SetPoint("TOPLEFT", 260, -20)
    modal.cooldownTurns:SetMaxLetters(2)
    local timingHint = W.Label(modal.timing, L("spell_timing_hint"), 10)
    timingHint:SetPoint("TOPLEFT", 0, -48)
    timingHint:SetWidth(510); timingHint:SetHeight(28)
    W.Label(modal.timing, L("spell_shared_cooldown"), 11):SetPoint("TOPLEFT", 0, -82)
    modal.sharedCooldownButton = W.NewButton(modal.timing, "", 350, function()
      local draft, list = modal.draft, modal.profileList
      modal.sharedCooldownPicker = UI.OpenSharedCooldownPicker(list, draft.id, modal.sharedCooldownPeerIds, function(ids)
        if modal.draft ~= draft or not modal:IsShown() or modal:CurrentList() ~= list then return end
        modal.sharedCooldownPeerIds = ids
        modal:RefreshOutcome()
      end)
    end)
    modal.sharedCooldownButton:SetPoint("TOPLEFT", 0, -102)
    modal.sharedCooldownLabel = W.Label(modal.timing, L("spell_shared_cooldown_turns"), 11)
    modal.sharedCooldownLabel:SetPoint("TOPLEFT", 370, -82)
    modal.sharedCooldownTurns = input(modal.timing, 90, "3")
    modal.sharedCooldownTurns:SetPoint("TOPLEFT", 370, -102); modal.sharedCooldownTurns:SetMaxLetters(2)
    modal.sharedCooldownHint = W.Label(modal.timing, L("spell_shared_cooldown_hint"), 10)
    modal.sharedCooldownHint:SetPoint("TOPLEFT", 0, -134); modal.sharedCooldownHint:SetWidth(510); modal.sharedCooldownHint:SetHeight(44)
    function modal:RefreshSharedCooldown()
      local peer, count = nil, 0
      for _, entry in ipairs(self.profileList or {}) do if self.sharedCooldownPeerIds[entry.id] then peer, count = entry, count + 1 end end
      self.sharedCooldownButton:SetText(count > 1 and L("spell_shared_cooldown_count", count) or peer and I.escape_chat_message(peer.name) or L("spell_shared_cooldown_none"))
      self.sharedCooldownLabel:SetShown(count > 0); self.sharedCooldownTurns:SetShown(count > 0); self.sharedCooldownHint:SetShown(count > 0)
      self.timing:SetHeight(count > 0 and 184 or 132)
    end
    modal.outcomes, modal.outcomeTabs, modal.followControls = {}, {}, {}
    for index, outcome in ipairs(S.OUTCOMES) do
      local tab = W.NewButton(modal.active, L("spell_outcome_" .. outcome), 98, function()
        modal.selectedOutcome = outcome
        modal:RefreshOutcome()
      end)
      tab:SetPoint("TOPLEFT", 8 + (index - 1) * 104, -150)
      W.Font(tab.text, false, 10)
      modal.outcomeTabs[outcome] = tab
      local page = CreateFrame("Frame", nil, modal.active)
      page:SetPoint("TOPLEFT", 0, -186)
      page:SetPoint("RIGHT", modal.active, "RIGHT", 0, 0)
      page:SetHeight(260)
      modal.outcomes[outcome] = multiline(page, 0, 100, "spell_outcome_effect", 1000, L("spell_outcome_" .. outcome))
      if outcome == "double_critical_success" then W.Tooltip(tab, L("spell_rcc_hint")) end
      local controls = { page = page, buttons = {}, kind = "none" }
      modal.followControls[outcome] = controls
      controls.actions = W.NewButton(page, "", 490, function()
        local draft = modal.draft
        UI.OpenSpellActionEditor(outcome, draft.actions[outcome], function(action)
          if modal.draft ~= draft or not modal:IsShown() or modal:CurrentList() ~= modal.profileList then return end
          draft.actions[outcome] = action
          modal:RefreshOutcome()
        end, draft.damageType, not modal.mob and modal.profileList or nil, draft.damageTags)
      end)
      controls.actions:SetPoint("TOPLEFT", 8, -136)
      controls.actions:SetPoint("RIGHT", page, "RIGHT", -10, 0)
      controls.heading = W.Label(page, L("spell_follow_label"), 11, true)
      controls.heading:SetPoint("TOPLEFT", 8, -174)
      local function choose_target()
        if modal:CurrentList() ~= modal.profileList then modal.errorLabel:SetText(L("spell_profile_changed")); return end
        local draft, kind = modal.draft, controls.kind
        if kind ~= "spell" and kind ~= "rand" then return end
        P.OpenFollowPicker(kind, controls.selectedTarget, draft.id, function(value, section)
          if modal.draft ~= draft or not modal:IsShown() or controls.kind ~= kind then return end
          controls.selectedTarget, controls.selectedSection = value, section
          modal:RefreshOutcome()
        end, controls.selectedSection)
      end
      for position, kind in ipairs({ "none", "spell", "rand", "roll" }) do
        local button = W.NewButton(page, L("spell_follow_" .. kind), 120, function()
          if controls.kind ~= kind then controls.selectedTarget, controls.selectedSection = nil, nil end
          controls.kind = kind
          modal:RefreshOutcome()
          if kind == "spell" or kind == "rand" then
            choose_target()
          elseif kind == "roll" then
            C_Timer.After(0, function()
              if not modal:IsShown() or modal.selectedOutcome ~= outcome or controls.kind ~= "roll" then return end
              modal.scroll.scrollBar:SetValue(math.max(0, modal.content:GetHeight() - modal.scroll.scrollFrame:GetHeight()))
              controls.low:SetFocus()
            end)
          end
        end)
        button:SetPoint("TOPLEFT", 8 + (position - 1) * 126, -196)
        controls.buttons[kind] = button
      end
      controls.target = W.NewButton(page, "", 490, choose_target)
      controls.target:SetPoint("TOPLEFT", 8, -236)
      controls.boundsLabel = W.Label(page, L("spell_follow_bounds"))
      controls.boundsLabel:SetPoint("TOPLEFT", 8, -242)
      controls.low = input(page, 90, "1")
      controls.low:SetPoint("TOPLEFT", 180, -236)
      controls.high = input(page, 90, "8")
      controls.high:SetPoint("LEFT", controls.low, "RIGHT", 24, 0)
      controls.dash = W.Label(page, "–")
      controls.dash:SetPoint("LEFT", controls.low, "RIGHT", 8, 0)
      controls.low:SetMaxLetters(7); controls.high:SetMaxLetters(7)
      controls.issues = multiline(page, 278, 100, "spell_roll_issues", 6400)
      controls.issuesHint = W.Label(page, L("spell_roll_issues_hint"), 10)
      controls.issuesHint:SetPoint("TOPLEFT", 8, -406)
      controls.issuesHint:SetPoint("RIGHT", page, "RIGHT", -10, 0)
      controls.issuesHint:SetHeight(32)
      page:HookScript("OnHide", function()
        controls.low:ClearFocus(); controls.high:ClearFocus(); controls.issues:ClearFocus()
      end)
    end
    modal.passive = CreateFrame("Frame", nil, content)
    modal.passive:SetPoint("TOPLEFT", 0, -118)
    modal.passive:SetPoint("RIGHT", content, "RIGHT", 0, 0)
    local passiveHeight = 228 + #UI.Buffs.GetSpellStatOptions(true) * 28
    modal.passive:SetHeight(passiveHeight)
    modal.enabled = _G.StdUi:Checkbox(modal.passive, L("spell_passive_enabled"))
    modal.enabled:SetPoint("TOPLEFT", 8, 0)
    W.Checkbox(modal.enabled)
    local passiveHint = W.Label(modal.passive, L("spell_passive_hint"), 10)
    passiveHint:SetPoint("TOPLEFT", 8, -32)
    passiveHint:SetPoint("RIGHT", modal.passive, "RIGHT", -10, 0)
    passiveHint:SetHeight(44)
    modal.hpCondition = UI.BuildHPCondition(modal.passive, -80)
    modal.vigilanceLabel = W.Label(modal.passive, "", 11)
    modal.vigilanceLabel:SetPoint("TOPLEFT", 8, -125)
    modal.vigilanceButtons = {}
    local vigilanceOptions = { "none", unpack(S.VIGILANCE_KINDS) }
    for index, kind in ipairs(vigilanceOptions) do
      local button = W.NewButton(modal.passive, L("vigilance_" .. kind), 122, function()
        modal.draft.vigilance = S.vigilance_kind(kind)
        modal:RefreshKind()
      end)
      button:SetPoint("TOPLEFT", 8 + (index - 1) * 128, -143)
      W.Font(button.text, false, 10)
      modal.vigilanceButtons[kind] = button
    end
    modal.stats = {}
    for index, option in ipairs(UI.Buffs.GetSpellStatOptions(true)) do
      W.Label(modal.passive, option.label):SetPoint("TOPLEFT", 8, -178 - (index - 1) * 28)
      local edit = input(modal.passive, 90, "0")
      edit:SetPoint("TOPRIGHT", -12, -174 - (index - 1) * 28)
      edit:SetMaxLetters(6)
      modal.stats[option.key] = edit
    end
    function modal:RefreshOutcome()
      self:RefreshSharedCooldown()
      local timingHeight = self.timing:GetHeight() + 34
      self.timing:Show()
      for index, key in ipairs(S.OUTCOMES) do
        self.outcomeTabs[key]:SetPoint("TOPLEFT", 8 + (index - 1) * 104, -152 - timingHeight)
        self.followControls[key].page:SetPoint("TOPLEFT", 0, -188 - timingHeight)
      end
      for key, controls in pairs(self.followControls) do
        controls.page:SetShown(key == self.selectedOutcome)
        W.Button(self.outcomeTabs[key], key == self.selectedOutcome)
        local action = self.draft.actions[key]
        local configured = Core.SpellActions.has(action) or action and (action.damage or action.resourceGain)
        controls.actions:SetText(L(configured and "spell_actions_configured" or "spell_actions_button", L("spell_outcome_" .. key)))
        controls.heading:SetShown(not self.mob)
        for kind, button in pairs(controls.buttons) do
          W.Button(button, kind == controls.kind)
          button:SetShown(not self.mob)
        end
        controls.target:SetShown(not self.mob and (controls.kind == "spell" or controls.kind == "rand"))
        local target = controls.selectedTarget
        local spell = controls.kind == "spell" and find_spell(target)
        local label = spell and spell.name or controls.kind == "rand" and target or L("spell_follow_select")
        if controls.kind == "rand" and target and controls.selectedSection and controls.selectedSection ~= "" then
          label = L("spell_follow_rand_path", controls.selectedSection, target)
        end
        controls.target:SetText(I.escape_chat_message(label))
        for _, widget in ipairs({ controls.boundsLabel, controls.low, controls.high, controls.dash, controls.issues, controls.issuesHint, controls.issues.label }) do
          widget:SetShown(not self.mob and controls.kind == "roll")
        end
        controls.page:SetHeight(self.mob and 170 or controls.kind == "roll" and 444 or 300)
      end
      local selected = self.followControls[self.selectedOutcome]
      local activeHeight = 188 + timingHeight + (self.mob and 170 or selected and selected.kind == "roll" and 444 or 300) + 14
      self.active:SetHeight(activeHeight)
      self.content:SetHeight(self.draft.kind == "active" and 118 + activeHeight or (118 + passiveHeight))
    end
    function modal:RefreshRangeLabel()
      local spell = self.draft
      local support = spell.damageType == "support"
      local personal = spell.targeting and spell.targeting.filter == "self"
        or not spell.targeting and support and Core.SpellActions.is_personal(spell.targetMode)
      local dependent = not spell.targeting and support and spell.targetMode == "asterism_use"
      local label = personal and L("spell_target_personal") or dependent and L("spell_range_asterism")
        or UI.GetSpellRangeLabel(spell.range)
      self.rangeButton:SetEnabled(not personal and not dependent)
      self.rangeButton:SetText(L("spell_range_title") .. " · " .. label)
    end

    function modal:RefreshKind()
      local active = self.draft.kind == "active"
      self.active:SetShown(active)
      self.passive:SetShown(not active)
      for kind, button in pairs(self.kindButtons) do W.Button(button, kind == self.draft.kind) end
      for kind, button in pairs(self.damageButtons) do W.Button(button, kind == self.draft.damageType) end
      local support = self.draft.damageType == "support"
      self:RefreshRangeLabel()
      self.mentalAttack:SetShown(not support and self.draft.damageType ~= "custom")
      self.mentalAttack:SetChecked(self.draft.mentalAttack == true, true)
      local vigilance = self.draft.vigilance or "none"
      self.vigilanceLabel:SetText(L("vigilance_trait") .. " · " .. L("vigilance_" .. vigilance))
      for kind, button in pairs(self.vigilanceButtons) do W.Button(button, kind == vigilance) end
      self.supportRangesLabel:SetShown(support)
      self.kindButtons.passive:SetShown(not self.mob)
      self.damageButtons.custom:SetShown(not self.mob)
      local custom = self.draft.damageType == "custom"
      self.customRollButton:SetShown(custom)
      local rand = custom and Core.find_rand_id(I.getState().CHARS, self.draft.customRandId)
      self.customRollButton:SetText(rand and I.escape_chat_message(rand.name) or L("spell_custom_rand_select"))
      self.tagsButton:ClearAllPoints()
      self.tagsButton:SetPoint("TOPLEFT", 8, -112)
      self.tagsButton:SetText(UI.DamageTagButtonText(self.draft.damageTags))
      local ranges = self.mob and Support.validate(self.mob.support_ranges) or Support.get(I.getState())
      self.supportRangesLabel:SetText(L("spell_support_ranges_summary", Support.format_range(ranges.critical_failure),
        Support.format_range(ranges.failure), Support.format_range(ranges.success), Support.format_range(ranges.critical_success)))
      if ranges.double_critical_success then
        self.supportRangesLabel:SetText(self.supportRangesLabel:GetText() .. L("spell_rcc_summary", Support.format_range(ranges.double_critical_success)))
      end
      self.activeHint:SetText(L(self.mob and "mj_mob_spell_hint" or support and "spell_support_hint" or custom and "spell_custom_rand_hint" or "spell_active_hint"))
      self.content:SetHeight(active and 546 or (118 + passiveHeight))
      self:RefreshOutcome()
    end
    modal.errorLabel = W.Label(modal, "", 10, true)
    modal.errorLabel:SetPoint("BOTTOMLEFT", 16, 50)
    modal.errorLabel:SetWidth(530)
    modal.errorLabel:SetHeight(28)
    modal.saveButton = W.NewButton(modal, L("common_save"), 145, function()
      local list = modal:CurrentList()
      if not list then modal.errorLabel:SetText(L("spell_target_changed")); return end
      local originalIndex = modal.original and index_of(list, modal.original)
      if list ~= modal.profileList or modal.original and not originalIndex then modal.errorLabel:SetText(L("spell_profile_changed")); return end
      local draft = modal.draft
      draft.name, draft.description = modal.nameInput:GetText(), modal.description:GetText()
      draft.enabled, draft.effects, draft.followups = modal.enabled:GetChecked() and true or false, {}, {}
      draft.condition = modal.hpCondition:Get()
      if not draft.condition then modal.errorLabel:SetText(L("modifier_condition_invalid")); return end
      draft.castTurns = S.turn_count(modal.castTurns:GetText())
      draft.cooldownTurns = S.turn_count(modal.cooldownTurns:GetText())
      if draft.kind == "active" and (draft.castTurns == nil or draft.cooldownTurns == nil) then
        modal.errorLabel:SetText(L("spell_timing_invalid")); return
      end
      local sharedPeers = {}
      if draft.kind == "active" and next(modal.sharedCooldownPeerIds) then
        for id in pairs(modal.sharedCooldownPeerIds) do
          local found
          for _, entry in ipairs(list) do if entry.id == id and entry.kind == "active" and entry.id ~= draft.id and not S.is_builtin(entry) then found = entry; break end end
          if not found then modal.errorLabel:SetText(L("spell_shared_cooldown_invalid")); return end
          sharedPeers[#sharedPeers + 1] = found
        end
        local turns = S.turn_count(modal.sharedCooldownTurns:GetText())
        if not turns or turns == 0 then modal.errorLabel:SetText(L("spell_shared_cooldown_invalid")); return end
        draft.sharedCooldownGroup, draft.sharedCooldownTurns = draft.sharedCooldownGroup or S.new_shared_cooldown_group(list), turns
      else draft.sharedCooldownGroup, draft.sharedCooldownTurns = nil, nil end
      local tooLong = #draft.name > 160 and L("spell_name") or #draft.description > 2000 and L("spell_description")
      for _, key in ipairs(S.OUTCOMES) do
        draft.outcomes[key] = modal.outcomes[key]:GetText()
        if #draft.outcomes[key] > 1000 then tooLong = L("spell_outcome_" .. key) end
        local c = modal.followControls[key]
        if not modal.mob and draft.kind == "active" and c.kind ~= "none" then
          local issues = {}
          if c.kind == "roll" then issues = S.parse_roll_issues(c.issues:GetText(), tonumber(c.low:GetText()), tonumber(c.high:GetText())) end
          if c.kind == "roll" and not issues then
            modal.selectedOutcome = key; modal:RefreshOutcome()
            modal.errorLabel:SetText(L("spell_roll_issues_invalid")); return
          end
          local follow = S.normalize_follow({ kind = c.kind, target = c.selectedTarget, section = c.selectedSection,
            min = c.low:GetText(), max = c.high:GetText(), issues = issues })
          if not follow or follow.kind == "spell" and (not find_spell(follow.target) or follow.target == draft.id or find_spell(follow.target).kind ~= "active") then
            modal.selectedOutcome = key; modal:RefreshOutcome()
            modal.errorLabel:SetText(L("spell_follow_invalid")); return
          end
          draft.followups[key] = follow
        end
      end
      if tooLong then modal.errorLabel:SetText(L("spell_text_limit", tooLong)); return end
      for _, option in ipairs(UI.Buffs.GetSpellStatOptions(true)) do
        local raw = modal.stats[option.key]:GetText():match("^%s*(.-)%s*$")
        local value = raw == "" and 0 or tonumber(raw)
        if not value or value ~= value or math.abs(value) > 10000 or value ~= math.floor(value)
            or option.key == "hp_regen" and value < 0 then modal.errorLabel:SetText(L("spell_invalid_bonus")); return end
        if value ~= 0 then draft.effects[#draft.effects + 1] = { stat = option.key, value = value } end
      end
      local spell = S.normalize(draft)
      if not spell then modal.errorLabel:SetText(L("spell_name_required")); return end
      for _, action in pairs(spell.actions) do
        local gain = action.resourceGain
        if gain and (modal.mob or not R.find(list, gain.id)) then action.resourceGain = nil end
      end
      if spell.kind == "active" then
        if not modal.original and not spell.range and (spell.targeting and spell.targeting.filter ~= "self"
            or not spell.targeting and (spell.damageType ~= "support"
            or not Core.SpellActions.is_personal(spell.targetMode) and spell.targetMode ~= "asterism_use")) then
          modal.errorLabel:SetText(L("spell_range_required")); return
        end
        if spell.damageType == "custom" and not Core.find_rand_id(I.getState().CHARS, spell.customRandId) then
          modal.errorLabel:SetText(L("spell_custom_rand_missing")); return
        end
        if D.spell_has_damage(spell) and #spell.damageTags == 0 then modal.errorLabel:SetText(L("damage_tags_required")); return end
        if not spell.targeting and not modal.mob and spell.damageType == "support" and spell.targetMode == "none" then
          for _, key in ipairs(S.OUTCOMES) do
            local hit = D.spell_hit(spell, key)
            if Core.SpellActions.has_target(spell.actions[key]) or D.has_target_hit(hit) then
              modal.errorLabel:SetText(L("spell_actions_need_target")); return
            end
          end
        end
      end
      if #S.serialize(spell) > S.MAX_SERIALIZED_BYTES then modal.errorLabel:SetText(L("spell_payload_limit")); return end
      if not originalIndex and #list >= S.MAX_SPELLS then modal.errorLabel:SetText(L("spell_limit", S.MAX_SPELLS)); return end
      list[originalIndex or #list + 1] = spell
      S.configure_shared_cooldowns(list, spell, sharedPeers, spell.sharedCooldownTurns)
      modal:Hide()
      if modal.mob then
        _G.EASY_SANALUNE_SAVED_STATE = I.getState()
        if modal.onSave then modal.onSave() end
      else changed() end
    end, true)
    modal.saveButton:SetPoint("BOTTOMRIGHT", -16, 14)
    W.NewButton(modal, L("common_cancel"), 145, function() modal:Hide() end):SetPoint("RIGHT", modal.saveButton, "LEFT", -10, 0)
    modal:HookScript("OnHide", function()
      modal.nameInput:ClearFocus(); modal.description:ClearFocus()
      modal.castTurns:ClearFocus(); modal.cooldownTurns:ClearFocus(); modal.hpCondition:ClearFocus()
      modal.sharedCooldownTurns:ClearFocus()
      if modal.sharedCooldownPicker then modal.sharedCooldownPicker:Hide() end
      for _, box in pairs(modal.outcomes) do box:ClearFocus() end
      for _, edit in pairs(modal.stats) do edit:ClearFocus() end
      for _, c in pairs(modal.followControls) do c.low:ClearFocus(); c.high:ClearFocus(); c.issues:ClearFocus() end
      if P.followPicker then P.followPicker:Hide() end
      UI.HideDamageTags()
      if UI.SPELL_ACTION_EDITOR then UI.SPELL_ACTION_EDITOR:Hide() end
      if UI.SPELL_TARGET_MODE_PICKER then UI.SPELL_TARGET_MODE_PICKER:Hide() end
      if UI.SPELL_RANGE_PICKER then UI.SPELL_RANGE_PICKER:Hide() end
      if UI.SPELL_TARGETING_EDITOR then UI.SPELL_TARGETING_EDITOR:Hide() end
    end)

    UI.SPELL_EDITOR = modal
  end
  modal.mob, modal.mobId, modal.onSave = mob, mobId, onSave
  modal.profileList, modal.original = modal:CurrentList(), entry
  modal.draft = S.normalize(entry or { name = L("spell_new"), kind = "active" })
  if mob then
    modal.draft.kind, modal.draft.targetMode = "active", "none"
    if modal.draft.damageType == "custom" then modal.draft.damageType = "physical" end
  end
  modal.title:SetText(L(entry and "spell_edit" or "spell_new"))
  modal.nameInput:SetText(entry and modal.draft.name or "")
  modal.description:SetText(modal.draft.description)
  modal.description.scrollBar:SetValue(0)
  modal.iconTexture:SetTexture(modal.draft.icon)
  modal.enabled:SetChecked(modal.draft.enabled)
  modal.hpCondition:Set(modal.draft.condition)
  modal.castTurns:SetText(tostring(modal.draft.castTurns))
  modal.cooldownTurns:SetText(tostring(modal.draft.cooldownTurns))
  modal.sharedCooldownPeerIds = {}
  for _, peer in ipairs(S.shared_cooldown_members(modal.profileList, modal.draft)) do
    if peer.id ~= modal.draft.id then modal.sharedCooldownPeerIds[peer.id] = true end
  end
  modal.sharedCooldownTurns:SetText(tostring(modal.draft.sharedCooldownTurns or 3))
  modal.selectedOutcome = "success"
  for _, key in ipairs(S.OUTCOMES) do
    modal.outcomes[key]:SetText(modal.draft.outcomes[key])
    modal.outcomes[key].scrollBar:SetValue(0)
    local follow, controls = modal.draft.followups[key] or {}, modal.followControls[key]
    controls.kind, controls.selectedTarget, controls.selectedSection = follow.kind or "none", follow.target, follow.section
    controls.issues:SetText(S.format_roll_issues(follow.issues))
    controls.issues.scrollBar:SetValue(0)
    controls.low:SetText(tostring(follow.min or 1)); controls.high:SetText(tostring(follow.max or 8))
  end
  local values = {}
  for _, effect in ipairs(modal.draft.effects) do values[effect.stat] = (values[effect.stat] or 0) + effect.value end
  for key, edit in pairs(modal.stats) do edit:SetText(tostring(values[key] or 0)) end
  modal.errorLabel:SetText("")
  modal.scroll.scrollBar:SetValue(0)
  modal:RefreshKind()
  modal:Show()
end

function P.Duplicate(entry, mobId, onSaved)
  local mob = mobId and I.getState().mj_mobs[mobId]
  local list = mobId and mob and mob.spells or not mobId and current_list()
  local copy = S.duplicate(entry, list)
  if not copy then I.l_print("spell_copy_failed"); return end
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  if mobId then
    if onSaved then onSaved() end
  else
    changed()
  end
  return copy
end

-- Liste du grimoire
function P.CastCompendium(entry, callback)
  local _, kind = S.compendium_conversion(entry)
  if kind == "interrupt" or kind == "feint" then
    UI.OpenSpellRangePicker(true, "close", function(range) callback(S.normalize({ id = entry.id, range = range })) end)
    return
  end
  if kind ~= "move" and kind ~= "disarm" and kind ~= "incapacitate" then return callback(entry) end
  local modal = P.compendiumOptions
  if not modal then
    modal = I.create_themed_draggable_modal("EasySanaluneCompendiumOptions", 455, 176, 295, "compendium_conversion", true)
    modal.title = W.Label(modal, "", 14, true)
    modal.title:SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(modal)
    modal.hint = W.Label(modal, "", 11)
    modal.hint:SetPoint("TOPLEFT", 14, -44)
    modal.hint:SetPoint("RIGHT", modal, "RIGHT", -14, 0)
    modal.hint:SetHeight(40)
    modal.amount = input(modal, 82, "1")
    modal.amount:SetMaxLetters(7)
    modal.amount:SetPoint("TOPLEFT", 14, -86)
    W.NewButton(modal, L("common_cancel"), 105, function() modal:Hide() end):SetPoint("BOTTOMLEFT", 14, 14)
    local function cast(id)
      local spell = S.normalize({ id = id })
      if not spell then return end
      modal:Hide()
      local done = modal.callback
      if id == "compendium-disarm" then
        UI.OpenSpellRangePicker(true, "close", function(range) done(S.normalize({ id = id, range = range })) end)
      else
        done(spell)
      end
    end
    modal.cast = W.NewButton(modal, L("spell_cast"), 120, function()
      if modal.kind == "disarm" then cast("compendium-disarm"); return end
      local amount = D.amount(modal.amount:GetText())
      if not amount or amount < 1 then modal.hint:SetText(L("compendium_move_invalid")); return end
      cast("compendium-move-" .. amount)
    end, true)
    modal.cast:SetPoint("BOTTOMRIGHT", -14, 14)
    modal.steal = W.NewButton(modal, L("compendium_steal"), 150, function() cast("compendium-steal") end)
    modal.steal:SetPoint("RIGHT", modal.cast, "LEFT", -8, 0)
    modal.incapacities = {}
    for index, part in ipairs(S.COMPENDIUM_INCAPACITATIONS) do
      local state = Core.Statuses.DEFS["incap_" .. part]
      local button = W.NewButton(modal, state.name, 199, function() cast("compendium-incapacitate-" .. part) end)
      button:SetPoint("TOPLEFT", 14 + ((index - 1) % 2) * 213, -84 - math.floor((index - 1) / 2) * 34)
      W.Tooltip(button, UI.StatusDescription("incap_" .. part))
      modal.incapacities[part] = button
    end
    modal:HookScript("OnHide", function() modal.amount:ClearFocus() end)
    P.compendiumOptions = modal
  end
  modal.callback, modal.kind = callback, kind
  modal.title:SetText(entry.name)
  modal.hint:SetText(L("compendium_" .. kind .. "_choice"))
  modal.amount:SetText("1")
  modal.amount:SetShown(kind == "move")
  modal.steal:SetShown(kind == "disarm")
  local chooseIncapacity = kind == "incapacitate"
  for _, button in pairs(modal.incapacities) do button:SetShown(chooseIncapacity) end
  modal:SetHeight(chooseIncapacity and 230 or 176)
  modal.cast:SetShown(not chooseIncapacity)
  modal.cast:SetText(L(kind == "disarm" and "compendium_disarm" or "spell_cast"))
  modal:Show()
end

function P.Refresh()
  local panel = P.panel
  if not panel then return end
  P.CancelDrag()
  local list = current_list()
  local compendium = panel.filter == "compendium" and S.compendium_list()
  local entries = compendium or list
  local intervention = not compendium and S.intervention(list)
  if intervention then
    entries = { intervention }
    for _, spell in ipairs(list) do entries[#entries + 1] = spell end
  end
  local query, visible, top = string.lower(panel.search:GetText() or ""), 0, 0
  for _, spell in ipairs(entries) do
    if (compendium or panel.filter == "all" or spell.kind == panel.filter)
        and (query == "" or string.find(string.lower(spell.name .. " " .. spell.description), query, 1, true)) then
      visible = visible + 1
      local row = panel.rows[visible]
      if not row then
        row = CreateFrame("Frame", nil, panel.content, "BackdropTemplate")
        row:SetPoint("RIGHT", panel.content, "RIGHT", -4, 0)
        W.Panel(row, true)
        row:EnableMouse(true)
        row:RegisterForDrag("LeftButton")
        row:SetScript("OnDragStart", start_drag)
        row:SetScript("OnDragStop", function() stop_drag(true) end)
        row:SetScript("OnEnter", function(self)
          if drag then return end
          UI.Tooltip:SetOwner(self, "ANCHOR_RIGHT")
          UI.Tooltip:SetText(L(S.is_fixed(self.spell) and "spell_drag_fixed" or "spell_drag_hint"))
          UI.Tooltip:Show()
        end)
        row:SetScript("OnLeave", function() UI.Tooltip:Hide() end)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(38, 38)
        row.icon:SetPoint("TOPLEFT", 10, -10)
        row.name = W.Label(row, "", 12, true)
        row.name:SetPoint("TOPLEFT", 58, -9)
        row.name:SetPoint("RIGHT", row, "RIGHT", -252, 0)
        row.name:SetWordWrap(false)
        row.kind = W.Label(row, "", 10)
        row.kind:SetPoint("TOPLEFT", 58, -29)
        row.summary = W.Label(row, "", 10)
        row.summary:SetPoint("TOPLEFT", 10, -56)
        row.summary:SetPoint("BOTTOMRIGHT", -96, 8)
        row.summary:SetJustifyV("TOP")
        row.delete = W.NewButton(row, L("common_delete"), 76, function()
          local entry, owner = row.spell, row.profileList
          if S.is_builtin(entry) then return end
          local popup = W.ShowConfirmation("EASYSANALUNE_DELETE_SPELL", I.escape_chat_message(entry.name))
          if popup then popup.data = { entry = entry, owner = owner } end
        end)
        row.delete:SetPoint("TOPRIGHT", -10, -10)
        row.copy = W.NewButton(row, L("spell_copy"), 76, function()
          if row.profileList == current_list() then P.Duplicate(row.spell) end
        end)
        row.copy:SetPoint("TOPRIGHT", -10, -43)
        row.edit = W.NewButton(row, L("spell_edit_button"), 72, function() P.OpenEditor(row.spell) end)
        row.edit:SetPoint("RIGHT", row.delete, "LEFT", -6, 0)
        row.cast = W.NewButton(row, L("spell_cast"), 72, function()
          local owner = row.profileList
          if owner ~= current_list() then return end
          P.CastCompendium(row.spell, function(spell)
            if owner == current_list() then UI.CastSpell(spell) end
          end)
        end, true)
        row.cast:SetPoint("RIGHT", row.edit, "LEFT", -6, 0)
        row.vigilance = W.NewButton(row, "", 132, function()
          if row.profileList == current_list() then UI.DesignateVigilance(row.profileList, row.spell) end
        end, true)
        row.vigilance:SetPoint("BOTTOMRIGHT", -10, 10)
        row.enabled = _G.StdUi:Checkbox(row, L("spell_enabled"))
        row.enabled:SetPoint("RIGHT", row.edit, "LEFT", -6, 0)
        row.enabled:SetWidth(72)
        W.Checkbox(row.enabled)
        row.enabled.OnValueChanged = function(_, value)
          if row.profileList ~= current_list() or not index_of(row.profileList, row.spell) then return end
          row.spell.enabled = value and true or false
          changed()
        end
        panel.rows[visible] = row
      end
      local isIntervention = S.is_intervention(spell)
      local vigilance = spell.kind == "passive" and spell.vigilance
      row:SetHeight(isIntervention and 130 or vigilance and 112 or 94)
      row.summary:SetPoint("BOTTOMRIGHT", vigilance and -148 or -96, 8)
      row:SetPoint("TOPLEFT", 2, -top)
      top = top + row:GetHeight() + 6
      row.spell, row.profileList = spell, list
      if S.is_fixed(spell) then row:RegisterForDrag() else row:RegisterForDrag("LeftButton") end
      row.icon:SetTexture(spell.icon)
      row.name:SetText(I.escape_chat_message(spell.name))
      local builtin = S.is_builtin(spell)
      row.kind:SetText(S.is_report(spell) and L("spell_damage_report_kind") or L("spell_kind_" .. spell.kind)
        .. (spell.kind == "active" and not isIntervention and " - " .. L("spell_damage_" .. spell.damageType) or ""))
      local summary = spell.description
      if spell.kind == "passive" then
        local parts = {}
        for _, effect in ipairs(spell.effects) do
          for _, option in ipairs(UI.Buffs.GetSpellStatOptions(true)) do
            if option.key == effect.stat then parts[#parts + 1] = string.format("%s %+d", option.label, effect.value); break end
          end
        end
        if vigilance then
          table.insert(parts, 1, L("vigilance_" .. vigilance))
          local designation = UI.VigilanceDesignation(list, spell)
          if designation then parts[#parts + 1] = L("vigilance_current", I.local_display_name(designation.name)) end
          row.vigilance:SetText(L(designation and "vigilance_change" or "vigilance_designate"))
          row.vigilance:SetEnabled(UI.CanDesignateVigilance(list, spell))
        end
        summary = #parts > 0 and table.concat(parts, " · ") or L("spell_no_bonus")
        local condition = UI.HPConditionText(spell.condition)
        if condition ~= "" then summary = condition .. " · " .. summary end
        if spell.enabled and not Core.Modifiers.active(spell.condition, I.getState()) then summary = L("modifier_suspended") .. " · " .. summary end
      end
      local available = UI.GetCombatState().active or spell.kind ~= "active" or UI.IsPeacefulSpell(spell)
      if isIntervention then
        local current = UI.LevelInterventionStatus(list)
        local busy = UI.LevelInterventionBusy(current)
        available = available and (not current or not (current.spent or busy))
        local label = current and (current.spent and "level_intervention_spent"
          or busy and "level_intervention_busy_button" or "level_intervention_react")
          or "level_intervention_arm"
        row.cast:SetText(L(label))
        if current and not current.spent then summary = summary .. "\n" .. L("level_intervention_ready", UI.LevelInterventionNames(current.targets)) end
      elseif spell.kind == "active" and not S.is_report(spell) then
        local timingKind, remaining
        if UI.GetSpellTimingStatus then timingKind, remaining = UI.GetSpellTimingStatus(list, spell) end
        if timingKind then available = false end
        row.cast:SetText(timingKind == "casting" and L("spell_cast_remaining", remaining)
          or timingKind == "cooldown" and L("spell_cooldown_remaining", remaining)
          or timingKind == "silenced" and L("control_silenced_button", remaining)
          or timingKind == "status" and L("status_blocked_button")
          or timingKind == "unconscious" and L("vitality_unconscious_button")
          or timingKind == "sending" and "..." or L("spell_cast"))
        if (spell.castTurns or 0) > 0 or (spell.cooldownTurns or 0) > 0 then
          summary = L("spell_timing_summary", spell.castTurns, spell.cooldownTurns) .. (summary ~= "" and "\n" .. summary or "")
        end
        if spell.sharedCooldownGroup then summary = L("spell_shared_cooldown_summary", spell.sharedCooldownTurns) .. (summary ~= "" and "\n" .. summary or "") end
        local gates = {}
        for _, gate in ipairs(Core.Resources.requirements(list, spell.id)) do
          local resource = gate.resource
          local key = gate.cost > 0 and "resource_spell_gate_cost" or "resource_spell_gate"
          gates[#gates + 1] = L(key, resource.name, resource.points, gate.need, gate.cost)
          if resource.points < gate.need then available = false end
        end
        if #gates > 0 then
          summary = table.concat(gates, " · ") .. (summary ~= "" and "\n" .. summary or "")
        end
      end
      if S.is_report(spell) then row.cast:SetText(L("spell_cast")) end
      row.summary:SetText(I.escape_chat_message(summary))
      row.icon:SetDesaturated(not available)
      row.cast:SetAlpha(available and 1 or 0.45)
      row.cast:SetEnabled(available)
      row.cast:SetShown(spell.kind == "active")
      row.vigilance:SetShown(vigilance ~= nil and vigilance ~= false and spell.enabled)
      row.copy:SetShown(spell.kind == "active" and not builtin)
      row.edit:SetShown(not builtin)
      row.delete:SetShown(not builtin)
      row.cast:ClearAllPoints()
      if builtin then row.cast:SetPoint("TOPRIGHT", -10, -10)
      else row.cast:SetPoint("RIGHT", row.edit, "LEFT", -6, 0) end
      row.enabled:SetShown(spell.kind == "passive")
      row.enabled:SetChecked(spell.enabled, true)
      row:Show()
    end
  end
  for index = visible + 1, #panel.rows do panel.rows[index]:Hide() end
  panel.content:SetHeight(math.max(100, top))
  panel.empty:SetShown(visible == 0)
  panel.count:SetText(compendium and L("spell_compendium_count", #compendium) or L("spell_count", #list, S.MAX_SPELLS))
  for kind, button in pairs(panel.filters) do W.Button(button, kind == panel.filter) end
end

function P.Build(panel)
  P.panel = panel
  panel.rows, panel.filter, panel.filters = {}, "all", {}
  W.Label(panel, L("module_spells_title"), 14, true):SetPoint("TOPLEFT", 12, -10)
  panel.count = W.Label(panel, "", 10)
  panel.count:SetPoint("TOPLEFT", 86, -13)
  panel.createButton = W.NewButton(panel, L("spell_new"), 150, function() P.OpenEditor() end, true)
  panel.createButton:SetPoint("TOPRIGHT", -12, -6)
  local resources, extra = UI.BuildResourceButtons(panel)
  resources:SetPoint("TOPLEFT", 306, -42)
  extra:SetPoint("RIGHT", panel.createButton, "LEFT", -6, 0)
  for index, kind in ipairs({ "all", "active", "passive", "compendium" }) do
    panel.filters[kind] = W.NewButton(panel, L("spell_filter_" .. kind), kind == "compendium" and 150 or 92, function()
      panel.filter = kind; panel.scroll.scrollBar:SetValue(0); P.Refresh()
    end)
    if kind == "compendium" then panel.filters[kind]:SetPoint("TOP", panel.createButton, "BOTTOM", 0, -8)
    else panel.filters[kind]:SetPoint("TOPLEFT", 12 + (index - 1) * 98, -42) end
  end
  panel.search = input(panel, 240)
  panel.search:SetPoint("TOPRIGHT", -12, -78)
  W.Label(panel, L("modal_search"), 10):SetPoint("RIGHT", panel.search, "LEFT", -8, 0)
  W.Tooltip(panel.search, L("spell_search"))
  panel.search:SetScript("OnTextChanged", function() panel.scroll.scrollBar:SetValue(0); P.Refresh() end)
  panel.scroll, panel.content = W.ScrollArea(panel, -112, 8)
  panel.dropLine = CreateFrame("Frame", nil, panel.scroll)
  panel.dropLine:SetHeight(3)
  panel.dropLine:SetFrameLevel(panel.scroll:GetFrameLevel() + 30)
  panel.dropLine:EnableMouse(false)
  panel.dropLine.texture = panel.dropLine:CreateTexture(nil, "OVERLAY")
  panel.dropLine.texture:SetAllPoints(panel.dropLine)
  panel.dropLine:Hide()
  panel.dragPreview = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  local preview = panel.dragPreview
  preview:SetSize(250, 48)
  preview:SetFrameStrata("TOOLTIP")
  preview:EnableMouse(false)
  W.Panel(preview, true)
  preview.icon = preview:CreateTexture(nil, "ARTWORK")
  preview.icon:SetSize(32, 32)
  preview.icon:SetPoint("LEFT", 8, 0)
  preview.label = W.Label(preview, "", 11, true)
  preview.label:SetPoint("LEFT", preview.icon, "RIGHT", 8, 0)
  preview.label:SetPoint("RIGHT", -8, 0)
  preview.label:SetWordWrap(false)
  preview:Hide()
  panel:HookScript("OnHide", P.CancelDrag)
  panel.empty = W.Label(panel.content, L("spell_empty"), 11)
  panel.empty:SetPoint("TOPLEFT", 12, -16)
  panel.empty:SetPoint("RIGHT", panel.content, "RIGHT", -12, 0)
  StaticPopupDialogs.EASYSANALUNE_DELETE_SPELL = {
    text = L("spell_delete_confirm"), button1 = L("common_delete"), button2 = L("common_cancel"),
    timeout = 0, whileDead = true, hideOnEscape = false, preferredIndex = 3,
    OnAccept = function(self)
      local data = self.data
      if not data or data.owner ~= current_list() or S.is_builtin(data.entry) then return end
      local index = index_of(data.owner, data.entry)
      if index then table.remove(data.owner, index); changed() end
    end,
  }
end
