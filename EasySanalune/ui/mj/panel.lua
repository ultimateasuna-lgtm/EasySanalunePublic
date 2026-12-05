------------------------------------------------------------
-- Fiches de mobs, commandes de combat et demandes reçues par le MJ.
------------------------------------------------------------

local UI = _G.EasySanaluneUI
if not UI then return end

local INTERNALS = UI._internals or {}
---@type EasySanaluneCore|nil
local Core = rawget(_G, "EasySanaluneCore")
local Text = (Core and Core.Text) or {}
local MJLogic = Core and Core.MJ or nil
local Protocol = Core and Core.Protocol or nil
local ADDON_CHANNEL = (Protocol and Protocol.CHANNEL) or "easysanalune2"
local mjFrame = nil
local CloseMobDropdown
local OpenMobDropdown

local L_get = INTERNALS.l_get
local L_print = INTERNALS.l_print

---@return EasySanaluneState|nil
local get_state = INTERNALS.getState
---@return any
local get_stdui = INTERNALS.getStdUi
local apply_panel_theme = INTERNALS.apply_panel_theme
local apply_button_theme = INTERNALS.apply_button_theme
local apply_checkbox_theme = INTERNALS.apply_checkbox_theme
local apply_editbox_theme = INTERNALS.apply_editbox_theme
local apply_scrollbar_theme = INTERNALS.apply_scrollbar_theme
local local_display_name = INTERNALS.local_display_name
local get_display_name_for = INTERNALS.get_display_name_for
local style_font_string = INTERNALS.style_font_string
local make_modal_draggable = INTERNALS.make_modal_draggable
local apply_modal_position = INTERNALS.apply_modal_position
local create_close_button = INTERNALS.create_close_button
local parse_command = Core.parse_command

------------------------------------------------------------
-- Sélection des mobs et préparation des jets
------------------------------------------------------------
local next_mob_id = MJLogic.next_mob_id

local trim = Text.trim

local normalize_armor_type = Core.normalize_armor_type

local player_name_key = Text.player_name_key

local player_names_equal = Text.player_names_equal

local function collect_group_player_names()
  local names = {}
  local seen = {}
  local playerKey = player_name_key(UnitName("player") or "")

  local function add_name(n)
    local name = trim(n)
    if name == "" then
      return
    end
    local key = string.lower(name)
    if playerKey ~= "" and player_name_key(name) == playerKey then
      return
    end
    if seen[key] then
      return
    end
    seen[key] = true
    names[#names + 1] = name
  end

  if IsInRaid() then
    for i = 1, (GetNumGroupMembers() or 0) do
      local unit = "raid" .. tostring(i)
      if UnitExists(unit) and UnitIsConnected(unit) then
        add_name(UnitName(unit))
      end
    end
  elseif IsInGroup() then
    add_name(UnitName("player"))
    for i = 1, (GetNumSubgroupMembers() or 0) do
      local unit = "party" .. tostring(i)
      if UnitExists(unit) and UnitIsConnected(unit) then
        add_name(UnitName(unit))
      end
    end
  else
    add_name(UnitName("player"))
  end

  return names
end

local function resolve_player_name(inputName, state)
  local typed = trim(inputName)
  if typed == "" then
    return ""
  end
  local typedKey = player_name_key(typed)
  if typedKey == "" then
    return typed
  end

  local candidates = collect_group_player_names()
  if state and type(state.mj_player_targets) == "table" then
    for i = 1, #state.mj_player_targets do
      candidates[#candidates + 1] = state.mj_player_targets[i]
    end
  end

  for i = 1, #candidates do
    local candidate = trim(candidates[i])
    if candidate ~= "" and player_name_key(candidate) == typedKey then
      return candidate
    end
  end

  return typed
end

local function clear_widget_rows(rows)
  if type(rows) ~= "table" then
    return
  end
  for i = 1, #rows do
    local row = rows[i]
    if row then
      row:Hide()
      row:SetParent(nil)
    end
  end
end

local function format_session_time(secondsValue)
  local total = math.max(0, math.floor(tonumber(secondsValue) or 0))
  local hours = math.floor(total / 3600)
  local minutes = math.floor((total % 3600) / 60)
  local seconds = total % 60
  return string.format("%02d:%02d:%02d", hours, minutes, seconds)
end

local function build_history_entry_text(entry)
  if type(entry) ~= "table" then
    return ""
  end

  local prefix = string.format("[%s]", format_session_time(entry.timestamp))
  if entry.kind == "rand_request" then
    return string.format(
      L_get("mj_history_player_attack"),
      prefix,
      tostring(entry.actor or "?"),
      tostring(entry.randName or "?"),
      tonumber(entry.min) or 0,
      tonumber(entry.max) or 0,
      tostring(entry.mobName or "") ~= "" and L_get("mj_history_against", tostring(entry.mobName)) or "",
      entry.isBehindAttack and (" | " .. L_get("mj_attack_back")) or ""
    )
  end

  if entry.kind == "mj_attack_request" then
    return string.format(
      L_get("mj_history_mob_attack"),
      prefix,
      tostring(entry.mobName or entry.actor or "Mob"),
      tostring(entry.target or "?"),
      tostring(entry.attackType or "ATK_PHY"),
      tonumber(entry.min) or 0,
      tonumber(entry.max) or 0,
      entry.isBehindAttack and (" | " .. L_get("mj_attack_back")) or ""
    )
  end

  if entry.kind == "mj_resolution" then
    return string.format(
      L_get("mj_history_resolution"),
      prefix,
      tostring(entry.resultText or "")
    )
  end

  if entry.kind == "mj_attack_result" then
    return string.format(
      L_get("mj_history_defense_result"),
      prefix,
      tostring(entry.resultText or "")
    )
  end

  return prefix .. " " .. tostring(entry.resultText or entry.kind or "Action")
end

local function build_combat_history_entry_text(entry)
  if type(entry) ~= "table" then
    return ""
  end

  local prefix = string.format("[%s]", format_session_time(entry.timestamp))
  local text = tostring(entry.text or "")
  if text ~= "" then
    return string.format("%s %s", prefix, text)
  end
  return string.format("%s %s", prefix, tostring(entry.kind or "combat"))
end

local function sanitize_mj_player_targets(state)
  if type(state) ~= "table" then
    return nil
  end
  if type(state.mj_player_targets) ~= "table" then
    state.mj_player_targets = {}
  end

  local cleanTargets = {}
  local seenTargets = {}
  for i = 1, #state.mj_player_targets do
    local name = trim(state.mj_player_targets[i])
    if name ~= "" then
      local key = player_name_key(name)
      if not seenTargets[key] then
        seenTargets[key] = true
        cleanTargets[#cleanTargets + 1] = name
      end
    end
  end

  state.mj_player_targets = cleanTargets
  return cleanTargets
end

local function sanitize_mj_selected_target(state, cleanTargets)
  if type(state) ~= "table" then
    return nil
  end
  local targets = cleanTargets or state.mj_player_targets or {}
  ---@type string|nil
  local selected = trim(state.mj_selected_target)

  if selected ~= "" then
    local found = false
    for i = 1, #targets do
      if player_names_equal(targets[i], selected) then
        found = true
        selected = targets[i]
        break
      end
    end
    if not found then
      selected = ""
    end
  end

  if selected == "" then
    selected = targets[1] or nil
  end

  state.mj_selected_target = selected
  return selected
end

local DEFAULT_CRIT_THRESHOLD = 70
local DEFAULT_MJ_DODGE_BACK_PERCENT = 50
local DEFAULT_MJ_HIT_POINTS = 5
local DEFAULT_MJ_ARMOR_TYPE = "nue"
local DEFAULT_MJ_DURABILITY_MAX = 5
local MJ_ARMOR_TYPE_OPTIONS = {
  { value = "nue", labelKey = "ui_armor_type_nue" },
  { value = "legere", labelKey = "ui_armor_type_light" },
  { value = "intermediaire", labelKey = "ui_armor_type_medium" },
  { value = "lourde", labelKey = "ui_armor_type_heavy" },
  { value = "special", labelKey = "ui_armor_type_special" },
}
local normalize_survival_data = Core.normalize_survival_data
local get_survival_snapshot = Core.get_survival_snapshot
local format_durability_text = Core.format_durability_text
local parse_durability_input = Core.parse_durability_input

local deserialize_profile = MJLogic.deserialize_profile

local function import_as_mob(parsed)
  local STATE = get_state()
  if not parsed or not STATE then
    return nil
  end
  if not MJLogic or not MJLogic.import_parsed_profile_as_mob then
    return nil
  end
  local newId = MJLogic.import_parsed_profile_as_mob(
    STATE,
    parsed,
    L_get("mj_imported_mob_name"),
    L_get("mj_imported_mob_notes")
  )
  if not newId then
    return nil
  end
  _G.EASY_SANALUNE_SAVED_STATE = STATE
  return newId
end

------------------------------------------------------------
-- Jet de défense du mob et résolution de l’attaque
------------------------------------------------------------
local function can_use_mob_defense(request, randType)
  if not request then return false end
  local protection = request.mobProtection and request.mobProtection.protection
  if protection == "semi" or protection == "standard" and randType == "DODGE" then return false end
  local defending = get_state().mj_mobs[tonumber(request.selectedMobId or request.mobId)]
  if defending and UI.CanActorDefend and not UI.CanActorDefend(defending, randType) then return false end
  if randType == "DODGE" then
    local mob = get_state().mj_mobs[tonumber(request.selectedMobId or request.mobId)]
    return not request.noDodgeAttack and (not mob or not UI.CanActorDodge or UI.CanActorDodge(mob))
  end
  local kind = request.spell and request.spell.damageType
  local requiredKind = randType == "PHY_DEF" and "physical" or "magic"
  return not request.noDefenseAttack and (not kind or kind == "custom" or kind == requiredKind)
end

local function doMJRoll(randType, reqId, mobId)
  local STATE = get_state()
  local rMin, rMax = 1, 100
  -- Utiliser le mob choisi dans la demande, puis celui lié à la demande avant le mob actif.
  local effectiveMobId = mobId
  local req = UI.pendingMJRequests and UI.pendingMJRequests[reqId]
  if not can_use_mob_defense(req, randType) then return end
  if effectiveMobId == nil and req then
    effectiveMobId = req.selectedMobId
  end
  if effectiveMobId == nil and req then
    effectiveMobId = tonumber(req.mobId)
  end
  if effectiveMobId == nil and req and STATE and type(STATE.mj_mobs) == "table" then
    effectiveMobId = INTERNALS.resolve_pending_request_selected_mob_id(STATE, req.mobId, req.mobName)
  end
  local mob = STATE and effectiveMobId and STATE.mj_mobs[effectiveMobId]
  if req and req.npcTargetGuid and (not mob or mob.npc_guid ~= req.npcTargetGuid) then L_print("spell_target_changed"); return end
  if mob and UI.CanActorDefend and not UI.CanActorDefend(mob, randType) then return end
  if mob and mob.rands then
    local low, high = parse_command(mob.rands[randType])
    if low and high then rMin, rMax = low, high end
  end
  -- Conserver ce mob sur la demande pour que la résolution utilise la même fiche.
  req = UI.pendingMJRequests and UI.pendingMJRequests[reqId]
  if req and effectiveMobId then
    req.selectedMobId = effectiveMobId
  end
  UI.StartResolution(reqId, randType, rMin, rMax)
  if UI.RollWithStatuses then UI.RollWithStatuses(rMin, rMax, { book = mob, name = randType, kind = randType, targetKey = UI.StatusRequestActor(req), requestId = reqId }) else RandomRoll(rMin, rMax) end
end

local function doMJAttack(target, attackType, isBehindAttack, preferMobCombo, noDodgeAttack, noDefenseAttack, mental)
  local state = get_state()
  local mobId = state and state.mj_active_mob_id
  local mob = mobId and state.mj_mobs[mobId]
  if not INTERNALS.get_addon_send_channel() then L_print("mj_group_required"); return end
  if not mob then L_print("mj_attack_mob_required"); return end
  if UI.CastRageAttack and UI.ActorStatusFlags(mob).enraged then UI.CastRageAttack(mob); return end
  if trim(target) == "" then L_print("mj_target_required"); return end
  local low, high = parse_command(mob.rands and mob.rands[attackType] or "1-100")
  if not low or not high then L_print("spell_attack_missing"); return end
  if not UI.SendMJAttackRequest(target, attackType, low, high, mob.name,
      mob.crit_off_success, mob.crit_def_success, isBehindAttack, mob.crit_off_failure_visual,
      preferMobCombo, noDodgeAttack, noDefenseAttack, mobId, nil, mental and "mental" or nil) then
    L_print("mj_attack_send_failed")
    return
  end
  if UI.RollWithStatuses then UI.RollWithStatuses(low, high, { book = mob, name = attackType, kind = attackType,
      offensive = true, targetKey = UnitGUID(UI.SpellGroupUnit(target)) }) else RandomRoll(low, high) end
  L_print("mj_attack_sent", mob.name, target, low, high)
end

local function has_mj_mobs_to_reset(state)
  if type(state) ~= "table" then
    return false
  end

  if type(state.mj_mobs) == "table" and next(state.mj_mobs) ~= nil then
    return true
  end

  if state.mj_active_mob_id ~= nil then
    return true
  end

  return false
end

local function has_mj_targets_to_reset(state)
  if type(state) ~= "table" then
    return false
  end

  if type(state.mj_player_targets) == "table" and #state.mj_player_targets > 0 then
    return true
  end

  if trim(state.mj_selected_target) ~= "" then
    return true
  end

  return false
end

------------------------------------------------------------
-- État de la fenêtre MJ
------------------------------------------------------------
local mobRows, foldedMobGroups = {}, {}
local RefreshNotifications = nil

------------------------------------------------------------
-- Liste des mobs et accès aux fiches
------------------------------------------------------------
local function mob_group_key(category, subcategory)
  return Core.Spells.encode_fields(subcategory and { category, subcategory } or { category or "" })
end

local function unfold_mob_group(category, subcategory)
  foldedMobGroups[mob_group_key(category)] = nil
  if subcategory then foldedMobGroups[mob_group_key(category, subcategory)] = nil end
end

local mobDrag, mobDragPreview

local function cancel_mob_drag()
  local drag = mobDrag
  if not drag then return end
  if drag.target then drag.target.dropHighlight:Hide() end
  drag.row:SetAlpha(1)
  mobDragPreview:SetScript("OnUpdate", nil)
  mobDragPreview:Hide()
  mobDrag = nil
end

local function update_mob_drop(elapsed)
  local drag = mobDrag
  local viewport = drag.scroll.scrollFrame
  local cursorX, cursorY = GetCursorPosition()
  local scale, previewScale = viewport:GetEffectiveScale(), UIParent:GetEffectiveScale()
  mobDragPreview:ClearAllPoints()
  mobDragPreview:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cursorX / previewScale + 14, cursorY / previewScale + 14)
  local x, y = cursorX / scale, cursorY / scale
  local top, bottom, left, right = viewport:GetTop(), viewport:GetBottom(), viewport:GetLeft(), viewport:GetRight()
  local target, edge
  if top and bottom and left and right and x >= left and x <= right and y >= bottom and y <= top then
    local direction = y > top - 25 and -1 or y < bottom + 25 and 1 or 0
    if direction ~= 0 and elapsed > 0 then
      local bar = drag.scroll.scrollBar
      local low, high = bar:GetMinMaxValues()
      bar:SetValue(math.max(low, math.min(high, bar:GetValue() + direction * elapsed * 320)))
    end
    for _, group in ipairs(drag.groups) do
      local rowTop, rowBottom, rowLeft, rowRight = group:GetTop(), group:GetBottom(), group:GetLeft(), group:GetRight()
      if rowTop and rowBottom and rowLeft and rowRight and y <= rowTop and y > rowBottom and x >= rowLeft and x <= rowRight then
        if drag.mob then
          target = group
        elseif group ~= drag.row and group.dropCategory ~= "" then
          local sourceIsChild = drag.row.dropSubcategory ~= nil
          local targetIsChild = group.dropSubcategory ~= nil
          if sourceIsChild and not targetIsChild then
            target = group
          elseif sourceIsChild == targetIsChild then
            target = group
            edge = y > (rowTop + rowBottom) / 2 and "TOP" or "BOTTOM"
          end
        end
        break
      end
    end
  end
  if target ~= drag.target or edge ~= drag.edge then
    if drag.target then drag.target.dropHighlight:Hide() end
    drag.target, drag.edge = target, edge
    if target then
      local marker = target.dropHighlight
      marker:ClearAllPoints()
      if edge then
        marker:SetPoint(edge .. "LEFT", target, edge .. "LEFT")
        marker:SetPoint(edge .. "RIGHT", target, edge .. "RIGHT")
        marker:SetHeight(2)
      else
        marker:SetAllPoints(target)
      end
      UI.Theme:Color(marker, "SetColorTexture", edge and "HIGHLIGHT" or "BG_SELECTION")
      marker:Show()
    end
  end
end

local function RefreshMobList()
  if not mjFrame then return end
  local STATE = get_state()
  if not STATE then return end

  mjFrame.UpdateResetButtonsVisibility(STATE)

  cancel_mob_drag()
  clear_widget_rows(mobRows)
  mobRows = {}

  local content = mjFrame.mobScrollContent
  if not content then return end

  local mobs = STATE.mj_mobs or {}
  local yOffset, category, subcategory = 0
  local dropGroups = {}
  local function stop_drag()
    local drag = mobDrag
    if not drag then return end
    update_mob_drop(0)
    local target, edge = drag.target, drag.edge
    cancel_mob_drag()
    if not target or get_state() ~= STATE or not STATE.mj_enabled or STATE.mj_mobs ~= mobs then return end

    local categoryName, childName = target.dropCategory, target.dropSubcategory
    local mob = drag.mob
    if mob then
      if mobs[drag.id] ~= mob then return end
      categoryName, childName = MJLogic.register_mob_group(STATE, categoryName, childName)
      if mob.category == categoryName and mob.subcategory == childName then return end
      if mjFrame.editingMobId == drag.id
          and MJLogic.mob_category(mjFrame.mobCategory:GetText()) == mob.category
          and MJLogic.mob_category(mjFrame.mobSubcategory:GetText()) == mob.subcategory then
        mjFrame.mobCategory:SetText(categoryName or "")
        mjFrame.mobSubcategory:SetText(childName or "")
      end
      mob.category, mob.subcategory = categoryName, childName
      unfold_mob_group(categoryName, childName)
    else
      local sourceCategory, sourceChild = drag.row.dropCategory, drag.row.dropSubcategory
      local moved, reason = MJLogic.move_mob_group(STATE, sourceCategory, sourceChild, categoryName, childName, edge == "BOTTOM")
      if not moved then
        if reason then L_print(reason) end
        return
      end
      if sourceChild then
        if MJLogic.mob_category(mjFrame.mobCategory:GetText()) == sourceCategory
            and MJLogic.mob_category(mjFrame.mobSubcategory:GetText()) == sourceChild then
          mjFrame.mobCategory:SetText(categoryName)
        end
        local oldKey = mob_group_key(sourceCategory, sourceChild)
        local newKey = mob_group_key(categoryName, sourceChild)
        if oldKey ~= newKey then
          foldedMobGroups[newKey], foldedMobGroups[oldKey] = foldedMobGroups[oldKey], nil
        end
        unfold_mob_group(categoryName)
      end
    end
    _G.EASY_SANALUNE_SAVED_STATE = STATE
    RefreshMobList()
  end

  local function start_drag(row, mobId, mob)
    if not STATE.mj_enabled or get_state() ~= STATE or mobId and mobs[mobId] ~= mob then return end
    cancel_mob_drag()
    if not mobDragPreview then
      local preview = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
      preview:SetFrameStrata("TOOLTIP")
      preview:SetSize(174, 24)
      UI.Widgets.Panel(preview, true)
      preview.label = UI.Widgets.Label(preview, "", 11, true)
      preview.label:SetPoint("LEFT", 8, 0)
      preview.label:SetPoint("RIGHT", -8, 0)
      preview.label:SetWordWrap(false)
      mobDragPreview = preview
    end
    mobDrag = { row = row, id = mobId, mob = mob, scroll = mjFrame.mobScroll, groups = dropGroups }
    row.suppressMobClick = true
    row:SetAlpha(0.45)
    UI.Tooltip:Hide()
    mobDragPreview.label:SetText(INTERNALS.escape_chat_message(mob and (mob.name or "?") or row.dropSubcategory or row.dropCategory))
    update_mob_drop(0)
    mobDragPreview:SetScript("OnUpdate", function(_, elapsed)
      if not row:IsVisible() then cancel_mob_drag()
      elseif not IsMouseButtonDown("LeftButton") then stop_drag()
      else update_mob_drop(elapsed) end
    end)
    mobDragPreview:Show()
  end

  local function add_group(key, categoryName, childName)
    local W = UI.Widgets
    local label = INTERNALS.escape_chat_message(childName or (categoryName ~= "" and categoryName
      or L_get("mj_mob_uncategorized")))
    local collapsed = foldedMobGroups[key]
    local row = W.MenuButton(content, (collapsed and "+ " or "− ") .. label, 190, 24)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", childName and 12 or 2, yOffset)
    row.text:SetWordWrap(false)
    row.dropCategory, row.dropSubcategory = categoryName, childName
    row.dropHighlight = row:CreateTexture(nil, "BACKGROUND")
    row.dropHighlight:SetAllPoints(row)
    UI.Theme:Color(row.dropHighlight, "SetColorTexture", "BG_SELECTION")
    row.dropHighlight:Hide()
    dropGroups[#dropGroups + 1] = row
    W.Tooltip(row, categoryName ~= "" and label .. "\n" .. L_get(childName and "mj_mob_subcategory_drag_hint"
      or "mj_mob_category_drag_hint") or label)
    if categoryName ~= "" then
      row:RegisterForDrag("LeftButton")
      row:SetScript("OnMouseDown", function(self) self.suppressMobClick = nil end)
      row:SetScript("OnDragStart", function(self) start_drag(self) end)
      row:SetScript("OnDragStop", stop_drag)
    end
    row:SetScript("OnClick", function(self)
      if self.suppressMobClick then return end
      foldedMobGroups[key] = not collapsed or nil
      RefreshMobList()
    end)
    mobRows[#mobRows + 1] = row

    local add = W.NewButton(content, "+", 22, function() mjFrame.CreateMob(categoryName, childName) end)
    add:SetSize(22, 24)
    add:SetPoint("TOPRIGHT", content, "TOPRIGHT", -2, yOffset)
    W.Tooltip(add, L_get("mj_mob_add_here"))
    mobRows[#mobRows + 1] = add

    local last = add
    if categoryName ~= "" then
      local manage = W.NewButton(content, "…", 22, function() mjFrame.ManageMobGroup(categoryName, childName) end)
      manage:SetSize(22, 24)
      manage:SetPoint("RIGHT", last, "LEFT", -3, 0)
      W.Tooltip(manage, L_get("mj_mob_group_manage"))
      mobRows[#mobRows + 1] = manage
      last = manage
    end
    if categoryName ~= "" and not childName then
      local sub = W.NewButton(content, L_get("mj_mob_new_subcategory_short"), 59, function()
        mjFrame.CreateMobGroup(categoryName)
      end)
      sub:SetHeight(24)
      sub:SetPoint("RIGHT", last, "LEFT", -3, 0)
      W.Tooltip(sub, L_get("mj_mob_new_subcategory"))
      mobRows[#mobRows + 1] = sub
      last = sub
    end
    row:SetPoint("RIGHT", last, "LEFT", -3, 0)
    yOffset = yOffset - 26
  end

  for _, entry in ipairs(MJLogic.mob_catalog(mobs, STATE.mj_mob_categories, STATE.mj_mob_group_order)) do
    local mobId, mob = entry.id, mobs[entry.id]
    local categoryKey = mob_group_key(entry.category)
    local subKey = mob_group_key(entry.category, entry.subcategory)
    if entry.category ~= category then
      category, subcategory = entry.category, nil
      add_group(categoryKey, category)
    end
    if not foldedMobGroups[categoryKey] and entry.subcategory ~= "" and subcategory ~= entry.subcategory then
      subcategory = entry.subcategory
      add_group(subKey, category, subcategory)
    end
    if mob and not foldedMobGroups[categoryKey] and not foldedMobGroups[subKey] then
      local row = CreateFrame("Button", nil, content, "BackdropTemplate")
      UI.Widgets.Border(row)
      row:SetHeight(28)
      row:SetPoint("TOPLEFT", content, "TOPLEFT", entry.subcategory ~= "" and 22 or 12, yOffset)
      row:SetPoint("RIGHT",   content, "RIGHT",   -2, 0)
      row:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
        insets   = { left = 1, right = 1, top = 1, bottom = 1 },
      })
      local isActive = (STATE.mj_active_mob_id == mobId)
      if isActive then
        UI.Theme:Color(row, "SetBackdropColor", "TAB_ACTIVE")
        UI.Theme:Color(row, "SetBackdropBorderColor", "BORDER_FOCUS")
      else
        UI.Theme:Color(row, "SetBackdropColor", "BG_ROW")
        UI.Theme:Color(row, "SetBackdropBorderColor", "BUTTON_BORDER")
      end

      local nameFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      nameFs:SetPoint("LEFT", row, "LEFT", 8, 0)
      nameFs:SetText(INTERNALS.escape_chat_message(mob.name or "?"))
      nameFs:SetPoint("RIGHT", row, "RIGHT", -47, 0)
      nameFs:SetJustifyH("LEFT")
      nameFs:SetWordWrap(false)
      UI.Theme:Color(nameFs, "SetTextColor", "TEXT")

      local activeFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      activeFs:SetPoint("RIGHT", row, "RIGHT", -8, 0)
      local badges = {}
      if isActive then
        badges[#badges + 1] = L_get("mj_active_badge")
      end
      activeFs:SetText(table.concat(badges, " • "))
      if #badges > 0 then
        UI.Theme:Color(activeFs, "SetTextColor", "HIGHLIGHT")
      else
        activeFs:SetText("")
      end

      local capturedId = mobId
      row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      row:RegisterForDrag("LeftButton")
      row:SetScript("OnMouseDown", function(self) self.suppressMobClick = nil end)
      row:SetScript("OnDragStart", function(self) start_drag(self, capturedId, mob) end)
      row:SetScript("OnDragStop", stop_drag)
      row:SetScript("OnClick", function(self, button)
        if self.suppressMobClick then return end
        if button == "RightButton" then
          if mjFrame.EditMob then mjFrame.EditMob(capturedId) end
        else
          local S = get_state()
          if not S then return end
          S.mj_active_mob_id = capturedId
          _G.EASY_SANALUNE_SAVED_STATE = S
          if mjFrame.EditMob then mjFrame.EditMob(capturedId) end
          RefreshMobList()
        end
      end)
      row:SetScript("OnEnter", function(self)
        if mobDrag then return end
        if STATE.mj_active_mob_id ~= capturedId then
          UI.Theme:Color(self, "SetBackdropColor", "BG_ROW_HOV")
        end
        UI.Tooltip:SetOwner(self, "ANCHOR_RIGHT")
        UI.Tooltip:SetThemeText(INTERNALS.escape_chat_message(mob.name or "?"), "HIGHLIGHT")
        if mob.notes and mob.notes ~= "" then UI.Widgets.TooltipLine(UI.Tooltip, mob.notes, "TEXT", true) end
        UI.Widgets.TooltipLine(UI.Tooltip, L_get("mj_mob_group_drag_hint"), "TEXT_DIM", true)
        UI.Tooltip:Show()
      end)
      row:SetScript("OnLeave", function(self)
        if STATE.mj_active_mob_id ~= capturedId then
          UI.Theme:Color(self, "SetBackdropColor", "BG_ROW")
        end
        UI.Tooltip:Hide()
      end)

      row.mobId = capturedId
      mobRows[#mobRows + 1] = row
      yOffset = yOffset - 30
    end
  end

  content:SetHeight(math.max(40, -yOffset + 4))

  if mjFrame.activeMobLabel then
    local activeMob = STATE.mj_active_mob_id and (STATE.mj_mobs or {})[STATE.mj_active_mob_id]
    if activeMob then
      mjFrame.activeMobLabel:SetText(INTERNALS.escape_chat_message(L_get("mj_mob_active_details", activeMob.name or "?",
        activeMob.hit_points or DEFAULT_MJ_HIT_POINTS, activeMob.max_hit_points or DEFAULT_MJ_HIT_POINTS)))
    else
      mjFrame.activeMobLabel:SetText(L_get("mj_active_mob_none"))
    end
    if mjFrame.attackSummary then mjFrame.attackSummary:SetText(UI.MobAttackSummary(activeMob)) end
    if mjFrame.mobCastButton then mjFrame.mobCastButton:SetEnabled(activeMob ~= nil) end
  end
end

------------------------------------------------------------
-- Construction de la fenêtre MJ
------------------------------------------------------------
local function BuildMJFrame(mjFrame, StdUi)
  local combatPage = CreateFrame("Frame", nil, mjFrame)
  local mobsPage = CreateFrame("Frame", nil, mjFrame)
  mobsPage:HookScript("OnHide", cancel_mob_drag)
  for _, page in ipairs({ combatPage, mobsPage }) do
    page:SetPoint("TOPLEFT", mjFrame, "TOPLEFT", 0, -36)
    page:SetPoint("BOTTOMRIGHT", mjFrame, "BOTTOMRIGHT")
  end
  local W = UI.Widgets
  mjFrame.combatTab = W.NewButton(mjFrame, L_get("mj_tab_combat"), 136, function() mjFrame.ShowPage("combat") end)
  mjFrame.combatTab:SetPoint("TOPLEFT", 0, -1)
  mjFrame.mobsTab = W.NewButton(mjFrame, L_get("mj_tab_mobs"), 172, function() mjFrame.ShowPage("mobs") end)
  mjFrame.mobsTab:SetPoint("LEFT", mjFrame.combatTab, "RIGHT", 6, 0)
  mjFrame.modifiersButton = W.NewButton(mjFrame, L_get("modifier_manager"), 174, function() UI.OpenGMModifierManager() end)
  mjFrame.modifiersButton:SetPoint("LEFT", mjFrame.mobsTab, "RIGHT", 6, 0)
  mjFrame.refreshVisuals = W.NewButton(mjFrame, L_get("visual_refresh_button"), 160, function()
    UI.RefreshGroupPlayerVisuals()
  end)
  mjFrame.refreshVisuals:SetPoint("TOPRIGHT", mjFrame, "TOPRIGHT", 0, -1)
  mjFrame.ShowPage = function(page)
    local combat = page == "combat"
    combatPage:SetShown(combat)
    mobsPage:SetShown(not combat)
    W.Button(mjFrame.combatTab, combat)
    W.Button(mjFrame.mobsTab, not combat)
    mjFrame.currentPage = page
    if combat and mjFrame.notifContent and RefreshNotifications then RefreshNotifications() end
  end
  mjFrame.ShowPage("combat")

  local catalog = CreateFrame("Frame", nil, mobsPage, "BackdropTemplate")
  catalog:SetPoint("TOPLEFT")
  catalog:SetPoint("BOTTOMLEFT")
  catalog:SetWidth(224)
  apply_panel_theme(catalog, true)
  local editorScroll = StdUi:ScrollFrame(mobsPage, 396, 500)
  editorScroll:ClearAllPoints()
  editorScroll:SetPoint("TOPLEFT", catalog, "TOPRIGHT", 10, 0)
  editorScroll:SetPoint("BOTTOMRIGHT", mobsPage, "BOTTOMRIGHT")
  apply_panel_theme(editorScroll, true)
  apply_scrollbar_theme(editorScroll)
  local editor = editorScroll.scrollChild
  editor:SetHeight(452)
  mjFrame.editorScroll = editorScroll
  local actions = CreateFrame("Frame", nil, combatPage, "BackdropTemplate")
  actions:SetPoint("TOPLEFT")
  actions:SetPoint("BOTTOMLEFT")
  actions:SetWidth(370)
  apply_panel_theme(actions, true)

  local activeMobLabel = W.Label(actions, L_get("mj_active_mob_none"), 14, true)
  activeMobLabel:SetPoint("TOPLEFT", 14, -12)
  activeMobLabel:SetPoint("TOPRIGHT", -14, -12)
  activeMobLabel:SetHeight(22)
  activeMobLabel:SetWordWrap(false)
  mjFrame.activeMobLabel = activeMobLabel

  local textFieldWidth = 274
  local randFieldWidth = 84
  local rightRandFieldWidth = randFieldWidth

  local function place_mob_field(card, label, field, column, top)
    field:SetPoint("TOPLEFT", card, "TOPLEFT", column == 2 and 272 or 82, -top)
    label:SetPoint("RIGHT", field, "LEFT", -6, 0)
    label:SetJustifyH("RIGHT")
  end

  local mobScroll = StdUi:ScrollFrame(catalog, 196, 128)
  mobScroll:ClearAllPoints()
  W.NewButton(catalog, L_get("modal_new_section_title"), 204, function() mjFrame.CreateMobGroup() end)
    :SetPoint("TOPLEFT", catalog, "TOPLEFT", 10, -10)
  mobScroll:SetPoint("TOPLEFT", catalog, "TOPLEFT", 10, -40)
  mobScroll:SetPoint("BOTTOMRIGHT", catalog, "BOTTOMRIGHT", -10, 126)
  apply_scrollbar_theme(mobScroll)
  mjFrame.mobScroll = mobScroll
  mjFrame.mobScrollContent = mobScroll.scrollChild

  local function editor_card(previous, height, title)
    local card = CreateFrame("Frame", nil, editor, "BackdropTemplate")
    if previous then
      card:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -8)
      card:SetPoint("TOPRIGHT", previous, "BOTTOMRIGHT", 0, -8)
    else
      card:SetPoint("TOPLEFT", editor, "TOPLEFT", 8, -8)
      card:SetPoint("TOPRIGHT", editor, "TOPRIGHT", -8, -8)
    end
    card:SetHeight(height)
    W.Panel(card, true)
    W.Border(card)
    W.Label(card, L_get(title), 13, true):SetPoint("TOPLEFT", 12, -9)
    return card
  end
  local identityCard = editor_card(nil, 198, "mj_mob_identity")
  local vitalityCard = editor_card(identityCard, 170, "mj_mob_vitality")
  local randsCard = editor_card(vitalityCard, 184, "mj_label_mob_rands")
  local toolsCard = editor_card(randsCard, 94, "mj_mob_tools")

  local lblName = identityCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblName:SetText(L_get("mj_label_name"))
  style_font_string(lblName)
  lblName:SetHeight(20)

  local ebName = StdUi:SimpleEditBox(identityCard, textFieldWidth, 20, "")
  place_mob_field(identityCard, lblName, ebName, 1, 34)
  apply_editbox_theme(ebName)
  mjFrame.ebName = ebName

  mjFrame.npcGuid = StdUi:SimpleEditBox(identityCard, 158, 20, "")
  local lblGuid = W.Label(identityCard, L_get("mj_npc_guid"), 11)
  place_mob_field(identityCard, lblGuid, mjFrame.npcGuid, 1, 60)
  mjFrame.npcGuid:SetMaxLetters(20)
  apply_editbox_theme(mjFrame.npcGuid)
  local bindGuid = W.NewButton(identityCard, L_get("mj_npc_bind"), 110, function()
    local id = mjFrame.editingMobId
    local mob = id and get_state().mj_mobs[id]
    if not mob then L_print("mj_no_mob_selected"); return end
    UI.BindMobNPC(id, function(guid)
      if mjFrame.editingMobId == id then mjFrame.npcGuid:SetText(guid) end
    end)
  end)
  bindGuid:SetHeight(21)
  bindGuid:SetPoint("LEFT", mjFrame.npcGuid, "RIGHT", 6, 0)

  local lblHitPoints = vitalityCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblHitPoints:SetText(L_get("mj_label_hit_points"))
  style_font_string(lblHitPoints)
  lblHitPoints:SetHeight(20)

  local ebHitPoints = StdUi:SimpleEditBox(vitalityCard, randFieldWidth, 20, tostring(DEFAULT_MJ_HIT_POINTS))
  place_mob_field(vitalityCard, lblHitPoints, ebHitPoints, 1, 34)
  apply_editbox_theme(ebHitPoints)
  mjFrame.ebHitPoints = ebHitPoints

  local lblArmorType = vitalityCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblArmorType:SetText(L_get("mj_label_armor_type"))
  style_font_string(lblArmorType)

  local btnArmorType = StdUi:Button(vitalityCard, rightRandFieldWidth, 20, "")
  place_mob_field(vitalityCard, lblArmorType, btnArmorType, 1, 86)
  apply_button_theme(btnArmorType)
  btnArmorType:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  mjFrame.btnArmorType = btnArmorType

  local lblDurability = vitalityCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblDurability:SetText(L_get("mj_label_durability"))
  style_font_string(lblDurability)
  lblDurability:SetHeight(20)

  local ebDurability = StdUi:SimpleEditBox(vitalityCard, randFieldWidth, 20, tostring(DEFAULT_MJ_DURABILITY_MAX) .. "/" .. tostring(DEFAULT_MJ_DURABILITY_MAX))
  place_mob_field(vitalityCard, lblDurability, ebDurability, 2, 86)
  apply_editbox_theme(ebDurability)
  mjFrame.ebDurability = ebDurability

  local lblRda = vitalityCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblRda:SetText(L_get("mj_label_rda"))
  style_font_string(lblRda)

  local ebRda = StdUi:SimpleEditBox(vitalityCard, rightRandFieldWidth, 20, "0")
  place_mob_field(vitalityCard, lblRda, ebRda, 1, 112)
  apply_editbox_theme(ebRda)
  mjFrame.ebRda = ebRda

  local lblRdaCrit = vitalityCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblRdaCrit:SetText(L_get("mj_label_rda_crit"))
  style_font_string(lblRdaCrit)
  lblRdaCrit:SetHeight(20)

  local ebRdaCrit = StdUi:SimpleEditBox(vitalityCard, randFieldWidth, 20, "0")
  place_mob_field(vitalityCard, lblRdaCrit, ebRdaCrit, 2, 112)
  apply_editbox_theme(ebRdaCrit)
  mjFrame.ebRdaCrit = ebRdaCrit

  local damageDefensesButton = UI.Widgets.NewButton(vitalityCard, L_get("mj_mob_defenses_compact"), 110, function()
    local state, id = get_state(), mjFrame.editingMobId
    local mob = id and state.mj_mobs[id]
    if not mob then L_print("mj_no_mob_selected"); return end
    UI.OpenDamageDefensesEditor(function()
      if state.mj_mobs[id] == mob then return mob.damage_defenses or {} end
    end, function(defenses)
      mob.damage_defenses = defenses
      _G.EASY_SANALUNE_SAVED_STATE = state
      if mjFrame.editingMobId == id then mjFrame.RefreshDamageFields(mob) end
    end)
  end)
  damageDefensesButton:SetPoint("TOPLEFT", vitalityCard, "TOPLEFT", 12, -138)
  damageDefensesButton:SetHeight(21)
  damageDefensesButton:HookScript("OnEnter", function(self)
    UI.Tooltip:SetOwner(self, "ANCHOR_RIGHT")
    UI.Tooltip:SetThemeText(self.defensesTooltip or L_get("damage_defenses"), "ACCENT")
    UI.Tooltip:Show()
  end)
  damageDefensesButton:HookScript("OnLeave", function() UI.Tooltip:Hide() end)

  local function category_input(labelKey, y)
    local input = StdUi:SimpleEditBox(identityCard, 170, 20, "")
    local label = W.Label(identityCard, L_get(labelKey), 11)
    input:SetPoint("TOPLEFT", identityCard, "TOPLEFT", 112, -y)
    label:SetPoint("RIGHT", input, "LEFT", -6, 0)
    if input.SetMaxBytes then input:SetMaxBytes(MJLogic.MAX_CATEGORY_BYTES) end
    apply_editbox_theme(input)
    return input
  end
  mjFrame.mobCategory = category_input("mj_mob_category", 86)
  mjFrame.mobSubcategory = category_input("mj_mob_subcategory", 112)
  local chooseCategory = W.NewButton(identityCard, L_get("mj_mob_choose_category_short"), 68, function()
    UI.OpenMobCategoryPicker(function(choice)
      mjFrame.mobCategory:SetText(choice.category)
      mjFrame.mobSubcategory:SetText(choice.subcategory)
    end)
  end)
  chooseCategory:SetPoint("LEFT", mjFrame.mobCategory, "RIGHT", 6, 0)
  W.Tooltip(chooseCategory, L_get("mj_mob_choose_category"))

  local lblNotes = identityCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblNotes:SetText(L_get("mj_label_notes"))
  style_font_string(lblNotes)
  local ebNotes = W.MultiLineBox(identityCard, textFieldWidth, 48, 0)
  place_mob_field(identityCard, lblNotes, ebNotes, 1, 138)
  mjFrame.ebNotes = ebNotes

  -- Rands du mob
  -- Attaque physique
  local lblAtkPhy = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblAtkPhy:SetText(L_get("mj_label_atk_phy"))
  style_font_string(lblAtkPhy)
  lblAtkPhy:SetHeight(20)

  local ebAtkPhy = StdUi:SimpleEditBox(randsCard, randFieldWidth, 20, "1-100")
  place_mob_field(randsCard, lblAtkPhy, ebAtkPhy, 1, 34)
  apply_editbox_theme(ebAtkPhy)
  mjFrame.ebAtkPhy = ebAtkPhy

  local lblCritOff = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblCritOff:SetText(L_get("mj_label_crit_off"))
  style_font_string(lblCritOff)

  local ebCritOff = StdUi:SimpleEditBox(randsCard, rightRandFieldWidth, 20, tostring(DEFAULT_CRIT_THRESHOLD))
  place_mob_field(randsCard, lblCritOff, ebCritOff, 2, 34)
  apply_editbox_theme(ebCritOff)
  mjFrame.ebCritOff = ebCritOff

  -- Attaque magique
  local lblAtkMag = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblAtkMag:SetText(L_get("mj_label_atk_mag"))
  style_font_string(lblAtkMag)
  lblAtkMag:SetHeight(20)

  local ebAtkMag = StdUi:SimpleEditBox(randsCard, randFieldWidth, 20, "1-100")
  place_mob_field(randsCard, lblAtkMag, ebAtkMag, 1, 58)
  apply_editbox_theme(ebAtkMag)
  mjFrame.ebAtkMag = ebAtkMag

  local lblCritDef = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblCritDef:SetText(L_get("mj_label_crit_def"))
  style_font_string(lblCritDef)

  local ebCritDef = StdUi:SimpleEditBox(randsCard, rightRandFieldWidth, 20, tostring(DEFAULT_CRIT_THRESHOLD))
  place_mob_field(randsCard, lblCritDef, ebCritDef, 2, 58)
  apply_editbox_theme(ebCritDef)
  mjFrame.ebCritDef = ebCritDef

  local lblSupport = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblSupport:SetText(L_get("mj_label_support"))
  style_font_string(lblSupport)
  lblSupport:SetHeight(20)

  local ebSupport = StdUi:SimpleEditBox(randsCard, randFieldWidth, 20, "1-100")
  place_mob_field(randsCard, lblSupport, ebSupport, 1, 82)
  apply_editbox_theme(ebSupport)
  mjFrame.ebSupport = ebSupport

  local lblECritOff = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblECritOff:SetText(L_get("mj_label_ecrit_off"))
  style_font_string(lblECritOff)

  local ebECritOff = StdUi:SimpleEditBox(randsCard, rightRandFieldWidth, 20, "0")
  place_mob_field(randsCard, lblECritOff, ebECritOff, 2, 82)
  apply_editbox_theme(ebECritOff)
  mjFrame.ebECritOff = ebECritOff

  -- Défense physique
  local lblPhyDef = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblPhyDef:SetText(L_get("mj_label_def_phy"))
  style_font_string(lblPhyDef)
  lblPhyDef:SetHeight(20)

  local ebPhyDef = StdUi:SimpleEditBox(randsCard, randFieldWidth, 20, "1-100")
  place_mob_field(randsCard, lblPhyDef, ebPhyDef, 1, 106)
  apply_editbox_theme(ebPhyDef)
  mjFrame.ebPhyDef = ebPhyDef

  local lblECritDef = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblECritDef:SetText(L_get("mj_label_ecrit_def"))
  style_font_string(lblECritDef)

  local ebECritDef = StdUi:SimpleEditBox(randsCard, rightRandFieldWidth, 20, "0")
  place_mob_field(randsCard, lblECritDef, ebECritDef, 2, 106)
  apply_editbox_theme(ebECritDef)
  mjFrame.ebECritDef = ebECritDef

  -- Défense magique
  local lblMagDef = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblMagDef:SetText(L_get("mj_label_def_mag"))
  style_font_string(lblMagDef)
  lblMagDef:SetHeight(20)

  local ebMagDef = StdUi:SimpleEditBox(randsCard, randFieldWidth, 20, "1-100")
  place_mob_field(randsCard, lblMagDef, ebMagDef, 1, 130)
  apply_editbox_theme(ebMagDef)
  mjFrame.ebMagDef = ebMagDef

  -- Esquive
  local lblDodge = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblDodge:SetText(L_get("mj_label_dodge"))
  style_font_string(lblDodge)
  lblDodge:SetHeight(20)

  local ebDodge = StdUi:SimpleEditBox(randsCard, randFieldWidth, 20, "1-100")
  place_mob_field(randsCard, lblDodge, ebDodge, 1, 154)
  apply_editbox_theme(ebDodge)
  mjFrame.ebDodge = ebDodge

  local lblDodgeBack = randsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lblDodgeBack:SetText(L_get("mj_label_dodge_back"))
  style_font_string(lblDodgeBack)

  local ebDodgeBack = StdUi:SimpleEditBox(randsCard, rightRandFieldWidth, 20, tostring(DEFAULT_MJ_DODGE_BACK_PERCENT))
  place_mob_field(randsCard, lblDodgeBack, ebDodgeBack, 2, 154)
  apply_editbox_theme(ebDodgeBack)
  mjFrame.ebDodgeBack = ebDodgeBack

  local function set_editbox_interactive(editBox, enabled)
    if not editBox then
      return
    end
    if editBox.EnableMouse then
      editBox:EnableMouse(enabled and true or false)
    end
    if enabled then
      if editBox.Enable then
        pcall(function() editBox:Enable() end)
      end
    else
      if editBox.Disable then
        pcall(function() editBox:Disable() end)
      end
      if editBox.ClearFocus and editBox:HasFocus() then
        editBox:ClearFocus()
      end
    end
  end

  local function get_armor_label(armorType)
    local normalizedType = normalize_armor_type(armorType)
    for i = 1, #MJ_ARMOR_TYPE_OPTIONS do
      local option = MJ_ARMOR_TYPE_OPTIONS[i]
      if option.value == normalizedType then
        return option.labelKey and L_get(option.labelKey) or tostring(option.value)
      end
    end
    return tostring(normalizedType)
  end

  local ebUnconsciousAt
  local function refresh_survival_fields(source, preserveThreshold)
    local snapshot = get_survival_snapshot(source, mjFrame.editingMobId and get_state().mj_mobs[mjFrame.editingMobId])
    mjFrame.currentArmorType = normalize_armor_type(snapshot.armor_type)
    mjFrame.currentArmorPenalty = snapshot.armor_heavy_penalty
    ebHitPoints:SetText(tostring(tonumber(snapshot.hit_points) or DEFAULT_MJ_HIT_POINTS))
    if ebUnconsciousAt and not preserveThreshold then ebUnconsciousAt:SetText(tostring(snapshot.unconscious_at)) end
    btnArmorType:SetText(get_armor_label(snapshot.armor_type))
    ebDurability:SetText(format_durability_text(snapshot))
    ebRda:SetText(tostring(tonumber(snapshot.rda) or 0))
    ebRdaCrit:SetText(tostring(tonumber(snapshot.rda_crit) or 0))

    local isSpecialArmor = normalize_armor_type(snapshot.armor_type) == "special"
    set_editbox_interactive(ebDurability, isSpecialArmor)
    set_editbox_interactive(ebRda, isSpecialArmor)
    set_editbox_interactive(ebRdaCrit, isSpecialArmor)
  end

  mjFrame.RefreshDamageFields = function(mob, refreshSurvival)
    if mjFrame.vitalityStatus then mjFrame.vitalityStatus:SetText(mob and UI.VitalityStatusText(mob) or "") end
    damageDefensesButton.defensesTooltip = UI.DamageDefensesText(mob and Core.Damage.barrier_status(mob.damage_defenses, mob))
    if mob then damageDefensesButton:Enable() else damageDefensesButton:Disable() end
    if refreshSurvival then refresh_survival_fields(mob) end
    if mjFrame.mobAttackButton then mjFrame.mobAttackButton:SetEnabled(mob ~= nil) end
    if mjFrame.mobSpellsButton then mjFrame.mobSpellsButton:SetEnabled(mob ~= nil) end
    if mjFrame.duplicateMobButton then mjFrame.duplicateMobButton:SetEnabled(mob ~= nil) end
    if mjFrame.shareMobButton then mjFrame.shareMobButton:SetEnabled(mob ~= nil) end
    if mjFrame.mobProtectionButton then mjFrame.mobProtectionButton:SetEnabled(mob ~= nil and UI.GetCombatState().active) end
  end

  btnArmorType:SetScript("OnClick", function(_, button)
    local currentValue = mjFrame.currentArmorType or DEFAULT_MJ_ARMOR_TYPE
    local currentIndex = 1
    for optionIndex = 1, #MJ_ARMOR_TYPE_OPTIONS do
      if MJ_ARMOR_TYPE_OPTIONS[optionIndex].value == currentValue then
        currentIndex = optionIndex
        break
      end
    end

    local direction = (button == "RightButton") and -1 or 1
    local nextIndex = currentIndex + direction
    if nextIndex > #MJ_ARMOR_TYPE_OPTIONS then
      nextIndex = 1
    elseif nextIndex < 1 then
      nextIndex = #MJ_ARMOR_TYPE_OPTIONS
    end

    local nextArmorType = MJ_ARMOR_TYPE_OPTIONS[nextIndex].value
    local isSpecialArmor = normalize_armor_type(nextArmorType) == "special"
    local durabilityCurrent = nil
    local durabilityMax = nil
    local durabilityInfinite = false
    local rdaValue = 0
    local rdaCritValue = 0

    if isSpecialArmor then
      durabilityCurrent, durabilityMax, durabilityInfinite = parse_durability_input(
        trim(ebDurability:GetText() or ""),
        DEFAULT_MJ_DURABILITY_MAX,
        DEFAULT_MJ_DURABILITY_MAX,
        false
      )
      rdaValue = tonumber(trim(ebRda:GetText() or "")) or 0
      rdaCritValue = tonumber(trim(ebRdaCrit:GetText() or "")) or 0
    end

    refresh_survival_fields({
      hit_points = tonumber(trim(ebHitPoints:GetText())) or DEFAULT_MJ_HIT_POINTS,
      unconscious_at = ebUnconsciousAt and Core.parse_unconscious_at(ebUnconsciousAt:GetText()) or 0,
      armor_type = nextArmorType,
      durability_current = durabilityCurrent,
      durability_max = durabilityMax,
      durability_infinite = durabilityInfinite and true or false,
      rda = rdaValue,
      rda_crit = rdaCritValue,
    }, true)
  end)

  -- Reporter les rands du mob sélectionné dans sa fiche.
  mjFrame.RefreshRandFields = function(mobId)
    local STATE = get_state()
    local mob = STATE and STATE.mj_mobs and mobId and STATE.mj_mobs[mobId]
    mjFrame.npcGuid:SetText(mob and mob.npc_guid or "")
    mjFrame.mobCategory:SetText(mob and mob.category or "")
    mjFrame.mobSubcategory:SetText(mob and mob.subcategory or "")
    mjFrame.RefreshDamageFields(mob)
    if mjFrame.ebMaxHP then mjFrame.ebMaxHP:SetText(tostring(mob and mob.max_hit_points or DEFAULT_MJ_HIT_POINTS)) end
    if mob and mob.rands then
      ebPhyDef:SetText(mob.rands.PHY_DEF or "1-100")
      ebMagDef:SetText(mob.rands.MAG_DEF or "1-100")
      ebDodge:SetText(mob.rands.DODGE    or "1-100")
      ebDodgeBack:SetText(tostring(tonumber(mob.dodge_back_percent) or DEFAULT_MJ_DODGE_BACK_PERCENT))
      ebAtkPhy:SetText(mob.rands.ATK_PHY or "1-100")
      ebAtkMag:SetText(mob.rands.ATK_MAG or "1-100")
      ebSupport:SetText(mob.support_text or "1-100")
      ebCritOff:SetText(mob.crit_off_success and tostring(mob.crit_off_success) or "")
      ebCritDef:SetText(mob.crit_def_success and tostring(mob.crit_def_success) or "")
      ebECritOff:SetText(tostring(tonumber(mob.crit_off_failure_visual) or 0))
      ebECritDef:SetText(tostring(tonumber(mob.crit_def_failure_visual) or 0))
      refresh_survival_fields(mob)
    else
      ebPhyDef:SetText("1-100")
      ebMagDef:SetText("1-100")
      ebDodge:SetText("1-100")
      ebDodgeBack:SetText(tostring(DEFAULT_MJ_DODGE_BACK_PERCENT))
      ebAtkPhy:SetText("1-100")
      ebAtkMag:SetText("1-100")
      ebSupport:SetText("1-100")
      ebCritOff:SetText(tostring(DEFAULT_CRIT_THRESHOLD))
      ebCritDef:SetText(tostring(DEFAULT_CRIT_THRESHOLD))
      ebECritOff:SetText("0")
      ebECritDef:SetText("0")
      refresh_survival_fields({
        hit_points = DEFAULT_MJ_HIT_POINTS,
        armor_type = DEFAULT_MJ_ARMOR_TYPE,
        durability_current = DEFAULT_MJ_DURABILITY_MAX,
        durability_max = DEFAULT_MJ_DURABILITY_MAX,
        durability_infinite = false,
        rda = 0,
        rda_crit = 0,
      })
    end
  end

  -- Charger le mob à modifier dans le formulaire.
  mjFrame.EditMob = function(mobId)
    local STATE = get_state()
    if not STATE or not STATE.mj_mobs or not STATE.mj_mobs[mobId] then return end
    mjFrame.editingMobId = mobId
    local mob = STATE.mj_mobs[mobId]
    ebName:SetText(mob.name or "")
    ebNotes:SetText(mob.notes or "")
    mjFrame.RefreshRandFields(mobId)
  end

  mjFrame.editingMobId = nil
  mjFrame.RefreshDamageFields(nil)

  local function read_rand_fields()
    local function safe(v) return trim(v) ~= "" and trim(v) or "1-100" end
    return {
      PHY_DEF = safe(ebPhyDef:GetText()),
      MAG_DEF = safe(ebMagDef:GetText()),
      DODGE   = safe(ebDodge:GetText()),
      ATK_PHY = safe(ebAtkPhy:GetText()),
      ATK_MAG = safe(ebAtkMag:GetText()),
    }
  end

  local function read_crit_value(box)
    local raw = trim(box:GetText())
    if raw == "" then return nil end
    local value = tonumber(raw)
    if not value or value <= 0 then return nil end
    return math.floor(value)
  end

  local function read_failure_crit_value(box)
    local raw = trim(box and box:GetText() or "")
    if raw == "" then return 0 end
    local value = tonumber(raw)
    if not value then return 0 end
    value = math.floor(value)
    if value < 0 then
      return 0
    end
    return value
  end

  local function read_support_text()
    local value = trim(ebSupport and ebSupport:GetText() or "")
    return value ~= "" and value or "1-100"
  end

  local function read_dodge_back_percent()
    local value = tonumber(trim(ebDodgeBack and ebDodgeBack:GetText() or ""))
    if value == nil then
      return DEFAULT_MJ_DODGE_BACK_PERCENT
    end
    value = math.floor(value)
    if value < 0 then
      return 0
    end
    if value > 100 then
      return 100
    end
    return value
  end

  local function read_hit_points()
    local value = tonumber(trim(ebHitPoints and ebHitPoints:GetText() or ""))
    if value == nil then
      return DEFAULT_MJ_HIT_POINTS
    end
    value = math.floor(value)
    local minimum = Core.min_hit_points({ hit_points = value, unconscious_at = ebUnconsciousAt and ebUnconsciousAt:GetText() }, mjFrame.editingMobId and get_state().mj_mobs[mjFrame.editingMobId])
    if value < minimum then
      value = minimum
    end
    return value
  end

  local function read_survival_values()
    local durabilityCurrent, durabilityMax, durabilityInfinite, okDurability = parse_durability_input(
      trim(ebDurability and ebDurability:GetText() or ""),
      DEFAULT_MJ_DURABILITY_MAX,
      DEFAULT_MJ_DURABILITY_MAX,
      false
    )
    if not okDurability then
      durabilityCurrent = DEFAULT_MJ_DURABILITY_MAX
      durabilityMax = DEFAULT_MJ_DURABILITY_MAX
      durabilityInfinite = false
    end

    local survivalData = {
      hit_points = read_hit_points(),
      unconscious_at = ebUnconsciousAt and Core.parse_unconscious_at(ebUnconsciousAt:GetText()) or 0,
      armor_type = mjFrame.currentArmorType or DEFAULT_MJ_ARMOR_TYPE,
      armor_heavy_penalty = mjFrame.currentArmorPenalty,
      durability_current = durabilityCurrent,
      durability_max = durabilityMax or DEFAULT_MJ_DURABILITY_MAX,
      durability_infinite = durabilityInfinite and true or false,
      rda = read_failure_crit_value(ebRda),
      rda_crit = read_failure_crit_value(ebRdaCrit),
    }
    normalize_survival_data(survivalData, mjFrame.editingMobId and get_state().mj_mobs[mjFrame.editingMobId])
    return survivalData
  end

  local function read_support_flag()
    return read_support_text() ~= "1-100"
  end

  ebHitPoints:SetScript("OnEditFocusLost", function()
    refresh_survival_fields(read_survival_values(), true)
  end)
  ebDurability:SetScript("OnEditFocusLost", function()
    refresh_survival_fields(read_survival_values(), true)
  end)
  ebRda:SetScript("OnEditFocusLost", function()
    refresh_survival_fields(read_survival_values(), true)
  end)
  ebRdaCrit:SetScript("OnEditFocusLost", function()
    refresh_survival_fields(read_survival_values(), true)
  end)

  local lblMaxHP = W.Label(vitalityCard, L_get("mj_mob_max_hp"), 11)
  lblMaxHP:SetHeight(20)
  local ebMaxHP = StdUi:SimpleEditBox(vitalityCard, randFieldWidth, 20, tostring(DEFAULT_MJ_HIT_POINTS))
  place_mob_field(vitalityCard, lblMaxHP, ebMaxHP, 2, 34)
  ebMaxHP:SetMaxLetters(7)
  apply_editbox_theme(ebMaxHP)
  mjFrame.ebMaxHP = ebMaxHP

  local lblUnconscious = W.Label(vitalityCard, L_get("mj_mob_threshold_compact"), 11)
  lblUnconscious:SetHeight(20)
  ebUnconsciousAt = StdUi:SimpleEditBox(vitalityCard, randFieldWidth, 20, "0")
  place_mob_field(vitalityCard, lblUnconscious, ebUnconsciousAt, 1, 60)
  ebUnconsciousAt:SetMaxLetters(8)
  apply_editbox_theme(ebUnconsciousAt)
  W.Tooltip(ebUnconsciousAt, L_get("vitality_threshold_hint"))
  mjFrame.ebUnconsciousAt = ebUnconsciousAt
  mjFrame.vitalityStatus = W.Label(vitalityCard, "", 11, true)
  mjFrame.vitalityStatus:SetPoint("TOPRIGHT", vitalityCard, "TOPRIGHT", -12, -10)
  UI.RefreshMobVitality = function(mob)
    local current = mjFrame.editingMobId and get_state().mj_mobs[mjFrame.editingMobId]
    if current == mob then mjFrame.vitalityStatus:SetText(UI.VitalityStatusText(mob)) end
  end

  mjFrame.modifiersMobButton = W.NewButton(toolsCard, L_get("modifier_manager"), 110, function()
    local mob = mjFrame.editingMobId and get_state().mj_mobs[mjFrame.editingMobId]
    if mob then UI.OpenGMModifierManager(mob) end
  end)
  mjFrame.statesButton = W.NewButton(toolsCard, L_get("status_manage"), 110, function()
    local mob = mjFrame.editingMobId and get_state().mj_mobs[mjFrame.editingMobId]
    if mob then UI.OpenActorStatusManager(mob) end
  end)
  mjFrame.statesButton:SetPoint("TOPLEFT", toolsCard, "TOPLEFT", 12, -34)
  mjFrame.modifiersMobButton:SetPoint("LEFT", mjFrame.statesButton, "RIGHT", 6, 0)
  mjFrame.mobAttackButton = W.NewButton(toolsCard, L_get("mj_mob_attacks_compact"), 110, function()
    UI.OpenMobDamageEditor(mjFrame.editingMobId)
  end)
  mjFrame.mobAttackButton:SetPoint("LEFT", mjFrame.modifiersMobButton, "RIGHT", 6, 0)
  W.Tooltip(mjFrame.mobAttackButton, L_get("mj_mob_attacks"))
  mjFrame.mobSpellsButton = W.NewButton(toolsCard, L_get("mj_mob_spells"), 110, function()
    UI.OpenMobSpellBook(mjFrame.editingMobId)
  end)
  mjFrame.mobSpellsButton:SetPoint("TOPLEFT", mjFrame.statesButton, "BOTTOMLEFT", 0, -8)
  mjFrame.mobProtectionButton = W.NewButton(toolsCard, L_get("mj_protection_button"), 110, function()
    UI.OpenMobProtectionSetup(mjFrame.editingMobId)
  end)
  mjFrame.mobProtectionButton:SetPoint("LEFT", mjFrame.mobSpellsButton, "RIGHT", 6, 0)
  for _, button in ipairs({ mjFrame.statesButton, mjFrame.modifiersMobButton, mjFrame.mobAttackButton,
      mjFrame.mobSpellsButton, mjFrame.mobProtectionButton }) do
    button:SetHeight(21)
  end

  local btnSave = W.NewButton(editor, L_get("common_save"), 140, nil, true)
  btnSave:SetPoint("TOPLEFT", toolsCard, "BOTTOMLEFT", 12, -12)
  local btnDelete = W.NewButton(editor, L_get("common_delete"), 140)
  btnDelete:SetPoint("LEFT", btnSave, "RIGHT", 6, 0)
  local btnNew = W.NewButton(catalog, L_get("common_new"), 99, nil, true)
  btnNew:SetPoint("BOTTOMLEFT", 10, 98)
  mjFrame.duplicateMobButton = W.NewButton(catalog, L_get("mj_mob_duplicate"), 99, function()
    local state = get_state()
    local id = state and MJLogic.duplicate_mob(state, mjFrame.editingMobId)
    if not id then return end
    _G.EASY_SANALUNE_SAVED_STATE = state
    mjFrame.EditMob(id)
    RefreshMobList()
    if UI.MaybeAutoRefreshMJMobSync then UI.MaybeAutoRefreshMJMobSync() end
  end)
  mjFrame.duplicateMobButton:SetPoint("LEFT", btnNew, "RIGHT", 6, 0)
  mjFrame.duplicateMobButton:Disable()
  local btnImport = W.NewButton(catalog, L_get("common_import"), 99)
  btnImport:SetPoint("BOTTOMLEFT", 10, 70)
  mjFrame.shareMobButton = W.NewButton(catalog, L_get("mj_library_share"), 99, function()
    UI.OpenMobLibraryShare(mjFrame.editingMobId)
  end)
  mjFrame.shareMobButton:SetPoint("LEFT", btnImport, "RIGHT", 6, 0)
  mjFrame.shareMobButton:Disable()

  local chooseActive = W.NewButton(actions, L_get("mj_choose_mob"), 168, function()
    UI.OpenActiveMobPicker(function(id)
      local state = get_state()
      state.mj_active_mob_id = id
      _G.EASY_SANALUNE_SAVED_STATE = state
      RefreshMobList()
    end)
  end)
  chooseActive:SetPoint("TOPLEFT", activeMobLabel, "BOTTOMLEFT", 0, -6)
  mjFrame.mobCastButton = W.NewButton(actions, L_get("mj_mob_spell_cast"), 168, function()
    UI.OpenMobCastPicker(get_state().mj_active_mob_id)
  end, true)
  mjFrame.mobCastButton:SetPoint("LEFT", chooseActive, "RIGHT", 6, 0)
  mjFrame.attackSummary = W.Label(actions, "", 10)
  mjFrame.attackSummary:SetPoint("TOPLEFT", chooseActive, "BOTTOMLEFT", 0, -8)
  mjFrame.attackSummary:SetPoint("RIGHT", actions, "RIGHT", -9, 0)
  mjFrame.attackSummary:SetHeight(22)
  local lblAttack = W.Label(actions, L_get("mj_attack_section"), 12, true)
  lblAttack:SetPoint("TOPLEFT", mjFrame.attackSummary, "BOTTOMLEFT", 0, -12)

  local attackBackCheck = StdUi:Checkbox(actions, L_get("mj_attack_back"), 124, 18)
  attackBackCheck:SetPoint("TOPLEFT", lblAttack, "BOTTOMLEFT", 0, -5)
  apply_checkbox_theme(attackBackCheck)

  local attackComboCheck = StdUi:Checkbox(actions, L_get("mj_attack_combo"), 124, 18)
  attackComboCheck:SetPoint("TOPLEFT", attackBackCheck, "TOPRIGHT", 8, 0)
  apply_checkbox_theme(attackComboCheck)

  local attackNoDodgeCheck = StdUi:Checkbox(actions, L_get("mj_attack_no_dodge"), 124, 18)
  attackNoDodgeCheck:SetPoint("TOPLEFT", attackBackCheck, "BOTTOMLEFT", 0, -2)
  apply_checkbox_theme(attackNoDodgeCheck)

  local attackNoDefenseCheck = StdUi:Checkbox(actions, L_get("mj_attack_no_defense"), 124, 18)
  attackNoDefenseCheck:SetPoint("TOPLEFT", attackComboCheck, "BOTTOMLEFT", 0, -2)
  apply_checkbox_theme(attackNoDefenseCheck)
  local attackMentalCheck = StdUi:Checkbox(actions, L_get("mj_attack_mental"), 124, 18)
  attackMentalCheck:SetPoint("TOPLEFT", attackNoDodgeCheck, "BOTTOMLEFT", 0, -2)
  apply_checkbox_theme(attackMentalCheck)

  attackNoDodgeCheck:HookScript("OnClick", function(self)
    if self:GetChecked() then
      attackNoDefenseCheck:SetChecked(false)
      if attackNoDefenseCheck.esCheckTex then
        attackNoDefenseCheck.esCheckTex:SetShown(false)
      end
    end
  end)
  attackNoDefenseCheck:HookScript("OnClick", function(self)
    if self:GetChecked() then
      attackNoDodgeCheck:SetChecked(false)
      if attackNoDodgeCheck.esCheckTex then
        attackNoDodgeCheck.esCheckTex:SetShown(false)
      end
    end
  end)

  local attackTargetWidth = 125
  local attackButtonWidth = 70
  local function ensure_attack_targets_state()
    local STATE = get_state()
    if not STATE then
      return nil
    end
    local cleanTargets = sanitize_mj_player_targets(STATE)
    sanitize_mj_selected_target(STATE, cleanTargets)
    return STATE
  end

  local targetDropBtn = CreateFrame("Button", nil, actions, "BackdropTemplate")
  UI.Widgets.Border(targetDropBtn)
  targetDropBtn:SetSize(attackTargetWidth, 20)
  targetDropBtn:SetPoint("TOPLEFT", attackMentalCheck, "BOTTOMLEFT", 0, -6)
  targetDropBtn:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
    insets   = { left = 2, right = 2, top = 2, bottom = 2 },
  })
  UI.Theme:Color(targetDropBtn, "SetBackdropColor", "BG_BTN")
  UI.Theme:Color(targetDropBtn, "SetBackdropBorderColor", "BORDER_FOCUS")

  local targetNameLeft, targetNameRight = 6, 16
  local targetDropNameFs = targetDropBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  targetDropNameFs:SetPoint("LEFT", targetDropBtn, "LEFT", targetNameLeft, 0)
  targetDropNameFs:SetPoint("RIGHT", targetDropBtn, "RIGHT", -targetNameRight, 0)
  targetDropNameFs:SetJustifyH("LEFT")
  targetDropNameFs:SetWordWrap(false)
  UI.Theme:Color(targetDropNameFs, "SetTextColor", "TEXT")

  local targetDropArrowFs = targetDropBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  targetDropArrowFs:SetPoint("RIGHT", targetDropBtn, "RIGHT", -6, 0)
  targetDropArrowFs:SetText("v")
  UI.Theme:Color(targetDropArrowFs, "SetTextColor", "TEXT")

  local nameMeasure = targetDropBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nameMeasure:Hide()
  local fullTargetName, targetTooltipText
  local function hide_target_tooltip(owner)
    if UI.Tooltip:IsOwned(owner) then UI.Tooltip:Hide() end
  end
  local function show_target_tooltip(owner, text)
    if not text then hide_target_tooltip(owner); return end
    UI.Tooltip:SetOwner(owner, "ANCHOR_RIGHT")
    UI.Tooltip:SetThemeText(text, "TEXT")
    UI.Tooltip:Show()
  end
  local function fit_target_name(name, fontString, available)
    local fullLabel = INTERNALS.escape_chat_message(name)
    nameMeasure:SetFont(fontString:GetFont())
    nameMeasure:SetText(fullLabel)
    if nameMeasure:GetStringWidth() <= available then return fullLabel end
    local prefix, label = name
    repeat
      prefix = Text.utf8_prefix(prefix, #prefix - 1)
      label = INTERNALS.escape_chat_message(trim(prefix)) .. "…"
      nameMeasure:SetText(label)
    until prefix == "" or nameMeasure:GetStringWidth() <= available
    if nameMeasure:GetStringWidth() > available then label = "" end
    return label, fullLabel
  end
  local function update_target_text()
    local label
    if fullTargetName then
      local available = targetDropBtn:GetWidth() - targetNameLeft - targetNameRight
      label, targetTooltipText = fit_target_name(fullTargetName, targetDropNameFs, available)
    else
      label, targetTooltipText = L_get("mj_attack_target_none"), nil
    end
    targetDropNameFs:SetText(label)
    if targetDropBtn:IsVisible() and targetDropBtn:IsMouseOver() then show_target_tooltip(targetDropBtn, targetTooltipText) end
  end
  targetDropBtn:HookScript("OnSizeChanged", update_target_text)
  targetDropBtn:HookScript("OnEnter", function(self) show_target_tooltip(self, targetTooltipText) end)
  targetDropBtn:HookScript("OnLeave", hide_target_tooltip)
  targetDropBtn:HookScript("OnHide", hide_target_tooltip)

  local splitActionButtonWidth = math.floor((actions:GetWidth() - 2 * 13 - 6) / 2)
  local btnResetMobs = W.NewButton(catalog, L_get("mj_reset_mobs_button"), 204)
  btnResetMobs:SetPoint("BOTTOMLEFT", 10, 14)
  local btnResetTargets = W.NewButton(actions, L_get("mj_reset_targets_button"), splitActionButtonWidth)
  local function update_mj_reset_buttons_visibility(state)
    local current = state or get_state()
    btnResetMobs:SetShown(has_mj_mobs_to_reset(current))
    btnResetTargets:SetShown(has_mj_targets_to_reset(current))
  end
  mjFrame.UpdateResetButtonsVisibility = update_mj_reset_buttons_visibility

  local attackTargetDropdown = nil
  local function close_attack_target_dropdown()
    if attackTargetDropdown then
      attackTargetDropdown:Hide()
    end
  end

  local function refresh_attack_target_dropdown_label()
    local STATE = ensure_attack_targets_state()
    local selected = STATE and trim(STATE.mj_selected_target) or ""
    fullTargetName = selected ~= "" and Text.sanitize_single_line(get_display_name_for(selected)) or nil
    update_target_text()

    update_mj_reset_buttons_visibility(STATE)
  end

  local function open_attack_target_dropdown()
    local STATE = ensure_attack_targets_state()
    if not STATE then
      return
    end

    if not attackTargetDropdown then
      attackTargetDropdown = CreateFrame("Frame", "EasySanaluneMJTargetDrop", UIParent, "BackdropTemplate")
      attackTargetDropdown:SetFrameStrata("TOOLTIP")
      attackTargetDropdown:SetFrameLevel(500)
      attackTargetDropdown:EnableMouse(true)
      attackTargetDropdown:SetClampedToScreen(true)
      UI.Widgets.DialogSurface(attackTargetDropdown)
    end

    clear_widget_rows(attackTargetDropdown.rows)
    attackTargetDropdown.rows = {}

    local targets = STATE.mj_player_targets or {}
    local rowH, inset = 20, 6
    local yOff = -inset

    for i = 1, #targets do
      local playerName = targets[i]
      local isSelected = trim(STATE.mj_selected_target) ~= "" and player_names_equal(trim(STATE.mj_selected_target), playerName)
      local row = W.MenuButton(attackTargetDropdown, "", attackTargetWidth - 2 * inset, rowH, isSelected)
      row:SetPoint("TOPLEFT", attackTargetDropdown, "TOPLEFT", inset, yOff)
      local name = Text.sanitize_single_line(get_display_name_for(playerName))
      local label, tooltip = fit_target_name(name, row.text, row.text:GetWidth())
      row:SetText(label)
      if tooltip then
        row:HookScript("OnEnter", function(self) show_target_tooltip(self, tooltip) end)
        row:HookScript("OnLeave", hide_target_tooltip)
        row:HookScript("OnHide", hide_target_tooltip)
      end

      row:SetScript("OnClick", function()
        local S = ensure_attack_targets_state()
        if not S then
          return
        end
        S.mj_selected_target = playerName
        _G.EASY_SANALUNE_SAVED_STATE = S
        refresh_attack_target_dropdown_label()
        close_attack_target_dropdown()
      end)

      attackTargetDropdown.rows[#attackTargetDropdown.rows + 1] = row
      yOff = yOff - rowH - 2
    end

    local totalH = math.max(24, #targets * (rowH + 2) + 2 * inset - 2)
    attackTargetDropdown:SetSize(attackTargetWidth, totalH)
    attackTargetDropdown:ClearAllPoints()
    attackTargetDropdown:SetPoint("TOPLEFT", targetDropBtn, "BOTTOMLEFT", 0, -2)
    attackTargetDropdown:Show()
  end

  targetDropBtn:SetScript("OnClick", function()
    if attackTargetDropdown and attackTargetDropdown:IsShown() then
      close_attack_target_dropdown()
    else
      open_attack_target_dropdown()
    end
  end)

  local ebTargetManage = StdUi:SimpleEditBox(actions, attackTargetWidth, 20, "")
  ebTargetManage:SetPoint("TOPLEFT", targetDropBtn, "BOTTOMLEFT", 0, -6)
  apply_editbox_theme(ebTargetManage)
  ebTargetManage:SetText("")
  mjFrame.ebAttackTargetManage = ebTargetManage

  local btnTargetAdd = StdUi:Button(actions, attackButtonWidth, 20, L_get("mj_attack_target_add"))
  btnTargetAdd:SetPoint("LEFT", ebTargetManage, "RIGHT", 6, 0)
  apply_button_theme(btnTargetAdd)

  local btnTargetRemove = StdUi:Button(actions, attackButtonWidth, 20, L_get("mj_attack_target_remove"))
  btnTargetRemove:SetPoint("LEFT", btnTargetAdd, "RIGHT", 6, 0)
  apply_button_theme(btnTargetRemove)

  local btnTargetGroupFill = StdUi:Button(actions, splitActionButtonWidth, 20, L_get("mj_attack_target_group_fill"))
  btnTargetGroupFill:SetPoint("TOPLEFT", ebTargetManage, "BOTTOMLEFT", 0, -4)
  apply_button_theme(btnTargetGroupFill)

  local btnRefreshMobs = W.NewButton(catalog, L_get("mj_refresh_mobs_button"), 204)
  btnRefreshMobs:SetPoint("BOTTOMLEFT", 10, 42)
  btnResetTargets:SetPoint("LEFT", btnTargetGroupFill, "RIGHT", 6, 0)

  local btnAtkPhys = StdUi:Button(actions, attackButtonWidth, 20, L_get("mj_attack_btn_phy"))
  btnAtkPhys:SetPoint("LEFT", targetDropBtn, "RIGHT", 6, 0)
  apply_button_theme(btnAtkPhys, true)

  local btnAtkMag = StdUi:Button(actions, attackButtonWidth, 20, L_get("mj_attack_btn_mag"))
  btnAtkMag:SetPoint("LEFT", btnAtkPhys, "RIGHT", 6, 0)
  apply_button_theme(btnAtkMag)

  -- Aligner les boutons d’attaque et de gestion des cibles sur les bords du panneau.
  local function layout_attacks()
    local available = math.max(24, actions:GetWidth() - 28)
    local cell = math.max(1, math.floor((available - 12) / 4))
    local pair = math.max(1, (available - 6) / 2)
    attackTargetWidth = available - 12 - 2 * cell
    targetDropBtn:SetWidth(attackTargetWidth)
    for _, button in ipairs({ btnAtkPhys, btnAtkMag, btnTargetAdd, btnTargetRemove }) do
      button:SetWidth(cell)
    end
    ebTargetManage:SetWidth(pair)
    for _, button in ipairs({ btnTargetGroupFill, btnResetTargets }) do
      button:SetWidth(pair)
    end
  end
  mjFrame.attackControls = {
    target = targetDropBtn, physical = btnAtkPhys, magic = btnAtkMag,
    back = attackBackCheck, combo = attackComboCheck, noDodge = attackNoDodgeCheck, noDefense = attackNoDefenseCheck, mental = attackMentalCheck,
    targetInput = ebTargetManage, add = btnTargetAdd, remove = btnTargetRemove,
    group = btnTargetGroupFill, sync = btnRefreshMobs, resetMobs = btnResetMobs, resetTargets = btnResetTargets,
  }
  actions:HookScript("OnSizeChanged", layout_attacks)
  layout_attacks()

  local function get_selected_attack_target_name()
    local STATE = ensure_attack_targets_state()
    if not STATE then
      return ""
    end
    return trim(STATE.mj_selected_target)
  end

  local function show_reset_confirm(dialogKey, text, onAccept)
    if type(StaticPopupDialogs) ~= "table" then
      if onAccept then
        onAccept()
      end
      return
    end

    StaticPopupDialogs[dialogKey] = {
      text = text,
      button1 = L_get("ui_reset_profile_popup_confirm"),
      button2 = L_get("common_cancel"),
      OnAccept = function()
        if onAccept then
          onAccept()
        end
      end,
      timeout = 0,
      whileDead = true,
      hideOnEscape = false,
      preferredIndex = 3,
    }
    UI.Widgets.ShowConfirmation(dialogKey)
  end

  btnTargetAdd:SetScript("OnClick", function()
    local STATE = ensure_attack_targets_state()
    if not STATE then
      return
    end
    local newName = trim(ebTargetManage:GetText())
    if newName == "" then
      return
    end
    newName = resolve_player_name(newName, STATE)

    local exists = false
    for i = 1, #STATE.mj_player_targets do
      if player_names_equal(STATE.mj_player_targets[i], newName) then
        exists = true
        newName = STATE.mj_player_targets[i]
        break
      end
    end

    if not exists then
      STATE.mj_player_targets[#STATE.mj_player_targets + 1] = newName
      L_print("mj_target_added", newName)
    end
    STATE.mj_selected_target = newName
    _G.EASY_SANALUNE_SAVED_STATE = STATE
    ebTargetManage:SetText("")
    refresh_attack_target_dropdown_label()
    close_attack_target_dropdown()
    update_mj_reset_buttons_visibility(STATE)
    if UI.UpdateCombatTrackedPlayers then
      UI.UpdateCombatTrackedPlayers(STATE.mj_player_targets, true)
    end
  end)

  btnTargetRemove:SetScript("OnClick", function()
    local STATE = ensure_attack_targets_state()
    if not STATE then
      return
    end
    local selected = trim(STATE.mj_selected_target)
    if selected == "" then
      L_print("mj_target_remove_missing")
      return
    end

    for i = #STATE.mj_player_targets, 1, -1 do
      if player_names_equal(STATE.mj_player_targets[i], selected) then
        table.remove(STATE.mj_player_targets, i)
      end
    end

    L_print("mj_target_removed", selected)
    STATE.mj_selected_target = STATE.mj_player_targets[1] or nil
    _G.EASY_SANALUNE_SAVED_STATE = STATE
    refresh_attack_target_dropdown_label()
    close_attack_target_dropdown()
    update_mj_reset_buttons_visibility(STATE)
    if UI.UpdateCombatTrackedPlayers then
      UI.UpdateCombatTrackedPlayers(STATE.mj_player_targets, true)
    end
  end)

  btnTargetGroupFill:SetScript("OnClick", function()
    local STATE = ensure_attack_targets_state()
    if not STATE then
      return
    end

    STATE.mj_player_targets = collect_group_player_names()
    STATE.mj_selected_target = STATE.mj_player_targets[1] or nil
    _G.EASY_SANALUNE_SAVED_STATE = STATE
    refresh_attack_target_dropdown_label()
    close_attack_target_dropdown()
    update_mj_reset_buttons_visibility(STATE)
    if UI.UpdateCombatTrackedPlayers then
      UI.UpdateCombatTrackedPlayers(STATE.mj_player_targets, true)
    end
  end)

  btnRefreshMobs:SetScript("OnClick", function()
    if UI.SendMJMobSync and UI.SendMJMobSync() then
      L_print("mj_mobs_sync_sent")
    else
      L_print("mj_mobs_sync_failed")
    end
  end)

  btnResetMobs:SetScript("OnClick", function()
    local STATE = get_state()
    if not STATE then
      return
    end

    if not has_mj_mobs_to_reset(STATE) then
      L_print("mj_reset_mobs_nothing")
      return
    end

    show_reset_confirm("EASYSANALUNE_MJ_RESET_MOBS", L_get("mj_reset_mobs_confirm_text"), function()
      STATE.mj_mobs = {}
      STATE.mj_active_mob_id = nil
      mjFrame.editingMobId = nil
      ebName:SetText("")
      ebNotes:SetText("")
      mjFrame.RefreshRandFields(nil)
      _G.EASY_SANALUNE_SAVED_STATE = STATE
      RefreshMobList()
      update_mj_reset_buttons_visibility(STATE)
    end)
  end)

  btnResetTargets:SetScript("OnClick", function()
    local STATE = ensure_attack_targets_state()
    if not STATE then
      return
    end

    if not has_mj_targets_to_reset(STATE) then
      L_print("mj_reset_targets_nothing")
      return
    end

    show_reset_confirm("EASYSANALUNE_MJ_RESET_TARGETS", L_get("mj_reset_targets_confirm_text"), function()
      STATE.mj_player_targets = {}
      STATE.mj_selected_target = nil
      _G.EASY_SANALUNE_SAVED_STATE = STATE
      ebTargetManage:SetText("")
      refresh_attack_target_dropdown_label()
      close_attack_target_dropdown()
      update_mj_reset_buttons_visibility(STATE)
      if UI.UpdateCombatTrackedPlayers then
        UI.UpdateCombatTrackedPlayers(STATE.mj_player_targets, true)
      end
    end)
  end)

  ebTargetManage:SetScript("OnEnterPressed", function(self)
    btnTargetAdd:Click()
    self:ClearFocus()
  end)

  refresh_attack_target_dropdown_label()

  local function attack(key)
    doMJAttack(get_selected_attack_target_name(), key, attackBackCheck:GetChecked(),
      attackComboCheck:GetChecked(), attackNoDodgeCheck:GetChecked(), attackNoDefenseCheck:GetChecked(), attackMentalCheck:GetChecked())
  end
  btnAtkPhys:SetScript("OnClick", function() attack("ATK_PHY") end)
  btnAtkMag:SetScript("OnClick", function() attack("ATK_MAG") end)

  mjFrame.CreateMobGroup = function(parentCategory)
    local state = get_state()
    if not state or not state.mj_enabled then return end
    UI.OpenMobGroupEditor(parentCategory, function(name)
      if get_state() ~= state or not state.mj_enabled then return false end
      local category, subcategory = MJLogic.register_mob_group(state, parentCategory or name, parentCategory and name)
      unfold_mob_group(category, subcategory)
      _G.EASY_SANALUNE_SAVED_STATE = state
      RefreshMobList()
      return true
    end)
  end

  mjFrame.ManageMobGroup = function(category, subcategory)
    local state = get_state()
    if not state or not state.mj_enabled then return end
    local function change(name)
      if get_state() ~= state or not state.mj_enabled then return false end
      local changed, reason = MJLogic.change_mob_group(state, category, subcategory, name)
      if not changed then
        L_print(reason or "mj_mob_group_missing")
        return false
      end

      local categoryInput, subcategoryInput = mjFrame.mobCategory, mjFrame.mobSubcategory
      if MJLogic.mob_category(categoryInput:GetText()) == category then
        if subcategory then
          if MJLogic.mob_category(subcategoryInput:GetText()) == subcategory then subcategoryInput:SetText(name or "") end
        else
          categoryInput:SetText(name or "")
          if not name then subcategoryInput:SetText("") end
        end
      end

      foldedMobGroups[mob_group_key(category, subcategory)] = nil
      if subcategory then unfold_mob_group(category, name) else unfold_mob_group(name) end
      _G.EASY_SANALUNE_SAVED_STATE = state
      RefreshMobList()
      return true
    end
    UI.OpenMobGroupEditor(subcategory and category, change, subcategory or category,
      function() return change(nil) end, function(export) return UI.OpenMobGroupShare(category, subcategory, export) end)
  end

  -- Les nouveaux mobs utilisent le même formulaire quel que soit leur groupe.
  mjFrame.CreateMob = function(category, subcategory)
    local STATE = get_state()
    if not STATE or not STATE.mj_enabled then return end
    category, subcategory = MJLogic.register_mob_group(STATE, category, subcategory)
    if type(STATE.mj_mobs) ~= "table" then STATE.mj_mobs = {} end
    local newId = next_mob_id(STATE)
    local mob = {
      name = L_get("mj_new_mob_name"), notes = "", category = category, subcategory = subcategory,
      hit_points = DEFAULT_MJ_HIT_POINTS, armor_type = DEFAULT_MJ_ARMOR_TYPE,
      rands = { PHY_DEF = "1-100", MAG_DEF = "1-100", DODGE = "1-100", ATK_PHY = "1-100", ATK_MAG = "1-100" },
      crit_off_success = DEFAULT_CRIT_THRESHOLD, crit_def_success = DEFAULT_CRIT_THRESHOLD,
      dodge_back_percent = DEFAULT_MJ_DODGE_BACK_PERCENT, support_text = "1-100",
    }
    MJLogic.normalize_mob(mob)
    STATE.mj_mobs[newId] = mob
    STATE.mj_active_mob_id = newId
    _G.EASY_SANALUNE_SAVED_STATE = STATE
    unfold_mob_group(category, subcategory)
    mjFrame.EditMob(newId)
    RefreshMobList()
  end
  btnNew:SetScript("OnClick", function() mjFrame.CreateMob() end)

  btnSave:SetScript("OnClick", function()
    local STATE = get_state()
    if not STATE then return end
    local name = trim(ebName:GetText())
    if name == "" then
      L_print("mj_mob_name_required")
      return
    end
    local notes = trim(ebNotes:GetText())
    local category = MJLogic.mob_category(mjFrame.mobCategory:GetText())
    local subcategory = MJLogic.mob_category(mjFrame.mobSubcategory:GetText())
    if subcategory and not category then L_print("mj_mob_category_required"); return end
    local rawGuid = trim(mjFrame.npcGuid:GetText())
    local npcGuid = MJLogic.npc_guid(rawGuid)
    if rawGuid ~= "" and not npcGuid then L_print("mj_npc_guid_invalid"); return end
    if npcGuid and UI.IsMobNPCGuidUsed(mjFrame.editingMobId, npcGuid) then L_print("mj_npc_guid_used"); return end
    local rands = read_rand_fields()
    local critOff = read_crit_value(ebCritOff)
    local critDef = read_crit_value(ebCritDef)
    local ecritOff = read_failure_crit_value(ebECritOff)
    local ecritDef = read_failure_crit_value(ebECritDef)
    local dodgeBackPercent = read_dodge_back_percent()
    if Core.parse_unconscious_at(ebUnconsciousAt:GetText()) == nil then L_print("vitality_threshold_invalid"); return end
    local survival = read_survival_values()
    local maxHP = Core.Damage.amount(ebMaxHP:GetText())
    if not maxHP or maxHP == 0 then L_print("mj_mob_max_hp_invalid"); return end
    survival.hit_points = math.min(survival.hit_points, Core.Modifiers.maximum(survival, mjFrame.editingMobId and STATE.mj_mobs[mjFrame.editingMobId], maxHP))
    if type(STATE.mj_mobs) ~= "table" then STATE.mj_mobs = {} end
    if mjFrame.editingMobId and STATE.mj_mobs[mjFrame.editingMobId] then
      local mob = STATE.mj_mobs[mjFrame.editingMobId]
      if npcGuid ~= mob.npc_guid then
        mob.npc_guid, mob.npc_unit_guid, mob.npc_name = npcGuid, nil, nil
        UI.RefreshMobNPCLink()
      end
      if UI.UpdateActorVitality then UI.UpdateActorVitality(mob) end
      mob.name  = name
      mob.notes = notes
      mob.category, mob.subcategory = category, subcategory
      mob.rands = rands
      mob.crit_off_success = critOff
      mob.crit_def_success = critDef
      mob.crit_off_failure_visual = ecritOff
      mob.crit_def_failure_visual = ecritDef
      mob.dodge_back_percent = dodgeBackPercent
      mob.hit_points, mob.max_hit_points = survival.hit_points, maxHP
      mob.unconscious_at = survival.unconscious_at
      local changedArmor = mob.armor_type ~= survival.armor_type or survival.armor_type == "special" and
        (mob.durability_max ~= survival.durability_max or mob.durability_infinite ~= survival.durability_infinite or mob.rda ~= survival.rda or mob.rda_crit ~= survival.rda_crit)
      if changedArmor then mob.original_armor = Core.full_armor_snapshot(survival) else Core.get_mob_original_armor(mob) end
      mob.armor_type, mob.armor_heavy_penalty = survival.armor_type, survival.armor_heavy_penalty
      mob.durability_current = survival.durability_current
      mob.durability_max = survival.durability_max
      mob.durability_infinite = survival.durability_infinite
      mob.rda = survival.rda
      mob.rda_crit = survival.rda_crit
      mob.is_support = read_support_flag()
      mob.support_text = read_support_text()
    else
      local newId = next_mob_id(STATE)
      STATE.mj_mobs[newId] = {
        name = name,
        npc_guid = npcGuid,
        notes = notes, category = category, subcategory = subcategory,
        rands = rands,
        crit_off_success = critOff,
        crit_def_success = critDef,
        crit_off_failure_visual = ecritOff,
        crit_def_failure_visual = ecritDef,
        dodge_back_percent = dodgeBackPercent,
        hit_points = survival.hit_points, max_hit_points = maxHP,
        unconscious_at = survival.unconscious_at,
        armor_type = survival.armor_type, armor_heavy_penalty = survival.armor_heavy_penalty,
        durability_current = survival.durability_current,
        durability_max = survival.durability_max,
        durability_infinite = survival.durability_infinite,
        rda = survival.rda,
        rda_crit = survival.rda_crit,
        is_support = read_support_flag(),
        support_text = read_support_text(),
      }
      MJLogic.normalize_mob(STATE.mj_mobs[newId])
      mjFrame.editingMobId, STATE.mj_active_mob_id = newId, newId
    end
    if UI.UpdateActorVitality then UI.UpdateActorVitality(STATE.mj_mobs[mjFrame.editingMobId]) end
    mjFrame.RefreshDamageFields(STATE.mj_mobs[mjFrame.editingMobId], true)
    MJLogic.register_mob_group(STATE, category, subcategory)
    unfold_mob_group(category, subcategory)
    _G.EASY_SANALUNE_SAVED_STATE = STATE
    RefreshMobList()
  end)

  btnDelete:SetScript("OnClick", function()
    local STATE = get_state()
    if not STATE then return end
    if not mjFrame.editingMobId or not (STATE.mj_mobs or {})[mjFrame.editingMobId] then
      L_print("mj_no_mob_selected")
      return
    end
    STATE.mj_mobs[mjFrame.editingMobId] = nil
    if STATE.mj_active_mob_id == mjFrame.editingMobId then
      STATE.mj_active_mob_id = nil
    end
    mjFrame.editingMobId = nil
    ebName:SetText("")
    ebNotes:SetText("")
    mjFrame.RefreshRandFields(nil)
    _G.EASY_SANALUNE_SAVED_STATE = STATE
    RefreshMobList()
  end)

  btnImport:SetScript("OnClick", function()
    if mjFrame.OpenImportModal then mjFrame.OpenImportModal() end
  end)

  -- Les commandes de combat partagent le panneau des demandes reçues.
  local combatPanel = UI.CreateMJCombatPanel(combatPage, build_combat_history_entry_text)
  combatPanel:SetPoint("TOPLEFT", actions, "TOPRIGHT", 10, 0)
  combatPanel:SetPoint("BOTTOMRIGHT", combatPage, "BOTTOMRIGHT")
  mjFrame.combatPanel = combatPanel
  local btnHistory = combatPanel.historyButton
  local btnResetPending = combatPanel.resetRequestsButton
  update_mj_reset_buttons_visibility()

  local notifScroll = StdUi:ScrollFrame(combatPanel.requestsHost, 320, 100)
  notifScroll:ClearAllPoints()
  notifScroll:SetAllPoints(combatPanel.requestsHost)
  apply_scrollbar_theme(notifScroll)
  mjFrame.notifScroll = notifScroll
  mjFrame.notifContent = notifScroll.scrollChild
  mjFrame.notifRows = {}

  local function ensure_mj_frame_fits()
    local top, bottom = editor:GetTop(), btnSave:GetBottom()
    if top and bottom then editor:SetHeight(math.max(390, top - bottom + 16)) end
  end
  mjFrame.ensure_layout = ensure_mj_frame_fits
  mjFrame:HookScript("OnShow", ensure_mj_frame_fits)

  local historyModal = nil
  local function open_history_modal()
    local history = UI.GetActionHistory and UI.GetActionHistory() or {}

    if not historyModal then
      historyModal = CreateFrame("Frame", "EasySanaluneMJHistoryModal", UIParent, "BackdropTemplate")
      historyModal:SetSize(430, 320)
      historyModal:SetFrameStrata("DIALOG")
      historyModal:SetFrameLevel(220)
      historyModal:EnableMouse(true)
      historyModal:SetClampedToScreen(true)
      apply_panel_theme(historyModal)
      make_modal_draggable(historyModal, "mj_history_modal")
      historyModal:Hide()

      local title = historyModal:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
      title:SetPoint("TOP", historyModal, "TOP", 0, -12)
      title:SetText(L_get("mj_history_title"))
      style_font_string(title, true)

      local btnResetHistory = StdUi:Button(historyModal, 96, 18, L_get("mj_history_clear"))
      btnResetHistory:SetPoint("TOPRIGHT", historyModal, "TOPRIGHT", -36, -12)
      apply_button_theme(btnResetHistory)
      btnResetHistory:SetScript("OnClick", function()
        if type(UI.actionHistory) == "table" then
          for i = #UI.actionHistory, 1, -1 do
            UI.actionHistory[i] = nil
          end
        end
        if historyModal and historyModal:IsShown() then
          open_history_modal()
        end
      end)

      local scroll = StdUi:ScrollFrame(historyModal, 396, 228)
      scroll:SetPoint("TOPLEFT", historyModal, "TOPLEFT", 14, -38)
      apply_scrollbar_theme(scroll)
      historyModal.scroll = scroll

      create_close_button(historyModal, function()
        historyModal:Hide()
      end, {
        size = 22,
        xOffset = -8,
        yOffset = -8,
        textOffsetY = 1,
      })
    end

    local content = historyModal.scroll and historyModal.scroll.scrollChild
    if not content then
      return
    end

    historyModal.rows = historyModal.rows or {}
    local rows = historyModal.rows

    local yOffset = 0
    if #history == 0 then
      for i = 1, #rows do
        rows[i]:Hide()
      end
      if not historyModal.emptyFs then
        historyModal.emptyFs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        historyModal.emptyFs:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -8)
        style_font_string(historyModal.emptyFs)
      end
      historyModal.emptyFs:SetText(L_get("mj_history_empty"))
      historyModal.emptyFs:Show()
      yOffset = -32
    else
      if historyModal.emptyFs then
        historyModal.emptyFs:Hide()
      end
      for i = 1, #history do
        local entry = history[i]
        local row = rows[i]
        if not row then
          row = CreateFrame("Frame", nil, content, "BackdropTemplate")
          row:SetSize(372, 48)
          row:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
          })
          UI.Theme:Color(row, "SetBackdropColor", "BG_ROW")
          UI.Theme:Color(row, "SetBackdropBorderColor", "BORDER_FOCUS")

          local textFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
          textFs:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -6)
          textFs:SetPoint("RIGHT", row, "RIGHT", -88, 0)
          textFs:SetJustifyH("LEFT")
          textFs:SetJustifyV("TOP")
          style_font_string(textFs)
          row.textFs = textFs

          local replayBtn = StdUi:Button(row, 72, 18, L_get("mj_history_replay"))
          replayBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)
          apply_button_theme(replayBtn, true)
          row.replayBtn = replayBtn

          rows[i] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, yOffset)
        row.textFs:SetText(build_history_entry_text(entry))

        if entry.replay then
          row.replayBtn:Show()
          row.replayBtn:SetScript("OnClick", function()
            if UI.ReplayActionHistoryEntry and UI.ReplayActionHistoryEntry(entry) then
              L_print("mj_history_replay_success")
              historyModal:Hide()
              if RefreshNotifications then
                RefreshNotifications()
              end
            else
              L_print("mj_history_replay_failed")
            end
          end)
        else
          row.replayBtn:Hide()
          row.replayBtn:SetScript("OnClick", nil)
        end

        row:Show()
        yOffset = yOffset - 54
      end
      for i = #history + 1, #rows do
        rows[i]:Hide()
      end
    end

    content:SetHeight(math.max(40, -yOffset + 8))
    apply_modal_position(historyModal, "mj_history_modal")
    historyModal:Show()
  end

  btnHistory:SetScript("OnClick", function()
    open_history_modal()
  end)

  btnResetPending:SetScript("OnClick", function()
    if type(UI.pendingMJRequests) == "table" then
      for k in pairs(UI.pendingMJRequests) do
        UI.pendingMJRequests[k] = nil
      end
      UI.ClearExpiredSpellChecks()
    end
    CloseMobDropdown()
    if RefreshNotifications then
      RefreshNotifications()
    end
  end)

  ------------------------------------------------------------
  -- Import de fiche
  ------------------------------------------------------------
  local importModal = CreateFrame("Frame", "EasySanaluneImportModal", UIParent, "BackdropTemplate")
  importModal:SetSize(430, 260)
  importModal:SetFrameStrata("DIALOG")
  importModal:SetFrameLevel(200)
  importModal:EnableMouse(true)
  importModal:SetClampedToScreen(true)
  apply_panel_theme(importModal)
  make_modal_draggable(importModal, "import_modal")
  importModal:Hide()

  local impTitle = importModal:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  impTitle:SetPoint("TOP", importModal, "TOP", 0, -12)
  impTitle:SetText(L_get("mj_import_modal_title"))
  style_font_string(impTitle, true)

  local impHint = importModal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  impHint:SetPoint("TOPLEFT", importModal, "TOPLEFT", 14, -36)
  impHint:SetText(L_get("mj_import_modal_hint"))
  style_font_string(impHint)

  local impEb = W.MultiLineBox(importModal, 402, 148, 0)
  impEb:SetPoint("TOPLEFT", importModal, "TOPLEFT", 14, -54)

  local btnImpCancel = StdUi:Button(importModal, 80, 22, L_get("common_cancel"))
  btnImpCancel:SetPoint("BOTTOMRIGHT", importModal, "BOTTOMRIGHT", -14, 14)
  apply_button_theme(btnImpCancel)
  btnImpCancel:SetScript("OnClick", function() importModal:Hide() end)

  local btnImpConfirm = StdUi:Button(importModal, 100, 22, L_get("common_import"))
  btnImpConfirm:SetPoint("RIGHT", btnImpCancel, "LEFT", -8, 0)
  apply_button_theme(btnImpConfirm, true)
  btnImpConfirm:SetScript("OnClick", function()
    local text = trim(impEb:GetText())
    if MJLogic.is_mob_share(text) then
      if UI.ImportMobLibrary(text) then importModal:Hide() else L_print("mj_library_invalid") end
      return
    end
    local parsed = deserialize_profile(text)
    if not parsed then
      L_print("mj_import_invalid")
      return
    end
    local newId = import_as_mob(parsed)
    if newId then
      local S = get_state()
      local mobName = S and S.mj_mobs and S.mj_mobs[newId] and S.mj_mobs[newId].name or "?"
      L_print("mj_import_success", mobName)
      mjFrame.editingMobId = newId
      if S and S.mj_mobs and S.mj_mobs[newId] then
        ebName:SetText(S.mj_mobs[newId].name or "")
        ebNotes:SetText(S.mj_mobs[newId].notes or "")
        mjFrame.RefreshRandFields(newId)
      end
      RefreshMobList()
      importModal:Hide()
    else
      L_print("mj_import_error")
    end
  end)

  mjFrame.OpenImportModal = function()
    impEb:SetText("")
    apply_modal_position(importModal, "import_modal")
    importModal:Show()
  end
  mjFrame:HookScript("OnHide", function()
    close_attack_target_dropdown()
    if CloseMobDropdown then CloseMobDropdown() end
  end)
end

local function CreateMJFrame(parent)
  if mjFrame then return mjFrame end
  local StdUi = get_stdui()
  parent = parent or UI.MJModuleHost
  if not StdUi or not parent then return nil end

  local frame = CreateFrame("Frame", "EasySanaluneMJFrame", parent)
  frame:Hide()
  frame:SetAllPoints(parent)
  BuildMJFrame(frame, StdUi)
  mjFrame, UI.MJ_FRAME = frame, frame
  frame:Show()
  C_Timer.After(0, frame.ensure_layout)

  local state = get_state()
  if state and UI.UpdateCombatTrackedPlayers then
    UI.UpdateCombatTrackedPlayers(state.mj_player_targets, false)
  end
  return frame
end

------------------------------------------------------------
-- Choix du mob pour une demande
------------------------------------------------------------
local mjNotifMobDropdown  = nil
local mjNotifDropdownReqId = nil

CloseMobDropdown = function()
  if mjNotifMobDropdown then mjNotifMobDropdown:Hide() end
  mjNotifDropdownReqId = nil
end

OpenMobDropdown = function(anchorBtn, requestId)
  if not mjNotifMobDropdown then
    mjNotifMobDropdown = CreateFrame("Frame", "EasySanaluneNotifMobDrop", UIParent, "BackdropTemplate")
    mjNotifMobDropdown:SetFrameStrata("TOOLTIP")
    mjNotifMobDropdown:SetFrameLevel(500)
    mjNotifMobDropdown:EnableMouse(true)
    mjNotifMobDropdown:SetClampedToScreen(true)
    UI.Widgets.DialogSurface(mjNotifMobDropdown)
  end

  clear_widget_rows(mjNotifMobDropdown.dropRows)
  mjNotifMobDropdown.dropRows = {}

  local STATE   = get_state()
  local mobs    = (STATE and STATE.mj_mobs) or {}
  local sortedIds = {}
  for id in pairs(mobs) do
    sortedIds[#sortedIds + 1] = tonumber(id) or id
  end
  table.sort(sortedIds)

  local req   = UI.pendingMJRequests[requestId]
  local rowH, inset = 22, 6
  local dropW = 182
  local yOff  = -inset

  for _, mobId in ipairs(sortedIds) do
    local mob = mobs[mobId]
    if mob then
      local isSel = req and req.selectedMobId == mobId
      local r = UI.Widgets.MenuButton(mjNotifMobDropdown, mob.name or "?", dropW - 2 * inset, rowH, isSel)
      r:SetPoint("TOPLEFT", mjNotifMobDropdown, "TOPLEFT", inset, yOff)
      local capturedMobId = mobId
      local capturedReqId = requestId
      r:SetScript("OnClick", function()
        local req2 = UI.pendingMJRequests[capturedReqId]
        if req2 and req2.selectedMobId ~= capturedMobId then
          local resolving = UI.pendingResolutions[capturedReqId]
          if not req2.mobProtection or not resolving or not resolving.defenderRoll then
            req2.selectedMobId, req2.mobProtection = capturedMobId, nil
          end
        end
        CloseMobDropdown()
        if RefreshNotifications then
          RefreshNotifications()
        end
      end)
      mjNotifMobDropdown.dropRows[#mjNotifMobDropdown.dropRows + 1] = r
      yOff = yOff - rowH - 2
    end
  end

  local totalH = math.max(26, #sortedIds * (rowH + 2) + 2 * inset - 2)
  mjNotifMobDropdown:SetSize(dropW, totalH)
  mjNotifMobDropdown:ClearAllPoints()
  mjNotifMobDropdown:SetPoint("TOPLEFT", anchorBtn, "BOTTOMLEFT", 0, -2)
  mjNotifMobDropdown:Show()
  mjNotifDropdownReqId = requestId
end

------------------------------------------------------------
-- Actualisation des demandes
------------------------------------------------------------
RefreshNotifications = function()
  if UI.RefreshShell then UI.RefreshShell() end
  if not mjFrame then return end
  -- Garder le bouton enfoncé en vie jusqu’au relâchement de la souris.
  if IsMouseButtonDown("LeftButton") and mjFrame.notifContent and mjFrame.notifContent:IsMouseOver() then return end

  local openReqId = mjNotifDropdownReqId

  clear_widget_rows(mjFrame.notifRows)
  mjFrame.notifRows = {}

  local content = mjFrame.notifContent
  if not content then return end

  local STATE   = get_state()
  local now     = GetTime()
  local yOffset = 0
  local notifMobButtons = {}

  local function is_non_offensive_pending_request(req)
    if req and req.spell then return req.spell.damageType == "support" end
    local role = string.lower(tostring(req and req.randRole or ""))
    role = trim(role)
    if role == "support" or role == "sout" or role == "defensive" then
      return true
    end

    local raw = string.lower(tostring(req and req.randName or ""))
    raw = string.gsub(raw, "[éèêë]", "e")
    raw = string.gsub(raw, "[àâä]", "a")
    raw = string.gsub(raw, "[îï]", "i")
    raw = string.gsub(raw, "[ôö]", "o")
    raw = string.gsub(raw, "[ùûü]", "u")
    raw = string.gsub(raw, "[^%w%s]", "")
    raw = string.gsub(raw, "%s+", " ")
    raw = trim(raw)
    return raw == "soutien"
      or raw == "support"
      or raw == "sout"
      or raw == "defense physique"
      or raw == "defense magique"
      or raw == "esquive"
      or raw == "dodge"
  end

  local function makeBtn(parent, label, w)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    UI.Widgets.Border(btn)
    btn:SetSize(w, 18)
    btn:SetBackdrop({
      bgFile   = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 1,
      insets   = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    UI.Theme:Color(btn, "SetBackdropColor", "BG_BTN")
    UI.Theme:Color(btn, "SetBackdropBorderColor", "BORDER_FOCUS")
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER")
    fs:SetText(label)
    UI.Theme:Color(fs, "SetTextColor", "BUTTON_TEXT")
    return btn
  end

  for requestId, req in pairs(UI.pendingMJRequests) do
    if req.kind == "spell_save" or req.kind == "spell_delivery" or (now - (req.time or 0)) < 120 then
      if (req.kind == "spell_save" or req.kind == "spell_delivery") and req.spellSave then
        local row, step = UI.BuildSpellSaveRow(content, req.spellSave, yOffset, req.kind == "spell_delivery")
        mjFrame.notifRows[#mjFrame.notifRows + 1] = row
        yOffset = yOffset - step
      elseif req.kind == "turn_gate" then
        local rowH = 42
        local rowStep = rowH + 4
        local row = CreateFrame("Frame", nil, content, "BackdropTemplate")
        row:SetSize(350, rowH)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 2, yOffset)
        row:SetPoint("RIGHT", content, "RIGHT", -2, 0)
        row:SetBackdrop({
          bgFile   = "Interface\\Buttons\\WHITE8X8",
          edgeFile = "Interface\\Buttons\\WHITE8X8",
          edgeSize = 1,
          insets   = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        UI.Theme:Color(row, "SetBackdropColor", "BG_ROW_ALT")
        UI.Theme:Color(row, "SetBackdropBorderColor", "BORDER_FOCUS")

        local infoText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        infoText:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -4)
        infoText:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        infoText:SetWordWrap(false)
        infoText:SetText(string.format(L_get("mj_turn_validation"),
          req.sender or "?", req.min or 0, req.max or 0))
        UI.Theme:Color(infoText, "SetTextColor", "TEXT")

        local capturedId = requestId
        local btnAccept = makeBtn(row, L_get("mj_accept"), 78)
        btnAccept:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 5)
        local btnRefuse = makeBtn(row, L_get("mj_refuse"), 78)
        btnRefuse:SetPoint("LEFT", btnAccept, "RIGHT", 6, 0)

        local function send_turn_gate_decision(approved)
          local channel = IsInRaid() and "RAID" or (IsInGroup() and "PARTY" or nil)
          if not channel then
            UI.pendingMJRequests[capturedId] = nil
            if RefreshNotifications then RefreshNotifications() end
            return
          end
          local msg = nil
          if Protocol and Protocol.build_mj_rand_turn_decision then
            msg = Protocol.build_mj_rand_turn_decision(capturedId, UnitName("player") or "MJ", approved and true or false, GetTime())
          else
            msg = table.concat({
              "MJ_RAND_TURN_DECISION", "1", tostring(capturedId), tostring(UnitName("player") or "MJ"), approved and "1" or "0", tostring(GetTime())
            }, "|")
          end
          local function send_addon_message_compat(chatType, target)
            if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
              return false
            end

            local function try_call(payloadOrPrefix, messageArg, chatTypeArg, targetArg)
              local ok, ret = pcall(C_ChatInfo.SendAddonMessage, payloadOrPrefix, messageArg, chatTypeArg, targetArg)
              return ok and (ret ~= false)
            end

            if try_call({
              prefix = ADDON_CHANNEL,
              message = msg,
              chatType = chatType,
              target = target,
            }) then
              return true
            end

            if try_call({
              prefix = ADDON_CHANNEL,
              message = msg,
              channel = chatType,
              target = target,
            }) then
              return true
            end

            if try_call({
              prefix = ADDON_CHANNEL,
              text = msg,
              chatType = chatType,
              target = target,
            }) then
              return true
            end

            if try_call({
              prefix = ADDON_CHANNEL,
              text = msg,
              channel = chatType,
              target = target,
            }) then
              return true
            end

            return try_call(ADDON_CHANNEL, msg, chatType, target)
          end

          local sent = send_addon_message_compat(channel, nil)
          if not sent then
            local pending = UI.pendingMJRequests[capturedId]
            local whisperTarget = pending and tostring(pending.sender or "") or ""
            whisperTarget = trim(whisperTarget)
            if whisperTarget ~= "" then
              send_addon_message_compat("WHISPER", whisperTarget)
            end
          end

          if approved then
            local pending = UI.pendingMJRequests[capturedId]
            if type(pending) == "table" then
              pending.kind = nil
              pending.turnApproved = true
              pending.randRole = pending.randRole or "offensive"
              pending.time = GetTime()
            end
          else
            UI.pendingMJRequests[capturedId] = nil
          end

          if RefreshNotifications then RefreshNotifications() end
        end

        btnAccept:SetScript("OnClick", function() send_turn_gate_decision(true) end)
        btnRefuse:SetScript("OnClick", function() send_turn_gate_decision(false) end)

        mjFrame.notifRows[#mjFrame.notifRows + 1] = row
        yOffset = yOffset - rowStep
      elseif not is_non_offensive_pending_request(req) then
        -- Conserver le mob sélectionné dans sa demande. Le mob actif d’une autre demande
        -- ne doit pas modifier ce choix.
        if req.selectedMobId == nil then
          local requestMobId = tonumber(req.mobId)
          if requestMobId and STATE and type(STATE.mj_mobs) == "table" and STATE.mj_mobs[requestMobId] then
            req.selectedMobId = requestMobId
          end
        end

        local rowH    = 64
        local rowStep = rowH + 4

        local row = CreateFrame("Frame", nil, content, "BackdropTemplate")
        row:SetSize(350, rowH)
        row:SetPoint("RIGHT", content, "RIGHT", -4, 0)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 2, yOffset)
        row:SetPoint("RIGHT",   content, "RIGHT",   -2, 0)
        row:SetBackdrop({
          bgFile   = "Interface\\Buttons\\WHITE8X8",
          edgeFile = "Interface\\Buttons\\WHITE8X8",
          edgeSize = 1,
          insets   = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        UI.Theme:Color(row, "SetBackdropColor", "BG_ROW")
        UI.Theme:Color(row, "SetBackdropBorderColor", "BORDER_FOCUS")

        local infoText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        infoText:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -4)
        infoText:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        infoText:SetWordWrap(false)
        infoText:SetText(string.format("%s : %s (%d-%d)",
          req.sender or "?", req.randName or "?", req.min or 0, req.max or 0))
        UI.Theme:Color(infoText, "SetTextColor", "TEXT")

        local mobs = (STATE and STATE.mj_mobs) or {}
        local selectedMob  = req.selectedMobId and mobs[req.selectedMobId]
        local selectedName = selectedMob and selectedMob.name or L_get("mj_combat_players_none")
        local mobSelBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
        UI.Widgets.Border(mobSelBtn)
        mobSelBtn:SetSize(180, 18)
        mobSelBtn:SetPoint("TOPLEFT", infoText, "BOTTOMLEFT", 0, -2)
        mobSelBtn:SetBackdrop({
          bgFile   = "Interface\\Buttons\\WHITE8X8",
          edgeFile = "Interface\\Buttons\\WHITE8X8",
          edgeSize = 1,
          insets   = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        UI.Theme:Color(mobSelBtn, "SetBackdropColor", "BG_BTN")
        UI.Theme:Color(mobSelBtn, "SetBackdropBorderColor", "BORDER_FOCUS")
        local mobSelNameFs = mobSelBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        mobSelNameFs:SetPoint("LEFT", mobSelBtn, "LEFT", 6, 0)
        mobSelNameFs:SetPoint("RIGHT", mobSelBtn, "RIGHT", -16, 0)
        mobSelNameFs:SetJustifyH("LEFT")
        mobSelNameFs:SetText(selectedName)
        UI.Theme:Color(mobSelNameFs, "SetTextColor", "HIGHLIGHT")

        local mobSelArrowFs = mobSelBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        mobSelArrowFs:SetPoint("RIGHT", mobSelBtn, "RIGHT", -6, 0)
        mobSelArrowFs:SetText("v")
        UI.Theme:Color(mobSelArrowFs, "SetTextColor", "HIGHLIGHT")
        local capturedId = requestId
        mobSelBtn:SetScript("OnClick", function()
          if req.npcTargetGuid or req.doubleAction and req.mobId then return end
          if mjNotifDropdownReqId == capturedId
              and mjNotifMobDropdown and mjNotifMobDropdown:IsShown() then
            CloseMobDropdown()
          else
            OpenMobDropdown(mobSelBtn, capturedId)
          end
        end)
        notifMobButtons[capturedId] = mobSelBtn

        local btnDP = makeBtn(row, L_get("mj_pending_btn_def_phy"), 62)
        btnDP:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 5)
        local btnDM = makeBtn(row, L_get("mj_pending_btn_def_mag"), 62)
        btnDM:SetPoint("LEFT", btnDP, "RIGHT", 4, 0)
        local btnES = makeBtn(row, L_get("mj_pending_btn_dodge"), 58)
        btnES:SetPoint("LEFT", btnDM, "RIGHT", 4, 0)
        if req.mobProtection or UI.HasMobProtectionOptions(req) then
          local btnProtection = makeBtn(row, L_get(req.mobProtection and "common_cancel" or "mj_protection_button"), 95)
          btnProtection:SetPoint("LEFT", btnES, "RIGHT", 4, 0)
          btnProtection:SetScript("OnClick", function()
            local r = UI.pendingMJRequests[capturedId]
            local res = UI.pendingResolutions[capturedId]
            if r ~= req or res and res.defenderRoll then return end
            if req.mobProtection then req.mobProtection = nil; RefreshNotifications()
            else UI.OpenMobProtectionReaction(capturedId) end
          end)
        end

        local function disable_notif_btn(btn)
          UI.Theme:Color(btn, "SetBackdropColor", "BG_DISABLED")
          UI.Theme:Color(btn, "SetBackdropBorderColor", "BORDER_SEP")
          for _, region in ipairs({btn:GetRegions()}) do
            if region.SetTextColor then
              UI.Theme:Color(region, "SetTextColor", "TEXT_DISABLED")
            end
          end
          btn:EnableMouse(false)
        end

        local defending = STATE.mj_mobs[tonumber(req.selectedMobId or req.mobId)]
        if UI.AutoZeroMobDefense then UI.AutoZeroMobDefense(capturedId, defending) end
        if not can_use_mob_defense(req, "PHY_DEF") then disable_notif_btn(btnDP) end
        if not can_use_mob_defense(req, "MAG_DEF") then disable_notif_btn(btnDM) end
        if not can_use_mob_defense(req, "DODGE") then disable_notif_btn(btnES) end

        btnDP:SetScript("OnClick", function()
          local r = UI.pendingMJRequests[capturedId]
          doMJRoll("PHY_DEF", capturedId, r and r.selectedMobId)
        end)
        btnDM:SetScript("OnClick", function()
          local r = UI.pendingMJRequests[capturedId]
          doMJRoll("MAG_DEF", capturedId, r and r.selectedMobId)
        end)
        btnES:SetScript("OnClick", function()
          local r = UI.pendingMJRequests[capturedId]
          doMJRoll("DODGE", capturedId, r and r.selectedMobId)
        end)

        mjFrame.notifRows[#mjFrame.notifRows + 1] = row
        yOffset = yOffset - rowStep
      end
    end
  end

  -- Conserver le menu ouvert tant que sa demande existe.
  if openReqId and openReqId ~= "" then
    local reqStillPresent = UI.pendingMJRequests and UI.pendingMJRequests[openReqId]
    local newAnchor = notifMobButtons[openReqId]
    if reqStillPresent and newAnchor then
      OpenMobDropdown(newAnchor, openReqId)
    else
      CloseMobDropdown()
    end
  end

  if not mjFrame.emptyPendingLabel then
    mjFrame.emptyPendingLabel = UI.Widgets.Label(content, L_get("mj_pending_empty"), 11)
    mjFrame.emptyPendingLabel:SetPoint("TOPLEFT", content, "TOPLEFT", 10, -12)
  end
  local requestCount = #mjFrame.notifRows
  if mjFrame.combatTab then
    local text = L_get("mj_tab_combat")
    mjFrame.combatTab:SetText(requestCount > 0 and (text .. " (" .. requestCount .. ")") or text)
  end
  for _, mob in pairs(STATE.mj_mobs or {}) do
    UI.AddActiveSpellRows(content, mob, mob.name or "?", function(row)
      row:SetPoint("TOPLEFT", 2, yOffset); row:SetPoint("RIGHT", content, "RIGHT", -2, 0)
      mjFrame.notifRows[#mjFrame.notifRows + 1] = row
      yOffset = yOffset - row:GetHeight() - 4
    end)
  end
  mjFrame.emptyPendingLabel:SetShown(#mjFrame.notifRows == 0)
  if mjFrame.combatPanel then
    local tab = mjFrame.combatPanel.tabs.requests
    tab:SetText(requestCount > 0 and L_get("combat_requests_count", requestCount) or L_get("mj_pending_requests"))
  end
  content:SetHeight(math.max(20, -yOffset + 4))
end

------------------------------------------------------------
-- Accès au panneau MJ depuis les autres modules
------------------------------------------------------------
function UI.CreateMJPanel(parent)
  return CreateMJFrame(parent)
end

function UI.RefreshMobDamage(mob)
  if not mjFrame then return end
  local state = get_state()
  if state and state.mj_mobs and state.mj_mobs[mjFrame.editingMobId] == mob then mjFrame.RefreshDamageFields(mob, true) end
  UI.RefreshMJPanel()
end

function UI.RefreshMobLibrary()
  RefreshMobList()
end

function UI.RefreshMJPanel()
  if not mjFrame then return end
  local state = get_state()
  local mob = state and state.mj_mobs and state.mj_mobs[mjFrame.editingMobId]
  mjFrame.RefreshDamageFields(mob)
  RefreshMobList()
  RefreshNotifications()
  if mjFrame.ensure_layout then mjFrame.ensure_layout() end
end

function UI.ShowMJNotification(requestId)
  if UI.RefreshShell then UI.RefreshShell() end
  if UI.MAIN_FRAME and not UI.MAIN_FRAME:IsShown() then
    UI.OpenModule("MJ")
  elseif UI.activeModule == "MJ" then
    UI.RefreshMJPanel()
  end
end

function UI.ToggleMJFrame()
  if UI.MAIN_FRAME:IsShown() and UI.activeModule == "MJ" then
    UI.HIDE()
  else
    UI.OpenModule("MJ")
  end
end

function UI.OpenMJFrame()
  UI.OpenModule("MJ")
end

-- Actualiser les demandes tant que le panneau est ouvert.
C_Timer.NewTicker(2, function()
  if mjFrame and mjFrame:IsVisible() then
    RefreshNotifications()
    if mjFrame.ensure_layout then
      mjFrame.ensure_layout()
    end
  end
end)
