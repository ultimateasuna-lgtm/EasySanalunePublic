-- Les commandes de combat et les demandes des joueurs occupent le même panneau MJ.
local UI = _G.EasySanaluneUI
if not UI then return end
local I, W = UI._internals, UI.Widgets
local S = _G.EasySanaluneCore.Spells
local function L(key) return I.l_get(key) end

local function open_spell_ranges()
    if not UI.CanSetCombatSpellRanges() then return end
    local modal = UI.MJ_SPELL_RANGES
    if not modal then
        modal = I.create_themed_draggable_modal("EasySanaluneMJSpellRanges", 360, 252, 290, "mj_spell_ranges", true)
        W.Label(modal, L("mj_spell_ranges_button"), 14, true):SetPoint("TOPLEFT", 14, -12)
        W.CloseButton(modal)
        W.Label(modal, L("mj_spell_ranges_unit"), 11):SetPoint("TOPLEFT", 14, -39)
        modal.inputs = {}
        for index, range in ipairs(S.RANGES) do
            local y = -65 - (index - 1) * 29
            W.Label(modal, L("spell_range_" .. range), 12):SetPoint("TOPLEFT", 14, y - 3)
            local input = I.getStdUi():SimpleEditBox(modal, 68, 24, "")
            W.EditBox(input)
            input:SetPoint("TOPRIGHT", -14, y)
            input:SetAutoFocus(false)
            input:SetNumeric(true)
            input:SetMaxLetters(3)
            modal.inputs[range] = input
        end
        local errorText = W.Label(modal, "", 11)
        errorText:SetPoint("BOTTOMLEFT", 14, 47)
        modal.errorText = errorText
        W.NewButton(modal, L("common_save"), 118, function()
            local values = {}
            for range, input in pairs(modal.inputs) do values[range] = input:GetText() end
            if not UI.SetCombatSpellRanges(values) then
                errorText:SetText(L(UI.CanSetCombatSpellRanges() and "mj_spell_ranges_invalid" or "mj_spell_ranges_owner"))
                return
            end
            modal:Hide()
        end, true):SetPoint("BOTTOMRIGHT", -14, 12)
        modal:HookScript("OnHide", function()
            for _, input in pairs(modal.inputs) do input:ClearFocus() end
        end)
        UI.MJ_SPELL_RANGES = modal
    end
    local ranges = UI.GetConfiguredSpellRanges()
    for range, input in pairs(modal.inputs) do input:SetText(tostring(ranges[range])) end
    modal.errorText:SetText("")
    I.apply_modal_position(modal, "mj_spell_ranges")
    modal:Show()
end

function UI.CreateMJCombatPanel(parent, historyText)
    local StdUi = I.getStdUi()
    local panel = CreateFrame("Frame", "EasySanaluneMJCombatPanel", parent, "BackdropTemplate")
    W.Panel(panel, true)

    local title = W.Label(panel, L("mj_combat_title"), 12, true)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -8)
    panel.markerButton = W.NewButton(panel, L("marker_button"), 76, UI.OpenMovementMarkerDialog)
    panel.markerButton:SetHeight(20)
    panel.markerButton:SetPoint("LEFT", title, "RIGHT", 6, 0)
    panel.spellRangesButton = W.NewButton(panel, L("mj_spell_ranges_button"), 126, open_spell_ranges)
    panel.spellRangesButton:SetHeight(20)
    panel.spellRangesButton:SetPoint("LEFT", panel.markerButton, "RIGHT", 6, 0)
    panel.historyButton = W.NewButton(panel, L("mj_history_button"), 80)
    panel.historyButton:SetHeight(20)
    panel.historyButton:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -5)
    panel.resetRequestsButton = W.NewButton(panel, L("combat_clear_requests"), 104)
    panel.resetRequestsButton:SetHeight(20)
    panel.resetRequestsButton:SetPoint("RIGHT", panel.historyButton, "LEFT", -6, 0)

    local sideLabel = W.Label(panel, L("mj_combat_start_side"))
    sideLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -33)
    sideLabel:SetHeight(20)
    local function side_checkbox(name, text)
        local cb = CreateFrame("CheckButton", name, panel, "UICheckButtonTemplate")
        cb:SetSize(20, 20)
        W.Checkbox(cb)
        local fs = _G[name .. "Text"]
        fs:SetText(text)
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", cb, "RIGHT", 0, 0)
        fs:SetWidth(60)
        fs:SetJustifyH("LEFT")
        return cb
    end
    local enemy = side_checkbox("EasySanaluneMJCombatEnemyCheck", L("mj_combat_side_enemy"))
    enemy:SetPoint("LEFT", sideLabel, "RIGHT", 6, 0)
    enemy:SetChecked(true)
    local ally = side_checkbox("EasySanaluneMJCombatAllyCheck", L("mj_combat_side_ally"))
    ally:SetPoint("LEFT", enemy, "LEFT", 86, 0)
    ally:SetChecked(false)
    enemy:SetScript("OnClick", function() enemy:SetChecked(true); ally:SetChecked(false) end)
    ally:SetScript("OnClick", function() ally:SetChecked(true); enemy:SetChecked(false) end)

    local durationLabel = W.Label(panel, L("combat_duration_label"))
    durationLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -59)
    durationLabel:SetHeight(20)
    local durationInput = StdUi:SimpleEditBox(panel, 44, 20, tostring(UI.GetCombatTurnDuration()))
    W.EditBox(durationInput)
    durationInput:SetPoint("LEFT", durationLabel, "RIGHT", 6, 0)
    panel.durationInput = durationInput
    local yardsLabel = W.Label(panel, L("combat_movement_yards_label"))
    yardsLabel:SetPoint("LEFT", durationInput, "RIGHT", 16, 0)
    local yardsInput = StdUi:SimpleEditBox(panel, 48, 20, tostring(UI.GetCombatMovementYards()))
    W.EditBox(yardsInput)
    yardsInput:SetPoint("LEFT", yardsLabel, "RIGHT", 6, 0)
    panel.yardsInput = yardsInput

    local function bind_number_input(input, getter, setter)
        input:SetAutoFocus(false)
        input:SetNumeric(true)
        input:SetMaxLetters(3)
        local function apply()
            local value = tonumber(input:GetText())
            if value then setter(math.max(1, math.min(999, math.floor(value)))) end
            input:SetText(tostring(getter()))
        end
        input:SetScript("OnEnterPressed", function(self) apply(); self:ClearFocus() end)
        input:SetScript("OnEditFocusLost", apply)
        input:SetScript("OnEscapePressed", function(self)
            self:SetText(tostring(getter()))
            self:ClearFocus()
        end)
        return apply
    end
    local applyDuration = bind_number_input(durationInput, UI.GetCombatTurnDuration, UI.SetCombatTurnDuration)
    local applyYards = bind_number_input(yardsInput, UI.GetCombatMovementYards, UI.SetCombatMovementYards)
    W.Tooltip(yardsInput, L("combat_movement_tooltip"))

    local start = W.NewButton(panel, L("mj_combat_start_button"), 106, nil, true)
    start:SetHeight(22)
    start:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -85)
    local nextTurn = W.NewButton(panel, L("mj_combat_next_button"), 106)
    nextTurn:SetHeight(22)
    nextTurn:SetPoint("LEFT", start, "RIGHT", 6, 0)
    local stop = W.NewButton(panel, L("mj_combat_stop_button"), 106)
    stop:SetHeight(22)
    stop:SetPoint("LEFT", nextTurn, "RIGHT", 6, 0)
    panel.startButton, panel.nextButton, panel.stopButton = start, nextTurn, stop
    local status = W.Label(panel, "")
    status:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -112)
    status:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
    status:SetHeight(18)
    panel.statusLabel = status

    local body = CreateFrame("Frame", nil, panel)
    body:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -158)
    body:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
    local hosts, tabs = {}, {}
    for i, name in ipairs({ "requests", "players", "history" }) do
        hosts[name] = CreateFrame("Frame", nil, body)
        hosts[name]:SetAllPoints(body)
        hosts[name]:Hide()
        local text = ({ L("mj_pending_requests"), L("combat_tab_players"), L("combat_tab_history") })[i]
        local button = W.NewButton(panel, text, i == 1 and 158 or 78)
        button:SetHeight(20)
        if i == 1 then button:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -134)
        else button:SetPoint("LEFT", tabs[i - 1], "RIGHT", 4, 0) end
        button:SetScript("OnClick", function() panel.SelectTab(name) end)
        tabs[i], tabs[name] = button, button
    end
    panel.requestsHost, panel.tabs = hosts.requests, tabs

    local function layout()
        local width = panel:GetWidth()
        local buttonsWidth = title:GetStringWidth() + panel.markerButton:GetWidth() + panel.spellRangesButton:GetWidth()
            + panel.resetRequestsButton:GetWidth() + panel.historyButton:GetWidth() + 40
        local offset = width < buttonsWidth and 24 or 0
        panel.historyButton:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -5 - offset)
        sideLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -33 - offset)
        durationLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -59 - offset)
        start:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -85 - offset)
        status:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -112 - offset)
        tabs[1]:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -134 - offset)
        body:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -158 - offset)
        local cell = math.max(1, (width - 28) / 3)
        start:SetWidth(cell); nextTurn:SetWidth(cell); stop:SetWidth(cell)
    end
    panel:HookScript("OnSizeChanged", layout)
    layout()

    local playersScroll = W.ScrollArea(hosts.players, 0, 0)
    local playersText = W.Label(playersScroll.scrollChild, "")
    playersText:SetPoint("TOPLEFT", playersScroll.scrollChild, "TOPLEFT", 4, -4)
    playersText:SetPoint("RIGHT", playersScroll.scrollChild, "RIGHT", -4, 0)
    playersText:SetJustifyV("TOP")
    playersText:SetWordWrap(true)
    local clearLog = W.NewButton(hosts.history, L("combat_clear_history"), 102)
    clearLog:SetHeight(20)
    clearLog:SetPoint("TOPRIGHT", hosts.history, "TOPRIGHT", 0, 0)
    local logScroll = W.ScrollArea(hosts.history, -26, 0)
    panel.historyScroll, panel.playersScroll = logScroll, playersScroll
    local logText = W.Label(logScroll.scrollChild, "")
    logText:SetPoint("TOPLEFT", logScroll.scrollChild, "TOPLEFT", 4, -4)
    logText:SetPoint("RIGHT", logScroll.scrollChild, "RIGHT", -4, 0)
    logText:SetJustifyV("TOP")
    logText:SetWordWrap(true)

    function panel.SelectTab(name)
        panel.selectedTab = name
        for key, host in pairs(hosts) do
            host:SetShown(key == name)
            tabs[key]:SetEnabled(key ~= name)
        end
        panel.Refresh()
    end

    local refreshing = false
    function panel.Refresh()
        if refreshing then return end
        refreshing = true
        local state = UI.GetCombatState()
        local duration, yards = UI.GetCombatTurnDuration(), UI.GetCombatMovementYards()
        if not durationInput:HasFocus() then durationInput:SetText(tostring(duration)) end
        if not yardsInput:HasFocus() then yardsInput:SetText(tostring(yards)) end
        local sideText = L(state.side == "ally" and "mj_combat_side_ally" or "mj_combat_side_enemy")
        if state.active then
            status:SetText(string.format(L("mj_combat_state_running"), state.round, sideText)
                .. string.format(L("mj_combat_state_time_suffix"), state.round * duration))
        else status:SetText(L("mj_combat_state_idle")) end
        panel.spellRangesButton:SetEnabled(UI.CanSetCombatSpellRanges() and true or false)
        start:SetEnabled(not state.active)
        nextTurn:SetEnabled(state.active)
        stop:SetEnabled(state.active)
        enemy:SetEnabled(not state.active)
        ally:SetEnabled(not state.active)

        local players = UI.GetCombatTurnPlayerStatus(state.round, state.side)
        local lines = {}
        for _, player in ipairs(players) do
            local name = I.get_display_name_for(player.name)
            local text = name
            if state.active then
                local played = UI.Theme:TextCode(player.played and "TEXT_GREEN" or "TEXT_ORANGE")
                text = text .. ": " .. played .. L(player.played and "mj_combat_player_status_played" or "mj_combat_player_status_pending") .. "|r"
                local remaining, _, exceeded, hasData = UI.GetPlayerMovementDisplay(player.name)
                if hasData then
                    text = text .. (exceeded and (" " .. UI.Theme:TextCode("MOVEMENT_DANGER") .. L("mj_combat_movement_exceeded") .. "|r")
                        or string.format(L("mj_combat_movement_suffix"), remaining or 0))
                end
                local info = UI.movementMarkers and UI.movementMarkers.info[I.normalize_player_name_key(player.name)]
                if info then text = text .. string.format(L("marker_player_speed_suffix"), info.speed) end
            end
            lines[#lines + 1] = text
        end
        playersText:SetText(#lines > 0 and table.concat(lines, "\n\n") or L("mj_combat_players_none"))
        playersScroll.scrollChild:SetHeight(math.max(40, playersText:GetStringHeight() + 12))
        local events = UI.GetCombatHistory()
        local eventsText = {}
        for _, event in ipairs(events) do eventsText[#eventsText + 1] = historyText(event) end
        logText:SetText(#eventsText > 0 and table.concat(eventsText, "\n\n") or L("mj_combat_history_empty"))
        logScroll.scrollChild:SetHeight(math.max(40, logText:GetStringHeight() + 12))
        refreshing = false
    end

    for _, scroll in ipairs({ playersScroll, logScroll }) do
        local lastWidth
        scroll.scrollChild:HookScript("OnSizeChanged", function(_, width)
            if width == lastWidth then return end
            lastWidth = width
            panel.Refresh()
        end)
    end
    start:SetScript("OnClick", function()
        applyDuration(); applyYards()
        local ok, reason = UI.StartCombatFlow(ally:GetChecked() and "ally" or "enemy", UI.GetCombatTurnDuration())
        if not ok then I.l_print(reason == "already_started" and "mj_combat_already_started" or "mj_group_required") end
        panel.Refresh()
    end)
    nextTurn:SetScript("OnClick", function()
        applyDuration(); applyYards()
        if not UI.AdvanceCombatFlow() then I.l_print("mj_combat_not_started") end
        panel.Refresh()
    end)
    stop:SetScript("OnClick", function()
        if not UI.StopCombatFlow() then I.l_print("mj_combat_not_started") end
        panel.Refresh()
    end)
    clearLog:SetScript("OnClick", function()
        local history = UI.GetCombatHistory()
        for i = #history, 1, -1 do history[i] = nil end
        panel.Refresh()
    end)
    UI.RefreshCombatModal = panel.Refresh
    -- Reconstruire la liste lors d’un changement d’apparence, pas pendant le cycle RGB.
    UI.Theme:Track(playersText, function(self, c)
        self:SetTextColor(UI.Theme.RGBA(c.TEXT))
        panel.Refresh()
    end, true)
    panel:HookScript("OnShow", panel.Refresh)
    panel.SelectTab("requests")
    return panel
end
