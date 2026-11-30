local UI = _G.EasySanaluneUI
local I = UI._internals
local Core = _G.EasySanaluneCore

local dragPreview
local ROOT_DROP_HEIGHT = 18

local function index_of(list, entry)
  for index, item in ipairs(list) do
    if item == entry then return index end
  end
end

local function can_drop_in(row, section)
  -- Les rands de base se réordonnent dans Fiche basique.
  if row.infos.is_default or (section and section.is_fixed) then
    return section ~= nil and section == row.parentSection
  end
  return true
end

local function move_row(chars, row, section, target, after)
  local source = row.parentSection
  if source and not index_of(chars, source) then return false end
  if section and not index_of(chars, section) then return false end
  if not can_drop_in(row, section) then return false end

  local sourceItems = source and source.items or chars
  local targetItems = section and section.items or chars
  local sourceIndex = index_of(sourceItems, row.infos)
  if not sourceIndex then return false end

  local targetIndex = #targetItems + 1
  if target then
    targetIndex = index_of(targetItems, target)
    if not targetIndex or (target.is_fixed and not after) then return false end
    if after then targetIndex = targetIndex + 1 end
  end

  if sourceItems == targetItems and sourceIndex < targetIndex then targetIndex = targetIndex - 1 end
  if sourceItems == targetItems and sourceIndex == targetIndex then return false end

  table.remove(sourceItems, sourceIndex)
  table.insert(targetItems, targetIndex, row.infos)
  if section then section.expanded = true end
  return true
end

local function get_drag_preview()
  if not dragPreview then
    local W = UI.Widgets
    dragPreview = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    dragPreview:SetSize(250, 32)
    dragPreview:SetFrameStrata("TOOLTIP")
    dragPreview:EnableMouse(false)
    W.Panel(dragPreview, true)
    dragPreview.label = W.Label(dragPreview, "", 11, true)
    dragPreview.label:SetPoint("LEFT", 8, 0)
    dragPreview.label:SetPoint("RIGHT", -8, 0)
    dragPreview.label:SetWordWrap(false)
    dragPreview:Hide()
  end
  return dragPreview
end

local function build_rand_scroll(StdUi)
  -- Zone de défilement des rands
  UI.scroll = StdUi:ScrollFrame(UI.BODY, I.UI_LAYOUT.mainScroll.initialWidth, I.UI_LAYOUT.mainScroll.initialHeight)
  UI.Theme:Track(UI.scroll, function(self)
    self:SetBackdropColor(0, 0, 0, 0)
    self:SetBackdropBorderColor(0, 0, 0, 0)
  end)
  if UI.scroll and UI.scroll.scrollBar then
    I.apply_scrollbar_theme(UI.scroll)
  end
  UI.update_scroll_anchor = function()
    UI.scroll:ClearAllPoints()
    UI.scroll:SetPoint("TOPLEFT", UI.BODY, "TOPLEFT", 8, -80)
    UI.scroll:SetPoint("BOTTOMRIGHT", UI.BODY, "BOTTOMRIGHT", -8, 8)
  end
  UI.update_scroll_anchor()

  local function update_scroll_guard()
    if not UI.scroll or not UI.scroll.scrollFrame or not UI.scroll.scrollBar then
      return
    end

    local yRange = UI.scroll.scrollFrame:GetVerticalScrollRange() or 0
    local hasRange = yRange > 0.005

    UI.scroll.scrollFrame:EnableMouseWheel(hasRange)
    if not hasRange then
      UI.scroll.scrollBar:SetValue(0)
      UI.scroll.scrollFrame:SetVerticalScroll(0)
    else
      local currentVal = UI.scroll.scrollBar:GetValue()
      if currentVal > yRange then
        UI.scroll.scrollBar:SetValue(yRange)
        UI.scroll.scrollFrame:SetVerticalScroll(yRange)
      end
    end
  end

  if UI.scroll and UI.scroll.scrollFrame and not UI.scroll.scrollFrame.esScrollGuardHooked then
    UI.scroll.scrollFrame.esScrollGuardHooked = true
    UI.scroll.scrollFrame:HookScript("OnScrollRangeChanged", function()
      update_scroll_guard()
    end)
    UI.scroll.scrollFrame:HookScript("OnVerticalScroll", function(_, offset)
      local yRange = UI.scroll.scrollFrame:GetVerticalScrollRange() or 0
      if offset > yRange then
        UI.scroll.scrollFrame:SetVerticalScroll(yRange)
        UI.scroll.scrollBar:SetValue(yRange)
      end
    end)
  end

  update_scroll_guard()

  -- Contenu de la liste
  UI.scrollContent = UI.scroll.scrollChild
  UI.scrollContent:SetScript("OnSizeChanged", function()
    update_scroll_guard()
  end)
  StdUi:ApplyBackdrop(UI.scrollContent, 'panel')
  UI.Theme:Track(UI.scrollContent, function(self)
    self:SetBackdropColor(0, 0, 0, 0)
    self:SetBackdropBorderColor(0, 0, 0, 0)
  end)
  if UI.scroll and UI.scroll.scrollFrame and UI.scroll.scrollFrame.SetBackdropBorderColor then
    UI.scroll.scrollFrame:SetBackdropBorderColor(0, 0, 0, 0)
  end

  local scroll = UI.scroll
  local dropLine = CreateFrame("Frame", nil, scroll)
  dropLine:SetHeight(3)
  dropLine:SetFrameLevel(scroll:GetFrameLevel() + 30)
  dropLine:EnableMouse(false)
  local lineTexture = dropLine:CreateTexture(nil, "OVERLAY")
  lineTexture:SetAllPoints(dropLine)
  UI.Theme:Track(dropLine, function(_, colors)
    lineTexture:SetColorTexture(UI.Theme.RGBA(colors.ACCENT))
  end)
  dropLine:Hide()

  scroll.dropLine = dropLine
  scroll:HookScript("OnHide", function()
    if scroll.cancelRandDrag then scroll.cancelRandDrag() end
  end)
end

-- Les lignes fixes et modifiables ont des boutons différents.
local rowPools = { fixedSection = {}, section = {}, defaultRand = {}, rand = {} }

UI.RebuildRandList = function()
  if not UI.BODY then return end
  local StdUi = I.getStdUi()
  if not UI.scroll then build_rand_scroll(StdUi) end
  local previousOffset = UI.scroll.scrollFrame:GetVerticalScroll() or 0
  if UI.scroll.cancelRandDrag then UI.scroll.cancelRandDrag() end
  UI.form_list = {}
  for _, pool in pairs(rowPools) do
    for i = 1, pool.used or 0 do
      local row = pool[i]
      row:Hide()
      row:ClearAllPoints()
      row.infos, row.parentSection, row.lastRow = nil, nil, nil
      row.is_section_item, row.wasDragged = nil, nil
    end
    pool.used = 0
  end

  local function acquire_row(entry)
    local isSection = entry.type == "section"
    local pool
    if isSection then pool = entry.is_fixed and rowPools.fixedSection or rowPools.section
    else pool = entry.is_default and rowPools.defaultRand or rowPools.rand end
    pool.used = pool.used + 1
    local row = pool[pool.used]
    if row then
      row:SetEntry(entry)
      row:Show()
    else
      local create = isSection and UI.make_section_elem or UI.make_scroll_elem
      row = create(UI.scrollContent, entry)
      pool[pool.used] = row
    end
    return row
  end

  -- Lignes affichées
  local obj_list = {}
  obj_list.N = 0
  local rootRows = {}

  local function glue_below_with_section_spacing(widget, previousWidget)
    local yOffset = 0
    if (widget and widget.is_section_item) or (previousWidget and previousWidget.is_section_item) then
      yOffset = I.UI_LAYOUT.mainScroll.sectionItemGapY
    end
    StdUi:GlueBelow(widget, previousWidget, 0, yOffset)
  end

  local state = I.getState()
  local chars, profileIndex = state.CHARS, state.profile_index
  I.normalize_chars(chars)
  local visibleChars = {}
  local query = string.lower(UI.randSearch or "")
  local function matches(entry)
    return query == "" or string.find(string.lower(tostring(entry.name or "") .. " " .. tostring(entry.info or "")), query, 1, true) ~= nil
  end
  for _, entry in ipairs(chars) do
    local include = matches(entry)
    if entry.type == "section" then
      for _, item in ipairs(entry.items or {}) do if matches(item) then include = true end end
    end
    if include then visibleChars[#visibleChars + 1] = entry end
  end
  for i = 1, #visibleChars do
    local char = visibleChars[i]
    local elem = nil

    if char.type == "section" then
      elem = acquire_row(char)
      StdUi:GlueLeft(elem, UI.scrollContent, 2, 0, 0, 0)
      StdUi:GlueRight(elem, UI.scrollContent, -24, 0, 0, 0)

      obj_list[obj_list.N] = elem
      obj_list.N = obj_list.N + 1

      if obj_list.N == 1 then
        StdUi:GlueTop(elem, UI.scrollContent)
      else
        glue_below_with_section_spacing(elem, obj_list[obj_list.N - 2])
      end

      if (char.expanded or query ~= "") and char.items then
        for j = 1, #char.items do
          local item = char.items[j]
          if item.type ~= "section" and (matches(char) or matches(item)) then
            local itemElem = acquire_row(item)
            itemElem.parentSection = char
            itemElem.is_section_item = true
            elem.lastRow = itemElem

            StdUi:GlueLeft(itemElem, UI.scrollContent, 10, 0, 0, 0)
            StdUi:GlueRight(itemElem, UI.scrollContent, -24, 0, 0, 0)

            obj_list[obj_list.N] = itemElem
            obj_list.N = obj_list.N + 1
            glue_below_with_section_spacing(itemElem, obj_list[obj_list.N - 2])
          end
        end
      end
    else
      elem = acquire_row(char)
      StdUi:GlueLeft(elem, UI.scrollContent, 2, 0, 0, 0)
      StdUi:GlueRight(elem, UI.scrollContent, -24, 0, 0, 0)

      obj_list[obj_list.N] = elem
      obj_list.N = obj_list.N + 1

      if obj_list.N == 1 then
        StdUi:GlueTop(elem, UI.scrollContent)
      else
        glue_below_with_section_spacing(elem, obj_list[obj_list.N - 2])
      end
    end
    rootRows[#rootRows + 1] = elem
  end

  local contentHeight = ROOT_DROP_HEIGHT
  for index = 0, obj_list.N - 1 do
    local row, previous = obj_list[index], obj_list[index - 1]
    contentHeight = contentHeight + row:GetHeight()
    if previous and (row.is_section_item or previous.is_section_item) then
      contentHeight = contentHeight - I.UI_LAYOUT.mainScroll.sectionItemGapY
    end
  end
  local empty = obj_list.N == 0 and query ~= ""
  if empty then
    if not UI.scroll.emptyLabel then
      UI.scroll.emptyLabel = UI.Widgets.Label(UI.scrollContent, I.l_get("rands_search_empty"), 11)
      UI.scroll.emptyLabel:SetPoint("TOPLEFT", 12, -16)
    end
    contentHeight = 48
  end
  if UI.scroll.emptyLabel then UI.scroll.emptyLabel:SetShown(empty) end
  UI.scrollContent:SetHeight(contentHeight)

  UI.elem_delete = function(elem)
    if elem.type ~= "section" and elem.infos and elem.infos.is_default then
      I.l_print("rand_delete_default_forbidden")
      return
    end

    if elem.type == "section" and elem.infos and elem.infos.is_fixed then
      I.l_print("section_delete_basic_forbidden")
      return
    end

    if elem.type == "section" then
      I.remove_entry(I.getState().CHARS, elem.infos)
    elseif elem.parentSection then
      I.remove_entry(elem.parentSection.items, elem.infos)
    else
      I.remove_entry(I.getState().CHARS, elem.infos)
    end

    UI.REFRESH()
  end

  local scroll = UI.scroll
  local viewport = scroll.scrollFrame
  local drag

  local dropLine = scroll.dropLine

  local function clear_drop_target()
    if drag.header then drag.header:SetAlpha(1) end
    drag.header, drag.section, drag.target, drag.valid = nil, nil, nil, false
    dropLine:Hide()
  end

  local function cancel_drag()
    if not drag then return end
    clear_drop_target()
    dragPreview:SetScript("OnUpdate", nil)
    dragPreview:Hide()
    drag.row:SetAlpha(1)
    drag = nil
  end
  scroll.cancelRandDrag = cancel_drag

  local function show_drop_line(markerY, top, bottom, section)
    if markerY < bottom - 4 or markerY > top + 4 then return false end
    markerY = math.max(bottom, math.min(top - 3, markerY))
    local inset = section and 12 or 4
    dropLine:ClearAllPoints()
    dropLine:SetPoint("BOTTOMLEFT", viewport, "BOTTOMLEFT", inset, markerY - bottom)
    dropLine:SetWidth(math.max(1, viewport:GetWidth() - inset - 8))
    dropLine:Show()
    return true
  end

  local function same_profile()
    return I.getState() == state and state.profile_index == profileIndex and state.CHARS == chars
  end

  local function update_drag(elapsed)
    if not same_profile() or not drag.row:IsVisible() then
      cancel_drag()
      return
    end

    clear_drop_target()
    local cursorX, cursorY = GetCursorPosition()
    local previewScale = UIParent:GetEffectiveScale()
    dragPreview:ClearAllPoints()
    dragPreview:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cursorX / previewScale + 14, cursorY / previewScale + 14)

    local scale = viewport:GetEffectiveScale()
    local x, y = cursorX / scale, cursorY / scale
    local top, bottom, left, right = viewport:GetTop(), viewport:GetBottom(), viewport:GetLeft(), viewport:GetRight()
    if not top or not bottom or not left or not right or x < left or x > right or y < bottom or y > top then return end

    local direction = y > top - 28 and -1 or y < bottom + 28 and 1 or 0
    if direction ~= 0 and elapsed > 0 then
      local bar = scroll.scrollBar
      local low, high = bar:GetMinMaxValues()
      bar:SetValue(math.max(low, math.min(high, bar:GetValue() + direction * elapsed * 320)))
    end

    local function mark_relative(row, rowTop, rowBottom)
      local after = row.infos.is_fixed or y < (rowTop + rowBottom) / 2
      local markerY = after and rowBottom - 3 or rowTop + 1
      if show_drop_line(markerY, top, bottom, row.parentSection) then
        drag.section, drag.target, drag.after, drag.valid = row.parentSection, row.infos, after, true
      end
    end

    if drag.row.type == "section" then
      for _, row in ipairs(rootRows) do
        local rowTop, rowBottom = row:GetTop(), (row.lastRow or row):GetBottom()
        if rowTop and rowBottom and y <= rowTop and y >= rowBottom then
          -- Le repère encadre le bloc entier, y compris les rands affichés.
          mark_relative(row, rowTop, rowBottom)
          return
        end
      end
    else
      for index = 0, obj_list.N - 1 do
        local row = obj_list[index]
        local rowTop, rowBottom = row:GetTop(), row:GetBottom()
        if rowTop and rowBottom and y <= rowTop and y >= rowBottom then
          if row.type == "section" then
            if can_drop_in(drag.row, row.infos) then
              drag.header, drag.section, drag.valid = row, row.infos, true
              row:SetAlpha(0.75)
            end
          elseif can_drop_in(drag.row, row.parentSection) then
            mark_relative(row, rowTop, rowBottom)
          end
          return
        end
      end

      -- La marge sous la dernière ligne sert à déposer un rand hors catégorie.
      local lastBottom = obj_list[obj_list.N - 1]:GetBottom()
      if can_drop_in(drag.row, nil) and lastBottom and y < lastBottom and y >= lastBottom - ROOT_DROP_HEIGHT then
        drag.valid = show_drop_line(lastBottom - 3, top, bottom)
      end
    end
  end

  UI.stop_rand_list_drag = function(row)
    if not drag or drag.row ~= row then return end
    update_drag(0)
    if not drag then return end
    local valid, section, target, after = drag.valid, drag.section, drag.target, drag.after
    cancel_drag()
    if valid and move_row(chars, row, section, target, after) then
      UI.REFRESH()
    end
  end

  UI.start_rand_list_drag = function(row)
    if UI.isResizing or not row:IsVisible() or not same_profile() then return end
    if row.infos.is_fixed then return end

    cancel_drag()
    drag = { row = row }
    row.wasDragged = true
    row:SetAlpha(0.45)
    if UI.Tooltip then UI.Tooltip:Hide() end

    local preview = get_drag_preview()
    preview.label:SetText(I.escape_chat_message(row.infos.name))
    preview:SetScript("OnUpdate", function(_, elapsed)
      update_drag(elapsed)
      if drag and not IsMouseButtonDown("LeftButton") then UI.stop_rand_list_drag(row) end
    end)
    preview:Show()
    update_drag(0)
  end

  C_Timer.After(0, function()
    if scroll.cancelRandDrag == cancel_drag then
      local offset = math.min(previousOffset, UI.scroll.scrollFrame:GetVerticalScrollRange() or 0)
      UI.scroll.scrollBar:SetValue(offset)
      UI.scroll.scrollFrame:SetVerticalScroll(offset)
    end
  end)
  return UI.BODY
end

function UI.FindDefaultRandByName(name)
  if not I.getState() or not I.getState().CHARS then return nil end
  local rawName = tostring(name or "")
  local lowerName = string.lower(rawName)
  local foldedName = nil
  if Core and Core.Text and Core.Text.normalize_name then
    foldedName = Core.Text.normalize_name(rawName)
  end

  local function name_matches(itemName)
    local itemLower = string.lower(tostring(itemName or ""))
    if itemLower == lowerName then
      return true
    end
    if foldedName and Core and Core.Text and Core.Text.normalize_name then
      if Core.Text.normalize_name(itemName) == foldedName then
        return true
      end
    end
    return false
  end

  for i = 1, #I.getState().CHARS do
    local entry = I.getState().CHARS[i]
    if entry and entry.type == "section" and entry.items then
      for j = 1, #entry.items do
        local item = entry.items[j]
        if item and name_matches(item.name) then
          if Core.has_heavy_armor_penalty(I.getState()) and Core.is_dodge_rand(item.name) then return item, 1, 50 end
          local eMin, eMax = I.parse_command(item.command)
          return item, eMin, eMax
        end
      end
    elseif entry and name_matches(entry.name) then
      if Core.has_heavy_armor_penalty(I.getState()) and Core.is_dodge_rand(entry.name) then return entry, 1, 50 end
      local eMin, eMax = I.parse_command(entry.command)
      return entry, eMin, eMax
    end
  end
  return nil
end
