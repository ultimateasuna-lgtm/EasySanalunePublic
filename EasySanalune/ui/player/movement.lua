local UI = _G.EasySanaluneUI
local I = UI._internals
local Core = _G.EasySanaluneCore

UI.playerMovementStates = UI.playerMovementStates or {}
do
  local MOVEMENT_UPDATE_INTERVAL = 0.1
  local MOVEMENT_BROADCAST_MIN_INTERVAL = 0.35
  local MOVEMENT_BROADCAST_MIN_DELTA = 2

  local movementRuntime = {
    tracking = false,
    budgetPercent = I.DEFAULT_MOVEMENT_SPEED,
    movedYards = 0,
    rolled = false,
    alerted = false,
    accum = 0,
    lastBroadcastPercent = nil,
    lastBroadcastRolled = nil,
    lastBroadcastAt = 0,
  }
  UI.movementState = movementRuntime

  local movementTrackerFrame = nil
  local movementIndicatorFrame = nil

  local function get_local_movement_budget()
    local combat = UI.GetCombatState()
    local status = Core.Statuses and Core.Statuses.movement(Core.Spells.get_list(I.getState()), combat) or 1
    local proactivity = UI.ProactivityMovementMultiplier and UI.ProactivityMovementMultiplier(combat) or 1
    return Core.Spells.movement_speed(I.getState()) * status * proactivity, proactivity == 0
  end

  local function compute_movement(ignoreSpellCost)
    local blocked, reason
    if UI.ActorMovementBlocked then blocked, reason = UI.ActorMovementBlocked(Core.Spells.get_list(I.getState())) end
    local budget, proactivityBlocks = get_local_movement_budget()
    movementRuntime.budgetPercent = blocked and 0 or budget
    local yards = UI.GetCombatMovementYards()
    local cap = (blocked or proactivityBlocks) and 0 or movementRuntime.markerLimit and movementRuntime.markerLimit.capYards
    if movementRuntime.attackCost and not ignoreSpellCost then
      cap = (cap or Core.Movement.allowed_yards(movementRuntime.budgetPercent, yards)) * 0.5
    end
    local result = Core.Movement.compute(movementRuntime.budgetPercent, movementRuntime.movedYards,
      movementRuntime.rolled, yards, cap)
    result.condition = blocked and reason or movementRuntime.statusMoveViolation
    if movementRuntime.statusMoveViolation then result.exceeded = true end
    return result
  end

  function UI.GetLocalMaximumMovement()
    return compute_movement(true).allowedYards
  end

  local function movement_color_for_percent(percent, exceeded)
    if exceeded then
      return "MOVEMENT_DANGER"
    end
    local p = tonumber(percent) or 0
    if p <= 0 then
      return "MOVEMENT_DANGER"
    elseif p <= 50 then
      return "MOVEMENT_WARN"
    end
    return "MOVEMENT_OK"
  end

  local function ensure_movement_indicator()
    if movementIndicatorFrame then
      return movementIndicatorFrame
    end
    local frame = CreateFrame("Frame", "EasySanaluneMovementIndicator", UIParent, "BackdropTemplate")
    frame:SetSize(200, 34)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    if I.getStdUi() and I.getStdUi().ApplyBackdrop then
      I.getStdUi():ApplyBackdrop(frame, 'panel')
    end
    if I.apply_panel_theme then
      I.apply_panel_theme(frame, false, true)
    end

    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.text:SetPoint("CENTER", frame, "CENTER", 0, 0)
    frame.text:SetText("")
    UI.Widgets.Font(frame.text)

    if I.make_modal_draggable then
      I.make_modal_draggable(frame, "movement_indicator")
    end
    local savedPos = I.getState() and I.getState().modal_positions and I.getState().modal_positions["movement_indicator"]
    if savedPos and I.apply_modal_position then
      I.apply_modal_position(frame, "movement_indicator")
    else
      frame:ClearAllPoints()
      frame:SetPoint("TOP", UIParent, "TOP", 0, -210)
    end

    frame:Hide()
    movementIndicatorFrame = frame
    return frame
  end

  local function update_movement_indicator(remainingPercent, rolled, exceeded)
    local frame = ensure_movement_indicator()
    local text
    local condition = compute_movement().condition
    if condition then
      text = I.l_get(condition)
    elseif exceeded then
      text = I.l_get("movement_indicator_exceeded")
    elseif rolled then
      text = I.l_get("movement_indicator_rolled")
    elseif movementRuntime.markerLimit then
      text = string.format(I.l_get("marker_indicator"), compute_movement().remainingYards)
    else
      text = string.format(I.l_get("movement_indicator_text"), tonumber(remainingPercent) or 0)
    end
    frame.text:SetText(text)
    frame:SetWidth(math.max(200, frame.text:GetStringWidth() + 24))
    UI.Theme:Color(frame.text, "SetTextColor", movement_color_for_percent(remainingPercent, exceeded))
  end

  local function broadcast_movement(force)
    if not movementRuntime.tracking then
      return
    end
    local state = I.ensure_combat_state()
    local result = compute_movement()
    local now = GetTime()

    local changed = force
      or movementRuntime.lastBroadcastPercent == nil
      or math.abs((movementRuntime.lastBroadcastPercent or 0) - result.remainingPercent) >= MOVEMENT_BROADCAST_MIN_DELTA
      or movementRuntime.lastBroadcastRolled ~= movementRuntime.rolled
      or movementRuntime.lastBroadcastBudget ~= movementRuntime.budgetPercent
    if not changed then
      return
    end
    if not force and (now - (movementRuntime.lastBroadcastAt or 0)) < MOVEMENT_BROADCAST_MIN_INTERVAL then
      return
    end

    movementRuntime.lastBroadcastPercent = result.remainingPercent
    movementRuntime.lastBroadcastRolled = movementRuntime.rolled
    movementRuntime.lastBroadcastBudget = movementRuntime.budgetPercent
    movementRuntime.lastBroadcastAt = now

    local channel = I.get_addon_send_channel()
    if not channel or not C_ChatInfo or not C_ChatInfo.SendAddonMessage then
      return
    end
    local playerName = UnitName("player") or "Player"
    if Core.Protocol and Core.Protocol.build_mj_player_movement then
      local msg = Core.Protocol.build_mj_player_movement(
        playerName,
        state.round,
        state.side,
        result.remainingPercent,
        movementRuntime.budgetPercent,
        movementRuntime.rolled,
        result.exceeded,
        now
      )
      C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, channel)
    end
  end

  local function send_movement_alert(result)
    local state = I.ensure_combat_state()
    local channel = I.get_addon_send_channel()
    if not channel or not C_ChatInfo or not C_ChatInfo.SendAddonMessage then
      return
    end
    local playerName = UnitName("player") or "Player"
    if Core.Protocol and Core.Protocol.build_mj_player_movement_alert then
      local msg = Core.Protocol.build_mj_player_movement_alert(
        playerName,
        state.round,
        state.side,
        result.usedPercent,
        Core.Movement.yards_to_percent(result.allowedYards, UI.GetCombatMovementYards()),
        GetTime(), movementRuntime.movedYards, result.allowedYards
      )
      C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, channel)
    end
  end

  local function movement_on_update(_, elapsed)
    if not movementRuntime.tracking then
      return
    end
    -- Couper le suivi et l’indicateur si le joueur devient MJ en cours de combat.
    if I.getState() and I.getState().mj_enabled then
      movementRuntime.tracking = false
      if movementIndicatorFrame then movementIndicatorFrame:Hide() end
      if movementTrackerFrame then movementTrackerFrame:Hide() end
      return
    end
    local state = UI.combatState
    if not (state and state.active) then
      return
    end

    local speed = 0
    if type(GetUnitSpeed) == "function" then
      speed = tonumber((GetUnitSpeed("player"))) or 0
    end
    if type(UnitPosition) == "function" and UI.StatusMovementViolation then
      local x, y, _, map = UnitPosition("player")
      if x then
        local current = { x = x, y = y, map = map }
        local violation, reason = UI.StatusMovementViolation(Core.Spells.get_list(I.getState()), movementRuntime.lastStatusPosition, current)
        if violation then movementRuntime.statusMoveViolation = reason end
        movementRuntime.lastStatusPosition = current
      end
    end
    if speed > 0 then
      movementRuntime.movedYards = movementRuntime.movedYards + speed * (tonumber(elapsed) or 0)
    end

    movementRuntime.accum = (movementRuntime.accum or 0) + (tonumber(elapsed) or 0)
    if movementRuntime.accum < MOVEMENT_UPDATE_INTERVAL then
      return
    end
    movementRuntime.accum = 0

    local result = compute_movement()
    update_movement_indicator(result.remainingPercent, movementRuntime.rolled, result.exceeded)

    if result.exceeded and not movementRuntime.alerted then
      movementRuntime.alerted = true
      send_movement_alert(result)
      broadcast_movement(true)
    else
      broadcast_movement(false)
    end
  end

  local function ensure_movement_tracker()
    if movementTrackerFrame then
      return movementTrackerFrame
    end
    local f = CreateFrame("Frame", "EasySanaluneMovementTracker", UIParent)
    f:Hide()
    f:SetScript("OnUpdate", movement_on_update)
    movementTrackerFrame = f
    return f
  end

  local function reset_movement_counters()
    movementRuntime.budgetPercent = get_local_movement_budget()
    movementRuntime.movedYards = 0
    movementRuntime.statusMoveViolation, movementRuntime.lastStatusPosition = nil, nil
    movementRuntime.markerLimit = nil
    movementRuntime.rolled = false
    movementRuntime.firstAttack, movementRuntime.attackCost, movementRuntime.spellRoll = nil, nil, nil
    movementRuntime.alerted = false
    movementRuntime.accum = 0
    movementRuntime.lastBroadcastPercent = nil
    movementRuntime.lastBroadcastRolled = nil
    movementRuntime.lastBroadcastAt = 0
  end

  local function start_movement_tracking()
    movementRuntime.tracking = true
    reset_movement_counters()
    local frame = ensure_movement_indicator()
    update_movement_indicator(movementRuntime.budgetPercent, false, false)
    frame:Show()
    ensure_movement_tracker():Show()
    broadcast_movement(true)
  end

  local function reset_movement_for_new_turn()
    reset_movement_counters()
    if movementRuntime.tracking then
      update_movement_indicator(movementRuntime.budgetPercent, false, false)
      broadcast_movement(true)
    end
  end

  local function stop_movement_tracking()
    movementRuntime.tracking = false
    if movementTrackerFrame then
      movementTrackerFrame:Hide()
    end
    if movementIndicatorFrame then
      movementIndicatorFrame:Hide()
    end
  end

  -- Un rand lancé en combat termine le déplacement du tour.
  local function mark_movement_rolled(low, high)
    if not movementRuntime.tracking or movementRuntime.rolled then
      return
    end
    local spellRoll = movementRuntime.spellRoll
    if spellRoll and spellRoll.low == low and spellRoll.high == high and GetTime() - spellRoll.at <= 12 then
      movementRuntime.spellRoll = nil
      return
    end
    local follow = UI.pendingRand
    if follow and follow.chainDepth and follow.min == low and follow.max == high
        and GetTime() - follow.time <= 8 then return end
    movementRuntime.rolled = true
    local result = compute_movement()
    update_movement_indicator(0, true, result.exceeded)
    broadcast_movement(true)
  end

  function UI.RollPlayerAction(low, high, context, spendsAction, targets)
    local combat = UI.GetCombatState()
    local active = combat.active
    local phase = { combatId = tostring(combat.combatId or ""), round = combat.round, side = combat.side }
    local canRoll = context.canRoll
    context.canRoll = function()
      return (not active or UI.SpellPhaseMatches(phase)) and (not canRoll or canRoll())
    end
    local function roll(close)
      if not context.canRoll() then return end
      context.onLaunch = function()
        if not movementRuntime.tracking then return end
        if not context.noRoll then movementRuntime.spellRoll = { low = low, high = high, at = GetTime() } end
        if spendsAction and not movementRuntime.firstAttack then
          movementRuntime.firstAttack, movementRuntime.attackCost = true, not close
          UI.RefreshMovementBudget()
        end
      end
      if context.noRoll then context.onLaunch()
      elseif UI.RollWithStatuses then UI.RollWithStatuses(low, high, context)
      else context.onLaunch(); RandomRoll(low, high) end
    end
    if movementRuntime.tracking and spendsAction and not movementRuntime.firstAttack and targets then
      if targets.kind then targets = { targets } end
      local close = UI.CheckSpellRanges({ range = "close" }, targets, nil, roll, true)
      if close == nil then return end
      roll(close)
    else
      roll(false)
    end
  end

  -- Aligner le suivi local sur les phases de la bannière de combat.
  local function handle_movement_combat_banner(action)
    local normalized = tostring(action or "next")
    -- Le MJ n’a pas de budget de déplacement.
    if I.getState() and I.getState().mj_enabled then
      stop_movement_tracking()
      return
    end
    if normalized == "stop" then
      stop_movement_tracking()
    elseif normalized == "start" then
      start_movement_tracking()
    elseif movementRuntime.tracking then
      reset_movement_for_new_turn()
    else
      start_movement_tracking()
    end
  end

  function UI.SetPersonalMovementLimit(yards, marker)
    if not movementRuntime.tracking then return false end
    if yards == nil then
      movementRuntime.markerLimit = nil
    else
      movementRuntime.markerLimit = {
        capYards = movementRuntime.movedYards + yards,
        distance = yards, marker = marker,
      }
    end
    movementRuntime.alerted = false
    UI.RefreshMovementBudget()
    return true
  end

  UI.MarkMovementRolled = mark_movement_rolled
  UI.HandleMovementCombatBanner = handle_movement_combat_banner
  -- Un changement de réglage conserve le trajet déjà parcouru et le jet du tour.
  function UI.RefreshMovementBudget()
    if not movementRuntime.tracking then return end
    movementRuntime.budgetPercent = get_local_movement_budget()
    local result = compute_movement()
    update_movement_indicator(result.remainingPercent, movementRuntime.rolled, result.exceeded)
    if result.exceeded and not movementRuntime.alerted then
      movementRuntime.alerted = true
      send_movement_alert(result)
    end
    broadcast_movement(true)
  end

  -- Pour le MJ, lire le suivi local ou la dernière valeur reçue du joueur distant.
  function UI.GetPlayerMovementDisplay(playerName)
    local myRaw = UnitName("player") or ""
    local myShort = (type(Ambiguate) == "function") and Ambiguate(myRaw, "short") or myRaw
    local targetShort = (type(Ambiguate) == "function") and Ambiguate(tostring(playerName or ""), "short") or tostring(playerName or "")
    if myShort ~= "" and targetShort == myShort then
      if movementRuntime.tracking then
        local result = compute_movement()
        return result.remainingPercent, movementRuntime.rolled, result.exceeded, true
      end
      return nil, false, false, false
    end
    -- Ignorer toute ancienne mesure pour un joueur devenu MJ.
    if type(UI.knownMJs) == "table" and type(Ambiguate) == "function" then
      if targetShort ~= "" then
        for mjName in pairs(UI.knownMJs) do
          if Ambiguate(tostring(mjName or ""), "short") == targetShort then
            return nil, false, false, false
          end
        end
      end
    end
    local key = I.normalize_player_name_key(playerName)
    local cached = key and UI.playerMovementStates and UI.playerMovementStates[key]
    if not cached then
      return nil, false, false, false
    end
    return tonumber(cached.remainingPercent) or 0, cached.rolled and true or false, cached.exceeded and true or false, true
  end
end
