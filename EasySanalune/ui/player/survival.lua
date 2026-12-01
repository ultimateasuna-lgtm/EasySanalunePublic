local UI = _G.EasySanaluneUI
local I = UI._internals
local Core = _G.EasySanaluneCore

local PLAYER_SURVIVAL_CACHE_TTL = 30
local PLAYER_SURVIVAL_REQUEST_COOLDOWN = 2
local PLAYER_SURVIVAL_HOVER_INTERVAL = 0.1
local PLAYER_SURVIVAL_FADE_IN_DURATION = 0.08
local PLAYER_SURVIVAL_FADE_OUT_DELAY = 1.0
local PLAYER_SURVIVAL_FADE_OUT_DURATION = 1
local PLAYER_SURVIVAL_SCREEN_OFFSET_X = -100
local PLAYER_SURVIVAL_SCREEN_OFFSET_Y = -20
local survivalRequests = {}

local function normalize_player_name_key(playerName)
  local raw = tostring(playerName or "")
  raw = string.gsub(raw, "^%s+", "")
  raw = string.gsub(raw, "%s+$", "")
  if raw == "" then
    return nil
  end
  if type(Ambiguate) == "function" then
    raw = Ambiguate(raw, "short")
  end
  return raw ~= "" and raw or nil
end

I.get_display_name_for = function(playerName)
  local n = tostring(playerName or "")
  if n == "" then return n end
  local localRaw = UnitName("player") or ""
  local localShort = (type(Ambiguate) == "function") and Ambiguate(localRaw, "short") or localRaw
  local nShort = (type(Ambiguate) == "function") and Ambiguate(n, "short") or n
  if localShort ~= "" and nShort == localShort then
    local disp = string.match(tostring(I.getState() and I.getState().display_name or ""), "^%s*(.-)%s*$")
    if disp and disp ~= "" then return disp end
    return nShort ~= "" and nShort or n
  end
  local key = normalize_player_name_key(n)
  local cached = key and UI.playerSurvivalStates and UI.playerSurvivalStates[key]
  if cached then
    local disp = string.match(tostring(cached.display_name or ""), "^%s*(.-)%s*$")
    if disp and disp ~= "" then return disp end
  end
  return nShort ~= "" and nShort or n
end

local function player_survival_unit_name(unit)
  if not unit or (unit ~= "player" and not (UnitExists(unit) and UnitIsPlayer(unit))) then return end
  local name, realm = UnitName(unit)
  if not name or name == "" or name == UNKNOWNOBJECT then return end
  if realm and realm ~= "" then return name .. "-" .. realm:gsub("[%s-]", "") end
  return name
end

local function cache_player_survival(playerName, source, timestamp)
  local cacheKey = normalize_player_name_key(playerName)
  if not cacheKey then
    return
  end
  source.originalPlayerArmor = Core.armor_settings(Core.normalize_armor_type(source.armor_type), source)
  local snapshot = I.get_survival_snapshot(source)
  survivalRequests[cacheKey] = nil
  UI.playerSurvivalStates[cacheKey] = {
    player_name = tostring(playerName or cacheKey),
    timestamp = tonumber(timestamp) or GetTime(),
    hit_points = snapshot.hit_points,
    max_hit_points = type(source) == "table" and Core.Damage.amount(source.max_hit_points) or nil,
    unconscious_at = snapshot.unconscious_at,
    armor_type = snapshot.armor_type,
    durability_current = snapshot.durability_current,
    durability_max = snapshot.durability_max,
    durability_infinite = snapshot.durability_infinite and true or false,
    originalPlayerArmor = snapshot.originalPlayerArmor,
    rda = snapshot.rda,
    rda_crit = snapshot.rda_crit,
    barrier = type(source) == "table" and source.barrier or nil,
    display_name = tostring(type(source) == "table" and source.display_name or ""),
    public_version = type(source) == "table" and source.public_version or nil,
  }
end

local function get_cached_player_survival(playerName)
  local cacheKey = normalize_player_name_key(playerName)
  if not cacheKey then
    return nil
  end

  local localPlayerKey = normalize_player_name_key(player_survival_unit_name("player"))
  if localPlayerKey and cacheKey == localPlayerKey then
    local state = I.getState()
    if not state then return nil end
    local snapshot = Core.Modifiers.snapshot(state, Core.Spells.get_list(state))
    snapshot.display_name = state.display_name
    snapshot.barrier = Core.Damage.player_barrier_status(state)
    snapshot.public_version = Core.VERSION
    return snapshot
  end

  return UI.playerSurvivalStates[cacheKey]
end

local function request_player_survival_sync(playerName, cacheKey, localName, now)
  local request = survivalRequests[cacheKey]
  if request and now < request.retryAt then return end
  -- Espacer les nouvelles tentatives quand le joueur ne répond pas.
  local delay = request and math.min(2 * request.delay, PLAYER_SURVIVAL_CACHE_TTL) or PLAYER_SURVIVAL_REQUEST_COOLDOWN
  request = { retryAt = now + delay, delay = delay }
  survivalRequests[cacheKey] = request
  local msg = Core.Protocol.build_player_survival_request(localName, now, true, Core.VERSION, true)
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, "WHISPER", playerName)
  C_Timer.After(0.5, function()
    if survivalRequests[cacheKey] ~= request then return end
    local legacy = Core.Protocol.build_player_survival_request(localName, now, true, Core.VERSION)
    C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, legacy, "WHISPER", playerName)
  end)
end

local function cancel_player_survival_hover_hide(frame)
  if not frame then
    return
  end

  frame._easySanaluneHideAt = nil
  if UIFrameFadeRemoveFrame then
    UIFrameFadeRemoveFrame(frame)
  end
  frame._easySanaluneIsFadingOut = false
  if frame:IsShown() then
    frame:SetAlpha(1)
  end
end

local function fade_in_player_survival_hover_frame(frame)
  if not frame then
    return
  end

  cancel_player_survival_hover_hide(frame)

  if not frame:IsShown() then
    frame:SetAlpha(0)
    frame:Show()
  end

  if UIFrameFadeIn then
    UIFrameFadeIn(frame, PLAYER_SURVIVAL_FADE_IN_DURATION, tonumber(frame:GetAlpha()) or 0, 1)
  else
    frame:SetAlpha(1)
    frame:Show()
  end
end

local function fade_out_player_survival_hover_frame(frame, immediate)
  if not frame then
    return
  end

  frame._easySanaluneHideAt = nil
  frame.currentPlayerName = nil
  frame.currentSnapshot = nil
  frame.currentActorKey = nil

  if not frame:IsShown() then
    frame._easySanaluneIsFadingOut = false
    frame:SetAlpha(1)
    return
  end

  if UIFrameFadeRemoveFrame then
    UIFrameFadeRemoveFrame(frame)
  end

  if immediate or not UIFrameFadeOut then
    frame._easySanaluneIsFadingOut = false
    frame:SetAlpha(1)
    frame:Hide()
    return
  end

  local startAlpha = tonumber(frame:GetAlpha()) or 1
  if startAlpha <= 0 then
    startAlpha = 1
  end

  frame._easySanaluneIsFadingOut = true
  UIFrameFadeOut(frame, PLAYER_SURVIVAL_FADE_OUT_DURATION, startAlpha, 0)
  if frame.fadeInfo then
    frame.fadeInfo.finishedFunc = function()
      frame._easySanaluneIsFadingOut = false
      frame:SetAlpha(1)
      frame:Hide()
    end
  end
end

local protectionKeys = { "damage_rdb", "damage_rdb_physical", "damage_rdb_magic", "damage_barrier" }
local function protection_text(source)
  local values = {}
  local defenses = type(source) == "table" and source.barrier
  if defenses then
    if defenses.rdb_physical and defenses.rdb_magic then
      values.damage_rdb_physical = tostring(defenses.rdb_physical)
      values.damage_rdb_magic = tostring(defenses.rdb_magic)
    elseif defenses.rdb > 0 then
      values.damage_rdb = tostring(defenses.rdb)
    end
    if defenses.barrier_max > 0 then
      values.damage_barrier = I.l_get("damage_status_barrier", defenses.barrier_current, defenses.barrier_max)
    end
  end
  return values
end

local function health_text(snapshot, source)
  local current = tostring(tonumber(snapshot.hit_points) or I.DEFAULT_HIT_POINTS)
  local maximum = type(source) == "table" and Core.Damage.amount(source.max_hit_points)
  return maximum and maximum > 0 and (current .. "/" .. maximum) or current
end

local function survival_version_text(source)
  local version = source.public_version
  if not version then return I.l_get("ui_survival_version_unknown") end

  local major, minor, patch = version:match("^(%d+)%.(%d+)%.(%d+)$")
  local localMajor, localMinor, localPatch = Core.VERSION:match("^(%d+)%.(%d+)%.(%d+)$")
  local difference = 0
  if major and localMajor then
    difference = tonumber(major) - tonumber(localMajor)
    if difference == 0 then difference = tonumber(minor) - tonumber(localMinor) end
    if difference == 0 then difference = tonumber(patch) - tonumber(localPatch) end
  end
  if difference < 0 then return I.l_get("ui_survival_version_older", version) end
  if difference > 0 then return I.l_get("ui_survival_version_newer", version) end
  return "EasySanalune v" .. version
end

local function append_survival_tooltip_lines(tooltip, source)
  if not tooltip then
    return
  end

  local snapshot = I.get_survival_snapshot(source)
  tooltip:AddLine(" ")
  UI.Widgets.TooltipLine(tooltip, I.l_get("ui_current_status_title"), "HIGHLIGHT")

  if tooltip.AddDoubleLine then
    UI.Widgets.TooltipPair(tooltip, I.l_get("vitality_status"), I.l_get(Core.is_unconscious(snapshot) and "vitality_unconscious" or "vitality_conscious"))
    UI.Widgets.TooltipPair(tooltip, I.l_get("ui_label_hit_points"), health_text(snapshot, source))
    UI.Widgets.TooltipPair(tooltip, I.l_get("ui_label_armor_type"), I.get_armor_type_label(snapshot.armor_type))
    UI.Widgets.TooltipPair(tooltip, I.l_get("ui_label_durability"), I.format_durability_text(snapshot))
    UI.Widgets.TooltipPair(tooltip, I.l_get("ui_label_rda"), tostring(tonumber(snapshot.rda) or 0))
    UI.Widgets.TooltipPair(tooltip, I.l_get("ui_label_rda_crit"), tostring(tonumber(snapshot.rda_crit) or 0))
  else
    UI.Widgets.TooltipLine(tooltip, I.l_get("vitality_status") .. " : " .. I.l_get(Core.is_unconscious(snapshot) and "vitality_unconscious" or "vitality_conscious"), "TEXT_DIM")
    UI.Widgets.TooltipLine(tooltip, string.format("%s %s", I.l_get("ui_label_hit_points"), health_text(snapshot, source)), "TEXT_DIM")
    UI.Widgets.TooltipLine(tooltip, string.format("%s : %s", I.l_get("ui_label_armor_type"), I.get_armor_type_label(snapshot.armor_type)), "TEXT_DIM")
    UI.Widgets.TooltipLine(tooltip, string.format("%s : %s", I.l_get("ui_label_durability"), I.format_durability_text(snapshot)), "TEXT_DIM")
    UI.Widgets.TooltipLine(tooltip, string.format("%s : %s", I.l_get("ui_label_rda"), tostring(tonumber(snapshot.rda) or 0)), "TEXT_DIM")
    UI.Widgets.TooltipLine(tooltip, string.format("%s : %s", I.l_get("ui_label_rda_crit"), tostring(tonumber(snapshot.rda_crit) or 0)), "TEXT_DIM")
  end
  local protections = protection_text(source)
  for _, key in ipairs(protectionKeys) do
    if protections[key] then
      if tooltip.AddDoubleLine then UI.Widgets.TooltipPair(tooltip, I.l_get(key), protections[key])
      else UI.Widgets.TooltipLine(tooltip, I.l_get(key) .. "  " .. protections[key], "TEXT_DIM") end
    end
  end
  UI.Widgets.TooltipLine(tooltip, survival_version_text(source), "TEXT_DIM")
end

local function ensure_player_survival_hover_frame()
  if UI.playerSurvivalHoverFrame then
    return UI.playerSurvivalHoverFrame
  end

  local frame = CreateFrame("Frame", "EasySanalunePlayerSurvivalHoverFrame", UIParent, "BackdropTemplate")
  frame:SetSize(220, 168)
  frame:SetPoint("RIGHT", UIParent, "RIGHT", PLAYER_SURVIVAL_SCREEN_OFFSET_X, PLAYER_SURVIVAL_SCREEN_OFFSET_Y)
  frame:SetFrameStrata("TOOLTIP")
  frame:SetFrameLevel(240)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(false)
  if I.getStdUi() and I.getStdUi().ApplyBackdrop then
    I.getStdUi():ApplyBackdrop(frame, 'panel')
  end
  I.apply_panel_theme(frame, false, true)
  if frame.SetBackdropColor then
    UI.Theme:Color(frame, "SetBackdropColor", "BG_PANEL")
  end
  if frame.SetBackdropBorderColor then
    UI.Theme:Color(frame, "SetBackdropBorderColor", "BUTTON_BORDER")
  end

  frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -8)
  frame.title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
  frame.title:SetJustifyH("LEFT")
  I.style_font_string(frame.title, true)
  frame.version = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  frame.version:SetJustifyH("RIGHT")
  UI.Widgets.Font(frame.version, false, 11)

  frame.values = {}
  local rowKeys = {
    "vitality_status",
    "ui_label_hit_points",
    "ui_label_armor_type",
    "ui_label_durability",
    "ui_label_rda",
    "ui_label_rda_crit",
  }
  for _, key in ipairs(protectionKeys) do rowKeys[#rowKeys + 1] = key end

  local previous = frame.title
  for i = 1, #rowKeys do
    local key = rowKeys[i]
    local row = CreateFrame("Frame", nil, frame)
    row:SetSize(204, 18)
    row:SetPoint("TOPLEFT", previous, i == 1 and "BOTTOMLEFT" or "BOTTOMLEFT", 0, i == 1 and -8 or -4)

    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.label:SetWidth(92)
    row.label:SetJustifyH("LEFT")
    row.label:SetText(I.l_get(key))
    I.style_font_string(row.label)

    row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.value:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.value:SetWidth(104)
    row.value:SetJustifyH("RIGHT")
    I.style_font_string(row.value, true)

    frame.values[key] = row.value
    if key == "vitality_status" then frame.statusRow = row end
    if key == "ui_label_rda_crit" then frame.lastBaseRow = row end
    if frame.lastBaseRow and row ~= frame.lastBaseRow then row:Hide() end
    previous = row
  end

  frame:Hide()
  UI.playerSurvivalHoverFrame = frame
  return frame
end

local function update_survival_values(frame, source)
  local snapshot = I.get_survival_snapshot(source)
  local condition = frame.currentActorKey and UI.ConditionsStatusText and UI.ConditionsStatusText(frame.currentActorKey)
  frame.values.vitality_status:SetText(Core.is_unconscious(snapshot) and I.l_get("vitality_unconscious") or condition or I.l_get("vitality_conscious"))
  frame.values.vitality_status:SetHeight(0)
  local statusHeight = math.max(18, frame.values.vitality_status:GetStringHeight() + 2)
  frame.values.vitality_status:SetHeight(statusHeight)
  frame.statusRow:SetHeight(statusHeight)
  frame.values["ui_label_hit_points"]:SetText(health_text(snapshot, source))
  frame.values["ui_label_armor_type"]:SetText(I.get_armor_type_label(snapshot.armor_type))
  frame.values["ui_label_durability"]:SetText(I.format_durability_text(snapshot))
  frame.values["ui_label_rda"]:SetText(tostring(tonumber(snapshot.rda) or 0))
  frame.values["ui_label_rda_crit"]:SetText(tostring(tonumber(snapshot.rda_crit) or 0))
  local protections = protection_text(source)
  local lastRow, protectionHeight = frame.lastBaseRow, 0
  for _, key in ipairs(protectionKeys) do
    local value = frame.values[key]
    local row = value:GetParent()
    value:SetText(protections[key] or "")
    row:SetShown(protections[key] ~= nil)
    if protections[key] then
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", lastRow, "BOTTOMLEFT", 0, -4)
      lastRow, protectionHeight = row, protectionHeight + 22
    end
  end
  frame.title:SetHeight(0)
  frame.title:SetHeight(math.max(14, frame.title:GetStringHeight()))
  frame.version:SetText(survival_version_text(source))
  frame.version:ClearAllPoints()
  frame.version:SetPoint("TOPLEFT", lastRow, "BOTTOMLEFT", 0, -8)
  frame.version:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
  frame.version:SetHeight(0)
  frame.version:SetHeight(math.max(14, frame.version:GetStringHeight()))
  frame:SetHeight(162 + statusHeight - 18 + frame.title:GetHeight() + frame.version:GetHeight() + protectionHeight)
end

function I.refresh_own_survival_hover()
  local frame = UI.playerSurvivalHoverFrame
  local name = player_survival_unit_name("player")
  if not frame or not frame:IsShown() or not name or frame.currentPlayerName ~= normalize_player_name_key(name) then return end
  local snapshot = get_cached_player_survival(name)
  if snapshot then
    frame.currentSnapshot = snapshot
    update_survival_values(frame, snapshot)
  end
end

local function show_player_survival_hover_frame(_, playerName, source, unit)
  local frame = ensure_player_survival_hover_frame()
  frame.currentPlayerName = normalize_player_name_key(playerName)
  frame.currentSnapshot = source
  unit = unit or UI.SpellGroupUnit and UI.SpellGroupUnit(playerName)
  frame.currentActorKey = unit and UnitGUID(unit)
  local displayName = tostring(playerName or "")
  if type(Ambiguate) == "function" then
    displayName = Ambiguate(displayName, "short")
  end
  -- Afficher en priorité le nom transmis par le joueur distant, puis le nom d’affichage local.
  local snapshotDisplayName = type(source) == "table" and string.match(tostring(source.display_name or ""), "^%s*(.-)%s*$") or ""
  if snapshotDisplayName ~= "" then
    displayName = snapshotDisplayName
  else
    displayName = I.local_display_name(displayName)
  end
  if displayName == "" then
    displayName = I.l_get("ui_current_status_title")
  else
    displayName = displayName .. " - " .. I.l_get("ui_current_status_title")
  end

  frame.title:SetText(displayName)
  update_survival_values(frame, source)

  fade_in_player_survival_hover_frame(frame)
end

local function refresh_player_survival_hover(unitHint)
  local unit = "mouseover"
  local name = player_survival_unit_name(unit)
  if not name then
    unit = unitHint
    if not unit and GameTooltip and GameTooltip:IsShown() and GameTooltip.GetUnit then
      local _, tooltipUnit = GameTooltip:GetUnit()
      unit = tooltipUnit
    end
    name = player_survival_unit_name(unit)
  end

  local frame = UI.playerSurvivalHoverFrame
  local now = GetTime()
  local key = normalize_player_name_key(name)
  if not key then
    if frame and frame:IsShown() and not frame._easySanaluneIsFadingOut then
      frame._easySanaluneHideAt = frame._easySanaluneHideAt or now + PLAYER_SURVIVAL_FADE_OUT_DELAY
      if now >= frame._easySanaluneHideAt then fade_out_player_survival_hover_frame(frame) end
    end
    return
  end

  local localName = player_survival_unit_name("player")
  local isLocal = key == normalize_player_name_key(localName)
  local snapshot = isLocal and frame and frame.currentPlayerName == key and frame.currentSnapshot
  if not snapshot then snapshot = get_cached_player_survival(name) end
  if snapshot then
    if not frame or frame.currentPlayerName ~= key or frame.currentActorKey ~= UnitGUID(unit)
        or frame.currentSnapshot ~= snapshot or not frame:IsShown() then
      show_player_survival_hover_frame(nil, name, snapshot, unit)
    elseif frame._easySanaluneHideAt then
      cancel_player_survival_hover_hide(frame)
    end
  elseif frame and frame:IsShown() then
    fade_out_player_survival_hover_frame(frame, true)
  end

  if not isLocal and localName and C_ChatInfo and C_ChatInfo.SendAddonMessage
      and (not snapshot or now - snapshot.timestamp >= PLAYER_SURVIVAL_CACHE_TTL) then
    request_player_survival_sync(name, key, localName, now)
  end
end

function UI.EnsurePlayerSurvivalTooltipHook()
  if UI.playerSurvivalHoverWatcher then return end

  if GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipCleared", function(tooltip)
      tooltip._easySanaluneHasSurvivalBlock = false
    end)

    GameTooltip:HookScript("OnTooltipSetUnit", function(tooltip)
      local _, unit = tooltip:GetUnit()
      local name = player_survival_unit_name(unit)
      local snapshot = name and get_cached_player_survival(name)
      if snapshot and not tooltip._easySanaluneHasSurvivalBlock then
        append_survival_tooltip_lines(tooltip, snapshot)
        tooltip._easySanaluneHasSurvivalBlock = true
        if tooltip:IsShown() then tooltip:Show() end
      end
      refresh_player_survival_hover(unit)
    end)
  end

  local watcher = CreateFrame("Frame")
  watcher:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
  watcher:SetScript("OnEvent", function() refresh_player_survival_hover() end)
  local elapsed = 0
  -- La première réponse et les nouvelles tentatives restent possibles sans infobulle visible.
  watcher:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < PLAYER_SURVIVAL_HOVER_INTERVAL then return end
    elapsed = 0
    refresh_player_survival_hover()
  end)
  UI.playerSurvivalHoverWatcher = watcher
end

I.cache_player_survival = cache_player_survival

I.get_cached_player_survival = get_cached_player_survival

I.player_survival_unit_name = player_survival_unit_name
I.refresh_player_survival_hover = refresh_player_survival_hover

I.normalize_player_name_key = normalize_player_name_key

I.show_player_survival_hover_frame = show_player_survival_hover_frame
