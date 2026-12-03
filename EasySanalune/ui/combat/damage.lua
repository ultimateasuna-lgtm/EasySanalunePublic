-- Éditeurs des dégâts et des protections utilisés par les fiches et les sorts.

local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, W, D = UI._internals, UI.Widgets, Core.Damage
local L = _G.EasySanaluneLocale.get

local function number_box(parent, width)
  local box = _G.StdUi:SimpleEditBox(parent, width, 24, "")
  W.EditBox(box)
  box:SetMaxLetters(7)
  return box
end

local function checkbox(parent, label, x, y)
  local box = _G.StdUi:Checkbox(parent, label)
  box:SetPoint("TOPLEFT", x, y)
  W.Checkbox(box)
  return box
end

local function modal_frame(name, title, width, height, level, key)
  local modal = I.create_themed_draggable_modal(name, width, height, level, key, true)
  W.CloseButton(modal)
  W.Label(modal, L(title), 14, true):SetPoint("TOPLEFT", 14, -12)

  return modal
end

local function footer(modal, save, withError)
  local button = W.NewButton(modal, L("common_save"), 120, save, true)
  button:SetPoint("BOTTOMRIGHT", -14, 14)
  W.NewButton(modal, L("common_cancel"), 120, function() modal:Hide() end):SetPoint("RIGHT", button, "LEFT", -8, 0)
  if withError then
    modal.error = W.Label(modal, "", 10, true)
    modal.error:SetPoint("BOTTOMLEFT", 14, 48)
    modal.error:SetPoint("RIGHT", modal, "RIGHT", -14, 0)
    modal.error:SetHeight(26)
  end
end

local function put_tags(checks, tags)
  local checked = {}
  for _, tag in ipairs(tags or {}) do checked[tag] = true end
  for tag, box in pairs(checks) do box:SetChecked(checked[tag] or false) end
end

local function read_tags(checks)
  local tags = {}
  for _, tag in ipairs(D.TAGS) do if checks[tag]:GetChecked() then tags[#tags + 1] = tag end end
  return tags
end

function UI.DamageTagButtonText(tags)
  if not tags or #tags == 0 then return L("damage_tags_pick") end
  if #tags == 1 then return L("damage_tags") .. " · " .. L("damage_tag_" .. tags[1]) end
  return L("damage_tags_count", #tags)
end

local function damage_tag_groups()
  local groups = { physique = {}, magique = {} }
  for _, tag in ipairs(D.TAGS) do
    local group = groups[D.family(tag) or "physique"]
    group[#group + 1] = tag
  end
  return groups
end

local tagsModal
function UI.OpenDamageTags(tags, callback)
  if not tagsModal then
    local groups = damage_tag_groups()
    local columns, rowHeight = 4, 26
    local modal = modal_frame("EasySanaluneDamageTags", "damage_tags", 500, 368, 320, "damage_tags")
    local top = 42
    modal.checks = {}
    for _, family in ipairs({ "physique", "magique" }) do
      local group = groups[family]
      local hasProjectile = family == "physique"
      local rowsHeight = math.ceil((#group - (hasProjectile and 1 or 0)) / columns) * rowHeight
      local height = 38 + rowsHeight + (hasProjectile and rowHeight or 0)
      local frame = CreateFrame("Frame", nil, modal, "BackdropTemplate")
      frame:SetPoint("TOPLEFT", 14, -top)
      frame:SetPoint("TOPRIGHT", -14, -top)
      frame:SetHeight(height)
      W.Panel(frame, true)
      W.Label(frame, L("damage_tag_" .. family), 12, true):SetPoint("TOPLEFT", 10, -8)
      for index, tag in ipairs(group) do
        local x = 10 + (index - 1) % columns * 115
        local y = -30 - math.floor((index - 1) / columns) * rowHeight
        if tag == "projectile_distance" then x, y = 10, -30 - rowsHeight end
        modal.checks[tag] = checkbox(frame, L("damage_tag_" .. tag), x, y)
        modal.checks[tag]:SetWidth(tag == "projectile_distance" and 440 or 110)
        if tag == "projectile_distance" then W.Tooltip(modal.checks[tag], L("spell_projectile_hint")) end
      end
      top = top + height + 8
    end
    modal:SetHeight(top + 50)
    footer(modal, function()
      modal:Hide()
      modal.callback(read_tags(modal.checks))
    end)
    tagsModal = modal
  end
  put_tags(tagsModal.checks, tags)
  tagsModal.callback = callback
  tagsModal:Show()
end

function UI.BuildDamageInputs(parent, targetX, selfX, armorX, barrierX, y, labelled)
  local fields = { target = number_box(parent, 74), self = number_box(parent, 74) }
  fields.target:SetPoint("TOPLEFT", targetX, y)
  fields.self:SetPoint("TOPLEFT", selfX, y)
  fields.armor = checkbox(parent, labelled and L("damage_pierce_armor") or "", armorX, y - 3)
  fields.barrier = checkbox(parent, labelled and L("damage_pierce_barrier") or "", barrierX, y - 3)
  fields.armor:SetWidth(labelled and 122 or 24)
  fields.barrier:SetWidth(labelled and 122 or 24)
  return fields
end

function UI.WriteDamageInputs(fields, value)
  fields.target:SetText(value and not value.useText and tostring(value.target) or "")
  fields.self:SetText(value and not value.useText and tostring(value.self) or "")
  fields.armor:SetChecked(value and value.pierceArmor or false)
  fields.barrier:SetChecked(value and value.pierceBarrier or false)
  if fields.durability then
    fields.durability:SetText(value and (value.durability or 0) > 0 and tostring(value.durability) or "")
    fields.barrierDamage:SetText(value and (value.barrier or 0) > 0 and tostring(value.barrier) or "")
  end
end

function UI.ReadDamageInputs(fields, allowText)
  local target, self = Core.Text.trim(fields.target:GetText()), Core.Text.trim(fields.self:GetText())
  local pierceArmor, pierceBarrier = fields.armor:GetChecked() and true or false, fields.barrier:GetChecked() and true or false
  local durability = fields.durability and Core.Text.trim(fields.durability:GetText()) or ""
  local barrier = fields.barrierDamage and Core.Text.trim(fields.barrierDamage:GetText()) or ""
  if fields.componentMode and fields.componentMode:GetChecked() then
    local raw = {}
    for _, row in ipairs(fields.componentRows) do
      raw[#raw + 1] = { amount = Core.Text.trim(row.amount:GetText()), tags = row.tags, nature = row.nature }
    end
    local components, total = D.normalize_components(raw)
    if not components then return nil, false end
    local hit = D.normalize_hit({ target = total, self = self ~= "" and self or 0, components = components,
      durability = durability ~= "" and durability or 0, barrier = barrier ~= "" and barrier or 0,
      pierceArmor = pierceArmor, pierceBarrier = pierceBarrier })
    return hit, hit ~= nil
  end
  if target == "" and self == "" and durability == "" and barrier == "" and not (allowText and (pierceArmor or pierceBarrier)) then return nil, true end
  local hit = D.normalize_hit({ target = target ~= "" and target or 0, self = self ~= "" and self or 0,
    durability = durability ~= "" and durability or 0, barrier = barrier ~= "" and barrier or 0,
    pierceArmor = pierceArmor, pierceBarrier = pierceBarrier, useText = target == "" and self == "" })
  return hit, hit ~= nil
end

function UI.BuildDamageComponents(parent, modal)
  local fields = modal.damage
  local panel = CreateFrame("Frame", nil, parent)
  fields.componentMode = checkbox(panel, L("damage_components_enabled"), 10, -2)
  fields.componentMode:SetWidth(480)
  W.Tooltip(fields.componentMode, L("damage_components_hint"))
  fields.componentRows = {}
  for index = 1, 2 do
    local row = CreateFrame("Frame", nil, panel)
    row:SetPoint("TOPLEFT", 0, -32 - (index - 1) * 33)
    row:SetPoint("RIGHT", panel, "RIGHT", 0, 0); row:SetHeight(30)
    W.Label(row, L("damage_component_number", index), 11):SetPoint("TOPLEFT", 10, -5)
    row.amount = number_box(row, 64); row.amount:SetPoint("TOPLEFT", 86, 0)
    row.natureButton = W.NewButton(row, "", 110, function()
      row.nature = row.nature == "physical" and "magic" or "physical"
      row.natureButton:SetText(L("damage_nature_" .. row.nature))
    end)
    row.natureButton:SetPoint("TOPLEFT", 158, 0)
    row.tagButton = W.NewButton(row, "", 228, function()
      local revision = fields.componentRevision
      UI.OpenDamageTags(row.tags, function(tags)
        if not modal:IsShown() or fields.componentRevision ~= revision then return end
        row.tags = tags; row.tagButton:SetText(UI.DamageTagButtonText(tags))
      end)
    end)
    row.tagButton:SetPoint("TOPLEFT", 276, 0)
    fields.componentRows[index] = row
  end
  local hint = W.Label(panel, L("damage_components_hint"), 10)
  hint:SetPoint("TOPLEFT", 10, -100); hint:SetPoint("RIGHT", panel, "RIGHT", -10, 0); hint:SetHeight(44)
  function fields:UpdateComponents()
    local enabled = self.componentMode:GetChecked() and true or false
    self.target:SetEnabled(not enabled)
    for _, row in ipairs(self.componentRows) do row:SetShown(enabled) end
    hint:SetShown(enabled); panel:SetHeight(enabled and 148 or 30)
  end
  function fields:LoadComponents(value, tags, nature)
    self.componentRevision = (self.componentRevision or 0) + 1
    self.componentMode:SetChecked(value and value.components ~= nil or false, true)
    for index, row in ipairs(self.componentRows) do
      local part = value and value.components and value.components[index]
      row.amount:SetText(tostring(part and part.amount or index == 1 and value and value.target or 0))
      row.tags = D.normalize_tags(part and part.tags or tags or { nature == "physical" and "physique" or "magique" })
      row.nature = part and part.nature or nature
      row.tagButton:SetText(UI.DamageTagButtonText(row.tags))
      row.natureButton:SetText(L("damage_nature_" .. row.nature))
    end
    self:UpdateComponents()
  end
  fields.componentMode.OnValueChanged = function() fields:UpdateComponents(); modal:UpdateExtras() end
  return panel
end

local randModal
function UI.OpenRandDamageEditor(value, callback)
  if not randModal then
    local modal = modal_frame("EasySanaluneRandDamage", "damage_rand_title", 548, 355, 300, "rand_damage")
    W.Label(modal, L("damage_rand_hint"), 11):SetPoint("TOPLEFT", 14, -38)
    modal.tagButton = W.NewButton(modal, "", 255, function()
      UI.OpenDamageTags(modal.tags, function(tags)
        if not modal:IsShown() then return end
        modal.tags = tags
        modal.tagButton:SetText(UI.DamageTagButtonText(tags))
      end)
    end)
    modal.tagButton:SetPoint("TOPLEFT", 14, -62)
    for index, key in ipairs({ "damage_target_amount", "damage_self_amount", "damage_pierce_armor", "damage_pierce_barrier" }) do
      local label = W.Label(modal, L(key), 10, true)
      label:SetPoint("TOPLEFT", 146 + (index - 1) * 98, -105)
    end
    modal.rows = {}
    for index, outcome in ipairs(Core.Support.OUTCOMES) do
      local y = -127 - (index - 1) * 30
      W.Label(modal, L("spell_outcome_" .. outcome), 11):SetPoint("TOPLEFT", 14, y - 5)
      modal.rows[outcome] = UI.BuildDamageInputs(modal, 146, 244, 360, 458, y, false)
    end
    footer(modal, function()
      local hits = {}
      for outcome, fields in pairs(modal.rows) do
        local hit, valid = UI.ReadDamageInputs(fields, false)
        if not valid then modal.error:SetText(L("damage_invalid")); return end
        if D.has_hit(hit) then hits[outcome] = hit end
      end
      if next(hits) and #modal.tags == 0 then modal.error:SetText(L("damage_tags_required")); return end
      local config = D.normalize_rand({ tags = modal.tags, outcomes = hits })
      modal:Hide()
      modal.callback(config)
    end, true)
    modal:HookScript("OnHide", function()
      for _, fields in pairs(modal.rows) do fields.target:ClearFocus(); fields.self:ClearFocus() end
      if tagsModal then tagsModal:Hide() end
    end)
    randModal = modal
  end
  randModal.callback = callback
  randModal.tags = D.normalize_tags(value and value.tags or {}) or {}
  randModal.tagButton:SetText(UI.DamageTagButtonText(randModal.tags))
  for outcome, fields in pairs(randModal.rows) do
    UI.WriteDamageInputs(fields, value and value.outcomes[outcome])
  end
  randModal.error:SetText("")
  randModal:Show()
end

function UI.HideDamageTags()
  if tagsModal then tagsModal:Hide() end
end

function UI.DamageDefensesText(defenses)
  defenses = defenses or D.defenses()
  if defenses.barrier_max > 0 or defenses.rdb_physical > 0 or defenses.rdb_magic > 0 then
    return L("damage_defenses_status", defenses.barrier_current, defenses.barrier_max,
      defenses.rdb_physical, defenses.rdb_magic)
  end
  return L("damage_defenses")
end

function UI.OpenProfileDamageDefenses(onSaved)
  local state = I.getState()
  local list = Core.Spells.get_list(state)
  UI.OpenDamageDefensesEditor(function()
    if Core.Spells.get_list(I.getState()) == list then return list.damageDefenses or {} end
  end, function(defenses)
    list.damageDefenses = defenses
    if UI.RefreshIncantationMetadata then UI.RefreshIncantationMetadata(list) end
    _G.EASY_SANALUNE_SAVED_STATE = state
    if UI.RefreshLocalBarrier then UI.RefreshLocalBarrier() end
    if onSaved then onSaved() end
    if UI.update_reset_button_visibility then UI.update_reset_button_visibility() end
  end)
end

local defensesModal
function UI.OpenDamageDefensesEditor(read, save)
  if not defensesModal then
    local modal = modal_frame("EasySanaluneDamageDefenses", "damage_defenses", 570,
      math.min(610, UIParent:GetHeight() - 32), 300, "damage_defenses")
    local scroll, content = W.ScrollArea(modal, -38, 78)
    modal.scroll, modal.content = scroll, content
    local hint = W.Label(content, L("damage_defenses_hint"), 11)
    hint:SetPoint("TOPLEFT", 8, -4)
    hint:SetPoint("RIGHT", content, "RIGHT", -8, 0)
    hint:SetHeight(46)
    W.Label(content, L("damage_rdb"), 11, true):SetPoint("TOPLEFT", 8, -56)
    modal.rdbCommon = number_box(content, 74)
    modal.rdbCommon:SetPoint("TOPLEFT", 8, -74)
    W.Tooltip(modal.rdbCommon, L("damage_rdb_common_hint"))
    W.Label(content, L("damage_rdb_physical"), 11, true):SetPoint("TOPLEFT", 133, -56)
    modal.rdbPhysical = number_box(content, 74)
    modal.rdbPhysical:SetPoint("TOPLEFT", 133, -74)
    W.Tooltip(modal.rdbPhysical, L("damage_rdb_hint"))
    W.Label(content, L("damage_rdb_magic"), 11, true):SetPoint("TOPLEFT", 258, -56)
    modal.rdbMagic = number_box(content, 74)
    modal.rdbMagic:SetPoint("TOPLEFT", 258, -74)
    W.Tooltip(modal.rdbMagic, L("damage_rdb_hint"))
    W.Label(content, L("damage_barrier_current_max"), 11, true):SetPoint("TOPLEFT", 383, -56)
    modal.barrier = number_box(content, 118)
    modal.barrier:SetMaxLetters(17)
    modal.barrier:SetPoint("TOPLEFT", 383, -74)
    W.Label(content, L("damage_debuff_rank"), 11, true):SetPoint("TOPLEFT", 8, -115)
    modal.debuffHalf = checkbox(content, L("control_demiboss"), 235, -111)
    modal.debuffBoss = checkbox(content, L("control_boss"), 385, -111)
    modal.debuffHalf.OnValueChanged = function(_, value) if value then modal.debuffBoss:SetChecked(false, true) end end
    modal.debuffBoss.OnValueChanged = function(_, value) if value then modal.debuffHalf:SetChecked(false, true) end end
    W.Label(content, L("damage_resistances"), 12, true):SetPoint("TOPLEFT", 8, -149)
    modal.resists, modal.boss, modal.demiboss = {}, {}, {}
    local groups, top = damage_tag_groups(), 172
    for _, family in ipairs({ "physique", "magique" }) do
      local group = groups[family]
      local height = 33 + #group * 31
      local frame = CreateFrame("Frame", nil, content, "BackdropTemplate")
      frame:SetPoint("TOPLEFT", 6, -top)
      frame:SetPoint("TOPRIGHT", -6, -top)
      frame:SetHeight(height)
      W.Panel(frame, true)
      W.Label(frame, L("damage_tag_" .. family), 12, true):SetPoint("TOPLEFT", 10, -8)
      W.Label(frame, "RD", 11, true):SetPoint("TOPLEFT", 149, -8)
      for index, tag in ipairs(group) do
        local y = -28 - (index - 1) * 31
        local label = W.Label(frame, L("damage_tag_" .. tag), 11)
        label:SetPoint("TOPLEFT", 10, y - 2); label:SetWidth(124); label:SetHeight(28); label:SetWordWrap(true)
        modal.resists[tag] = number_box(frame, 74)
        modal.resists[tag]:SetMaxLetters(8)
        modal.resists[tag]:SetPoint("TOPLEFT", 139, y)
        W.Tooltip(modal.resists[tag], L("control_rd_hint"))
        modal.boss[tag] = checkbox(frame, L("control_boss"), 239, y - 1)
        modal.demiboss[tag] = checkbox(frame, L("control_demiboss"), 349, y - 1)
        modal.boss[tag]:SetWidth(100)
        modal.demiboss[tag]:SetWidth(150)
        modal.boss[tag].OnValueChanged = function(_, value) if value then modal.demiboss[tag]:SetChecked(false) end end
        modal.demiboss[tag].OnValueChanged = function(_, value) if value then modal.boss[tag]:SetChecked(false) end end
      end
      top = top + height + 8
    end
    content:SetHeight(top)
    footer(modal, function()
      local raw = Core.Text.trim(modal.barrier:GetText())
      local current, maximum = raw:match("^(%d+)%s*/%s*(%d+)$")
      if not current and raw:match("^%d+$") then current, maximum = raw, raw end
      current, maximum = D.amount(current), D.amount(maximum)
      local common = D.amount(Core.Text.trim(modal.rdbCommon:GetText()))
      local physical = D.amount(Core.Text.trim(modal.rdbPhysical:GetText()))
      local magic = D.amount(Core.Text.trim(modal.rdbMagic:GetText()))
      if not common or not physical or not magic or not current or not maximum or current > maximum then
        modal.error:SetText(L("damage_invalid")); return
      end
      local resists, ranks = {}, {}
      for tag, box in pairs(modal.resists) do
        local text = Core.Text.trim(box:GetText())
        local amount = D.reduction(text == "" and 0 or text)
        if not amount then modal.error:SetText(L("control_rd_invalid")); return end
        resists[tag] = amount
        ranks[tag] = modal.boss[tag]:GetChecked() and 3 or modal.demiboss[tag]:GetChecked() and 2 or nil
      end
      local latest = modal.read()
      if not latest then modal:Hide(); I.l_print("spell_target_changed"); return end
      if raw == modal.originalBarrier then current = math.min(D.defenses(latest).barrier_current, maximum) end
      local debuffRank = modal.debuffBoss:GetChecked() and 3 or modal.debuffHalf:GetChecked() and 2 or nil
      modal.save(D.defenses({ rdb_common = common, rdb_physical = physical, rdb_magic = magic, barrier_current = current, barrier_max = maximum,
        resists = resists, bossRanks = ranks, debuffRank = debuffRank }))
      modal:Hide()
    end, true)
    modal:HookScript("OnHide", function()
      modal.rdbCommon:ClearFocus()
      modal.rdbPhysical:ClearFocus(); modal.rdbMagic:ClearFocus(); modal.barrier:ClearFocus()
      for _, box in pairs(modal.resists) do box:ClearFocus() end
    end)
    defensesModal = modal
  end
  local defenses = D.defenses(read())
  defensesModal.read, defensesModal.save = read, save
  defensesModal.originalBarrier = string.format("%d/%d", defenses.barrier_current, defenses.barrier_max)
  defensesModal.barrier:SetText(defensesModal.originalBarrier)
  defensesModal.rdbCommon:SetText(tostring(defenses.rdb_common))
  defensesModal.rdbPhysical:SetText(tostring(defenses.rdb_physical))
  defensesModal.rdbMagic:SetText(tostring(defenses.rdb_magic))
  defensesModal.debuffHalf:SetChecked(defenses.debuffRank == 2, true)
  defensesModal.debuffBoss:SetChecked(defenses.debuffRank == 3, true)
  for tag, box in pairs(defensesModal.resists) do box:SetText(defenses.resists[tag] and tostring(defenses.resists[tag]) or "") end
  for tag, box in pairs(defensesModal.boss) do
    box:SetChecked(defenses.bossRanks[tag] == 3)
    defensesModal.demiboss[tag]:SetChecked(defenses.bossRanks[tag] == 2)
  end
  defensesModal.scroll.scrollBar:SetValue(0)
  defensesModal.error:SetText("")
  defensesModal:Show()
end
