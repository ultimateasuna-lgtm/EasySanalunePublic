local L = _G.EasySanaluneLocale.get
local UI = _G.EasySanaluneUI
local W, T = UI.Widgets, UI.Theme

function UI.RefreshMJModule()
    local module = UI.GetModule("MJ")
    if not module or not module.panel then return end
    local enabled = UI._internals.getState().mj_enabled
    module.panel.gate:SetShown(not enabled)
    module.panel.host:SetShown(enabled and true or false)
    if enabled then
        UI.CreateMJPanel(module.panel.host)
        UI.RefreshMJPanel()
    end
end

UI.RegisterModule("MJ", {
    title = L("module_mj_title"), icon = "tickets", tooltip = L("module_mj_tooltip"),
    Build = function(panel)
        panel.host = CreateFrame("Frame", nil, panel)
        panel.host:SetAllPoints(panel)
        UI.MJModuleHost = panel.host
        panel.gate = CreateFrame("Frame", nil, panel)
        panel.gate:SetAllPoints(panel)
        local title = W.Label(panel.gate, L("mj_gate_heading"), 24, true, T.FONT_HEAD)
        title:SetPoint("CENTER", panel.gate, "CENTER", 0, 60)
        local text = W.Label(panel.gate, L("mj_gate_description"), 12)
        text:SetPoint("TOP", title, "BOTTOM", 0, -18)
        local enable = W.NewButton(panel.gate, L("mj_gate_enable"), 190, function() UI.mjToggle:SetChecked(true) end, true)
        enable:SetPoint("TOP", text, "BOTTOM", 0, -22)
        panel.enableButton = enable
    end,
    OnShow = UI.RefreshMJModule,
})
