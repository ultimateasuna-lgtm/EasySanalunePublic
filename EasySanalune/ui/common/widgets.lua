local L = _G.EasySanaluneLocale.get
-- Apparence adaptée d’EbonholdGM avec BackdropTemplate et StdUi pour le client 9.2.7.
local UI = _G.EasySanaluneUI
local T = UI.Theme
local W = {}
UI.Widgets = W

-- Maintenir les dialogues au-dessus de la fenêtre principale, y compris à la réouverture d’un éditeur.
-- Recalculer les niveaux évite de les augmenter à chaque clic.
local dialogOrder = {}
local function forget_dialog(frame)
    for i = #dialogOrder, 1, -1 do
        if dialogOrder[i] == frame then table.remove(dialogOrder, i) end
    end
end

function W.RaiseDialog(frame)
    if not frame then return end
    forget_dialog(frame)
    dialogOrder[#dialogOrder + 1] = frame
    for i, dialog in ipairs(dialogOrder) do
        dialog:SetFrameStrata("FULLSCREEN_DIALOG")
        dialog:SetFrameLevel(200 + i * 40)
    end
end

function W.DialogSurface(frame)
    T:RoundFrame(frame, 12)
    T:Track(frame, function(dialog, colors)
        local r, g, b = T.RGB(colors.BG_PANEL)
        dialog:SetBackdropColor(r, g, b, 1)
        dialog:SetBackdropBorderColor(T.RGBA(colors.BORDER))
    end)
end

function W.MenuRow(row, target)
    local highlight = row:CreateTexture(nil, "BACKGROUND")
    highlight:SetAllPoints(row)
    highlight:SetTexture(T.TEX.WHITE)
    T:Color(highlight, "SetVertexColor", "BG_ROW_HOV")
    highlight:Hide()
    target = target or row
    target:HookScript("OnEnter", function() highlight:Show() end)
    target:HookScript("OnLeave", function() highlight:Hide() end)
    target:HookScript("OnHide", function() highlight:Hide() end)
end

function W.MenuButton(parent, text, width, height, selected)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    button.text = W.Label(button, text, 11, selected)
    button.text:SetPoint("LEFT", 6, 0)
    button.text:SetPoint("RIGHT", -6, 0)
    button.text:SetWordWrap(false)
    button:SetFontString(button.text)
    W.MenuRow(button)
    return button
end

function W.Dialog(frame)
    if not frame or frame.esDialog then return end
    frame.esDialog = true
    W.DialogSurface(frame)
    frame:SetToplevel(true)
    hooksecurefunc(frame, "Show", W.RaiseDialog)
    frame:HookScript("OnMouseDown", W.RaiseDialog)
    frame:HookScript("OnHide", forget_dialog)
    W.RaiseDialog(frame)
end

local confirmations = {}
function W.ShowConfirmation(which, arg1, arg2, data)
    local definition = StaticPopupDialogs[which]
    if not definition then return end
    local popup = confirmations[which]
    if not popup then
        local index = 1
        for _ in pairs(confirmations) do index = index + 1 end
        popup = UI._internals.create_themed_draggable_modal("EasySanaluneConfirmation" .. index,
            460, 144, 400, "confirmation_" .. which, true)
        confirmations[which] = popup
        local function finish(accepted)
            local current, payload = popup.definition, popup.data
            popup:Hide()
            local callback = current and (accepted and current.OnAccept or (not accepted and current.OnCancel))
            if callback then callback(popup, payload) end
        end
        W.Label(popup, L("common_confirmation"), 15, true, T.FONT_HEAD):SetPoint("TOPLEFT", 16, -12)
        popup.text = W.Label(popup, "", 12)
        popup.text:SetPoint("TOPLEFT", 16, -42)
        popup.text:SetWidth(428)
        popup.button1 = W.NewButton(popup, "", 130, function() finish(true) end, true)
        popup.button1:SetPoint("BOTTOMRIGHT", -16, 14)
        popup.button2 = W.NewButton(popup, "", 130, function() finish(false) end)
        popup.button2:SetPoint("RIGHT", popup.button1, "LEFT", -10, 0)
        W.CloseButton(popup, function() finish(false) end)
    end
    popup.which, popup.definition, popup.data = which, definition, data
    local text = tostring(definition.text or "")
    if arg1 ~= nil then text = string.format(text, arg1, arg2) end
    popup.text:SetText(text)
    local height = math.max(32, popup.text:GetStringHeight())
    popup.text:SetHeight(height)
    popup:SetHeight(height + 104)
    popup.button1:SetText(definition.button1 or L("common_confirm"))
    popup.button2:SetText(definition.button2 or L("common_cancel"))
    popup.button2:SetShown(definition.button2 ~= nil)
    popup:Show()
    return popup
end

function W.Accent(alpha)
    local a = T:Get().ACCENT
    return a[1], a[2], a[3], (alpha or 1) * (a[4] or 1)
end

function W.Font(fs, accent, size, family)
    if not fs then return end
    T:ClearColors(fs)
    fs:SetFont(family or T.FONT_NORMAL, size or 11)
    fs:SetShadowColor(0, 0, 0, 0.8)
    fs:SetShadowOffset(1, -1)
    T:Track(fs, function(self, c)
        self:SetTextColor(T.RGBA(c[accent and "TEXT_ACCENT" or "TEXT"]))
    end)
end

function W.Label(parent, text, size, accent, family)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    W.Font(fs, accent, size, family)
    fs:SetText(text or "")
    fs:SetJustifyH("LEFT")
    return fs
end

local borderedButtons = setmetatable({}, { __mode = "k" })

local function layout_border(frame)
    local border = frame.esBorder
    if not border then return end
    local pixel = T.Pixel(frame)
    -- Désactiver l’alignement automatique des sommets, même pour le trait le plus fin.
    local stroke = T.BorderWidth(frame)
    border.stroke = stroke
    border.lastLeft, border.lastTop, border.lastScale = frame:GetLeft(), frame:GetTop(), frame:GetEffectiveScale()
    local left, right, bottom, top = frame:GetLeft(), frame:GetRight(), frame:GetBottom(), frame:GetTop()
    -- Le contour unique est tracé entièrement à l’intérieur du cadre.
    local l, r, b, t = 0, 0, 0, 0
    if left and right and bottom and top then
        -- Arrondir vers l’intérieur pour garder le bord du contenu visible dans la zone de défilement.
        l = math.max(0, math.ceil(left / pixel - 0.000001) * pixel - left)
        r = math.max(0, right - math.floor(right / pixel + 0.000001) * pixel)
        b = math.max(0, math.ceil(bottom / pixel - 0.000001) * pixel - bottom)
        t = math.max(0, top - math.floor(top / pixel + 0.000001) * pixel)
    end
    border.top:SetPoint("TOPLEFT", frame, "TOPLEFT", l, -t)
    border.top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -r, -t)
    border.top:SetHeight(stroke)
    border.bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", l, b)
    border.bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -r, b)
    border.bottom:SetHeight(stroke)
    border.left:SetPoint("TOPLEFT", frame, "TOPLEFT", l, -t - stroke)
    border.left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", l, b + stroke)
    border.left:SetWidth(stroke)
    border.right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -r, -t - stroke)
    border.right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -r, b + stroke)
    border.right:SetWidth(stroke)
    if border.content then
        border.content:ClearAllPoints()
        border.content:SetPoint("TOPLEFT", frame, "TOPLEFT", l + stroke, -t - stroke)
        border.content:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -r - stroke, b + stroke)
        border.content:SetSize(math.max(0, frame:GetWidth() - l - r - 2 * stroke), math.max(0, frame:GetHeight() - t - b - 2 * stroke))
    end
    local shown = border.enabled and frame:GetWidth() - l - r >= stroke * 2
        and frame:GetHeight() - t - b >= stroke * 2
    for _, edge in ipairs(border.edges) do
        local enabled = not border.sides or border.sides[edge.esBorderSide]
        edge:SetShown(shown and border.color[4] > 0 and enabled)
    end
end

function W.Border(frame)
    if not frame or frame.esBorder or frame._round or not frame.SetBackdropBorderColor then return end
    local backdrop = frame:GetBackdrop()
    local r, g, b, a = 0, 0, 0, 0
    if backdrop then r, g, b, a = frame:GetBackdropBorderColor() end
    local border = { edges = {}, color = { r or 0, g or 0, b or 0, a or 1 }, enabled = backdrop and backdrop.edgeFile and true or false }
    frame.esBorder = border
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(frame)
    overlay:SetFrameLevel(frame:GetFrameLevel() + 20)
    overlay:EnableMouse(false)
    border.overlay = overlay
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
        local edge = overlay:CreateTexture(nil, "OVERLAY", nil, 7)
        edge:SetTexture(T.TEX.WHITE)
        if edge.SetSnapToPixelGrid then edge:SetSnapToPixelGrid(false) end
        if edge.SetTexelSnappingBias then edge:SetTexelSnappingBias(0) end
        border[side] = edge
        edge.esBorderSide = side
        border.edges[#border.edges + 1] = edge
    end
    local nativeBackdrop = frame.SetBackdrop
    local bg = backdrop and { frame:GetBackdropColor() }
    frame.SetBackdropBorderColor = function(self, red, green, blue, alpha)
        border.color = { red or 0, green or 0, blue or 0, alpha == nil and 1 or alpha }
        for _, edge in ipairs(border.edges) do
            edge:SetVertexColor(red, green, blue)
            edge:SetAlpha(border.color[4])
        end
        layout_border(self)
    end
    frame.GetBackdropBorderColor = function() return unpack(border.color) end
    frame.SetBackdrop = function(self, info)
        border.enabled = info and info.edgeFile and true or false
        -- Retirer la bordure native. Une simple transparence laisserait réapparaître un second contour
        -- lors de la reconstruction du fond.
        nativeBackdrop(self, nil)
        if info then
            local background = {}
            for key, value in pairs(info) do
                if key ~= "edgeFile" and key ~= "edgeSize" then background[key] = value end
            end
            nativeBackdrop(self, background)
        end
        layout_border(self)
    end
    frame:HookScript("OnShow", layout_border)
    frame:HookScript("OnSizeChanged", layout_border)
    hooksecurefunc(frame, "SetFrameLevel", function(self)
        overlay:SetFrameLevel(self:GetFrameLevel() + 20)
    end)
    borderedButtons[frame] = true
    frame:SetBackdrop(backdrop)
    if bg then frame:SetBackdropColor(unpack(bg)) end
    frame:SetBackdropBorderColor(r, g, b, a)
end

function W.BorderContent(frame)
    W.Border(frame)
    if not frame.esBorder then return frame end
    local border = frame.esBorder
    if not border.content then
        border.content = CreateFrame("Frame", nil, frame)
        border.content:SetFrameLevel(frame:GetFrameLevel() + 1)
        border.content:EnableMouse(false)
        layout_border(frame)
    end
    return border.content
end

function W.RefreshBorders()
    for frame in pairs(borderedButtons) do
        if frame:IsVisible() then layout_border(frame) end
    end
end

local borderEvents = CreateFrame("Frame")
borderEvents:RegisterEvent("UI_SCALE_CHANGED")
borderEvents:RegisterEvent("DISPLAY_SIZE_CHANGED")
borderEvents:SetScript("OnEvent", function()
    T:RefreshRoundButtons()
    T:RefreshNativeBorders()
    for frame in pairs(borderedButtons) do
        if frame:IsVisible() then layout_border(frame) end
    end
end)
local borderElapsed = 0
borderEvents:SetScript("OnUpdate", function(_, elapsed)
    borderElapsed = borderElapsed + elapsed
    if borderElapsed < 0.1 then return end
    borderElapsed = 0
    -- Le défilement ne déclenche pas OnSizeChanged. Réajuster uniquement les contours déplacés.
    for frame in pairs(borderedButtons) do
        local border = frame.esBorder
        if frame:IsVisible() and (border.lastLeft ~= frame:GetLeft() or border.lastTop ~= frame:GetTop()
            or border.lastScale ~= frame:GetEffectiveScale()) then layout_border(frame) end
    end
end)

function W.Panel(frame, soft, noShading)
    if not frame then return end
    frame.esThemed = true
    if frame.SetBackdrop then frame:SetBackdrop(T.BACKDROP_FLAT) end
    T:ClearColors(frame)
    if frame:GetObjectType() == "Button" then W.Border(frame) end
    T:Track(frame, function(self, c)
        if self.SetBackdropColor then self:SetBackdropColor(T.RGBA(c[soft and "BG_ROW" or "BG_PANEL"])) end
        if self.SetBackdropBorderColor then self:SetBackdropBorderColor(T.RGBA(c.BORDER)) end
    end)
end

function W.ListRow(row, category)
    row:SetBackdrop(T.BACKDROP_FLAT)
    W.Border(row)
    row.esListRow = { category = category and true or false, hovered = false }
    -- Les lignes cliquables gardent leur contour même quand la souris les quitte.
    row.esBorder.sides = nil
    T:Track(row, function(self, c)
        local style = self.esListRow
        local background = style.hovered and "BG_ROW_HOV" or (style.category and "TAB_ACTIVE" or "BG_ROW")
        self:SetBackdropColor(T.RGBA(c[background]))
        self:SetBackdropBorderColor(T.RGBA(c[style.hovered and "BORDER_FOCUS" or "BORDER_SEP"]))
    end)
end

function W.HoverActions(row, actions, onChanged)
    row:EnableMouse(true)
    for _, button in ipairs(actions) do
        button:SetFrameLevel(row:GetFrameLevel() + 12)
    end
    local shown
    local function set_visible(visible, force)
        if visible == shown and not force then return end
        shown = visible
        for _, button in ipairs(actions) do button:SetShown(visible) end
        if row.esListRow then
            row.esListRow.hovered = visible
            T._painters[row](row, T:Get())
        end
        if onChanged then onChanged(visible) end
    end
    local function refresh(force)
        local blocked = UI.isResizing or not row:IsVisible()
        local internals = UI._internals
        if internals and internals.is_any_menu_open and internals.is_any_menu_open() then blocked = true end
        local hovered = not blocked and row:IsMouseOver()
        if not blocked and not hovered then
            for _, button in ipairs(actions) do
                if button:IsShown() and button:IsMouseOver() then hovered = true; break end
            end
        end
        set_visible(hovered and true or false, force)
    end
    local function on_motion() refresh(true) end
    row:HookScript("OnEnter", on_motion)
    row:HookScript("OnLeave", on_motion)
    row:HookScript("OnShow", on_motion)
    row:HookScript("OnHide", function() set_visible(false, true) end)
    for _, button in ipairs(actions) do
        button:HookScript("OnEnter", on_motion)
        button:HookScript("OnLeave", on_motion)
    end
    local elapsed = 0
    row:HookScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= 0.08 then elapsed = 0; refresh(false) end
    end)
    refresh(true)
end

function W.Button(button, primary)
    if not button then return end
    button.esThemed = true
    if button.SetBackdrop then button:SetBackdrop(T.BACKDROP_FLAT) end
    W.Border(button)
    T:ClearColors(button)
    if button.highlightTexture then T:Color(button.highlightTexture, "SetColorTexture", "BORDER_FOCUS") end
    button.esPrimary = primary and true or false
    local function paint(self, c)
        local disabled = self.isDisabled or (self.IsEnabled and not self:IsEnabled())
        local hovered, pressed = self.esHovered and not disabled, self.esPressed and not disabled
        local bg = disabled and "BG_DISABLED" or (pressed and "BG_BTN_PRESS" or (hovered and "BG_BTN_HOV" or "BG_BTN"))
        local border = disabled and "BORDER_SEP" or (hovered and "BUTTON_BORDER_HOVER" or (self.esPrimary and "BUTTON_BORDER_PRIMARY" or "BUTTON_BORDER"))
        self.origBackdropBorderColor = nil
        self:SetBackdropColor(T.RGBA(c[bg]))
        self:SetBackdropBorderColor(T.RGBA(c[border]))
        self.esFill:SetShown(not (disabled or hovered or pressed))
        local bottom, top = c.GRAD_BTN_BOT, c.GRAD_BTN_TOP
        self.esFill:SetGradientAlpha("VERTICAL", bottom[1], bottom[2], bottom[3], bottom[4] or 1, top[1], top[2], top[3], top[4] or 1)
        if not (disabled or hovered or pressed) then T:PaintColors(self, c) end
    end
    if not button.esFill then
        local fill = button:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints(W.BorderContent(button))
        fill:SetTexture(T.TEX.WHITE)
        button.esFill = fill
        button:HookScript("OnEnter", function(self)
            self.esHovered = true
            T._painters[self](self, T:Get())
        end)
        button:HookScript("OnLeave", function(self)
            self.esHovered, self.esPressed = false, false
            T._painters[self](self, T:Get())
        end)
        button:HookScript("OnMouseDown", function(self)
            self.esPressed = true
            T._painters[self](self, T:Get())
        end)
        button:HookScript("OnMouseUp", function(self)
            self.esPressed = false
            T._painters[self](self, T:Get())
        end)
        local function repaint(self)
            if self.IsEnabled then self.isDisabled = not self:IsEnabled() end
            self.esPressed = false
            local painter = T._painters[self]
            if painter then painter(self, T:Get()) end
        end
        hooksecurefunc(button, "Enable", repaint)
        hooksecurefunc(button, "Disable", repaint)
        if button.SetEnabled then hooksecurefunc(button, "SetEnabled", repaint) end
        button:HookScript("OnHide", function(self) self.esHovered, self.esPressed = false, false end)
    end
    local fs = button.text or button.label or (button.GetFontString and button:GetFontString())
    W.Font(fs)
    if fs then
        T:ClearColors(fs)
        T:Track(fs, function(self, c)
            local disabled = button.isDisabled or (button.IsEnabled and not button:IsEnabled())
            self:SetTextColor(T.RGBA(c[disabled and "TEXT_DISABLED" or "BUTTON_TEXT"]))
        end)
    end
    T:Track(button, function(self, c)
        paint(self, c)
        if fs then T._painters[fs](fs, c) end
    end)
end

function W.ChoiceModal(name, title, position, options)
    local modal = UI._internals.create_themed_draggable_modal(name, 330, 58 + #options * 32, 295, position, true)
    W.Label(modal, title, 14, true):SetPoint("TOPLEFT", 14, -12)
    W.CloseButton(modal)
    modal.buttons = {}
    for index, option in ipairs(options) do
        local value = option.value
        local button = W.NewButton(modal, option.label or L(option.labelKey), 300, function()
            modal:Hide()
            modal.callback(value)
        end)
        button:SetPoint("TOPLEFT", 14, -42 - (index - 1) * 32)
        modal.buttons[value] = button
    end
    function modal:Choose(selected, callback, visible)
        self.callback = callback
        local count = 0
        for _, option in ipairs(options) do
            local show = not visible or visible[option.value] == true
            local button = self.buttons[option.value]
            button:SetShown(show)
            if show then
                button:SetPoint("TOPLEFT", 14, -42 - count * 32)
                count = count + 1
            end
            W.Button(button, selected == option.value)
        end
        self:SetHeight(56 + count * 32)
        self:Show()
    end
    return modal
end

function W.NewButton(parent, text, width, onClick, primary)
    local button = _G.StdUi:Button(parent, width or 120, 26, text)
    local label = button:GetFontString()
    if label then
        -- Centrer le libellé sur une ligne et conserver sa hauteur naturelle.
        label:ClearAllPoints()
        label:SetPoint("LEFT", button, "LEFT", 2, 0)
        label:SetPoint("RIGHT", button, "RIGHT", -2, 0)
        label:SetWordWrap(false)
        label:SetDrawLayer("OVERLAY", 7)
    end
    W.Button(button, primary)
    if onClick then button:SetScript("OnClick", onClick) end
    return button
end

function W.EditBox(editBox)
    if not editBox then return end
    editBox.esThemed = true
    if editBox.SetBackdrop then editBox:SetBackdrop(T.BACKDROP_FLAT) end
    W.Border(editBox)
    if editBox.SetFont then editBox:SetFont(T.FONT_NORMAL, 11) end
    T:Track(editBox, function(self, c)
        local disabled = self.isDisabled or (self.IsEnabled and not self:IsEnabled())
        if self.SetBackdropColor then self:SetBackdropColor(T.RGBA(c[disabled and "BG_DISABLED" or "BG_INPUT"])) end
        self.origBackdropBorderColor = nil
        if self.SetBackdropBorderColor then self:SetBackdropBorderColor(T.RGBA(c[disabled and "BORDER_SEP" or (self:HasFocus() and "BORDER_FOCUS" or "BORDER")])) end
        if self.SetTextColor then self:SetTextColor(T.RGBA(c[disabled and "TEXT_DISABLED" or "TEXT"])) end
    end)
    if not editBox.esFocusStyled then
        editBox.esFocusStyled = true
        local function repaint(self)
            if self.IsEnabled then self.isDisabled = not self:IsEnabled() end
            T._painters[self](self, T:Get())
        end
        editBox:HookScript("OnEditFocusGained", repaint)
        editBox:HookScript("OnEditFocusLost", repaint)
        hooksecurefunc(editBox, "Enable", repaint)
        hooksecurefunc(editBox, "Disable", repaint)
        if editBox.SetEnabled then hooksecurefunc(editBox, "SetEnabled", repaint) end
    end
end

function W.MultiLineBox(parent, width, height, limit)
    local box = _G.StdUi:MultiLineBox(parent, width, height, "")
    local edit, viewport = box.editBox, box.scrollFrame
    -- Prend aussi en charge une copie de StdUi déjà enregistrée par un autre addon.
    edit.stdUi, viewport.stdUi = _G.StdUi, _G.StdUi
    edit.target, viewport.target = box, box
    box:SetBackdrop(T.BACKDROP_FLAT)
    W.Border(box)
    edit:SetBackdrop(nil)
    viewport:SetBackdrop(nil)
    edit:SetTextInsets(8, 8, 7, 7)
    edit:SetFont(T.FONT_NORMAL, 12)
    edit:SetMaxLetters(limit or 2000)
    local function paint()
        local c = T:Get()
        box:SetBackdropColor(T.RGBA(c.BG_INPUT))
        box:SetBackdropBorderColor(T.RGBA(c[edit:HasFocus() and "BORDER_FOCUS" or "BORDER"]))
        edit:SetTextColor(T.RGBA(c.TEXT))
        -- Oublier la couleur de survol mémorisée par StdUi après un changement de thème.
        box.origBackdropBorderColor = nil
    end
    T:Track(box, paint)
    edit:HookScript("OnEditFocusGained", paint)
    edit:HookScript("OnEditFocusLost", paint)
    edit:HookScript("OnLeave", paint)
    viewport:HookScript("OnLeave", paint)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    W.Scrollbar(box)
    return box
end

local function hide_legacy_checkbox(checkbox)
    if checkbox.target then
        -- StdUi peut repeindre l’ancienne case au survol ou à la désactivation. Elle reste transparente.
        -- La nouvelle case et l’ancienne partagent le même parent.
        checkbox.target:SetAlpha(0)
    end
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture",
        "GetDisabledTexture", "GetCheckedTexture", "GetDisabledCheckedTexture" }) do
        local texture = checkbox[getter] and checkbox[getter](checkbox)
        if texture then texture:SetAlpha(0); texture:Hide() end
    end
    if checkbox.checkedTexture then checkbox.checkedTexture:SetAlpha(0) end
    if checkbox.disabledCheckedTexture then checkbox.disabledCheckedTexture:SetAlpha(0) end
end

function W.Checkbox(checkbox)
    if not checkbox then return end
    checkbox.esThemed = true
    if checkbox.SetBackdrop then checkbox:SetBackdrop(nil) end
    if checkbox.target and checkbox.target.SetBackdrop then checkbox.target:SetBackdrop(nil) end
    hide_legacy_checkbox(checkbox)
    local name = checkbox.GetName and checkbox:GetName()
    local label = checkbox.text
    if type(label) ~= "table" and type(label) ~= "userdata" then label = nil end
    label = label or checkbox.Text or (name and _G[name .. "Text"])
    W.Font(label)
    if label then
        T:Track(label, function(self, c)
            local disabled = checkbox.isDisabled or (checkbox.IsEnabled and not checkbox:IsEnabled())
            self:SetTextColor(T.RGBA(c[disabled and "TEXT_DISABLED" or "TEXT"]))
        end)
    end
    if label and label.GetStringWidth then
        checkbox:SetWidth(math.max(checkbox:GetWidth(), label:GetStringWidth() + 28))
    end
    if not checkbox.esBox then
        local box = CreateFrame("Frame", nil, checkbox, "BackdropTemplate")
        box:SetSize(14, 14)
        if checkbox.target then
            box:SetPoint("CENTER", checkbox.target, "CENTER", 0, 0)
        else
            box:SetPoint("LEFT", checkbox, "LEFT", 4, 0)
        end
        box:SetFrameLevel(checkbox:GetFrameLevel() + 8)
        box:EnableMouse(false)
        box:SetBackdrop(T.BACKDROP_FLAT)
        W.Border(box)
        checkbox.esBox = box
        local mark = box:CreateTexture(nil, "ARTWORK")
        mark:SetTexture(T.ICON.check)
        mark:SetSize(14, 14)
        mark:SetPoint("CENTER")
        checkbox.esCheckTex = mark
        local function paint(self, c)
            if self.IsEnabled then self.isDisabled = not self:IsEnabled() end
            hide_legacy_checkbox(self)
            local checked = self:GetChecked() and true or false
            self.esBox:SetBackdropColor(T.RGBA(c.BG_INPUT))
            self.esBox:SetBackdropBorderColor(T.RGBA(c[checked and "TOGGLE_ON" or "TOGGLE_OFF"]))
            self.esCheckTex:SetVertexColor(T.RGBA(c.TOGGLE_ON))
            self.esCheckTex:SetShown(checked)
            local disabled = self.isDisabled or (self.IsEnabled and not self:IsEnabled())
            self.esBox:SetAlpha(disabled and 0.45 or 1)
            if label then T._painters[label](label, c) end
        end
        T:Track(checkbox, paint)
        hooksecurefunc(checkbox, "SetChecked", function(self) paint(self, T:Get()) end)
        hooksecurefunc(checkbox, "Enable", function(self) paint(self, T:Get()) end)
        hooksecurefunc(checkbox, "Disable", function(self) paint(self, T:Get()) end)
        if checkbox.SetEnabled then hooksecurefunc(checkbox, "SetEnabled", function(self) paint(self, T:Get()) end) end
        if checkbox:GetObjectType() == "CheckButton" then
            -- WoW bascule déjà la valeur des CheckButton avant d’appeler OnClick.
            checkbox:HookScript("OnClick", function(self) paint(self, T:Get()) end)
        else
            checkbox:SetScript("OnClick", function(self)
                if not self.isDisabled then self:SetChecked(not self:GetChecked()) end
            end)
        end
    end
end

function W.Scrollbar(scroll)
    if not (scroll and scroll.scrollBar) then return end
    local bar = scroll.scrollBar
    -- StdUi dimensionne le contenu une seule fois à sa création. L’ancrer à la zone visible
    -- et ajuster seulement sa largeur pour préserver sa hauteur pendant le redimensionnement.
    if scroll.scrollFrame and scroll.scrollChild and not scroll.esViewportBound then
        scroll.esViewportBound = true
        local viewport, child = scroll.scrollFrame, scroll.scrollChild
        child:ClearAllPoints()
        child:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, 0)
        local function sync_width()
            child:SetWidth(math.max(1, viewport:GetWidth()))
        end
        viewport:HookScript("OnSizeChanged", sync_width)
        scroll:HookScript("OnSizeChanged", sync_width)
        sync_width()
    end
    if not bar.esSlim then
        bar.esSlim = true
        if scroll.scrollFrame then
            -- StdUi actualise la visibilité quand la hauteur du contenu ou de la zone visible change.
            scroll.scrollFrame.scrollBarHideable = true
            local minimum, maximum = bar:GetMinMaxValues()
            bar:SetShown(maximum > minimum)
        end
        if bar.panel and bar.ScrollUpButton and bar.ScrollDownButton then
            -- Le panneau StdUi sert d’ancrage à la barre sans dessiner de cadre.
            if bar.panel.SetBackdrop then bar.panel:SetBackdrop(nil) end
            bar:ClearAllPoints()
            bar:SetPoint("TOP", bar.panel, "TOP")
            bar:SetPoint("BOTTOM", bar.panel, "BOTTOM")
            bar:SetWidth(10)
            for _, button in ipairs({ bar.ScrollUpButton, bar.ScrollDownButton }) do
                button:Hide()
                button:HookScript("OnShow", button.Hide)
            end
        end
        if bar.thumb then bar.thumb:Hide() end
    end
    if bar.SetBackdrop then bar:SetBackdrop({ bgFile = T.TEX.WHITE }) end
    local thumb = bar.ThumbTexture or (bar.GetThumbTexture and bar:GetThumbTexture())
    if thumb then
        thumb:SetSize(10, 24)
        thumb:SetTexture(T.TEX.WHITE)
    end
    T:Track(bar, function(self, c)
        if self.SetBackdropColor then self:SetBackdropColor(T.RGBA(c.SCROLLBAR_BG)) end
        if thumb then thumb:SetVertexColor(T.RGBA(c.SCROLLBAR_THUMB)); thumb:SetAlpha(1) end
    end)
end

function W.ScrollArea(parent, top, bottom)
    local scroll = _G.StdUi:ScrollFrame(parent, 100, 100)
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, top or -8)
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -8, bottom or 8)
    W.Panel(scroll, true)
    T:Track(scroll, function(self)
        self:SetBackdropColor(0, 0, 0, 0)
        self:SetBackdropBorderColor(0, 0, 0, 0)
    end)
    W.Scrollbar(scroll)
    return scroll, scroll.scrollChild
end

function W.Tooltip(button, text)
    button:HookScript("OnEnter", function(self)
        UI.Tooltip:SetOwner(self, "ANCHOR_RIGHT")
        UI.Tooltip:SetThemeText(text, "ACCENT")
        UI.Tooltip:Show()
    end)
    button:HookScript("OnLeave", function() UI.Tooltip:Hide() end)
end

function W.TooltipLine(tooltip, text, key, wrap)
    if tooltip == UI.Tooltip then tooltip:AddThemeLine(text, key or "TEXT", wrap); return end
    local r, g, b = T.RGB(T:Get()[key or "TEXT"])
    tooltip:AddLine(text, r, g, b, wrap)
end

function W.TooltipPair(tooltip, label, text)
    if tooltip == UI.Tooltip then tooltip:AddThemePair(label, text); return end
    local l, r = T:Get().TEXT_DIM, T:Get().TEXT
    tooltip:AddDoubleLine(label, text, l[1], l[2], l[3], r[1], r[2], r[3])
end

-- L’infobulle propre à l’addon suit la palette en direct. L’infobulle partagée du jeu
-- reste disponible pour les unités et les autres addons avec son apparence habituelle.
do
    local tip = CreateFrame("Frame", "EasySanaluneTooltip", UIParent, "BackdropTemplate")
    UI.Tooltip = tip
    tip:Hide()
    tip:SetFrameStrata("TOOLTIP")
    tip:SetFrameLevel(1000)
    tip:SetClampedToScreen(true)
    tip:EnableMouse(false)
    tip:SetScript("OnUpdate", function(self)
        if not self.owner or not self.owner:IsVisible() then self:Hide() end
    end)
    W.Panel(tip)
    W.Border(tip)
    tip.entries, tip.lines = {}, {}
    function tip:SetOwner(owner, anchor)
        self.owner = owner
        self:ClearAllPoints()
        if anchor == "ANCHOR_LEFT" then self:SetPoint("TOPRIGHT", owner, "TOPLEFT", -10, 0)
        else self:SetPoint("TOPLEFT", owner, "TOPRIGHT", 10, 0) end
    end
    function tip:IsOwned(owner) return self.owner == owner end
    function tip:ClearLines()
        self.entries = {}
        for _, line in ipairs(self.lines) do line.left:Hide(); line.right:Hide() end
    end
    function tip:AddThemeLine(text, key, wrap)
        self.entries[#self.entries + 1] = { text = tostring(text or ""), key = T.COLOR_KEYS[key] and key or "TEXT" }
    end
    function tip:AddThemePair(label, text)
        self.entries[#self.entries + 1] = { text = tostring(label), right = tostring(text), key = "TEXT_DIM" }
    end
    function tip:SetThemeText(text, key)
        self:ClearLines()
        self:AddThemeLine(text, key or "TEXT")
    end
    function tip:SetText(text) self:SetThemeText(text, "ACCENT") end
    function tip:AddLine(text) self:AddThemeLine(text, "TEXT") end
    function tip:AddDoubleLine(label, text) self:AddThemePair(label, text) end
    local nativeShow = tip.Show
    function tip:Show()
        local width = 140
        local maxWidth = math.max(140, math.min(640, UIParent:GetWidth() - 32))
        for index, entry in ipairs(self.entries) do
            local line = self.lines[index]
            if not line then
                line = { left = W.Label(self, "", 11), right = W.Label(self, "", 11) }
                line.right:SetJustifyH("RIGHT")
                self.lines[index] = line
            end
            line.left:SetWidth(1000)
            line.right:SetWidth(1000)
            line.left:SetHeight(0); line.right:SetHeight(0)
            line.left:SetWordWrap(true); line.right:SetWordWrap(true)
            if line.left.SetNonSpaceWrap then line.left:SetNonSpaceWrap(true); line.right:SetNonSpaceWrap(true) end
            line.left:SetText(entry.text)
            line.right:SetText(entry.right or "")
            width = math.max(width, line.left:GetStringWidth() + (entry.right and line.right:GetStringWidth() + 14 or 0) + 20)
        end
        width = math.min(maxWidth, width)
        local y = 10
        for index, entry in ipairs(self.entries) do
            local line = self.lines[index]
            local rightWidth = entry.right and math.min(width / 2, line.right:GetStringWidth()) or 0
            line.left:ClearAllPoints()
            line.left:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -y)
            line.left:SetWidth(math.max(40, width - 20 - (entry.right and rightWidth + 14 or 0)))
            line.right:ClearAllPoints()
            line.right:SetPoint("TOPRIGHT", self, "TOPRIGHT", -10, -y)
            line.right:SetWidth(rightWidth)
            local height = math.ceil(math.max(14, line.left:GetStringHeight(), entry.right and line.right:GetStringHeight() or 0)) + 2
            line.left:SetHeight(height); line.right:SetHeight(height)
            local key = entry.key
            T:Track(line.left, function(fs, c) fs:SetTextColor(T.RGBA(c[key])) end)
            T:Track(line.right, function(fs, c) fs:SetTextColor(T.RGBA(c.TEXT)) end)
            line.left:Show(); line.right:SetShown(entry.right ~= nil)
            y = y + height + 4
        end
        self:SetSize(width, y + 6)
        T._painters[self](self, T:Get())
        nativeShow(self)
    end
end

function W.IconButton(parent, icon, size, onClick, tooltip)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(size or 24, size or 24)
    local tex = button:CreateTexture(nil, "ARTWORK")
    tex:SetSize((size or 24) - 6, (size or 24) - 6)
    tex:SetPoint("CENTER")
    tex:SetTexture(T.ICON[icon] or icon)
    T:Track(tex, function(self, c)
        self:SetVertexColor(T.RGBA(c[button.esIconHover and (icon == "close" and "DANGER" or "ACCENT") or "TEXT_DIM"]))
    end)
    button:HookScript("OnEnter", function()
        button.esIconHover = true
        T._painters[tex](tex, T:Get())
    end)
    button:HookScript("OnLeave", function()
        button.esIconHover = false
        T._painters[tex](tex, T:Get())
    end)
    button:SetScript("OnClick", onClick)
    button.icon = tex
    if tooltip then W.Tooltip(button, tooltip) end
    return button
end

function W.CloseButton(parent, onClick, options)
    local opts = options or {}
    local button = W.IconButton(parent, "close", tonumber(opts.size) or 20, function(self)
        if onClick then onClick(self) else (opts.hideTarget or parent):Hide() end
    end, L("common_close"))
    button:SetPoint(opts.point or "TOPRIGHT", opts.relativeTo or parent, opts.relativePoint or opts.point or "TOPRIGHT", opts.xOffset or -6, opts.yOffset or -6)
    button:SetFrameLevel(parent:GetFrameLevel() + (opts.frameLevelOffset or 12))
    local handle = opts.dragHandle or parent.dragHandle
    if handle then
        handle:ClearAllPoints()
        handle:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
        handle:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -30, 0)
        handle:SetHeight(24)
    end
    return button
end

-- Appliquer aussi la palette aux contrôles StdUi imbriqués dans les zones de défilement.
function UI.UpdateStdUiTheme()
    local lib = _G.StdUi
    if not (lib and lib.config) then return end
    local c = T:Get()
    local function rgba(color)
        return { r = color[1], g = color[2], b = color[3], a = color[4] or 1 }
    end
    local bg = lib.config.backdrop
    bg.panel, bg.slider = rgba(c.BG_PANEL), rgba(c.BG_INPUT)
    bg.button, bg.buttonDisabled = rgba(c.BG_BTN), rgba(c.BG_DISABLED)
    bg.highlight, bg.border = rgba(c.BG_ROW_HOV), rgba(c.BORDER)
    bg.borderDisabled = rgba(c.BORDER_SEP)
    lib.config.font.color.normal = rgba(c.TEXT)
    lib.config.font.color.header = rgba(c.TEXT_ACCENT)
    lib.config.font.color.disabled = rgba(c.TEXT_DISABLED)
    lib.config.progressBar.color = rgba(c.ACCENT)
    lib.config.highlight.color = rgba(c.BORDER_FOCUS)
end

-- StdUi est partagé. Seuls les descendants de nos fenêtres, y compris les dialogues
-- sans nom identifiés par W.Panel, doivent recevoir ce thème.
function UI.InstallStdUiThemeHooks()
    local lib = _G.StdUi
    if not lib or UI.stdUiThemeHooks then return end
    UI.stdUiThemeHooks = true
    local function owned(widget)
        for _ = 1, 64 do
            if not widget then return false end
            local name = widget.GetName and widget:GetName()
            if widget.esThemed or (name and name:match("^EasySanalune")) then return true end
            widget = widget.GetParent and widget:GetParent()
        end
        return false
    end
    local backdropKeys = { panel = "BG_PANEL", slider = "BG_INPUT", button = "BG_BTN", buttonDisabled = "BG_DISABLED",
        highlight = "BG_ROW_HOV", border = "BORDER", borderDisabled = "BORDER_SEP" }
    hooksecurefunc(lib, "ApplyBackdrop", function(_, frame, bg, border)
        if not owned(frame) then return end
        if frame.highlightTexture then T:Color(frame.highlightTexture, "SetColorTexture", "BORDER_FOCUS") end
        frame.esStdBackdrop = { backdropKeys[bg or "button"], backdropKeys[border or "border"] }
        if T._painters[frame] then return end
        T:Track(frame, function(self, c)
            if not self:GetBackdrop() then return end
            local keys = self.esStdBackdrop
            self.origBackdropBorderColor = nil
            if keys[1] then self:SetBackdropColor(T.RGBA(c[keys[1]])) end
            if keys[2] then self:SetBackdropBorderColor(T.RGBA(c[keys[2]])) end
        end)
    end)
    hooksecurefunc(lib, "SetTextColor", function(_, fs, colorType)
        if not owned(fs) then return end
        if T._painters[fs] and T._painters[fs] ~= fs.esStdUiFontPainter then return end
        fs.esStdUiColor = colorType
        fs.esStdUiFontPainter = function(self, c)
            local key = self.esStdUiColor == "disabled" and "TEXT_DISABLED" or (self.esStdUiColor == "header" and "TEXT_ACCENT" or "TEXT")
            self:SetTextColor(T.RGBA(c[key]))
        end
        T:Track(fs, fs.esStdUiFontPainter)
    end)
end
