local UI = _G.EasySanaluneUI
local I, W, T = UI._internals, UI.Widgets, UI.Theme
local L = _G.EasySanaluneLocale.get
local picker

local function clamp(n) return math.max(0, math.min(1, n)) end
local function copy(c) return { c[1], c[2], c[3], c[4] } end

local function rgb(h, s, v)
    local segment = (h % 1) * 6
    local i, f = math.floor(segment), segment % 1
    local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    if i == 0 then return v, t, p
    elseif i == 1 then return q, v, p
    elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v
    elseif i == 4 then return t, p, v
    else return v, p, q end
end

local function hsv(c, previousHue)
    local r, g, b = c[1], c[2], c[3]
    local hi, lo = math.max(r, g, b), math.min(r, g, b)
    local d, h = hi - lo, previousHue or 0
    if d > 0 then
        if hi == r then h = ((g - b) / d) % 6
        elseif hi == g then h = (b - r) / d + 2
        else h = (r - g) / d + 4 end
        h = h / 6
    end
    return h, hi == 0 and 0 or d / hi, hi
end

local function checker(frame, width, height)
    local cell = 8
    local columns, rows = math.ceil(width / cell), math.ceil(height / cell)
    local tiles = {}
    for x = 0, columns - 1 do
        for y = 0, rows - 1 do
            local tex = frame:CreateTexture(nil, "BACKGROUND")
            local shade = (x + y) % 2 == 0 and 0.24 or 0.42
            tex:SetColorTexture(shade, shade, shade, 1)
            tiles[#tiles + 1] = { texture = tex, x = x, y = y }
        end
    end
    local function layout()
        local w, h = frame:GetWidth() / columns, frame:GetHeight() / rows
        for _, tile in ipairs(tiles) do
            tile.texture:SetSize(w, h)
            tile.texture:SetPoint("TOPLEFT", tile.x * w, -tile.y * h)
        end
    end
    frame:HookScript("OnSizeChanged", layout)
    layout()
end

local function surface(parent, width, height)
    local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetBackdrop(T.BACKDROP_FLAT)
    W.Border(f)
    f.canvas = W.BorderContent(f)
    T:Track(f, function(self, c)
        self:SetBackdropColor(0, 0, 0, 0)
        self:SetBackdropBorderColor(T.RGBA(c.BORDER))
    end)
    return f
end

local function marker(parent, width, height)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, height)
    f:SetFrameLevel(parent:GetFrameLevel() + 24)
    f:EnableMouse(false)
    if width == height then
        local tex = f:CreateTexture(nil, "OVERLAY")
        tex:SetAllPoints(f)
        tex:SetTexture("Interface\\Buttons\\UI-ColorPicker-Buttons")
        tex:SetTexCoord(0, 0.15625, 0, 0.625)
    else
        local shadow = f:CreateTexture(nil, "ARTWORK")
        shadow:SetAllPoints(f)
        shadow:SetColorTexture(0, 0, 0, 1)
        local line = f:CreateTexture(nil, "OVERLAY")
        line:SetColorTexture(1, 1, 1, 1)
        line:SetPoint("CENTER")
        line:SetSize(width > height and width or T.Pixel(f), width > height and T.Pixel(f) or height)
    end
    return f
end

local function sync_inputs(self, source)
    self.syncing = true
    for index, field in ipairs(self.channels) do
        if field ~= source then
            local value = index == 4 and self.color[4] * 100 or self.color[index] * 255
            field:SetText(index == 4 and string.format("%.1f", value):gsub("%.0$", "") or tostring(math.floor(value + 0.5)))
        end
    end
    if self.hex ~= source then self.hex:SetText("#" .. T.Hex(self.color, true)) end
    self.syncing = false
end

local function draw(self)
    local r, g, b = rgb(self.hue, 1, 1)
    self.sv.base:SetColorTexture(r, g, b, 1)
    self.sv.cursor:ClearAllPoints()
    self.sv.cursor:SetPoint("CENTER", self.sv.canvas, "BOTTOMLEFT", self.saturation * self.sv.canvas:GetWidth(), self.value * self.sv.canvas:GetHeight())
    self.hueBar.cursor:ClearAllPoints()
    self.hueBar.cursor:SetPoint("CENTER", self.hueBar.canvas, "TOP", 0, -self.hue * self.hueBar.canvas:GetHeight())
    local c = self.color
    self.alphaBar.color:SetGradientAlpha("HORIZONTAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], 1)
    self.alphaBar.cursor:ClearAllPoints()
    self.alphaBar.cursor:SetPoint("CENTER", self.alphaBar.canvas, "LEFT", c[4] * self.alphaBar.canvas:GetWidth(), 0)
    self.newSample.color:SetColorTexture(T.RGBA(c))
end

local function update(self, c, source, keepHSV)
    self.color = copy(c)
    if not keepHSV then self.hue, self.saturation, self.value = hsv(c, self.hue) end
    self.valid = true
    self.error:SetText("")
    if not self.okButton:IsEnabled() then self.okButton:Enable() end
    sync_inputs(self, source)
    draw(self)
    T:PreviewColor(self.session.key, c)
end

local function invalid(self)
    self.valid = false
    self.error:SetText(L("color_picker_invalid"))
    if self.okButton:IsEnabled() then self.okButton:Disable() end
end

local function finish(accepted)
    if not picker or not picker.session then return end
    if accepted and not picker.valid then return end
    local session, chosen = picker.session, copy(picker.color)
    picker.session, picker.dragging = nil, nil
    picker:Hide()
    T:ClearColorPreview()
    local changed = false
    for i = 1, 4 do if math.abs(chosen[i] - session.original[i]) > 0.000000001 then changed = true end end
    if accepted and changed then
        local ap = T:GetAppearance()
        ap.colors[session.key] = chosen
        ap.manualColors = true
        if session.key == "BG" then ap.glass = chosen[4] end
        T:SaveAppearance(ap)
    end
    if session.onClose then session.onClose(accepted) end
end

function UI.CancelAppearanceColorPicker()
    finish(false)
end

local function drag(self)
    if not self.session or not self.dragging then return end
    local area = self[self.dragging].canvas
    local left, bottom = area:GetLeft(), area:GetBottom()
    if not left or not bottom then return end
    local x, y = GetCursorPosition()
    local scale = area:GetEffectiveScale()
    x, y = clamp((x / scale - left) / area:GetWidth()), clamp((y / scale - bottom) / area:GetHeight())
    if self.dragging == "sv" then self.saturation, self.value = x, y
    elseif self.dragging == "hueBar" then self.hue = 1 - y
    else
        local c = copy(self.color)
        c[4] = x
        update(self, c, nil, true)
        return
    end
    local r, g, b = rgb(self.hue, self.saturation, self.value)
    update(self, { r, g, b, self.color[4] }, nil, true)
end

local function build()
    local f = I.create_themed_draggable_modal("EasySanaluneAppearanceColorPicker", 460, 456, 400, "appearance_color_picker", true)
    UI.APPEARANCE_COLOR_PICKER = f
    f.title = W.Label(f, L("color_picker_title"), 16, true, T.FONT_HEAD)
    f.title:SetPoint("TOPLEFT", 16, -12)
    f.colorName = W.Label(f, "", 12)
    f.colorName:SetPoint("TOPLEFT", 18, -39)
    f.colorName:SetPoint("RIGHT", f, "RIGHT", -20, 0)
    local hint = W.Label(f, L("color_picker_live"), 10)
    hint:SetPoint("TOPLEFT", 18, -62)
    hint:SetPoint("RIGHT", f, "RIGHT", -18, 0)
    hint:SetHeight(28)
    W.CloseButton(f, UI.CancelAppearanceColorPicker)

    f.sv = surface(f, 232, 180)
    f.sv:SetPoint("TOPLEFT", 18, -100)
    f.sv.base = f.sv.canvas:CreateTexture(nil, "ARTWORK", nil, 0)
    f.sv.base:SetAllPoints(f.sv.canvas)
    local white = f.sv.canvas:CreateTexture(nil, "ARTWORK", nil, 1)
    white:SetTexture(T.TEX.WHITE)
    white:SetAllPoints(f.sv.canvas)
    white:SetGradientAlpha("HORIZONTAL", 1, 1, 1, 1, 1, 1, 1, 0)
    local black = f.sv.canvas:CreateTexture(nil, "ARTWORK", nil, 2)
    black:SetTexture(T.TEX.WHITE)
    black:SetAllPoints(f.sv.canvas)
    black:SetGradientAlpha("VERTICAL", 0, 0, 0, 1, 0, 0, 0, 0)
    f.sv.cursor = marker(f.sv, 12, 12)

    f.hueBar = surface(f, 20, 180)
    f.hueBar:SetPoint("TOPLEFT", 262, -100)
    local hueParts = {}
    for index = 0, 5 do
        local tex = f.hueBar.canvas:CreateTexture(nil, "ARTWORK")
        tex:SetTexture(T.TEX.WHITE)
        hueParts[#hueParts + 1] = tex
        local top, bottom = { rgb(index / 6, 1, 1) }, { rgb((index + 1) / 6, 1, 1) }
        tex:SetGradientAlpha("VERTICAL", bottom[1], bottom[2], bottom[3], 1, top[1], top[2], top[3], 1)
    end
    local function layoutHue()
        for index, tex in ipairs(hueParts) do
            local h = f.hueBar.canvas:GetHeight() / 6
            tex:SetSize(f.hueBar.canvas:GetWidth(), h)
            tex:SetPoint("TOPLEFT", 0, -(index - 1) * h)
        end
    end
    f.hueBar.canvas:HookScript("OnSizeChanged", layoutHue)
    layoutHue()
    f.hueBar.cursor = marker(f.hueBar, 26, 3)

    f.channels = {}
    for index, key in ipairs({ "red", "green", "blue", "alpha" }) do
        W.Label(f, L("color_picker_" .. key), 11):SetPoint("TOPLEFT", 305, -103 - (index - 1) * 39)
        local field = _G.StdUi:SimpleEditBox(f, 78, 26, "")
        W.EditBox(field)
        field:SetPoint("TOPLEFT", 364, -98 - (index - 1) * 39)
        field:SetMaxLetters(index == 4 and 5 or 3)
        f.channels[index] = field
        field:HookScript("OnTextChanged", function(self, userInput)
            if not userInput or f.syncing or not f.session then return end
            local n = tonumber(self:GetText())
            local maximum = index == 4 and 100 or 255
            if not n or n ~= n or n < 0 or n > maximum or (index ~= 4 and n ~= math.floor(n)) then invalid(f); return end
            -- Modifier un canal doit conserver la précision des autres.
            local values = copy(f.color)
            values[index] = n / maximum
            update(f, values, self)
        end)
        field:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    end

    W.Label(f, L("color_picker_hex"), 11):SetPoint("TOPLEFT", 305, -284)
    f.hex = _G.StdUi:SimpleEditBox(f, 137, 26, "")
    W.EditBox(f.hex)
    f.hex:SetFont(T.FONT_MONO, 11)
    f.hex:SetPoint("TOPLEFT", 305, -306)
    f.hex:SetMaxLetters(9)
    f.hex:HookScript("OnTextChanged", function(self, userInput)
        if not userInput or f.syncing or not f.session then return end
        local c = T.ParseHex(self:GetText())
        if not c then invalid(f); return end
        local digits = self:GetText():gsub("[%s#]", "")
        if #digits == 6 then c[4] = f.color[4] end
        update(f, c, self)
    end)
    f.hex:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    for index, name in ipairs({ "oldSample", "newSample" }) do
        local x = 18 + (index - 1) * 126
        W.Label(f, L(index == 1 and "color_picker_before" or "color_picker_after"), 11):SetPoint("TOPLEFT", x, -296)
        local sample = surface(f, 106, 30)
        sample:SetPoint("TOPLEFT", x, -316)
        checker(sample.canvas, 106, 30)
        sample.color = sample.canvas:CreateTexture(nil, "ARTWORK")
        sample.color:SetAllPoints(sample.canvas)
        f[name] = sample
    end
    f.oldSample:SetScript("OnClick", function() if f.session then update(f, f.session.original) end end)
    W.Tooltip(f.oldSample, L("color_picker_restore"))
    W.Label(f, L("color_picker_opacity"), 11):SetPoint("TOPLEFT", 18, -358)
    f.alphaBar = surface(f, 264, 18)
    f.alphaBar:SetPoint("TOPLEFT", 18, -378)
    checker(f.alphaBar.canvas, 264, 18)
    f.alphaBar.color = f.alphaBar.canvas:CreateTexture(nil, "ARTWORK")
    f.alphaBar.color:SetTexture(T.TEX.WHITE)
    f.alphaBar.color:SetAllPoints(f.alphaBar.canvas)
    f.alphaBar.cursor = marker(f.alphaBar, 3, 24)

    f.error = W.Label(f, "", 10)
    f.error:SetPoint("TOPLEFT", 305, -345)
    f.error:SetSize(137, 50)
    T:Track(f.error, function(self, c) self:SetTextColor(T.RGBA(c.TEXT_RED)) end)
    f.okButton = W.NewButton(f, L("color_picker_accept"), 120, function() finish(true) end, true)
    f.okButton:SetPoint("BOTTOMRIGHT", -18, 14)
    f.cancelButton = W.NewButton(f, L("common_cancel"), 110, UI.CancelAppearanceColorPicker)
    f.cancelButton:SetPoint("RIGHT", f.okButton, "LEFT", -10, 0)

    for _, name in ipairs({ "sv", "hueBar", "alphaBar" }) do
        f[name].canvas:HookScript("OnSizeChanged", function() if f.color then draw(f) end end)
        f[name]:SetScript("OnMouseDown", function(_, button)
            if button ~= "LeftButton" or not f.session then return end
            for _, field in ipairs(f.channels) do field:ClearFocus() end
            f.hex:ClearFocus()
            f.dragging = name
            drag(f)
        end)
        f[name]:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then drag(f); f.dragging = nil end
        end)
    end
    f:SetScript("OnUpdate", function(self)
        if not self.dragging then return end
        drag(self)
        if not IsMouseButtonDown("LeftButton") then self.dragging = nil end
    end)
    f:HookScript("OnHide", UI.CancelAppearanceColorPicker)
    if UI.MAIN_FRAME then UI.MAIN_FRAME:HookScript("OnHide", UI.CancelAppearanceColorPicker) end
    return f
end

function UI.OpenAppearanceColorPicker(key, onClose)
    if not T.COLOR_KEYS[key] then return false end
    if picker and picker.session and picker.session.key == key then W.RaiseDialog(picker); return true end
    UI.CancelAppearanceColorPicker()
    picker = picker or build()
    local original = copy(T:GetBase()[key])
    picker.session = { key = key, original = original, onClose = onClose }
    picker.color, picker.valid, picker.dragging = copy(original), true, nil
    picker.hue, picker.saturation, picker.value = hsv(original)
    picker.colorName:SetText(L("color_" .. key))
    picker.oldSample.color:SetColorTexture(T.RGBA(original))
    picker.error:SetText("")
    picker.okButton:Enable()
    sync_inputs(picker)
    draw(picker)
    for _, field in ipairs(picker.channels) do field:ClearFocus() end
    picker.hex:ClearFocus()
    local state = I.getState()
    if UI.MAIN_FRAME and not (state.modal_positions and state.modal_positions.appearance_color_picker) then
        local win, width = UI.MAIN_FRAME, picker:GetWidth()
        local right, left = win:GetRight(), win:GetLeft()
        picker:ClearAllPoints()
        if right and right + width + 24 <= UIParent:GetWidth() then
            picker:SetPoint("TOPLEFT", win, "TOPRIGHT", 12, 0)
        elseif left and left - width - 24 >= 0 then
            picker:SetPoint("TOPRIGHT", win, "TOPLEFT", -12, 0)
        else picker:SetPoint("CENTER", UIParent, "CENTER", 0, 0) end
    end
    picker:Show()
    return true
end
