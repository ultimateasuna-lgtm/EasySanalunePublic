local UI = _G.EasySanaluneUI
if not UI then
  return
end

local INTERNALS = UI._internals or {}

local L_get = INTERNALS.l_get
local L_print = INTERNALS.l_print

local get_state = INTERNALS.getState
local get_stdui = INTERNALS.getStdUi
local copy_outcomes = INTERNALS.copy_outcomes
local copy_outcome_ranges = INTERNALS.copy_outcome_ranges
local copy_outcome_follow = INTERNALS.copy_outcome_follow
local function parse_outcome_selector(v)             if INTERNALS.parse_outcome_selector then return INTERNALS.parse_outcome_selector(v) end end
local parse_command = _G.EasySanaluneCore.parse_command
local make_modal_draggable = INTERNALS.make_modal_draggable
local apply_modal_position = INTERNALS.apply_modal_position
local function add_outcome_to_modal(m, ev, et, u)    if INTERNALS.add_outcome_to_modal    then INTERNALS.add_outcome_to_modal(m, ev, et, u)    end end
local function remove_outcome_from_modal(m, ev, et, u) if INTERNALS.remove_outcome_from_modal then INTERNALS.remove_outcome_from_modal(m, ev, et, u) end end
local apply_panel_theme = INTERNALS.apply_panel_theme
local apply_button_theme = INTERNALS.apply_button_theme
local apply_editbox_theme = INTERNALS.apply_editbox_theme
local apply_scrollbar_theme = INTERNALS.apply_scrollbar_theme
local style_font_string = INTERNALS.style_font_string

local function trim_text(value)
  return (tostring(value or "")):match("^%s*(.-)%s*$")
end

local function normalize_command_text(cmd)
  local minVal, maxVal = parse_command(cmd)
  if not minVal or not maxVal then
    return nil
  end
  return string.format("%d-%d", minVal, maxVal)
end

local RAND_ROLE_OPTIONS = {
  { key = "offensive", label = L_get("rand_role_offensive") },
  { key = "support", label = L_get("rand_role_support") },
  { key = "defensive", label = L_get("rand_role_defensive") },
}

local function infer_rand_role_from_name(value)
  local raw = _G.EasySanaluneCore.Text.normalize_name(value)

  if raw == "soutien" or raw == "support" or raw == "sout" then
    return "support"
  end
  if raw == "defense physique" or raw == "defense magique" or raw == "esquive" or raw == "dodge" then
    return "defensive"
  end
  return "offensive"
end

local function normalize_rand_role(value, nameFallback)
  local key = string.lower(trim_text(value))
  if key == "sout" then
    return "support"
  end
  if key == "offensive" or key == "support" or key == "defensive" then
    return key
  end
  return infer_rand_role_from_name(nameFallback)
end

local function build_outcomes_label_updater(modal, outcomesLabel, outcomesContent)
  return function()
    local lines = {}
    local exactKeys = {}
    for k, v in pairs(modal.outcomes or {}) do
      local idx = tonumber(k)
      if idx and v and v ~= "" then
        table.insert(exactKeys, idx)
      end
    end
    table.sort(exactKeys)
    for i = 1, #exactKeys do
      local idx = exactKeys[i]
      local line = string.format("%d = %s", idx, tostring(modal.outcomes[idx]))
      local follow = modal.outcomeFollow and modal.outcomeFollow[idx]
      if follow and tostring(follow) ~= "" then
        line = line .. " -> " .. tostring(follow)
      end
      table.insert(lines, line)
    end

    local ranges = modal.outcomeRanges or {}
    table.sort(ranges, function(a, b)
      if a.min == b.min then
        return a.max < b.max
      end
      return a.min < b.min
    end)
    for i = 1, #ranges do
      local entry = ranges[i]
      local line = string.format("%d-%d = %s", entry.min, entry.max, entry.text)
      if entry.follow and tostring(entry.follow) ~= "" then
        line = line .. " -> " .. tostring(entry.follow)
      end
      table.insert(lines, line)
    end

    local text = #lines > 0 and (L_get("modal_issues_title") .. "\n" .. table.concat(lines, "\n")) or L_get("modal_issues_none")
    if modal.randFollow and tostring(modal.randFollow) ~= "" then
      text = L_get("modal_followup_rand_line", tostring(modal.randFollow)) .. "\n" .. text
    end
    outcomesLabel:SetText(text)
    local neededHeight = outcomesLabel:GetStringHeight() + 8
    if neededHeight < 76 then
      neededHeight = 76
    end
    outcomesContent:SetHeight(neededHeight)
  end
end

local function get_profile_rand_names()
  local names = {}
  local state = get_state()
  local chars = state and state.CHARS
  if type(chars) ~= "table" then
    return names
  end
  for s = 1, #chars do
    local node = chars[s]
    if type(node) == "table" then
      if node.type == "section" then
        local items = node.items
        if type(items) == "table" then
          for i = 1, #items do
            local item = items[i]
            if type(item) == "table" and item.type ~= "section" then
              local nm = tostring(item.name or "")
              if nm ~= "" then
                names[#names + 1] = nm
              end
            end
          end
        end
      elseif node.type ~= "section" then
        local nm = tostring(node.name or "")
        if nm ~= "" then
          names[#names + 1] = nm
        end
      end
    end
  end
  return names
end

-- Choix du rand de suivi d’une issue de soutien.
-- Le champ Résultat détermine l’issue à modifier.
local function create_followup_picker(modal, ebOutcomeValue)
  local StdUi = get_stdui()
  if not StdUi then
    return nil
  end

  local trigger = StdUi:Button(modal, 96, 20, "")
  apply_button_theme(trigger)

  local popup = CreateFrame("Frame", nil, modal, "BackdropTemplate")
  popup:SetFrameStrata("TOOLTIP")
  popup:SetFrameLevel((modal:GetFrameLevel() or 1) + 30)
  popup:EnableMouse(true)
  popup:SetClampedToScreen(true)
  UI.Widgets.DialogSurface(popup)
  popup:Hide()

  local scroll, content = UI.Widgets.ScrollArea(popup, -6, 6)
  StdUi:GlueAcross(scroll, popup, 6, -6, -6, 6)

  -- Retrouver l’issue correspondant à la valeur saisie pour lui associer le suivi.
  local function match_existing_issue()
    if not ebOutcomeValue then
      return nil
    end
    local minVal, maxVal, kind = parse_outcome_selector(ebOutcomeValue:GetText())
    if not kind then
      return nil
    end
    if kind == "single" then
      if modal.outcomes and modal.outcomes[minVal] ~= nil then
        return "single", minVal
      end
    else
      if modal.outcomeRanges then
        for i = 1, #modal.outcomeRanges do
          local e = modal.outcomeRanges[i]
          if e.min == minVal and e.max == maxVal then
            return "range", i
          end
        end
      end
    end
    return nil
  end

  -- Si Résultat est vide, le suivi porte sur tout le rand.
  local function target_issue()
    local kind, key = match_existing_issue()
    if kind then
      return kind, key
    end
    local raw = ebOutcomeValue and ebOutcomeValue:GetText() or ""
    raw = tostring(raw):gsub("%s", "")
    if raw == "" then
      return "rand", nil
    end
    return nil
  end

  local function refresh_trigger_text()
    local sel = modal.pendingFollowRand
    local shown = (sel and tostring(sel) ~= "") and tostring(sel) or L_get("modal_followup_none")
    trigger:SetText(L_get("modal_followup_prefix", shown))
  end
  modal.resetFollowPicker = refresh_trigger_text

  -- Afficher le suivi enregistré pour l’issue ou le rand entier.
  local function sync_from_value()
    local kind, key = target_issue()
    if kind == "single" then
      modal.pendingFollowRand = modal.outcomeFollow and modal.outcomeFollow[key] or nil
    elseif kind == "range" then
      modal.pendingFollowRand = modal.outcomeRanges[key].follow
    elseif kind == "rand" then
      modal.pendingFollowRand = modal.randFollow
    else
      modal.pendingFollowRand = nil
    end
    refresh_trigger_text()
  end
  modal.syncFollowFromValue = sync_from_value

  local function hide_popup()
    popup:Hide()
  end
  modal.hideFollowPopup = hide_popup

  -- Enregistrer le suivi pour l’issue choisie, ou pour tout le rand si Résultat est vide.
  local function apply_selection(value)
    modal.pendingFollowRand = value
    local kind, key = target_issue()
    if kind == "single" and key ~= nil then
      local followMap = modal.outcomeFollow or {}
      followMap[key] = value
      modal.outcomeFollow = followMap
      if modal.updateOutcomesLabel then modal.updateOutcomesLabel() end
    elseif kind == "range" and key ~= nil then
      modal.outcomeRanges[key].follow = value
      if modal.updateOutcomesLabel then modal.updateOutcomesLabel() end
    elseif kind == "rand" then
      modal.randFollow = value
      if modal.updateOutcomesLabel then modal.updateOutcomesLabel() end
    end
    refresh_trigger_text()
  end

  local function rebuild()
    local kids = { content:GetChildren() }
    for i = 1, #kids do
      kids[i]:Hide()
      kids[i]:SetParent(nil)
    end

    local options = { { label = L_get("modal_followup_none"), value = nil } }
    local names = get_profile_rand_names()
    for i = 1, #names do
      options[#options + 1] = { label = names[i], value = names[i] }
    end

    local previous = nil
    for i = 1, #options do
      local option = options[i]
      local row = UI.Widgets.MenuButton(content, option.label, 180, 20)
      StdUi:GlueLeft(row, content, 2, 0, 0, 0)
      StdUi:GlueRight(row, content, -2, 0, 0, 0)
      if previous then
        StdUi:GlueBelow(row, previous, 0, -2)
      else
        StdUi:GlueTop(row, content, 0, -2)
      end
      previous = row
      row:SetScript("OnClick", function()
        apply_selection(option.value)
        hide_popup()
      end)
    end

    content:SetHeight(math.max(28, (#options * 22) + 4))
  end

  trigger:SetScript("OnClick", function()
    if popup:IsShown() then
      hide_popup()
      return
    end
    local popupW, popupH = 190, 170
    popup:ClearAllPoints()
    popup:SetPoint("TOPRIGHT", trigger, "BOTTOMRIGHT", 0, -2)
    popup:SetSize(popupW, popupH)
    if scroll.UpdateSize then
      scroll:UpdateSize(popupW - 12, popupH - 12)
    elseif scroll.SetSize then
      scroll:SetSize(popupW - 12, popupH - 12)
    end
    StdUi:GlueAcross(scroll, popup, 6, -6, -6, 6)
    rebuild()
    popup:Show()
  end)

  if ebOutcomeValue and ebOutcomeValue.HookScript then
    ebOutcomeValue:HookScript("OnTextChanged", sync_from_value)
  end

  modal:HookScript("OnHide", hide_popup)

  refresh_trigger_text()
  modal.followTrigger = trigger
  return trigger
end


local EPSILON_ICON_PATHS = {
  "Interface\\AddOns\\EpsilonLib\\Resources\\Epsilon_Icon.blp",
  "Interface\\AddOns\\Epsilon_AuraManager\\Texture\\EpsilonAuraIcon.blp",
  "Interface\\AddOns\\Epsilon_Launcher\\assets\\EpsilonTrayIcon.blp",
  "Interface\\AddOns\\Epsilon_Launcher\\assets\\EpsilonTrayIcon2025.blp",
  "Interface\\AddOns\\Epsilon_Launcher\\assets\\EpsilonBlueprintManagerIcon.blp",
  "Interface\\AddOns\\Epsilon_Launcher\\assets\\EpsilonBlueprintManagerIcon2025.blp",
  "Interface\\AddOns\\Epsilon_Merchant\\Icons\\SellJunk.tga",
  "Interface\\AddOns\\Epsilon_Phase_Codex\\assets\\CodexAdd.blp",
  "Interface\\AddOns\\Epsilon_Phase_Codex\\assets\\CodexDelete.blp",
  "Interface\\AddOns\\Epsilon_Phase_Codex\\assets\\CodexSave.blp",
}

local function set_icon_preview(textureWidget, icon)
  if not textureWidget then
    return
  end
  if icon and icon ~= "" then
    textureWidget:SetTexture(icon)
    textureWidget:Show()
  else
    textureWidget:SetTexture(nil)
    textureWidget:Hide()
  end
end

local function build_icon_bank()
  local icons = {}
  local dedup = {}
  local result = {}

  local function normalize_icon_path(icon)
    if type(icon) ~= "string" then
      return nil
    end
    if icon == "" then
      return nil
    end
    if string.find(icon, "\\") or string.find(icon, "/") then
      return icon
    end
    return "Interface\\ICONS\\" .. icon
  end

  local function add_icon(icon)
    local normalized = normalize_icon_path(icon)
    if normalized and not dedup[normalized] then
      dedup[normalized] = true
      result[#result + 1] = normalized
    end
  end

  if type(GetMacroIcons) == "function" then
    pcall(GetMacroIcons, icons)
  end

  if type(GetLooseMacroIcons) == "function" then
    pcall(GetLooseMacroIcons, icons)
  end

  if type(GetLooseMacroItemIcons) == "function" then
    pcall(GetLooseMacroItemIcons, icons)
  end

  for i = 1, #icons do
    add_icon(icons[i])
  end

  local trp3Api = rawget(_G, "TRP3_API")
  if trp3Api
      and trp3Api.utils
      and trp3Api.utils.resources
      and type(trp3Api.utils.resources.getIconList) == "function" then
    local ok, trpIcons = pcall(trp3Api.utils.resources.getIconList, "")
    if ok and type(trpIcons) == "table" then
      for i = 1, #trpIcons do
        add_icon(trpIcons[i])
      end
    end
  end

  for i = 1, #EPSILON_ICON_PATHS do
    add_icon(EPSILON_ICON_PATHS[i])
  end

  for _, icon in ipairs(_G.EasySanaluneCore.Spells.icons) do add_icon(icon) end
  return result
end

local function open_icon_picker(currentIcon, onSelect)
  UI.OpenIconPicker(currentIcon, onSelect, build_icon_bank())
end

local function attach_damage_button(modal)
  local button = UI.Widgets.NewButton(modal, L_get("damage_title"), 332, function()
    UI.OpenRandDamageEditor(modal.damageConfig, function(config)
      if not modal:IsShown() then return end
      modal.damageConfig = config
    end)
  end)
  button:SetPoint("TOPLEFT", 14, -321)
  modal.damageButton = button
end

UI.open_new_rand_form = function(onAccept)
  local StdUi = get_stdui()
  if not StdUi then
    return
  end

  if not UI.NEW_RAND_MODAL then
    local modal = StdUi:Panel(UIParent, 360, 390)
    attach_damage_button(modal)
    modal:SetFrameStrata("DIALOG")
    modal:SetFrameLevel(200)
    modal:EnableMouse(true)
    apply_panel_theme(modal)
    modal:Hide()
    make_modal_draggable(modal, "new_rand")
    apply_modal_position(modal, "new_rand")

    local title = StdUi:FontString(modal, L_get("modal_new_rand_title"))
    title:SetPoint("TOP", modal, "TOP", 0, -10)
    style_font_string(title, true)

    local lblName = StdUi:FontString(modal, L_get("modal_label_name"))
    lblName:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -35)
    style_font_string(lblName)
    local ebName = StdUi:SimpleEditBox(modal, 230, 20, "")
    ebName:SetPoint("LEFT", lblName, "RIGHT", 8, 0)
    apply_editbox_theme(ebName)

    local lblInfo = StdUi:FontString(modal, L_get("modal_label_info"))
    lblInfo:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -62)
    style_font_string(lblInfo)
    local ebInfo = StdUi:SimpleEditBox(modal, 230, 20, "1-100")
    ebInfo:SetPoint("LEFT", lblInfo, "RIGHT", 10, 0)
    apply_editbox_theme(ebInfo)

    local lblCmd = StdUi:FontString(modal, L_get("modal_label_rand"))
    lblCmd:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -89)
    style_font_string(lblCmd)
    local ebCmd = StdUi:SimpleEditBox(modal, 230, 20, "1-100")
    ebCmd:SetPoint("LEFT", lblCmd, "RIGHT", 7, 0)
    apply_editbox_theme(ebCmd)

    local lblRole = StdUi:FontString(modal, L_get("modal_label_rand_role"))
    lblRole:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -116)
    style_font_string(lblRole)

    local btnRoleOff = StdUi:Button(modal, 92, 20, L_get("rand_role_offensive"))
    btnRoleOff:SetPoint("LEFT", lblRole, "RIGHT", 8, 0)
    local btnRoleSupport = StdUi:Button(modal, 92, 20, L_get("rand_role_support"))
    btnRoleSupport:SetPoint("LEFT", btnRoleOff, "RIGHT", 4, 0)
    local btnRoleDef = StdUi:Button(modal, 92, 20, L_get("rand_role_defensive"))
    btnRoleDef:SetPoint("LEFT", btnRoleSupport, "RIGHT", 4, 0)

    local lblIcon = StdUi:FontString(modal, L_get("modal_label_icon"))
    lblIcon:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -143)
    style_font_string(lblIcon)
    local iconPreview = modal:CreateTexture(nil, "ARTWORK")
    iconPreview:SetSize(18, 18)
    iconPreview:SetPoint("LEFT", lblIcon, "RIGHT", 8, 0)
    local btnPickIcon = StdUi:Button(modal, 90, 20, L_get("modal_choose"))
    btnPickIcon:SetPoint("LEFT", iconPreview, "RIGHT", 8, 0)
    local btnClearIcon = StdUi:Button(modal, 70, 20, L_get("modal_icon_none"))
    btnClearIcon:SetPoint("LEFT", btnPickIcon, "RIGHT", 6, 0)

    local lblOutcomeValue = StdUi:FontString(modal, L_get("modal_label_result"))
    lblOutcomeValue:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -173)
    style_font_string(lblOutcomeValue)
    local ebOutcomeValue = StdUi:SimpleEditBox(modal, 45, 20, "")
    ebOutcomeValue:SetPoint("LEFT", lblOutcomeValue, "RIGHT", 8, 0)
    apply_editbox_theme(ebOutcomeValue)

    local lblOutcomeText = StdUi:FontString(modal, L_get("modal_label_action"))
    lblOutcomeText:SetPoint("LEFT", ebOutcomeValue, "RIGHT", 12, 0)
    style_font_string(lblOutcomeText)
    local ebOutcomeText = StdUi:SimpleEditBox(modal, 130, 20, "")
    ebOutcomeText:SetPoint("LEFT", lblOutcomeText, "RIGHT", 8, 0)
    apply_editbox_theme(ebOutcomeText)

    local btnAddOutcome = StdUi:Button(modal, 110, 20, L_get("modal_add_outcome"))
    btnAddOutcome:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -201)
    local btnRemoveOutcome = StdUi:Button(modal, 110, 20, L_get("modal_remove_outcome"))
    btnRemoveOutcome:SetPoint("LEFT", btnAddOutcome, "RIGHT", 8, 0)

    local outcomesScroll = StdUi:ScrollFrame(modal, 332, 90)
    outcomesScroll:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -227)
    apply_scrollbar_theme(outcomesScroll)
    local outcomesContent = outcomesScroll.scrollChild
    local outcomesLabel = StdUi:FontString(outcomesContent, L_get("modal_issues_none"))
    style_font_string(outcomesLabel)
    outcomesLabel:SetPoint("TOPLEFT", outcomesContent, "TOPLEFT", 0, 0)
    outcomesLabel:SetWidth(312)
    outcomesLabel:SetJustifyH("LEFT")
    outcomesLabel:SetJustifyV("TOP")

    local followTrigger = create_followup_picker(modal, ebOutcomeValue)
    if followTrigger then
      followTrigger:SetPoint("LEFT", btnRemoveOutcome, "RIGHT", 8, 0)
      followTrigger:Hide()
    end

    local btnOk = StdUi:Button(modal, 110, 22, L_get("modal_create"))
    btnOk:SetPoint("BOTTOMLEFT", modal, "BOTTOMLEFT", 70, 14)
    local btnCancel = StdUi:Button(modal, 110, 22, L_get("common_cancel"))
    btnCancel:SetPoint("LEFT", btnOk, "RIGHT", 8, 0)
    apply_button_theme(btnPickIcon)
    apply_button_theme(btnClearIcon)
    apply_button_theme(btnRoleOff)
    apply_button_theme(btnRoleSupport)
    apply_button_theme(btnRoleDef)
    apply_button_theme(btnAddOutcome)
    apply_button_theme(btnRemoveOutcome)
    apply_button_theme(btnOk, true)
    apply_button_theme(btnCancel)

    local roleButtons = {
      offensive = btnRoleOff,
      support = btnRoleSupport,
      defensive = btnRoleDef,
    }
    local function set_selected_role(roleKey)
      modal.selectedRandRole = normalize_rand_role(roleKey, modal.ebName and modal.ebName:GetText() or "")
      for _, option in ipairs(RAND_ROLE_OPTIONS) do
        local btn = roleButtons[option.key]
        if btn then
          apply_button_theme(btn, option.key == modal.selectedRandRole)
          if option.key == modal.selectedRandRole then
            if btn.SetBackdropColor then
              UI.Theme:Color(btn, "SetBackdropColor", "BG_SUCCESS")
            end
            if btn.SetBackdropBorderColor then
              UI.Theme:Color(btn, "SetBackdropBorderColor", "SUCCESS")
            end
          end
        end
      end
      modal.damageButton:SetShown(modal.selectedRandRole == "offensive")
      if modal.followTrigger then
        if modal.selectedRandRole == "support" then
          modal.followTrigger:Show()
        else
          modal.followTrigger:Hide()
          if modal.hideFollowPopup then
            modal.hideFollowPopup()
          end
        end
      end
    end

    btnRoleOff:SetScript("OnClick", function() set_selected_role("offensive") end)
    btnRoleSupport:SetScript("OnClick", function() set_selected_role("support") end)
    btnRoleDef:SetScript("OnClick", function() set_selected_role("defensive") end)

    local update_outcomes_label = build_outcomes_label_updater(modal, outcomesLabel, outcomesContent)

    btnAddOutcome:SetScript("OnClick", function()
      add_outcome_to_modal(modal, ebOutcomeValue, ebOutcomeText, update_outcomes_label)
    end)

    btnRemoveOutcome:SetScript("OnClick", function()
      remove_outcome_from_modal(modal, ebOutcomeValue, ebOutcomeText, update_outcomes_label)
    end)

    btnPickIcon:SetScript("OnClick", function()
      open_icon_picker(modal.selectedIcon, function(icon)
        modal.selectedIcon = icon
        set_icon_preview(iconPreview, icon)
      end)
    end)

    btnClearIcon:SetScript("OnClick", function()
      modal.selectedIcon = nil
      set_icon_preview(iconPreview, nil)
    end)

    btnOk:SetScript("OnClick", function()
      local name = trim_text(ebName:GetText())
      local info = trim_text(ebInfo:GetText())
      local cmd = trim_text(ebCmd:GetText())

      if name == "" then
        L_print("rand_name_required")
        return
      end

      local normalizedCmd = normalize_command_text(cmd)
      if not normalizedCmd then
        L_print("rand_format_invalid")
        return
      end
      cmd = normalizedCmd

      if info == "" then
        info = cmd
      end

      local callback = modal.onAccept
      modal:Hide()
      if callback then
        callback({
          type = "rand",
          name = name,
          info = info,
          command = cmd,
          rand_role = normalize_rand_role(modal.selectedRandRole, name),
          icon = modal.selectedIcon,
          is_default = false,
          outcomes = copy_outcomes(modal.outcomes),
          outcome_ranges = copy_outcome_ranges(modal.outcomeRanges),
          outcome_follow = copy_outcome_follow(modal.outcomeFollow),
          follow = modal.randFollow,
          damage = modal.damageConfig,
        })
      end
    end)

    btnCancel:SetScript("OnClick", function()
      modal:Hide()
    end)

    modal.ebName = ebName
    modal.ebInfo = ebInfo
    modal.ebCmd = ebCmd
    modal.iconPreview = iconPreview
    modal.selectedIcon = nil
    modal.ebOutcomeValue = ebOutcomeValue
    modal.ebOutcomeText = ebOutcomeText
    modal.updateOutcomesLabel = update_outcomes_label
    modal.setSelectedRole = set_selected_role
    UI.NEW_RAND_MODAL = modal
  end

  local modal = UI.NEW_RAND_MODAL
  modal.onAccept = onAccept
  modal.damageConfig = nil
  modal.ebName:SetText("")
  modal.ebInfo:SetText("1-100")
  modal.ebCmd:SetText("1-100")
  modal.selectedIcon = nil
  set_icon_preview(modal.iconPreview, nil)
  modal.outcomes = {}
  modal.outcomeRanges = {}
  modal.outcomeFollow = {}
  modal.randFollow = nil
  modal.pendingFollowRand = nil
  modal.ebOutcomeValue:SetText("")
  modal.ebOutcomeText:SetText("")
  if modal.resetFollowPicker then
    modal.resetFollowPicker()
  end
  modal.updateOutcomesLabel()
  modal.setSelectedRole("offensive")
  modal:Show()
  modal.ebName:SetFocus()
end

UI.open_edit_rand_form = function(randData)
  local StdUi = get_stdui()
  if not StdUi or not randData then
    return
  end

  if not UI.EDIT_RAND_MODAL then
    local modal = StdUi:Panel(UIParent, 360, 390)
    attach_damage_button(modal)
    modal:SetFrameStrata("DIALOG")
    modal:SetFrameLevel(200)
    modal:EnableMouse(true)
    apply_panel_theme(modal)
    modal:Hide()
    make_modal_draggable(modal, "edit_rand")
    apply_modal_position(modal, "edit_rand")

    local title = StdUi:FontString(modal, L_get("modal_edit_rand_title"))
    title:SetPoint("TOP", modal, "TOP", 0, -10)
    style_font_string(title, true)

    local lblName = StdUi:FontString(modal, L_get("modal_label_name"))
    lblName:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -35)
    style_font_string(lblName)
    local ebName = StdUi:SimpleEditBox(modal, 230, 20, "")
    ebName:SetPoint("LEFT", lblName, "RIGHT", 8, 0)
    apply_editbox_theme(ebName)

    local lblInfo = StdUi:FontString(modal, L_get("modal_label_info"))
    lblInfo:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -62)
    style_font_string(lblInfo)
    local ebInfo = StdUi:SimpleEditBox(modal, 230, 20, "")
    ebInfo:SetPoint("LEFT", lblInfo, "RIGHT", 10, 0)
    apply_editbox_theme(ebInfo)

    local lblCmd = StdUi:FontString(modal, L_get("modal_label_rand"))
    lblCmd:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -89)
    style_font_string(lblCmd)
    local ebCmd = StdUi:SimpleEditBox(modal, 230, 20, "")
    ebCmd:SetPoint("LEFT", lblCmd, "RIGHT", 7, 0)
    apply_editbox_theme(ebCmd)

    local lblRole = StdUi:FontString(modal, L_get("modal_label_rand_role"))
    lblRole:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -116)
    style_font_string(lblRole)

    local btnRoleOff = StdUi:Button(modal, 92, 20, L_get("rand_role_offensive"))
    btnRoleOff:SetPoint("LEFT", lblRole, "RIGHT", 8, 0)
    local btnRoleSupport = StdUi:Button(modal, 92, 20, L_get("rand_role_support"))
    btnRoleSupport:SetPoint("LEFT", btnRoleOff, "RIGHT", 4, 0)
    local btnRoleDef = StdUi:Button(modal, 92, 20, L_get("rand_role_defensive"))
    btnRoleDef:SetPoint("LEFT", btnRoleSupport, "RIGHT", 4, 0)

    local lblIcon = StdUi:FontString(modal, L_get("modal_label_icon"))
    lblIcon:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -143)
    style_font_string(lblIcon)
    local iconPreview = modal:CreateTexture(nil, "ARTWORK")
    iconPreview:SetSize(18, 18)
    iconPreview:SetPoint("LEFT", lblIcon, "RIGHT", 8, 0)
    local btnPickIcon = StdUi:Button(modal, 90, 20, L_get("modal_choose"))
    btnPickIcon:SetPoint("LEFT", iconPreview, "RIGHT", 8, 0)
    local btnClearIcon = StdUi:Button(modal, 70, 20, L_get("modal_icon_none"))
    btnClearIcon:SetPoint("LEFT", btnPickIcon, "RIGHT", 6, 0)

    local lblOutcomeValue = StdUi:FontString(modal, L_get("modal_label_result"))
    lblOutcomeValue:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -173)
    style_font_string(lblOutcomeValue)
    local ebOutcomeValue = StdUi:SimpleEditBox(modal, 45, 20, "")
    ebOutcomeValue:SetPoint("LEFT", lblOutcomeValue, "RIGHT", 8, 0)
    apply_editbox_theme(ebOutcomeValue)

    local lblOutcomeText = StdUi:FontString(modal, L_get("modal_label_action"))
    lblOutcomeText:SetPoint("LEFT", ebOutcomeValue, "RIGHT", 12, 0)
    style_font_string(lblOutcomeText)
    local ebOutcomeText = StdUi:SimpleEditBox(modal, 130, 20, "")
    ebOutcomeText:SetPoint("LEFT", lblOutcomeText, "RIGHT", 8, 0)
    apply_editbox_theme(ebOutcomeText)

    local btnAddOutcome = StdUi:Button(modal, 110, 20, L_get("modal_add_outcome"))
    btnAddOutcome:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -201)
    local btnRemoveOutcome = StdUi:Button(modal, 110, 20, L_get("modal_remove_outcome"))
    btnRemoveOutcome:SetPoint("LEFT", btnAddOutcome, "RIGHT", 8, 0)

    local outcomesScroll = StdUi:ScrollFrame(modal, 332, 90)
    outcomesScroll:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -227)
    apply_scrollbar_theme(outcomesScroll)
    local outcomesContent = outcomesScroll.scrollChild
    local outcomesLabel = StdUi:FontString(outcomesContent, L_get("modal_issues_none"))
    style_font_string(outcomesLabel)
    outcomesLabel:SetPoint("TOPLEFT", outcomesContent, "TOPLEFT", 0, 0)
    outcomesLabel:SetWidth(312)
    outcomesLabel:SetJustifyH("LEFT")
    outcomesLabel:SetJustifyV("TOP")

    local followTrigger = create_followup_picker(modal, ebOutcomeValue)
    if followTrigger then
      followTrigger:SetPoint("LEFT", btnRemoveOutcome, "RIGHT", 8, 0)
      followTrigger:Hide()
    end

    local btnOk = StdUi:Button(modal, 110, 22, L_get("common_save"))
    btnOk:SetPoint("BOTTOMLEFT", modal, "BOTTOMLEFT", 70, 14)
    local btnCancel = StdUi:Button(modal, 110, 22, L_get("common_cancel"))
    btnCancel:SetPoint("LEFT", btnOk, "RIGHT", 8, 0)
    apply_button_theme(btnPickIcon)
    apply_button_theme(btnClearIcon)
    apply_button_theme(btnRoleOff)
    apply_button_theme(btnRoleSupport)
    apply_button_theme(btnRoleDef)
    apply_button_theme(btnAddOutcome)
    apply_button_theme(btnRemoveOutcome)
    apply_button_theme(btnOk, true)
    apply_button_theme(btnCancel)

    local roleButtons = {
      offensive = btnRoleOff,
      support = btnRoleSupport,
      defensive = btnRoleDef,
    }
    local function set_selected_role(roleKey)
      modal.selectedRandRole = normalize_rand_role(roleKey, modal.ebName and modal.ebName:GetText() or "")
      for _, option in ipairs(RAND_ROLE_OPTIONS) do
        local btn = roleButtons[option.key]
        if btn then
          apply_button_theme(btn, option.key == modal.selectedRandRole)
          if option.key == modal.selectedRandRole then
            if btn.SetBackdropColor then
              UI.Theme:Color(btn, "SetBackdropColor", "BG_SUCCESS")
            end
            if btn.SetBackdropBorderColor then
              UI.Theme:Color(btn, "SetBackdropBorderColor", "SUCCESS")
            end
          end
        end
      end
      modal.damageButton:SetShown(modal.selectedRandRole == "offensive")
      if modal.followTrigger then
        if modal.selectedRandRole == "support" then
          modal.followTrigger:Show()
        else
          modal.followTrigger:Hide()
          if modal.hideFollowPopup then
            modal.hideFollowPopup()
          end
        end
      end
    end

    btnRoleOff:SetScript("OnClick", function() set_selected_role("offensive") end)
    btnRoleSupport:SetScript("OnClick", function() set_selected_role("support") end)
    btnRoleDef:SetScript("OnClick", function() set_selected_role("defensive") end)

    local update_outcomes_label = build_outcomes_label_updater(modal, outcomesLabel, outcomesContent)

    btnAddOutcome:SetScript("OnClick", function()
      add_outcome_to_modal(modal, ebOutcomeValue, ebOutcomeText, update_outcomes_label)
    end)

    btnRemoveOutcome:SetScript("OnClick", function()
      remove_outcome_from_modal(modal, ebOutcomeValue, ebOutcomeText, update_outcomes_label)
    end)

    btnPickIcon:SetScript("OnClick", function()
      open_icon_picker(modal.selectedIcon, function(icon)
        modal.selectedIcon = icon
        set_icon_preview(iconPreview, icon)
      end)
    end)

    btnClearIcon:SetScript("OnClick", function()
      modal.selectedIcon = nil
      set_icon_preview(iconPreview, nil)
    end)

    btnOk:SetScript("OnClick", function()
      local target = modal.targetRand
      if not target then
        modal:Hide()
        return
      end

      local name = trim_text(ebName:GetText())
      local info = trim_text(ebInfo:GetText())
      local cmd = trim_text(ebCmd:GetText())

      if name == "" then
        L_print("rand_name_required")
        return
      end

      local normalizedCmd = normalize_command_text(cmd)
      if not normalizedCmd then
        L_print("rand_format_invalid")
        return
      end
      cmd = normalizedCmd

      local previousCommand = trim_text(target.command)
      if info == "" or target.is_default or info == previousCommand then
        info = cmd
      end

      target.name = name
      target.info = info
      target.command = cmd
      target.rand_role = normalize_rand_role(modal.selectedRandRole, name)
      target.icon = modal.selectedIcon
      target.outcomes = copy_outcomes(modal.outcomes)
      target.outcome_ranges = copy_outcome_ranges(modal.outcomeRanges)
      target.outcome_follow = copy_outcome_follow(modal.outcomeFollow)
      target.follow = modal.randFollow
      target.damage = modal.damageConfig

      modal:Hide()
      UI.REFRESH()
    end)

    btnCancel:SetScript("OnClick", function()
      modal:Hide()
    end)

    modal.ebName = ebName
    modal.ebInfo = ebInfo
    modal.ebCmd = ebCmd
    modal.iconPreview = iconPreview
    modal.selectedIcon = nil
    modal.ebOutcomeValue = ebOutcomeValue
    modal.ebOutcomeText = ebOutcomeText
    modal.updateOutcomesLabel = update_outcomes_label
    modal.setSelectedRole = set_selected_role
    UI.EDIT_RAND_MODAL = modal
  end

  local modal = UI.EDIT_RAND_MODAL
  modal.targetRand = randData
  modal.damageConfig = _G.EasySanaluneCore.Damage.normalize_rand(randData.damage)
  modal.ebName:SetText(tostring(randData.name or ""))
  modal.ebInfo:SetText(tostring(randData.info or ""))
  modal.ebCmd:SetText(tostring(randData.command or ""))
  modal.selectedIcon = randData.icon
  set_icon_preview(modal.iconPreview, randData.icon)
  modal.outcomes = copy_outcomes(randData.outcomes)
  modal.outcomeRanges = copy_outcome_ranges(randData.outcome_ranges)
  modal.outcomeFollow = copy_outcome_follow(randData.outcome_follow)
  modal.randFollow = randData.follow
  modal.pendingFollowRand = nil
  modal.ebOutcomeValue:SetText("")
  modal.ebOutcomeText:SetText("")
  if modal.resetFollowPicker then
    modal.resetFollowPicker()
  end
  modal.updateOutcomesLabel()
  modal.setSelectedRole(normalize_rand_role(randData.rand_role, randData.name))
  modal:Show()
  modal.ebName:SetFocus()
end

UI.open_new_section_form = function(onAccept)
  local StdUi = get_stdui()
  if not StdUi then
    return
  end

  if not UI.NEW_SECTION_MODAL then
    local modal = StdUi:Panel(UIParent, 320, 110)
    modal:SetFrameStrata("DIALOG")
    modal:SetFrameLevel(200)
    modal:EnableMouse(true)
    apply_panel_theme(modal)
    modal:Hide()
    make_modal_draggable(modal, "new_section")
    apply_modal_position(modal, "new_section")

    local title = StdUi:FontString(modal, L_get("modal_new_section_title"))
    title:SetPoint("TOP", modal, "TOP", 0, -10)
    style_font_string(title, true)

    local lblName = StdUi:FontString(modal, L_get("modal_label_name"))
    lblName:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -40)
    style_font_string(lblName)
    local ebName = StdUi:SimpleEditBox(modal, 220, 20, "")
    ebName:SetPoint("LEFT", lblName, "RIGHT", 8, 0)
    apply_editbox_theme(ebName)

    local btnOk = StdUi:Button(modal, 110, 22, L_get("modal_create"))
    btnOk:SetPoint("BOTTOMLEFT", modal, "BOTTOMLEFT", 48, 10)
    local btnCancel = StdUi:Button(modal, 110, 22, L_get("common_cancel"))
    btnCancel:SetPoint("LEFT", btnOk, "RIGHT", 8, 0)
    apply_button_theme(btnOk, true)
    apply_button_theme(btnCancel)

    btnOk:SetScript("OnClick", function()
      local name = tostring(ebName:GetText() or "")
      if name == "" then
        L_print("section_name_required")
        return
      end

      local callback = modal.onAccept
      modal:Hide()
      if callback then
        callback({ type = "section", name = name, expanded = true, items = {} })
      end
    end)

    btnCancel:SetScript("OnClick", function()
      modal:Hide()
    end)

    modal.ebName = ebName
    UI.NEW_SECTION_MODAL = modal
  end

  local modal = UI.NEW_SECTION_MODAL
  modal.onAccept = onAccept
  modal.ebName:SetText("")
  modal:Show()
  modal.ebName:SetFocus()
end

UI.open_edit_section_form = function(sectionData)
  local StdUi = get_stdui()
  if not StdUi or not sectionData then
    return
  end

  if not UI.EDIT_SECTION_MODAL then
    local modal = StdUi:Panel(UIParent, 320, 110)
    modal:SetFrameStrata("DIALOG")
    modal:SetFrameLevel(200)
    modal:EnableMouse(true)
    apply_panel_theme(modal)
    modal:Hide()
    make_modal_draggable(modal, "edit_section")
    apply_modal_position(modal, "edit_section")

    local title = StdUi:FontString(modal, L_get("modal_edit_section_title"))
    title:SetPoint("TOP", modal, "TOP", 0, -10)
    style_font_string(title, true)

    local lblName = StdUi:FontString(modal, L_get("modal_label_name"))
    lblName:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -40)
    style_font_string(lblName)
    local ebName = StdUi:SimpleEditBox(modal, 220, 20, "")
    ebName:SetPoint("LEFT", lblName, "RIGHT", 8, 0)
    apply_editbox_theme(ebName)

    local btnOk = StdUi:Button(modal, 110, 22, L_get("common_save"))
    btnOk:SetPoint("BOTTOMLEFT", modal, "BOTTOMLEFT", 48, 10)
    local btnCancel = StdUi:Button(modal, 110, 22, L_get("common_cancel"))
    btnCancel:SetPoint("LEFT", btnOk, "RIGHT", 8, 0)
    apply_button_theme(btnOk, true)
    apply_button_theme(btnCancel)

    btnOk:SetScript("OnClick", function()
      local target = modal.targetSection
      if not target then
        modal:Hide()
        return
      end

      local name = tostring(ebName:GetText() or "")
      if name == "" then
        L_print("section_name_required")
        return
      end

      target.name = name
      modal:Hide()
      UI.REFRESH()
    end)

    btnCancel:SetScript("OnClick", function()
      modal:Hide()
    end)

    modal.ebName = ebName
    UI.EDIT_SECTION_MODAL = modal
  end

  local modal = UI.EDIT_SECTION_MODAL
  modal.targetSection = sectionData
  modal.ebName:SetText(tostring(sectionData.name or ""))
  modal:Show()
  modal.ebName:SetFocus()
end
