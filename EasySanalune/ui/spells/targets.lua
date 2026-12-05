local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, W, A, S = UI._internals, UI.Widgets, Core.SpellActions, Core.Spells
local L = _G.EasySanaluneLocale.get

local function open_spell_target_mode_picker(selected, callback)
  local modal = UI.SPELL_TARGET_MODE_PICKER
  if not modal then
    modal = I.create_themed_draggable_modal("EasySanaluneSpellTargetModes", 420, 370, 300, "spell_target_modes", true)
    W.Label(modal, L("spell_target_title"), 14, true):SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(modal)
    local scroll, content = W.ScrollArea(modal, -40, 10)
    modal.scroll = scroll
    modal.buttons = {}
    for index, mode in ipairs(A.TARGET_MODES) do
      local button = W.NewButton(content, L("spell_target_" .. mode), 360, function()
        modal:Hide(); modal.callback(mode)
      end)
      button:SetPoint("TOPLEFT", 4, -(index - 1) * 33)
      button:SetPoint("RIGHT", content, "RIGHT", -4, 0)
      modal.buttons[mode] = button
    end

    content:SetHeight(#A.TARGET_MODES * 33)
    UI.SPELL_TARGET_MODE_PICKER = modal
  end
  modal.callback = callback
  for mode, button in pairs(modal.buttons) do W.Button(button, selected == mode) end
  modal.scroll.scrollBar:SetValue(0)
  I.apply_modal_position(modal, "spell_target_modes"); modal:Show()
end

function UI.RefreshSpellRangeLabels()
  local modal = UI.SPELL_RANGE_PICKER
  if modal then
    for _, range in ipairs(S.RANGES) do modal.buttons[range]:SetText(UI.GetSpellRangeLabel(range)) end
  end
  local editor = UI.SPELL_EDITOR
  if editor and editor:IsShown() then editor:RefreshRangeLabel() end
end

function UI.OpenSpellRangePicker(flexibleOnly, selected, callback)
  if not UI.SPELL_RANGE_PICKER then
    local options = {}
    for _, range in ipairs(S.RANGES) do options[#options + 1] = { value = range, labelKey = "spell_range_" .. range } end
    options[#options + 1] = { value = "unset", labelKey = "spell_range_unset" }
    UI.SPELL_RANGE_PICKER = W.ChoiceModal("EasySanaluneSpellRange", L("spell_range_title"), "spell_range", options)
  end
  UI.RefreshSpellRangeLabels()
  UI.SPELL_RANGE_PICKER:Choose(selected or "unset", function(range)
    callback(S.RANGE_PERCENT[range] and range or nil)
  end, flexibleOnly and { close = true, short = true } or nil)
end

function UI.ChooseSpellTargets(spell, callback)
  local mode = spell.targetMode
  if mode == "none" then callback({}); return true end
  local candidates, errorKey = UI.GetSpellTargetCandidates(mode, UnitName("player"))
  if not candidates or #candidates == 0 then I.l_print(errorKey or "spell_target_empty"); return false end
  if A.is_personal(mode) then callback(candidates); return true
  elseif mode == "asterism_balance" then
    return UI.OpenSpellTargetPicker(L("asterism_balance_picker"), candidates, callback, 1, true)
  elseif A.ASTERISM_AREAS[mode] then
    local inRange, index = {}, 1
    local combat = UI.GetCombatState()
    local phase = { combatId = tostring(combat.combatId or ""), round = combat.round, side = combat.side }
    local function collect()
      while candidates[index] do
        local target = candidates[index]
        index = index + 1
        local checked = UI.CheckSpellRanges(spell, { target }, nil, function(ok)
          if not UI.SpellPhaseMatches(phase) then return end
          if ok then inRange[#inRange + 1] = target end
          collect()
        end, true)
        if checked == nil then return end
        if checked then inRange[#inRange + 1] = target end
      end
      if #inRange == 0 then I.l_print("spell_range_no_targets")
      elseif #inRange > A.MAX_TARGETS then I.l_print("spell_target_limit", A.MAX_TARGETS)
      else callback(inRange) end
    end
    collect()
    return true
  elseif mode == "ally" or mode == "asterism_tower" then
    local guid = UnitGUID("target")
    if guid then
      for _, candidate in ipairs(candidates) do
        if candidate.kind == "player" and candidate.id == guid then
          callback({ candidate })
          return true
        end
      end
    end
    if mode == "asterism_tower" then I.l_print("asterism_target_ally"); return false end
  elseif mode == "enemy" or mode == "asterism_arrow" then
    local target = UI.GetTargetedSpellMob()
    if target then
      callback({ target })
      return true
    elseif spell.range or mode == "asterism_arrow" then I.l_print("mj_npc_attack_target_required"); return false end
  end
  if spell.range and (mode == "ally" or mode:find("^random_")) then
    local inRange = {}
    for _, target in ipairs(candidates) do
      local ok, reason, source, unit = UI.CheckSpellRange(spell, target, nil, true)
      if ok or reason == "unknown" and source and unit then inRange[#inRange + 1] = target end
    end
    if #inRange == 0 then I.l_print("spell_range_no_targets"); return false end
    candidates = inRange
  end
  if #candidates > A.MAX_TARGETS then I.l_print("spell_target_limit", A.MAX_TARGETS); return false end
  if mode == "all_allies" or mode == "all_enemies" or mode == "everyone" then callback(candidates); return true end
  if mode:find("^random_") then
    if UI.pendingRand and GetTime() - (UI.pendingRand.time or 0) <= 8 then I.l_print("spell_follow_busy"); return false end
    UI.pendingRand = { time = GetTime(), min = 1, max = #candidates, onRolled = function(roll)
      local target = candidates[roll]
      if target then
        I.l_print("spell_target_random_result", I.escape_chat_message(target.name), roll, #candidates)
        callback({ target })
      end
    end }
    I.l_print("spell_target_random_roll", #candidates)
    RandomRoll(1, #candidates)
    return true
  end
  return UI.OpenSpellTargetPicker(L("spell_target_cast_title", I.escape_chat_message(spell.name)), candidates, callback)
end

function UI.OpenSpellTargetingEditor(value, callback, legacyMode)
  local modal = UI.SPELL_TARGETING_EDITOR
  if not modal then
    modal = I.create_themed_draggable_modal("EasySanaluneSpellTargeting", 380, 260, 280, "spell_targeting", true)
    W.Label(modal, L("spell_target_title"), 14, true):SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(modal)
    local function selector(field, options, y)
      local button = W.NewButton(modal, "", 350, function()
        if not modal.pickers[field] then
          local items = {}
          for _, option in ipairs(options) do
            items[#items + 1] = { value = option, labelKey = "spell_targeting_" .. option }
          end
          modal.pickers[field] = W.ChoiceModal("EasySanaluneSpellTargeting" .. field, L("spell_target_title"), "spell_targeting_" .. field, items)
        end
        modal.pickers[field]:Choose(modal.draft[field], function(selected)
          modal.draft[field] = selected
          modal:Refresh()
        end)
      end)
      button:SetPoint("TOPLEFT", 14, y)
      return button
    end
    modal.pickers, modal.parameters = {}, {}
    modal.shape = selector("shape", A.TARGET_SHAPES, -40)
    modal.filter = selector("filter", A.TARGET_FILTERS, -72)
    modal.center = selector("center", { "center_self", "center_target" }, -104)
    for _, parameter in ipairs({ "diameter", "length", "width", "angle", "count", "jump" }) do
      local row = CreateFrame("Frame", nil, modal)
      row:SetSize(350, 28)
      W.Label(row, L("spell_targeting_" .. parameter), 11):SetPoint("LEFT", 0, 0)
      row.input = _G.StdUi:SimpleEditBox(row, 74, 24, "")
      W.EditBox(row.input)
      row.input:SetPoint("RIGHT", 0, 0)
      row.input:SetAutoFocus(false)
      row.input:SetMaxLetters(3)
      modal.parameters[parameter] = row
    end
    modal.errorText = W.Label(modal, "", 11)
    modal.errorText:SetPoint("BOTTOMLEFT", 14, 44)
    W.NewButton(modal, L("common_save"), 115, function()
      local draft = modal.draft
      local values = { shape = draft.shape, filter = draft.filter, center = draft.center == "center_target" and "target" or "self" }
      for _, parameter in ipairs(A.TARGET_PARAMETERS[draft.shape]) do values[parameter] = modal.parameters[parameter].input:GetText() end
      local targeting = A.normalize_targeting(values)
      if not targeting then modal.errorText:SetText(L("spell_targeting_invalid")); return end
      modal:Hide(); modal.callback(targeting)
    end, true):SetPoint("BOTTOMRIGHT", -14, 12)
    modal.legacy = W.NewButton(modal, L("spell_targeting_legacy"), 180, function()
      if modal.legacyMode then
        open_spell_target_mode_picker(not modal.configured and modal.legacyMode, function(mode)
          modal:Hide(); modal.callback(nil, mode)
        end)
      else
        modal:Hide(); modal.callback(nil)
      end
    end)
    modal.legacy:SetPoint("BOTTOMLEFT", 14, 12)
    function modal:Refresh()
      local draft = self.draft
      self.shape:SetText(L("spell_targeting_" .. draft.shape))
      self.filter:SetText(L("spell_targeting_" .. draft.filter))
      self.center:SetText(L("spell_targeting_" .. draft.center))
      self.center:SetShown(draft.shape == "circle")
      for _, row in pairs(self.parameters) do row:Hide() end
      local y = draft.shape == "circle" and 138 or 106
      for _, parameter in ipairs(A.TARGET_PARAMETERS[draft.shape]) do
        local row = self.parameters[parameter]
        row:SetPoint("TOPLEFT", 14, -y); row:Show(); y = y + 30
      end
      self:SetHeight(y + 64)
      self.errorText:SetText("")
    end
    modal:HookScript("OnHide", function()
      for _, row in pairs(modal.parameters) do row.input:ClearFocus() end
      for _, picker in pairs(modal.pickers) do picker:Hide() end
      if UI.SPELL_TARGET_MODE_PICKER then UI.SPELL_TARGET_MODE_PICKER:Hide() end
    end)
    UI.SPELL_TARGETING_EDITOR = modal
  end
  modal.legacyMode, modal.configured = legacyMode, value ~= nil
  modal.legacy:SetShown(legacyMode ~= nil or value ~= nil)
  modal.legacy:SetText(L(legacyMode and "spell_targeting_legacy_options" or "spell_targeting_legacy"))
  value = value or {}
  modal.draft = { shape = value.shape or "single", filter = value.filter or "enemies",
    center = value.center == "target" and "center_target" or "center_self" }
  for parameter, fallback in pairs({ diameter = 10, length = 10, width = 3, angle = 90, count = 3, jump = 5 }) do
    modal.parameters[parameter].input:SetText(tostring(value[parameter] or fallback))
  end
  modal.callback = callback
  modal:Refresh()
  I.apply_modal_position(modal, "spell_targeting"); modal:Show()
end

local function key(target) return target.kind .. ":" .. target.id end

function UI.ChooseConfiguredSpellTargets(spell, caster, casterMob, callback)
  local targeting = spell.targeting
  local pool, errorKey = UI.GetConfiguredSpellCandidates(targeting, caster, casterMob)
  if not pool or #pool == 0 then
    I.l_print(errorKey or (A.is_area(targeting) and "spell_area_no_detected" or "spell_target_empty"))
    return false
  end
  local shape, limit = targeting.shape, A.target_limit(targeting)
  local title = L("spell_target_cast_title", I.escape_chat_message(spell.name))
  local combat = UI.GetCombatState()
  local phase = { combatId = tostring(combat.combatId or ""), round = combat.round, side = combat.side,
    peaceful = not combat.active, epoch = UI.GetPeacefulSpellEpoch() }
  local function confirm(targets, center)
    if not UI.SpellPhaseMatches(phase) then I.l_print("spell_target_changed"); return end
    spell.castTargets, spell.castCenter = targets, center
    if not UI.ValidateConfiguredSpellTargets(spell, caster, casterMob) then I.l_print("spell_target_changed"); return end
    for _, target in ipairs(spell.castTargets) do
      if target.kind == "player" and not UI.SupportsConfiguredSpellTargets(target.name) then
        I.l_print("spell_targeting_update"); return
      end
    end
    local function checked(ok)
      if ok and UI.SpellPhaseMatches(phase) then callback(spell.castTargets, spell.castCenter) end
    end
    local result = UI.CheckSpellRanges(spell, UI.GetConfiguredSpellRangeTargets(spell), casterMob, checked)
    if result ~= nil then checked(result) end
  end
  if shape == "single" or shape == "multiple" then
    local choices = {}
    for _, target in ipairs(pool) do
      local ok, reason = UI.CheckSpellRange(spell, target, casterMob, true)
      if ok or reason == "unknown" then choices[#choices + 1] = target end
    end
    if #choices == 0 then I.l_print("spell_range_no_targets"); return false end
    return UI.OpenSpellTargetPicker(title, choices, confirm, 1, nil, { maximum = limit })
  end

  local function measure(center)
    UI.MeasureConfiguredSpellTargets(pool, casterMob, function(positions, origin, facing, fallback)
      if center then origin = positions[key(center)] end
      local alternateOrigin = center and fallback.positions[key(center)] or not center and fallback.origin
      local function between(first, second)
        local a, b = positions[key(first)], positions[key(second)]
        if A.different_target_space(a, b) then return nil, true end
        local distance = A.target_distance(a, b)
        if distance then return distance end
        a, b = fallback.positions[key(first)], fallback.positions[key(second)]
        return A.target_distance(a, b), A.different_target_space(a, b)
      end
      local detected, possible, unmeasured, missing = {}, {}, {}, false
      if shape == "chain" then
        detected[1], possible[1] = center, center
        local used = { [key(center)] = true }
        for _, target in ipairs(pool) do
          if target ~= center then
            local distance, elsewhere = between(center, target)
            if not elsewhere then possible[#possible + 1] = target end
            if not distance and not elsewhere then missing = true end
          end
        end
        while #detected < limit do
          local nearest, minimum
          local previous = detected[#detected]
          for _, target in ipairs(pool) do
            if not used[key(target)] then
              local distance, elsewhere = between(previous, target)
              if not distance and not elsewhere then missing = true end
              if distance and distance <= targeting.jump and (not minimum or distance < minimum) then
                nearest, minimum = target, distance
              end
            end
          end
          if not nearest then break end
          detected[#detected + 1], used[key(nearest)] = nearest, true
        end
      else
        for _, target in ipairs(pool) do
          local inside = A.in_area(targeting, origin, positions[key(target)], facing)
          if inside == nil then
            inside = A.in_area(targeting, alternateOrigin, fallback.positions[key(target)], fallback.facing)
          end
          if inside == nil then inside = A.area_from_distance(targeting, fallback.distances[key(target)]) end
          if inside then detected[#detected + 1] = target end
          if inside == nil then
            local id = key(target)
            local reason = fallback.replies[id] or "spell_measure_empty"
            if positions[id] or fallback.positions[id] then
              reason = "spell_measure_frame"
              if not origin and not alternateOrigin then reason = "spell_measure_origin"
              elseif (shape == "cone" or shape == "line") and not facing and not fallback.facing then
                reason = "spell_measure_facing"
              end
            end
            unmeasured[#unmeasured + 1] = I.escape_chat_message(target.name) .. " (" .. L(reason) .. ")"
          end
        end
        if #unmeasured > 0 then I.l_print("spell_target_unmeasured", table.concat(unmeasured, ", ")) end
        if #detected == 0 then I.l_print("spell_area_no_detected"); return end
        if #detected > limit then I.l_print("spell_target_limit", limit); return end
        confirm(detected, center)
        return
      end
      if #possible == 0 then I.l_print("spell_target_empty"); return end
      if #detected > limit then I.l_print("spell_target_limit", limit); return end
      local function selected(targets)
        for index = 2, #targets do
          local distance, elsewhere = between(targets[index - 1], targets[index])
          if elsewhere or distance and distance > targeting.jump then
            I.l_print("spell_chain_jump_invalid"); return
          end
        end
        confirm(targets, center)
      end
      local manual = missing and #possible > #detected
      UI.OpenSpellTargetPicker(L(manual and "spell_target_manual" or "spell_target_confirm_list"), manual and possible or detected,
        selected, 1, nil, { maximum = limit, preset = detected, locked = not manual, first = center })
    end, shape == "cone" or shape == "line", center)
  end

  if shape == "chain" or shape == "circle" and targeting.center == "target" then
    return UI.OpenSpellTargetPicker(L("spell_target_center"), pool, function(targets)
      local center = targets[1]
      local function checked(ok) if ok and UI.SpellPhaseMatches(phase) then measure(center) end end
      local result = UI.CheckSpellRanges(spell, targets, casterMob, checked)
      if result ~= nil then checked(result) end
    end)
  end
  measure()
  return true
end

function UI.OpenSpellTargetPicker(title, candidates, callback, required, onePerCamp, options)
  local modal = UI.SPELL_TARGET_PICKER
  if not modal then
    modal = I.create_themed_draggable_modal("EasySanaluneSpellTargetPicker", 430, 420, 280, "spell_target_picker", true)
    modal.title = W.Label(modal, "", 14, true)
    modal.title:SetPoint("TOPLEFT", 14, -12); modal.title:SetWidth(370)
    W.CloseButton(modal)
    modal.search = _G.StdUi:SimpleEditBox(modal, 398, 24, "")
    modal.search:SetPoint("TOPLEFT", 14, -44); W.EditBox(modal.search)
    W.Tooltip(modal.search, L("spell_target_search"))
    modal.scroll, modal.content = W.ScrollArea(modal, -80, 14)
    modal.confirm = W.NewButton(modal, L("common_confirm"), 110, function()
      local targets = {}
      for _, target in ipairs(modal.candidates) do
        if modal.onePerCamp and modal.selected[target.kind] == target or not modal.onePerCamp and modal.selected[target.id] then
          targets[#targets + 1] = target
        end
      end
      if modal.options then
        targets = modal.ordered
        if #targets < modal.required or #targets > modal.options.maximum then return end
      elseif modal.onePerCamp and #targets == 0 or not modal.onePerCamp and #targets ~= modal.required then return end
      modal:Hide()
      modal.callback(targets)
    end, true)
    modal.confirm:SetPoint("BOTTOMRIGHT", -14, 12)
    modal.rows = {}
    modal.empty = W.Label(modal.content, L("spell_target_empty"), 11)
    modal.empty:SetPoint("TOPLEFT", 10, -8); modal.empty:SetWidth(360)
    function modal:Refresh()
      local query, count = string.lower(self.search:GetText()), 0
      for _, target in ipairs(self.candidates or {}) do
        if query == "" or string.find(string.lower(target.name), query, 1, true) then
          count = count + 1
          local row = self.rows[count]
          if not row then
            row = W.NewButton(self.content, "", 380, function(button)
              local choice = button.spellTarget
              if self.options then
                if self.options.locked or choice == self.options.first then return end
                if self.selected[choice.id] then
                  for index, selected in ipairs(self.ordered) do
                    if selected == choice then table.remove(self.ordered, index); break end
                  end
                  self.selected[choice.id] = nil
                elseif #self.ordered < self.options.maximum then
                  self.ordered[#self.ordered + 1], self.selected[choice.id] = choice, true
                end
                self.selectionCount = #self.ordered
                self:Refresh()
              elseif self.onePerCamp then
                local previous = self.selected[choice.kind]
                if previous == choice then
                  self.selected[choice.kind], self.selectionCount = nil, self.selectionCount - 1
                else
                  self.selected[choice.kind] = choice
                  if not previous then self.selectionCount = self.selectionCount + 1 end
                end
                self:Refresh()
              elseif self.required then
                if self.selected[choice.id] then
                  self.selected[choice.id], self.selectionCount = nil, self.selectionCount - 1
                elseif self.selectionCount < self.required then
                  self.selected[choice.id], self.selectionCount = true, self.selectionCount + 1
                end
                self:Refresh()
              else
                self:Hide(); self.callback({ choice })
              end
            end)
            row:SetPoint("TOPLEFT", 4, -4 - (count - 1) * 32)
            row:SetPoint("RIGHT", self.content, "RIGHT", -6, 0)
            self.rows[count] = row
          end
          row.spellTarget = target
          W.Button(row, self.onePerCamp and self.selected[target.kind] == target or self.selected[target.id] == true)
          local name = I.escape_chat_message(target.name)
          if self.onePerCamp then name = L(target.kind == "mob" and "asterism_balance_mob" or "asterism_balance_ally", name, target.id) end
          if self.options and self.options.first and self.selected[target.id] then
            for index, chosen in ipairs(self.ordered) do
              if chosen == target then name = string.format("%d. %s", index, name); break end
            end
          end
          row:SetEnabled(not self.options or not self.options.locked and target ~= self.options.first)
          row:SetText(name); row:Show()
        end
      end
      for index = count + 1, #self.rows do self.rows[index]:Hide() end
      self.empty:SetShown(count == 0)
      self.content:SetHeight(math.max(40, count * 32 + 8))
      self.confirm:SetEnabled(self.required ~= nil and (self.selectionCount == self.required or self.options and self.selectionCount >= self.required
        or self.onePerCamp and self.selectionCount > 0))
    end
    modal.search:SetScript("OnTextChanged", function() modal.scroll.scrollBar:SetValue(0); modal:Refresh() end)
    modal:HookScript("OnHide", function() modal.search:ClearFocus() end)

    UI.SPELL_TARGET_PICKER = modal
  end
  modal.candidates, modal.callback = candidates, callback
  modal.required, modal.selected, modal.selectionCount = required, {}, 0
  modal.onePerCamp, modal.options, modal.ordered = onePerCamp, options, {}
  for _, target in ipairs(options and options.preset or {}) do
    modal.ordered[#modal.ordered + 1], modal.selected[target.id] = target, true
  end
  modal.selectionCount = #modal.ordered
  modal.confirm:SetShown(required ~= nil)
  modal.scroll:SetPoint("BOTTOMRIGHT", modal, "BOTTOMRIGHT", -8, required and 49 or 14)
  modal.title:SetText(title)
  modal.search:SetText(""); modal.scroll.scrollBar:SetValue(0); modal:Refresh()
  I.apply_modal_position(modal, "spell_target_picker"); modal:Show()
  return true
end
