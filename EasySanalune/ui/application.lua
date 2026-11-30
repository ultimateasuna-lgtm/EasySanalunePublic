-- Services communs de l’interface et suivi des résultats de rand du joueur.

local UI = _G.EasySanaluneUI or {}
_G.EasySanaluneUI = UI

---@type EasySanaluneStateLib|nil
local StateLib = rawget(_G, "EasySanaluneStateLib")
local Core = rawget(_G, "EasySanaluneCore") or {}
---@cast Core EasySanaluneCore
local Locale = _G.EasySanaluneLocale
---@type EasySanaluneMJLogic|nil
---@type EasySanaluneResolutionLogic|nil
---@type EasySanaluneCombatSessionLogic|nil

---@class EasySanaluneOutcomeModal
---@field outcomes table<integer, string>
---@field outcomeRanges EasySanaluneOutcomeRange[]
---@field outcomeFollow table<integer, string>?
---@field randFollow string?
---@field pendingFollowRand string?
---@field selectedRandRole string?
---@field followTrigger table?
---@field resetFollowPicker fun()?
---@field hideFollowPopup fun()?

---@type EasySanaluneState
local STATE = (StateLib and StateLib.DEF_STATE) or {}

local function get_player_display_name()
  local disp = string.match(tostring(STATE and STATE.display_name or ""), "^%s*(.-)%s*$")
  if disp and disp ~= "" then return disp end
  return UnitName("player") or ""
end

local function local_display_name(name)
  local n = tostring(name or "")
  if n == "" then return n end
  local disp = string.match(tostring(STATE and STATE.display_name or ""), "^%s*(.-)%s*$")
  if not disp or disp == "" then return n end
  local myRaw = UnitName("player") or ""
  local myShort = (type(Ambiguate) == "function") and Ambiguate(myRaw, "short") or myRaw
  local nShort  = (type(Ambiguate) == "function") and Ambiguate(n, "short")    or n
  if myShort ~= "" and nShort == myShort then
    return disp
  end
  return n
end

---@type any
local StdUi = nil
local randPattern = nil
local randListenerFrame = nil
local INTERNALS = {}
UI._internals = INTERNALS
local DEFAULT_CRIT_THRESHOLD = 70
local DEFAULT_DODGE_BACK_PERCENT = 50
local DEFAULT_MOVEMENT_SPEED = 100
local DEFAULT_HIT_POINTS = 5
local DEFAULT_ARMOR_TYPE = "nue"
local DEFAULT_DURABILITY_MAX = 5
local MIN_HIT_POINTS = -2
local ARMOR_TYPE_OPTIONS = {
  { value = "nue", labelKey = "ui_armor_type_nue" },
  { value = "legere", labelKey = "ui_armor_type_light" },
  { value = "intermediaire", labelKey = "ui_armor_type_medium" },
  { value = "lourde", labelKey = "ui_armor_type_heavy" },
  { value = "special", labelKey = "ui_armor_type_special" },
}

local normalize_armor_type = Core.normalize_armor_type

local function get_armor_type_label(value)
  local normalizedType = normalize_armor_type(value)
  for i = 1, #ARMOR_TYPE_OPTIONS do
    local option = ARMOR_TYPE_OPTIONS[i]
    if option.value == normalizedType then
      if option.label and option.label ~= "" then
        return tostring(option.label)
      end
      if option.labelKey and Locale and Locale.get then
        return Locale.get(option.labelKey)
      end
      return tostring(option.value)
    end
  end
  return tostring(normalizedType)
end

-- -----------------------------------------------------------------------------
-- Fonctions du noyau utilisées par les profils et les rands
-- -----------------------------------------------------------------------------
local copy_outcomes = Core.copy_outcomes
local copy_outcome_ranges = Core.copy_outcome_ranges
local copy_outcome_follow = Core.copy_outcome_follow
local parse_outcome_selector = Core.parse_outcome_selector
local parse_command = Core.parse_command
local normalize_chars = Core.normalize_chars
local deep_clone_chars = Core.deep_clone_chars
local normalize_survival_data = Core.normalize_survival_data
local get_survival_snapshot = Core.get_survival_snapshot
local format_durability_text = Core.format_durability_text
local parse_durability_input = Core.parse_durability_input

-- -----------------------------------------------------------------------------
-- Textes localisés et messages du chat
-- -----------------------------------------------------------------------------
local function L_get(key, ...)
  if Locale and Locale.get then
    return Locale.get(key, ...)
  end
  return tostring(key)
end

local function L_print(key, ...)
  if Locale and Locale.print then
    Locale.print(key, ...)
    return
  end
  if Locale and Locale.format_addon_print then
    print(Locale.format_addon_print(key, L_get(key, ...)))
    return
  end
  print(L_get(key, ...))
end

local CRIT_DEBUG_ENABLED = false
local MOB_SYNC_DEBUG_ENABLED = false

local function print_private_debug_text(text)
  local line = string.format(L_get("debug_crit_format"), tostring(text or ""))
  if Locale and Locale.print_text then
    Locale.print_text(line)
    return
  end
  print(line)
end

local function set_crit_debug_enabled(enabled)
  CRIT_DEBUG_ENABLED = enabled and true or false
  print_private_debug_text(CRIT_DEBUG_ENABLED and "active" or "desactive")
end

local function print_private_sync_debug_text(text)
  local line = string.format(L_get("debug_sync_format"), tostring(text or ""))
  if Locale and Locale.print_text then
    Locale.print_text(line)
    return
  end
  print(line)
end

local function log_mob_sync_debug(text)
  if not MOB_SYNC_DEBUG_ENABLED then
    return
  end
  print_private_sync_debug_text(text)
end

local function set_mob_sync_debug_enabled(enabled)
  MOB_SYNC_DEBUG_ENABLED = enabled and true or false
  print_private_sync_debug_text(MOB_SYNC_DEBUG_ENABLED and "active" or "desactive")
end

function UI.SetCritDebugFromSlash(rawArg)
  local arg = string.lower(tostring(rawArg or ""))
  arg = string.gsub(arg, "^%s+", "")
  arg = string.gsub(arg, "%s+$", "")

  if arg == "" or arg == "toggle" then
    set_crit_debug_enabled(not CRIT_DEBUG_ENABLED)
    return
  end
  if arg == "on" or arg == "1" or arg == "true" or arg == "oui" then
    set_crit_debug_enabled(true)
    return
  end
  if arg == "off" or arg == "0" or arg == "false" or arg == "non" then
    set_crit_debug_enabled(false)
    return
  end
  if arg == "status" then
    print_private_debug_text(CRIT_DEBUG_ENABLED and L_get("debug_status_enabled") or L_get("debug_status_disabled"))
    return
  end

  print_private_debug_text(L_get("debug_crit_usage"))
end

function UI.SetMobSyncDebugFromSlash(rawArg)
  local arg = string.lower(tostring(rawArg or ""))
  arg = string.gsub(arg, "^%s+", "")
  arg = string.gsub(arg, "%s+$", "")

  if arg == "" or arg == "toggle" then
    set_mob_sync_debug_enabled(not MOB_SYNC_DEBUG_ENABLED)
    return
  end
  if arg == "on" or arg == "1" or arg == "true" or arg == "oui" then
    set_mob_sync_debug_enabled(true)
    return
  end
  if arg == "off" or arg == "0" or arg == "false" or arg == "non" then
    set_mob_sync_debug_enabled(false)
    return
  end
  if arg == "status" then
    print_private_sync_debug_text(MOB_SYNC_DEBUG_ENABLED and L_get("debug_status_enabled") or L_get("debug_status_disabled"))
    return
  end

  print_private_sync_debug_text(L_get("debug_sync_usage"))
end

local function print_resolution_for_local_context(text)
  local isMjContext = STATE and STATE.mj_enabled and true or false
  if Locale and Locale.print_with_context then
    Locale.print_with_context("resolution_print_text", isMjContext, text)
    return
  end
  local resultPrintKey = isMjContext and "mj_resolution_text" or "resolution_print_text"
  L_print(resultPrintKey, text)
end

local function escape_chat_message(text)
  local value = tostring(text or "")
  return string.gsub(value, "|", "||")
end

local function clamp_percent(value, defaultValue)
  local numeric = tonumber(value)
  if numeric == nil then
    return defaultValue
  end
  numeric = math.floor(numeric)
  if numeric < 0 then
    return 0
  end
  if numeric > 100 then
    return 100
  end
  return numeric
end

-- -----------------------------------------------------------------------------
-- Accès aux utilitaires partagés
-- -----------------------------------------------------------------------------
INTERNALS.l_get = L_get
INTERNALS.l_print = L_print
INTERNALS.local_display_name = local_display_name

INTERNALS.copy_outcomes = copy_outcomes
INTERNALS.copy_outcome_ranges = copy_outcome_ranges
INTERNALS.copy_outcome_follow = copy_outcome_follow
INTERNALS.parse_outcome_selector = parse_outcome_selector
INTERNALS.parse_command = parse_command
---@return EasySanaluneState
INTERNALS.get_state = function()
  return STATE
end
INTERNALS.getState = INTERNALS.get_state
INTERNALS.get_std_ui = function()
  return StdUi
end
INTERNALS.getStdUi = INTERNALS.get_std_ui

local THEME = setmetatable({}, {
  __index = function(_, key)
    local keys = { panelBg = "BG_PANEL", panelBgSoft = "BG_ROW", panelBorder = "ACCENT", accent = "TEXT_ACCENT", text = "TEXT" }
    local color = UI.Theme:Get()[keys[key] or "TEXT"]
    return { r = color[1], g = color[2], b = color[3], a = color[4] or 1 }
  end,
})

-- Les textes de l’interface se trouvent dans locale/frFR.lua.

local UI_LAYOUT = {
  profile = {
    dropTextLeft = 8,
    dropTextRight = -18,
    dropArrowRight = -6,
    popupRowHeight = 22,
    popupWidth = 170,
    popupRowInset = 6,
    popupMenuWidth = 132,
    popupRowGap = 2,
    popupAnchorOffsetY = -2,
  },
  mainScroll = {
    initialWidth = 200,
    initialHeight = 400,
    sectionItemGapY = 0,
  },
}

local PROFILE_BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Buttons\\WHITE8X8",
  edgeSize = 1,
  insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

-- -----------------------------------------------------------------------------
-- Apparence des panneaux, boutons et champs
-- ---------------------------------------------------------------------

local function apply_panel_theme(frame, soft, noShading)
  UI.Widgets.Panel(frame, soft, noShading)
end

local function style_font_string(fs, accent)
  UI.Widgets.Font(fs, accent)
end

local function apply_button_theme(button, isPrimary)
  UI.Widgets.Button(button, isPrimary)
end

local function create_close_button(parent, onClick, options)
  return UI.Widgets.CloseButton(parent, onClick, options)
end

local function set_profile_surface_colors(frame, highlighted)
  if not frame then return end
  UI.Theme:Color(frame, "SetBackdropColor", highlighted and "TAB_ACTIVE" or "BG_INPUT")
  UI.Theme:Color(frame, "SetBackdropBorderColor", "BORDER")
end

local function apply_profile_surface(frame, highlighted)
  if not frame then
    return
  end
  if frame.SetBackdrop then
    frame:SetBackdrop(PROFILE_BACKDROP)
  end
  UI.Widgets.Panel(frame, true)
  set_profile_surface_colors(frame, highlighted)
end

local function apply_icon_arrow_button_theme(button)
  if not button then
    return
  end

  if button.SetBackdrop then
    button:SetBackdrop(nil)
  end
  if button.SetBackdropColor then
    UI.Theme:Color(button, "SetBackdropColor", nil, 0)
  end
  if button.SetBackdropBorderColor then
    UI.Theme:Color(button, "SetBackdropBorderColor", nil, 0)
  end

  local normal = button.GetNormalTexture and button:GetNormalTexture()
  local pushed = button.GetPushedTexture and button:GetPushedTexture()
  local highlight = button.GetHighlightTexture and button:GetHighlightTexture()
  local disabled = button.GetDisabledTexture and button:GetDisabledTexture()

  if normal then normal:SetAlpha(0) end
  if pushed then pushed:SetAlpha(0) end
  if highlight then highlight:SetAlpha(0) end
  if disabled then disabled:SetAlpha(0) end

  if button.icon and button.icon.SetVertexColor then
    button.icon:SetVertexColor(THEME.panelBorder.r, THEME.panelBorder.g, THEME.panelBorder.b, 1)
  end
  if button.iconDisabled and button.iconDisabled.SetVertexColor then
    UI.Theme:Color(button.iconDisabled, "SetVertexColor", "TEXT_DISABLED")
  end

  if not button.esHoverGlow then
    local glow = button:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture("Interface\\Buttons\\WHITE8X8")
    glow:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    glow:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    glow:SetVertexColor(THEME.accent.r, THEME.accent.g, THEME.accent.b, 0.18)
    glow:Hide()
    button.esHoverGlow = glow
  end

  local function set_arrow_hover_state(self, hovered)
    local isEnabled = true
    if self.IsEnabled then
      isEnabled = self:IsEnabled()
    end

    if self.icon and self.icon.SetVertexColor then
      if hovered and isEnabled then
        self.icon:SetVertexColor(THEME.accent.r, THEME.accent.g, THEME.accent.b, THEME.accent.a)
      else
        self.icon:SetVertexColor(THEME.panelBorder.r, THEME.panelBorder.g, THEME.panelBorder.b, THEME.panelBorder.a)
      end
    end

    if self.icon and self.icon.SetSize then
      if hovered and isEnabled then
        self.icon:SetSize(11, 11)
      else
        self.icon:SetSize(10, 10)
      end
    end

    if self.esHoverGlow then
      if hovered and isEnabled then
        self.esHoverGlow:Show()
      else
        self.esHoverGlow:Hide()
      end
    end
  end

  set_arrow_hover_state(button, false)
  UI.Theme:Track(button, function(self, c)
    set_arrow_hover_state(self, self.esArrowHovered)
    if self.iconDisabled then self.iconDisabled:SetVertexColor(UI.Theme.RGBA(c.TEXT_DISABLED)) end
    if self.esHoverGlow then self.esHoverGlow:SetVertexColor(c.ACCENT[1], c.ACCENT[2], c.ACCENT[3], 0.18 * (c.ACCENT[4] or 1)) end
  end)

  if not button.esArrowThemeHooked then
    button.esArrowThemeHooked = true
    button:HookScript("OnEnter", function(self)
      self.esArrowHovered = true
      set_arrow_hover_state(self, true)
    end)
    button:HookScript("OnLeave", function(self)
      self.esArrowHovered = false
      set_arrow_hover_state(self, false)
    end)
    hooksecurefunc(button, "Disable", function(self)
      set_arrow_hover_state(self, false)
    end)
    hooksecurefunc(button, "Enable", function(self)
      set_arrow_hover_state(self, false)
    end)
    if button.SetEnabled then hooksecurefunc(button, "SetEnabled", function(self)
      set_arrow_hover_state(self, self.esArrowHovered)
    end) end
  end
end

local function apply_editbox_theme(editBox)
  UI.Widgets.EditBox(editBox)
end

local function apply_checkbox_theme(checkbox)
  UI.Widgets.Checkbox(checkbox)
end

local function apply_scrollbar_theme(scrollWidget)
  UI.Widgets.Scrollbar(scrollWidget)
end

INTERNALS.apply_panel_theme = apply_panel_theme
INTERNALS.apply_button_theme = apply_button_theme
INTERNALS.apply_icon_arrow_button_theme = apply_icon_arrow_button_theme
INTERNALS.style_font_string = style_font_string
INTERNALS.apply_editbox_theme = apply_editbox_theme
INTERNALS.apply_checkbox_theme = apply_checkbox_theme
INTERNALS.apply_scrollbar_theme = apply_scrollbar_theme
INTERNALS.create_close_button = create_close_button
INTERNALS.createCloseButton = create_close_button

-- Suivi global des menus ouverts
INTERNALS.openMenus = INTERNALS.openMenus or {}
function INTERNALS.is_any_menu_open()
  for key, menu in pairs(INTERNALS.openMenus) do
    if menu == true or menu:IsVisible() then return true end
    INTERNALS.openMenus[key] = nil
  end
  return false
end
function INTERNALS.register_menu_open(menuKey, frame)
  INTERNALS.openMenus[menuKey] = frame or true
end
function INTERNALS.register_menu_close(menuKey)
  INTERNALS.openMenus[menuKey] = nil
end

---@param modal EasySanaluneOutcomeModal
local function add_outcome_to_modal(modal, ebOutcomeValue, ebOutcomeText, update_outcomes_label)
  modal.outcomes = modal.outcomes or {}
  modal.outcomeRanges = modal.outcomeRanges or {}
  modal.outcomeFollow = modal.outcomeFollow or {}
  local minVal, maxVal, kind = parse_outcome_selector(ebOutcomeValue:GetText())
  if not kind then
    L_print("outcome_invalid")
    return
  end

  local text = tostring(ebOutcomeText:GetText() or "")
  text = string.gsub(text, "[\r\n]", " ")
  if text == "" then
    L_print("outcome_text_required")
    return
  end

  -- Seul un rand de soutien peut déclencher son rand de suivi.
  local followName = nil
  if modal.selectedRandRole == "support" then
    local raw = tostring(modal.pendingFollowRand or "")
    raw = string.gsub(raw, "^%s+", "")
    raw = string.gsub(raw, "%s+$", "")
    if raw ~= "" then
      followName = raw
    end
  end

  if kind == "single" then
    local outcomeKey = minVal
    if outcomeKey == nil then
      return
    end
    modal.outcomes[outcomeKey] = text
    modal.outcomeFollow[outcomeKey] = followName
  else
    local replaced = false
    for i = 1, #modal.outcomeRanges do
      local entry = modal.outcomeRanges[i]
      if entry.min == minVal and entry.max == maxVal then
        entry.text = text
        entry.follow = followName
        replaced = true
        break
      end
    end
    if not replaced then
      table.insert(modal.outcomeRanges, { min = minVal, max = maxVal, text = text, follow = followName })
    end
  end

  ebOutcomeValue:SetText("")
  ebOutcomeText:SetText("")
  modal.pendingFollowRand = nil
  if modal.resetFollowPicker then
    modal.resetFollowPicker()
  end
  update_outcomes_label()
end
INTERNALS.add_outcome_to_modal = add_outcome_to_modal

---@param modal EasySanaluneOutcomeModal
local function remove_outcome_from_modal(modal, ebOutcomeValue, ebOutcomeText, update_outcomes_label)
  modal.outcomes = modal.outcomes or {}
  modal.outcomeRanges = modal.outcomeRanges or {}
  local minVal, maxVal, kind = parse_outcome_selector(ebOutcomeValue:GetText())
  if not kind then
    L_print("outcome_remove_prompt")
    return
  end

  if kind == "single" then
    local outcomeKey = minVal
    if outcomeKey == nil then
      return
    end
    if not modal.outcomes[outcomeKey] then
      L_print("outcome_not_found_single", tostring(minVal))
      return
    end
    modal.outcomes[outcomeKey] = nil
    if modal.outcomeFollow then
      modal.outcomeFollow[outcomeKey] = nil
    end
  else
    local removed = false
    for i = #modal.outcomeRanges, 1, -1 do
      local entry = modal.outcomeRanges[i]
      if entry.min == minVal and entry.max == maxVal then
        table.remove(modal.outcomeRanges, i)
        removed = true
      end
    end
    if not removed then
      L_print("outcome_not_found_range", tostring(minVal), tostring(maxVal))
      return
    end
  end

  ebOutcomeText:SetText("")
  update_outcomes_label()
end
INTERNALS.remove_outcome_from_modal = remove_outcome_from_modal

local function build_rand_pattern()
  if randPattern then
    return randPattern
  end

  local source = tostring(RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)")
  source = string.gsub(source, "%%(%d+)%$s", "<<<S%1>>>")
  source = string.gsub(source, "%%s", "<<<S>>>")
  source = string.gsub(source, "%%(%d+)%$d", "<<<D%1>>>")
  source = string.gsub(source, "%%d", "<<<D>>>")
  source = string.gsub(source, "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
  source = string.gsub(source, "<<<S%d*>>>", "(.+)")
  source = string.gsub(source, "<<<D%d*>>>", "(%%d+)")
  randPattern = source
  return randPattern
end

local function parse_roll_message(message)
  if not message or message == "" then
    return nil, nil, nil, nil
  end

  local pattern = build_rand_pattern()
  local roller, roll, min, max = string.match(message, pattern)
  if not roller then
    return nil, nil, nil, nil
  end

  roll = tonumber(roll)
  min = tonumber(min)
  max = tonumber(max)
  if not roll or not min or not max then
    return nil, nil, nil, nil
  end

  return roller, roll, min, max
end

local function is_local_player_roll(roller)
  local shortName = Ambiguate(tostring(roller or ""), "short")
  return shortName == UnitName("player")
end

local function find_rand_entry_by_name(name, section)
  local target = tostring(name or "")
  target = string.gsub(target, "^%s+", "")
  target = string.gsub(target, "%s+$", "")
  if target == "" then
    return nil
  end
  local chars = STATE and STATE.CHARS
  if type(chars) ~= "table" then
    return nil
  end
  for s = 1, #chars do
    local node = chars[s]
    if type(node) == "table" then
      if node.type == "section" then
        local items = node.items
        if type(items) == "table" and (section == nil or section == tostring(node.name or "")) then
          for i = 1, #items do
            local item = items[i]
            if type(item) == "table" and item.type ~= "section" and tostring(item.name or "") == target then
              return item
            end
          end
        end
      elseif node.type ~= "section" and (section == nil or section == "") and tostring(node.name or "") == target then
        return node
      end
    end
  end
  return nil
end

local FOLLOWUP_MAX_CHAIN = 8

-- Mémoriser le jet de suivi pour associer son résultat système à la bonne issue.
function UI.LaunchFollowupRand(randName, chainDepth, onRolled, section)
  local depth = tonumber(chainDepth) or 1
  if depth > FOLLOWUP_MAX_CHAIN then
    return
  end
  local entry = find_rand_entry_by_name(randName, section)
  if not entry then
    return
  end
  local minVal, maxVal = parse_command(entry.command)
  if not minVal or not maxVal then
    minVal, maxVal = parse_command(entry.info)
  end
  if not minVal or not maxVal then
    return
  end
  if UI.Buffs and UI.Buffs.ApplyBonusToRange then
    minVal, maxVal = UI.Buffs.ApplyBonusToRange(entry.name, minVal, maxVal, entry.rand_role)
  end
  local role = string.lower(tostring(entry.rand_role or ""))
  UI.pendingRand = {
    time = GetTime(),
    min = minVal,
    max = maxVal,
    outcomes = copy_outcomes(entry.outcomes),
    outcomeRanges = copy_outcome_ranges(entry.outcome_ranges),
    outcomeFollow = copy_outcome_follow(entry.outcome_follow),
    randFollow = entry.follow,
    isSupport = (role == "support" or role == "soutien" or role == "sout"),
    chainDepth = depth,
    onRolled = onRolled,
  }
  ---@diagnostic disable-next-line:deprecated
  if UI.RollWithStatuses then UI.RollWithStatuses(minVal, maxVal, { name = entry.name, localOnly = true }) else RandomRoll(minVal, maxVal) end
  return true
end

local function setup_rand_listener()
  if randListenerFrame then
    return
  end

  randListenerFrame = CreateFrame("Frame")
  randListenerFrame:RegisterEvent("CHAT_MSG_SYSTEM")
  randListenerFrame:SetScript("OnEvent", function(_, _, message)
    if not STATE then
      return
    end

    local pending = UI.pendingRand
    if not pending then
      return
    end

    if GetTime() - (pending.time or 0) > 8 then
      UI.pendingRand = nil
      return
    end

    local roller, roll, min, max = parse_roll_message(message)
    if not roller or not is_local_player_roll(roller) then
      return
    end

    if pending.min ~= min or pending.max ~= max then
      return
    end

    if UI.FilterConditionRoll then roll = UI.FilterConditionRoll(roller, roll, min, max, "reader"); if roll == nil then return end end
    local outcomes = pending.outcomes
    local followMap = pending.outcomeFollow
    local text = outcomes and outcomes[roll]
    local followName = nil
    if text and text ~= "" then
      followName = followMap and followMap[roll]
    else
      text = nil
      local ranges = pending.outcomeRanges
      if type(ranges) == "table" then
        for i = 1, #ranges do
          local entry = ranges[i]
          if entry and roll >= entry.min and roll <= entry.max then
            text = entry.text
            followName = entry.follow
            break
          end
        end
      end
    end
    -- Utiliser le suivi du rand lorsque son issue ne précise aucun suivi.
    if not (followName and tostring(followName) ~= "") then
      followName = pending.randFollow
    end

    -- Afficher le texte de l’issue si la lecture des résultats est activée.
    if text and text ~= "" and STATE.rand_result_reader then
      if STATE.issue_whisper_only then
        L_print("rand_reader_text", text)
      elseif IsInRaid() then
        ---@diagnostic disable-next-line:deprecated
        SendChatMessage(escape_chat_message(text), "RAID")
      else
        L_print("rand_reader_text", text)
      end
    end

    local pendingIsSupport = pending.isSupport and true or false
    local pendingChainDepth = tonumber(pending.chainDepth) or 0
    UI.pendingRand = nil

    if pending.onRolled then pending.onRolled(roll, min, max) end

    -- Le suivi de soutien est indépendant de l’affichage du texte de l’issue.
    if pendingIsSupport and followName and tostring(followName) ~= "" and UI.LaunchFollowupRand then
      UI.LaunchFollowupRand(followName, pendingChainDepth + 1)
    end
  end)
end
-- -----------------------------------------------------------------------------
-- Listes et position des fenêtres
-- -----------------------------------------------------------------------------

UI.form_list = {}
UI.isResizing = false
UI.section_widgets = {}

local function toggle_widgets(widgets, visible)
  for i = 1, #widgets do
    local widget = widgets[i]
    if widget then
      if visible then
        widget:Show()
      else
        widget:Hide()
      end
    end
  end
end
INTERNALS.toggle_widgets = toggle_widgets

local function remove_entry(list, entry)
  if type(list) ~= "table" then
    return false
  end
  for i = 1, #list do
    if list[i] == entry then
      table.remove(list, i)
      return true
    end
  end
  return false
end

local function ensure_modal_positions()
  if not STATE then
    return
  end
  if type(STATE.modal_positions) ~= "table" then
    STATE.modal_positions = {}
  end
end

local function apply_modal_position(modal, positionKey)
  if not modal or not positionKey then
    return
  end

  ensure_modal_positions()
  local saved = STATE and STATE.modal_positions and STATE.modal_positions[positionKey]
  local x = type(saved) == "table" and tonumber(saved.x)
  local y = type(saved) == "table" and tonumber(saved.y)
  modal:ClearAllPoints()
  if x and y and math.abs(x) < math.huge and math.abs(y) < math.huge then
    x = min(UIParent:GetWidth(), max(modal:GetWidth(), x))
    y = min(UIParent:GetHeight(), max(modal:GetHeight(), y))
    modal:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", x, y)
  else
    modal:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end
INTERNALS.apply_modal_position = apply_modal_position

local function save_modal_position(modal, positionKey)
  if not modal or not positionKey then
    return
  end

  ensure_modal_positions()

  local x = modal:GetRight()
  local y = modal:GetTop()
  if not x or not y then
    return
  end

  x = max(modal:GetWidth(), x)
  x = min(x, UIParent:GetWidth())
  y = max(modal:GetHeight(), y)
  y = min(y, UIParent:GetHeight())

  STATE.modal_positions[positionKey] = { x = x, y = y }
  _G.EASY_SANALUNE_SAVED_STATE = STATE

  modal:ClearAllPoints()
  modal:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", x, y)
end

local function make_modal_draggable(modal, positionKey)
  if not modal then
    return
  end

  modal:SetMovable(true)
  modal:SetClampedToScreen(true)
  if positionKey ~= "movement_indicator" then
    UI.Widgets.Dialog(modal)
  end

  local dragHandle = CreateFrame("Frame", nil, modal)
  dragHandle:SetPoint("TOPLEFT", modal, "TOPLEFT", 0, 0)
  dragHandle:SetPoint("TOPRIGHT", modal, "TOPRIGHT", 0, 0)
  dragHandle:SetHeight(24)
  dragHandle:EnableMouse(true)
  dragHandle:RegisterForDrag("LeftButton")
  dragHandle:SetScript("OnDragStart", function()
    modal:StartMoving()
  end)
  dragHandle:SetScript("OnDragStop", function()
    modal:StopMovingOrSizing()
    save_modal_position(modal, positionKey)
  end)

  modal.dragHandle = dragHandle
end

local function create_themed_draggable_modal(frameName, width, height, frameLevel, positionKey, startHidden)
  local modal = CreateFrame("Frame", frameName, UIParent, "BackdropTemplate")
  modal:SetSize(width, height)
  modal:SetFrameStrata("DIALOG")
  modal:SetFrameLevel(frameLevel)
  modal:EnableMouse(true)
  modal:SetClampedToScreen(true)
  apply_modal_position(modal, positionKey)
  apply_panel_theme(modal)
  make_modal_draggable(modal, positionKey)
  if startHidden then
    modal:Hide()
  end
  return modal
end
INTERNALS.make_modal_draggable = make_modal_draggable

-- -----------------------------------------------------------------------------
-- Texte et ouverture du module Infos
-- -----------------------------------------------------------------------------
UI.GetGuideText = function()
  return Locale.get("guide_text")
end

UI.OpenInfosGuide = function()
  return UI.OpenModule("Guide")
end

-- -----------------------------------------------------------------------------
-- Initialisation, construction et affichage de l’interface
-- -----------------------------------------------------------------------------
---@param state EasySanaluneState
UI.init_ui = function(state)
  STATE = state
  UI.Theme._cache = nil
  UI.UpdateStdUiTheme()
  StdUi = _G.StdUi
  ensure_modal_positions()
  normalize_chars(STATE and STATE.CHARS)
  if STATE.rand_result_reader == nil then
    STATE.rand_result_reader = false
  end
  if STATE.issue_whisper_only == nil then
    STATE.issue_whisper_only = false
  end
  setup_rand_listener()
  if UI.EnsurePlayerSurvivalTooltipHook then
    UI.EnsurePlayerSurvivalTooltipHook()
  end
end

UI.reset_modal_positions = function()
  ensure_modal_positions()
  local infoGuideSeenMarker = nil
  if STATE.modal_positions then
    infoGuideSeenMarker = STATE.modal_positions.info_window_first_open_done
  end
  STATE.modal_positions = {}
  if infoGuideSeenMarker then
    STATE.modal_positions.info_window_first_open_done = infoGuideSeenMarker
  end
  _G.EASY_SANALUNE_SAVED_STATE = STATE

  local modals = {
    { UI.NEW_RAND_MODAL, "new_rand" },
    { UI.NEW_SECTION_MODAL, "new_section" },
    { UI.EDIT_RAND_MODAL, "edit_rand" },
    { UI.EDIT_SECTION_MODAL, "edit_section" },
    { UI.Buffs and UI.Buffs.modal or nil, "buff_modal" },
  }

  for i = 1, #modals do
    local modal = modals[i][1]
    local key = modals[i][2]
    if modal then
      apply_modal_position(modal, key)
    end
  end
end

UI.build_ui = function()
  UI.BuildShell(STATE)
  UI.EnsureModule("Rands")
  local module = UI.GetModule(STATE.ui_active_module or "") and STATE.ui_active_module or "Rands"
  if not UI.IsModuleVisible(module) then module = UI.GetVisibleModuleOrder()[1] or "Rands" end
  UI.SwitchModule(module)
end

UI.refresh_in_progress = false
UI.refresh_requested = false
UI.REFRESH = function()
  if UI.refresh_in_progress then UI.refresh_requested = true; return end
  if InCombatLockdown and InCombatLockdown() then
    UI.refresh_after_combat = true
    return
  end
  UI.refresh_in_progress = true
  repeat
    UI.refresh_requested = false
    if UI.update_reset_button_visibility then UI.update_reset_button_visibility() end
    if UI.RebuildRandList then UI.RebuildRandList() end
    if UI.BUFFS_FRAME and UI.Buffs then UI.Buffs.RefreshList() end
    if UI.RefreshShell then UI.RefreshShell() end
  until not UI.refresh_requested
  UI.refresh_in_progress = false
end

local refreshAfterCombat = CreateFrame("Frame")
refreshAfterCombat:RegisterEvent("PLAYER_REGEN_ENABLED")
refreshAfterCombat:SetScript("OnEvent", function()
  if UI.refresh_after_combat then
    UI.refresh_after_combat = nil
    UI.REFRESH()
  end
end)

UI.set_profile_mode = function(enabled)
  STATE.profile_mode = enabled and true or false
  if UI.profileDropBtn then UI.profileDropBtn:Show() end
  if UI.profileActionBtn then UI.profileActionBtn:SetShown(STATE.profile_mode) end
end
UI.set_mj_mode = UI.set_profile_mode

UI.HIDE = function()
  if UI.MAIN_FRAME then UI.MAIN_FRAME:Hide() end
  STATE.shown = false
end

UI.EXPAND = function()
  if not UI.MAIN_FRAME then return end
  UI.RestoreWindow()
  UI.MAIN_FRAME:Show()
  STATE.shown = true
end

-- -----------------------------------------------------------------------------
-- Utilitaires et réglages partagés avec les modules
-- -----------------------------------------------------------------------------
INTERNALS.parse_roll_message = parse_roll_message
INTERNALS.build_rand_pattern = build_rand_pattern

function INTERNALS.is_crit_debug_enabled() return CRIT_DEBUG_ENABLED end
function INTERNALS.is_sync_debug_enabled() return MOB_SYNC_DEBUG_ENABLED end

INTERNALS.ARMOR_TYPE_OPTIONS = ARMOR_TYPE_OPTIONS
INTERNALS.DEFAULT_ARMOR_TYPE = DEFAULT_ARMOR_TYPE
INTERNALS.DEFAULT_CRIT_THRESHOLD = DEFAULT_CRIT_THRESHOLD
INTERNALS.DEFAULT_DODGE_BACK_PERCENT = DEFAULT_DODGE_BACK_PERCENT
INTERNALS.DEFAULT_DURABILITY_MAX = DEFAULT_DURABILITY_MAX
INTERNALS.DEFAULT_HIT_POINTS = DEFAULT_HIT_POINTS
INTERNALS.DEFAULT_MOVEMENT_SPEED = DEFAULT_MOVEMENT_SPEED
INTERNALS.MIN_HIT_POINTS = MIN_HIT_POINTS
INTERNALS.PROFILE_BACKDROP = PROFILE_BACKDROP
INTERNALS.THEME = THEME
INTERNALS.UI_LAYOUT = UI_LAYOUT
INTERNALS.apply_profile_surface = apply_profile_surface
INTERNALS.clamp_percent = clamp_percent
INTERNALS.create_themed_draggable_modal = create_themed_draggable_modal
INTERNALS.deep_clone_chars = deep_clone_chars
INTERNALS.escape_chat_message = escape_chat_message
INTERNALS.format_durability_text = format_durability_text
INTERNALS.get_armor_type_label = get_armor_type_label
INTERNALS.get_player_display_name = get_player_display_name
INTERNALS.get_survival_snapshot = get_survival_snapshot
INTERNALS.log_mob_sync_debug = log_mob_sync_debug
INTERNALS.normalize_armor_type = normalize_armor_type
INTERNALS.normalize_chars = normalize_chars
INTERNALS.normalize_survival_data = normalize_survival_data
INTERNALS.parse_durability_input = parse_durability_input
INTERNALS.print_private_debug_text = print_private_debug_text
INTERNALS.print_resolution_for_local_context = print_resolution_for_local_context
INTERNALS.remove_entry = remove_entry
INTERNALS.set_profile_surface_colors = set_profile_surface_colors
