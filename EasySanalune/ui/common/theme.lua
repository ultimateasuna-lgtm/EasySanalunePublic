-- Thèmes adaptés de UI/Themes.lua d’EbonholdGM pour EasySanalune (client 9.2.7).
local UI = _G.EasySanaluneUI or {}
_G.EasySanaluneUI = UI
UI.Theme = {}
local T = UI.Theme

local MEDIA = "Interface\\AddOns\\EasySanalune\\Icons\\"
local HOLO  = MEDIA .. "Holo\\"
T.MEDIA = HOLO

T.FONT_NORMAL = MEDIA .. "Fonts\\Inter-Regular.ttf"
T.FONT_BOLD   = MEDIA .. "Fonts\\Inter-SemiBold.ttf"
T.FONT_HEAD   = MEDIA .. "Fonts\\Rajdhani-Bold.ttf"
T.FONT_HEAD2  = MEDIA .. "Fonts\\Rajdhani-SemiBold.ttf"
T.FONT_MONO   = MEDIA .. "Fonts\\JetBrainsMono-Medium.ttf"
T.FONT_CODE   = T.FONT_MONO

T.SIDEBAR_W    = 72
T.TITLEBAR_H   = 40
T.TARGETBAR_H  = 34
T.STATUSBAR_H  = 22
T.PAD          = 8
T.CORNER_R     = 3
T.BTN_H        = 22
T.ROW_H        = 24
T.INPUT_H      = 22

T.TEX = {
    GLOW       = HOLO .. "glow",
    GLOWCORNER = HOLO .. "glowcorner",
    GLOW9      = HOLO .. "glow9",
    ROUND_FILL = HOLO .. "round9fill",
    ROUND_LINE = HOLO .. "round9line",
    CORNER     = HOLO .. "corner",
    SWEEP      = HOLO .. "sweep",
    SCAN       = HOLO .. "scan",
    RING       = HOLO .. "ring",
    SUBRING    = HOLO .. "subring",
    GRIP       = HOLO .. "grip",
    WEDGE      = HOLO .. "wedge",
    HUB        = HOLO .. "hub",
    DISC       = HOLO .. "disc",
    LOGO       = HOLO .. "logo",
    WHITE      = "Interface\\Buttons\\WHITE8X8",
}

T.ICON = {}
for _, n in ipairs({ "tickets", "players", "who", "whispers", "commands", "teleport", "lookup",
                     "macros", "chat", "settings", "lock", "target", "appear", "summon", "check",
                     "close", "refresh", "minimize", "search", "credits", "book" }) do
    T.ICON[n] = HOLO .. "icon_" .. n
end

T.PRESET_LOCALE_KEYS = {
    ["Holo cyan"] = "theme_preset_holo",
    ["Crimson ops"] = "theme_preset_crimson",
    ["Void purple"] = "theme_preset_void",
    ["Emerald"] = "theme_preset_emerald",
    ["Solar gold"] = "theme_preset_solar",
    ["Frost"] = "theme_preset_frost",
    ["RGB"] = "theme_preset_rgb",
    ["Legacy"] = "theme_preset_legacy",
}

T.PRESETS = {
    ["Holo cyan"]   = { accent = { 0.153, 0.878, 1.000 }, accent2 = { 0.541, 0.361, 1.000 }, highlight = { 1.000, 0.788, 0.290 }, danger = { 1.000, 0.302, 0.416 }, buttonText = { 0.910, 0.957, 1.000 }, toggleOn = { 0.239, 1.000, 0.627 } },
    ["Crimson ops"] = { accent = { 1.000, 0.231, 0.361 }, accent2 = { 1.000, 0.604, 0.239 }, highlight = { 1.000, 0.820, 0.400 }, danger = { 1.000, 0.302, 0.302 }, buttonText = { 1.000, 0.914, 0.925 }, toggleOn = { 1.000, 0.820, 0.400 } },
    ["Void purple"] = { accent = { 0.690, 0.420, 1.000 }, accent2 = { 1.000, 0.310, 0.847 }, highlight = { 0.486, 0.941, 1.000 }, danger = { 1.000, 0.329, 0.439 }, buttonText = { 0.945, 0.910, 1.000 }, toggleOn = { 0.486, 0.941, 1.000 } },
    ["Emerald"]     = { accent = { 0.239, 1.000, 0.627 }, accent2 = { 0.153, 0.878, 1.000 }, highlight = { 0.902, 1.000, 0.361 }, danger = { 1.000, 0.353, 0.353 }, buttonText = { 0.910, 1.000, 0.953 }, toggleOn = { 0.902, 1.000, 0.361 } },
    ["Solar gold"]  = { accent = { 1.000, 0.788, 0.290 }, accent2 = { 1.000, 0.478, 0.180 }, highlight = { 1.000, 0.949, 0.659 }, danger = { 1.000, 0.302, 0.302 }, buttonText = { 1.000, 0.965, 0.878 }, toggleOn = { 0.239, 1.000, 0.627 } },
    ["Frost"]       = { accent = { 0.624, 0.910, 1.000 }, accent2 = { 0.878, 0.969, 1.000 }, highlight = { 0.498, 0.722, 1.000 }, danger = { 1.000, 0.420, 0.541 }, buttonText = { 0.941, 0.980, 1.000 }, toggleOn = { 0.624, 0.910, 1.000 } },
    ["RGB"]         = { accent = { 0.150, 1.000, 1.000 }, accent2 = { 0.800, 0.361, 1.000 }, highlight = { 1.000, 0.788, 0.290 }, danger = { 1.000, 0.302, 0.416 }, rgb = true },
    ["Legacy"]      = { accent = { 1.000, 0.820, 0.280 }, accent2 = { 0.300, 0.780, 0.920 }, highlight = { 0.400, 0.820, 0.980 }, danger = { 1.000, 0.400, 0.400 }, buttonText = { 1.000, 0.820, 0.280 }, toggleOn = { 0.310, 0.765, 0.969 },
        palette = {
            BG           = { 0.045, 0.050, 0.065, 0.96 },
            BG_PANEL     = { 0.075, 0.082, 0.105, 0.90 },
            BG_ROW       = { 0.105, 0.112, 0.140, 0.78 },
            BG_ROW_ALT   = { 0.078, 0.085, 0.110, 0.78 },
            BG_ROW_HOV   = { 0.16,  0.22,  0.30,  0.92 },
            BG_TABROOT   = { 0.050, 0.058, 0.078, 0.46 },
            BG_SIDEBAR   = { 0.030, 0.034, 0.048, 0.98 },
            BG_TITLEBAR  = { 0.028, 0.032, 0.046, 1.00 },
            BG_INPUT     = { 0.030, 0.034, 0.048, 1.00 },
            BG_BTN       = { 0.11,  0.13,  0.17,  0.92 },
            BG_BTN_HOV   = { 0.16,  0.22,  0.30,  0.96 },
            BG_BTN_PRESS = { 0.07,  0.09,  0.12,  1.00 },
            BG_DANGER    = { 0.34,  0.07,  0.08,  0.92 },
            BG_SUCCESS   = { 0.07,  0.26,  0.12,  0.92 },
            GRAD_BTN_TOP = { 0.16,  0.19,  0.25,  0.95 },
            GRAD_BTN_BOT = { 0.085, 0.10,  0.135, 0.95 },
            GRAD_DGR_TOP = { 0.42,  0.10,  0.11,  0.95 },
            GRAD_DGR_BOT = { 0.24,  0.05,  0.06,  0.95 },
            BORDER       = { 0.20,  0.26,  0.34,  0.85 },
            BORDER_FOCUS = { 0.30,  0.78,  0.92,  1.00 },
            BORDER_SEP   = { 0.14,  0.17,  0.22,  0.60 },
            BORDER_GOLD  = { 0.85,  0.68,  0.26,  0.95 },
            TEXT         = { 0.96,  0.97,  1.00,  1.00 },
            TEXT_DIM     = { 0.62,  0.66,  0.74,  1.00 },
            TEXT_HINT    = { 0.40,  0.44,  0.52,  1.00 },
            TEXT_CYAN    = { 0.40,  0.82,  0.98,  1.00 },
            TEXT_GREEN   = { 0.46,  0.92,  0.50,  1.00 },
            TEXT_BLUE    = { 0.45,  0.75,  1.00,  1.00 },
            TEXT_ORANGE  = { 1.00,  0.62,  0.24,  1.00 },
            TAB_ACTIVE   = { 0.12,  0.16,  0.22,  1.00 },
            TAB_HOVER    = { 0.085, 0.11,  0.15,  1.00 },
        },
    },
}
T.DEFAULT_BUTTON_TEXT = { 0.910, 0.957, 1.000 }
T.DEFAULT_TOGGLE_ON   = { 0.153, 0.878, 1.000 }
T.DEFAULT_PRESET = "Holo cyan"
T.DEFAULT_GLASS  = 0.90

-- Chaque thème fourni utilise sa couleur d’accent pour les cases cochées. Ces anciennes valeurs
-- permettent de reconnaître les couleurs par défaut recopiées dans les sauvegardes.
T.LEGACY_TOGGLE_ON = {}
for name, preset in pairs(T.PRESETS) do
    T.LEGACY_TOGGLE_ON[name] = preset.toggleOn
    preset.toggleOn = { preset.accent[1], preset.accent[2], preset.accent[3] }
end

-- Cet ordre est aussi celui de la palette complète dans Réglages.
T.COLOR_GROUPS = {
    { key = "accents", colors = { "ACCENT", "ACCENT2", "HIGHLIGHT", "DANGER", "SUCCESS" } },
    { key = "surfaces", colors = { "BG", "BG_PANEL", "BG_ROW", "BG_ROW_ALT", "BG_ROW_HOV", "BG_TABROOT", "BG_SIDEBAR", "BG_TITLEBAR", "BG_INPUT", "BG_DANGER", "BG_SUCCESS", "BG_SELECTION", "BG_DISABLED" } },
    { key = "buttons", colors = { "BG_BTN", "BG_BTN_HOV", "BG_BTN_PRESS", "GRAD_BTN_TOP", "GRAD_BTN_BOT", "GRAD_DGR_TOP", "GRAD_DGR_BOT", "BUTTON_TEXT", "BUTTON_BORDER", "BUTTON_BORDER_PRIMARY", "BUTTON_BORDER_HOVER" } },
    { key = "borders", colors = { "BORDER", "BORDER_FOCUS", "BORDER_SEP", "BORDER_GOLD" } },
    { key = "text", colors = { "TEXT", "TEXT_DIM", "TEXT_HINT", "TEXT_DISABLED", "TEXT_ACCENT", "TEXT_CYAN", "TEXT_GOLD", "TEXT_RED", "TEXT_GREEN", "TEXT_BLUE", "TEXT_ORANGE" } },
    { key = "controls", colors = { "TAB_NORMAL", "TAB_ACTIVE", "TAB_HOVER", "TAB_ACCENT", "TOGGLE_ON", "TOGGLE_OFF", "SCROLLBAR_BG", "SCROLLBAR_THUMB", "RESOURCE_BAR", "MOVEMENT_OK", "MOVEMENT_WARN", "MOVEMENT_DANGER" } },
}
T.COLOR_KEYS = {}
for _, group in ipairs(T.COLOR_GROUPS) do
    for _, key in ipairs(group.colors) do T.COLOR_KEYS[key] = true end
end

local function component(value, fallback)
    local n = tonumber(value)
    if not n or n ~= n or math.abs(n) == math.huge then return fallback end
    return math.max(0, math.min(1, n))
end

local function color(value, fallback)
    if type(value) ~= "table" then value = {} end
    return { component(value[1], fallback[1]), component(value[2], fallback[2]),
        component(value[3], fallback[3]), component(value[4], fallback[4] or 1) }
end

function T.ParseHex(value)
    if type(value) ~= "string" then return nil end
    local hex = value:match("^%s*#?([%x]+)%s*$")
    if not hex or (#hex ~= 6 and #hex ~= 8) then return nil end
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255,
        tonumber(hex:sub(5, 6), 16) / 255, #hex == 8 and tonumber(hex:sub(7, 8), 16) / 255 or 1 }
end

local function mix(a, b, t, alpha)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, alpha or 1 }
end

local function with(col, alpha)
    return { col[1], col[2], col[3], alpha }
end

local function GetState()
    return UI._internals and UI._internals.getState and UI._internals.getState()
end

local function normalize_appearance(ap)
    if type(ap) ~= "table" then ap = {} end
    local preset = T.PRESETS[ap.preset or ""] and ap.preset or T.DEFAULT_PRESET
    local base = T.PRESETS[preset]
    local toggle = ap.toggleOn
    local legacy = T.LEGACY_TOGGLE_ON[preset]
    if type(toggle) == "table" and legacy then
        local oldDefault = true
        for i = 1, 3 do
            local value = tonumber(toggle[i])
            if not value or value ~= value or math.abs(value - legacy[i]) > 0.00000001 then oldDefault = false end
        end
        if oldDefault then toggle = nil end
    end
    local colors = {}
    if type(ap.colors) == "table" then
        for key, value in pairs(ap.colors) do
            if T.COLOR_KEYS[key] then
                local parsed = type(value) == "string" and T.ParseHex(value)
                if parsed then colors[key] = parsed
                elseif type(value) == "table" then colors[key] = color(value, { 0, 0, 0, 1 }) end
            end
        end
    end
    local manualColors
    if type(ap.manualColors) == "boolean" then manualColors = ap.manualColors end
    return {
        preset = preset,
        accent = color(ap.accent, base.accent),
        accent2 = color(ap.accent2, base.accent2),
        highlight = color(ap.highlight, base.highlight),
        danger = color(ap.danger, base.danger),
        glass = component(ap.glass, T.DEFAULT_GLASS),
        buttonText = color(ap.buttonText, base.buttonText or T.DEFAULT_BUTTON_TEXT),
        toggleOn = color(toggle, base.toggleOn or T.DEFAULT_TOGGLE_ON),
        colors = colors,
        motion = ap.motion ~= false,
        manualColors = manualColors,
    }
end

local function custom_themes()
    local state = GetState()
    return state and type(state.ui_custom_themes) == "table" and state.ui_custom_themes or {}
end

local function custom_theme(id)
    local theme = type(id) == "string" and custom_themes()[id]
    if type(theme) == "table" and type(theme.name) == "string" and theme.name ~= ""
        and type(theme.appearance) == "table" then return theme end
end

function T:GetAppearance()
    local state = GetState()
    local raw = state and state.ui_appearance
    local ap = normalize_appearance(raw)
    if type(raw) == "table" and custom_theme(raw.customTheme) then ap.customTheme = raw.customTheme end
    return ap
end

function T:GetCustomTheme(id)
    local theme = custom_theme(id)
    if not theme then return end
    return { id = id, name = theme.name, appearance = normalize_appearance(theme.appearance) }
end

local function name_key(name)
    local text = _G.EasySanaluneCore and _G.EasySanaluneCore.Text
    return text and text.fold_accents(name) or string.lower(name)
end

function T:GetCustomThemes()
    local result = {}
    for id in pairs(custom_themes()) do
        local theme = self:GetCustomTheme(id)
        if theme then result[#result + 1] = theme end
    end
    table.sort(result, function(a, b)
        local left, right = name_key(a.name), name_key(b.name)
        return left == right and a.id < b.id or left < right
    end)
    return result
end

function T:ValidateThemeName(name, exceptId)
    if type(name) ~= "string" then return nil, "theme_name_required" end
    name = name:gsub("%s+", " "):match("^%s*(.-)%s*$")
    if name == "" then return nil, "theme_name_required" end
    local _, length = name:gsub("[^\128-\191]", "")
    if length > 40 or name:find("[%c|]") then return nil, "theme_name_invalid" end
    local key = name_key(name)
    for preset in pairs(self.PRESETS) do
        local label = _G.EasySanaluneLocale.get(self.PRESET_LOCALE_KEYS[preset])
        if key == name_key(preset) or key == name_key(label) then return nil, "theme_name_duplicate" end
    end
    for _, theme in ipairs(self:GetCustomThemes()) do
        if theme.id ~= exceptId and name_key(theme.name) == key then return nil, "theme_name_duplicate" end
    end
    return name
end

function T:SaveCustomTheme(name, id)
    local state = GetState()
    if not state then return nil, "theme_unavailable" end
    if id and not custom_theme(id) then return nil, "theme_unavailable" end
    local valid, reason = self:ValidateThemeName(name, id)
    if not valid then return nil, reason end
    if UI.APPEARANCE_COLOR_PICKER and UI.APPEARANCE_COLOR_PICKER.session then return nil, "theme_finish_color" end
    local snapshot = self:SnapshotAppearance()
    if type(state.ui_custom_themes) ~= "table" then state.ui_custom_themes = {} end
    if not id then
        local serial = tonumber(state.ui_custom_theme_serial)
        if not serial or serial ~= serial or serial < 0 or serial >= 1000000000 then serial = 0 end
        serial = math.floor(serial)
        repeat serial = serial + 1; id = "custom:" .. serial until not state.ui_custom_themes[id]
        state.ui_custom_theme_serial = serial
    end
    state.ui_custom_themes[id] = { name = valid, appearance = snapshot }
    local selected = normalize_appearance(snapshot)
    selected.customTheme = id
    self:SaveAppearance(selected)
    return id
end

function T:SelectTheme(id)
    if self.PRESETS[id] then
        local current = self:GetAppearance()
        self:SaveAppearance({ preset = id, glass = current.glass, motion = current.motion,
            manualColors = false })
    else
        local theme = self:GetCustomTheme(id)
        if not theme then return false end
        theme.appearance.customTheme = id
        self:SaveAppearance(theme.appearance)
    end
    return true
end

function T:DeleteCustomTheme(id)
    if not custom_theme(id) then return false end
    if UI.CancelAppearanceColorPicker then UI.CancelAppearanceColorPicker() end
    local ap, state = self:GetAppearance(), GetState()
    state.ui_custom_themes[id] = nil
    if ap.customTheme == id then ap.customTheme = nil; self:SaveAppearance(ap) end
    _G.EASY_SANALUNE_SAVED_STATE = state
    return true
end

function T:RestorePalette()
    local ap = self:GetAppearance()
    local theme = self:GetCustomTheme(ap.customTheme)
    if theme then
        theme.appearance.glass, theme.appearance.motion = ap.glass, ap.motion
        if theme.appearance.colors.BG then theme.appearance.colors.BG[4] = ap.glass end
        theme.appearance.customTheme = ap.customTheme
        self:SaveAppearance(theme.appearance)
    else self:SaveAppearance({ preset = ap.preset, glass = ap.glass, motion = ap.motion,
        manualColors = false }) end
end

function T:SaveAppearance(ap)
    local state = GetState()
    if not state then return end
    if UI.CancelAppearanceColorPicker then UI.CancelAppearanceColorPicker() end
    self._preview = nil
    state.ui_appearance = type(ap) == "table" and ap or {}
    -- Copier et valider uniquement l’apparence pour conserver les autres tables de la sauvegarde.
    state.ui_appearance = self:GetAppearance()
    _G.EASY_SANALUNE_SAVED_STATE = state
    self:Refresh()
end

-- L’aperçu reste hors des variables sauvegardées jusqu’à validation, même après fermeture ou rechargement.
function T:PreviewColor(key, value)
    if not self.COLOR_KEYS[key] then return end
    local nextColor = color(value, self:GetBase()[key])
    local previous = self._preview
    if previous and previous.key == key then
        local same = true
        for i = 1, 4 do if math.abs(previous.color[i] - nextColor[i]) > 0.000000001 then same = false end end
        if same then return end
    end
    self._preview = { key = key, color = nextColor }
    self:Refresh()
end

function T:ClearColorPreview()
    if not self._preview then return end
    self._preview = nil
    self:Refresh()
end

T._painters = setmetatable({}, { __mode = "k" })
T._refreshOnly = setmetatable({}, { __mode = "k" })
T._colors = setmetatable({}, { __mode = "k" })
T._nativeBorders = setmetatable({}, { __mode = "k" })

local function paint_color(widget, method, binding, palette)
    local c = palette[binding.key] or { 0, 0, 0, 0 }
    widget[method](widget, c[1], c[2], c[3], binding.alpha == nil and (c[4] or 1) or binding.alpha)
end

-- Les couleurs propres aux états de survol, de sélection et de désactivation
-- se réappliquent après le style de base à chaque actualisation.
function T:Color(widget, method, key, alpha)
    if not widget then return end
    self:FitNativeBorder(widget)
    local bindings = self._colors[widget] or {}
    self._colors[widget] = bindings
    bindings[method] = { key = key, alpha = alpha }
    paint_color(widget, method, bindings[method], self:Get())
end

function T:ClearColors(widget)
    self._colors[widget] = nil
end

function T:PaintColors(widget, palette)
    for method, binding in pairs(self._colors[widget] or {}) do
        paint_color(widget, method, binding, palette or self:Get())
    end
end

function T:Track(widget, painter, refreshOnly)
    self:FitNativeBorder(widget)
    self._painters[widget] = painter
    self._refreshOnly[widget] = refreshOnly
    painter(widget, self:Get())
end

local function visible(widget)
    return not widget.IsVisible or widget:IsVisible()
end

function T:PaintTracked(palette, animated)
    for widget, painter in pairs(self._painters) do
        if not animated or (not self._refreshOnly[widget] and visible(widget)) then
            widget.origBackdropBorderColor = nil
            painter(widget, palette)
        end
    end
    for widget, bindings in pairs(self._colors) do
        if not animated or visible(widget) then
            widget.origBackdropBorderColor = nil
            for method, binding in pairs(bindings) do paint_color(widget, method, binding, palette) end
        end
    end
end

function T:Refresh()
    self._cache, self._rgbPalette = nil, nil
    if UI.UpdateStdUiTheme then UI.UpdateStdUiTheme() end
    self:RefreshRoundButtons()
    self:RefreshNativeBorders()
    self:PaintTracked(self:Get())
    if UI.RefreshShell then UI.RefreshShell() end
end

function T:MotionEnabled()
    self:GetBase()
    return self._renderAppearance.motion
end

local function BuildPalette(ap, accent)
    local A, A2, H, D = accent or ap.accent, ap.accent2, ap.highlight, ap.danger
    local g = component(ap.glass, T.DEFAULT_GLASS)
    local ink = { 0.020, 0.030, 0.055 }
    local deep = { 0.045, 0.065, 0.110 }
    local S = { 0.239, 1.000, 0.627 }
    return {
        ACCENT       = with(A, 1),
        ACCENT2      = with(A2, 1),
        HIGHLIGHT    = with(H, 1),
        DANGER       = with(D, 1),
        SUCCESS      = with(S, 1),

        BG           = with(ink, g),
        BG_PANEL     = mix(deep, A, 0.03, 0.70 * g),
        BG_ROW       = mix(deep, A, 0.04, 0.55),
        BG_ROW_ALT   = mix(ink, A, 0.03, 0.45),
        BG_ROW_HOV   = mix(deep, A, 0.22, 0.85),
        BG_TABROOT   = with(ink, 0.35),
        BG_SIDEBAR   = mix(ink, A, 0.02, math.min(1, g + 0.04)),
        BG_TITLEBAR  = mix(ink, A, 0.025, math.min(1, g + 0.06)),
        BG_INPUT     = { 0.008, 0.014, 0.028, 0.85 },
        BG_BTN       = mix(deep, A, 0.08, 0.80),
        BG_BTN_HOV   = mix(deep, A, 0.26, 0.92),
        BG_BTN_PRESS = mix(ink, A, 0.10, 1),
        BG_DANGER    = mix(ink, D, 0.30, 0.90),
        BG_SUCCESS   = mix(ink, S, 0.22, 0.90),

        GRAD_BTN_TOP = mix(deep, A, 0.12, 0.85),
        GRAD_BTN_BOT = mix(ink, A, 0.05, 0.85),
        GRAD_DGR_TOP = mix(deep, D, 0.28, 0.90),
        GRAD_DGR_BOT = mix(ink, D, 0.14, 0.90),

        BORDER       = with(A, 0.30),
        BORDER_FOCUS = with(A, 1),
        BORDER_SEP   = with(A, 0.14),
        BORDER_GOLD  = with(A, 0.70),

        TEXT         = { 0.910, 0.957, 1.000, 1 },
        TEXT_DIM     = { 0.500, 0.570, 0.680, 1 },
        TEXT_HINT    = { 0.330, 0.380, 0.480, 1 },
        TEXT_ACCENT  = with(A, 1),
        TEXT_CYAN    = with(A, 1),
        TEXT_GOLD    = with(H, 1),
        TEXT_RED     = with(D, 1),
        TEXT_GREEN   = with(S, 1),
        TEXT_BLUE    = { 0.450, 0.750, 1.000, 1 },
        TEXT_ORANGE  = { 1.000, 0.627, 0.251, 1 },

        TAB_NORMAL   = { 0, 0, 0, 0 },
        TAB_ACTIVE   = mix(ink, A, 0.14, 0.90),
        TAB_HOVER    = mix(ink, A, 0.07, 0.80),
        TAB_ACCENT   = with(A, 1),

        BUTTON_TEXT  = with(ap.buttonText or T.DEFAULT_BUTTON_TEXT, 1),
        TOGGLE_ON    = with(accent or ap.toggleOn or T.DEFAULT_TOGGLE_ON, 1),
        TOGGLE_OFF   = { 0.540, 0.592, 0.671, 1 },
    }
end

local function CompletePalette(pal)
    pal.BG_SELECTION = with(pal.SUCCESS, 0.22)
    pal.BG_DISABLED = with(pal.BG_INPUT, 0.70)
    pal.TEXT_DISABLED = with(pal.TEXT_HINT, 1)
    pal.BUTTON_BORDER = with(pal.ACCENT, 0.55)
    pal.BUTTON_BORDER_PRIMARY = with(pal.ACCENT, 0.85)
    pal.BUTTON_BORDER_HOVER = with(pal.BORDER_FOCUS, 1)
    pal.SCROLLBAR_BG = with(pal.BG_INPUT, 0.75)
    pal.SCROLLBAR_THUMB = with(pal.ACCENT, 0.80)
    pal.RESOURCE_BAR = with(pal.ACCENT, 0.85)
    pal.MOVEMENT_OK = with(pal.SUCCESS, 1)
    pal.MOVEMENT_WARN = with(pal.HIGHLIGHT, 1)
    pal.MOVEMENT_DANGER = with(pal.DANGER, 1)
    return pal
end

local function ApplyPresetPalette(pal, ap)
    local pr = T.PRESETS[ap.preset or ""]
    if not (pr and pr.palette) then return pal end
    for k, v in pairs(pr.palette) do
        pal[k] = { v[1], v[2], v[3], v[4] }
    end
    local g = component(ap.glass, T.DEFAULT_GLASS)
    pal.BG[4] = g
    return pal
end

function T:PaletteFor(appearance)
    local ap = normalize_appearance(appearance)
    local pal = CompletePalette(ApplyPresetPalette(BuildPalette(ap), ap))
    for key, value in pairs(ap.colors) do pal[key] = color(value, pal[key]) end
    return pal
end

function T:SnapshotAppearance()
    local ap = self:GetAppearance()
    local pal = self:PaletteFor(ap)
    ap.manualColors = self:HasManualColors(ap)
    ap.customTheme, ap.colors = nil, {}
    for key in pairs(self.COLOR_KEYS) do ap.colors[key] = color(pal[key], pal[key]) end
    return ap
end

local function palettes_differ(left, right)
    for key in pairs(T.COLOR_KEYS) do
        for i = 1, 4 do if math.abs(left[key][i] - right[key][i]) > 0.000000001 then return true end end
    end
    return false
end

function T:HasManualColors(appearance)
    local ap = normalize_appearance(appearance or self:GetAppearance())
    if ap.manualColors ~= nil then return ap.manualColors end
    -- Pour les anciennes sauvegardes sans indicateur, comparer les couleurs une à une.
    -- Même un thème enregistré sans retouche contient toute la palette.
    local base = { preset = ap.preset, glass = ap.glass, motion = ap.motion }
    return palettes_differ(self:PaletteFor(ap), self:PaletteFor(base))
end

function T:IsPaletteModified(appearance)
    local current = appearance or self:GetAppearance()
    local ap = normalize_appearance(current)
    local theme = self:GetCustomTheme(current.customTheme)
    local reference = theme and theme.appearance or { preset = ap.preset }
    reference.glass, reference.motion = ap.glass, ap.motion
    if reference.colors and reference.colors.BG then reference.colors.BG[4] = ap.glass end
    return palettes_differ(self:PaletteFor(ap), self:PaletteFor(reference))
end

function T:IsCustomThemeModified(id)
    local theme = self:GetCustomTheme(id)
    if not theme then return false end
    local ap = self:GetAppearance()
    local saved = theme.appearance
    if ap.preset ~= saved.preset or ap.glass ~= saved.glass or ap.motion ~= saved.motion then return true end
    local current, original = self:PaletteFor(ap), self:PaletteFor(saved)
    for key in pairs(self.COLOR_KEYS) do
        for i = 1, 4 do if math.abs(current[key][i] - original[key][i]) > 0.000000001 then return true end end
    end
    return false
end

function T:GetBase()
    if self._cache then return self._cache end
    local ap = self:GetAppearance()
    if self._preview and self._preview.key == "BG" then ap.glass = self._preview.color[4] end
    local pal = self:PaletteFor(ap)
    if self._preview then pal[self._preview.key] = color(self._preview.color, pal[self._preview.key]) end
    self._renderAppearance = ap
    self._rgbLocks = nil
    if ap.motion and self.PRESETS[ap.preset].rgb then
        -- Les thèmes personnels enregistrent toute la palette. Seules les teintes
        -- réellement retouchées et celle en cours d’aperçu restent fixes.
        local defaults = self:PaletteFor({ preset = ap.preset, glass = ap.glass })
        self._rgbLocks = {}
        for key, col in pairs(pal) do
            local ref = defaults[key]
            if math.abs(col[1] - ref[1]) > 0.000000001 or math.abs(col[2] - ref[2]) > 0.000000001
                or math.abs(col[3] - ref[3]) > 0.000000001 then
                self._rgbLocks[key] = true
            end
        end
        if self._preview then self._rgbLocks[self._preview.key] = true end
    end
    self.dark  = pal
    self.light = pal
    if GetState() then self._cache = pal end
    return pal
end

function T:Get()
    return self._rgbPalette or self:GetBase()
end

local RGB_COLORS = {
    { 0.15, 1, 1 }, { 0.15, 0.15, 1 }, { 1, 0.15, 1 },
    { 1, 0.15, 0.15 }, { 1, 1, 0.15 }, { 0.15, 1, 0.15 },
}
local rgbPhase, rgbElapsed = 0, 0

function T:AdvanceRGB(elapsed)
    local base = self:GetBase()
    if not self._rgbLocks then return end
    rgbPhase = (rgbPhase + elapsed / 8) % 1
    rgbElapsed = rgbElapsed + elapsed
    if not self._rgbPalette or rgbElapsed >= 1 / 30 then
        rgbElapsed = rgbElapsed % (1 / 30)
        local position = rgbPhase * #RGB_COLORS
        local index = math.floor(position)
        local accent = mix(RGB_COLORS[index + 1], RGB_COLORS[(index + 1) % #RGB_COLORS + 1], position - index)
        local palette = CompletePalette(BuildPalette(self._renderAppearance, accent))
        for key, col in pairs(base) do
            if self._rgbLocks[key] then palette[key] = col
            else palette[key][4] = col[4] end
        end
        self._rgbPalette = palette
        self:PaintTracked(palette, true)
    end
    return rgbPhase
end

function T.RGBA(col)
    return col[1], col[2], col[3], col[4] or 1
end

function T.RGB(col)
    return col[1], col[2], col[3]
end

function T.Pixel(frame)
    local scale = math.max(0.001, frame:GetEffectiveScale())
    local factor = PixelUtil and PixelUtil.GetPixelToUIUnitFactor and PixelUtil.GetPixelToUIUnitFactor() or 1
    if factor <= 0 or factor ~= factor or factor == math.huge then factor = 1 end
    return factor / scale
end

function T.BorderWidth(frame)
    return T.Pixel(frame)
end

-- Ces fonds appartiennent aux fenêtres de l’addon. L’infobulle du jeu et les autres addons gardent leur apparence.
function T:FitNativeBorder(frame)
    if frame.esBorder or frame._round or not frame.GetBackdrop then return end
    local info = frame:GetBackdrop()
    if not (info and info.edgeFile) then return end
    self._nativeBorders[frame] = true
    local width = T.BorderWidth(frame)
    local insets = info.insets or {}
    if info.edgeSize == width and insets.left == width and insets.right == width
        and insets.top == width and insets.bottom == width then return end
    local bg, edge = { frame:GetBackdropColor() }, { frame:GetBackdropBorderColor() }
    local resized = {}
    for key, value in pairs(info) do resized[key] = value end
    resized.edgeSize = width
    resized.insets = { left = width, right = width, top = width, bottom = width }
    frame:SetBackdrop(resized)
    frame:SetBackdropColor(unpack(bg))
    frame:SetBackdropBorderColor(unpack(edge))
end

function T:RefreshNativeBorders()
    for frame in pairs(self._nativeBorders) do self:FitNativeBorder(frame) end
end

function T.Hex(col, alpha)
    local hex = string.format("%02X%02X%02X", math.floor(component(col[1], 0) * 255 + 0.5), math.floor(component(col[2], 0) * 255 + 0.5), math.floor(component(col[3], 0) * 255 + 0.5))
    if alpha then hex = hex .. string.format("%02X", math.floor(component(col[4], 1) * 255 + 0.5)) end
    return hex
end

function T:TextCode(key)
    local c = self:Get()[key]
    return "|c" .. string.format("%02X", math.floor((c[4] or 1) * 255 + 0.5)) .. T.Hex(c)
end

function T.SetSolidColor(tex, r, g, b, a)
    tex:SetTexture(T.TEX.WHITE)
    tex:SetVertexColor(r or 1, g or 1, b or 1)
    tex:SetAlpha(a or 1)
end

function T:ApplyPanel(frame, bgKey, borderKey)
    self:Track(frame, function(self, c)
        self:SetBackdropColor(T.RGBA(c[bgKey or "BG_PANEL"] or c.BG_PANEL))
        self:SetBackdropBorderColor(T.RGBA(c[borderKey or "BORDER"] or c.BORDER))
    end)
end

T.BACKDROP_FLAT = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile     = false, edgeSize = 1,
    insets   = { left = 1, right = 1, top = 1, bottom = 1 },
}

T.BACKDROP_DIALOG = T.BACKDROP_FLAT

T.GLOW_TEXTURE = T.TEX.GLOW

local THIRD = { 0, 0.375, 0.625, 1 }

local function LayoutNine(frame, parts, R, withCenter, outset)
    outset = outset or 0
    local extent = R + outset
    parts[1]:SetSize(extent, extent); parts[1]:SetPoint("TOPLEFT", frame, "TOPLEFT", -outset, outset)
    parts[2]:SetSize(extent, extent); parts[2]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", outset, outset)
    parts[3]:SetSize(extent, extent); parts[3]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -outset, -outset)
    parts[4]:SetSize(extent, extent); parts[4]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outset, -outset)
    parts[5]:SetHeight(extent)
    parts[5]:SetPoint("TOPLEFT", frame, "TOPLEFT", R, outset); parts[5]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -R, outset)
    parts[6]:SetHeight(extent)
    parts[6]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", R, -outset); parts[6]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -R, -outset)
    parts[7]:SetWidth(extent)
    parts[7]:SetPoint("TOPLEFT", frame, "TOPLEFT", -outset, -R); parts[7]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -outset, R)
    parts[8]:SetWidth(extent)
    parts[8]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", outset, -R); parts[8]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outset, R)
    if withCenter then
        parts[9]:SetPoint("TOPLEFT", frame, "TOPLEFT", R, -R)
        parts[9]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -R, R)
    end
end

local function Nine(frame, tex, R, layer, sub, withCenter, outset)
    local parts = {}
    local function piece(u, v)
        local t = frame:CreateTexture(nil, layer, nil, sub)
        t:SetTexture(tex)
        -- Garder les mêmes jonctions entre les coins, les côtés et le contour à toute échelle.
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
        t:SetTexCoord(THIRD[u], THIRD[u + 1], THIRD[v], THIRD[v + 1])
        parts[#parts + 1] = t
        return t
    end
    piece(1, 1); piece(3, 1); piece(1, 3); piece(3, 3)
    piece(2, 1); piece(2, 3); piece(1, 2); piece(3, 2)
    if withCenter then piece(2, 2) end
    LayoutNine(frame, parts, R, withCenter, outset)
    return parts
end

local function Paint(parts, r, g, b, a)
    for _, t in ipairs(parts) do
        t:SetVertexColor(r or 0, g or 0, b or 0)
        t:SetAlpha(a or 1)
    end
end

T._roundButtons = setmetatable({}, { __mode = "k" })
T._roundFrames = setmetatable({}, { __mode = "k" })

local ARC_STEPS = 16
local function RoundRadius(frame, requested)
    return math.max(0, math.min(requested, frame:GetWidth() / 2, frame:GetHeight() / 2))
end

-- Les rectangles voisins partagent leurs sommets. L’épaisseur varie sans doubler le trait ni modifier le rayon.
local function Quad(texture, frame, ax, ay, bx, by, cx, cy, dx, dy)
    local left, top = math.min(ax, bx, cx, dx), math.min(ay, by, cy, dy)
    local width = math.max(0.001, math.max(ax, bx, cx, dx) - left)
    local height = math.max(0.001, math.max(ay, by, cy, dy) - top)
    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -top)
    texture:SetSize(width, height)
    texture:SetVertexOffset(UPPER_LEFT_VERTEX, ax - left, top - ay)
    texture:SetVertexOffset(UPPER_RIGHT_VERTEX, bx - left - width, top - by)
    texture:SetVertexOffset(LOWER_LEFT_VERTEX, cx - left, top - cy + height)
    texture:SetVertexOffset(LOWER_RIGHT_VERTEX, dx - left - width, top - dy + height)
end

local function NewStroke(frame, layer, sub)
    local parts = {}
    for index = 1, 4 + 4 * ARC_STEPS do
        local texture = frame:CreateTexture(nil, layer, nil, sub)
        texture:SetTexture(T.TEX.WHITE)
        if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
        if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
        parts[index] = texture
    end
    return parts
end

local function LayoutStroke(frame, parts, radius, stroke)
    local left, top = 0, 0
    local right, bottom = frame:GetWidth(), frame:GetHeight()
    local r, inner = radius, math.max(0, radius - stroke)
    local function rectangle(index, x1, y1, x2, y2)
        local texture = parts[index]
        texture:SetShown(x2 > x1 and y2 > y1)
        if x2 > x1 and y2 > y1 then Quad(texture, frame, x1, y1, x2, y1, x1, y2, x2, y2) end
    end
    rectangle(1, left + r, top, right - r, top + stroke)
    rectangle(2, left + r, bottom - stroke, right - r, bottom)
    rectangle(3, left, top + r, left + stroke, bottom - r)
    rectangle(4, right - stroke, top + r, right, bottom - r)
    local corners = {
        { left + r, top + r, math.pi }, { right - r, top + r, -math.pi / 2 },
        { right - r, bottom - r, 0 }, { left + r, bottom - r, math.pi / 2 },
    }
    local index = 4
    for _, corner in ipairs(corners) do
        local points = {}
        for step = 0, ARC_STEPS do
            local angle = corner[3] + step * math.pi / (2 * ARC_STEPS)
            local x, y = math.cos(angle), math.sin(angle)
            points[step + 1] = { corner[1] + r * x, corner[2] + r * y,
                corner[1] + inner * x, corner[2] + inner * y }
        end
        for step = 1, ARC_STEPS do
            index = index + 1
            local a, b = points[step], points[step + 1]
            Quad(parts[index], frame, a[1], a[2], b[1], b[2], a[3], a[4], b[3], b[4])
            parts[index]:SetShown(stroke > 0 and r > 0)
        end
    end
end

local function RefreshRoundButton(frame)
    local round = frame._round
    if not round then return end
    local radius = RoundRadius(frame, round.requestedRadius)
    local stroke = math.min(T.BorderWidth(frame), radius)
    local width, height = frame:GetWidth(), frame:GetHeight()
    local shapeChanged = radius ~= round.radius or width ~= round.width or height ~= round.height
    if not shapeChanged and stroke == round.stroke then return end
    round.radius, round.stroke, round.width, round.height = radius, stroke, width, height
    LayoutNine(frame, round.fill, radius, true)
    LayoutStroke(frame, round.line, radius, stroke)
    if shapeChanged and frame._glow then LayoutNine(frame, frame._glow, radius, false, frame._glowOutset) end
    if round.onLayout then round.onLayout(frame) end
end

T.RefreshRoundFrame = RefreshRoundButton

function T:RefreshRoundButtons()
    for frame in pairs(self._roundFrames) do RefreshRoundButton(frame) end
end

function T:RoundFrame(frame, R)
    if frame._round then return frame._round end
    local requestedRadius = R
    local isButton = frame:GetObjectType() == "Button"
    R = RoundRadius(frame, R)
    local c = self:Get()
    local br, bgc, bb, ba
    local er, eg, eb, ea
    if frame.GetBackdrop and frame:GetBackdrop() then
        br, bgc, bb, ba = frame:GetBackdropColor()
        er, eg, eb, ea = frame:GetBackdropBorderColor()
    end
    if not br then br, bgc, bb, ba = T.RGBA(c.BG) end
    if not er then er, eg, eb, ea = T.RGBA(c.BORDER) end
    local fill = Nine(frame, T.TEX.ROUND_FILL, R, "BACKGROUND", -6, true)
    local line = NewStroke(frame, "BORDER", -6)
    Paint(fill, br, bgc, bb, ba)
    Paint(line, er, eg, eb, ea)
    if frame.SetBackdrop then frame:SetBackdrop(nil) end
    local round = { fill = fill, line = line, requestedRadius = requestedRadius,
        background = { br, bgc, bb, ba }, border = { er, eg, eb, ea } }
    frame.SetBackdrop = function() end
    frame.SetBackdropColor = function(_, r, g, b, a)
        round.background = { r, g, b, a == nil and 1 or a }
        Paint(fill, r, g, b, a)
    end
    frame.SetBackdropBorderColor = function(_, r, g, b, a)
        round.border = { r, g, b, a == nil and 1 or a }
        Paint(line, r, g, b, a)
    end
    frame.GetBackdropColor = function() return unpack(round.background) end
    frame.GetBackdropBorderColor = function() return unpack(round.border) end
    frame._round = round
    if isButton then self._roundButtons[frame] = true end
    self._roundFrames[frame] = true
    frame:HookScript("OnShow", RefreshRoundButton)
    frame:HookScript("OnSizeChanged", RefreshRoundButton)
    RefreshRoundButton(frame)
    return frame._round
end

function T:AddGlow(frame, size, alpha, colorKey)
    size  = size or 18
    alpha = alpha or 0.35
    -- Dans la texture, chaque coin couvre 18 px à l’intérieur du cadre et 30 px à l’extérieur.
    local round = self:RoundFrame(frame, size * 0.6)
    local parts = Nine(frame, T.TEX.GLOW9, round.radius, "BACKGROUND", -7, false, size)
    -- Un halo doit éclaircir le décor sans assombrir les composantes absentes de sa teinte.
    for _, texture in ipairs(parts) do texture:SetBlendMode("ADD") end
    frame._glow, frame._glowOutset = parts, size
    frame.SetGlowColor = function(_, r, g, b, a)
        Paint(parts, r, g, b, alpha * (a == nil and 1 or a))
    end
    self:Color(frame, "SetGlowColor", colorKey or "ACCENT")
    return parts
end

function T:AddScanlines(frame, alpha)
    local tex = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
    tex:SetTexture(T.TEX.SCAN)
    tex:SetAllPoints(frame)
    self:Track(tex, function(texture, c) texture:SetVertexColor(T.RGBA(c.ACCENT)) end)
    tex:SetAlpha(alpha or 0.025)
    local function fit(self, w, h)
        w = w or self:GetWidth() or 64
        h = h or self:GetHeight() or 64
        tex:SetTexCoord(0, math.max(1, w / 64), 0, math.max(1, h / 64))
    end
    frame:HookScript("OnSizeChanged", fit)
    fit(frame)
    return tex
end

function T:StyleWindow(frame, opts)
    opts = opts or {}
    local c = self:Get()
    frame:SetBackdrop(T.BACKDROP_FLAT)
    frame:SetBackdropColor(T.RGBA(c[opts.bg or "BG"]))
    frame:SetBackdropBorderColor(T.RGBA(c.BORDER))
    local glowSize = opts.glowSize or 22
    if opts.glow ~= false then self:AddGlow(frame, glowSize, opts.glowAlpha or 0.30) end
    if opts.scan ~= false then self:AddScanlines(frame) end
    self:Track(frame, function(self, colors)
        self:SetBackdropColor(T.RGBA(colors[opts.bg or "BG"]))
        self:SetBackdropBorderColor(T.RGBA(colors.BORDER))
    end)
end
