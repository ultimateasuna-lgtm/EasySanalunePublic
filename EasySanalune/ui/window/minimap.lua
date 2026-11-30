local L = _G.EasySanaluneLocale.get
local UI = _G.EasySanaluneUI

---@type EasySanaluneState
local STATE = (_G.EasySanaluneStateLib and _G.EasySanaluneStateLib.DEF_STATE) or {}

---@param state EasySanaluneState
UI.init_minimap = function(state)
  STATE = state
  local icon = _G.EasySanaluneMinimapButton_Icon
  if icon then UI.Theme:Track(icon, function(self, c) self:SetVertexColor(UI.Theme.RGBA(c.ACCENT)) end) end
  local border = _G.EasySanaluneMinimapButton_Border
  if border then UI.Theme:Track(border, function(self, c) self:SetVertexColor(UI.Theme.RGBA(c.BORDER_FOCUS)) end) end
  local button = _G.EasySanaluneMinimapButton
  local highlight = button and button:GetHighlightTexture()
  if highlight then UI.Theme:Track(highlight, function(self, c) self:SetVertexColor(UI.Theme.RGBA(c.ACCENT)) end) end
  UI.MinimapButton_Reposition()
end

local EasySanaluneMinimap = {}
_G.EasySanaluneMinimap = EasySanaluneMinimap

function EasySanaluneMinimap.MinimapButton_Reposition()
  local minimapButton = rawget(_G, "EasySanaluneMinimapButton")
  if not STATE or not minimapButton then
    return
  end
  minimapButton:SetPoint("TOPLEFT", "Minimap", "TOPLEFT", 52 - (80 * cos(STATE.minimap_button_pos)),
    (80 * sin(STATE.minimap_button_pos)) - 52)
end

UI.MinimapButton_Reposition = EasySanaluneMinimap.MinimapButton_Reposition

function EasySanaluneMinimap.MinimapButton_DraggingFrame_OnUpdate()
  if not STATE then
    return
  end
  local xpos, ypos = GetCursorPosition()
  local xmin, ymin = Minimap:GetLeft(), Minimap:GetBottom()

  xpos = xmin - xpos / UIParent:GetScale() + 70
  ypos = ypos / UIParent:GetScale() - ymin - 70

  STATE.minimap_button_pos = math.deg(math.atan2(ypos, xpos))
  EasySanaluneMinimap.MinimapButton_Reposition()
end

function EasySanaluneMinimap.MinimapButton_OnEnter(self)
  if (self.dragging) then
    return
  end
  UI.Tooltip:SetOwner(self or UIParent, "ANCHOR_LEFT")
  EasySanaluneMinimap.MinimapButton_Details(UI.Tooltip)
end

function EasySanaluneMinimap.MinimapButton_Details(tt, ldb)
  tt:ClearLines()
  local title = L("minimap_title")
  if tt.SetThemeText then tt:SetThemeText(title, "TEXT_ACCENT")
  else tt:SetText(title, UI.Theme.RGB(UI.Theme:Get().TEXT_ACCENT)) end
  UI.Widgets.TooltipLine(tt, L("minimap_tooltip"), "TEXT")
  tt:Show()
end

function EasySanaluneMinimap.MinimapButton_OnClick(button)
  if not STATE or not UI.MAIN_FRAME then return end
  button = button or GetMouseButtonClicked()
  if button == "LeftButton" then
    UI.ToggleWindow()
  elseif button == "RightButton" then
    UI.OpenModule("Settings")
  elseif button == "MiddleButton" then
    UI.ResetWindow()
    UI.EXPAND()
  end
end
