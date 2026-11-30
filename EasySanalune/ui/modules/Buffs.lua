local L = _G.EasySanaluneLocale.get
local UI = _G.EasySanaluneUI

UI.RegisterModule("Buffs", {
    title = L("module_buffs_title"), icon = "macros", tooltip = L("module_buffs_tooltip"),
    Build = function(panel)
        UI.BuffsHost = panel
        UI.Buffs.EnsureWindow(panel)
    end,
    OnShow = function()
        UI.Buffs.RefreshList()
        UI.BUFFS_FRAME:Show()
    end,
})
