local addonVersion = _G.EasySanaluneCore.VERSION
local L = _G.EasySanaluneLocale.get
-- Fenêtre et barre latérale adaptées de MainFrame et Sidebar d’EbonholdGM.
local UI = _G.EasySanaluneUI
local T, W = UI.Theme, UI.Widgets
local modules, order = {}, {}
local DEFAULT_W, DEFAULT_H = 940, 680
local MIN_W, MIN_H = 880, 560
local TAB_HEIGHT, TAB_GAP, TAB_PADDING = 54, 6, 8
local state
local drag
local expandedWidth, expandedHeight = DEFAULT_W, DEFAULT_H
local function finite_number(value)
    local number = tonumber(value)
    return number and number == number and math.abs(number) < math.huge and number or nil
end

local function window_limits()
    local screenWidth = finite_number(UIParent:GetWidth()) or 0
    local screenHeight = finite_number(UIParent:GetHeight()) or 0
    local maxWidth = screenWidth > 0 and math.max(1, screenWidth - 16) or DEFAULT_W
    local maxHeight = screenHeight > 0 and math.max(1, screenHeight - 16) or DEFAULT_H
    return math.min(MIN_W, maxWidth), math.min(MIN_H, maxHeight), maxWidth, maxHeight
end

local function normalize_window_size(width, height)
    local minWidth, minHeight, maxWidth, maxHeight = window_limits()
    width, height = finite_number(width), finite_number(height)
    if not width or width < minWidth then width = DEFAULT_W end
    if not height or height < minHeight then height = DEFAULT_H end
    return math.min(maxWidth, math.max(minWidth, width)), math.min(maxHeight, math.max(minHeight, height))
end

local function apply_expanded_size()
    expandedWidth, expandedHeight = normalize_window_size(expandedWidth, expandedHeight)
    state.dim_show_w, state.dim_show_h = expandedWidth, expandedHeight
    UI.MAIN_FRAME:SetSize(expandedWidth, expandedHeight)
end

function UI.RegisterModule(name, module)
    assert(not modules[name], L("shell_duplicate_module") .. name)
    module.name = name
    modules[name] = module
    order[#order + 1] = name
end

function UI.GetModule(name)
    return modules[name]
end

function UI.EnsureModule(name)
    local module = modules[name]
    if not module then return nil end
    if not module.panel then
        local panel = CreateFrame("Frame", nil, UI.Content)
        panel:SetAllPoints(UI.Content)
        panel:Hide()
        module.panel = panel
        if module.Build then module.Build(panel) end
    end
    return module.panel
end

local function normalize_module_order(names)
    local result, seen = {}, {}
    if type(names) == "table" then
        for _, name in ipairs(names) do
            if type(name) == "string" and modules[name] and not seen[name] then
                result[#result + 1] = name
                seen[name] = true
            end
        end
    end
    for _, name in ipairs(order) do
        if not seen[name] then result[#result + 1] = name end
    end
    return result
end

function UI.GetModuleOrder()
    return normalize_module_order(state and state.ui_module_order)
end

function UI.IsModuleVisible(name)
    return modules[name] ~= nil and (name ~= "MJ" or (state and state.mj_enabled and true or false))
end

function UI.GetVisibleModuleOrder()
    local result = {}
    for _, name in ipairs(UI.GetModuleOrder()) do
        if UI.IsModuleVisible(name) then result[#result + 1] = name end
    end
    return result
end

function UI.LayoutModuleButtons(previewOrder)
    if not UI.Sidebar then return end
    for _, name in ipairs(order) do
        if modules[name].button then modules[name].button:SetShown(UI.IsModuleVisible(name)) end
    end
    local index = 0
    for _, name in ipairs(previewOrder or (drag and drag.preview) or UI.GetModuleOrder()) do
        local button = modules[name] and modules[name].button
        if button and UI.IsModuleVisible(name) then
            index = index + 1
            if not (drag and drag.button == button) then
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", UI.Sidebar, "TOPLEFT", 4,
                    -TAB_PADDING - (index - 1) * (TAB_HEIGHT + TAB_GAP))
            end
        end
    end
end

local function paint_module_button(button, c)
    local active = button.moduleName == UI.activeModule
    local moving = drag and drag.button == button
    local hovered = button.hovered and not drag
    local accent = c.TAB_ACCENT
    local bg = c[(active or moving) and "TAB_ACTIVE" or (hovered and "TAB_HOVER" or "TAB_NORMAL")]
    button:SetBackdropColor(T.RGBA(bg))
    local border = c[hovered and not active and "BUTTON_BORDER_HOVER" or "BUTTON_BORDER"]
    local opacity = (active or moving) and 0.64 or (hovered and 0.32 or 0.18)
    button:SetBackdropBorderColor(border[1], border[2], border[3], opacity * (border[4] or 1))
    local color = c[(active or hovered or moving) and "TAB_ACCENT" or "TEXT_DIM"]
    button.icon:SetVertexColor(T.RGBA(color))
    button.label:SetTextColor(T.RGBA(c.TEXT_DIM))
    button.stripe:SetColorTexture(T.RGBA(accent))
    button.stripe:SetShown(active)
end

local function update_tabs()
    local c = T:Get()
    for _, name in ipairs(order) do
        if modules[name].button then paint_module_button(modules[name].button, c) end
    end
end

function UI.SetModuleOrder(names)
    if not state then return end
    if UI.CancelModuleDrag then UI.CancelModuleDrag() end
    state.ui_module_order = normalize_module_order(names)
    _G.EASY_SANALUNE_SAVED_STATE = state
    UI.LayoutModuleButtons()
    update_tabs()
end

function UI.ResetModuleOrder()
    UI.SetModuleOrder(order)
end

function UI.RefreshModuleVisibility()
    UI.CancelModuleDrag()
    UI.LayoutModuleButtons()
    if UI.activeModule and not UI.IsModuleVisible(UI.activeModule) then
        UI.SwitchModule(UI.GetVisibleModuleOrder()[1] or "Rands")
    else
        UI.RefreshShell()
    end
end

local function reordered_modules(names, moving, targetIndex)
    local result = {}
    for _, name in ipairs(names) do
        if name ~= moving then result[#result + 1] = name end
    end
    table.insert(result, math.max(1, math.min(targetIndex, #result + 1)), moving)
    return result
end

local function merge_visible_order(fullOrder, visibleOrder)
    local result, index = {}, 1
    for _, name in ipairs(fullOrder) do
        if UI.IsModuleVisible(name) then
            result[#result + 1] = visibleOrder[index]
            index = index + 1
        else
            result[#result + 1] = name
        end
    end
    return result
end

local function update_module_drag()
    if not drag then return end
    local sidebar, button = UI.Sidebar, drag.button
    local x, y = GetCursorPosition()
    local scale = sidebar:GetEffectiveScale()
    x, y = x / scale, y / scale
    local top = sidebar:GetTop()
    if not top then return end
    local pitch = TAB_HEIGHT + TAB_GAP
    local offset = top - y
    local count = #drag.originalVisibleOrder
    drag.valid = x >= sidebar:GetLeft() - 12 and x <= sidebar:GetRight() + 12
        and y >= sidebar:GetBottom() and y <= top
    drag.targetIndex = math.max(1, math.min(count, math.floor((offset - TAB_PADDING) / pitch) + 1))
    drag.preview = drag.valid and merge_visible_order(drag.originalOrder,
        reordered_modules(drag.originalVisibleOrder, button.moduleName, drag.targetIndex))
        or drag.originalOrder
    UI.LayoutModuleButtons(drag.preview)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 4,
        -math.max(TAB_PADDING, math.min(TAB_PADDING + (count - 1) * pitch, offset - TAB_HEIGHT / 2)))
    sidebar.dropLine:ClearAllPoints()
    sidebar.dropLine:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 6,
        -TAB_PADDING - (drag.targetIndex - 1) * pitch + TAB_GAP / 2)
    sidebar.dropLine:SetShown(drag.valid)
    UI.Tooltip:Hide()
end

local function stop_module_drag(commit)
    if not drag then return end
    if commit then update_module_drag() end
    local current = drag
    drag = nil
    UI.Sidebar:SetScript("OnUpdate", nil)
    UI.Sidebar.dropLine:Hide()
    current.button:SetAlpha(1)
    current.button:SetFrameLevel(current.frameLevel)
    if commit and current.valid then
        UI.SetModuleOrder(current.preview)
    else
        UI.LayoutModuleButtons()
        update_tabs()
    end
end

function UI.CancelModuleDrag()
    stop_module_drag(false)
end

local function start_module_drag(button)
    if not UI.IsModuleVisible(button.moduleName) then return end
    UI.CancelModuleDrag()
    button.ignoreClick = true
    button.hovered = false
    drag = { button = button, originalOrder = UI.GetModuleOrder(),
        originalVisibleOrder = UI.GetVisibleModuleOrder(), frameLevel = button:GetFrameLevel() }
    button:SetFrameLevel(drag.frameLevel + 20)
    button:SetAlpha(0.85)
    UI.Sidebar:SetScript("OnUpdate", update_module_drag)
    update_module_drag()
    update_tabs()
end

function UI.RefreshShell()
    if not (state and UI.MAIN_FRAME) then return end
    UI.LayoutModuleButtons()
    update_tabs()
    local module = modules[UI.activeModule or "Rands"]
    UI.ModuleLabel:SetText(module and module.title or "")
    local name = (state.display_name and state.display_name ~= "") and state.display_name or UnitName("player") or ""
    local mode = state.mj_enabled and L("module_mj_title") or L("shell_player_mode")
    local pending = 0
    for _ in pairs(UI.pendingMJRequests or {}) do pending = pending + 1 end
    local mj = modules.MJ
    if mj and mj.badge then
        mj.badge:SetText(pending > 0 and tostring(pending) or "")
        mj.badge:SetShown(pending > 0)
    end
    UI.StatusLabel:SetText(name)
    UI.StatusMode:SetText(mode)
    if UI.update_profile_label then UI.update_profile_label() end
end

function UI.SwitchModule(name)
    local nextModule = modules[name]
    if not nextModule then return false end
    if UI.CloseProfileMenus then UI.CloseProfileMenus() end
    local previous = modules[UI.activeModule or ""]
    if previous and previous ~= nextModule then
        if previous.OnHide then previous.OnHide(previous.panel) end
        if previous.panel then previous.panel:Hide() end
    end
    UI.EnsureModule(name)
    UI.activeModule = name
    state.ui_active_module = name
    nextModule.panel:Show()
    if nextModule.OnShow then nextModule.OnShow(nextModule.panel) end
    UI.RefreshShell()
    return true
end

function UI.OpenModule(name)
    if not (UI.MAIN_FRAME and modules[name]) then return false end
    UI.RestoreWindow()
    UI.SwitchModule(name)
    UI.MAIN_FRAME:Show()
    state.shown = true
    return true
end

local function save_geometry()
    local win = UI.MAIN_FRAME
    local right, top = win:GetRight(), win:GetTop()
    if finite_number(right) and finite_number(top) then state.pos_x, state.pos_y = right, top end
    if not win.minimized then
        local width, height = win:GetSize()
        local minWidth, minHeight = window_limits()
        -- Une fenêtre masquée ou en cours de redimensionnement doit conserver sa dernière taille déployée.
        if finite_number(width) and finite_number(height) and width >= minWidth and height >= minHeight then
            expandedWidth, expandedHeight = normalize_window_size(width, height)
        end
    end
    state.dim_show_w, state.dim_show_h = expandedWidth, expandedHeight
    _G.EASY_SANALUNE_SAVED_STATE = state
end

function UI.RestoreWindow()
    local win = UI.MAIN_FRAME
    if not win then return end
    -- Restaurer la taille déployée conservée séparément, même si une ancienne sauvegarde contient une hauteur incohérente.
    apply_expanded_size()
    win.minimized = false
    for _, frame in ipairs(win._shellRegions) do frame:Show() end
    UI.resizeButton:Show()
    win.minButton.icon:SetTexture(T.ICON.minimize)
    if UI.PaintTitlebar then UI.PaintTitlebar() end
end

function UI.MinimizeWindow()
    local win = UI.MAIN_FRAME
    if win.minimized then UI.RestoreWindow(); return end
    save_geometry()
    win.minimized = true
    for _, frame in ipairs(win._shellRegions) do frame:Hide() end
    UI.resizeButton:Hide()
    win:SetHeight(T.TITLEBAR_H + 2)
    win.minButton.icon:SetTexture(T.ICON.appear)
    if UI.PaintTitlebar then UI.PaintTitlebar() end
end

function UI.ToggleWindow()
    if UI.MAIN_FRAME:IsShown() then UI.HIDE() else UI.EXPAND() end
end

function UI.ResetWindow()
    local win = UI.MAIN_FRAME
    if not win then return end
    UI.RestoreWindow()
    expandedWidth, expandedHeight = normalize_window_size(DEFAULT_W, DEFAULT_H)
    apply_expanded_size()
    win:ClearAllPoints()
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    save_geometry()
    if UI.reset_modal_positions then UI.reset_modal_positions() end
end

function UI.BuildShell(savedState)
    state = savedState
    -- Seules les préférences de fenêtre sont migrées. Conserver les tables du profil et du combat.
    state.ui_appearance = type(state.ui_appearance) == "table" and state.ui_appearance or {}
    if state.ui_layout_version ~= 2 then
        state.dim_show_w, state.dim_show_h = DEFAULT_W, DEFAULT_H
        state.profile_mode = true
        state.ui_active_module = "Rands"
        state.ui_layout_version = 2
        state.ui_window_center = true
    end
    expandedWidth, expandedHeight = normalize_window_size(state.dim_show_w, state.dim_show_h)
    if expandedWidth ~= state.dim_show_w or expandedHeight ~= state.dim_show_h then
        state.ui_window_center = true
    end
    state.dim_show_w, state.dim_show_h = expandedWidth, expandedHeight
    T._cache = nil
    UI.UpdateStdUiTheme()
    local win = CreateFrame("Frame", "EasySanaluneMainFrame", UIParent, "BackdropTemplate")
    UI.MAIN_FRAME = win
    win:Hide()
    apply_expanded_size()
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    T:StyleWindow(win, { glowSize = 26, glowAlpha = 0.32, scan = false })
    T:Track(win, function(self, c)
        self:SetBackdropColor(T.RGBA(c.BG))
        self:SetBackdropBorderColor(0, 0, 0, 0)
    end)
    if state.ui_window_center then
        win:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        state.ui_window_center = nil
    else
        win:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", tonumber(state.pos_x) or DEFAULT_W, tonumber(state.pos_y) or DEFAULT_H)
    end

    local title = CreateFrame("Frame", nil, win, "BackdropTemplate")
    title:SetHeight(T.TITLEBAR_H)
    title:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -1)
    title:SetPoint("TOPRIGHT", win, "TOPRIGHT", -1, -1)
    W.Panel(title)
    T:RoundFrame(title, math.max(1, win._round.radius - 1))
    local function fit_titlebar()
        local inset = math.min(T.BorderWidth(win), win._round.radius)
        title._round.requestedRadius = math.max(0, win._round.radius - inset)
        title:ClearAllPoints()
        title:SetPoint("TOPLEFT", win, "TOPLEFT", inset, -inset)
        title:SetPoint("TOPRIGHT", win, "TOPRIGHT", -inset, -inset)
        title:SetHeight(math.max(1, T.TITLEBAR_H + 1 - inset))
        T.RefreshRoundFrame(title)
    end
    win._round.onLayout = fit_titlebar
    fit_titlebar()
    local function paint_horizontal_divider(divider, c)
        divider:SetHeight(T.BorderWidth(win))
        T.SetSolidColor(divider, T.RGBA(c.BORDER_SEP))
    end
    local titleDivider = title:CreateTexture(nil, "ARTWORK")
    titleDivider:SetPoint("BOTTOMLEFT", win, "TOPLEFT", 2, -T.TITLEBAR_H - 1)
    titleDivider:SetPoint("BOTTOMRIGHT", win, "TOPRIGHT", -2, -T.TITLEBAR_H - 1)
    T:Track(titleDivider, paint_horizontal_divider)
    local function paint_titlebar(self, c)
        if win.minimized then
            -- Le cadre principal dessine à lui seul la barre réduite.
            self:SetBackdropColor(0, 0, 0, 0)
            self:SetBackdropBorderColor(0, 0, 0, 0)
        else
            self:SetBackdropColor(T.RGBA(c.BG_TITLEBAR))
            self:SetBackdropBorderColor(0, 0, 0, 0)
        end
    end
    T:Track(title, paint_titlebar)
    win._titleBar = title
    UI.PaintTitlebar = function() paint_titlebar(title, T:Get()) end
    title:EnableMouse(true)
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnDragStart", function() win:StartMoving() end)
    title:SetScript("OnDragStop", function() win:StopMovingOrSizing(); save_geometry() end)

    local mark = title:CreateTexture(nil, "ARTWORK")
    mark:SetSize(22, 22)
    mark:SetPoint("LEFT", title, "LEFT", 25, 0)
    mark:SetTexture(T.TEX.LOGO)
    T:Track(mark, function(self, c) self:SetVertexColor(T.RGBA(c.ACCENT)) end)
    local function create_sweep()
        local texture = title:CreateTexture(nil, "OVERLAY")
        texture:SetTexture(T.TEX.SWEEP)
        texture:SetHeight(3)
        texture:SetBlendMode("ADD")
        texture:Hide()
        return texture
    end
    local sweep, wrappedSweep = create_sweep(), create_sweep()
    local function paint_sweep(texture, host, inset, width, bottom, center, radius, r, g, b, a)
        local left, right = math.max(0, center - radius), math.min(width, center + radius)
        if right <= left then texture:Hide(); return end
        texture:SetVertexColor(r, g, b, a)
        texture:ClearAllPoints()
        texture:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", inset + left, bottom)
        texture:SetWidth(right - left)
        texture:SetTexCoord((left - center + radius) / (2 * radius), (right - center + radius) / (2 * radius), 0, 1)
        texture:Show()
    end
    local phase = 0
    local animation = CreateFrame("Frame", nil, UIParent)
    animation:SetScript("OnUpdate", function(_, elapsed)
        local rgbPhase = T:AdvanceRGB(elapsed)
        if not title:IsVisible() then return end
        if not T:MotionEnabled() then sweep:Hide(); wrappedSweep:Hide(); return end
        phase = (phase + elapsed / 4) % 1
        local host = title
        local dividerBottom = 0
        if win.minimized then
            host = win
            dividerBottom = math.max(0, win:GetHeight() - T.TITLEBAR_H - 1)
        end
        local bottom = dividerBottom + (titleDivider:GetHeight() - sweep:GetHeight()) / 2
        local radius = host._round.radius
        local depth = math.min(win.minimized and dividerBottom or 1, radius)
        local reach = win.minimized and 1 or 5
        local inset = math.max(0, radius - math.sqrt(depth * (2 * radius - depth)) - reach)
        local width = host:GetWidth() - 2 * inset
        if width <= 0 then sweep:Hide(); wrappedSweep:Hide(); return end
        local r, g, b, a = T.RGBA(T:Get().ACCENT)
        if rgbPhase then
            -- Le morceau qui sort à droite reprend à gauche dans la même teinte.
            local center = width * ((2 * rgbPhase) % 1)
            local span = math.min(90, width / 2)
            local wrappedCenter = center + (center < span and width or -width)
            paint_sweep(sweep, host, inset, width, bottom, center, span, r, g, b, a)
            paint_sweep(wrappedSweep, host, inset, width, bottom, wrappedCenter, span, r, g, b, a)
            return
        end
        wrappedSweep:Hide()
        local center = -90 + (width + 180) * phase
        -- Atténuer le reflet lorsque son centre traverse une extrémité.
        local distance = math.min(center, width - center)
        local fade = math.max(0, math.min(1, (distance + 36) / 72))
        local opacity = fade * fade * (3 - 2 * fade)
        paint_sweep(sweep, host, inset, width, bottom, center, 90, r, g, b, a * opacity)
    end)
    local brand = W.Label(title, L("shell_brand"), 21, true, T.FONT_HEAD)
    brand:SetPoint("LEFT", title, "LEFT", T.SIDEBAR_W + 12, 0)
    local version = W.Label(title, addonVersion, 10, false, T.FONT_MONO)
    version:SetPoint("LEFT", brand, "RIGHT", 10, 0)
    UI.ModuleLabel = W.Label(title, "", 14, false, T.FONT_HEAD2)
    UI.ModuleLabel:SetPoint("LEFT", version, "RIGHT", 16, 0)

    local close = W.IconButton(title, "close", 24, function() UI.HIDE() end, L("common_close"))
    close:SetPoint("RIGHT", title, "RIGHT", -8, 0)
    win.minButton = W.IconButton(title, "minimize", 24, UI.MinimizeWindow, L("shell_minimize_tooltip"))
    win.minButton:SetPoint("RIGHT", close, "LEFT", -4, 0)

    local sidebar = CreateFrame("Frame", nil, win, "BackdropTemplate")
    UI.Sidebar = sidebar
    sidebar:SetWidth(T.SIDEBAR_W)
    sidebar:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -T.TITLEBAR_H - 1)
    sidebar:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 1, T.STATUSBAR_H + 1)
    sidebar:SetBackdrop({ bgFile = T.TEX.WHITE })
    T:Color(sidebar, "SetBackdropColor", "BG_SIDEBAR")
    local sidebarDivider = sidebar:CreateTexture(nil, "ARTWORK")
    sidebarDivider:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT")
    sidebarDivider:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT")
    T:Track(sidebarDivider, function(self, c)
        self:SetWidth(T.BorderWidth(sidebar))
        T.SetSolidColor(self, T.RGBA(c.BORDER_SEP))
    end)
    sidebar.dropLine = sidebar:CreateTexture(nil, "OVERLAY", nil, 7)
    sidebar.dropLine:SetSize(T.SIDEBAR_W - 12, 2)
    T:Color(sidebar.dropLine, "SetColorTexture", "ACCENT")
    sidebar.dropLine:Hide()
    sidebar:HookScript("OnHide", UI.CancelModuleDrag)

    local toolbar = CreateFrame("Frame", nil, win)
    toolbar:SetHeight(34)
    toolbar:SetPoint("TOPLEFT", win, "TOPLEFT", T.SIDEBAR_W + 10, -T.TITLEBAR_H - 5)
    toolbar:SetPoint("TOPRIGHT", win, "TOPRIGHT", -9, -T.TITLEBAR_H - 5)
    UI.ProfileHost = toolbar

    local content = CreateFrame("Frame", nil, win, "BackdropTemplate")
    content:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -8)
    content:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -9, T.STATUSBAR_H + 7)
    UI.Content = content

    local status = CreateFrame("Frame", nil, win)
    status:SetHeight(T.STATUSBAR_H)
    status:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 1, 1)
    status:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -1, 1)
    -- Le fond arrondi de la fenêtre se prolonge sous le séparateur.
    local divider = status:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", status, "TOPLEFT", 1, 0)
    divider:SetPoint("TOPRIGHT", status, "TOPRIGHT", -1, 0)
    T:Track(divider, paint_horizontal_divider)
    UI.StatusMode = W.Label(status, "", 11, true, T.FONT_HEAD2)
    UI.StatusMode:SetPoint("LEFT", status, "LEFT", 4, 0)
    UI.StatusMode:SetWidth(T.SIDEBAR_W - 8)
    UI.StatusMode:SetJustifyH("CENTER")
    local hint = W.Label(status, L("shell_status_hint"), 10)
    hint:SetPoint("RIGHT", status, "RIGHT", -28, 0)
    T:Color(hint, "SetTextColor", "TEXT_DIM")
    UI.StatusLabel = W.Label(status, "", 11)
    UI.StatusLabel:SetPoint("LEFT", status, "LEFT", T.SIDEBAR_W + 12, 0)
    UI.StatusLabel:SetPoint("RIGHT", hint, "LEFT", -12, 0)
    UI.StatusLabel:SetJustifyH("LEFT")
    UI.StatusLabel:SetWordWrap(false)
    win._shellRegions = { sidebar, toolbar, content, status, titleDivider }

    local resize = CreateFrame("Button", nil, win)
    resize:SetSize(16, 16)
    resize:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -5, 4)
    resize:SetNormalTexture(T.TEX.GRIP)
    resize:SetHighlightTexture(T.TEX.GRIP, "ADD")
    T:Track(resize:GetNormalTexture(), function(self, c) self:SetVertexColor(T.RGBA(c.TEXT_DIM)) end)
    T:Track(resize:GetHighlightTexture(), function(self, c) self:SetVertexColor(T.RGBA(c.ACCENT)) end)
    local resizeDrag
    local function update_resize()
        local x, y = GetCursorPosition()
        local dx, dy = (x - resizeDrag.x) / resizeDrag.scale, (y - resizeDrag.y) / resizeDrag.scale
        -- Consommer aussi le mouvement au-delà des limites pour repartir dès que le geste s'inverse.
        resizeDrag.x, resizeDrag.y = x, y
        if dx == 0 and dy == 0 then return end
        local width, height = win:GetSize()
        local newWidth = math.max(resizeDrag.minWidth, math.min(resizeDrag.maxWidth, width + dx))
        local newHeight = math.max(resizeDrag.minHeight, math.min(resizeDrag.maxHeight, height - dy))
        if newWidth ~= width or newHeight ~= height then win:SetSize(newWidth, newHeight) end
    end
    local function stop_resize()
        if not resizeDrag then return end
        resizeDrag = nil
        resize:SetScript("OnUpdate", nil)
        save_geometry()
    end
    resize:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or win.minimized or resizeDrag then return end
        local left, top = win:GetLeft(), win:GetTop()
        if not left or not top then return end
        local minWidth, minHeight, maxWidth, maxHeight = window_limits()
        local x, y = GetCursorPosition()
        resizeDrag = {
            x = x, y = y, scale = win:GetEffectiveScale(),
            minWidth = minWidth, minHeight = minHeight,
            maxWidth = math.min(maxWidth, UIParent:GetRight() - left),
            maxHeight = math.min(maxHeight, top - UIParent:GetBottom()),
        }
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left - UIParent:GetLeft(), top - UIParent:GetTop())
        self:SetScript("OnUpdate", function()
            update_resize()
            if not IsMouseButtonDown("LeftButton") then stop_resize() end
        end)
    end)
    resize:SetScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" or not resizeDrag then return end
        update_resize()
        stop_resize()
    end)
    resize:SetScript("OnHide", stop_resize)
    UI.resizeButton = resize
    win:SetScript("OnHide", function()
        UI.CancelModuleDrag()
        state.shown = false
        save_geometry()
    end)
    win:SetScript("OnShow", function()
        if not win.minimized then UI.RestoreWindow() end
        state.shown = true
        UI.RefreshShell()
    end)
    -- Enregistrer à la fin du déplacement, du redimensionnement ou à la fermeture.
    -- OnSizeChanged reçoit aussi les tailles intermédiaires, notamment celle de la barre réduite.
    -- La croix ferme la fenêtre principale. Échap la laisse ouverte.

    for _, name in ipairs(order) do
        local module = modules[name]
        local button = CreateFrame("Button", nil, sidebar, "BackdropTemplate")
        button.moduleName = name
        button:SetSize(T.SIDEBAR_W - 8, TAB_HEIGHT)
        button:SetBackdrop(T.BACKDROP_FLAT)
        button:SetBackdropColor(T.RGBA(T:Get().BG_ROW))
        button:SetBackdropBorderColor(0, 0, 0, 0)
        T:RoundFrame(button, 6)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(24, 24)
        button.icon:SetPoint("TOP", button, "TOP", 0, -4)
        button.icon:SetTexture(T.ICON[module.icon])
        button.label = W.Label(button, module.title, 11, false, T.FONT_HEAD2)
        T:Track(button.label, function(self, c) self:SetTextColor(T.RGBA(c.TEXT_DIM)) end)
        button.label:SetPoint("BOTTOM", button, "BOTTOM", 0, 6)
        button.stripe = button:CreateTexture(nil, "OVERLAY")
        button.stripe:SetWidth(2)
        button.stripe:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -10)
        button.stripe:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 3, 10)
        module.badge = W.Label(button, "", 10, true, T.FONT_MONO)
        module.badge:SetPoint("TOPRIGHT", button, "TOPRIGHT", -3, -2)
        button:RegisterForClicks("LeftButtonUp")
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnMouseDown", function(self) self.ignoreClick = false end)
        button:SetScript("OnDragStart", start_module_drag)
        button:SetScript("OnDragStop", function() stop_module_drag(true) end)
        button:SetScript("OnClick", function(self)
            if not self.ignoreClick then UI.SwitchModule(name) end
        end)
        button:SetScript("OnEnter", function(self) self.hovered = true; update_tabs() end)
        button:SetScript("OnLeave", function(self) self.hovered = false; update_tabs() end)
        W.Tooltip(button, (module.tooltip or module.title) .. L("shell_reorder_tooltip"))
        module.button = button
        T:Track(button, paint_module_button)
    end
    if state.ui_module_order ~= nil then
        state.ui_module_order = normalize_module_order(state.ui_module_order)
    end
    UI.LayoutModuleButtons()
    save_geometry()
end
