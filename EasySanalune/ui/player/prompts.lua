local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I = UI._internals

local defenseModals = {}
UI.playerDefenseModals = defenseModals

function UI.RefreshPlayerDefenseQueue()
  if UI.RefreshVigilanceDesignation then UI.RefreshVigilanceDesignation() end
  local combat, count = UI.GetCombatState(), 0
  combat.pendingDefenses = UI.pendingPlayerDefenseRequests
  local context = combat.active and tostring(combat.combatId or "") or false
  for id, saved in pairs(UI.completedPlayerDefenses) do if saved ~= context then UI.completedPlayerDefenses[id] = nil end end
  for id, request in pairs(UI.pendingPlayerDefenseRequests) do
    if request.defenseCombatId and (not combat.active or tostring(combat.combatId or "") ~= request.defenseCombatId) then
      UI.pendingPlayerDefenseRequests[id], UI.pendingPlayerResolutions[id] = nil, nil
    elseif not UI.pendingPlayerDefenseRequests[request.vigilanceCoveredBy] then count = count + 1 end
  end
  for _, modal in ipairs(defenseModals) do
    if not UI.pendingPlayerDefenseRequests[modal.currentRequestId] then modal.currentRequestId = nil; modal:Hide() end
    if modal.RefreshAvailability then modal:RefreshAvailability() end
  end
  if UI.PlayerDefenseQueueButton then UI.PlayerDefenseQueueButton:SetText(I.l_get("player_defenses_button", count)) end
  return count
end

function UI.ShowPlayerDefenseQueue()
  UI.RefreshPlayerDefenseQueue()
  local requests = {}
  for id, request in pairs(UI.pendingPlayerDefenseRequests) do
    requests[#requests + 1] = { id = id, time = request.time, sequence = request.sequence or 0 }
  end
  table.sort(requests, function(a, b)
    if a.time ~= b.time then return a.time < b.time end
    return a.sequence < b.sequence
  end)
  if #requests == 0 then I.l_print("player_defense_no_pending") end
  for _, request in ipairs(requests) do UI.ShowPlayerDefensePrompt(request.id) end
end


function UI.ShowPlayerDefensePrompt(requestId)
  local req = UI.pendingPlayerDefenseRequests[requestId]
  if not req or req.defenseRolling or UI.pendingPlayerDefenseRequests[req.vigilanceCoveredBy] then return end
  if UI.AutoZeroPlayerDefense and UI.AutoZeroPlayerDefense(requestId) then return end
  local resolution = UI.pendingPlayerResolutions[requestId]
  if resolution and resolution.defenderRoll then return end
  UI.RefreshPlayerDefenseQueue()
  if not UI.pendingPlayerDefenseRequests[requestId] then return end
  local modal
  for _, frame in ipairs(defenseModals) do if frame.currentRequestId == requestId then modal = frame; break end end
  if not modal then
    for _, frame in ipairs(defenseModals) do if not frame.currentRequestId then modal = frame; break end end
  end
  local StdUi = I.get_std_ui and I.get_std_ui() or nil
  if not StdUi then return end

  local function set_defense_button_enabled_visual(button, enabled)
    if not button then
      return
    end

    if enabled then
      button:EnableMouse(true)
      if button.SetAlpha then
        button:SetAlpha(1)
      end
      if button.SetButtonState then
        button:SetButtonState("NORMAL", false)
      end
      if button.SetBackdropColor then
        UI.Theme:Color(button, "SetBackdropColor", "BG_BTN")
      end
      if button.SetBackdropBorderColor then
        UI.Theme:Color(button, "SetBackdropBorderColor", "BORDER_FOCUS")
      end
      local fs = button.text or button.label or button:GetFontString()
      if fs and fs.SetTextColor then
        UI.Theme:Color(fs, "SetTextColor", "BUTTON_TEXT")
      end
      return
    end

    -- Conserver l’apparence du bouton et désactiver son clic.
    button:EnableMouse(false)
    if button.SetAlpha then
      button:SetAlpha(1)
    end
    if button.SetButtonState then
      button:SetButtonState("NORMAL", false)
    end
    if button.SetBackdropColor then
      UI.Theme:Color(button, "SetBackdropColor", "BG_DISABLED")
    end
    if button.SetBackdropBorderColor then
      UI.Theme:Color(button, "SetBackdropBorderColor", "BORDER_FOCUS")
    end
    local fs = button.text or button.label or button:GetFontString()
    if fs and fs.SetTextColor then
      UI.Theme:Color(fs, "SetTextColor", "TEXT_DISABLED")
    end
  end

  if not modal then
    -- Choix de la défense du joueur après une attaque du MJ.
    local slot = #defenseModals + 1
    local name = slot == 1 and "EasySanalunePlayerDefenseModal" or "EasySanalunePlayerDefenseModal" .. slot
    local key = slot == 1 and "player_defense_modal" or "player_defense_modal_" .. slot
    modal = I.create_themed_draggable_modal(
      name,
      390,
      180,
      220,
      key,
      true
    )
    modal.slot, modal.positionKey = slot, key
    UI.Widgets.CloseButton(modal)


    local title = modal:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", modal, "TOP", 0, -12)
    title:SetText(I.l_get("ui_player_defense_modal_title"))
    I.style_font_string(title, true)
    modal.title = title

    local info = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    info:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -40)
    info:SetWidth(360)
    info:SetJustifyH("LEFT")
    info:SetJustifyV("TOP")
    info:SetText("")
    I.style_font_string(info)
    modal.info = info

    local attackTypeText = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    attackTypeText:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 0, -4)
    attackTypeText:SetWidth(360)
    attackTypeText:SetJustifyH("LEFT")
    attackTypeText:SetText("")
    I.style_font_string(attackTypeText)
    modal.attackTypeText = attackTypeText

    local btnDefPhys = StdUi:Button(modal, 112, 22, I.l_get("ui_player_defense_btn_def_phy"))
    btnDefPhys:SetPoint("BOTTOMLEFT", modal, "BOTTOMLEFT", 14, 16)
    I.apply_button_theme(btnDefPhys, true)
    modal.btnDefPhys = btnDefPhys

    local btnDefMag = StdUi:Button(modal, 112, 22, I.l_get("ui_player_defense_btn_def_mag"))
    btnDefMag:SetPoint("LEFT", btnDefPhys, "RIGHT", 6, 0)
    I.apply_button_theme(btnDefMag)
    modal.btnDefMag = btnDefMag

    local btnDodge = StdUi:Button(modal, 112, 22, I.l_get("ui_player_defense_btn_dodge"))
    btnDodge:SetPoint("LEFT", btnDefMag, "RIGHT", 6, 0)
    I.apply_button_theme(btnDodge)
    modal.btnDodge = btnDodge

    local function answer(defType)
      local reqId = modal.currentRequestId
      if not reqId then return end
      local request = UI.pendingPlayerDefenseRequests and UI.pendingPlayerDefenseRequests[reqId]
      local current = UI.pendingPlayerResolutions[reqId]
      if not request or request.defenseRolling or current and current.defenderRoll
          or UI.pendingPlayerDefenseRequests[request.vigilanceCoveredBy] then return end
      local vigilance = request.vigilance
      if vigilance and (vigilance.waiting or vigilance.total and (vigilance.kind == "semi"
          or vigilance.kind == "standard" and defType == "DODGE")) then return end
      if defType == "DODGE" and (request.noDodgeAttack or not UI.CanActorDodge(Core.Spells.get_list(I.getState()))) then
        return
      end
      if (defType == "PHY_DEF" or defType == "MAG_DEF") and request.noDefenseAttack then
        return
      end
      if UI.CanActorDefend and not UI.CanActorDefend(Core.Spells.get_list(I.getState()), defType) then return end
      local minV, maxV = UI.GetPlayerDefenseRange(defType)
      UI.StartPlayerDefenseResolution(reqId, defType, minV, maxV)
      local started = UI.pendingPlayerResolutions[reqId]
      if not started then return end
      UI.playerDefenseRollSequence = (UI.playerDefenseRollSequence or 0) + 1
      started.rollSequence = UI.playerDefenseRollSequence
      request.defenseRolling = true
      UI.MarkCurrentPlayerTurnPlayed()
      if UI.RollWithStatuses then UI.RollWithStatuses(minV, maxV, { name = defType, kind = defType, targetKey = UI.StatusRequestActor(request, true), requestId = reqId }) else RandomRoll(minV, maxV) end
      modal:Hide()
    end

    btnDefPhys:SetScript("OnClick", function() answer("PHY_DEF") end)
    btnDefMag:SetScript("OnClick", function() answer("MAG_DEF") end)
    btnDodge:SetScript("OnClick", function() answer("DODGE") end)

    defenseModals[#defenseModals + 1] = modal
  end
  UI.PLAYER_DEFENSE_MODAL = modal

  local attackerName = (req.mobName and req.mobName ~= "") and req.mobName or (req.attacker or "Mob")
  UI.PLAYER_DEFENSE_MODAL.currentRequestId = requestId
  UI.PLAYER_DEFENSE_MODAL.info:SetText(I.l_get(
    "ui_player_defense_modal_info",
    attackerName,
    req.min or 1,
    req.max or 100,
    req.isBehindAttack and (" - " .. I.l_get("mj_attack_back")) or ""
  ))

  local attackTypeLabel = ""
  if req.attackType == "ATK_PHY" then
    attackTypeLabel = I.l_get("ui_player_defense_attack_type_phy")
  elseif req.attackType == "ATK_MAG" then
    attackTypeLabel = I.l_get("ui_player_defense_attack_type_mag")
  end
  if req.managedMobAttack then attackTypeLabel = attackTypeLabel .. " · " .. I.escape_chat_message(req.managedMobAttack) end
  if UI.PLAYER_DEFENSE_MODAL.attackTypeText then
    modal.attackTypeBase = attackTypeLabel
  end

  function modal:RefreshAvailability()
    local request = UI.pendingPlayerDefenseRequests[self.currentRequestId]
    if not request then return end
    local vigilance = request.vigilance
    if UI.pendingPlayerDefenseRequests[request.vigilanceCoveredBy]
        or vigilance and vigilance.total and vigilance.kind == "semi" then self:Hide(); return end
    local waiting = vigilance and vigilance.waiting
    local protection = vigilance and (waiting or vigilance.total)
      and I.l_get(waiting and "vigilance_waiting" or "vigilance_ready", I.escape_chat_message(I.local_display_name(vigilance.name))) or nil
    self.attackTypeText:SetText((self.attackTypeBase or "") .. (protection and "\n" .. protection or ""))
    local noDodge = request.noDodgeAttack or not UI.CanActorDodge(Core.Spells.get_list(I.getState()))
    local noDefense = request.noDefenseAttack and true or false
    local dodgeBlocked = vigilance and vigilance.total and vigilance.kind == "standard"
    set_defense_button_enabled_visual(self.btnDodge, not waiting and not dodgeBlocked and not noDodge)
    set_defense_button_enabled_visual(self.btnDefPhys, not waiting and not noDefense and (not UI.CanActorDefend or UI.CanActorDefend(Core.Spells.get_list(I.getState()), "PHY_DEF")))
    set_defense_button_enabled_visual(self.btnDefMag, not waiting and not noDefense and (not UI.CanActorDefend or UI.CanActorDefend(Core.Spells.get_list(I.getState()), "MAG_DEF")))
    if UI.AutoZeroPlayerDefense then UI.AutoZeroPlayerDefense(self.currentRequestId) end
  end
  modal:RefreshAvailability()

  I.apply_modal_position(modal, modal.positionKey)
  local positions = I.getState().modal_positions or {}
  if modal.slot > 1 and not positions[modal.positionKey] then
    local offset = ((modal.slot - 1) % 8) * 28
    modal:ClearAllPoints()
    modal:SetPoint("CENTER", UIParent, "CENTER", offset, -offset)
  end
  modal:Show()
  UI.RefreshPlayerDefenseQueue()
end

-- Choix du mob visé par une attaque du joueur
function UI.ShowOffensiveMobPrompt(payload)
  local StdUi = I.get_std_ui and I.get_std_ui() or nil
  if not StdUi or type(payload) ~= "table" then return end

  if not I.is_synced_mob_list_ready() then
    I.l_print("mj_sync_missing")
  end

  if not UI.OFFENSIVE_MOB_MODAL then
    local modal = I.create_themed_draggable_modal(
      "EasySanaluneOffensiveMobModal",
      390,
      350,
      220,
      "offensive_mob_modal",
      true
    )

    local title = modal:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", modal, "TOP", 0, -12)
    title:SetText(I.l_get("mj_player_prompt_title"))
    I.style_font_string(title, true)

    local sourceText = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sourceText:SetPoint("TOPLEFT", modal, "TOPLEFT", 14, -38)
    sourceText:SetWidth(360)
    sourceText:SetJustifyH("LEFT")
    I.style_font_string(sourceText)
    modal.sourceText = sourceText

    local mobLabel = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mobLabel:SetPoint("TOPLEFT", sourceText, "BOTTOMLEFT", 0, -8)
    mobLabel:SetText(I.l_get("mj_player_prompt_mob"))
    I.style_font_string(mobLabel, true)

    local scroll = StdUi:ScrollFrame(modal, 360, 160)
    scroll:SetPoint("TOPLEFT", mobLabel, "BOTTOMLEFT", 0, -4)
    I.apply_scrollbar_theme(scroll)
    modal.mobScroll = scroll
    modal.mobRows = {}

    local backCheck = StdUi:Checkbox(modal, I.l_get("mj_attack_back"))
    backCheck:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 0, -10)
    if I.apply_checkbox_theme then
      I.apply_checkbox_theme(backCheck)
    end
    modal.backCheck = backCheck

    local comboCheck = StdUi:Checkbox(modal, "")
    comboCheck:SetPoint("LEFT", backCheck, "RIGHT", 24, 0)
    if I.apply_checkbox_theme then
      I.apply_checkbox_theme(comboCheck)
    end
    comboCheck:SetChecked(false)
    comboCheck:Hide()
    modal.comboCheck = comboCheck

    local comboLabel = modal:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    comboLabel:SetPoint("LEFT", comboCheck, "RIGHT", -2, 1)
    comboLabel:SetWidth(220)
    comboLabel:SetJustifyH("LEFT")
    comboLabel:SetText("")
    I.style_font_string(comboLabel)
    comboLabel:Hide()
    modal.comboLabel = comboLabel

    local noDodgeCheck = StdUi:Checkbox(modal, I.l_get("mj_attack_no_dodge"))
    noDodgeCheck:SetPoint("TOPLEFT", backCheck, "BOTTOMLEFT", 0, -4)
    if I.apply_checkbox_theme then
      I.apply_checkbox_theme(noDodgeCheck)
    end
    modal.noDodgeCheck = noDodgeCheck

    local noDefenseCheck = StdUi:Checkbox(modal, I.l_get("mj_attack_no_defense"))
    noDefenseCheck:SetPoint("LEFT", noDodgeCheck, "RIGHT", 22, 0)
    if I.apply_checkbox_theme then
      I.apply_checkbox_theme(noDefenseCheck)
    end
    modal.noDefenseCheck = noDefenseCheck

    noDodgeCheck:HookScript("OnClick", function(self)
      if self:GetChecked() then
        noDefenseCheck:SetChecked(false)
        if noDefenseCheck.esCheckTex then noDefenseCheck.esCheckTex:SetShown(false) end
      end
    end)
    noDefenseCheck:HookScript("OnClick", function(self)
      if self:GetChecked() then
        noDodgeCheck:SetChecked(false)
        if noDodgeCheck.esCheckTex then noDodgeCheck.esCheckTex:SetShown(false) end
      end
    end)

    local btnCancel = StdUi:Button(modal, 110, 22, I.l_get("common_cancel"))
    btnCancel:SetPoint("BOTTOMRIGHT", modal, "BOTTOMRIGHT", -14, 14)
    I.apply_button_theme(btnCancel)
    btnCancel:SetScript("OnClick", function()
      modal:Hide()
    end)

    local btnConfirm = StdUi:Button(modal, 110, 22, I.l_get("mj_player_prompt_confirm"))
    btnConfirm:SetPoint("RIGHT", btnCancel, "LEFT", -8, 0)
    I.apply_button_theme(btnConfirm, true)
    btnConfirm:SetScript("OnClick", function()
      modal:Hide()
      local selectedMob = modal.selectedMobData
      local currentPayload = modal.payload
      local syncedState = UI.GetSyncedMobState and UI.GetSyncedMobState() or UI.syncedMobState
      if not currentPayload or not selectedMob then
        I.l_print("mj_player_prompt_no_mobs")
        return
      end
      local targetedMob = currentPayload.targetedMob
      if targetedMob then
        local current = UI.GetTargetedSpellMob()
        if not current or current.id ~= targetedMob.id or current.npcUnitGuid ~= targetedMob.npcUnitGuid then
          I.l_print("spell_target_changed"); return
        end
      end

      local comboWithRequestId = nil
      local comboWithSender = nil
      if modal.comboCheck and modal.comboCheck:IsShown() and modal.comboCheck:GetChecked() and type(modal.comboCandidate) == "table" then
        comboWithRequestId = tostring(modal.comboCandidate.requestId or "")
        if comboWithRequestId == "" then
          comboWithRequestId = nil
        end
        comboWithSender = tostring(modal.comboCandidate.sender or "")
        if comboWithSender == "" then
          comboWithSender = nil
        end
      end

      local requestId = UI.SendRandRequest(
        currentPayload.min,
        currentPayload.max,
        currentPayload.randName,
        currentPayload.randInfo,
        currentPayload.randRole,
        selectedMob.name,
        selectedMob.id,
        targetedMob and targetedMob.mobSyncId or syncedState and syncedState.syncId or "",
        modal.backCheck and modal.backCheck:GetChecked() and true or false,
        true,
        nil,
        comboWithRequestId,
        comboWithSender,
        (currentPayload.spell or currentPayload.randDamage) and currentPayload.requestId or nil,
        modal.noDodgeCheck and modal.noDodgeCheck:GetChecked() and true or false,
        modal.noDefenseCheck and modal.noDefenseCheck:GetChecked() and true or false,
        currentPayload.spell,
        currentPayload.randDamage
      )
      if requestId then
        UI.MarkCurrentPlayerTurnPlayed()
        I.announce_local_rand_roll(currentPayload.randName)
        local context = { name = currentPayload.randName, offensive = true, targetKey = selectedMob.id and "mob:" .. selectedMob.id }
        if UI.RollPlayerAction then
          UI.RollPlayerAction(currentPayload.min, currentPayload.max, context, true,
            { kind = "mob", id = tostring(selectedMob.id), name = selectedMob.name, npcUnitGuid = selectedMob.npcUnitGuid })
        elseif UI.RollWithStatuses then UI.RollWithStatuses(currentPayload.min, currentPayload.max, context)
        else RandomRoll(currentPayload.min, currentPayload.max) end
      end
    end)

    modal.confirmButton = btnConfirm
    UI.OFFENSIVE_MOB_MODAL = modal
  end

  local modal = UI.OFFENSIVE_MOB_MODAL
  modal.payload = payload
  modal.selectedMobData = nil
  modal.comboCandidate = nil
  if modal.comboCheck then
    modal.comboCheck:SetChecked(false)
    modal.comboCheck:Hide()
  end
  if modal.comboLabel then
    modal.comboLabel:SetText("")
    modal.comboLabel:Hide()
  end
  if modal.noDodgeCheck then
    modal.noDodgeCheck:SetChecked(false)
    if modal.noDodgeCheck.esCheckTex then modal.noDodgeCheck.esCheckTex:SetShown(false) end
  end
  if modal.noDefenseCheck then
    modal.noDefenseCheck:SetChecked(false)
    if modal.noDefenseCheck.esCheckTex then modal.noDefenseCheck.esCheckTex:SetShown(false) end
  end

  local syncedState = UI.GetSyncedMobState and UI.GetSyncedMobState() or UI.syncedMobState
  if modal.sourceText then
    local senderName = syncedState and tostring(syncedState.sender or "") or ""
    if senderName ~= "" then
      modal.sourceText:SetText(I.l_get("mj_player_prompt_source", senderName))
    else
      modal.sourceText:SetText("")
    end
  end

  local entries = payload.targetedMob and { payload.targetedMob } or UI.GetSyncedMobEntries and UI.GetSyncedMobEntries() or {}
  local content = modal.mobScroll and modal.mobScroll.scrollChild
  if not content then return end

  local children = { content:GetChildren() }
  for i = 1, #children do
    children[i]:Hide()
    children[i]:SetParent(nil)
  end
  modal.mobRows = {}

  local yOffset = 0
  local firstSelectableMob = nil

  local function refresh_combo_offer_for_selected_mob()
    if not modal.comboCheck or not modal.comboLabel then
      return
    end

    modal.comboCandidate = nil
    modal.comboCheck:SetChecked(false)
    modal.comboCheck:Hide()
    modal.comboLabel:SetText("")
    modal.comboLabel:Hide()

    if modal.payload and modal.payload.spell then return end
    local selected = modal.selectedMobData
    if not selected or not selected.name then
      return
    end

    local candidate = UI.FindComboCandidateForMob and UI.FindComboCandidateForMob(selected.name, UnitName("player") or "") or nil
    if not candidate then
      return
    end

    modal.comboCandidate = candidate
    modal.comboCheck:Show()
    modal.comboLabel:SetText(string.format(I.l_get("combat_combo_target"), tostring(candidate.sender or "allie")))
    modal.comboLabel:Show()
  end
  modal.RefreshComboOffer = refresh_combo_offer_for_selected_mob

  for i = 1, #entries do
    local mob = entries[i]
    local row = CreateFrame("Button", nil, content, "BackdropTemplate")
    row:SetSize(340, 26)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, yOffset)
    row:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 1,
      insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    UI.Theme:Color(row, "SetBackdropColor", "BG_BTN")
    UI.Theme:Color(row, "SetBackdropBorderColor", "BORDER_FOCUS")

    local nameFs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameFs:SetPoint("LEFT", row, "LEFT", 8, 0)
    nameFs:SetText(tostring(mob and mob.name or "Mob"))
    UI.Theme:Color(nameFs, "SetTextColor", "TEXT")

    row:SetScript("OnClick", function(self)
      modal.selectedMobData = mob
      for j = 1, #modal.mobRows do
        local other = modal.mobRows[j]
        UI.Theme:Color(other, "SetBackdropColor", "BG_BTN")
      end
      UI.Theme:Color(self, "SetBackdropColor", "TAB_ACTIVE")
      refresh_combo_offer_for_selected_mob()
    end)

    modal.mobRows[#modal.mobRows + 1] = row
    if not firstSelectableMob then
      firstSelectableMob = mob
    end
    yOffset = yOffset - 28
  end

  if not modal.selectedMobData and firstSelectableMob and modal.mobRows[1] then
    modal.selectedMobData = firstSelectableMob
    UI.Theme:Color(modal.mobRows[1], "SetBackdropColor", "TAB_ACTIVE")
  end

  refresh_combo_offer_for_selected_mob()

  if #entries == 0 then
    local emptyFs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyFs:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -8)
    emptyFs:SetText(I.l_get("mj_player_prompt_no_mobs"))
    I.style_font_string(emptyFs)
    yOffset = -28
  end

  content:SetHeight(math.max(40, -yOffset + 8))
  if modal.backCheck then
    modal.backCheck:SetChecked(false)
  end
  I.apply_modal_position(modal, "offensive_mob_modal")
  modal:Show()
end
