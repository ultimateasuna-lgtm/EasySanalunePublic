local L = _G.EasySanaluneLocale.get
local UI = _G.EasySanaluneUI
local W, T = UI.Widgets, UI.Theme
local Core = _G.EasySanaluneCore
local I, D, P = UI._internals, Core.Damage, Core.LevelPassives
local characterPanel
local armorFields = { armor_type = true, durability_current = true, durability_max = true, rda = true, rda_crit = true }
local adjustedFields = {
    crit_off_success = { min = 40, max = 100 },
    crit_def_success = { min = 40, max = 100 },
    max_hit_points = { min = 1, max = math.huge },
}
local sheetSections = {
    { title = "character_vitality_heading", fields = {
        "display_name", "hit_points", "max_hit_points", "unconscious_at",
    } },
    { title = "character_armor_heading", fields = { "armor_type", "durability_current", "durability_max", "rda", "rda_crit" } },
    { title = "character_combat_heading", fields = {
        "crit_off_success", "crit_def_success", "crit_off_failure_visual", "crit_def_failure_visual",
        "dodge_back_percent", "movement_speed",
    } },
    { title = "character_support_heading", fields = {
        "support_critical_failure", "support_failure", "support_success", "support_critical_success",
        "support_double_critical_success",
    } },
}

local function adjustment_value(row, text)
    local bounds = adjustedFields[row.field.key]
    local value = Core.Modifiers.integer(text, bounds.min, bounds.max)
    return value and value < math.huge and value or nil
end

local function field_base(row)
    local text = row.edit:GetText()
    if text == row.adjustedDisplay then return row.adjustedBase end
    local value = adjustment_value(row, text)
    return value and tostring(value - (row.adjustment or 0)) or text
end

local function show_adjusted(row, base, adjustment)
    base = tostring(base or "")
    local value = adjustment_value(row, base)
    row.adjustedBase, row.adjustment = base, adjustment
    -- Garder la valeur de base exacte si le champ atteint son minimum affichable.
    row.adjustedDisplay = value and tostring(math.max(adjustedFields[row.field.key].min, value + adjustment)) or base
    row.edit:SetText(row.adjustedDisplay)
end

function UI.RefreshCharacterVitality()
    if characterPanel and characterPanel.vitalityStatus then
        local book = Core.Spells.get_list(I.getState())
        characterPanel.vitalityStatus:SetText(UI.VitalityStatusText(book))
        local state = Core.Modifiers.snapshot(I.getState(), book)
        local stats = { UI.EffectiveStatsText(book), L("character_effective_armor",
            I.get_armor_type_label(state.armor_type), I.format_durability_text(state), state.rda, state.rda_crit) }
        local adjustments = {}
        P.each_stat(book, function(effect)
            local value = effect.stat == "max_hit_points" and effect.value or -effect.value
            adjustments[effect.stat] = (adjustments[effect.stat] or 0) + value
        end)
        local normal, critical, bonus = P.armor(book, state.armor_type ~= "nue"
            and (state.durability_infinite or (tonumber(state.durability_current) or 0) > 0))
        for _, row in ipairs(characterPanel.rows or {}) do
            local key = row.field.key
            local adjustment = adjustments[key] or 0
            if adjustedFields[key] and adjustment ~= row.adjustment then
                show_adjusted(row, field_base(row), adjustment)
            end
        end
        if normal then stats[#stats + 1] = L("level_passive_armor", normal) end
        if critical then stats[#stats + 1] = L("level_passive_critical_armor", critical) end
        if bonus then stats[#stats + 1] = L("level_passive_critical_bonus") end
        characterPanel.effectiveStats:SetText(table.concat(stats, "\n"))
        characterPanel.layoutSheet()
    end
end

function UI.RefreshCharacterBarrier()
    if characterPanel then
        characterPanel.damagePage.defenses:SetText(UI.DamageDefensesText(D.player_barrier_status(I.getState())))
    end
end

local function refresh_damage_history(page)
    local content, used, y = page.content, 0, 6
    for _, event in ipairs(UI.GetActionHistory()) do
        if event.kind == "damage" then
            used = used + 1
            local row = page.rows[used]
            if not row then
                row = W.Label(content, "", 11)
                row:SetWordWrap(true)
                page.rows[used] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -y)
            row:SetWidth(math.max(128, content:GetWidth() - 16))
            row:SetText(event.resultText)
            row:Show()
            y = y + math.max(20, row:GetStringHeight()) + 8
        end
    end
    for index = used + 1, #page.rows do page.rows[index]:Hide() end
    page.empty:SetShown(used == 0)
    content:SetHeight(math.max(28, y + 4))
end

function UI.RefreshCharacterDamageHistory()
    local page = characterPanel and characterPanel.damagePage
    if page and page:IsVisible() then refresh_damage_history(page) end
end

local function select_tab(panel, tab)
    panel.tab = tab
    panel.sheetPage:SetShown(tab == "sheet")
    panel.damagePage:SetShown(tab == "damage")
    W.Button(panel.sheetTab, tab == "sheet")
    W.Button(panel.damageTab, tab == "damage")
    if tab == "damage" then
        UI.RefreshCharacterBarrier()
        refresh_damage_history(panel.damagePage)
    end
end

local function build_damage_page(page)
    page.defenses = W.NewButton(page, L("damage_defenses"), 230, function()
        UI.OpenProfileDamageDefenses(UI.RefreshCharacterBarrier)
    end)
    page.defenses:SetPoint("TOPLEFT", 12, -8)
    page.states = W.NewButton(page, L("status_manage"), 120, function() UI.OpenActorStatusManager(Core.Spells.get_list(I.getState())) end)
    page.states:SetPoint("LEFT", page.defenses, "RIGHT", 8, 0)
    page.modifiers = W.NewButton(page, L("modifier_manager"), 150, function() UI.OpenGMModifierManager(Core.Spells.get_list(I.getState()), true) end)
    page.modifiers:SetPoint("LEFT", page.states, "RIGHT", 8, 0)
    local _, content = W.ScrollArea(page, -45, 8)
    page.content, page.rows = content, {}
    page.empty = W.Label(content, L("damage_history_empty"), 11)
    page.empty:SetPoint("TOPLEFT", 8, -6)
    page:HookScript("OnSizeChanged", function() if page:IsVisible() then refresh_damage_history(page) end end)
end

local function collect(panel)
    local values = {}
    for _, row in ipairs(panel.rows) do
        local key = row.field.key
        values[key] = adjustedFields[key] and field_base(row)
            or row.field.inputType == "select" and row.selectedValue or row.edit:GetText()
    end
    return values
end

local function set_value(row, value)
    if row.field.inputType == "select" then
        row.selectedValue = value
        for _, option in ipairs(row.field.options or {}) do
            if tostring(option.value) == tostring(value) then
                row.select:SetText(option.label or UI._internals.l_get(option.labelKey) or tostring(value))
                return
            end
        end
    elseif adjustedFields[row.field.key] then
        show_adjusted(row, value, row.adjustment or 0)
    else
        row.edit:SetText(tostring(value or ""))
    end
end

local function reload(panel)
    if panel.armorPicker then panel.armorPicker:Hide() end
    panel.loading = true
    panel.config = UI.GetCharacterSheetConfig()
    for index, field in ipairs(panel.config.fields) do
        local row = panel.rows[index]
        row.field = field
        set_value(row, field.value)
    end
    panel.loading = false
    panel.notice:SetText("")
    panel.reloadLevelPassives()
    UI.RefreshCharacterVitality()
end

function UI.ReloadCharacterSheet()
    if characterPanel then reload(characterPanel) end
end

function UI.RefreshCharacterDamage()
    local panel = characterPanel
    if not panel or not panel:IsShown() or UI.activeModule ~= "Character" then return end
    panel.loading = true
    panel.config = UI.GetCharacterSheetConfig()
    for index, field in ipairs(panel.config.fields) do
        if armorFields[field.key] or field.key == "hit_points" then set_value(panel.rows[index], field.value) end
    end
    panel.loading = false
    UI.RefreshCharacterVitality()
end

local function sheet_card(content, title, ...)
    local card = CreateFrame("Frame", nil, content, "BackdropTemplate")
    W.Panel(card, true)
    W.Border(card)
    local heading = W.Label(card, L(title, ...), 14, true, T.FONT_HEAD)
    heading:SetPoint("TOPLEFT", 12, -10)
    return card
end

local function sheet_text(card, text, top, size, accent)
    local label = W.Label(card, text, size, accent)
    label:SetPoint("TOPLEFT", 12, -top)
    label:SetPoint("TOPRIGHT", -12, -top)
    label:SetWordWrap(true)
    return label
end

local function build_level_passives(panel, summary)
    local modal = I.create_themed_draggable_modal("EasySanaluneLevelPassives", 575, 550, 280, "level_passives", true)
    W.Label(modal, L("level_passives"), 14, true, T.FONT_HEAD):SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(modal)
    local scroll, editor = W.ScrollArea(modal, -104, 12)
    W.Label(modal, L("level_passive_level"), 11):SetPoint("TOPLEFT", 14, -38)
    local level = _G.StdUi:SimpleEditBox(modal, 76, 24, "")
    level:SetPoint("TOPLEFT", 14, -55)
    level:SetMaxLetters(9)
    level:SetNumeric(true)
    W.EditBox(level)
    local hint = W.Label(modal, "", 11, true)
    hint:SetPoint("TOPLEFT", 14, -83)
    hint:SetPoint("TOPRIGHT", -14, -83)
    hint:SetWordWrap(true)
    local layout, editedBook

    local function changed()
        _G.EASY_SANALUNE_SAVED_STATE = I.getState()
        UI.RefreshSpellModifiers()
        if I.refresh_own_survival_hover then I.refresh_own_survival_hover() end
        if UI.SyncPlayerDamageVisuals then UI.SyncPlayerDamageVisuals() end
        if UI.update_reset_button_visibility then UI.update_reset_button_visibility() end
    end

    local function store_level(book, value)
        if not value or book ~= editedBook or book.levelPassives and book.levelPassives.level == value then return end
        local healing = P.choice(book, 80) == "regeneration_heal"
        book.levelPassives = book.levelPassives or { choices = {} }
        book.levelPassives.level = value
        if healing ~= (P.choice(book, 80) == "regeneration_heal") then book.levelPassives.regenerationTrack = nil end
        return true
    end
    local function commit_level()
        local book = Core.Spells.get_list(I.getState())
        if store_level(book, P.level(level:GetText())) then changed() end
    end
    level:HookScript("OnEditFocusLost", commit_level)
    level:HookScript("OnEnterPressed", function() commit_level(); level:ClearFocus() end)
    modal:HookScript("OnHide", function() commit_level(); level:ClearFocus() end)

    local tiers = {}
    for tier = 10, 100, 10 do
        local card = sheet_card(editor, "level_passive_tier", tier)
        card.rows = {}
        tiers[tier] = card
        for _, key in ipairs(P.tiers[tier]) do
            local row = _G.StdUi:Checkbox(card, P.label(key, tier), 100, 24)
            W.Checkbox(row)
            row.text:SetWordWrap(true)
            row.description = W.Label(card, P.description(key), 11)
            row.description:SetWordWrap(true)
            row.key = key
            row.OnValueChanged = function(self, checked)
                local book = Core.Spells.get_list(I.getState())
                local value = P.level(level:GetText())
                if book ~= editedBook or not value or value < tier then return end
                store_level(book, value)
                local saved = book.levelPassives
                local oldChoice = saved.choices[tier]
                if checked then saved.choices[tier] = key
                elseif saved.choices[tier] == key then saved.choices[tier] = nil end
                if tier == 80 and oldChoice ~= saved.choices[tier] then saved.regenerationTrack = nil end
                -- StdUi termine le rafraîchissement de la case après le rappel.
                for _, option in ipairs(card.rows) do
                    if option ~= self then option:SetChecked(saved.choices[tier] == option.key, true) end
                end
                changed()
            end
            card.rows[#card.rows + 1] = row
        end
    end
    local empty = W.Label(editor, "", 11)
    empty:SetPoint("TOPLEFT", 8, -4)
    empty:SetPoint("TOPRIGHT", editor, "TOPRIGHT", -8, -4)
    empty:SetWordWrap(true)

    layout = function()
        local book = Core.Spells.get_list(I.getState())
        local saved = book.levelPassives
        local value = P.level(level:GetText())
        local showEmpty = not value or value < 10
        empty:SetText(L(value and "level_passive_empty" or "level_passive_no_level"))
        empty:SetShown(showEmpty)
        local y = 4
        local width = math.max(100, editor:GetWidth())
        if showEmpty then y = y + math.max(14, empty:GetStringHeight()) end
        for tier = 10, 100, 10 do
            local card = tiers[tier]
            local available = value and value >= tier
            card:SetShown(available)
            if available then
                card:SetPoint("TOPLEFT", editor, "TOPLEFT", 0, -y)
                card:SetPoint("TOPRIGHT", editor, "TOPRIGHT", 0, -y)
                local rowTop = 32
                for _, row in ipairs(card.rows) do
                    row:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -rowTop)
                    row:SetWidth(width - 24)
                    row:SetHeight(math.max(24, row.text:GetStringHeight() + 4))
                    row:SetChecked(saved and saved.choices[tier] == row.key, true)
                    row.description:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 21, 0)
                    row.description:SetWidth(width - 49)
                    rowTop = rowTop + row:GetHeight() + math.ceil(math.max(14, row.description:GetStringHeight())) + 12
                end
                card:SetHeight(rowTop + 3)
                y = y + card:GetHeight() + 8
            end
        end
        editor:SetHeight(y)
    end
    level:HookScript("OnTextChanged", function(_, userInput)
        if not userInput then return end
        local value = P.level(level:GetText())
        hint:SetText(not value and level:GetText() ~= "" and L("level_passive_invalid") or "")
        layout()
        scroll.scrollBar:SetValue(0)
    end)
    scroll.scrollFrame:HookScript("OnSizeChanged", layout)
    function panel.reloadLevelPassives()
        if not modal:IsShown() then return end
        editedBook = Core.Spells.get_list(I.getState())
        local saved = editedBook.levelPassives
        level:SetText(saved and tostring(saved.level) or "")
        hint:SetText("")
        layout()
        scroll.scrollBar:SetValue(0)
    end
    return W.NewButton(summary, L("level_passives"), 155, function()
        I.apply_modal_position(modal, "level_passives")
        modal:Show()
        panel.reloadLevelPassives()
    end)
end

local function build_sheet_fields(panel, sheet)
    local scroll, content = W.ScrollArea(sheet, -6, 52)
    local summary = sheet_card(content, "ui_current_status_title")
    panel.vitalityStatus = sheet_text(summary, "", 32, 12, true)
    panel.effectiveStats = sheet_text(summary, "", 54, 11)
    local levelButton = build_level_passives(panel, summary)

    panel.rows = {}
    local fields, cards = {}, {}
    for index, field in ipairs(UI.GetCharacterSheetConfig().fields) do
        fields[field.key] = { index = index, field = field }
    end

    for index, section in ipairs(sheetSections) do
        local card = sheet_card(content, section.title)
        cards[index], card.rows = card, {}
        for position, key in ipairs(section.fields) do
            local entry = fields[key]
            local row = CreateFrame("Frame", nil, card)
            row:SetHeight(50)
            row.field = entry.field
            row.label = W.Label(row, row.field.label, 11)
            row.label:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 0, -20)
            row.label:SetPoint("BOTTOMRIGHT", row, "TOPRIGHT", 0, -20)
            row.label:SetWordWrap(true)
            row.edit = _G.StdUi:SimpleEditBox(row, 260, 26, "")
            row.edit:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -24)
            row.edit:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -24)
            W.EditBox(row.edit)
            if key == "unconscious_at" then
                row.edit:SetMaxLetters(8)
                W.Tooltip(row.edit, L("vitality_threshold_hint"))
            end
            row.select = W.NewButton(row, "", 260, function()
                if not panel.armorPicker then
                    panel.armorPicker = W.ChoiceModal("EasySanaluneArmorType", row.field.label, "character_armor_type", row.field.options)
                end
                panel.armorPicker:Choose(row.selectedValue, function(kind)
                    if kind == row.selectedValue then return end
                    set_value(row, kind)
                    panel.config.onArmorSelected(kind, function(key, value)
                        set_value(panel.rows[fields[key].index], value)
                    end)
                end)
            end)
            row.select:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -24)
            row.select:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -24)
            row.edit:SetShown(row.field.inputType ~= "select")
            row.select:SetShown(row.field.inputType == "select")
            panel.rows[entry.index], card.rows[position] = row, row
        end
    end

    function panel.layoutSheet()
        local width = content:GetWidth()
        if width < 100 then return end
        local gap = 10
        local columns = width >= 700 and 2 or 1
        local cardWidth = math.floor((width - 2 * gap - (columns - 1) * gap) / columns)
        summary:SetWidth(width - 2 * gap)
        summary:SetPoint("TOPLEFT", gap, -4)
        local statsTop = 32 + math.max(14, panel.vitalityStatus:GetStringHeight()) + 6
        panel.effectiveStats:SetPoint("TOPLEFT", summary, "TOPLEFT", 12, -statsTop)
        panel.effectiveStats:SetPoint("TOPRIGHT", summary, "TOPRIGHT", -12, -statsTop)
        local buttonTop = statsTop + math.max(14, panel.effectiveStats:GetStringHeight()) + 7
        levelButton:SetPoint("TOPLEFT", summary, "TOPLEFT", 12, -buttonTop)
        summary:SetHeight(buttonTop + levelButton:GetHeight() + 8)

        local cell = math.floor((cardWidth - 36) / 2)
        local lineHeights = {}
        for index, card in ipairs(cards) do
            card:SetWidth(cardWidth)
            local top = 32
            local start = 1
            local firstKey = card.rows[1].field.key
            if firstKey == "display_name" or firstKey == "armor_type" then
                card.rows[1]:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -top)
                card.rows[1]:SetWidth(cardWidth - 24)
                start, top = 2, top + 54
            end
            for position = start, #card.rows do
                local row, slot = card.rows[position], position - start
                row:SetPoint("TOPLEFT", card, "TOPLEFT", 12 + (slot % 2) * (cell + 12), -top - math.floor(slot / 2) * 54)
                row:SetWidth(cell)
            end
            local height = top + math.ceil((#card.rows - start + 1) / 2) * 54 + 8
            card:SetHeight(height)
            local line = math.ceil(index / columns)
            lineHeights[line] = math.max(lineHeights[line] or 0, height)
        end

        local y = summary:GetHeight() + 4 + gap
        for index, card in ipairs(cards) do
            local column = (index - 1) % columns
            card:SetPoint("TOPLEFT", content, "TOPLEFT", gap + column * (cardWidth + gap), -y)
            if column + 1 == columns or index == #cards then
                y = y + lineHeights[math.ceil(index / columns)] + gap
            end
        end
        content:SetHeight(y)
    end
    scroll.scrollFrame:HookScript("OnSizeChanged", panel.layoutSheet)
    panel.layoutSheet()
end

UI.RegisterModule("Character", {
    title = L("module_character_title"), icon = "players", tooltip = L("module_character_tooltip"),
    Build = function(panel)
        characterPanel = panel
        panel.sheetTab = W.NewButton(panel, L("character_sheet_tab"), 130, function() select_tab(panel, "sheet") end)
        panel.sheetTab:SetPoint("TOPLEFT", 12, -8)
        panel.damageTab = W.NewButton(panel, L("damage_title"), 130, function() select_tab(panel, "damage") end)
        panel.damageTab:SetPoint("LEFT", panel.sheetTab, "RIGHT", 8, 0)
        panel.refreshVisuals = W.NewButton(panel, L("visual_refresh_button"), 160, function()
            if UI.RefreshPlayerVisuals() then I.l_print("visual_refresh_player_sent") end
        end)
        panel.refreshVisuals:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -8)
        local sheet = CreateFrame("Frame", nil, panel)
        local damage = CreateFrame("Frame", nil, panel)
        for _, page in ipairs({ sheet, damage }) do
            page:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -43)
            page:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
        end
        panel.sheetPage, panel.damagePage = sheet, damage
        build_damage_page(damage)
        build_sheet_fields(panel, sheet)
        sheet:HookScript("OnHide", function()
            if panel.armorPicker then panel.armorPicker:Hide() end
        end)
        local save = W.NewButton(sheet, L("common_save"), 130, function()
            local hadHeavyPenalty = Core.has_heavy_armor_penalty(I.getState())
            local saved, errorMessage, savedValues = panel.config.onConfirm(collect(panel))
            if saved == false then
                if savedValues then
                    for _, row in ipairs(panel.rows) do
                        local value = savedValues[row.field.key]
                        if value ~= nil then set_value(row, value) end
                    end
                end
                panel.notice:SetText(errorMessage)
                return
            end
            local config = UI.GetCharacterSheetConfig()
            for index, field in ipairs(config.fields) do
                if adjustedFields[field.key] or armorFields[field.key] then set_value(panel.rows[index], field.value) end
            end
            if hadHeavyPenalty ~= Core.has_heavy_armor_penalty(I.getState()) then
                UI.REFRESH()
            else
                if UI.update_reset_button_visibility then UI.update_reset_button_visibility() end
                UI.RefreshShell()
            end
            panel.notice:SetText(L("character_saved_notice"))
            UI.RefreshCharacterVitality()
        end, true)
        save:SetPoint("BOTTOMRIGHT", sheet, "BOTTOMRIGHT", -12, 12)
        local cancel = W.NewButton(sheet, L("common_cancel"), 100, function() reload(panel) end)
        cancel:SetPoint("RIGHT", save, "LEFT", -8, 0)
        panel.notice = W.Label(sheet, "", 11, true)
        panel.notice:SetPoint("LEFT", sheet, "BOTTOMLEFT", 18, 25)
        panel.notice:SetPoint("RIGHT", cancel, "LEFT", -12, 0)
        panel.notice:SetWordWrap(true)
        panel.saveButton = save
        select_tab(panel, "sheet")
    end,
    OnShow = function(panel)
        reload(panel)
        if panel.tab == "damage" then select_tab(panel, "damage") end
    end,
})
