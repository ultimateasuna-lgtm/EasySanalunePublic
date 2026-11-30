local L = _G.EasySanaluneLocale.get
local UI = _G.EasySanaluneUI
local W, T = UI.Widgets, UI.Theme

StaticPopupDialogs.EASYSANALUNE_DELETE_APPEARANCE = {
    text = L("theme_delete_confirm"), button1 = L("common_delete"), button2 = L("common_cancel"),
    timeout = 0, whileDead = true, hideOnEscape = false, preferredIndex = 3,
    OnAccept = function(self)
        local data = self.data
        if data and T:DeleteCustomTheme(data.id) then
            data.panel.RefreshAppearance()
            data.panel.SetThemeNotice(L("theme_deleted"))
        end
    end,
}

UI.RegisterModule("Settings", {
    title = L("module_settings_title"), icon = "settings",
    tooltip = L("module_settings_tooltip"),
    Build = function(panel)
        local scroll, content = W.ScrollArea(panel, -4, 6)
        panel.appearanceScroll = scroll
        local title = W.Label(content, L("settings_heading"), 18, true, T.FONT_HEAD)
        title:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -12)
        local sub = W.Label(content, L("settings_game_section"), 14, true, T.FONT_HEAD2)
        sub:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -48)
        local descriptions = {
            L("settings_raid_description"),
            L("settings_whisper_description"),
            L("settings_reader_description"),
            L("settings_mj_description"),
            L("settings_resolution_description"),
        }
        panel.checks = {}
        for index, checkbox in ipairs(UI.SettingsControls) do
            checkbox:SetParent(content)
            checkbox:ClearAllPoints()
            checkbox:SetPoint("TOPLEFT", content, "TOPLEFT", 18, -76 - (index - 1) * 48)
            checkbox:SetWidth(330)
            checkbox:Show()
            local label = W.Label(content, descriptions[index], 10)
            label:SetPoint("TOPLEFT", checkbox, "BOTTOMLEFT", 20, -1)
            panel.checks[#panel.checks + 1] = checkbox
        end
        local state = UI._internals.getState()
        local profiles = _G.StdUi:Checkbox(content, L("settings_profiles"))
        W.Checkbox(profiles)
        profiles:SetPoint("TOPLEFT", content, "TOPLEFT", 18, -316)
        profiles:SetChecked(state.profile_mode, true)
        profiles.OnValueChanged = function(_, checked)
            UI.set_profile_mode(checked)
            _G.EASY_SANALUNE_SAVED_STATE = state
        end
        local profileHint = W.Label(content, L("settings_profiles_description"), 10)
        profileHint:SetPoint("TOPLEFT", profiles, "BOTTOMLEFT", 20, -1)
        panel.profiles = profiles

        local damageVisuals = _G.StdUi:Checkbox(content, L("settings_auto_damage_visuals"))
        W.Checkbox(damageVisuals)
        damageVisuals:SetPoint("TOPLEFT", profiles, "TOPLEFT", 0, -48)
        damageVisuals:SetWidth(330)
        damageVisuals.OnValueChanged = function(_, checked)
            UI.SetAutomaticDamageVisuals(checked and true or false)
        end
        local damageVisualsHint = W.Label(content, L("settings_auto_damage_visuals_description"), 10)
        damageVisualsHint:SetPoint("TOPLEFT", damageVisuals, "BOTTOMLEFT", 20, -1)
        panel.damageVisuals = damageVisuals

        local appearanceTop = 428
        local themeTop = appearanceTop + 32
        local apTitle = W.Label(content, L("settings_appearance"), 16, true, T.FONT_HEAD)
        apTitle:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -appearanceTop)
        local names = {}
        for name in pairs(T.PRESETS) do names[#names + 1] = name end
        table.sort(names)
        local themeHost = CreateFrame("Frame", nil, content)
        themeHost:SetPoint("TOPLEFT", 18, -themeTop)
        themeHost:SetPoint("TOPRIGHT", content, "TOPRIGHT", -18, -themeTop)
        panel.presetButtons, panel.customThemeButtons = {}, {}
        local function selectTheme(id, label)
            panel.customizing = false
            if not T:SelectTheme(id) then return end
            panel.RefreshAppearance()
            panel.themeName:SetText("")
            panel.SetThemeNotice(L("settings_preset_applied", label))
        end
        for _, name in ipairs(names) do
            local label = L(T.PRESET_LOCALE_KEYS[name])
            local button = W.NewButton(themeHost, label, 170, function() selectTheme(name, label) end)
            panel.presetButtons[name] = button
        end
        local actions = CreateFrame("Frame", nil, content)
        actions:SetPoint("TOPLEFT", themeHost, "BOTTOMLEFT", 0, -12)
        actions:SetPoint("TOPRIGHT", themeHost, "BOTTOMRIGHT", 0, -12)
        actions:SetHeight(0)
        panel.themeActions = actions
        panel.customizeThemeButton = W.NewButton(actions, L("theme_customize"), 210, function()
            panel.customizing = true
            panel.RefreshAppearance()
            panel.SetThemeNotice(L("theme_save_hint"))
            local top, paletteTop = content:GetTop(), panel.themePaletteHost:GetTop()
            if top and paletteTop then
                local offset = math.max(0, top - paletteTop)
                scroll.scrollBar:SetValue(math.min(scroll.scrollFrame:GetVerticalScrollRange(), offset))
            end
        end, true)
        panel.customizeThemeButton:SetPoint("TOPLEFT", 0, 0)
        panel.themeNameLabel = W.Label(actions, L("theme_name_label"), 11)
        panel.themeNameLabel:SetPoint("TOPLEFT", 0, 0)
        panel.themeNameLabel:Hide()
        panel.themeName = _G.StdUi:SimpleEditBox(actions, 240, 26, "")
        W.EditBox(panel.themeName)
        panel.themeName:SetMaxLetters(40)
        panel.themeName:SetPoint("TOPLEFT", 0, -20)
        panel.themeName:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        panel.themeName:Hide()
        local function saveTheme(id)
            local name = panel.themeName:GetText()
            if id and name:match("^%s*$") then
                local selected = T:GetCustomTheme(id)
                name = selected and selected.name or name
            end
            local saved, reason = T:SaveCustomTheme(name, id)
            if not saved then panel.SetThemeNotice(L(reason)); return end
            panel.themeName:SetText("")
            panel.themeName:ClearFocus()
            panel.RefreshAppearance()
            panel.SetThemeNotice(L(id and "theme_updated" or "theme_saved", T:GetCustomTheme(saved).name))
        end
        panel.saveThemeButton = W.NewButton(actions, L("theme_save_as"), 190, function() saveTheme() end, true)
        panel.saveThemeButton:SetPoint("LEFT", panel.themeName, "RIGHT", 10, 0)
        panel.saveThemeButton:Hide()
        panel.updateThemeButton = W.NewButton(actions, L("theme_update"), 190, function() saveTheme(T:GetAppearance().customTheme) end)
        panel.updateThemeButton:SetPoint("TOPLEFT", 0, -58)
        panel.updateThemeButton:Disable()
        panel.updateThemeButton:Hide()
        panel.deleteThemeButton = W.NewButton(actions, L("theme_delete"), 150, function()
            local id = T:GetAppearance().customTheme
            local selected = T:GetCustomTheme(id)
            if not selected then return end
            local popup = W.ShowConfirmation("EASYSANALUNE_DELETE_APPEARANCE", selected.name)
            if popup then popup.data = { id = id, panel = panel } end
        end)
        panel.deleteThemeButton:SetPoint("LEFT", panel.updateThemeButton, "RIGHT", 10, 0)
        panel.deleteThemeButton:Disable()
        panel.deleteThemeButton:Hide()
        panel.themeNotice = W.Label(actions, L("theme_save_hint"), 11)
        panel.themeNotice:SetPoint("TOPLEFT", 0, -94)
        panel.themeNotice:SetPoint("TOPRIGHT", actions, "TOPRIGHT", 0, -94)
        panel.themeNotice:SetHeight(32)
        panel.SetThemeNotice = function(text)
            panel.themeNotice:SetText(text)
            if panel.LayoutAppearance then panel.LayoutAppearance() end
        end

        local options = CreateFrame("Frame", nil, content)
        options:SetPoint("TOPLEFT", actions, "BOTTOMLEFT", 0, -8)
        options:SetPoint("TOPRIGHT", actions, "BOTTOMRIGHT", 0, -8)
        options:SetHeight(108)
        panel.appearanceOptions = options
        local opacityLabel = W.Label(options, L("settings_opacity"), 11)
        opacityLabel:SetPoint("TOPLEFT", 0, 0)
        local opacity = _G.StdUi:SimpleEditBox(options, 68, 26, "")
        W.EditBox(opacity)
        opacity:SetPoint("TOPLEFT", 192, 4)
        panel.opacity = opacity
        local apply = W.NewButton(options, L("settings_apply_opacity"), 118, function()
            local value = tonumber(opacity:GetText())
            if not value or value ~= value or math.abs(value) == math.huge then return end
            local ap = T:GetAppearance()
            ap.glass = math.max(0, math.min(100, value)) / 100
            -- Le réglage doit aussi refléter l’opacité choisie manuellement.
            if ap.colors.BG then ap.colors.BG[4] = ap.glass end
            T:SaveAppearance(ap)
            opacity:SetText(tostring(math.floor(ap.glass * 100 + 0.5)))
            opacity:ClearFocus()
            panel.RefreshAppearance()
        end, true)
        apply:SetPoint("LEFT", opacity, "RIGHT", 8, 0)
        local motion = _G.StdUi:Checkbox(options, L("settings_motion"))
        W.Checkbox(motion)
        motion:SetPoint("TOPLEFT", 0, -38)
        motion.OnValueChanged = function(_, checked)
            local ap = T:GetAppearance()
            ap.motion = checked and true or false
            T:SaveAppearance(ap)
            panel.RefreshAppearance()
        end
        panel.motion = motion
        local reset = W.NewButton(options, L("settings_center"), 190, UI.ResetWindow)
        reset:SetPoint("TOPLEFT", 0, -70)
        local restore = W.NewButton(options, L("settings_reset_layout"), 190, UI.ResetModuleOrder)
        restore:SetPoint("LEFT", reset, "RIGHT", 12, 0)
        W.Tooltip(restore, L("settings_reset_layout_tooltip"))
        panel.resetModuleOrderButton = restore

        local palette = CreateFrame("Frame", nil, content)
        palette:SetPoint("TOPLEFT", options, "BOTTOMLEFT", -4, -10)
        palette:SetPoint("TOPRIGHT", options, "BOTTOMRIGHT", 4, -10)
        local paletteTitle = W.Label(palette, L("settings_colors"), 16, true, T.FONT_HEAD)
        paletteTitle:SetPoint("TOPLEFT", 0, 0)
        local paletteHint = W.Label(palette, L("settings_colors_hint"), 11)
        paletteHint:SetPoint("TOPLEFT", 4, -28)
        paletteHint:SetPoint("TOPRIGHT", palette, "TOPRIGHT", -4, -28)
        paletteHint:SetHeight(42)
        local resetColors = W.NewButton(palette, L("settings_colors_reset"), 216, function()
            T:RestorePalette()
            panel.RefreshAppearance()
            panel.SetColorNotice(L("settings_colors_restored"))
        end)
        resetColors:SetPoint("TOPLEFT", 4, -78)
        panel.resetColorsButton = resetColors
        resetColors:Disable()
        resetColors:Hide()
        panel.colorNotice = W.Label(palette, "", 11, true)
        panel.colorNotice:SetPoint("TOPLEFT", 4, -112)
        panel.colorNotice:SetPoint("TOPRIGHT", palette, "TOPRIGHT", -4, -112)
        panel.colorNotice:SetHeight(36)
        panel.SetColorNotice = function(text)
            panel.colorNotice:SetText(text)
            if panel.LayoutAppearance then panel.LayoutAppearance() end
        end
        local colorList = CreateFrame("Frame", nil, palette)
        panel.themeColorList = colorList
        panel.colorRows = {}
        local y = 0
        for _, group in ipairs(T.COLOR_GROUPS) do
            local heading = W.Label(colorList, L("colors_group_" .. group.key), 13, true, T.FONT_HEAD2)
            heading:SetPoint("TOPLEFT", 4, y)
            y = y - 28
            for index, key in ipairs(group.colors) do
                local row = CreateFrame("Button", nil, colorList, "BackdropTemplate")
                row.key, row.column, row.y = key, (index - 1) % 2, y - math.floor((index - 1) / 2) * 34
                row:SetHeight(30)
                row:SetBackdrop(T.BACKDROP_FLAT)
                W.Border(row)
                row.label = W.Label(row, L("color_" .. key), 11)
                row.label:SetPoint("LEFT", 10, 0)
                row.label:SetPoint("RIGHT", row, "RIGHT", -92, 0)
                row.label:SetHeight(30)
                row.swatch = CreateFrame("Frame", nil, row, "BackdropTemplate")
                row.swatch:SetSize(64, 22)
                row.swatch:SetPoint("RIGHT", -10, 0)
                row.swatch:EnableMouse(false)
                row.swatch:SetBackdrop(T.BACKDROP_FLAT)
                W.Border(row.swatch)
                local function paint(self, c)
                    self:SetBackdropColor(T.RGBA(c[self.hovered and "BG_ROW_HOV" or "BG_ROW"]))
                    self:SetBackdropBorderColor(T.RGBA(c[self.hovered and "BORDER_FOCUS" or "BORDER_SEP"]))
                    self.swatch:SetBackdropColor(T.RGBA(T:GetBase()[self.key]))
                    self.swatch:SetBackdropBorderColor(T.RGBA(c.BORDER))
                end
                T:Track(row, paint)
                row:SetScript("OnEnter", function(self) self.hovered = true; paint(self, T:Get()) end)
                row:SetScript("OnLeave", function(self) self.hovered = false; paint(self, T:Get()) end)
                row:SetScript("OnClick", function()
                    UI.OpenAppearanceColorPicker(key, function(accepted)
                        panel.RefreshAppearance()
                        panel.SetColorNotice(L(accepted and "settings_colors_applied" or "settings_colors_cancelled"))
                        if accepted then panel.SetThemeNotice(L("theme_save_hint")) end
                    end)
                end)
                panel.colorRows[#panel.colorRows + 1] = row
            end
            y = y - math.ceil(#group.colors / 2) * 34 - 18
        end
        local function layoutColors()
            local width = content:GetWidth()
            local changed = panel.appearanceContentWidth ~= width
            panel.appearanceContentWidth = width
            local cell = math.max(260, (width - 54) / 2)
            for _, row in ipairs(panel.colorRows) do
                row:SetWidth(cell)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 4 + row.column * (cell + 18), row.y)
            end
            if changed and panel.LayoutAppearance then panel.LayoutAppearance() end
        end
        content:HookScript("OnSizeChanged", layoutColors)
        layoutColors()
        local colorListHeight = -y + 16
        colorList:SetHeight(colorListHeight)
        panel.LayoutAppearance = function()
            local editing = panel.themeName:IsShown()
            local actionsHeight = editing and 84 or (panel.customizeThemeButton:IsShown() and 26 or 0)
            local notice = panel.themeNotice:GetText()
            local showNotice = notice ~= "" and (editing or notice ~= L("theme_save_hint"))
            panel.themeNotice:SetShown(showNotice)
            if showNotice then
                local noticeTop = actionsHeight + (actionsHeight > 0 and 10 or 0)
                panel.themeNotice:ClearAllPoints()
                panel.themeNotice:SetPoint("TOPLEFT", actions, "TOPLEFT", 0, -noticeTop)
                panel.themeNotice:SetPoint("TOPRIGHT", actions, "TOPRIGHT", 0, -noticeTop)
                panel.themeNotice:SetHeight(0)
                local noticeHeight = math.max(16, panel.themeNotice:GetStringHeight())
                panel.themeNotice:SetHeight(noticeHeight)
                actionsHeight = noticeTop + noticeHeight
            end
            actions:SetHeight(actionsHeight)
            if not editing then panel.themeName:ClearFocus() end
            local optionsGap = actionsHeight > 0 and 12 or 0
            options:ClearAllPoints()
            options:SetPoint("TOPLEFT", actions, "BOTTOMLEFT", 0, -optionsGap)
            options:SetPoint("TOPRIGHT", actions, "BOTTOMRIGHT", 0, -optionsGap)

            -- Les commandes masquées libèrent leur place au-dessus des couleurs.
            paletteHint:SetHeight(0)
            local hintHeight = math.max(28, paletteHint:GetStringHeight())
            paletteHint:SetHeight(hintHeight)
            local listTop = 28 + hintHeight + 12
            if resetColors:IsShown() then
                resetColors:ClearAllPoints()
                resetColors:SetPoint("TOPLEFT", palette, "TOPLEFT", 4, -listTop)
                listTop = listTop + resetColors:GetHeight() + 8
            end
            local colorNoticeShown = panel.colorNotice:GetText() ~= ""
            panel.colorNotice:SetShown(colorNoticeShown)
            if colorNoticeShown then
                panel.colorNotice:ClearAllPoints()
                panel.colorNotice:SetPoint("TOPLEFT", palette, "TOPLEFT", 4, -listTop)
                panel.colorNotice:SetPoint("TOPRIGHT", palette, "TOPRIGHT", -4, -listTop)
                panel.colorNotice:SetHeight(0)
                local noticeHeight = math.max(16, panel.colorNotice:GetStringHeight())
                panel.colorNotice:SetHeight(noticeHeight)
                listTop = listTop + noticeHeight + 12
            end
            colorList:ClearAllPoints()
            colorList:SetPoint("TOPLEFT", palette, "TOPLEFT", 0, -listTop)
            colorList:SetPoint("TOPRIGHT", palette, "TOPRIGHT", 0, -listTop)
            local paletteHeight = listTop + colorListHeight
            palette:SetHeight(paletteHeight)
            content:SetHeight(themeTop + (panel.themeGridHeight or 0) + 12 + actionsHeight
                + optionsGap + options:GetHeight() + 10 + paletteHeight + 16)
        end
        local function refreshThemes(ap)
            local buttons = {}
            for _, name in ipairs(names) do
                local button = panel.presetButtons[name]
                local selected = not ap.customTheme and name == ap.preset
                button:SetText(L(T.PRESET_LOCALE_KEYS[name]) .. (selected and next(ap.colors) and " *" or ""))
                W.Button(button, selected)
                buttons[#buttons + 1] = button
            end
            local present = {}
            for _, theme in ipairs(T:GetCustomThemes()) do
                local id = theme.id
                local button = panel.customThemeButtons[id]
                if not button then
                    button = W.NewButton(themeHost, "", 170, function()
                        local current = T:GetCustomTheme(id)
                        if current then selectTheme(id, current.name) end
                    end)
                    panel.customThemeButtons[id] = button
                end
                local selected = ap.customTheme == id
                local modified = selected and T:IsCustomThemeModified(id)
                button:SetText(L("theme_custom_label", theme.name) .. (modified and " *" or ""))
                if button.text then button.text:SetWordWrap(false) end
                W.Button(button, selected)
                button:Show()
                present[id] = true
                buttons[#buttons + 1] = button
            end
            for id, button in pairs(panel.customThemeButtons) do if not present[id] then button:Hide() end end
            for index, button in ipairs(buttons) do
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", ((index - 1) % 3) * 182, -math.floor((index - 1) / 3) * 34)
            end
            local gridHeight = math.ceil(#buttons / 3) * 34
            themeHost:SetHeight(gridHeight)
            panel.themeGridHeight, panel.themePaletteHost = gridHeight, palette
            local manual = T:HasManualColors(ap)
            local manage = ap.customTheme ~= nil
            local editing = manage or manual or panel.customizing == true
            panel.customizeThemeButton:SetShown(not editing)
            panel.themeNameLabel:SetShown(editing)
            panel.themeName:SetShown(editing)
            panel.saveThemeButton:SetShown(editing)
            panel.updateThemeButton:SetEnabled(manage)
            panel.deleteThemeButton:SetEnabled(manage)
            panel.updateThemeButton:SetShown(editing)
            panel.deleteThemeButton:SetShown(editing)
            local restore = T:IsPaletteModified(ap)
            panel.resetColorsButton:SetEnabled(restore)
            panel.resetColorsButton:SetShown(restore)
            panel.LayoutAppearance()
        end
        panel.RefreshAppearance = function()
            local ap, palette = T:GetAppearance(), T:GetBase()
            panel.opacity:SetText(tostring(math.floor(palette.BG[4] * 100 + 0.5)))
            panel.motion:SetChecked(ap.motion, true)
            refreshThemes(ap)
            for _, row in ipairs(panel.colorRows) do
                row.swatch:SetBackdropColor(T.RGBA(palette[row.key]))
                row.swatch:SetBackdropBorderColor(T.RGBA(palette.BORDER))
            end
        end
    end,
    OnShow = function(panel)
        local state = UI._internals.getState()
        local fields = { "raid_announce", "issue_whisper_only", "rand_result_reader", "mj_enabled", "resolution_private_print" }
        for index, key in ipairs(fields) do panel.checks[index]:SetChecked(state[key], true) end
        panel.profiles:SetChecked(state.profile_mode, true)
        panel.damageVisuals:SetChecked(state.auto_damage_visuals ~= false, true)
        panel.RefreshAppearance()
    end,
})
