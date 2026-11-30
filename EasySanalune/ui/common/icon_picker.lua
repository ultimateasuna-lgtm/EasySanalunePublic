local UI = _G.EasySanaluneUI
local I, W = UI._internals, UI.Widgets
local L = _G.EasySanaluneLocale.get
local COLUMNS, VISIBLE_ROWS = 10, 6

-- Les mêmes boutons affichent les rangées visibles du catalogue d’icônes.
function UI.OpenIconPicker(currentIcon, onSelect, icons, onPreview)
  if type(onSelect) ~= "function" then return end
  local modal = UI.ICON_PICKER_MODAL
  if not modal then
    modal = I.create_themed_draggable_modal("EasySanaluneIconPicker", 440, 389, 250, "icon_picker", true)
    I.apply_modal_position(modal, "icon_picker")
    W.CloseButton(modal)
    W.Label(modal, L("modal_icon_picker_title"), 14, true):SetPoint("TOPLEFT", 14, -10)
    W.Label(modal, L("modal_search")):SetPoint("TOPLEFT", 14, -42)
    modal.search = _G.StdUi:SimpleEditBox(modal, 306, 22, "")
    modal.search:SetPoint("TOPRIGHT", -14, -36)
    W.EditBox(modal.search)
    modal.selection = W.Label(modal, "", 10)
    modal.selection:SetPoint("TOPLEFT", 14, -64)
    modal.selection:SetWidth(412)
    modal.selection:SetWordWrap(false)
    local grid = CreateFrame("Frame", nil, modal, "BackdropTemplate")
    grid:SetPoint("TOPLEFT", 14, -83)
    grid:SetSize(412, 252)
    W.Panel(grid, true)
    local bar = CreateFrame("Slider", nil, grid, "BackdropTemplate")
    grid.scrollBar = bar
    bar:SetPoint("TOPRIGHT", -9, -9)
    bar:SetSize(10, 234)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:SetValue(0)
    local thumb = bar:CreateTexture(nil, "ARTWORK")
    bar:SetThumbTexture(thumb)
    bar:EnableMouse(true)
    W.Scrollbar(grid)
    modal.iconButtons = {}
    function modal:RefreshIcons()
      local offset = math.floor(bar:GetValue() + 0.5) * COLUMNS
      for index, button in ipairs(self.iconButtons) do
        button.iconValue = self.filtered[offset + index]
        button.iconTexture:SetTexture(button.iconValue)
        button:SetShown(button.iconValue ~= nil)
        button.selectionMark:SetShown(button.iconValue ~= nil and button.iconValue == self.pendingIcon)
      end
      self.selection:SetText(L("modal_selection") .. " " .. tostring((self.pendingIcon or ""):match("[^\\/]+$") or ""))
    end
    modal.applyFilter = function(text)
      local query = string.lower(tostring(text or ""))
      modal.filtered = {}
      for _, path in ipairs(modal.icons or {}) do
        if query == "" or string.find(string.lower(path), query, 1, true) then
          modal.filtered[#modal.filtered + 1] = path
        end
      end
      local maxRow = math.max(0, math.ceil(#modal.filtered / COLUMNS) - VISIBLE_ROWS)
      bar:SetMinMaxValues(0, maxRow)
      bar:SetValue(0)
      bar:SetShown(maxRow > 0)
      modal:RefreshIcons()
    end
    bar:SetScript("OnValueChanged", function()
      UI.Tooltip:Hide()
      modal:RefreshIcons()
    end)
    local function scroll_row(_, delta)
      if delta ~= 0 then bar:SetValue(bar:GetValue() + (delta > 0 and -1 or 1)) end
    end
    grid:EnableMouse(true)
    grid:EnableMouseWheel(true)
    grid:SetScript("OnMouseWheel", scroll_row)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", scroll_row)
    for index = 1, COLUMNS * VISIBLE_ROWS do
      local button = CreateFrame("Button", nil, grid)
      button:SetSize(34, 34)
      button:SetPoint("TOPLEFT", 9 + ((index - 1) % COLUMNS) * 38, -9 - math.floor((index - 1) / COLUMNS) * 40)
      button.iconTexture = button:CreateTexture(nil, "ARTWORK")
      button.iconTexture:SetAllPoints(button)
      button.selectionMark = button:CreateTexture(nil, "OVERLAY")
      button.selectionMark:SetTexture([[Interface\Buttons\UI-CheckBox-Check]])
      button.selectionMark:SetSize(18, 18)
      button.selectionMark:SetPoint("BOTTOMRIGHT", 0, 0)
      button:EnableMouseWheel(true)
      button:SetScript("OnMouseWheel", scroll_row)
      button:SetScript("OnClick", function(self)
        modal.pendingIcon = self.iconValue
        modal:RefreshIcons()
        if modal.onPreview then modal.onPreview(self.iconValue) end
      end)
      button:HookScript("OnEnter", function(self)
        if not self.iconValue then return end
        UI.Tooltip:SetOwner(self, "ANCHOR_RIGHT")
        UI.Tooltip:SetText(self.iconValue:match("[^\\/]+$") or self.iconValue)
        UI.Tooltip:Show()
      end)
      button:HookScript("OnLeave", function() UI.Tooltip:Hide() end)
      modal.iconButtons[index] = button
    end
    local function confirm_icon(icon)
      local callback = modal.onSelect
      modal.onPreview = nil
      modal:Hide()
      if callback then callback(icon) end
    end
    modal.useButton = W.NewButton(modal, L("modal_icon_use"), 130, function()
      confirm_icon(modal.pendingIcon)
    end, true)
    modal.useButton:SetPoint("BOTTOMLEFT", 14, 14)
    W.NewButton(modal, L("modal_icon_none"), 130, function()
      confirm_icon(nil)
    end):SetPoint("LEFT", modal.useButton, "RIGHT", 10, 0)
    W.NewButton(modal, L("common_close"), 130, function() modal:Hide() end):SetPoint("BOTTOMRIGHT", -14, 14)
    modal.search:SetScript("OnTextChanged", function(self) modal.applyFilter(self:GetText()) end)
    modal:HookScript("OnHide", function()
      local preview = modal.onPreview
      modal.onSelect, modal.onPreview = nil, nil
      modal.search:ClearFocus()
      if preview then preview(nil) end
    end)
    UI.ICON_PICKER_MODAL = modal

  end
  modal:Hide()
  modal.icons, modal.pendingIcon = icons or {}, currentIcon
  modal.onSelect, modal.onPreview = onSelect, onPreview
  modal.search:SetText("")
  modal.applyFilter("")
  modal:Show()
end
