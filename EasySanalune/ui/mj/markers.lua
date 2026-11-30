local UI = _G.EasySanaluneUI
local I, W, T = UI._internals, UI.Widgets, UI.Theme
local function L(key, ...) return I.l_get(key, ...) end
local dialog
-- Les indices des marqueurs au sol diffèrent de ceux des icônes de cible.
local targetIcons = { 6, 4, 3, 7, 1, 2, 5, 8 }
local symbolKeys = { "marker_symbol_1", "marker_symbol_2", "marker_symbol_3", "marker_symbol_4",
  "marker_symbol_5", "marker_symbol_6", "marker_symbol_7", "marker_symbol_8" }

local function build_dialog()
  local frame = I.create_themed_draggable_modal("EasySanaluneMovementMarkerDialog", 410, 394, 500, "movement_markers", true)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  W.CloseButton(frame)
  local title = W.Label(frame, L("marker_title"), 14, true)
  title:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -12)
  local instructions = W.Label(frame, L("marker_instructions"))
  instructions:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -40)
  instructions:SetWidth(386); instructions:SetHeight(48); instructions:SetWordWrap(true)
  instructions:SetJustifyV("TOP")

  local playerButton = W.NewButton(frame, L("marker_no_player"), 386)
  playerButton.text:SetWordWrap(false)
  playerButton.text:SetMaxLines(1)
  playerButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -95)
  local speedLabel = W.Label(frame, "")
  speedLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -127)
  speedLabel:SetWidth(386); speedLabel:SetHeight(18)
  local limitLabel = W.Label(frame, "", 11, true)
  limitLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -148)
  limitLabel:SetWidth(386); limitLabel:SetHeight(18)
  local symbolLabel = W.Label(frame, L("marker_symbol"))
  symbolLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -172)
  local statusLabel = W.Label(frame, "")
  statusLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -234)
  statusLabel:SetWidth(386); statusLabel:SetHeight(44); statusLabel:SetWordWrap(true)
  statusLabel:SetJustifyV("TOP")
  local hint = W.Label(frame, L("marker_phase"), 10)
  hint:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -354)
  hint:SetWidth(386); hint:SetHeight(28); hint:SetWordWrap(true)

  local menu = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  W.DialogSurface(menu)
  menu:SetPoint("TOPLEFT", playerButton, "BOTTOMLEFT", 0, -2)
  menu:SetSize(386, 204)
  menu:SetFrameLevel(frame:GetFrameLevel() + 30)
  menu:EnableMouse(true)
  local scroll = W.ScrollArea(menu, -6, 6)
  local optionRows = {}
  menu:Hide()
  frame.playerButton, frame.playerMenu, frame.speedLabel, frame.limitLabel = playerButton, menu, speedLabel, limitLabel
  frame.statusLabel, frame.symbolButtons = statusLabel, {}
  frame.selectedMarker = 1

  local function select_player(player)
    frame.selectedName, frame.selectedGuid = player.name, player.guid
    UI.movementMarkers.status = nil
    local owned = UI.movementMarkers.bindings[player.guid]
    if owned then frame.selectedMarker = owned.marker end
    menu:Hide()
    UI.RequestMovementMarkerInfo(player.name)
    frame.Refresh()
  end
  frame.SelectPlayer = select_player

  local function refresh_roster()
    local players = UI.GetGroupMovementPlayers()
    for index, player in ipairs(players) do
      local row = optionRows[index]
      if not row then
        row = W.MenuButton(scroll.scrollChild, "", 340, 24)
        row.text:SetWordWrap(false)
        row.text:SetMaxLines(1)
        row:SetPoint("TOPLEFT", scroll.scrollChild, "TOPLEFT", 2, -(index - 1) * 26 - 2)
        row:SetPoint("RIGHT", scroll.scrollChild, "RIGHT", -2, 0)
        row:SetScript("OnClick", function(self) select_player(self.player) end)
        optionRows[index] = row
      end
      row.player = player
      local speed = player.speed and string.format(L("marker_speed_percent"), player.speed) or L("marker_speed_unknown")
      row:SetText(string.format(L("marker_player_option"), I.get_display_name_for(player.name), speed))
      row:SetShown(true)
    end
    for index = #players + 1, #optionRows do optionRows[index]:Hide() end
    scroll.scrollChild:SetHeight(math.max(24, #players * 26 + 4))
    return players
  end
  playerButton:SetScript("OnClick", function()
    refresh_roster()
    menu:SetShown(not menu:IsShown())
    if menu:IsShown() then I.register_menu_open("movementMarkerPlayers", menu) end
  end)

  for marker = 1, 8 do
    local button = W.NewButton(frame, "", 40)
    button:SetHeight(34)
    button:SetPoint("TOPLEFT", frame, "TOPLEFT", 24 + (marker - 1) * 46, -191)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. targetIcons[marker])
    icon:SetSize(23, 23); icon:SetPoint("CENTER")
    button:SetScript("OnClick", function()
      frame.selectedMarker = marker
      UI.movementMarkers.status = nil
      frame.Refresh()
    end)
    button:HookScript("OnEnter", function(self)
      local used = IsRaidMarkerActive and IsRaidMarkerActive(marker)
      UI.Tooltip:SetOwner(self, "ANCHOR_RIGHT")
      UI.Tooltip:SetText(L(symbolKeys[marker]) .. "\n" .. L(used and "marker_used" or "marker_free"))
      UI.Tooltip:Show()
    end)
    button:HookScript("OnLeave", function() UI.Tooltip:Hide() end)
    frame.symbolButtons[marker] = button
  end

  local function secure_button(text, width, x)
    local button = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate,BackdropTemplate")
    button:SetSize(width, 26)
    button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -285)
    button.text = W.Label(button, text)
    button.text:SetPoint("CENTER")
    W.Button(button, true)
    button:SetAttribute("type", "macro")
    button:SetAttribute("macrotext", "")
    button:RegisterForClicks("LeftButtonUp")
    return button
  end
  local place = secure_button(L("marker_place"), 190, 12)
  local measure = W.NewButton(frame, L("marker_measure"), 190, function()
    UI.MeasureMovementMarker(frame.selectedName, frame.selectedMarker)
  end, true)
  measure:SetPoint("TOPLEFT", frame, "TOPLEFT", 208, -285)
  local remove = secure_button(L("marker_release"), 386, 12)
  remove:ClearAllPoints()
  remove:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -317)
  frame.placeButton, frame.measureButton, frame.removeButton = place, measure, remove
  place:SetScript("PreClick", function(self) UI.PrepareMovementMarker(self, frame.selectedName, frame.selectedMarker) end)
  place:SetScript("PostClick", UI.FinishMovementMarker)
  remove:SetScript("PreClick", function(self) UI.PrepareMovementMarkerRemoval(self, frame.selectedName) end)
  remove:SetScript("PostClick", UI.FinishMovementMarkerRemoval)

  local updating = false
  function frame.Refresh()
    if updating then return end
    updating = true
    local players = refresh_roster()
    local selected
    for _, player in ipairs(players) do if player.guid == frame.selectedGuid then selected = player end end
    if selected then
      frame.selectedName = selected.name
      local speed = selected.speed and string.format(L("marker_speed_percent"), selected.speed) or L("marker_speed_unknown")
      playerButton:SetText(string.format(L("marker_player_option"), I.get_display_name_for(selected.name), speed))
      speedLabel:SetText(selected.speed and string.format(L("marker_speed"), selected.speed,
        _G.EasySanaluneCore.Movement.allowed_yards(selected.speed, UI.GetCombatMovementYards())) or L("marker_waiting"))
      UI.RequestMovementMarkerInfo(selected.name)
    else
      frame.selectedName, frame.selectedGuid = nil, nil
      playerButton:SetText(L("marker_no_player")); speedLabel:SetText("")
    end
    local binding = selected and UI.movementMarkers.bindings[selected.guid]
    limitLabel:SetText(binding and binding.yards and string.format(L("marker_current_limit"), binding.yards) or L("marker_no_limit"))
    local reason = UI.GetMovementMarkerBlockReason(frame.selectedName, frame.selectedMarker)
    local measureReason = UI.GetMovementMarkerBlockReason(frame.selectedName, frame.selectedMarker, true)
    measure:SetEnabled(measureReason == nil)
    measure:SetAlpha(measureReason and 0.45 or 1)
    local locked = InCombatLockdown()
    if not locked then
      place:SetEnabled(reason == nil)
      remove:SetEnabled(binding ~= nil and UI.CanManageMovementMarkers())
    end
    place:SetAlpha(reason and 0.45 or 1)
    remove:SetAlpha(binding and not locked and 1 or 0.45)
    for index, button in ipairs(frame.symbolButtons) do
      T:Color(button, "SetBackdropBorderColor", index == frame.selectedMarker and "BUTTON_BORDER_PRIMARY" or "BUTTON_BORDER")
      local busy = IsRaidMarkerActive and IsRaidMarkerActive(index)
      button:SetAlpha(busy and not (binding and binding.marker == index) and 0.4 or 1)
    end
    statusLabel:SetText(UI.movementMarkers.status or (not measureReason and L("marker_ready_to_measure"))
      or (reason and L(reason)) or L("marker_ready"))
    updating = false
  end
  local elapsed = 0
  frame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed >= 0.5 then elapsed = 0; frame.Refresh() end
  end)
  frame:HookScript("OnHide", function() menu:Hide() end)
  return frame
end

function UI.OpenMovementMarkerDialog()
  if InCombatLockdown() then I.l_print("marker_lockdown"); return end
  dialog = dialog or build_dialog()
  UI.MovementMarkerDialog = dialog
  I.apply_modal_position(dialog, "movement_markers")
  dialog:Show()
  I.register_menu_open("movementMarkerDialog", dialog)
  dialog.Refresh()
end

function UI.RefreshMovementMarkerDialog()
  if dialog and dialog:IsShown() then dialog.Refresh() end
end
