-- Import et export des profils, avec reprise des noms et des catégories des anciennes fiches.

local UI = _G.EasySanaluneUI
local I = UI._internals
local Core = _G.EasySanaluneCore

function UI.SerializeProfile()
  if Core.MJ and Core.MJ.serialize_profile then
    return Core.MJ.serialize_profile(I.getState())
  end
  return ""
end

function UI.DeserializeProfile(text)
  if Core.MJ and Core.MJ.deserialize_profile then
    return Core.MJ.deserialize_profile(text)
  end
  return nil
end

local function trim_profile_import_text(value)
  local raw = tostring(value or "")
  raw = string.gsub(raw, "^%s+", "")
  raw = string.gsub(raw, "%s+$", "")
  return raw
end

local function normalize_profile_import_name(value)
  local raw = trim_profile_import_text(value)
  if Core and Core.Text and Core.Text.normalize_name then
    return Core.Text.normalize_name(raw)
  end
  raw = string.lower(raw)
  raw = string.gsub(raw, "[éèêë]", "e")
  raw = string.gsub(raw, "[àâä]", "a")
  raw = string.gsub(raw, "[îï]", "i")
  raw = string.gsub(raw, "[ôö]", "o")
  raw = string.gsub(raw, "[ùûü]", "u")
  raw = string.gsub(raw, "[^%w%s]", "")
  raw = string.gsub(raw, "%s+", " ")
  raw = string.gsub(raw, "^%s+", "")
  raw = string.gsub(raw, "%s+$", "")
  return raw
end

local function make_unique_import_profile_name(baseName)
  local candidate = trim_profile_import_text(baseName)
  if candidate == "" then
    candidate = I.l_get("ui_import_default_name")
  end

  local normalizedCandidate = normalize_profile_import_name(candidate)
  local profiles = I.getState() and I.getState().profiles or {}
  local exists = false
  for i = 1, #profiles do
    if normalize_profile_import_name(profiles[i]) == normalizedCandidate then
      exists = true
      break
    end
  end
  if not exists then
    return candidate
  end

  local suffix = 2
  while true do
    local nextCandidate = string.format("%s (%d)", candidate, suffix)
    local found = false
    for i = 1, #profiles do
      if normalize_profile_import_name(profiles[i]) == normalize_profile_import_name(nextCandidate) then
        found = true
        break
      end
    end
    if not found then
      return nextCandidate
    end
    suffix = suffix + 1
  end
end

local function build_imported_profile_chars(parsed)
  if type(parsed and parsed.chars) == "table" and #parsed.chars > 0 then
    local structuredChars = I.deep_clone_chars(parsed.chars)
    if type(structuredChars) ~= "table" then
      structuredChars = {}
    end
    I.normalize_chars(structuredChars)
    return structuredChars
  end

  local chars = I.deep_clone_chars(_G.EasySanaluneStateLib and _G.EasySanaluneStateLib.DEF_STATE and _G.EasySanaluneStateLib.DEF_STATE.CHARS or {})
  if type(chars) ~= "table" then
    chars = {}
  end

  local basicSection = nil
  for i = 1, #chars do
    local entry = chars[i]
    if entry and entry.type == "section" and entry.is_fixed then
      basicSection = entry
      break
    end
  end
  if not basicSection then
    basicSection = {
      type = "section",
      name = "Fiche basique",
      is_fixed = true,
      expanded = true,
      items = {},
    }
    table.insert(chars, 1, basicSection)
  end
  if type(basicSection.items) ~= "table" then
    basicSection.items = {}
  end

  local basicByName = {}
  for i = 1, #basicSection.items do
    local item = basicSection.items[i]
    if item then
      basicByName[normalize_profile_import_name(item.name)] = item
    end
  end

  for i = 1, #(parsed and parsed.rands or {}) do
    local imported = parsed.rands[i]
    local randName = trim_profile_import_text(imported and imported.name or "")
    local randCommand = trim_profile_import_text(imported and imported.command or "")
    if randName ~= "" then
      if randCommand == "" then
        randCommand = "1-100"
      end

      local existing = basicByName[normalize_profile_import_name(randName)]
      if existing then
        existing.name = randName
        existing.info = randCommand
        existing.command = randCommand
      else
        chars[#chars + 1] = {
          type = "rand",
          name = randName,
          info = randCommand,
          command = randCommand,
          is_default = false,
        }
      end
    end
  end

  I.normalize_chars(chars)
  return chars
end

local function build_imported_profile_buffs(parsed)
  local importedBuffs = parsed and parsed.buffs or nil
  if type(importedBuffs) ~= "table" then
    return {}
  end

  local result = {}
  for i = 1, #importedBuffs do
    local section = importedBuffs[i]
    if type(section) == "table" and section.type == "section" then
      local clonedSection = {
        type = "section",
        name = trim_profile_import_text(section.name),
        is_fixed = section.is_fixed and true or false,
        expanded = section.expanded ~= false,
        items = {},
      }
      if clonedSection.name == "" then
        clonedSection.name = clonedSection.is_fixed and "Buffs" or ("Categorie " .. tostring(i))
      end

      local items = type(section.items) == "table" and section.items or {}
      for j = 1, #items do
        local entry = items[j]
        if type(entry) == "table" and entry.type ~= "section" then
          local clonedEntry = {
            title = trim_profile_import_text(entry.title),
            stat = trim_profile_import_text(entry.stat),
            value = tonumber(entry.value) or 0,
            active = entry.active ~= false,
          }

          if type(entry.stats) == "table" and #entry.stats > 0 then
            clonedEntry.stats = {}
            for k = 1, #entry.stats do
              local statKey = trim_profile_import_text(entry.stats[k])
              if statKey ~= "" then
                clonedEntry.stats[#clonedEntry.stats + 1] = statKey
              end
            end
          end

          if type(entry.values) == "table" then
            clonedEntry.values = {}
            for key, value in pairs(entry.values) do
              local statKey = trim_profile_import_text(key)
              if statKey ~= "" then
                clonedEntry.values[statKey] = tonumber(value) or 0
              end
            end
            if next(clonedEntry.values) == nil then
              clonedEntry.values = nil
            end
          end

          clonedSection.items[#clonedSection.items + 1] = clonedEntry
        end
      end

      result[#result + 1] = clonedSection
    end
  end

  return result
end

function UI.ImportProfileFromSerializedText(text)
  local parsed = UI.DeserializeProfile(text)
  if not parsed then
    I.l_print("ui_import_invalid")
    return false
  end

  if type(I.getState().profiles) ~= "table" or #I.getState().profiles == 0 then
    I.getState().profiles = { UnitName("player") or I.l_get("ui_profile_default_name") }
  end
  if type(I.getState().profile_chars) ~= "table" then
    I.getState().profile_chars = {}
  end
  if type(I.getState().profile_buffs) ~= "table" then
    I.getState().profile_buffs = {}
  end
  if type(I.getState().profile_crit_off_success) ~= "table" then
    I.getState().profile_crit_off_success = {}
  end
  if type(I.getState().profile_crit_def_success) ~= "table" then
    I.getState().profile_crit_def_success = {}
  end
  if type(I.getState().profile_crit_off_failure_visual) ~= "table" then
    I.getState().profile_crit_off_failure_visual = {}
  end
  if type(I.getState().profile_crit_def_failure_visual) ~= "table" then
    I.getState().profile_crit_def_failure_visual = {}
  end
  if type(I.getState().profile_dodge_back_percent) ~= "table" then
    I.getState().profile_dodge_back_percent = {}
  end
  if type(I.getState().profile_movement_speed) ~= "table" then
    I.getState().profile_movement_speed = {}
  end
  if type(I.getState().profile_hit_points) ~= "table" then
    I.getState().profile_hit_points = {}
  end
  if type(I.getState().profile_max_hit_points) ~= "table" then I.getState().profile_max_hit_points = {} end
  if type(I.getState().profile_armor_type) ~= "table" then
    I.getState().profile_armor_type = {}
  end
  if type(I.getState().profile_armor_heavy_penalty) ~= "table" then I.getState().profile_armor_heavy_penalty = {} end
  if type(I.getState().profile_durability_current) ~= "table" then
    I.getState().profile_durability_current = {}
  end
  if type(I.getState().profile_durability_max) ~= "table" then
    I.getState().profile_durability_max = {}
  end
  if type(I.getState().profile_durability_infinite) ~= "table" then
    I.getState().profile_durability_infinite = {}
  end
  if type(I.getState().profile_rda) ~= "table" then
    I.getState().profile_rda = {}
  end
  if type(I.getState().profile_rda_crit) ~= "table" then
    I.getState().profile_rda_crit = {}
  end

  local profileName = make_unique_import_profile_name(parsed.profileName)
  local newIndex = #I.getState().profiles + 1
  I.getState().profiles[newIndex] = profileName
  I.getState().profile_chars[newIndex] = build_imported_profile_chars(parsed)
  I.getState().profile_buffs[newIndex] = build_imported_profile_buffs(parsed)
  Core.Spells.get_list(I.getState(), newIndex)
  I.getState().profile_spells[newIndex] = Core.Spells.copy_list(parsed.spells)
  I.getState().profile_spells[newIndex].levelPassives = parsed.levelPassives
  I.getState().profile_spells[newIndex].damageDefenses = parsed.damageDefenses
  I.getState().profile_spells[newIndex].resources = Core.Resources.copy_list(parsed.resources)
  I.getState().profile_spells[newIndex].baseAttacksAdded = parsed.baseAttacksAdded
  Core.Support.set(I.getState(), parsed.supportRanges or Core.Support.DEFAULT_RANGES, newIndex)
  I.getState().profile_crit_off_success[newIndex] = tonumber(parsed.critOff) or I.DEFAULT_CRIT_THRESHOLD
  I.getState().profile_crit_def_success[newIndex] = tonumber(parsed.critDef) or I.DEFAULT_CRIT_THRESHOLD
  I.getState().profile_crit_off_failure_visual[newIndex] = tonumber(parsed.critOffFailureVisual) or 0
  I.getState().profile_crit_def_failure_visual[newIndex] = tonumber(parsed.critDefFailureVisual) or 0
  I.getState().profile_dodge_back_percent[newIndex] = I.clamp_percent(parsed.dodgeBackPercent, I.DEFAULT_DODGE_BACK_PERCENT)
  I.getState().profile_movement_speed[newIndex] = Core.Movement.clamp_speed(parsed.movementSpeed, I.DEFAULT_MOVEMENT_SPEED)
  I.getState().profile_hit_points[newIndex] = tonumber(parsed.hitPoints) or I.DEFAULT_HIT_POINTS
  if type(I.getState().profile_unconscious_at) ~= "table" then I.getState().profile_unconscious_at = {} end
  I.getState().profile_unconscious_at[newIndex] = Core.parse_unconscious_at(parsed.unconsciousAt) or 0
  I.getState().profile_max_hit_points[newIndex] = Core.normalize_max_hit_points(parsed.maxHitPoints, parsed.hitPoints)
  I.getState().profile_armor_type[newIndex] = I.normalize_armor_type(parsed.armorType)
  I.getState().profile_armor_heavy_penalty[newIndex] = parsed.armorHeavyPenalty == true
  I.getState().profile_durability_current[newIndex] = tonumber(parsed.durabilityCurrent) or I.DEFAULT_DURABILITY_MAX
  I.getState().profile_durability_max[newIndex] = tonumber(parsed.durabilityMax) or I.DEFAULT_DURABILITY_MAX
  I.getState().profile_durability_infinite[newIndex] = parsed.durabilityInfinite and true or false
  I.getState().profile_rda[newIndex] = tonumber(parsed.rda) or 0
  I.getState().profile_rda_crit[newIndex] = tonumber(parsed.rdaCrit) or 0
  if type(parsed.originalArmor) == "table" and parsed.originalArmor.armor_type then
    Core.remember_original_armor(I.getState(), parsed.originalArmor, newIndex)
  else
    Core.get_original_armor(I.getState(), newIndex)
  end

  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  if UI.switch_profile then
    UI.switch_profile(newIndex)
  else
    I.getState().profile_index = newIndex
    I.getState().CHARS = I.getState().profile_chars[newIndex]
    I.getState().buffs = I.getState().profile_buffs[newIndex]
    I.getState().crit_off_success = I.getState().profile_crit_off_success[newIndex]
    I.getState().crit_def_success = I.getState().profile_crit_def_success[newIndex]
    I.getState().crit_off_failure_visual = I.getState().profile_crit_off_failure_visual[newIndex]
    I.getState().crit_def_failure_visual = I.getState().profile_crit_def_failure_visual[newIndex]
    I.getState().dodge_back_percent = I.getState().profile_dodge_back_percent[newIndex]
    I.getState().movement_speed = I.getState().profile_movement_speed[newIndex]
    I.getState().hit_points = I.getState().profile_hit_points[newIndex]
    I.getState().unconscious_at = I.getState().profile_unconscious_at[newIndex]
    I.getState().armor_type = I.getState().profile_armor_type[newIndex]
    I.getState().armor_heavy_penalty = I.getState().profile_armor_heavy_penalty[newIndex]
    I.getState().durability_current = I.getState().profile_durability_current[newIndex]
    I.getState().durability_max = I.getState().profile_durability_max[newIndex]
    I.getState().durability_infinite = I.getState().profile_durability_infinite[newIndex] and true or false
    I.getState().rda = I.getState().profile_rda[newIndex]
    I.getState().rda_crit = I.getState().profile_rda_crit[newIndex]
    I.normalize_survival_data(I.getState())
    I.normalize_chars(I.getState().CHARS)
    if UI.update_profile_label then
      UI.update_profile_label()
    end
    if UI.REFRESH then
      UI.REFRESH()
    end
  end

  I.l_print("ui_import_success", profileName)
  return true
end

function UI.OpenImportModal()
  local StdUi = I.get_std_ui and I.get_std_ui() or nil
  if not StdUi then return end
  if not UI.IMPORT_MODAL then
    local modal = I.create_themed_draggable_modal(
      "EasySanaluneProfileImportModal",
      420,
      280,
      200,
      "profile_import_modal",
      true
    )

    local title = modal:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", modal, "TOP", 0, -12)
    title:SetText(I.l_get("ui_import_modal_title"))
    I.style_font_string(title, true)

    local hint = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -36)
    hint:SetText(I.l_get("ui_import_modal_hint"))
    I.style_font_string(hint)

    local scroll = StdUi:ScrollFrame(modal, 390, 178)
    scroll:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -56)
    I.apply_scrollbar_theme(scroll)

    local eb = StdUi:SimpleEditBox(scroll.scrollChild, 380, 500, "")
    eb:SetPoint("TOPLEFT", scroll.scrollChild, "TOPLEFT", 0, 0)
    eb:SetMultiLine(true)
    if eb.SetWordWrap then eb:SetWordWrap(true) end
    I.apply_editbox_theme(eb)
    modal.importEditBox = eb

    I.create_close_button(modal, function()
      modal:Hide()
    end, {
      size = 22,
      xOffset = -8,
      yOffset = -8,
      textOffsetY = 1,
    })

    local btnImport = StdUi:Button(modal, 90, 22, I.l_get("common_import"))
    btnImport:SetPoint("BOTTOMRIGHT", modal, "BOTTOMRIGHT", -14, 14)
    I.apply_button_theme(btnImport, true)
    btnImport:SetScript("OnClick", function()
      if UI.ImportProfileFromSerializedText(modal.importEditBox and modal.importEditBox:GetText() or "") then
        modal:Hide()
      end
    end)

    UI.IMPORT_MODAL = modal
  end
  if UI.IMPORT_MODAL.importEditBox then
    UI.IMPORT_MODAL.importEditBox:SetText("")
  end
  I.apply_modal_position(UI.IMPORT_MODAL, "profile_import_modal")
  UI.IMPORT_MODAL:Show()
end

function UI.OpenExportModal()
  local StdUi = I.get_std_ui and I.get_std_ui() or nil
  if not StdUi then return end
  if not UI.EXPORT_MODAL then
    local modal = I.create_themed_draggable_modal(
      "EasySanaluneProfileExportModal",
      420,
      280,
      200,
      "profile_export_modal",
      true
    )

    local title = modal:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", modal, "TOP", 0, -12)
    title:SetText(I.l_get("ui_export_modal_title"))
    I.style_font_string(title, true)

    local hint = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -36)
    hint:SetText(I.l_get("ui_export_modal_hint"))
    I.style_font_string(hint)

    local scroll = StdUi:ScrollFrame(modal, 390, 178)
    scroll:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -56)
    I.apply_scrollbar_theme(scroll)

    local eb = StdUi:SimpleEditBox(scroll.scrollChild, 380, 500, "")
    eb:SetPoint("TOPLEFT", scroll.scrollChild, "TOPLEFT", 0, 0)
    eb:SetMultiLine(true)
    if eb.SetWordWrap then eb:SetWordWrap(true) end
    I.apply_editbox_theme(eb)
    modal.exportEditBox = eb

    I.create_close_button(modal, function()
      modal:Hide()
    end, {
      size = 22,
      xOffset = -8,
      yOffset = -8,
      textOffsetY = 1,
    })

    UI.EXPORT_MODAL = modal
  end
  UI.EXPORT_MODAL.exportEditBox:SetText(UI.SerializeProfile())
  I.apply_modal_position(UI.EXPORT_MODAL, "profile_export_modal")
  UI.EXPORT_MODAL:Show()
end
