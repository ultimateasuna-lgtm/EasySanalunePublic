local L = _G.EasySanaluneLocale.get
local UI = _G.EasySanaluneUI
local W = UI.Widgets

UI.RegisterModule("Rands", {
    title = L("module_rands_title"), icon = "commands", tooltip = L("module_rands_tooltip"),
    Build = function(parent)
        UI.build_body(parent)
        UI.buttonAddElem = UI.make_elem_add(UI.header)
        UI.buttonAddElem:SetPoint("TOPRIGHT", -12, -6)
        UI.buttonAddSection = UI.make_section_add(UI.header)
        UI.buttonAddSection:SetPoint("RIGHT", UI.buttonAddElem, "LEFT", -6, 0)
        UI.PlayerDefenseQueueButton = W.NewButton(UI.header, "", 104, UI.ShowPlayerDefenseQueue)
        UI.PlayerDefenseQueueButton:SetPoint("TOPLEFT", 12, -42)
        W.Tooltip(UI.PlayerDefenseQueueButton, L("player_defenses_tooltip"))
        UI.RefreshPlayerDefenseQueue()
        local resources, extra = UI.BuildResourceButtons(UI.header)
        resources:SetPoint("TOPLEFT", 122, -42)
        extra:SetPoint("LEFT", resources, "RIGHT", 6, 0)
        local search = _G.StdUi:SimpleEditBox(UI.header, 240, 22, "")
        search:SetPoint("TOPRIGHT", -12, -44)
        W.Label(UI.header, L("modal_search"), 10):SetPoint("RIGHT", search, "LEFT", -8, 0)
        W.EditBox(search)
        W.Tooltip(search, L("rands_search_placeholder"))
        local revision = 0
        search:HookScript("OnTextChanged", function(self, userInput)
            local query = self:GetText() or ""
            if not userInput then return end
            revision = revision + 1
            local captured = revision
            C_Timer.After(0.15, function()
                if captured ~= revision then return end
                UI.randSearch = query
                UI.REFRESH()
            end)
        end)
        search:SetScript("OnEscapePressed", function(self)
            self:SetText("")
            self:ClearFocus()
            UI.randSearch = ""
            UI.REFRESH()
        end)
        UI.RandSearchBox = search
    end,
})
