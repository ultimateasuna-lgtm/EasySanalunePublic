-- Liste et édition des buffs du profil, calcul des bonus appliqués aux rands.

local UI = _G.EasySanaluneUI
if not UI then
  return
end

local BUFF_WINDOW_MIN_W = 300
local BUFF_WINDOW_MIN_H = 220
local BUFF_STATS_FONT_SIZE = 12
local BUFF_ICON_BUTTON_SIZE = 16
local BUFF_CLOSE_BUTTON_SIZE = BUFF_ICON_BUTTON_SIZE
local BUFF_SYMBOL_FONT_SIZE = 10
local BUFF_CLOSE_LABEL_OFFSET_X = 0
local BUFF_CLOSE_LABEL_OFFSET_Y = 0
local BUFF_X_LABEL_OFFSET_X = 1
local BUFF_X_LABEL_OFFSET_Y = 1
local BUFF_CATEGORY_ROW_HEIGHT = 24
local BUFF_CATEGORY_ICON_BUTTON_SIZE = BUFF_ICON_BUTTON_SIZE
local BUFF_CATEGORY_ADD_BUTTON_WIDTH = 16
local BUFF_ROW_ICON_BUTTON_SIZE = BUFF_ICON_BUTTON_SIZE
local BUFF_ROW_HEIGHT = 48
local BUFF_RESET_BUTTON_WIDTH = 52
local BUFF_SECTION_EDIT_BUTTON_WIDTH = 56
local BUFF_ROW_EDIT_BUTTON_WIDTH = 58

local INTERNALS = UI._internals or {}
---@type EasySanaluneCore|nil
local Core = rawget(_G, "EasySanaluneCore")
local Text = (Core and Core.Text) or {}

UI.Buffs = UI.Buffs or {}

local sanitize_stats_list
local RESET_BUFFS_POPUP_KEY = "EASYSANALUNE_RESET_BUFFS_CONFIRM"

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
local style_font_string = INTERNALS.style_font_string
local make_modal_draggable = INTERNALS.make_modal_draggable
local apply_modal_position = INTERNALS.apply_modal_position
local parse_command = INTERNALS.parse_command
local W = UI.Widgets

local function sanitize_line(text)
  return Text.trim(Text.sanitize_single_line(text))
end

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
  local offsetX = BUFF_CLOSE_LABEL_OFFSET_X
  local offsetY = BUFF_CLOSE_LABEL_OFFSET_Y
  if symbol == "x" then
    offsetX = offsetX + BUFF_X_LABEL_OFFSET_X
    offsetY = offsetY + BUFF_X_LABEL_OFFSET_Y
  end

  label:ClearAllPoints()
  label:SetPoint("CENTER", button, "CENTER", offsetX, offsetY)
  label:SetText(symbol or "")
  if label.SetRotation then
    pcall(label.SetRotation, label, 0)
  end
  style_font_string(label, true)
  apply_font_size(label, BUFF_SYMBOL_FONT_SIZE)
  if label.SetJustifyH then
    label:SetJustifyH("CENTER")
  end
  if label.SetJustifyV then
    label:SetJustifyV("MIDDLE")
  end
end

local STAT_OPTIONS = {
  { key = "all_stats", label = L_get("buff_stat_all_stats"), aliases = { "toutes les stats", "all", "all stats" } },
  { key = "all_offensive_stats", label = L_get("buff_stat_all_offensive"), aliases = { "ttes les stats offensives", "toutes les stats offensives", "stats offensives", "offensives" } },
  { key = "all_defensive_stats", label = L_get("buff_stat_all_defensive"), aliases = { "ttes les stats defensives", "toutes les stats defensives", "toutes les stats défensives", "stats defensives", "stats défensives", "defensives", "défensives" } },
  { key = "all_crit_success", label = L_get("buff_stat_all_crit_success"), aliases = { "ttes les reussites crits", "toutes les reussites crits", "toutes les réussites crits", "all crit", "all crit success" } },
  { key = "crit_off_success", label = L_get("buff_stat_crit_off_success"), aliases = { "reussite crit off", "réussite crit off", "crit off" } },
  { key = "crit_def_success", label = L_get("buff_stat_crit_def_success"), aliases = { "reussite crit def", "réussite crit def", "crit def" } },
  { key = "attaque_physique", label = L_get("buff_stat_atk_phy"), aliases = { "attaque physique" } },
  { key = "attaque_magique", label = L_get("buff_stat_atk_mag"), aliases = { "attaque magique" } },
  { key = "soutien", label = L_get("buff_stat_support"), aliases = { "soutien" } },
  { key = "defense_physique", label = L_get("buff_stat_def_phy"), aliases = { "defense physique", "défense physique" } },
  { key = "defense_magique", label = L_get("buff_stat_def_mag"), aliases = { "defense magique", "défense magique" } },
  { key = "esquive", label = L_get("buff_stat_dodge"), aliases = { "esquive" } },
}

local AGGREGATE_STAT_KEYS = {
  all_stats = true,
  all_offensive_stats = true,
  all_defensive_stats = true,
  all_crit_success = true,
}

local MULTI_STAT_OPTIONS = {}
for i = 1, #STAT_OPTIONS do
  local option = STAT_OPTIONS[i]
  if not AGGREGATE_STAT_KEYS[option.key] then
    MULTI_STAT_OPTIONS[#MULTI_STAT_OPTIONS + 1] = option
  end
end

local normalize_name = Text.normalize_name

local function find_stat_option(value, optionList)
  local normalized = normalize_name(value)
  local list = optionList or STAT_OPTIONS
  if normalized == "" then
    return nil, nil
  end

  for i = 1, #list do
    local option = list[i]
    if option.key == value then
      return option, i
    end
    if normalize_name(option.label) == normalized then
      return option, i
    end
    for j = 1, #(option.aliases or {}) do
      if normalize_name(option.aliases[j]) == normalized then
        return option, i
      end
    end
  end

  return nil, nil
end

local function get_current_rand_target_options()
  local STATE = get_state()
  local out = {}
  local seen = {}

  local function add_target(sectionName, entry)
    if type(entry) ~= "table" or entry.type == "section" then
      return
    end

    local name = sanitize_line(entry.name or "")
    if name == "" then
      return
    end

    if find_stat_option(name, STAT_OPTIONS) then
      return
    end

    local normalized = normalize_name(name)
    if normalized == "" then
      return
    end

    local sectionLabel = sanitize_line(sectionName or "")
    local label = sectionLabel ~= "" and (sectionLabel .. " > " .. name) or name
    -- Afficher aussi les rands homonymes de catégories différentes.
    -- Le bonus s’applique par nom et touche donc chacun de ces rands.
    out[#out + 1] = {
      key = name,
      label = label,
      aliases = { name },
    }
  end

  local function walk_entries(list, currentSectionName)
    if type(list) ~= "table" then
      return
    end

    for i = 1, #list do
      local entry = list[i]
      if type(entry) == "table" then
        if entry.type == "section" then
          walk_entries(entry.items or {}, sanitize_line(entry.name or ""))
        else
          add_target(currentSectionName, entry)
        end
      end
    end
  end

  walk_entries(STATE and STATE.CHARS or {}, "")

  table.sort(out, function(a, b)
    return normalize_name(a.label) < normalize_name(b.label)
  end)

  return out
end

local function build_single_target_options()
  local options = {}
  for i = 1, #STAT_OPTIONS do
    options[#options + 1] = STAT_OPTIONS[i]
  end

  local customTargets = get_current_rand_target_options()
  for i = 1, #customTargets do
    options[#options + 1] = customTargets[i]
  end

  return options
end

local function build_multi_target_options()
  local options = {}
  for i = 1, #MULTI_STAT_OPTIONS do
    options[#options + 1] = MULTI_STAT_OPTIONS[i]
  end

  local customTargets = get_current_rand_target_options()
  for i = 1, #customTargets do
    options[#options + 1] = customTargets[i]
  end

  return options
end

local function resolve_target_key(value)
  local raw = sanitize_line(value or "")
  if raw == "" then
    return nil
  end

  local option = find_stat_option(raw, STAT_OPTIONS)
  return option and option.key or raw
end

local function get_stat_option_by_rand_name(randName)
  local option = find_stat_option(randName, STAT_OPTIONS)
  return option
end

local function format_range(minVal, maxVal)
  return tostring(minVal) .. "-" .. tostring(maxVal)
end

sanitize_stats_list = function(stats)
  local out = {}
  local seen = {}
  if type(stats) ~= "table" then
    return out
  end

  for i = 1, #stats do
    local raw = sanitize_line(stats[i] or "")
    if raw ~= "" then
      local key = resolve_target_key(raw)
      local option = key and find_stat_option(key, STAT_OPTIONS) or nil
      local seenKey = option and option.key or normalize_name(key)
      if key and seenKey ~= "" and not seen[seenKey] then
        seen[seenKey] = true
        out[#out + 1] = key
      end
    end
  end

  return out
end

local function get_entry_stat_keys(entry)
  local keys = sanitize_stats_list(entry and entry.stats)
  if #keys > 0 then
    return keys
  end

  local fallbackKey = resolve_target_key(entry and entry.stat or "")
  if fallbackKey then
    return { fallbackKey }
  end

  return {}
end

local function format_entry_stats_label(entry)
  local keys = get_entry_stat_keys(entry)
  if #keys == 0 then
    local option = STAT_OPTIONS[1]
    return option and option.label or ""
  end

  local labels = {}
  for i = 1, #keys do
    local option = find_stat_option(keys[i], STAT_OPTIONS)
    labels[#labels + 1] = option and option.label or tostring(keys[i] or "")
  end

  if #labels == 0 then
    local option = STAT_OPTIONS[1]
    return option and option.label or ""
  end

  return table.concat(labels, ", ")
end

local function get_entry_value_text(entry)
  local hasPerStatValues = type(entry and entry.values) == "table"
  if not hasPerStatValues then
    return string.format("%+d", tonumber(entry and entry.value) or 0)
  end

  local keys = get_entry_stat_keys(entry)
  if #keys == 0 then
    return string.format("%+d", tonumber(entry and entry.value) or 0)
  end

  local sharedValue = nil
  for i = 1, #keys do
    local key = keys[i]
    local rawValue = entry.values[key]
    local numericValue = rawValue ~= nil and tonumber(rawValue) or tonumber(entry and entry.value) or 0
    if sharedValue == nil then
      sharedValue = numericValue
    elseif sharedValue ~= numericValue then
      return "..."
    end
  end

  return string.format("%+d", sharedValue or 0)
end

local function get_option_label_by_key(key)
  local option = find_stat_option(key, STAT_OPTIONS)
  return option and option.label or tostring(key or "")
end

local function constrain_button_label(button, leftInset, rightInset)
  if not button then
    return
  end

  local label = button.text or button.label or button:GetFontString()
  if not label then
    return
  end

  label:ClearAllPoints()
  label:SetPoint("LEFT", button, "LEFT", leftInset or 6, 0)
  label:SetPoint("RIGHT", button, "RIGHT", -(rightInset or 6), 0)
  if label.SetJustifyH then
    label:SetJustifyH("LEFT")
  end
  if label.SetWordWrap then
    label:SetWordWrap(false)
  end
end

local function constrain_checkbox_label(checkbox, owner, rightInset)
  if not checkbox then
    return
  end

  local label = checkbox.text or checkbox.label or checkbox:GetFontString()
  if not label then
    return
  end

  local target = checkbox.target or checkbox
  local container = owner or checkbox

  label:ClearAllPoints()
  label:SetPoint("LEFT", target, "RIGHT", 5, 0)
  label:SetPoint("RIGHT", container, "RIGHT", -(rightInset or 6), 0)
  if label.SetJustifyH then
    label:SetJustifyH("LEFT")
  end
  if label.SetWordWrap then
    label:SetWordWrap(false)
  end
end

-- Réutiliser le même FontString avec la police des boutons StdUi pour mesurer les libellés.
local _measure_dropdown_fontstring = nil
local function measure_dropdown_label_width(text)
  local raw = tostring(text or "")
  if raw == "" then
    return 0
  end
  if not _measure_dropdown_fontstring then
    local owner = UIParent
    _measure_dropdown_fontstring = owner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    _measure_dropdown_fontstring:Hide()
  end
  _measure_dropdown_fontstring:SetText(raw)
  return _measure_dropdown_fontstring:GetStringWidth() or 0
end

-- Ajuster le menu au bouton, aux libellés et au nombre de lignes, dans les limites prévues.
-- La largeur utile exclut les marges et la barre de défilement.
local function compute_dropdown_popup_size(options, triggerWidth, rowHeight, opts)
  opts = opts or {}
  local minPopupWidth = tonumber(opts.minPopupWidth) or 180
  local maxPopupWidth = tonumber(opts.maxPopupWidth) or 380
  local minPopupHeight = tonumber(opts.minPopupHeight) or 60
  local maxPopupHeight = tonumber(opts.maxPopupHeight) or 320
  local rowExtraWidth = tonumber(opts.rowExtraWidth) or 40 -- Marge pour la case à cocher.
  local verticalPadding = tonumber(opts.verticalPadding) or 16

  local longest = 0
  for i = 1, #(options or {}) do
    local opt = options[i]
    if opt and opt.label then
      local w = measure_dropdown_label_width(opt.label)
      if w > longest then
        longest = w
      end
    end
  end

  local desiredContentWidth = longest + rowExtraWidth
  local triggerW = tonumber(triggerWidth) or 0
  if triggerW > desiredContentWidth then
    desiredContentWidth = triggerW
  end
  if desiredContentWidth < minPopupWidth then
    desiredContentWidth = minPopupWidth
  end
  if desiredContentWidth > maxPopupWidth then
    desiredContentWidth = maxPopupWidth
  end

  local count = #(options or {})
  local desiredHeight = count * rowHeight + verticalPadding
  if desiredHeight < minPopupHeight then
    desiredHeight = minPopupHeight
  end
  if desiredHeight > maxPopupHeight then
    desiredHeight = maxPopupHeight
  end

  local rowWidth = desiredContentWidth - 32
  if rowWidth < 60 then
    rowWidth = 60
  end

  return desiredContentWidth, desiredHeight, rowWidth
end

-- Superposer une bordure qui laisse passer les clics. Dans un ScrollFrame,
-- les bordures des boutons peuvent sinon recouvrir le bord de la liste.
local function add_border_overlay(host)
  if not host or not host.CreateTexture then
    return nil
  end
  if host._esBorderVeil then
    return host._esBorderVeil
  end

  local veil = CreateFrame("Frame", nil, host, "BackdropTemplate")
  veil:SetAllPoints(host)
  veil:SetFrameStrata(host:GetFrameStrata())
  veil:SetFrameLevel((host:GetFrameLevel() or 1) + 30)
  veil:EnableMouse(false)
  veil:EnableMouseWheel(false)

  if veil.SetBackdrop then
    veil:SetBackdrop({
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 1,
      insets = { left = 2, right = 2, top = 2, bottom = 2 }
    })
  end
  if veil.SetBackdropColor then
    UI.Theme:Color(veil, "SetBackdropColor", nil, 0)
  end
  if veil.SetBackdropBorderColor then
    UI.Theme:Color(veil, "SetBackdropBorderColor", "BORDER_FOCUS")
  end

  host._esBorderVeil = veil
  return veil
end

local function create_stat_dropdown(parent, initialValue, onSelect, optionsProvider)
  local StdUi = get_stdui()
  if not StdUi then
    return nil, function() end, function() return nil end
  end

  local function get_options()
    if type(optionsProvider) == "function" then
      local provided = optionsProvider()
      if type(provided) == "table" and #provided > 0 then
        return provided
      end
    elseif type(optionsProvider) == "table" and #optionsProvider > 0 then
      return optionsProvider
    end
    return STAT_OPTIONS
  end

  local selectedKey = resolve_target_key(initialValue) or (STAT_OPTIONS[1] and STAT_OPTIONS[1].key or nil)
  local trigger = StdUi:Button(parent, 180, 20, "")
  apply_button_theme(trigger)
  constrain_button_label(trigger, 6, 6)

  local dropdown = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  dropdown:SetFrameStrata("TOOLTIP")
  dropdown:SetFrameLevel((parent:GetFrameLevel() or 1) + 20)
  dropdown:EnableMouse(true)
  dropdown:SetClampedToScreen(true)
  W.DialogSurface(dropdown)
  dropdown:Hide()

  local scroll, content = W.ScrollArea(dropdown, -6, 6)
  StdUi:GlueAcross(scroll, dropdown, 6, -6, -6, 6)

  local function get_selected_option()
    local options = get_options()
    local option = find_stat_option(selectedKey, options)
    if option then
      return option
    end
    return options[1]
  end

  local function refresh_trigger_text()
    local option = get_selected_option()
    trigger:SetText(option and option.label or "")
  end

  local function hide_dropdown()
    dropdown:Hide()
  end

  local function rebuild_dropdown()
    local children = { content:GetChildren() }
    for i = 1, #children do
      children[i]:Hide()
      children[i]:SetParent(nil)
    end

    local previous = nil
    local options = get_options()
    local selectedOption = get_selected_option()
    local selectedOptionKey = selectedOption and selectedOption.key or nil

    local _, _, rowWidth = compute_dropdown_popup_size(options, trigger:GetWidth(), 22, {
      minPopupWidth = 180,
      maxPopupWidth = 420,
      minPopupHeight = 60,
      maxPopupHeight = 320,
      rowExtraWidth = 24,
    })

    for i = 1, #options do
      local option = options[i]
      local row = W.MenuButton(content, option.label, rowWidth, 20, option.key == selectedOptionKey)
      StdUi:GlueLeft(row, content, 2, 0, 0, 0)
      StdUi:GlueRight(row, content, -2, 0, 0, 0)
      if previous then
        StdUi:GlueBelow(row, previous, 0, -2)
      else
        StdUi:GlueTop(row, content, 0, -2)
      end
      previous = row

      row:SetScript("OnClick", function()
        selectedKey = option.key
        refresh_trigger_text()
        hide_dropdown()
        if onSelect then
          onSelect(option, i)
        end
      end)
    end

    content:SetHeight(math.max(28, (#options * 22) + 4))
  end

  trigger:SetScript("OnClick", function()
    if dropdown:IsShown() then
      hide_dropdown()
      return
    end

    -- Appeler UpdateSize avant de reconstruire les lignes. Sinon StdUi conserve
    -- la largeur initiale du contenu, même après un redimensionnement du menu.
    local options = get_options()
    local popupW, popupH = compute_dropdown_popup_size(options, trigger:GetWidth(), 22, {
      minPopupWidth = 180,
      maxPopupWidth = 460,
      minPopupHeight = 60,
      maxPopupHeight = 480,
      rowExtraWidth = 24,
    })
    dropdown:ClearAllPoints()
    dropdown:SetPoint("TOPLEFT", trigger, "BOTTOMLEFT", 0, -2)
    dropdown:SetSize(popupW, popupH)
    if scroll and scroll.UpdateSize then
      scroll:UpdateSize(popupW - 12, popupH - 12)
    elseif scroll and scroll.SetSize then
      scroll:SetSize(popupW - 12, popupH - 12)
    end
    StdUi:GlueAcross(scroll, dropdown, 6, -6, -6, 6)

    rebuild_dropdown()
    dropdown:Show()
  end)

  refresh_trigger_text()

  return trigger, hide_dropdown, function()
    return get_selected_option()
  end
end

local function create_multi_target_dropdown(parent, optionsProvider, selectedMap)
  local StdUi = get_stdui()
  if not StdUi then
    return nil, function() end, function() return {} end
  end

  local function get_options()
    if type(optionsProvider) == "function" then
      local provided = optionsProvider()
      if type(provided) == "table" then
        return provided
      end
    elseif type(optionsProvider) == "table" then
      return optionsProvider
    end
    return {}
  end

  local trigger = StdUi:Button(parent, 220, 20, "")
  apply_button_theme(trigger)
  constrain_button_label(trigger, 6, 6)

  local dropdown = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  dropdown:SetFrameStrata("TOOLTIP")
  dropdown:SetFrameLevel((parent:GetFrameLevel() or 1) + 22)
  dropdown:EnableMouse(true)
  dropdown:SetClampedToScreen(true)
  W.DialogSurface(dropdown)
  dropdown:Hide()

  local scroll, content = W.ScrollArea(dropdown, -6, 6)
  StdUi:GlueAcross(scroll, dropdown, 6, -6, -6, 6)
  if content.SetClipsChildren then
    content:SetClipsChildren(true)
  end

  local function get_selected_keys()
    local out = {}
    local seen = {}
    local options = get_options()
    for i = 1, #options do
      local option = options[i]
      if option and option.key and selectedMap[option.key] and not seen[option.key] then
        seen[option.key] = true
        out[#out + 1] = option.key
      end
    end
    return out
  end

  local function refresh_trigger_text()
    local count = #get_selected_keys()
    if count <= 0 then
      trigger:SetText(L_get("modal_choose"))
    elseif count == 1 then
      local options = get_options()
      for i = 1, #options do
        local option = options[i]
        if option and option.key and selectedMap[option.key] then
          trigger:SetText(option.label or tostring(option.key))
          return
        end
      end
      trigger:SetText(L_get("modal_choose"))
    else
      trigger:SetText(string.format(L_get("buff_multi_select_count"), count))
    end
  end

  local function hide_dropdown()
    dropdown:Hide()
  end

  local function rebuild_dropdown()
    local children = { content:GetChildren() }
    for i = 1, #children do
      children[i]:Hide()
      children[i]:SetParent(nil)
    end

    local previous = nil
    local options = get_options()
    for i = 1, #options do
      local option = options[i]
      local row = CreateFrame("Frame", nil, content)
      row:SetHeight(22)
      row:SetPoint("LEFT", content, "LEFT", 2, 0)
      row:SetPoint("RIGHT", content, "RIGHT", -2, 0)
      if row.SetClipsChildren then
        row:SetClipsChildren(true)
      end
      if previous then
        row:SetPoint("TOP", previous, "BOTTOM", 0, -2)
      else
        row:SetPoint("TOP", content, "TOP", 0, -2)
      end
      previous = row
      local check = StdUi:Checkbox(row, option.label or tostring(option.key or ""), 180, 20)
      check:ClearAllPoints()
      check:SetPoint("LEFT", row, "LEFT", 6, 0)
      check:SetPoint("RIGHT", row, "RIGHT", -6, 0)
      apply_checkbox_theme(check)
      W.MenuRow(row, check)
      constrain_checkbox_label(check, row, 6)
      check:SetChecked(selectedMap[option.key] and true or false)
      check.OnValueChanged = function(_, checked)
        if checked then
          selectedMap[option.key] = true
        else
          selectedMap[option.key] = nil
        end
        refresh_trigger_text()
      end
    end

    content:SetHeight(math.max(28, (#options * 24) + 4))
  end

  trigger:SetScript("OnClick", function()
    if dropdown:IsShown() then
      hide_dropdown()
      return
    end

    -- Dimensionner le contenu avant de créer les lignes, comme pour le menu à choix unique.
    local options = get_options()
    local popupW, popupH = compute_dropdown_popup_size(options, trigger:GetWidth(), 24, {
      minPopupWidth = 230,
      maxPopupWidth = 520,
      minPopupHeight = 80,
      maxPopupHeight = 520,
      rowExtraWidth = 50,
    })
    dropdown:ClearAllPoints()
    dropdown:SetPoint("TOPLEFT", trigger, "BOTTOMLEFT", 0, -2)
    dropdown:SetSize(popupW, popupH)
    if scroll and scroll.UpdateSize then
      scroll:UpdateSize(popupW - 12, popupH - 12)
    elseif scroll and scroll.SetSize then
      scroll:SetSize(popupW - 12, popupH - 12)
    end
    StdUi:GlueAcross(scroll, dropdown, 6, -6, -6, 6)

    rebuild_dropdown()
    dropdown:Show()
  end)

  refresh_trigger_text()

  return trigger, hide_dropdown, get_selected_keys
end

local DEFAULT_BUFF_SECTION_NAME = "Buffs"

-- Buffs et catégories du profil
local function is_buff_section(entry)
  return type(entry) == "table" and entry.type == "section"
end

local function sanitize_buff_values(values)
  if type(values) ~= "table" then
    return nil
  end
  local out = {}
  local hasAny = false
  for k, v in pairs(values) do
    if type(k) == "string" and k ~= "" then
      local n = tonumber(v)
      if n then
        out[k] = n
        hasAny = true
      end
    end
  end
  return hasAny and out or nil
end

local function sanitize_buff_payload(entry)
  local stats = sanitize_stats_list(entry and entry.stats)
  local stat = sanitize_line(entry and entry.stat or "")
  if stat == "" and #stats > 0 then
    stat = stats[1]
  end

  return {
    title = sanitize_line(entry and entry.title or ""),
    stat = stat,
    stats = stats,
    value = tonumber(entry and entry.value) or 0,
    values = sanitize_buff_values(entry and entry.values),
    active = entry and entry.active and true or false,
  }
end

local function normalize_buff_payload(entry)
  local clean = sanitize_buff_payload(entry)
  -- Conserver la table déjà référencée par les lignes, les cases à cocher et l’éditeur.
  for key in pairs(entry) do entry[key] = nil end
  for key, value in pairs(clean) do entry[key] = value end
  return entry
end

local function sanitize_buff_section(section)
  if not is_buff_section(section) then
    return nil
  end

  local out = {
    type = "section",
    name = sanitize_line(section.name or ""),
    is_fixed = section.is_fixed and true or false,
    expanded = section.expanded ~= false,
    items = {},
  }

  for i = 1, #(section.items or {}) do
    local item = section.items[i]
    if type(item) == "table" and item.type ~= "section" then
      out.items[#out.items + 1] = sanitize_buff_payload(item)
    end
  end

  return out
end

local function normalize_buff_sections(buffs)
  if type(buffs) ~= "table" then
    return {
      {
        type = "section",
        name = DEFAULT_BUFF_SECTION_NAME,
        is_fixed = true,
        expanded = true,
        items = {},
      }
    }
  end

  local hasSections = false
  for i = 1, #buffs do
    if is_buff_section(buffs[i]) then
      hasSections = true
      break
    end
  end

  if hasSections then
    local defaultSection = nil
    local defaultIndex = nil
    local duplicateIndexes = {}

    for i = 1, #buffs do
      local entry = buffs[i]
      if is_buff_section(entry) then
        entry.type = "section"
        entry.name = sanitize_line(entry.name or "")
        entry.expanded = entry.expanded ~= false
        entry.is_fixed = entry.is_fixed and true or false
        if type(entry.items) ~= "table" then
          entry.items = {}
        end

        local items = entry.items
        local nextIndex = 1
        for j = 1, #entry.items do
          local item = entry.items[j]
          if type(item) == "table" and item.type ~= "section" then
            items[nextIndex] = normalize_buff_payload(item)
            nextIndex = nextIndex + 1
          end
        end
        for j = #items, nextIndex, -1 do items[j] = nil end

        local nameNorm = normalize_name(entry.name)
        if entry.is_fixed or nameNorm == normalize_name(DEFAULT_BUFF_SECTION_NAME) then
          if not defaultSection then
            defaultSection = entry
            defaultIndex = i
          else
            for j = 1, #entry.items do
              defaultSection.items[#defaultSection.items + 1] = entry.items[j]
            end
            duplicateIndexes[#duplicateIndexes + 1] = i
          end
        end
      end
    end

    for i = #duplicateIndexes, 1, -1 do
      table.remove(buffs, duplicateIndexes[i])
    end

    if not defaultSection then
      defaultSection = {
        type = "section",
        name = DEFAULT_BUFF_SECTION_NAME,
        is_fixed = true,
        expanded = true,
        items = {},
      }
      table.insert(buffs, 1, defaultSection)
    else
      if sanitize_line(defaultSection.name) == "" then
        defaultSection.name = DEFAULT_BUFF_SECTION_NAME
      end
      defaultSection.is_fixed = true
      if defaultIndex and defaultIndex ~= 1 then
        table.remove(buffs, defaultIndex)
        table.insert(buffs, 1, defaultSection)
      end
    end

    local i = #buffs
    while i >= 1 do
      local entry = buffs[i]
      if not is_buff_section(entry) and type(entry) == "table" then
        defaultSection.items[#defaultSection.items + 1] = sanitize_buff_payload(entry)
        table.remove(buffs, i)
      end
      i = i - 1
    end

    return buffs
  end

  local normalized = {}
  local defaultSection = nil

  local function ensure_default_section()
    if not defaultSection then
      defaultSection = {
        type = "section",
        name = DEFAULT_BUFF_SECTION_NAME,
        is_fixed = true,
        expanded = true,
        items = {},
      }
      table.insert(normalized, 1, defaultSection)
    end
    return defaultSection
  end

  for i = 1, #buffs do
    local entry = buffs[i]
    if is_buff_section(entry) then
      local section = sanitize_buff_section(entry)
      if section then
        local nameNorm = normalize_name(section.name)
        if section.is_fixed or nameNorm == normalize_name(DEFAULT_BUFF_SECTION_NAME) then
          local fixed = ensure_default_section()
          fixed.name = DEFAULT_BUFF_SECTION_NAME
          fixed.expanded = section.expanded
          for j = 1, #section.items do
            fixed.items[#fixed.items + 1] = section.items[j]
          end
        else
          normalized[#normalized + 1] = section
        end
      end
    elseif type(entry) == "table" then
      local fixed = ensure_default_section()
      fixed.items[#fixed.items + 1] = sanitize_buff_payload(entry)
    end
  end

  local fixed = ensure_default_section()
  fixed.name = DEFAULT_BUFF_SECTION_NAME
  fixed.is_fixed = true

  if normalized[1] ~= fixed then
    for i = 1, #normalized do
      if normalized[i] == fixed then
        table.remove(normalized, i)
        break
      end
    end
    table.insert(normalized, 1, fixed)
  end

  return normalized
end

local function for_each_buff_item(buffs, fn)
  if type(buffs) ~= "table" or type(fn) ~= "function" then
    return
  end
  for i = 1, #buffs do
    local section = buffs[i]
    if is_buff_section(section) then
      for j = 1, #(section.items or {}) do
        local item = section.items[j]
        if type(item) == "table" and item.type ~= "section" then
          fn(item, section, j, i)
        end
      end
    elseif type(section) == "table" then
      fn(section, nil, i, nil)
    end
  end
end

local function ensure_profile_buffs(index)
  local STATE = get_state()
  if not STATE then
    return {}
  end

  if type(STATE.profile_buffs) ~= "table" then
    STATE.profile_buffs = {}
  end

  if type(STATE.profile_buffs[index]) ~= "table" then
    STATE.profile_buffs[index] = {}
  end

  STATE.profile_buffs[index] = normalize_buff_sections(STATE.profile_buffs[index])
  STATE.buffs = STATE.profile_buffs[index]
  return STATE.profile_buffs[index]
end

local function reset_current_profile_buffs()
  local STATE = get_state()
  if not STATE then
    return
  end

  if type(STATE.profile_buffs) ~= "table" then
    STATE.profile_buffs = {}
  end

  local index = STATE.profile_index
  if index == nil then
    index = 1
    STATE.profile_index = index
  end

  STATE.profile_buffs[index] = {}
  ensure_profile_buffs(index)
  _G.EASY_SANALUNE_SAVED_STATE = STATE

  if UI.Buffs.RefreshList then
    UI.Buffs.RefreshList()
  end
  if UI.REFRESH then
    UI.REFRESH()
  end
end

local function has_current_profile_buffs_to_reset()
  local STATE = get_state()
  if not STATE then
    return false
  end

  local index = STATE.profile_index
  local buffs = nil
  if type(STATE.profile_buffs) == "table" then
    buffs = STATE.profile_buffs[index]
  end
  if type(buffs) ~= "table" then
    buffs = STATE.buffs
  end
  if type(buffs) ~= "table" then
    return false
  end

  return Core.has_buff_entries(buffs)
end

local function ensure_reset_popup_dialog()
  if type(StaticPopupDialogs) ~= "table" then
    return false
  end

  if StaticPopupDialogs[RESET_BUFFS_POPUP_KEY] then
    return true
  end

  StaticPopupDialogs[RESET_BUFFS_POPUP_KEY] = {
    text = L_get("buff_reset_confirm_text"),
    button1 = ACCEPT,
    button2 = CANCEL,
    OnAccept = function()
      reset_current_profile_buffs()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = false,
    preferredIndex = 3,
  }

  return true
end

local function prompt_reset_all_buffs()
  if not has_current_profile_buffs_to_reset() then
    L_print("buff_reset_nothing")
    return
  end

  if not ensure_reset_popup_dialog() then
    return
  end
  UI.Widgets.ShowConfirmation(RESET_BUFFS_POPUP_KEY)
end

local function update_buffs_reset_button_visibility()
  if not UI.BUFFS_RESET_BUTTON then
    return
  end

  if has_current_profile_buffs_to_reset() then
    UI.BUFFS_RESET_BUTTON:Show()
  else
    UI.BUFFS_RESET_BUTTON:Hide()
  end
end

function UI.Buffs.SwitchProfile(index)
  local STATE = get_state()
  if not STATE then
    return
  end
  ensure_profile_buffs(index)
  _G.EASY_SANALUNE_SAVED_STATE = STATE
end

-- Bonus aux jets et aux seuils critiques
function UI.Buffs.GetSpellStatOptions(includeRegeneration)
  local options = {}
  for _, option in ipairs(STAT_OPTIONS) do options[#options + 1] = option end
  options[#options + 1] = { key = "dodge_back_percent", label = L_get("spell_stat_dodge_back") }
  options[#options + 1] = { key = "movement_speed", label = L_get("spell_stat_movement") }
  for _, key in ipairs(Core.Modifiers.EXTRA_STATS) do options[#options + 1] = { key = key, label = L_get("modifier_stat_" .. key) } end
  if includeRegeneration then options[#options + 1] = { key = "hp_regen", label = L_get("spell_stat_hp_regen") } end
  return options
end

local function for_each_modifier(state, callback)
  for_each_buff_item(state.buffs, callback)
  Core.Modifiers.each_manual(Core.Spells.get_list(state), callback)
  Core.CombatEffects.each(Core.Spells.get_list(state), callback)
  Core.Spells.each_passive(state, function(effect)
    if effect.stat ~= "movement_speed" and effect.stat ~= "dodge_back_percent" and effect.stat ~= "hp_regen" then callback(effect) end
  end)
end

local function collect_bonus_details(randName, randRole)
  local STATE = get_state()
  if not STATE or type(STATE.buffs) ~= "table" then
    return 0, nil, 0, {}
  end

  local option = get_stat_option_by_rand_name(randName)
  local normalizedRandName = normalize_name(randName)
  local normalizedRole = normalize_name(randRole)

  if normalizedRole == "" and normalizedRandName ~= "" and type(STATE.CHARS) == "table" then
    for i = 1, #STATE.CHARS do
      local entry = STATE.CHARS[i]
      if type(entry) == "table" and normalize_name(entry.name) == normalizedRandName then
        normalizedRole = normalize_name(entry.rand_role)
        break
      end
    end
  end

  local isSupportTarget = normalizedRole == "support"
  local isOffensiveTarget = normalizedRole == "offensive" or isSupportTarget
  local isDefensiveTarget = normalizedRole == "defensive"

  if option then
    if option.key == "soutien" then
      isSupportTarget = true
      isOffensiveTarget = true
    elseif option.key == "attaque_physique" or option.key == "attaque_magique" then
      isOffensiveTarget = true
    elseif option.key == "defense_physique" or option.key == "defense_magique" or option.key == "esquive" then
      isDefensiveTarget = true
    end
  end

  if not option and normalizedRandName == "" and not isOffensiveTarget and not isDefensiveTarget then
    return 0, nil, 0, {}
  end

  local total = 0
  local supportRangeBonus = 0
  local sourceTitles = {}
  local directStatKey = option and option.key or nil

  for_each_modifier(STATE, function(entry)
    if not (entry and entry.active) then
      return
    end

    local buffStatKeys = get_entry_stat_keys(entry)
    if #buffStatKeys == 0 then
      return
    end

    local hasPerStatValues = type(entry.values) == "table"
    local fallbackValue = tonumber(entry.value) or 0
    local applies = false
    local appliedValue = fallbackValue

    for i = 1, #buffStatKeys do
      local buffKey = tostring(buffStatKeys[i] or "")
      local normalizedBuffKey = normalize_name(buffKey)

      if buffKey == "all_stats" then
        applies = true
        if hasPerStatValues and directStatKey and entry.values[directStatKey] ~= nil then
          appliedValue = tonumber(entry.values[directStatKey]) or 0
        end
        if isSupportTarget then
          appliedValue = appliedValue * 2
          supportRangeBonus = supportRangeBonus + appliedValue
        end
        break
      end

      if buffKey == "all_offensive_stats" and isOffensiveTarget then
        applies = true
        if hasPerStatValues and directStatKey and entry.values[directStatKey] ~= nil then
          appliedValue = tonumber(entry.values[directStatKey]) or 0
        end
        if isSupportTarget then
          appliedValue = appliedValue * 2
          supportRangeBonus = supportRangeBonus + appliedValue
        end
        break
      end

      if buffKey == "all_defensive_stats" and isDefensiveTarget then
        applies = true
        if hasPerStatValues and directStatKey and entry.values[directStatKey] ~= nil then
          appliedValue = tonumber(entry.values[directStatKey]) or 0
        end
        break
      end

      if directStatKey and buffKey == directStatKey then
        applies = true
        if hasPerStatValues and entry.values[buffKey] ~= nil then
          appliedValue = tonumber(entry.values[buffKey]) or 0
        end
        if isSupportTarget then
          supportRangeBonus = supportRangeBonus + appliedValue
        end
        break
      end

      if normalizedRandName ~= "" and normalizedBuffKey ~= "" and normalizedBuffKey == normalizedRandName then
        applies = true
        if hasPerStatValues and entry.values[buffKey] ~= nil then
          appliedValue = tonumber(entry.values[buffKey]) or 0
        end
        if isSupportTarget then
          supportRangeBonus = supportRangeBonus + appliedValue
        end
        break
      end
    end

    if applies then
      total = total + appliedValue
      local title = sanitize_line(entry.title or "")
      if title ~= "" then
        sourceTitles[#sourceTitles + 1] = title
      end
    end
  end)

  return total, option, supportRangeBonus, sourceTitles
end

local function collect_crit_bonus_details(kind)
  local STATE = get_state()
  if not STATE or type(STATE.buffs) ~= "table" then
    return 0, {}
  end

  local targetKey = tostring(kind or "")
  if targetKey ~= "crit_off_success" and targetKey ~= "crit_def_success" then
    return 0, {}
  end

  local total = 0
  local sourceTitles = {}

  for_each_modifier(STATE, function(entry)
    if not (entry and entry.active) then
      return
    end

    local buffStatKeys = get_entry_stat_keys(entry)
    if #buffStatKeys == 0 then
      return
    end

    local hasPerStatValues = type(entry.values) == "table"
    local fallbackValue = tonumber(entry.value) or 0
    local applies = false
    local appliedValue = fallbackValue

    for i = 1, #buffStatKeys do
      local buffKey = buffStatKeys[i]
      if buffKey == "all_crit_success" or buffKey == targetKey then
        applies = true
        if hasPerStatValues and entry.values[targetKey] ~= nil then
          appliedValue = tonumber(entry.values[targetKey]) or 0
        elseif hasPerStatValues and entry.values.all_crit_success ~= nil then
          appliedValue = tonumber(entry.values.all_crit_success) or 0
        end
        break
      end
    end

    if applies then
      total = total + appliedValue
      local title = sanitize_line(entry.title or "")
      if title ~= "" then
        sourceTitles[#sourceTitles + 1] = title
      end
    end
  end)

  return total, sourceTitles
end

function UI.Buffs.GetTotalBonusForRand(randName, randRole)
  return collect_bonus_details(randName, randRole)
end

function UI.Buffs.GetCritThresholdBonus(kind)
  return collect_crit_bonus_details(kind)
end

function UI.Buffs.GetBonusSourceText(randName, randRole)
  local totalBonus, _, _, sourceTitles = collect_bonus_details(randName, randRole)
  if (tonumber(totalBonus) or 0) == 0 or #sourceTitles == 0 then
    return nil
  end
  return table.concat(sourceTitles, ", ")
end

function UI.Buffs.ApplyBonusToRange(randName, minVal, maxVal, randRole)
  local totalBonus, option, supportRangeBonus = UI.Buffs.GetTotalBonusForRand(randName, randRole)
  local outMin = tonumber(minVal)
  local outMax = tonumber(maxVal)

  if not outMin or not outMax then
    return minVal, maxVal, totalBonus, option, supportRangeBonus
  end

  local isSupportTarget = (option and option.key == "soutien") or normalize_name(randRole) == "support"
  if isSupportTarget and (tonumber(totalBonus) or 0) ~= 0 then
    outMax = outMax + totalBonus
    if outMax < outMin then
      outMax = outMin
    end
  end

  return outMin, outMax, totalBonus, option, supportRangeBonus
end

function UI.Buffs.GetDisplayName(randData)
  if not randData then
    return ""
  end

  local name = tostring(randData.name or "")
  local totalBonus = 0
  if UI.Buffs.GetTotalBonusForRand then
    totalBonus = select(1, UI.Buffs.GetTotalBonusForRand(randData.name, randData.rand_role)) or 0
  end

  if totalBonus == 0 then
    return name
  end

  return string.format("%s (%+d)", name, totalBonus)
end

function UI.Buffs.GetDisplayInfo(randData)
  if not randData then
    return ""
  end

  if Core.has_heavy_armor_penalty(get_state()) and Core.is_dodge_rand(randData.name) then return "1-50" end
  local baseMin, baseMax = parse_command(randData.command)
  if not baseMin or not baseMax then
    return tostring(randData.info or "")
  end

  local minVal, maxVal, totalBonus, option, supportRangeBonus = UI.Buffs.ApplyBonusToRange(randData.name, baseMin, baseMax, randData.rand_role)
  if (tonumber(totalBonus) or 0) == 0 then
    return tostring(randData.info or "")
  end

  if (option and option.key == "soutien") or normalize_name(randData.rand_role) == "support" then
    return format_range(minVal, maxVal)
  end

  return tostring(randData.info or "")
end

local function get_default_section(buffs)
  if type(buffs) ~= "table" then
    return nil
  end
  for i = 1, #buffs do
    if is_buff_section(buffs[i]) and buffs[i].is_fixed then
      return buffs[i]
    end
  end
  local section = {
    type = "section",
    name = DEFAULT_BUFF_SECTION_NAME,
    is_fixed = true,
    expanded = true,
    items = {},
  }
  table.insert(buffs, 1, section)
  return section
end

-- Édition des buffs et de leurs catégories
local function make_buff_modal(entry, parentSection, itemIndex)
  local StdUi = get_stdui()
  local STATE = get_state()
  if not StdUi or not STATE then
    return
  end

  if UI.Buffs.modal and UI.Buffs.modal:IsShown() then
    UI.Buffs.modal:Hide()
  end

  local buffs = ensure_profile_buffs(STATE.profile_index)
  local targetSection = parentSection
  if not is_buff_section(targetSection) then
    targetSection = get_default_section(buffs)
  end

  local isEdit = entry ~= nil and is_buff_section(targetSection)
  local frame = StdUi:Panel(UIParent, 380, 286)
  frame:SetFrameStrata("DIALOG")
  frame:SetFrameLevel(420)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  apply_panel_theme(frame, false)
  make_modal_draggable(frame, "buff_modal")
  apply_modal_position(frame, "buff_modal")

  local title = StdUi:FontString(frame, isEdit and L_get("buff_modal_title_edit") or L_get("buff_modal_title_new"))
  title:SetPoint("TOP", frame, "TOP", 0, -10)
  style_font_string(title, true)

  local lblName = StdUi:FontString(frame, L_get("buff_label_title"))
  lblName:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -34)
  style_font_string(lblName)

  local ebTitle = StdUi:SimpleEditBox(frame, 220, 20, isEdit and (entry.title or "") or "")
  ebTitle:SetPoint("LEFT", lblName, "RIGHT", 10, 0)
  apply_editbox_theme(ebTitle)

  local lblValue = StdUi:FontString(frame, L_get("buff_label_value"))
  lblValue:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -60)
  style_font_string(lblValue)

  local ebValue = StdUi:SimpleEditBox(frame, 80, 20, tostring(isEdit and (entry.value or 0) or 0))
  ebValue:SetPoint("LEFT", lblValue, "RIGHT", 10, 0)
  apply_editbox_theme(ebValue)

  local initialTargetKey = resolve_target_key(isEdit and entry and entry.stat or "") or ""
  local lblStat = StdUi:FontString(frame, L_get("buff_label_stat"))
  lblStat:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -86)
  style_font_string(lblStat)

  local statDropdown, hideStatDropdown, getSelectedStatOption = create_stat_dropdown(frame, initialTargetKey, nil, build_single_target_options)
  if statDropdown then
    statDropdown:SetPoint("LEFT", lblStat, "RIGHT", 10, 0)
  end

  local initialStats = get_entry_stat_keys(entry)
  local selectedMultiStats = {}
  for i = 1, #initialStats do
    local key = initialStats[i]
    if not AGGREGATE_STAT_KEYS[key] then
      selectedMultiStats[key] = true
    end
  end

  local initialMultiEnabled = false
  if #initialStats > 1 then
    initialMultiEnabled = true
  elseif #initialStats == 1 and not AGGREGATE_STAT_KEYS[initialStats[1]] and entry and type(entry.stats) == "table" and #entry.stats > 0 then
    initialMultiEnabled = true
  end

  local cbMulti = StdUi:Checkbox(frame, L_get("buff_multi_stats_toggle"))
  cbMulti:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -112)
  apply_checkbox_theme(cbMulti)
  cbMulti:SetChecked(initialMultiEnabled)

  local lblStats = StdUi:FontString(frame, L_get("buff_label_stats"))
  lblStats:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -136)
  style_font_string(lblStats)

  local multiDropdown, hideMultiDropdown, getSelectedMultiStats = create_multi_target_dropdown(frame, build_multi_target_options, selectedMultiStats)
  if multiDropdown then
    multiDropdown:SetPoint("LEFT", lblStats, "RIGHT", 10, 0)
  end

  local function set_multi_mode_enabled(enabled)
    if statDropdown then
      statDropdown:SetShown(not enabled)
    end
    if lblStat then
      lblStat:SetShown(not enabled)
    end
    lblStats:SetShown(enabled)
    if multiDropdown then
      multiDropdown:SetShown(enabled)
    end
    lblValue:SetShown(true)
    ebValue:SetShown(true)
    frame:SetHeight(286)
  end

  cbMulti.OnValueChanged = function(_, checked)
    set_multi_mode_enabled(checked and true or false)
  end
  set_multi_mode_enabled(initialMultiEnabled)

  local btnSave = StdUi:Button(frame, 100, 22, L_get("common_save"))
  btnSave:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, 10)
  apply_button_theme(btnSave, true)

  local btnCancel = StdUi:Button(frame, 90, 22, L_get("common_cancel"))
  btnCancel:SetPoint("LEFT", btnSave, "RIGHT", 8, 0)
  apply_button_theme(btnCancel)

  local btnDelete = nil
  if isEdit then
    local deleteButton = StdUi:Button(frame, 90, 22, L_get("common_delete"))
    if deleteButton then
      deleteButton:SetPoint("LEFT", btnCancel, "RIGHT", 8, 0)
      apply_button_theme(deleteButton)
      if deleteButton.SetBackdropColor then
        UI.Theme:Color(deleteButton, "SetBackdropColor", "BG_DANGER")
      end
    end
    btnDelete = deleteButton
  end

  btnSave:SetScript("OnClick", function()
    local titleText = sanitize_line(ebTitle:GetText())
    local numericValue = tonumber(ebValue:GetText() or "0") or 0
    hideStatDropdown()
    hideMultiDropdown()
    local option = getSelectedStatOption() or STAT_OPTIONS[1]

    local stats = {}
    local perStatValues = {}
    local hasPerStatValues = false
    if cbMulti:GetChecked() then
      local selectedKeys = getSelectedMultiStats()
      for i = 1, #selectedKeys do
        local candidateKey = selectedKeys[i]
        stats[#stats + 1] = candidateKey
        perStatValues[candidateKey] = numericValue
        hasPerStatValues = true
      end
    end
    if #stats == 0 then
      stats[1] = option and option.key or STAT_OPTIONS[1].key
    end

    local primaryStat = stats[1] or (option and option.key) or STAT_OPTIONS[1].key

    if titleText == "" then
      if #stats > 1 then
        titleText = L_get("buff_multi_stats_default_title")
      else
        titleText = get_option_label_by_key(primaryStat)
      end
    end

    local payload = {
      title = titleText,
      stat = primaryStat,
      stats = stats,
      value = numericValue,
      values = hasPerStatValues and perStatValues or nil,
      active = isEdit and (entry.active and true or false) or true,
    }

    local buffSections = ensure_profile_buffs(STATE.profile_index)
    local section = targetSection
    if not is_buff_section(section) then
      section = get_default_section(buffSections)
    end
    if type(section.items) ~= "table" then
      section.items = {}
    end

    if isEdit and itemIndex and section.items[itemIndex] then
      section.items[itemIndex] = payload
    else
      section.items[#section.items + 1] = payload
    end

    _G.EASY_SANALUNE_SAVED_STATE = STATE
    frame:Hide()
    UI.Buffs.RefreshList()
    if UI.REFRESH then
      UI.REFRESH()
    end
  end)

  btnCancel:SetScript("OnClick", function()
    hideStatDropdown()
    hideMultiDropdown()
    frame:Hide()
  end)

  if btnDelete then
    btnDelete:SetScript("OnClick", function()
      hideStatDropdown()
      hideMultiDropdown()
      local buffSections = ensure_profile_buffs(STATE.profile_index)
      local section = targetSection
      if not is_buff_section(section) then
        section = get_default_section(buffSections)
      end
      if itemIndex and section and section.items and section.items[itemIndex] then
        table.remove(section.items, itemIndex)
      end
      _G.EASY_SANALUNE_SAVED_STATE = STATE
      frame:Hide()
      UI.Buffs.RefreshList()
      if UI.REFRESH then
        UI.REFRESH()
      end
    end)
  end

  UI.Buffs.modal = frame
end

local function make_section_modal(section, sectionIndex)
  local StdUi = get_stdui()
  local STATE = get_state()
  if not StdUi or not STATE then
    return
  end

  if UI.Buffs.sectionModal and UI.Buffs.sectionModal:IsShown() then
    UI.Buffs.sectionModal:Hide()
  end

  local isEdit = is_buff_section(section)
  local frame = StdUi:Panel(UIParent, 320, 110)
  frame:SetFrameStrata("DIALOG")
  frame:SetFrameLevel(425)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  apply_panel_theme(frame, false)
  make_modal_draggable(frame, "buff_section_modal")
  apply_modal_position(frame, "buff_section_modal")

  local title = StdUi:FontString(frame, isEdit and L_get("buff_section_modal_title_edit") or L_get("buff_section_modal_title_new"))
  title:SetPoint("TOP", frame, "TOP", 0, -10)
  style_font_string(title, true)

  local lblName = StdUi:FontString(frame, L_get("modal_label_name"))
  lblName:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -40)
  style_font_string(lblName)

  local ebName = StdUi:SimpleEditBox(frame, 220, 20, isEdit and (section.name or "") or "")
  ebName:SetPoint("LEFT", lblName, "RIGHT", 8, 0)
  apply_editbox_theme(ebName)

  local btnSave = StdUi:Button(frame, 110, 22, isEdit and L_get("common_save") or L_get("modal_create"))
  btnSave:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 10)
  apply_button_theme(btnSave, true)

  local btnCancel = StdUi:Button(frame, 90, 22, L_get("common_cancel"))
  btnCancel:SetPoint("LEFT", btnSave, "RIGHT", 8, 0)
  apply_button_theme(btnCancel)

  btnSave:SetScript("OnClick", function()
    local name = sanitize_line(ebName:GetText())
    if name == "" then
      name = L_get("buff_section_default_name")
    end

    local buffSections = ensure_profile_buffs(STATE.profile_index)
    if isEdit and sectionIndex and buffSections[sectionIndex] then
      buffSections[sectionIndex].name = name
    else
      buffSections[#buffSections + 1] = {
        type = "section",
        name = name,
        expanded = true,
        items = {},
      }
    end

    _G.EASY_SANALUNE_SAVED_STATE = STATE
    frame:Hide()
    UI.Buffs.RefreshList()
    if UI.REFRESH then
      UI.REFRESH()
    end
  end)

  btnCancel:SetScript("OnClick", function()
    frame:Hide()
  end)

  UI.Buffs.sectionModal = frame
end

-- Liste des effets actifs et des buffs du profil
local cancel_buff_drag

function UI.Buffs.RefreshList()
  local STATE = get_state()
  local StdUi = get_stdui()
  if not STATE or not StdUi then
    return
  end

  if not UI.BUFFS_FRAME or not UI.BUFFS_CONTENT then
    return
  end

  if cancel_buff_drag then cancel_buff_drag() end
  update_buffs_reset_button_visibility()

  local profileIndex = STATE.profile_index
  local buffs = ensure_profile_buffs(profileIndex)

  local children = { UI.BUFFS_CONTENT:GetChildren() }
  for i = 1, #children do
    children[i]:Hide()
    children[i]:SetParent(nil)
  end

  local sectionRows = {}
  local rows = {}
  local contentHeight = 4
  local drag

  local function index_of(list, entry)
    if type(list) ~= "table" then
      return nil
    end
    for i = 1, #list do
      if list[i] == entry then
        return i
      end
    end
  end

  local function remove_entry(list, entry)
    local index = index_of(list, entry)
    if not index then return false end
    table.remove(list, index)
    return true
  end

  local function set_section_highlight(sectionWidget, enabled)
    if not sectionWidget then
      return
    end
    sectionWidget:SetAlpha(enabled and 0.75 or 1.0)
  end

  local function find_hover_section_widget()
    for _, sectionWidget in ipairs(sectionRows) do
      if sectionWidget:IsMouseOver() then
        return sectionWidget
      end
    end
  end

  local function move_section(section, target, after)
    if section.is_fixed or (target.is_fixed and not after) then return false end
    local sourceIndex, targetIndex = index_of(buffs, section), index_of(buffs, target)
    if not sourceIndex or not targetIndex then return false end
    if after then targetIndex = targetIndex + 1 end
    if sourceIndex < targetIndex then targetIndex = targetIndex - 1 end
    if sourceIndex == targetIndex then return false end
    table.remove(buffs, sourceIndex)
    table.insert(buffs, targetIndex, section)
    return true
  end

  local function move_buff(buffElem, targetSection, targetBuff, after)
    local buffData = buffElem.infos
    local sourceSection = buffElem.parentSection
    if not index_of(buffs, sourceSection) or not index_of(buffs, targetSection) then return false end

    local sourceItems, targetItems = sourceSection.items, targetSection.items
    local sourceIndex = index_of(sourceItems, buffData)
    local targetIndex = #targetItems + 1
    if targetBuff then
      targetIndex = index_of(targetItems, targetBuff)
      if not targetIndex then return false end
      if after then targetIndex = targetIndex + 1 end
    end
    if not sourceIndex then return false end
    if sourceItems == targetItems and sourceIndex < targetIndex then targetIndex = targetIndex - 1 end
    if sourceItems == targetItems and sourceIndex == targetIndex then return false end

    table.remove(sourceItems, sourceIndex)
    table.insert(targetItems, targetIndex, buffData)
    targetSection.expanded = true
    return true
  end

  local function same_profile()
    return get_state() == STATE and STATE.profile_index == profileIndex
      and STATE.profile_buffs and STATE.profile_buffs[profileIndex] == buffs
  end

  local frame, scroll = UI.BUFFS_FRAME, UI.BUFFS_SCROLL
  local viewport, preview, dropLine = scroll.scrollFrame, frame.buffDragPreview, frame.buffDropLine

  local function clear_drop_target()
    if drag.header then set_section_highlight(drag.header, false) end
    drag.header, drag.section, drag.target = nil, nil, nil
    dropLine:Hide()
  end

  local function show_drop_line(markerY, top, bottom)
    if markerY < bottom - 4 or markerY > top + 4 then return false end
    markerY = math.max(bottom, math.min(top - 3, markerY))
    dropLine:ClearAllPoints()
    dropLine:SetPoint("BOTTOMLEFT", viewport, "BOTTOMLEFT", 4, markerY - bottom)
    dropLine:SetWidth(math.max(1, viewport:GetWidth() - 8))
    dropLine:Show()
    return true
  end

  local function update_buff_drag(elapsed)
    if not same_profile() or not drag.row:IsVisible() then
      cancel_buff_drag()
      return
    end

    clear_drop_target()
    local cursorX, cursorY = GetCursorPosition()
    local previewScale = UIParent:GetEffectiveScale()
    preview:ClearAllPoints()
    preview:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cursorX / previewScale + 14, cursorY / previewScale + 14)

    local scale = viewport:GetEffectiveScale()
    local x, y = cursorX / scale, cursorY / scale
    local top, bottom, left, right = viewport:GetTop(), viewport:GetBottom(), viewport:GetLeft(), viewport:GetRight()
    if not top or not bottom or not left or not right or x < left or x > right or y < bottom or y > top then return end

    local direction = y > top - 28 and -1 or y < bottom + 28 and 1 or 0
    if direction ~= 0 and elapsed > 0 then
      local bar = scroll.scrollBar
      local low, high = bar:GetMinMaxValues()
      bar:SetValue(math.max(low, math.min(high, bar:GetValue() + direction * elapsed * 320)))
    end

    if drag.row.type == "section" then
      for _, header in ipairs(sectionRows) do
        local sectionTop, sectionBottom = header:GetTop(), header.lastRow:GetBottom()
        if sectionTop and sectionBottom and y <= sectionTop + 2 and y >= sectionBottom - 2 then
          -- Déplacer toute la catégorie, y compris ses buffs visibles.
          local after = header.infos.is_fixed or y < (sectionTop + sectionBottom) / 2
          local markerY = after and sectionBottom - 3 or sectionTop + 1
          if show_drop_line(markerY, top, bottom) then
            drag.target, drag.after = header.infos, after
          end
          return
        end
      end
      return
    end

    local header = find_hover_section_widget()
    if header then
      drag.header, drag.section = header, header.infos
      set_section_highlight(header, true)
      return
    end

    for _, row in ipairs(rows) do
      if row.parentSection then
        local rowTop, rowBottom = row:GetTop(), row:GetBottom()
        if rowTop and rowBottom and rowTop >= bottom and rowBottom <= top
            and y <= rowTop + 2 and y >= rowBottom - 2 then
          local after = y < (rowTop + rowBottom) / 2
          local markerY = after and rowBottom - 3 or rowTop + 1
          if show_drop_line(markerY, top, bottom) then
            drag.section, drag.target, drag.after = row.parentSection, row.infos, after
          end
          return
        end
      end
    end
  end

  cancel_buff_drag = function()
    if not drag then return end
    clear_drop_target()
    preview:SetScript("OnUpdate", nil)
    preview:Hide()
    drag.row:SetAlpha(1)
    drag = nil
  end

  local function stop_buff_drag()
    if not drag then return end
    update_buff_drag(0)
    if not drag then return end
    local row, section, target, after = drag.row, drag.section, drag.target, drag.after
    cancel_buff_drag()
    local moved
    if row.type == "section" then
      moved = target and move_section(row.infos, target, after)
    else
      moved = section and move_buff(row, section, target, after)
    end
    if moved then
      _G.EASY_SANALUNE_SAVED_STATE = STATE
      UI.Buffs.RefreshList()
      if UI.REFRESH then UI.REFRESH() end
    end
  end

  local function start_buff_drag(row)
    if not same_profile() then return end
    cancel_buff_drag()
    drag = { row = row }
    if row.type == "section" then row.wasDragged = true end
    row:SetAlpha(0.45)
    if UI.Tooltip then UI.Tooltip:Hide() end
    preview.label:SetText(INTERNALS.escape_chat_message(row.infos.title or row.infos.name))
    preview:SetScript("OnUpdate", function(_, elapsed)
      update_buff_drag(elapsed)
      if drag and not IsMouseButtonDown("LeftButton") then stop_buff_drag() end
    end)
    preview:Show()
    update_buff_drag(0)
  end

  local function glue_row(row)
    StdUi:GlueLeft(row, UI.BUFFS_CONTENT, 4, 0, 0, 0)
    StdUi:GlueRight(row, UI.BUFFS_CONTENT, -4, 0, 0, 0)
    if #rows == 0 then
      StdUi:GlueTop(row, UI.BUFFS_CONTENT, 0, -4)
    else
      StdUi:GlueBelow(row, rows[#rows], 0, -4)
    end
    rows[#rows + 1] = row
    contentHeight = contentHeight + row:GetHeight() + 4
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

  local function save_and_refresh(includeMainRefresh)
    _G.EASY_SANALUNE_SAVED_STATE = STATE
    UI.Buffs.RefreshList()
    if includeMainRefresh and UI.REFRESH then
      UI.REFRESH()
    end
  end

  local function remove_entry_and_refresh(list, entry, includeMainRefresh)
    if remove_entry(list, entry) then
      save_and_refresh(includeMainRefresh and true or false)
    end
  end

  local function create_action_button(parent, width, height, text, point, relativeTo, relativePoint, x, y, isPrimary, onClick)
    local button = StdUi:Button(parent, width, height, text)
    button:SetPoint(point, relativeTo, relativePoint, x, y)
    apply_button_theme(button, isPrimary and true or nil)
    if text == "x" or text == "+" or text == "-" then
      apply_centered_symbol_label(button, text)
    end
    if onClick then
      button:SetScript("OnClick", onClick)
    end
    return button
  end

  local totalItems = 0

  for sectionIndex = 1, #buffs do
    local section = buffs[sectionIndex]
    if not is_buff_section(section) then
      section = {
        type = "section",
        name = L_get("buff_section_default_name"),
        is_fixed = false,
        expanded = true,
        items = { sanitize_buff_payload(section) },
      }
      buffs[sectionIndex] = section
    end

    section.name = sanitize_line(section.name)
    if section.name == "" then
      section.name = L_get("buff_section_default_name")
    end
    if type(section.items) ~= "table" then
      section.items = {}
    end

    local sectionRow = StdUi:Panel(UI.BUFFS_CONTENT, 10, BUFF_CATEGORY_ROW_HEIGHT)
    sectionRow.infos = section
    sectionRow.type = "section"
    W.ListRow(sectionRow, true)
    glue_row(sectionRow)
    sectionRows[#sectionRows + 1] = sectionRow

    if not section.is_fixed then
      sectionRow:RegisterForDrag("LeftButton")
      sectionRow:SetScript("OnDragStart", start_buff_drag)
      sectionRow:SetScript("OnDragStop", stop_buff_drag)
      sectionRow:SetScript("OnMouseDown", function(self) self.wasDragged = nil end)
    end

    local countText = string.format("(%d)", #section.items)
    local title = StdUi:FontString(sectionRow, string.format("%s %s", section.name, countText))
    title:SetPoint("LEFT", sectionRow, "LEFT", 6, 0)
    title:SetPoint("RIGHT", sectionRow, "RIGHT", -8, 0)
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then
      title:SetWordWrap(false)
    end
    style_font_string(title, true)

    local btnAdd = create_action_button(sectionRow, BUFF_CATEGORY_ADD_BUTTON_WIDTH, BUFF_CATEGORY_ICON_BUTTON_SIZE, "+", "RIGHT", sectionRow, "RIGHT", -6, 0, true, function()
      make_buff_modal(nil, section, nil)
    end)

    local sectionActionButtons = { btnAdd }
    local editAnchor = btnAdd
    if not section.is_fixed then
      local btnDeleteSection = create_action_button(sectionRow, BUFF_CATEGORY_ICON_BUTTON_SIZE, BUFF_CATEGORY_ICON_BUTTON_SIZE, "x", "RIGHT", btnAdd, "LEFT", -4, 0, false, function()
        remove_entry_and_refresh(buffs, section, true)
      end)
      sectionActionButtons[#sectionActionButtons + 1] = btnDeleteSection
      editAnchor = btnDeleteSection
    end

    local btnEditSection = create_action_button(sectionRow, BUFF_SECTION_EDIT_BUTTON_WIDTH, BUFF_CATEGORY_ICON_BUTTON_SIZE, L_get("common_edit"), "RIGHT", editAnchor, "LEFT", -4, 0, false, function()
      make_section_modal(section, sectionIndex)
    end)

    sectionActionButtons[#sectionActionButtons + 1] = btnEditSection
    sectionRow:SetScript("OnMouseUp", function(self, button)
      if drag or self.wasDragged or is_hovered_any(sectionActionButtons) then
        return
      end

      if button == "LeftButton" then
        section.expanded = not section.expanded
        _G.EASY_SANALUNE_SAVED_STATE = STATE
        UI.Buffs.RefreshList()
      elseif button == "RightButton" then
        make_section_modal(section, sectionIndex)
      end
    end)

    local function set_section_actions_visible(visible)
      title:ClearAllPoints()
      title:SetPoint("LEFT", sectionRow, "LEFT", 6, 0)
      if visible then
        title:SetPoint("RIGHT", btnEditSection, "LEFT", -6, 0)
      else
        title:SetPoint("RIGHT", sectionRow, "RIGHT", -8, 0)
      end
    end

    W.HoverActions(sectionRow, sectionActionButtons, set_section_actions_visible)

    if section.expanded then
      for itemIndex = 1, #section.items do
        local entry = section.items[itemIndex]
        totalItems = totalItems + 1

        local row = StdUi:Panel(UI.BUFFS_CONTENT, 10, BUFF_ROW_HEIGHT)
        row.infos = entry
        row.parentSection = section
        W.ListRow(row)
        glue_row(row)

        row:RegisterForDrag("LeftButton")
        row:SetScript("OnDragStart", start_buff_drag)
        row:SetScript("OnDragStop", stop_buff_drag)

        local check = StdUi:Checkbox(row, "")
        check:SetPoint("LEFT", row, "LEFT", 8, 0)
        apply_checkbox_theme(check)
        check:SetChecked(entry.active and true or false)
        check.OnValueChanged = function(_, checked)
          entry.active = checked and true or false
          _G.EASY_SANALUNE_SAVED_STATE = STATE
          if UI.REFRESH then UI.REFRESH() end
        end

        local statLabel = format_entry_stats_label(entry)
        local valueText = get_entry_value_text(entry)

        local titleFs = StdUi:FontString(row, entry.title)
        titleFs:SetPoint("TOPLEFT", row, "TOPLEFT", 30, -6)
        titleFs:SetJustifyH("LEFT")
        if titleFs.SetWordWrap then titleFs:SetWordWrap(false) end
        style_font_string(titleFs, entry.active)

        local metaFs = StdUi:FontString(row, statLabel)
        metaFs:SetPoint("TOPLEFT", titleFs, "BOTTOMLEFT", 0, -2)
        metaFs:SetJustifyH("LEFT")
        if metaFs.SetWordWrap then metaFs:SetWordWrap(false) end
        style_font_string(metaFs)
        apply_font_size(metaFs, BUFF_STATS_FONT_SIZE)

        local valueFs = StdUi:FontString(row, valueText)
        valueFs:SetWidth(42)
        valueFs:SetJustifyH("RIGHT")
        style_font_string(valueFs, true)
        titleFs:SetPoint("RIGHT", valueFs, "LEFT", -6, 0)
        metaFs:SetPoint("RIGHT", valueFs, "LEFT", -6, 0)

        local btnDelete = create_action_button(row, BUFF_ROW_ICON_BUTTON_SIZE, BUFF_ROW_ICON_BUTTON_SIZE, "x", "RIGHT", row, "RIGHT", -6, 0, false, function()
          remove_entry_and_refresh(section.items, entry, true)
        end)

        local btnEdit = create_action_button(row, BUFF_ROW_EDIT_BUTTON_WIDTH, 18, L_get("common_edit"), "RIGHT", btnDelete, "LEFT", -4, 0, false, function()
          make_buff_modal(entry, section, itemIndex)
        end)

        row:SetScript("OnMouseUp", function(_, button)
          if button == "RightButton" then
            make_buff_modal(entry, section, itemIndex)
          end
        end)

        local actionButtons = { btnEdit, btnDelete }

        local function show_row_tooltip()
          if drag or not UI.Tooltip then
            return
          end
          UI.Tooltip:SetOwner(row, "ANCHOR_RIGHT")
          UI.Tooltip:ClearLines()
          UI.Widgets.TooltipLine(UI.Tooltip, sanitize_line(entry.title) ~= "" and sanitize_line(entry.title) or L_get("buff_modal_title_new"), "TEXT")

          if type(entry.values) ~= "table" then
            UI.Widgets.TooltipLine(UI.Tooltip, L_get("buff_label_value") .. " " .. valueText, "TEXT_DIM")
          end

          local statusText = entry.active and L_get("buff_tooltip_status_active") or L_get("buff_tooltip_status_inactive")
          UI.Widgets.TooltipLine(UI.Tooltip, L_get("buff_tooltip_status") .. " " .. statusText, "TEXT_HINT")
          UI.Widgets.TooltipLine(UI.Tooltip, L_get("buff_drag_hint"), "TEXT_HINT", true)
          UI.Tooltip:Show()
        end

        local function hide_row_tooltip()
          if UI.Tooltip and UI.Tooltip:IsOwned(row) then
            UI.Tooltip:Hide()
          end
        end

        local function set_value_anchor(showActions)
          valueFs:ClearAllPoints()
          if showActions then
            valueFs:SetPoint("RIGHT", btnEdit, "LEFT", -9, 0)
          else
            valueFs:SetPoint("RIGHT", row, "RIGHT", -10, 0)
          end
        end

        local function set_actions_visible(visible)
          set_value_anchor(visible)
          if visible then
            show_row_tooltip()
          else
            hide_row_tooltip()
          end
        end

        W.HoverActions(row, actionButtons, set_actions_visible)
      end
    end
    sectionRow.lastRow = rows[#rows]
  end

  UI.AddActiveSpellRows(UI.BUFFS_CONTENT, Core.Spells.get_list(STATE), UnitName("player") or "?", function(row)
    totalItems = totalItems + 1
    glue_row(row)
  end)
  if totalItems == 0 then
    local empty = StdUi:Panel(UI.BUFFS_CONTENT, 10, 28)
    apply_panel_theme(empty, true)
    glue_row(empty)
    local text = StdUi:FontString(empty, L_get("buff_empty"))
    text:SetPoint("CENTER", empty, "CENTER", 0, 0)
    style_font_string(text)
  end
  UI.BUFFS_CONTENT:SetHeight(contentHeight)
end

function UI.Buffs.SyncToMainFrame()
  if UI.BUFFS_FRAME and UI.BuffsHost then
    UI.BUFFS_FRAME:ClearAllPoints()
    UI.BUFFS_FRAME:SetAllPoints(UI.BuffsHost)
  end
end

function UI.Buffs.EnsureWindow(parent)
  local StdUi = get_stdui()
  local STATE = get_state()
  if not StdUi or not STATE or not UI.MAIN_FRAME then
    return nil
  end

  if UI.BUFFS_FRAME then
    return UI.BUFFS_FRAME
  end

  STATE.buff_dim_w = math.max(tonumber(STATE.buff_dim_w) or 280, BUFF_WINDOW_MIN_W)
  STATE.buff_dim_h = math.max(tonumber(STATE.buff_dim_h) or 320, BUFF_WINDOW_MIN_H)

  parent = parent or UI.BuffsHost
  if not parent then return nil end
  local frame = StdUi:Panel(parent, 400, 400)
  frame:SetAllPoints(parent)
  frame:SetFrameStrata(UI.MAIN_FRAME:GetFrameStrata())
  frame:SetFrameLevel((UI.MAIN_FRAME:GetFrameLevel() or 1) + 2)
  apply_panel_theme(frame, false)
  frame:Hide()
  local title = StdUi:FontString(frame, L_get("buff_window_title"))
  title:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -10)
  style_font_string(title, true)

  local resetButton = StdUi:Button(frame, BUFF_RESET_BUTTON_WIDTH, BUFF_CLOSE_BUTTON_SIZE, L_get("common_reset"))
  resetButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -8)
  apply_button_theme(resetButton)
  resetButton:SetScript("OnClick", function()
    prompt_reset_all_buffs()
  end)

  local scroll = StdUi:ScrollFrame(frame, STATE.buff_dim_w - 14, STATE.buff_dim_h - 72)
  StdUi:GlueAcross(scroll, frame, 6, -30, -6, 36)
  apply_panel_theme(scroll, true)
  if INTERNALS.apply_scrollbar_theme then
    INTERNALS.apply_scrollbar_theme(scroll)
  end
  if scroll.scrollFrame then
    local function buff_scroll_guard()
      if not scroll.scrollFrame or not scroll.scrollBar then return end
      local yRange = scroll.scrollFrame:GetVerticalScrollRange() or 0
      local hasRange = yRange > 0.005
      scroll.scrollFrame:EnableMouseWheel(hasRange)
      if not hasRange then
        scroll.scrollBar:SetValue(0)
        scroll.scrollFrame:SetVerticalScroll(0)
      else
        local cur = scroll.scrollBar:GetValue()
        if cur > yRange then
          scroll.scrollBar:SetValue(yRange)
          scroll.scrollFrame:SetVerticalScroll(yRange)
        end
      end
    end
    scroll.scrollFrame:HookScript("OnScrollRangeChanged", buff_scroll_guard)
    scroll.scrollFrame:HookScript("OnVerticalScroll", function(_, offset)
      local yRange = scroll.scrollFrame:GetVerticalScrollRange() or 0
      if offset > yRange then
        scroll.scrollFrame:SetVerticalScroll(yRange)
        scroll.scrollBar:SetValue(yRange)
      end
    end)
    buff_scroll_guard()
  end

  local content = scroll.scrollChild
  apply_panel_theme(content, true)

  local dropLine = CreateFrame("Frame", nil, scroll)
  dropLine:SetHeight(3)
  dropLine:SetFrameLevel(scroll:GetFrameLevel() + 30)
  dropLine:EnableMouse(false)
  local lineTexture = dropLine:CreateTexture(nil, "OVERLAY")
  lineTexture:SetAllPoints(dropLine)
  UI.Theme:Track(dropLine, function(_, colors)
    lineTexture:SetColorTexture(UI.Theme.RGBA(colors.ACCENT))
  end)
  dropLine:Hide()
  frame.buffDropLine = dropLine

  local preview = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  preview:SetSize(250, 32)
  preview:SetFrameStrata("TOOLTIP")
  preview:EnableMouse(false)
  W.Panel(preview, true)
  preview.label = W.Label(preview, "", 11, true)
  preview.label:SetPoint("LEFT", 8, 0)
  preview.label:SetPoint("RIGHT", -8, 0)
  preview.label:SetWordWrap(false)
  preview:Hide()
  frame.buffDragPreview = preview
  frame:HookScript("OnHide", function()
    if cancel_buff_drag then cancel_buff_drag() end
  end)

  local addButton = StdUi:Button(frame, 130, 22, L_get("buff_new_button"))
  addButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, 8)
  apply_button_theme(addButton, true)
  addButton:SetScript("OnClick", function()
    make_buff_modal(nil, nil)
  end)

  local addSectionButton = StdUi:Button(frame, 140, 22, L_get("buff_new_section_button"))
  addSectionButton:SetPoint("LEFT", addButton, "RIGHT", 8, 0)
  apply_button_theme(addSectionButton)
  addSectionButton:SetScript("OnClick", function()
    make_section_modal(nil, nil)
  end)

  add_border_overlay(frame)

  UI.BUFFS_FRAME = frame
  UI.BUFFS_SCROLL = scroll
  UI.BUFFS_CONTENT = content
  UI.BUFFS_ADD_BUTTON = addButton
  UI.BUFFS_ADD_SECTION_BUTTON = addSectionButton
  UI.BUFFS_RESET_BUTTON = resetButton
  update_buffs_reset_button_visibility()

  UI.Buffs.SyncToMainFrame()

  return UI.BUFFS_FRAME
end

function UI.Buffs.Toggle()
  UI.OpenModule("Buffs")
end

function UI.Buffs.OnMainShow()
  -- Le panneau hérite de la visibilité de son parent.
end

function UI.Buffs.OnMainHide()
  -- Le masquage de la fenêtre principale masque aussi le panneau.
end
