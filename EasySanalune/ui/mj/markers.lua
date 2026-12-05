local UI = _G.EasySanaluneUI
local I, W, T = UI._internals, UI.Widgets, UI.Theme
local function L(key, ...) return I.l_get(key, ...) end
local dialog
-- Les indices des marqueurs au sol diffèrent de ceux des icônes de cible.
local targetIcons = { 6, 4, 3, 7, 1, 2, 5, 8 }
local symbolKeys = { "marker_symbol_1", "marker_symbol_2", "marker_symbol_3", "marker_symbol_4",
  "marker_symbol_5", "marker_symbol_6", "marker_symbol_7", "marker_symbol_8" }

local function build_dialog()
  local frame = I.create_themed_draggable_modal("EasySanaluneMovementMarkerDialog", 410, 250, 500, "movement_markers", true)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  W.CloseButton(frame)
  local title = W.Label(frame, L("marker_title"), 14, true)
  title:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -12)
  local instructions = W.Label(frame, L("marker_instructions"))
  instructions:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -40)
  instructions:SetWidth(386); instructions:SetHeight(42); instructions:SetWordWrap(true)
  instructions:SetJustifyV("TOP")

  local statusLabel = W.Label(frame, "")
  statusLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -131)
  statusLabel:SetWidth(386); statusLabel:SetHeight(40); statusLabel:SetWordWrap(true)
  statusLabel:SetJustifyV("TOP")
  local current = W.Label(frame, "", 11, true)
  current:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -220)
  current:SetWidth(386); current:SetHeight(18)
  local symbols, selectedMarker = {}, 1

  for marker = 1, 8 do
    local button = W.NewButton(frame, "", 40)
    button:SetHeight(34)
    button:SetPoint("TOPLEFT", frame, "TOPLEFT", 24 + (marker - 1) * 46, -88)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. targetIcons[marker])
    icon:SetSize(23, 23); icon:SetPoint("CENTER")
    button:SetScript("OnClick", function()
      selectedMarker = marker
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
    symbols[marker] = button
  end

  local function secure_button(text, width, x)
    local button = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate,BackdropTemplate")
    button:SetSize(width, 26)
    button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -181)
    button.text = W.Label(button, text)
    button.text:SetPoint("CENTER")
    W.Button(button, true)
    button:SetAttribute("type", "macro")
    button:SetAttribute("macrotext", "")
    button:RegisterForClicks("LeftButtonUp")
    return button
  end
  local place = secure_button(L("marker_place"), 190, 12)
  local remove = secure_button(L("marker_release"), 190, 208)
  place:SetScript("PreClick", function(self) UI.PrepareMovementMarker(self, selectedMarker) end)
  place:SetScript("PostClick", UI.FinishMovementMarker)
  remove:SetScript("PreClick", UI.PrepareMovementMarkerRemoval)
  remove:SetScript("PostClick", UI.FinishMovementMarkerRemoval)

  function frame.Refresh()
    local state = UI.movementMarkers
    local points = state.points
    local reason = UI.GetMovementMarkerBlockReason(selectedMarker)
    local canRemove = UI.CanRemoveMovementMarkers()
    place.text:SetText(L(points[1] and not points[2] and "marker_place_second" or "marker_place"))
    if not InCombatLockdown() then
      place:SetEnabled(reason == nil)
      remove:SetEnabled(canRemove and true or false)
    end
    place:SetAlpha(reason and 0.45 or 1)
    remove:SetAlpha(canRemove and 1 or 0.45)
    for index, button in ipairs(symbols) do
      T:Color(button, "SetBackdropBorderColor", index == selectedMarker and "BUTTON_BORDER_PRIMARY" or "BUTTON_BORDER")
      local busy = IsRaidMarkerActive and IsRaidMarkerActive(index)
      button:SetAlpha(busy and 0.4 or 1)
    end
    statusLabel:SetText(state.status or (reason and L(reason))
      or L(points[1] and "marker_second_point" or "marker_ready"))
    current:SetText(L("marker_group_current", UI.GetCombatMovementYards()))
  end
  local elapsed = 0
  frame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed >= 0.5 then elapsed = 0; frame.Refresh() end
  end)
  return frame
end

function UI.OpenMovementMarkerDialog()
  if InCombatLockdown() then I.l_print("marker_lockdown"); return end
  dialog = dialog or build_dialog()
  I.apply_modal_position(dialog, "movement_markers")
  dialog:Show()
  I.register_menu_open("movementMarkerDialog", dialog)
  dialog.Refresh()
end

function UI.RefreshMovementMarkerDialog()
  if dialog and dialog:IsShown() then dialog.Refresh() end
end
