-- Liste des rands, commandes de lancement et édition des catégories.

local UI = _G.EasySanaluneUI
if not UI then
  return
end

local L_get = _G.EasySanaluneLocale.get

local INTERNALS = UI._internals or {}

---@return EasySanaluneState|nil
local get_state = INTERNALS.getState
---@return any
local get_stdui = INTERNALS.getStdUi
local Core = _G.EasySanaluneCore
local parse_command = Core.parse_command
local copy_outcomes = INTERNALS.copy_outcomes
local copy_outcome_ranges = INTERNALS.copy_outcome_ranges
local copy_outcome_follow = INTERNALS.copy_outcome_follow
local function toggle_widgets(w, vis)    if INTERNALS.toggle_widgets    then INTERNALS.toggle_widgets(w, vis)       end end
local apply_panel_theme = INTERNALS.apply_panel_theme
local apply_button_theme = INTERNALS.apply_button_theme
local style_font_string = INTERNALS.style_font_string
local W = UI.Widgets
local T = UI.Theme

local MAIN_LIST_ROW_HEIGHT = 24
local MAIN_LIST_SECTION_HEIGHT = 24
local MAIN_LIST_ICON_BUTTON_SIZE = 16
local MAIN_LIST_SECTION_ADD_BUTTON_WIDTH = 16
local MAIN_LIST_ROW_EDIT_BUTTON_WIDTH = 58
local MAIN_LIST_SECTION_EDIT_BUTTON_WIDTH = 56
local MAIN_LIST_VALUE_RIGHT_WITH_ACTIONS = -125
local MAIN_LIST_SYMBOL_FONT_SIZE = 10
local MAIN_LIST_SYMBOL_OFFSET_X = 0
local MAIN_LIST_SYMBOL_OFFSET_Y = 0
local MAIN_LIST_X_OFFSET_X = 0
local MAIN_LIST_X_OFFSET_Y = 1
local MAIN_LIST_CARET_OFFSET_X = 0
local MAIN_LIST_CARET_OFFSET_Y = 0

local function apply_font_size(fs, size)
  if not fs or not size or not fs.SetFont then
    return
  end

  local fontPath, _, flags
  if fs.GetFont then
    fontPath, _, flags = fs:GetFont()
  end

  if (not fontPath) and GameFontNormal and GameFontNormal.GetFont then
    fontPath, _, flags = GameFontNormal:GetFont()
  end

  if fontPath then
    fs:SetFont(fontPath, size, flags)
  end
end

local function apply_centered_symbol_label(button, symbol)
  if not button then
    return
  end

  local baseText = button.text or button.label or button:GetFontString()
  if baseText then
    baseText:SetText("")
  end

  if not button.esCenteredSymbolLabel then
    button.esCenteredSymbolLabel = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  end

  local label = button.esCenteredSymbolLabel
  local offsetX = MAIN_LIST_SYMBOL_OFFSET_X
  local offsetY = MAIN_LIST_SYMBOL_OFFSET_Y
  if symbol == "x" then
    offsetX = offsetX + MAIN_LIST_X_OFFSET_X
    offsetY = offsetY + MAIN_LIST_X_OFFSET_Y
  elseif symbol == "^" or symbol == "v" then
    offsetX = offsetX + MAIN_LIST_CARET_OFFSET_X
    offsetY = offsetY + MAIN_LIST_CARET_OFFSET_Y
  end

  label:ClearAllPoints()
  label:SetPoint("CENTER", button, "CENTER", offsetX, offsetY)
  label:SetText(symbol or "")
  if label.SetRotation then
    pcall(label.SetRotation, label, 0)
  end

  style_font_string(label, true)
  apply_font_size(label, MAIN_LIST_SYMBOL_FONT_SIZE)
  if label.SetJustifyH then
    label:SetJustifyH("CENTER")
  end
  if label.SetJustifyV then
    label:SetJustifyV("MIDDLE")
  end
end

local function escape_rand_announce_text(text)
  local value = tostring(text or "")
  value = string.gsub(value, "[\r\n]", " ")
  value = string.gsub(value, "|", "/")
  return value
end

local function is_hovered_any(widgets)
  for i = 1, #widgets do
    local widget = widgets[i]
    if widget and widget:IsMouseOver() then
      return true
    end
  end
  return false
end

local function create_action_button(parent, width, height, text, point, relativeTo, relativePoint, x, y, isPrimary, onClick)
  local StdUi = get_stdui()
  if not StdUi then
    return nil
  end

  local button = StdUi:Button(parent, width, height, text)
  button:SetPoint(point, relativeTo, relativePoint, x, y)
  apply_button_theme(button, isPrimary and true or nil)
  if text == "x" or text == "+" or text == "^" or text == "v" or text == "-" then
    apply_centered_symbol_label(button, text)
  end
  if onClick then
    button:SetScript("OnClick", onClick)
  end
  return button
end

local function infer_rand_role_from_entry(entry)
  local explicit = string.lower(tostring(entry and entry.rand_role or ""))
  if explicit == "sout" then
    return "support"
  end
  if explicit == "offensive" or explicit == "support" or explicit == "defensive" then
    return explicit
  end

  local raw = _G.EasySanaluneCore.Text.normalize_name(entry and entry.name)

  if raw == "soutien" or raw == "support" or raw == "sout" then
    return "support"
  end
  if raw == "defense physique" or raw == "defense magique" or raw == "esquive" or raw == "dodge" then
    return "defensive"
  end
  return "offensive"
end

local function get_rand_role_badge_text(entry)
  local role = infer_rand_role_from_entry(entry)
  if role == "support" then
    return L_get("rands_badge_support")
  end
  if role == "defensive" then
    return L_get("rands_badge_defensive")
  end
  return L_get("rands_badge_offensive")
end

local function is_network_offensive_rand_entry(entry)
  return infer_rand_role_from_entry(entry) == "offensive"
end

UI.make_scroll_elem = function(parent, charlink)
  local StdUi = get_stdui()
  local STATE = get_state()
  if not StdUi or not STATE then
    return nil
  end

  local obj = StdUi:Button(parent, 100, MAIN_LIST_ROW_HEIGHT)
  obj.infos = charlink
  W.ListRow(obj)

  local rollButton = CreateFrame("Button", nil, obj)
  -- Le jet est lancé par le gestionnaire de clic, sans macro.
  rollButton:SetPoint("TOPLEFT", obj, "TOPLEFT", 1, -1)
  rollButton:SetPoint("BOTTOMRIGHT", obj, "BOTTOMRIGHT", -1, 1)
  rollButton:SetFrameStrata(obj:GetFrameStrata())
  rollButton:SetFrameLevel(obj:GetFrameLevel() + 1)
  rollButton:RegisterForDrag("LeftButton")
  rollButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")

  local function get_effective_roll_values()
    if Core.has_heavy_armor_penalty(get_state()) and Core.is_dodge_rand(obj.infos.name) then return 1, 50, "1-50" end
    local minVal, maxVal = parse_command(obj.infos.command)
    if not minVal or not maxVal then
      minVal, maxVal = parse_command(obj.infos.info)
    end
    if not minVal or not maxVal then
      return nil, nil, tostring(obj.infos.info or "")
    end

    if UI.Buffs and UI.Buffs.ApplyBonusToRange then
      minVal, maxVal = UI.Buffs.ApplyBonusToRange(obj.infos.name, minVal, maxVal, obj.infos.rand_role)
    end

    local displayInfo = tostring(obj.infos.info or "")
    if UI.Buffs and UI.Buffs.GetDisplayInfo then
      displayInfo = UI.Buffs.GetDisplayInfo(obj.infos)
    end

    return minVal, maxVal, displayInfo
  end

  local function get_display_name()
    local displayName = tostring(obj.infos.name or "")
    if UI.Buffs and UI.Buffs.GetDisplayName then
      displayName = UI.Buffs.GetDisplayName(obj.infos)
    end
    return displayName
  end

  local function run_local_rand(min, max, skipChatAnnounce)
    if UI.CheckStatusRand and not UI.CheckStatusRand(obj.infos.name, obj.infos.rand_role) then INTERNALS.l_print("status_cannot_act", obj.infos.name); return end
    if (not skipChatAnnounce) and STATE and STATE.raid_announce then
      local channel = nil
      if IsInRaid() then
        channel = "RAID"
      elseif IsInGroup() then
        channel = "PARTY"
      end
      if channel then
        local announceText = L_get("ui_rand_announce", escape_rand_announce_text(get_display_name()))
        ---@diagnostic disable-next-line:deprecated
        SendChatMessage(announceText, channel)
      end
    end
    if UI and UI.MarkCurrentPlayerTurnPlayed then
      UI.MarkCurrentPlayerTurnPlayed()
    end
    if UI.RollWithStatuses then UI.RollWithStatuses(min, max, { name = obj.infos.name, localOnly = not is_network_offensive_rand_entry(obj.infos), offensive = is_network_offensive_rand_entry(obj.infos) }) else RandomRoll(min, max) end
  end

  rollButton:SetScript("OnMouseDown", function(_, button)
    if button == "RightButton" then
      UI.open_edit_rand_form(obj.infos)
    end
  end)

  rollButton:SetScript("PreClick", function(_, button)
    if button ~= "LeftButton" then
      return
    end

    local min, max, displayInfo = get_effective_roll_values()
    if not min or not max then
      return
    end

    local shouldPrompt = UI.ShouldPromptForOffensiveRand and UI.ShouldPromptForOffensiveRand(obj.infos.name, obj.infos and obj.infos.rand_role)
    local canSendToMJ = is_network_offensive_rand_entry(obj.infos)

    UI.pendingRand = {
      time = GetTime(),
      min = min,
      max = max,
      outcomes = copy_outcomes(obj.infos.outcomes),
      outcomeRanges = copy_outcome_ranges(obj.infos.outcome_ranges),
      outcomeFollow = copy_outcome_follow(obj.infos.outcome_follow),
      randFollow = obj.infos.follow,
      isSupport = infer_rand_role_from_entry(obj.infos) == "support",
    }

    if not canSendToMJ or (not UI.GetCombatState().active and not INTERNALS.get_addon_send_channel()) then
      run_local_rand(min, max)
      return
    end

    if shouldPrompt then
      return
    end

    -- Avertir les MJ présents.
    local requestId = nil
    if UI.SendRandRequest then
      requestId = UI.SendRandRequest(min, max, get_display_name(), displayInfo, obj.infos.rand_role,
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, obj.infos.damage)
    end
    if requestId then
      run_local_rand(min, max)
    end
  end)

  rollButton:SetScript("OnClick", function(_, button)
    if button ~= "LeftButton" then
      return
    end

    local shouldPrompt = UI.ShouldPromptForOffensiveRand and UI.ShouldPromptForOffensiveRand(obj.infos.name, obj.infos and obj.infos.rand_role)
    local canSendToMJ = is_network_offensive_rand_entry(obj.infos)
    if not canSendToMJ then
      return
    end
    if not shouldPrompt then
      return
    end

    local min, max, displayInfo = get_effective_roll_values()
    if not min or not max then
      return
    end

    if UI.pendingRand == nil then
      UI.pendingRand = {
        time = GetTime(),
        min = min,
        max = max,
        outcomes = copy_outcomes(obj.infos.outcomes),
        outcomeRanges = copy_outcome_ranges(obj.infos.outcome_ranges),
        outcomeFollow = copy_outcome_follow(obj.infos.outcome_follow),
        randFollow = obj.infos.follow,
        isSupport = infer_rand_role_from_entry(obj.infos) == "support",
      }
    end

    if UI.SendRandRequest then
      UI.SendRandRequest(min, max, get_display_name(), displayInfo, obj.infos.rand_role,
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, obj.infos.damage)
    end
  end)

  rollButton:SetScript("OnDragStart", function()
    UI.start_rand_list_drag(obj)
  end)

  rollButton:SetScript("OnDragStop", function()
    UI.stop_rand_list_drag(obj)
  end)

  local actionButtons = {}
  local but_edit
  if not obj.infos.is_default then
    local but_delete = create_action_button(obj, MAIN_LIST_ICON_BUTTON_SIZE, MAIN_LIST_ICON_BUTTON_SIZE, "x", "RIGHT", obj, "RIGHT", -6, 0, false, function()
      UI.elem_delete(obj)
    end)
    but_edit = create_action_button(obj, MAIN_LIST_ROW_EDIT_BUTTON_WIDTH, 18, L_get("common_edit"), "RIGHT", but_delete, "LEFT", -4, 0, false, function()
      UI.open_edit_rand_form(obj.infos)
    end)
    actionButtons = { but_edit, but_delete }
  end

  local fs_name = StdUi:FontString(obj, "")
  fs_name:SetPoint("LEFT", obj, "LEFT", 8, 0)
  style_font_string(fs_name)
  local fs_role = StdUi:FontString(obj, "")
  style_font_string(fs_role)
  local fs_rand = StdUi:FontString(obj, "")
  style_font_string(fs_rand, true)
  local randIcon = obj:CreateTexture(nil, "ARTWORK")
  randIcon:SetSize(14, 14)
  randIcon:SetPoint("RIGHT", fs_role, "LEFT", -6, 0)

  function obj:SetEntry(entry)
    self.infos = entry
    fs_name:SetText(get_display_name())
    fs_rand:SetText(UI.Buffs and UI.Buffs.GetDisplayInfo and UI.Buffs.GetDisplayInfo(entry) or entry.info or "")
    fs_role:SetText(get_rand_role_badge_text(entry))
    local role = infer_rand_role_from_entry(entry)
    T:Track(fs_role, function(label, c)
      label:SetTextColor(T.RGBA(c[role == "support" and "ACCENT2" or (role == "defensive" and "TOGGLE_ON" or "HIGHLIGHT")]))
    end)
    local hasIcon = entry.icon and entry.icon ~= ""
    randIcon:SetTexture(entry.icon)
    randIcon:SetShown(hasIcon and true or false)
    fs_name:SetPoint("RIGHT", hasIcon and randIcon or fs_role, "LEFT", -8, 0)
  end

  fs_name:SetJustifyH("LEFT")
  if fs_name.SetWordWrap then
    fs_name:SetWordWrap(false)
  end
  if fs_rand.SetWordWrap then
    fs_rand:SetWordWrap(false)
  end

  local function set_info_anchor(showActions)
    fs_rand:ClearAllPoints()
    if showActions and but_edit then
      fs_rand:SetPoint("RIGHT", but_edit, "LEFT", -6, 0)
    else
      fs_rand:SetPoint("RIGHT", obj, "RIGHT", -10, 0)
    end
    fs_role:ClearAllPoints()
    fs_role:SetPoint("RIGHT", fs_rand, "LEFT", -6, 0)
  end

  obj:SetEntry(charlink)
  W.HoverActions(obj, actionButtons, set_info_anchor)
  rollButton:HookScript("OnEnter", function() obj:GetScript("OnEnter")(obj) end)
  rollButton:HookScript("OnLeave", function() obj:GetScript("OnLeave")(obj) end)

  return obj
end

UI.make_elem_add = function(parent)
  return W.NewButton(parent, L_get("modal_new_rand_title"), 150, function()
    UI.open_new_rand_form(function(newRand)
      local chars = get_state().CHARS
      chars[#chars + 1] = newRand
      UI.REFRESH()
    end)
  end, true)
end

UI.make_section_add = function(parent)
  return W.NewButton(parent, L_get("buff_new_section_button"), 158, function()
    UI.open_new_section_form(function(newSection)
      local chars = get_state().CHARS
      chars[#chars + 1] = newSection
      UI.REFRESH()
    end)
  end)
end

UI.make_section_elem = function(parent, sectionData)
  local StdUi = get_stdui()
  if not StdUi then
    return nil
  end

  local obj = StdUi:Button(parent, 100, MAIN_LIST_SECTION_HEIGHT)
  obj.infos = sectionData
  obj.type = "section"
  local isFixedSection = sectionData and sectionData.is_fixed

  W.ListRow(obj, true)

  local sectionActionButtons = {}
  local but_edit
  if not isFixedSection then
    obj:RegisterForDrag("LeftButton")
    obj:SetScript("OnDragStart", function(self) UI.start_rand_list_drag(self) end)
    obj:SetScript("OnDragStop", function(self) UI.stop_rand_list_drag(self) end)
    obj:SetScript("OnMouseDown", function(self) self.wasDragged = nil end)

    local but_add = create_action_button(obj, MAIN_LIST_SECTION_ADD_BUTTON_WIDTH, MAIN_LIST_ICON_BUTTON_SIZE, "+", "RIGHT", obj, "RIGHT", -6, 0, true, function()
      local sectionData = obj.infos
      UI.open_new_rand_form(function(newRand)
        if not sectionData.items then
          sectionData.items = {}
        end
        sectionData.items[#sectionData.items + 1] = newRand
        sectionData.expanded = true
        UI.REFRESH()
      end)
    end)
    local but_delete = create_action_button(obj, MAIN_LIST_ICON_BUTTON_SIZE, MAIN_LIST_ICON_BUTTON_SIZE, "x", "RIGHT", but_add, "LEFT", -4, 0, false, function()
      UI.elem_delete(obj)
    end)
    but_edit = create_action_button(obj, MAIN_LIST_SECTION_EDIT_BUTTON_WIDTH, MAIN_LIST_ICON_BUTTON_SIZE, L_get("common_edit"), "RIGHT", but_delete, "LEFT", -4, 0, false, function()
      UI.open_edit_section_form(obj.infos)
    end)
    sectionActionButtons = { but_add, but_delete, but_edit }
  end

  obj:SetScript("OnMouseUp", function(self, button)
    if self.wasDragged or is_hovered_any(sectionActionButtons) then
      return
    end

    if button == "LeftButton" then
      obj.infos.expanded = not obj.infos.expanded
      UI.REFRESH()
    elseif button == "RightButton" and not isFixedSection then
      UI.open_edit_section_form(obj.infos)
    end
  end)

  local fs_name = StdUi:FontString(obj, "")
  function obj:SetEntry(entry)
    self.infos = entry
    fs_name:SetText(string.format("%s (%d)", entry.name or "Categorie", #(entry.items or {})))
  end
  obj:SetEntry(sectionData)
  style_font_string(fs_name, true)

  local function set_title_anchor(showActions)
    fs_name:ClearAllPoints()
    fs_name:SetPoint("LEFT", obj, "LEFT", 6, 0)
    if showActions and but_edit then
      fs_name:SetPoint("RIGHT", but_edit, "LEFT", -6, 0)
    else
      fs_name:SetPoint("RIGHT", obj, "RIGHT", -8, 0)
    end
  end

  set_title_anchor(false)
  fs_name:SetJustifyH("LEFT")
  if fs_name.SetWordWrap then
    fs_name:SetWordWrap(false)
  end

  W.HoverActions(obj, sectionActionButtons, set_title_anchor)

  return obj
end

UI.make_elem_form = function(obj)
  local StdUi = get_stdui()
  if not StdUi then
    return nil
  end

  local form_frame = StdUi:Panel(obj, 300, 90)
  form_frame.parent = obj
  form_frame:SetPoint("TOPLEFT", obj, "TOPLEFT", 2, -32)
  form_frame:SetPoint("RIGHT", obj, "RIGHT", -2, -2)

  local fs_name = StdUi:FontString(form_frame, L_get("modal_form_title"))
  fs_name:SetPoint("TOPLEFT", form_frame, "TOPLEFT", 20, -5)
  style_font_string(fs_name)
  local fs_info = StdUi:FontString(form_frame, L_get("modal_form_info"))
  fs_info:SetPoint("TOPLEFT", form_frame, "TOPLEFT", 20, -25)
  style_font_string(fs_info)
  local fs_command = StdUi:FontString(form_frame, L_get("modal_form_command"))
  fs_command:SetPoint("TOPLEFT", form_frame, "TOPLEFT", 20, -45)
  style_font_string(fs_command)

  local but_autocomplete = StdUi:Button(form_frame, 40, 20, L_get("modal_form_auto"))
  but_autocomplete:SetPoint("LEFT", fs_command, "RIGHT", 5, 0)
  apply_button_theme(but_autocomplete)

  local eb_name = StdUi:SimpleEditBox(form_frame, 100, 20, obj.infos.name)
  eb_name:SetPoint("LEFT", fs_name, "RIGHT")
  eb_name:SetPoint("RIGHT", obj, "RIGHT", -20, 0)
  if INTERNALS.apply_editbox_theme then INTERNALS.apply_editbox_theme(eb_name) end

  local eb_info = StdUi:SimpleEditBox(form_frame, 100, 20, obj.infos.info)
  eb_info:SetPoint("LEFT", fs_info, "RIGHT")
  eb_info:SetPoint("RIGHT", obj, "RIGHT", -20, 0)
  if INTERNALS.apply_editbox_theme then INTERNALS.apply_editbox_theme(eb_info) end

  local eb_command = StdUi:SimpleEditBox(form_frame, 10, 20, obj.infos.command)
  eb_command:SetPoint("LEFT", but_autocomplete, "RIGHT")
  eb_command:SetPoint("RIGHT", obj, "RIGHT", -20, 0)
  if INTERNALS.apply_editbox_theme then INTERNALS.apply_editbox_theme(eb_command) end

  local but_ok = StdUi:Button(form_frame, 100, 20, L_get("common_save"))
  local but_cancel = StdUi:Button(form_frame, 100, 20, L_get("common_cancel"))
  but_ok:SetPoint("TOPLEFT", form_frame, "TOPLEFT", 20, -65)
  but_cancel:SetPoint("LEFT", but_ok, "RIGHT")
  apply_button_theme(but_ok, true)
  apply_button_theme(but_cancel)

  but_autocomplete:SetScript("OnClick", function()
    eb_command:SetText("1-100")
  end)

  but_ok:SetScript("OnClick", function()
    obj.infos.name = eb_name:GetText()
    obj.infos.info = eb_info:GetText()
    obj.infos.command = eb_command:GetText()
    form_frame:Hide()
    UI.REFRESH()
  end)

  but_cancel:SetScript("OnClick", function()
    form_frame:Hide()
  end)

  return form_frame
end

UI.close_all_elem_forms = function()
  for i = 1, #UI.form_list do
    local form = UI.form_list[i]
    if form and form.parent then
      form.parent.formIsOpen = false
    end
    if form then
      form:Hide()
    end
  end
end
