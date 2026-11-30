local UI = _G.EasySanaluneUI
local I = UI._internals
local Core = _G.EasySanaluneCore

UI.build_body = function(parent)
  local StdUi = I.getStdUi()
  UI.BODY = CreateFrame("Frame", nil, parent)
  UI.BODY:SetAllPoints(parent)
  UI.header = CreateFrame("Frame", nil, UI.BODY)
  UI.header:SetHeight(76)
  UI.header:SetPoint("TOPLEFT", UI.BODY, "TOPLEFT", 0, 0)
  UI.header:SetPoint("TOPRIGHT", UI.BODY, "TOPRIGHT", 0, 0)
  UI.Widgets.Label(UI.header, I.l_get("module_rands_title"), 14, true):SetPoint("TOPLEFT", 12, -10)
  UI.ControlStaging = CreateFrame("Frame", nil, UI.MAIN_FRAME)
  UI.ControlStaging:Hide()

  UI.raidToggle = StdUi:Checkbox(UI.ControlStaging, I.l_get("ui_toggle_raid"))
  UI.raidToggle:SetPoint("TOPLEFT", UI.header, "TOPLEFT", 5, -2)
  I.apply_checkbox_theme(UI.raidToggle)
  UI.raidToggle:SetChecked(I.getState().raid_announce and true or false)
  UI.raidToggle.OnValueChanged = function(self, checked)
    I.getState().raid_announce = checked and true or false
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  end

  UI.issueWhisperToggle = StdUi:Checkbox(UI.ControlStaging, I.l_get("ui_toggle_issue_whisper"))
  UI.issueWhisperToggle:SetPoint("TOPLEFT", UI.raidToggle, "BOTTOMLEFT", 0, -1)
  I.apply_checkbox_theme(UI.issueWhisperToggle)
  UI.issueWhisperToggle:SetChecked(I.getState().issue_whisper_only and true or false)
  UI.issueWhisperToggle.OnValueChanged = function(self, checked)
    I.getState().issue_whisper_only = checked and true or false
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  end

  UI.randReaderToggle = StdUi:Checkbox(UI.ControlStaging, I.l_get("ui_toggle_rand_reader"))
  UI.randReaderToggle:SetPoint("TOPLEFT", UI.issueWhisperToggle, "BOTTOMLEFT", 0, -1)
  I.apply_checkbox_theme(UI.randReaderToggle)
  UI.randReaderToggle:SetChecked(I.getState().rand_result_reader and true or false)
  UI.randReaderToggle.OnValueChanged = function(self, checked)
    I.getState().rand_result_reader = checked and true or false
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  end

  local function parse_crit_threshold(text)
    local raw = tostring(text or "")
    raw = string.gsub(raw, "^%s+", "")
    raw = string.gsub(raw, "%s+$", "")
    if raw == "" then
      return nil, true
    end

    local value = tonumber(raw)
    if value and value >= 0 and value < math.huge and math.floor(value) == value then
      return value, true
    end

    return nil, false
  end

  local function parse_hit_points_value(text, threshold)
    local raw = tostring(text or "")
    raw = string.gsub(raw, "^%s+", "")
    raw = string.gsub(raw, "%s+$", "")
    if raw == "" then
      return nil, true
    end

    local value = tonumber(raw)
    if value and math.abs(value) < math.huge and math.floor(value) == value then
      local minimum = Core.min_hit_points({ hit_points = value, unconscious_at = threshold or I.getState().unconscious_at }, Core.Spells.get_list(I.getState()))
      if value < minimum then
        value = minimum
      end
      return value, true
    end

    return nil, false
  end

  local function ensure_profile_survival_tables()
    if not I.getState().profile_hit_points then I.getState().profile_hit_points = {} end
    if not I.getState().profile_unconscious_at then I.getState().profile_unconscious_at = {} end
    if not I.getState().profile_max_hit_points then I.getState().profile_max_hit_points = {} end
    if not I.getState().profile_armor_type then I.getState().profile_armor_type = {} end
    if not I.getState().profile_armor_heavy_penalty then I.getState().profile_armor_heavy_penalty = {} end
    if not I.getState().profile_original_armor then I.getState().profile_original_armor = {} end
    if not I.getState().profile_durability_current then I.getState().profile_durability_current = {} end
    if not I.getState().profile_durability_max then I.getState().profile_durability_max = {} end
    if not I.getState().profile_durability_infinite then I.getState().profile_durability_infinite = {} end
    if not I.getState().profile_rda then I.getState().profile_rda = {} end
    if not I.getState().profile_rda_crit then I.getState().profile_rda_crit = {} end
  end

  local function persist_survival_profile_state(index)
    ensure_profile_survival_tables()
    local targetIndex = index or I.getState().profile_index or 1
    I.normalize_survival_data(I.getState())
    I.getState().profile_hit_points[targetIndex] = I.getState().hit_points
    I.getState().profile_unconscious_at[targetIndex] = I.getState().unconscious_at
    I.getState().profile_armor_type[targetIndex] = I.getState().armor_type
    I.getState().profile_armor_heavy_penalty[targetIndex] = I.getState().armor_heavy_penalty
    I.getState().profile_durability_current[targetIndex] = I.getState().durability_current
    I.getState().profile_durability_max[targetIndex] = I.getState().durability_max
    I.getState().profile_durability_infinite[targetIndex] = I.getState().durability_infinite and true or false
    I.getState().profile_rda[targetIndex] = I.getState().rda
    I.getState().profile_rda_crit[targetIndex] = I.getState().rda_crit
    Core.get_original_armor(I.getState(), targetIndex)
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  end

  UI.GetCharacterSheetConfig = function()
    local survivalSnapshot = I.get_survival_snapshot(I.getState())
    local armor = Core.get_original_armor(I.getState())
    local durability = armor.armor_type == "nue" and armor.durability_current
      or armor.armor_type == survivalSnapshot.armor_type and (survivalSnapshot.durability_infinite and -1 or survivalSnapshot.durability_current)
      or 0
    local maxHitPoints = Core.normalize_max_hit_points(I.getState().profile_max_hit_points[I.getState().profile_index], survivalSnapshot.hit_points)
    local supportRanges = Core.Support.get(I.getState())
    return {
      title = I.l_get("character_editor_title"),
      fields = {
        {
          key = "display_name",
          label = I.l_get("ui_display_name"),
          value = tostring(I.getState().display_name or ""),
        },
        {
          key = "hit_points",
          label = I.l_get("ui_label_hit_points"),
          value = tostring(tonumber(survivalSnapshot.hit_points) or I.DEFAULT_HIT_POINTS),
        },
        { key = "max_hit_points", label = I.l_get("ui_label_max_hit_points"), value = tostring(maxHitPoints) },
        { key = "unconscious_at", label = I.l_get("vitality_threshold"), value = tostring(survivalSnapshot.unconscious_at) },
        {
          key = "armor_type",
          label = I.l_get("ui_label_armor_type"),
          inputType = "select",
          value = armor.armor_type,
          options = I.ARMOR_TYPE_OPTIONS,
        },
        {
          key = "durability_current",
          label = I.l_get("character_durability_current"),
          value = tostring(durability),
        },
        { key = "durability_max", label = I.l_get("character_durability_max"), value = tostring(armor.durability_max) },
        { key = "rda", label = I.l_get("ui_label_rda"), value = tostring(armor.rda) },
        { key = "rda_crit", label = I.l_get("ui_label_rda_crit"), value = tostring(armor.rda_crit) },
        {
          key = "crit_off_success",
          label = I.l_get("ui_label_crit_off_success"),
          value = tostring(I.getState().crit_off_success ~= nil and I.getState().crit_off_success or I.DEFAULT_CRIT_THRESHOLD),
        },
        {
          key = "crit_def_success",
          label = I.l_get("ui_label_crit_def_success"),
          value = tostring(I.getState().crit_def_success ~= nil and I.getState().crit_def_success or I.DEFAULT_CRIT_THRESHOLD),
        },
        {
          key = "crit_off_failure_visual",
          label = I.l_get("ui_label_crit_off_failure_visual"),
          value = tostring(I.getState().crit_off_failure_visual ~= nil and I.getState().crit_off_failure_visual or 0),
        },
        {
          key = "crit_def_failure_visual",
          label = I.l_get("ui_label_crit_def_failure_visual"),
          value = tostring(I.getState().crit_def_failure_visual ~= nil and I.getState().crit_def_failure_visual or 0),
        },
        {
          key = "dodge_back_percent",
          label = I.l_get("ui_label_dodge_back_percent"),
          value = tostring(I.clamp_percent(I.getState().dodge_back_percent, I.DEFAULT_DODGE_BACK_PERCENT)),
        },
        {
          key = "movement_speed",
          label = I.l_get("ui_label_movement_speed"),
          value = tostring(Core.Movement.clamp_speed(I.getState().movement_speed, I.DEFAULT_MOVEMENT_SPEED)),
        },
        { key = "support_critical_failure", group = "support", label = I.l_get("spell_outcome_critical_failure"),
          value = Core.Support.format_range(supportRanges.critical_failure) },
        { key = "support_failure", group = "support", label = I.l_get("spell_outcome_failure"),
          value = Core.Support.format_range(supportRanges.failure) },
        { key = "support_success", group = "support", label = I.l_get("spell_outcome_success"),
          value = Core.Support.format_range(supportRanges.success) },
        { key = "support_critical_success", group = "support", label = I.l_get("spell_outcome_critical_success"),
          value = Core.Support.format_range(supportRanges.critical_success) },
        { key = "support_double_critical_success", group = "support", label = I.l_get("spell_rcc_optional"),
          value = Core.Support.format_range(supportRanges.double_critical_success) },
      },
      onArmorSelected = function(kind, applyValue)
        local defaults = Core.armor_settings(kind)
        applyValue("durability_current", defaults.durability_current)
        applyValue("durability_max", defaults.durability_max)
        applyValue("rda", defaults.rda)
        applyValue("rda_crit", defaults.rda_crit)
      end,
      onConfirm = function(values)
        local unconsciousAt = values.unconscious_at == nil and survivalSnapshot.unconscious_at or Core.parse_unconscious_at(values.unconscious_at)
        if unconsciousAt == nil then return false, I.l_get("vitality_threshold_invalid") end
        local beforeHP = I.getState().hit_points
        local ranges, supplied = {}, false
        for _, outcome in ipairs(Core.Support.OUTCOMES) do
          supplied = supplied or values["support_" .. outcome] ~= nil
          ranges[outcome] = Core.Support.parse_range(values["support_" .. outcome])
          if outcome == "double_critical_success" and tostring(values["support_" .. outcome] or ""):match("%S")
              and not ranges[outcome] then return false, I.l_get("support_ranges_invalid") end
        end
        if supplied then ranges = Core.Support.validate(ranges) else ranges = Core.Support.get(I.getState()) end
        if not ranges then return false, I.l_get("support_ranges_invalid") end
        local offValue, okOff = parse_crit_threshold(values.crit_off_success)
        local defValue, okDef = parse_crit_threshold(values.crit_def_success)
        local invalidOff = not okOff or (offValue ~= nil and (offValue < 40 or offValue > 100))
        local invalidDef = not okDef or (defValue ~= nil and (defValue < 40 or defValue > 100))
        if invalidOff or invalidDef then
          local messages, savedValues = {}, {}
          local state = I.getState()
          if invalidOff then
            messages[#messages + 1] = I.l_get("crit_success_threshold_invalid", I.l_get("ui_label_crit_off_success"))
            savedValues.crit_off_success = state.crit_off_success or I.DEFAULT_CRIT_THRESHOLD
          end
          if invalidDef then
            messages[#messages + 1] = I.l_get("crit_success_threshold_invalid", I.l_get("ui_label_crit_def_success"))
            savedValues.crit_def_success = state.crit_def_success or I.DEFAULT_CRIT_THRESHOLD
          end
          return false, table.concat(messages, "\n"), savedValues
        end

        local offFailureValue, okOffFailure = parse_crit_threshold(values.crit_off_failure_visual)
        if not okOffFailure then
          return false, I.l_get("crit_threshold_invalid", I.l_get("ui_label_crit_off_failure_visual"))
        end

        local defFailureValue, okDefFailure = parse_crit_threshold(values.crit_def_failure_visual)
        if not okDefFailure then
          return false, I.l_get("crit_threshold_invalid", I.l_get("ui_label_crit_def_failure_visual"))
        end

        local dodgeBackPercent = I.clamp_percent(values.dodge_back_percent, nil)
        if dodgeBackPercent == nil then
          return false, I.l_get("crit_threshold_invalid", I.l_get("ui_label_dodge_back_percent"))
        end

        local movementSpeedApplied = Core.Movement.clamp_speed(values.movement_speed, I.DEFAULT_MOVEMENT_SPEED)

        local hitPointsValue, okHitPoints = parse_hit_points_value(values.hit_points, Core.parse_unconscious_at(values.unconscious_at) or survivalSnapshot.unconscious_at)
        if not okHitPoints then
          return false, I.l_get("hit_points_invalid", I.l_get("ui_label_hit_points"))
        end

        local maxHitPointsApplied = values.max_hit_points == nil and maxHitPoints or tonumber(values.max_hit_points)
        if not maxHitPointsApplied or maxHitPointsApplied < 1 or maxHitPointsApplied >= math.huge
            or maxHitPointsApplied ~= math.floor(maxHitPointsApplied) then
          return false, I.l_get("hit_points_max_invalid")
        end
        local armorTypeApplied = I.normalize_armor_type(values.armor_type or armor.armor_type)
        local currentText = values.durability_current
        local _, _, wantsInfinite = I.parse_durability_input(currentText, nil, nil, durability == -1)
        local infinite = armorTypeApplied == "special" and wantsInfinite
        local current, okCurrent = parse_crit_threshold(currentText)
        local maximum, okMaximum = parse_crit_threshold(values.durability_max)
        maximum = maximum or armor.durability_max
        current = infinite and maximum or current or durability
        local invalidMaximum = armorTypeApplied == "nue" and maximum ~= 0 or armorTypeApplied ~= "nue" and maximum < 1
        if not okMaximum or invalidMaximum or not infinite and (not okCurrent or current < 0 or current > maximum) then
          return false, I.l_get("character_durability_invalid")
        end
        local rda, okRda = parse_crit_threshold(values.rda)
        local rdaCrit, okRdaCrit = parse_crit_threshold(values.rda_crit)
        if not okRda or not okRdaCrit then
          return false, I.l_get("crit_threshold_invalid", I.l_get(okRda and "ui_label_rda_crit" or "ui_label_rda"))
        end
        local settings = Core.armor_settings(armorTypeApplied, {
          durability_max = maximum, durability_infinite = infinite,
          rda = rda or armor.rda, rda_crit = rdaCrit or armor.rda_crit,
        })

        local offApplied = offValue ~= nil and offValue or I.DEFAULT_CRIT_THRESHOLD
        local defApplied = defValue ~= nil and defValue or I.DEFAULT_CRIT_THRESHOLD
        local offFailureApplied = offFailureValue ~= nil and offFailureValue or 0
        local defFailureApplied = defFailureValue ~= nil and defFailureValue or 0
        local hitPointsApplied = hitPointsValue ~= nil and hitPointsValue or I.DEFAULT_HIT_POINTS

        I.getState().crit_off_success = offApplied
        I.getState().crit_def_success = defApplied
        I.getState().crit_off_failure_visual = offFailureApplied
        I.getState().crit_def_failure_visual = defFailureApplied
        I.getState().dodge_back_percent = dodgeBackPercent
        I.getState().movement_speed = movementSpeedApplied
        Core.Support.set(I.getState(), ranges)
        I.getState().display_name = string.match(tostring(values.display_name or ""), "^%s*(.-)%s*$")
        local modifierBook = Core.Spells.get_list(I.getState())
        if maxHitPointsApplied == maxHitPoints and Core.Modifiers.total(modifierBook, "max_hit_points") == 0 then maxHitPointsApplied = math.max(maxHitPointsApplied, hitPointsApplied) end
        I.getState().unconscious_at = unconsciousAt
        I.getState().hit_points = math.min(hitPointsApplied, Core.Modifiers.maximum({ hit_points = hitPointsApplied }, modifierBook, maxHitPointsApplied))
        I.getState().profile_max_hit_points[I.getState().profile_index] = maxHitPointsApplied
        Core.set_player_armor(I.getState(), settings, current)

        if not I.getState().profile_crit_off_success then
          I.getState().profile_crit_off_success = {}
        end
        if not I.getState().profile_crit_def_success then
          I.getState().profile_crit_def_success = {}
        end
        if not I.getState().profile_crit_off_failure_visual then
          I.getState().profile_crit_off_failure_visual = {}
        end
        if not I.getState().profile_crit_def_failure_visual then
          I.getState().profile_crit_def_failure_visual = {}
        end
        if not I.getState().profile_dodge_back_percent then
          I.getState().profile_dodge_back_percent = {}
        end
        if not I.getState().profile_movement_speed then
          I.getState().profile_movement_speed = {}
        end

        I.getState().profile_crit_off_success[I.getState().profile_index] = offApplied
        I.getState().profile_crit_def_success[I.getState().profile_index] = defApplied
        I.getState().profile_crit_off_failure_visual[I.getState().profile_index] = offFailureApplied
        I.getState().profile_crit_def_failure_visual[I.getState().profile_index] = defFailureApplied
        I.getState().profile_dodge_back_percent[I.getState().profile_index] = dodgeBackPercent
        I.getState().profile_movement_speed[I.getState().profile_index] = movementSpeedApplied
        persist_survival_profile_state(I.getState().profile_index)
        if UI.UpdateActorVitality then UI.UpdateActorVitality(Core.Spells.get_list(I.getState()), beforeHP) end
        if UI.SyncPlayerDamageVisuals then UI.SyncPlayerDamageVisuals() end
        if UI.RefreshLocalBarrier then UI.RefreshLocalBarrier() end
        if UI.SendPlayerSurvivalSync and UI.GetSpellMJ then
          local mj = UI.GetSpellMJ()
          if mj then UI.SendPlayerSurvivalSync(mj) end
        end
        return true
      end,
    }
  end
  UI.OpenCritThresholdModal = function() return UI.OpenModule("Character") end

  -- Case à cocher du mode MJ
  UI.mjToggle = StdUi:Checkbox(UI.ControlStaging, I.l_get("ui_mj"))
  UI.mjToggle:SetPoint("TOPLEFT", UI.randReaderToggle, "BOTTOMLEFT", 0, -1)
  I.apply_checkbox_theme(UI.mjToggle)
  UI.mjToggle:SetChecked(I.getState().mj_enabled and true or false)
  UI.mjToggle.OnValueChanged = function(self, checked)
    I.getState().mj_enabled = checked and true or false
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
    UI.SendMJAnnounce(I.getState().mj_enabled)
    if UI.RefreshMJModule then UI.RefreshMJModule() end
    if UI.RefreshModuleVisibility then UI.RefreshModuleVisibility() end
    if UI.RefreshShell then UI.RefreshShell() end
  end

  UI.resolutionPrivateToggle = StdUi:Checkbox(UI.ControlStaging, I.l_get("ui_resolution_private"))
  UI.resolutionPrivateToggle:SetPoint("TOPLEFT", UI.mjToggle, "BOTTOMLEFT", 0, -1)
  I.apply_checkbox_theme(UI.resolutionPrivateToggle)
  UI.resolutionPrivateToggle:SetChecked((I.getState() and I.getState().resolution_private_print) and true or false)
  UI.resolutionPrivateToggle.OnValueChanged = function(self, checked)
    I.getState().resolution_private_print = checked and true or false
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  end

  UI.profileBar = CreateFrame("Frame", nil, UI.ProfileHost)
  UI.profileBar:SetAllPoints(UI.ProfileHost)
  local profileLayout = I.UI_LAYOUT.profile
  local rowHeight, rowInset = profileLayout.popupRowHeight, profileLayout.popupRowInset
  local rowStep = rowHeight + profileLayout.popupRowGap

  -- Déclarations anticipées utilisées par le menu et son bouton.
  local switch_profile
  local OpenProfileNameModal

  local profileDropdown = nil
  local profileDropdownOpen = false
  local profileActionMenu = nil
  local profileActionMenuOpen = false
  local profileMenuClickGuard = nil
  local CloseProfileActionMenu

  local function ensure_profile_menu_click_guard()
    if profileMenuClickGuard then
      return
    end

    profileMenuClickGuard = CreateFrame("Frame", nil, UIParent)
    profileMenuClickGuard:SetAllPoints(UIParent)
    profileMenuClickGuard:SetFrameStrata("TOOLTIP")
    profileMenuClickGuard:SetFrameLevel(499)
    profileMenuClickGuard:EnableMouse(true)
    profileMenuClickGuard:Hide()
  end

  -- Actions sur les profils
  UI.profileActionBtn = CreateFrame("Button", nil, UI.profileBar, "BackdropTemplate")
  UI.Widgets.Border(UI.profileActionBtn)
  UI.profileActionBtn:SetSize(26, 26)
  UI.profileActionBtn:SetPoint("LEFT", UI.profileBar, "LEFT", 294, 0)
  I.apply_profile_surface(UI.profileActionBtn)
  local actionBtnFs = UI.profileActionBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  actionBtnFs:SetPoint("CENTER", UI.profileActionBtn, "CENTER", 0, 0)
  actionBtnFs:SetText("+")
  UI.Theme:Color(actionBtnFs, "SetTextColor", "TEXT")

  -- Sélection du profil
  UI.profileDropBtn = CreateFrame("Button", nil, UI.profileBar, "BackdropTemplate")
  UI.Widgets.Border(UI.profileDropBtn)
  UI.profileDropBtn:SetSize(274, 26)
  UI.profileDropBtn:SetPoint("LEFT", UI.profileBar, "LEFT", 12, 0)
  I.apply_profile_surface(UI.profileDropBtn)
  UI.profileDropBtnNameFs = UI.profileDropBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  UI.profileDropBtnNameFs:SetPoint("LEFT", UI.profileDropBtn, "LEFT", I.UI_LAYOUT.profile.dropTextLeft, 0)
  UI.profileDropBtnNameFs:SetPoint("RIGHT", UI.profileDropBtn, "RIGHT", I.UI_LAYOUT.profile.dropTextRight, 0)
  UI.profileDropBtnNameFs:SetJustifyH("LEFT")
  UI.Theme:Color(UI.profileDropBtnNameFs, "SetTextColor", "TEXT")

  local profileDropArrowFs = UI.profileDropBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  profileDropArrowFs:SetPoint("RIGHT", UI.profileDropBtn, "RIGHT", I.UI_LAYOUT.profile.dropArrowRight, 0)
  profileDropArrowFs:SetText("v")
  UI.Theme:Color(profileDropArrowFs, "SetTextColor", "TEXT")

  UI.resetButton = UI.Widgets.NewButton(UI.profileBar, I.l_get("ui_reset"), 100)
  local function position_reset_button()
    local previous = UI.profileActionBtn:IsShown() and UI.profileActionBtn or UI.profileDropBtn
    UI.resetButton:SetPoint("LEFT", previous, "RIGHT", 8, 0)
  end
  UI.profileActionBtn:HookScript("OnShow", position_reset_button)
  UI.profileActionBtn:HookScript("OnHide", position_reset_button)
  position_reset_button()

  local function CloseProfileDropdown()
    if profileDropdown then profileDropdown:Hide() end
    profileDropdownOpen = false
    if profileMenuClickGuard and not profileActionMenuOpen then
      profileMenuClickGuard:Hide()
    end
    I.register_menu_close("profileDropdown")
  end

  local function OpenProfileDropdown()
    ensure_profile_menu_click_guard()

    local guard = profileMenuClickGuard
    if guard then
      guard:SetScript("OnMouseDown", function()
        CloseProfileDropdown()
        if profileActionMenuOpen and CloseProfileActionMenu then
          CloseProfileActionMenu()
        end
      end)
      guard:Show()
    end

    if not profileDropdown then
      profileDropdown = CreateFrame("Frame", "EasySanaluneProfileDrop", UIParent, "BackdropTemplate")
      profileDropdown:SetFrameStrata("TOOLTIP")
      profileDropdown:SetFrameLevel(500)
      profileDropdown:EnableMouse(true)
      profileDropdown:SetClampedToScreen(true)
      UI.Widgets.DialogSurface(profileDropdown)
    end

    local rows = profileDropdown.dropRows or {}
    profileDropdown.dropRows = rows
    local profiles = I.getState().profiles or {}
    local dropW = profileLayout.popupWidth
    for i, name in ipairs(profiles) do
      local selected = i == I.getState().profile_index
      local row = rows[i]
      if not row then
        row = UI.Widgets.MenuButton(profileDropdown, name, dropW - 2 * rowInset, rowHeight, selected)
        row:SetPoint("TOPLEFT", profileDropdown, "TOPLEFT", rowInset, -rowInset - (i - 1) * rowStep)
        row:SetScript("OnClick", function()
          switch_profile(i)
          CloseProfileDropdown()
        end)
        rows[i] = row
      else
        row:SetText(name)
        if row.selected ~= selected then UI.Widgets.Font(row.text, selected, 11) end
      end
      row.selected = selected
      row:Show()
    end
    for i = #profiles + 1, #rows do rows[i]:Hide() end

    local totalH = math.max(26, #profiles * rowStep - profileLayout.popupRowGap + 2 * rowInset)
    profileDropdown:SetSize(dropW, totalH)
    profileDropdown:ClearAllPoints()
    profileDropdown:SetPoint("TOPLEFT", UI.profileDropBtn, "BOTTOMLEFT", 0, I.UI_LAYOUT.profile.popupAnchorOffsetY)
    profileDropdown:Show()
    profileDropdownOpen = true
    I.register_menu_open("profileDropdown", profileDropdown)
  end

  CloseProfileActionMenu = function()
    if profileActionMenu then profileActionMenu:Hide() end
    profileActionMenuOpen = false
    if profileMenuClickGuard and not profileDropdownOpen then
      profileMenuClickGuard:Hide()
    end
    I.register_menu_close("profileAction")
  end

  local function OpenProfileActionMenu()
    ensure_profile_menu_click_guard()

    local guard = profileMenuClickGuard
    if guard then
      guard:SetScript("OnMouseDown", function()
        CloseProfileActionMenu()
        if profileDropdownOpen then
          CloseProfileDropdown()
        end
      end)
      guard:Show()
    end

    if not profileActionMenu then
      profileActionMenu = CreateFrame("Frame", "EasySanaluneProfileActionMenu", UIParent, "BackdropTemplate")
      profileActionMenu:SetFrameStrata("TOOLTIP")
      profileActionMenu:SetFrameLevel(500)
      profileActionMenu:EnableMouse(true)
      profileActionMenu:SetClampedToScreen(true)

      local actions = {
        { label = I.l_get("common_new"), callback = function()
          CloseProfileActionMenu()
          OpenProfileNameModal(I.l_get("ui_profile_modal_new_title"), "", function(name)
            table.insert(I.getState().profiles, name)
            if not I.getState().profile_buffs then I.getState().profile_buffs = {} end
            I.getState().profile_buffs[#I.getState().profiles] = {}
            if not I.getState().profile_crit_off_success then I.getState().profile_crit_off_success = {} end
            if not I.getState().profile_crit_def_success then I.getState().profile_crit_def_success = {} end
            if not I.getState().profile_crit_off_failure_visual then I.getState().profile_crit_off_failure_visual = {} end
            if not I.getState().profile_crit_def_failure_visual then I.getState().profile_crit_def_failure_visual = {} end
            if not I.getState().profile_dodge_back_percent then I.getState().profile_dodge_back_percent = {} end
            if not I.getState().profile_movement_speed then I.getState().profile_movement_speed = {} end
            ensure_profile_survival_tables()
            I.getState().profile_crit_off_success[#I.getState().profiles] = I.DEFAULT_CRIT_THRESHOLD
            I.getState().profile_crit_def_success[#I.getState().profiles] = I.DEFAULT_CRIT_THRESHOLD
            I.getState().profile_crit_off_failure_visual[#I.getState().profiles] = 0
            I.getState().profile_crit_def_failure_visual[#I.getState().profiles] = 0
            I.getState().profile_dodge_back_percent[#I.getState().profiles] = I.DEFAULT_DODGE_BACK_PERCENT
            I.getState().profile_movement_speed[#I.getState().profiles] = I.DEFAULT_MOVEMENT_SPEED
            I.getState().profile_hit_points[#I.getState().profiles] = I.DEFAULT_HIT_POINTS
            I.getState().profile_unconscious_at[#I.getState().profiles] = 0
            I.getState().profile_max_hit_points[#I.getState().profiles] = I.DEFAULT_HIT_POINTS
            I.getState().profile_armor_type[#I.getState().profiles] = I.DEFAULT_ARMOR_TYPE
            I.getState().profile_armor_heavy_penalty[#I.getState().profiles] = false
            Core.remember_original_armor(I.getState(), { armor_type = I.DEFAULT_ARMOR_TYPE }, #I.getState().profiles)
            I.getState().profile_durability_current[#I.getState().profiles] = I.DEFAULT_DURABILITY_MAX
            I.getState().profile_durability_max[#I.getState().profiles] = I.DEFAULT_DURABILITY_MAX
            I.getState().profile_durability_infinite[#I.getState().profiles] = false
            I.getState().profile_rda[#I.getState().profiles] = 0
            I.getState().profile_rda_crit[#I.getState().profiles] = 0
            switch_profile(#I.getState().profiles)
          end)
        end },
        { label = I.l_get("ui_profile_rename"), callback = function()
          CloseProfileActionMenu()
          local profiles = I.getState().profiles or {}
          local currentName = profiles[I.getState().profile_index] or ""
          OpenProfileNameModal(I.l_get("ui_profile_modal_rename_title"), currentName, function(name)
            I.getState().profiles[I.getState().profile_index] = name
            _G.EASY_SANALUNE_SAVED_STATE = I.getState()
            UI.update_profile_label()
          end)
        end },
        { label = I.l_get("common_delete"), callback = function()
          CloseProfileActionMenu()
          if I.getState().profile_index == 1 then
            I.l_print("profile_delete_base_forbidden")
            return
          end
          local state = I.getState()
          if UI.CancelActorIncantations then
            UI.CancelActorIncantations(Core.Spells.get_list(state), "spell_cast_context_changed")
          end
          Core.remove_current_profile(state)
          switch_profile(state.profile_index)
        end },
        { label = I.l_get("ui_profile_export"), callback = function()
          CloseProfileActionMenu()
          if UI.OpenExportModal then UI.OpenExportModal() end
        end },
        { label = I.l_get("common_import"), callback = function()
          CloseProfileActionMenu()
          if UI.OpenImportModal then UI.OpenImportModal() end
        end },
      }

      local menuWidth = profileLayout.popupMenuWidth
      profileActionMenu:SetSize(menuWidth, #actions * rowStep - profileLayout.popupRowGap + 2 * rowInset)
      UI.Widgets.DialogSurface(profileActionMenu)
      local yOff = -rowInset
      for _, action in ipairs(actions) do
        local btn = UI.Widgets.MenuButton(profileActionMenu, action.label, menuWidth - 2 * rowInset, rowHeight)
        btn:SetPoint("TOPLEFT", profileActionMenu, "TOPLEFT", rowInset, yOff)
        btn:SetScript("OnClick", action.callback)
        yOff = yOff - rowStep
      end
    end

    profileActionMenu:ClearAllPoints()
    profileActionMenu:SetPoint("TOPRIGHT", UI.profileActionBtn, "BOTTOMRIGHT", 0, I.UI_LAYOUT.profile.popupAnchorOffsetY)
    profileActionMenu:Show()
    profileActionMenuOpen = true
    I.register_menu_open("profileAction", profileActionMenu)
  end

  UI.profileDropBtn:SetScript("OnClick", function()
    if profileDropdownOpen and profileDropdown and profileDropdown:IsShown() then
      CloseProfileDropdown()
    else
      OpenProfileDropdown()
    end
  end)

  UI.profileActionBtn:SetScript("OnClick", function()
    if profileActionMenuOpen and profileActionMenu and profileActionMenu:IsShown() then
      CloseProfileActionMenu()
    else
      OpenProfileActionMenu()
    end
  end)

  UI.CloseProfileMenus = function()
    CloseProfileDropdown()
    CloseProfileActionMenu()
  end
  UI.MAIN_FRAME:HookScript("OnHide", UI.CloseProfileMenus)

  UI.profileControls = {
    UI.profileDropBtn,
    UI.profileActionBtn,
  }

  local function clone_chars(list)
    return I.deep_clone_chars(list)
  end

  local function default_chars()
    if _G.EasySanaluneStateLib and _G.EasySanaluneStateLib.DEF_STATE and _G.EasySanaluneStateLib.DEF_STATE.CHARS then
      return clone_chars(_G.EasySanaluneStateLib.DEF_STATE.CHARS)
    end
    return {}
  end

  local function ensure_profile_chars(index)
    if not I.getState().profile_chars then
      I.getState().profile_chars = {}
    end
    if not I.getState().profile_chars[index] then
      I.getState().profile_chars[index] = default_chars()
    end
  end

  local function ensure_profile_buffs(index)
    if not I.getState().profile_buffs then
      I.getState().profile_buffs = {}
    end
    if not I.getState().profile_buffs[index] then
      I.getState().profile_buffs[index] = {}
    end
  end

  local function ensure_profile_crit(index)
    if not I.getState().profile_crit_off_success then
      I.getState().profile_crit_off_success = {}
    end
    if not I.getState().profile_crit_def_success then
      I.getState().profile_crit_def_success = {}
    end
    if not I.getState().profile_crit_off_failure_visual then
      I.getState().profile_crit_off_failure_visual = {}
    end
    if not I.getState().profile_crit_def_failure_visual then
      I.getState().profile_crit_def_failure_visual = {}
    end
    if not I.getState().profile_dodge_back_percent then
      I.getState().profile_dodge_back_percent = {}
    end
    if not I.getState().profile_movement_speed then
      I.getState().profile_movement_speed = {}
    end
    ensure_profile_survival_tables()

    if I.getState().profile_crit_off_success[index] == nil then
      I.getState().profile_crit_off_success[index] = I.DEFAULT_CRIT_THRESHOLD
    end
    if I.getState().profile_crit_def_success[index] == nil then
      I.getState().profile_crit_def_success[index] = I.DEFAULT_CRIT_THRESHOLD
    end
    if I.getState().profile_crit_off_failure_visual[index] == nil then
      I.getState().profile_crit_off_failure_visual[index] = 0
    end
    if I.getState().profile_crit_def_failure_visual[index] == nil then
      I.getState().profile_crit_def_failure_visual[index] = 0
    end
    if I.getState().profile_dodge_back_percent[index] == nil then
      I.getState().profile_dodge_back_percent[index] = I.DEFAULT_DODGE_BACK_PERCENT
    end
    if I.getState().profile_movement_speed[index] == nil then
      I.getState().profile_movement_speed[index] = I.DEFAULT_MOVEMENT_SPEED
    end
    if I.getState().profile_hit_points[index] == nil then
      I.getState().profile_hit_points[index] = I.DEFAULT_HIT_POINTS
    end
    if I.getState().profile_armor_type[index] == nil or tostring(I.getState().profile_armor_type[index]) == "" then
      I.getState().profile_armor_type[index] = I.DEFAULT_ARMOR_TYPE
    end
    if I.getState().profile_durability_current[index] == nil then
      I.getState().profile_durability_current[index] = I.DEFAULT_DURABILITY_MAX
    end
    if I.getState().profile_durability_max[index] == nil then
      I.getState().profile_durability_max[index] = I.DEFAULT_DURABILITY_MAX
    end
    if I.getState().profile_durability_infinite[index] == nil then
      I.getState().profile_durability_infinite[index] = false
    end
    if I.getState().profile_rda[index] == nil then
      I.getState().profile_rda[index] = 0
    end
    if I.getState().profile_rda_crit[index] == nil then
      I.getState().profile_rda_crit[index] = 0
    end
  end

  switch_profile = function(index)
    if index ~= I.getState().profile_index and UI.CancelActorIncantations then
      UI.CancelActorIncantations(Core.Spells.get_list(I.getState()), "spell_cast_context_changed")
    end
    I.getState().profile_index = index
    ensure_profile_chars(index)
    ensure_profile_buffs(index)
    Core.Spells.get_list(I.getState(), index)
    Core.Support.get(I.getState(), index)
    ensure_profile_crit(index)
    I.getState().CHARS = I.getState().profile_chars[index]
    I.getState().buffs = I.getState().profile_buffs[index]
    I.getState().crit_off_success = I.getState().profile_crit_off_success[index]
    I.getState().crit_def_success = I.getState().profile_crit_def_success[index]
    I.getState().crit_off_failure_visual = I.getState().profile_crit_off_failure_visual[index]
    I.getState().crit_def_failure_visual = I.getState().profile_crit_def_failure_visual[index]
    I.getState().dodge_back_percent = I.getState().profile_dodge_back_percent[index]
    I.getState().movement_speed = I.getState().profile_movement_speed[index]
    I.getState().hit_points = I.getState().profile_hit_points[index]
    I.getState().unconscious_at = I.getState().profile_unconscious_at[index] or 0
    I.getState().armor_type = I.getState().profile_armor_type[index]
    I.getState().armor_heavy_penalty = I.getState().profile_armor_heavy_penalty[index] == true
    I.getState().durability_current = I.getState().profile_durability_current[index]
    I.getState().durability_max = I.getState().profile_durability_max[index]
    I.getState().durability_infinite = I.getState().profile_durability_infinite[index] and true or false
    I.getState().rda = I.getState().profile_rda[index]
    I.getState().rda_crit = I.getState().profile_rda_crit[index]
    I.normalize_survival_data(I.getState())
    persist_survival_profile_state(index)
    I.normalize_chars(I.getState().CHARS)
    if UI.RefreshMovementBudget then UI.RefreshMovementBudget() end
    if UI.ShowSpellSavePrompt then UI.ShowSpellSavePrompt() end
    if UI.RefreshResourceUI then UI.RefreshResourceUI() end
    if UI.RefreshLocalBarrier then UI.RefreshLocalBarrier() end
    if UI.SyncVitality then UI.SyncVitality() end
    if UI.SyncTactics then UI.SyncTactics() end
    if UI.SyncStatuses then UI.SyncStatuses() end
    if UI.SyncSpellTiming then UI.SyncSpellTiming(UI.GetCombatState()) end
    UI.update_profile_label()
    UI.REFRESH()
    if UI.activeModule and UI.activeModule ~= "Rands" then UI.SwitchModule(UI.activeModule) end
  end

  UI.switch_profile = switch_profile

  local function reset_current_profile()
    local oldBook = Core.Spells.get_list(I.getState())
    if UI.CancelActorIncantations then UI.CancelActorIncantations(oldBook, "spell_cast_context_changed") end
    I.getState().profile_spells[I.getState().profile_index] = {}
    Core.Support.set(I.getState(), Core.Support.DEFAULT_RANGES)
    I.getState().CHARS = default_chars()
    I.normalize_chars(I.getState().CHARS)
    if not I.getState().profile_chars then
      I.getState().profile_chars = {}
    end
    I.getState().profile_chars[I.getState().profile_index] = I.getState().CHARS
    if not I.getState().profile_buffs then
      I.getState().profile_buffs = {}
    end
    I.getState().profile_buffs[I.getState().profile_index] = {}
    I.getState().buffs = I.getState().profile_buffs[I.getState().profile_index]
    if not I.getState().profile_crit_off_success then
      I.getState().profile_crit_off_success = {}
    end
    if not I.getState().profile_crit_def_success then
      I.getState().profile_crit_def_success = {}
    end
    if not I.getState().profile_crit_off_failure_visual then
      I.getState().profile_crit_off_failure_visual = {}
    end
    if not I.getState().profile_crit_def_failure_visual then
      I.getState().profile_crit_def_failure_visual = {}
    end
    if not I.getState().profile_dodge_back_percent then
      I.getState().profile_dodge_back_percent = {}
    end
    if not I.getState().profile_movement_speed then
      I.getState().profile_movement_speed = {}
    end
    ensure_profile_survival_tables()
    I.getState().profile_crit_off_success[I.getState().profile_index] = I.DEFAULT_CRIT_THRESHOLD
    I.getState().profile_crit_def_success[I.getState().profile_index] = I.DEFAULT_CRIT_THRESHOLD
    I.getState().profile_crit_off_failure_visual[I.getState().profile_index] = 0
    I.getState().profile_crit_def_failure_visual[I.getState().profile_index] = 0
    I.getState().profile_dodge_back_percent[I.getState().profile_index] = I.DEFAULT_DODGE_BACK_PERCENT
    I.getState().profile_movement_speed[I.getState().profile_index] = I.DEFAULT_MOVEMENT_SPEED
    I.getState().profile_hit_points[I.getState().profile_index] = I.DEFAULT_HIT_POINTS
    I.getState().profile_unconscious_at[I.getState().profile_index] = 0
    I.getState().profile_max_hit_points[I.getState().profile_index] = I.DEFAULT_HIT_POINTS
    I.getState().profile_armor_type[I.getState().profile_index] = I.DEFAULT_ARMOR_TYPE
    I.getState().profile_armor_heavy_penalty[I.getState().profile_index] = false
    I.getState().profile_durability_current[I.getState().profile_index] = I.DEFAULT_DURABILITY_MAX
    I.getState().profile_durability_max[I.getState().profile_index] = I.DEFAULT_DURABILITY_MAX
    I.getState().profile_durability_infinite[I.getState().profile_index] = false
    I.getState().profile_rda[I.getState().profile_index] = 0
    I.getState().profile_rda_crit[I.getState().profile_index] = 0
    I.getState().crit_off_success = I.DEFAULT_CRIT_THRESHOLD
    I.getState().crit_def_success = I.DEFAULT_CRIT_THRESHOLD
    I.getState().crit_off_failure_visual = 0
    I.getState().crit_def_failure_visual = 0
    I.getState().dodge_back_percent = I.DEFAULT_DODGE_BACK_PERCENT
    I.getState().movement_speed = I.DEFAULT_MOVEMENT_SPEED
    I.getState().hit_points = I.DEFAULT_HIT_POINTS
    I.getState().unconscious_at = 0
    I.getState().armor_type = I.DEFAULT_ARMOR_TYPE
    I.getState().armor_heavy_penalty = false
    Core.remember_original_armor(I.getState(), { armor_type = I.DEFAULT_ARMOR_TYPE })
    I.getState().durability_current = I.DEFAULT_DURABILITY_MAX
    I.getState().durability_max = I.DEFAULT_DURABILITY_MAX
    I.getState().durability_infinite = false
    I.getState().rda = 0
    I.getState().rda_crit = 0
    persist_survival_profile_state(I.getState().profile_index)
    if UI.SyncVitality then UI.SyncVitality() end
    if UI.SyncTactics then UI.SyncTactics() end
    if UI.SyncStatuses then UI.SyncStatuses() end
    if UI.SyncSpellTiming then UI.SyncSpellTiming(UI.GetCombatState()) end
    if UI.ReloadCharacterSheet then UI.ReloadCharacterSheet() end
    UI.REFRESH()
  end

  local function tables_equal(a, b)
    if a == b then
      return true
    end
    if type(a) ~= type(b) then
      return false
    end
    if type(a) ~= "table" then
      return false
    end

    for k, v in pairs(a) do
      if not tables_equal(v, b[k]) then
        return false
      end
    end
    for k in pairs(b) do
      if a[k] == nil then
        return false
      end
    end
    return true
  end

  local function has_current_profile_data_to_reset()
    local index = I.getState().profile_index

    local chars = nil
    if type(I.getState().profile_chars) == "table" then
      chars = I.getState().profile_chars[index]
    end
    if type(chars) ~= "table" then
      chars = I.getState().CHARS or {}
    end

    local defaultChars = default_chars()
    local charsChanged = not tables_equal(I.deep_clone_chars(chars), defaultChars)

    local critOff = I.getState().crit_off_success
    if type(I.getState().profile_crit_off_success) == "table" and I.getState().profile_crit_off_success[index] ~= nil then
      critOff = I.getState().profile_crit_off_success[index]
    end
    local critDef = I.getState().crit_def_success
    if type(I.getState().profile_crit_def_success) == "table" and I.getState().profile_crit_def_success[index] ~= nil then
      critDef = I.getState().profile_crit_def_success[index]
    end
    local critOffFailure = I.getState().crit_off_failure_visual
    if type(I.getState().profile_crit_off_failure_visual) == "table" and I.getState().profile_crit_off_failure_visual[index] ~= nil then
      critOffFailure = I.getState().profile_crit_off_failure_visual[index]
    end
    local critDefFailure = I.getState().crit_def_failure_visual
    if type(I.getState().profile_crit_def_failure_visual) == "table" and I.getState().profile_crit_def_failure_visual[index] ~= nil then
      critDefFailure = I.getState().profile_crit_def_failure_visual[index]
    end
    local dodgeBackPercent = I.getState().dodge_back_percent
    if type(I.getState().profile_dodge_back_percent) == "table" and I.getState().profile_dodge_back_percent[index] ~= nil then
      dodgeBackPercent = I.getState().profile_dodge_back_percent[index]
    end
    local originalArmor = Core.get_original_armor(I.getState(), index)
    local survivalSnapshot = I.get_survival_snapshot({
      originalPlayerArmor = originalArmor,
      hit_points = type(I.getState().profile_hit_points) == "table" and I.getState().profile_hit_points[index] or I.getState().hit_points,
      unconscious_at = I.getState().profile_unconscious_at[index] or 0,
      armor_heavy_penalty = I.getState().profile_armor_heavy_penalty[index],
      armor_type = type(I.getState().profile_armor_type) == "table" and I.getState().profile_armor_type[index] or I.getState().armor_type,
      durability_current = type(I.getState().profile_durability_current) == "table" and I.getState().profile_durability_current[index] or I.getState().durability_current,
      durability_max = type(I.getState().profile_durability_max) == "table" and I.getState().profile_durability_max[index] or I.getState().durability_max,
      durability_infinite = type(I.getState().profile_durability_infinite) == "table" and I.getState().profile_durability_infinite[index] or I.getState().durability_infinite,
      rda = type(I.getState().profile_rda) == "table" and I.getState().profile_rda[index] or I.getState().rda,
      rda_crit = type(I.getState().profile_rda_crit) == "table" and I.getState().profile_rda_crit[index] or I.getState().rda_crit,
    })

    local ficheChanged = (tonumber(critOff) or I.DEFAULT_CRIT_THRESHOLD) ~= I.DEFAULT_CRIT_THRESHOLD
      or Core.Movement.clamp_speed(I.getState().profile_movement_speed and I.getState().profile_movement_speed[index]
        or I.getState().movement_speed, I.DEFAULT_MOVEMENT_SPEED) ~= I.DEFAULT_MOVEMENT_SPEED
      or (tonumber(critDef) or I.DEFAULT_CRIT_THRESHOLD) ~= I.DEFAULT_CRIT_THRESHOLD
      or (tonumber(critOffFailure) or 0) ~= 0
      or (tonumber(critDefFailure) or 0) ~= 0
      or (tonumber(dodgeBackPercent) or I.DEFAULT_DODGE_BACK_PERCENT) ~= I.DEFAULT_DODGE_BACK_PERCENT
      or (tonumber(survivalSnapshot.hit_points) or I.DEFAULT_HIT_POINTS) ~= I.DEFAULT_HIT_POINTS
      or survivalSnapshot.unconscious_at ~= 0
      or Core.normalize_max_hit_points(I.getState().profile_max_hit_points[index], survivalSnapshot.hit_points) ~= I.DEFAULT_HIT_POINTS
      or I.normalize_armor_type(survivalSnapshot.armor_type) ~= I.DEFAULT_ARMOR_TYPE
      or (survivalSnapshot.durability_infinite and true or false)
      or (tonumber(survivalSnapshot.durability_current) or I.DEFAULT_DURABILITY_MAX) ~= I.DEFAULT_DURABILITY_MAX
      or (tonumber(survivalSnapshot.durability_max) or I.DEFAULT_DURABILITY_MAX) ~= I.DEFAULT_DURABILITY_MAX
      or (tonumber(survivalSnapshot.rda) or 0) ~= 0
      or (tonumber(survivalSnapshot.rda_crit) or 0) ~= 0
      or originalArmor.armor_type ~= I.DEFAULT_ARMOR_TYPE
      or originalArmor.rda ~= 0 or originalArmor.rda_crit ~= 0
      or Core.has_heavy_armor_penalty(survivalSnapshot)

    local supportChanged = Core.Support.serialize(Core.Support.get(I.getState(), index)) ~= Core.Support.serialize(Core.Support.DEFAULT_RANGES)
    local defenses = Core.Damage.profile_defenses(I.getState(), index)
    local protectionsChanged = defenses.debuffRank ~= nil or Core.Damage.encode_defenses(defenses) ~= nil
    local buffs = I.getState().profile_buffs and I.getState().profile_buffs[index] or I.getState().buffs
    return charsChanged or ficheChanged or supportChanged or protectionsChanged
      or Core.has_buff_entries(buffs) or Core.Spells.has_spell_changes(I.getState(), index)
  end

  local function update_main_reset_button()
    UI.resetButton:SetEnabled(has_current_profile_data_to_reset())
  end
  UI.update_reset_button_visibility = update_main_reset_button

  -- Saisie du nom du profil
  local profileNameModal = nil
  local profileNameModalCallback = nil

  OpenProfileNameModal = function(title, defaultText, callback)
    if not profileNameModal then
      profileNameModal = I.create_themed_draggable_modal(
        "EasySanaluneProfileNameModal",
        280,
        100,
        600,
        "profile_name_modal",
        false
      )

      profileNameModal.titleFs = profileNameModal:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
      profileNameModal.titleFs:SetPoint("TOP", profileNameModal, "TOP", 0, -10)
      I.style_font_string(profileNameModal.titleFs, true)

      profileNameModal.eb = StdUi:SimpleEditBox(profileNameModal, 240, 22, "")
      profileNameModal.eb:SetPoint("TOP", profileNameModal.titleFs, "BOTTOM", 0, -8)
      I.apply_editbox_theme(profileNameModal.eb)

      profileNameModal.btnOk = StdUi:Button(profileNameModal, 80, 22, I.l_get("common_confirm"))
      profileNameModal.btnOk:SetPoint("BOTTOMRIGHT", profileNameModal, "BOTTOMRIGHT", -12, 10)
      I.apply_button_theme(profileNameModal.btnOk, true)

      profileNameModal.btnCancel = StdUi:Button(profileNameModal, 70, 22, I.l_get("common_cancel"))
      profileNameModal.btnCancel:SetPoint("RIGHT", profileNameModal.btnOk, "LEFT", -6, 0)
      I.apply_button_theme(profileNameModal.btnCancel)

      profileNameModal.btnOk:SetScript("OnClick", function()
        local name = tostring(profileNameModal.eb:GetText() or "")
        name = name:match("^%s*(.-)%s*$")
        if name ~= "" and profileNameModalCallback then
          profileNameModalCallback(name)
        end
        profileNameModal:Hide()
        I.register_menu_close('profileNameModal')
        profileNameModalCallback = nil
      end)
      profileNameModal.btnCancel:SetScript("OnClick", function()
        profileNameModal:Hide()
        I.register_menu_close('profileNameModal')
        profileNameModalCallback = nil
      end)
      profileNameModal:HookScript("OnHide", function()
        I.register_menu_close('profileNameModal')
        profileNameModalCallback = nil
      end)
    end

    profileNameModal.titleFs:SetText(title)
    profileNameModal.eb:SetText(defaultText or "")
    profileNameModal.eb:SetFocus()
    profileNameModalCallback = callback
    I.apply_modal_position(profileNameModal, "profile_name_modal")
    profileNameModal:Show()
    I.register_menu_open('profileNameModal', profileNameModal)
  end

  UI.update_profile_label = function()
    local profiles = I.getState().profiles or {}
    local name = profiles[I.getState().profile_index] or I.l_get("ui_profile_default_name")
    UI.profileDropBtnNameFs:SetText(I.l_get("ui_profile_label") .. " " .. name)
  end

  UI.resetButton:SetScript("OnClick", function()
    if not has_current_profile_data_to_reset() then
      I.l_print("ui_reset_nothing")
      return
    end

    StaticPopupDialogs["EASYSANALUNE_RESET_PROFILE"] = {
      text = I.l_get("ui_reset_profile_popup_text"),
      button1 = I.l_get("ui_reset_profile_popup_confirm"),
      button2 = I.l_get("common_cancel"),
      OnAccept = function()
        reset_current_profile()
      end,
      timeout = 0,
      whileDead = true,
      hideOnEscape = false,
      preferredIndex = 3,
    }
    UI.Widgets.ShowConfirmation("EASYSANALUNE_RESET_PROFILE")
  end)

  update_main_reset_button()

  UI.update_profile_label()
  UI.set_profile_mode(I.getState().profile_mode)

  UI.SettingsControls = {
    UI.raidToggle, UI.issueWhisperToggle, UI.randReaderToggle,
    UI.mjToggle, UI.resolutionPrivateToggle,
  }
  UI.RebuildRandList()
  return UI.BODY
end
