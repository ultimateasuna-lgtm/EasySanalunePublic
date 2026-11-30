-- EasySanalune - Gestion du bouton de minicarte
-- Développement et maintenance : Cylliha

local UI = _G.EasySanaluneUI
local L = _G.EasySanaluneLocale.get

local state
local button

local function reposition()
    if not button or not state then return end

    local angle = math.rad(tonumber(state.minimap_button_pos) or 25)
    local radiusX = Minimap:GetWidth() / 2 + 10
    local radiusY = Minimap:GetHeight() / 2 + 10

    button:ClearAllPoints()
    button:SetPoint(
        "CENTER", Minimap, "CENTER",
        -math.cos(angle) * radiusX,
        math.sin(angle) * radiusY
    )
end

local function updatePosition()
    if not state then return end

    local centerX, centerY = Minimap:GetCenter()
    if not centerX or not centerY then return end

    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()

    local x = centerX - cursorX / scale
    local y = cursorY / scale - centerY

    state.minimap_button_pos = math.deg(math.atan2(y, x))

    reposition()
end

local function showTooltip(self)
    if self.dragging then return end

    local tooltip = UI.Tooltip

    tooltip:SetOwner(self, "ANCHOR_LEFT")
    tooltip:ClearLines()
    tooltip:SetThemeText(L("minimap_title"), "TEXT_ACCENT")

    UI.Widgets.TooltipLine(
        tooltip,
        L("minimap_tooltip"),
        "TEXT"
    )

    tooltip:Show()
end

local function handleClick(self, mouseButton)
    if self.dragging or not UI.MAIN_FRAME then return end

    if mouseButton == "LeftButton" then
        UI.ToggleWindow()

    elseif mouseButton == "RightButton" then
        UI.OpenModule("Settings")

    elseif mouseButton == "MiddleButton" then
        UI.ResetWindow()
        UI.EXPAND()
    end
end

local function createButton()
    local frame = CreateFrame(
        "Button",
        "EasySanaluneMinimapButton",
        Minimap
    )

    frame:SetSize(33, 33)
    frame:EnableMouse(true)
    frame:SetMovable(true)

    frame:RegisterForClicks(
        "LeftButtonUp",
        "RightButtonUp",
        "MiddleButtonUp"
    )

    frame:RegisterForDrag("LeftButton", "RightButton")

    -- Logo de l'addon
    local icon = frame:CreateTexture(nil, "ARTWORK")

    icon:SetSize(21, 21)
    icon:SetPoint("CENTER", frame, "CENTER")
    icon:SetTexture(
        "Interface\\AddOns\\EasySanalune\\Icons\\Holo\\logo"
    )

    -- Bordure de la minicarte
    local border = frame:CreateTexture(nil, "OVERLAY")

    border:SetSize(56, 56)
    border:SetPoint("TOPLEFT", frame, "TOPLEFT")
    border:SetTexture(
        "Interface\\Minimap\\MiniMap-TrackingBorder"
    )

    -- Surbrillance au survol
    frame:SetHighlightTexture(
        "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight",
        "ADD"
    )

    local highlight = frame:GetHighlightTexture()

    -- Intégration au thème dynamique
    UI.Theme:Track(icon, function(texture, colors)
        texture:SetVertexColor(UI.Theme.RGBA(colors.ACCENT))
    end)

    UI.Theme:Track(border, function(texture, colors)
        texture:SetVertexColor(UI.Theme.RGBA(colors.BORDER_FOCUS))
    end)

    if highlight then
        UI.Theme:Track(highlight, function(texture, colors)
            texture:SetVertexColor(UI.Theme.RGBA(colors.ACCENT))
        end)
    end

    -- Interactions
    frame:SetScript("OnClick", handleClick)
    frame:SetScript("OnEnter", showTooltip)

    frame:SetScript("OnLeave", function()
        UI.Tooltip:Hide()
    end)

    frame:SetScript("OnDragStart", function(self)
        self.dragging = true

        UI.Tooltip:Hide()
        self:LockHighlight()
        self:SetScript("OnUpdate", updatePosition)
    end)

    frame:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self.dragging = false
        self:UnlockHighlight()

        updatePosition()
    end)

    frame:Show()

    return frame
end

UI.MinimapButton_Reposition = reposition

UI.init_minimap = function(savedState)
    state = savedState

    if not button then
        button = createButton()
        Minimap:HookScript("OnSizeChanged", reposition)
    end

    reposition()
end