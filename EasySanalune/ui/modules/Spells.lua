local UI = _G.EasySanaluneUI
local L = _G.EasySanaluneLocale.get

UI.RegisterModule("Spells", {
  title = L("module_spells_title"), icon = "book", tooltip = L("module_spells_tooltip"),
  Build = function(panel) UI.Spells.Build(panel) end,
  OnShow = function() UI.Spells.Refresh() end,
})
