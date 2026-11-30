local UI = _G.EasySanaluneUI
local I = UI._internals
local Core = _G.EasySanaluneCore
local S = Core.Spells

local ACTION_HISTORY_MAX = 5
local COMBAT_HISTORY_MAX = 200

local function normalize_combat_side(rawSide)
  local side = string.lower(tostring(rawSide or "enemy"))
  if side == "ally" or side == "allie" or side == "allies" then
    return "ally"
  end
  return "enemy"
end

local function get_combat_side_label(side)
  return normalize_combat_side(side) == "ally" and I.l_get("mj_combat_side_ally") or I.l_get("mj_combat_side_enemy")
end

local function get_combat_rw_side_label(side)
  return normalize_combat_side(side) == "ally" and I.l_get("combat_side_yours") or I.l_get("mj_combat_side_enemy")
end

local function get_combat_turn_key(roundNumber, side)
  return tostring(tonumber(roundNumber) or 1) .. ":" .. tostring(normalize_combat_side(side))
end

local function ensure_combat_state()
  if type(UI.combatState) ~= "table" then
    UI.combatState = {
      active = false,
      round = 0,
      side = "enemy",
      startSide = "enemy",
      turnDuration = 6,
      startedBy = nil,
      history = {},
      trackedPlayers = {},
      playedByTurn = {},
    }
  end
  if type(UI.combatState.history) ~= "table" then
    UI.combatState.history = {}
  end
  if type(UI.combatState.trackedPlayers) ~= "table" then
    UI.combatState.trackedPlayers = {}
  end
  if type(UI.combatState.playedByTurn) ~= "table" then
    UI.combatState.playedByTurn = {}
  end
  UI.combatState.turnDuration = math.max(1, math.floor(tonumber(UI.combatState.turnDuration) or 6))
  UI.combatState.movementYards = Core.Movement.clamp_yards(UI.combatState.movementYards, I.getState() and I.getState().mj_movement_yards)
  return UI.combatState
end

local function push_combat_history_event(kind, text, data, refreshOnly)
  local state = ensure_combat_state()
  local event = {
    kind = tostring(kind or "info"),
    text = tostring(text or ""),
    timestamp = GetTime(),
  }
  if type(data) == "table" then
    for k, v in pairs(data) do
      event[k] = v
    end
  end
  table.insert(state.history, 1, event)
  while #state.history > COMBAT_HISTORY_MAX do
    table.remove(state.history)
  end
  if refreshOnly then
    if UI.RefreshCombatModal then UI.RefreshCombatModal() end
  else UI.NotifyCombatModalRefresh() end
end

local function append_reason_segment(baseText, extraText)
  local base = tostring(baseText or "")
  local extra = tostring(extraText or "")
  if extra == "" then
    return base
  end
  if base == "" then
    return extra
  end
  return base .. " | " .. extra
end

local function record_action_history(entry)
  if type(UI.actionHistory) ~= "table" or type(entry) ~= "table" then
    return
  end
  entry.timestamp = tonumber(entry.timestamp) or GetTime()
  table.insert(UI.actionHistory, 1, entry)
  while #UI.actionHistory > ACTION_HISTORY_MAX do
    table.remove(UI.actionHistory)
  end

  local combatState = ensure_combat_state()
  if not combatState.active then
    return
  end

  local text = nil
  if entry.kind == "rand_request" then
    text = string.format(
      I.l_get("combat_history_player_roll"),
      tostring(entry.actor or "?"),
      tonumber(entry.min) or 0,
      tonumber(entry.max) or 0,
      tostring(entry.mobName or "") ~= "" and I.l_get("combat_history_against", tostring(entry.mobName)) or ""
    )
  elseif entry.kind == "mj_attack_request" then
    text = string.format(
      I.l_get("combat_history_mob_roll"),
      tostring(entry.mobName or entry.actor or "Mob"),
      tostring(entry.target or "?"),
      tonumber(entry.min) or 0,
      tonumber(entry.max) or 0
    )
  elseif entry.kind == "mj_resolution" then
    text = string.format(I.l_get("combat_history_resolution"), tostring(entry.resultText or ""))
  elseif entry.kind == "mj_attack_result" then
    text = string.format(I.l_get("combat_history_player_defense"), tostring(entry.resultText or ""))
  elseif entry.kind == "damage" or entry.kind == "spell_effect" or entry.kind == "vitality"
      or entry.kind == "spell_support" or entry.kind == "spell_follow" then
    text = tostring(entry.resultText or "")
  end

  if text then
    -- Signaler le combo si la demande enchaîne une autre attaque de joueur ou de mob.
    local replay = type(entry.replay) == "table" and entry.replay or nil
    local comboReqId = tostring((entry.comboWithRequestId) or (replay and replay.comboWithRequestId) or "")
    local comboSender = tostring((entry.comboWithSender) or (replay and replay.comboWithSender) or "")
    if comboReqId ~= "" or comboSender ~= "" then
      text = "[COMBO] " .. text
    end
    push_combat_history_event("action", text, {
      actionKind = entry.kind,
      sourceTimestamp = entry.timestamp,
    }, entry.kind == "damage" or entry.kind == "spell_effect" or entry.kind == "vitality"
      or entry.kind == "spell_support" or entry.kind == "spell_follow")
  end
end

function UI.RecordActionHistory(entry)
  record_action_history(entry)
end

function UI.GetActionHistory()
  return UI.actionHistory or {}
end

function UI.GetCombatState()
  return ensure_combat_state()
end

function UI.GetCombatTurnDuration()
  local state = ensure_combat_state()
  return tonumber(state.turnDuration) or 6
end

function UI.SetCombatTurnDuration(seconds)
  local value = tonumber(seconds)
  if not value or value ~= value or math.abs(value) == math.huge then
    return false
  end
  local state = ensure_combat_state()
  value = math.max(1, math.min(999, math.floor(value)))
  local changed = state.turnDuration ~= value
  state.turnDuration = value
  if changed and state.active and I.getState().mj_enabled and UI.SendCombatSettings then
    UI.SendCombatSettings()
  end
  UI.NotifyCombatModalRefresh()
  return true
end

function UI.GetCombatMovementYards()
  local state = ensure_combat_state()
  if not state.active then return Core.Movement.clamp_yards(I.getState().mj_movement_yards) end
  return state.movementYards
end

function UI.SetCombatMovementYards(yards)
  local value = tonumber(yards)
  if not value or value ~= value or math.abs(value) == math.huge then return false end
  local state = ensure_combat_state()
  value = Core.Movement.clamp_yards(value)
  local changed = state.movementYards ~= value
  state.movementYards = value
  I.getState().mj_movement_yards = value
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  if changed then
    if UI.RefreshMovementBudget then UI.RefreshMovementBudget() end
    if state.active and I.getState().mj_enabled and UI.SendCombatSettings then UI.SendCombatSettings() end
  end
  UI.NotifyCombatModalRefresh()
  return true
end

function UI.GetConfiguredSpellRanges()
  local state = I.getState()
  return S.normalize_range_percentages(state and state.mj_spell_ranges) or S.RANGE_PERCENT
end

function UI.GetSpellRangePercent(range)
  local combat = ensure_combat_state()
  local ranges = combat.active and combat.spellRanges or S.RANGE_PERCENT
  return ranges[range]
end

function UI.GetSpellRangeLabel(range)
  local percent = UI.GetSpellRangePercent(range)
  if percent == nil then return I.l_get("spell_range_unset") end
  return I.l_get("spell_range_percentage", I.l_get("spell_range_" .. range), percent)
end

function UI.CanSetCombatSpellRanges()
  local state, combat = I.getState(), ensure_combat_state()
  return state and state.mj_enabled
    and (not combat.active or Core.Text.player_names_equal(combat.startedBy, UnitName("player")))
end

function UI.ApplyCombatSpellRanges(combatId, timestamp, ranges)
  local combat = ensure_combat_state()
  if not combat.active or not ranges or not timestamp or combatId ~= combat.combatId
      or combat.spellRangeTimestamp and timestamp < combat.spellRangeTimestamp then return end
  combat.spellRanges, combat.spellRangeTimestamp = ranges, timestamp
  if UI.RefreshSpellRangeLabels then UI.RefreshSpellRangeLabels() end
  return true
end

function UI.SetCombatSpellRanges(values)
  if not UI.CanSetCombatSpellRanges() then return false end
  local ranges = S.normalize_range_percentages(values)
  if not ranges then return false end
  local state, combat = I.getState(), ensure_combat_state()
  state.mj_spell_ranges = ranges
  _G.EASY_SANALUNE_SAVED_STATE = state
  if combat.active then
    UI.ApplyCombatSpellRanges(combat.combatId, GetTime(), ranges)
    UI.SendCombatSettings()
  end
  return true
end

function UI.GetCombatHistory()
  local state = ensure_combat_state()
  return state.history
end

local function split_csv_names(raw)
  local out = {}
  local seen = {}
  local text = tostring(raw or "")
  for part in string.gmatch(text, "[^,]+") do
    local name = string.gsub(tostring(part or ""), "^%s+", "")
    name = string.gsub(name, "%s+$", "")
    if name ~= "" then
      local short = type(Ambiguate) == "function" and Ambiguate(name, "short") or name
      local key = string.lower(tostring(short or name))
      if key ~= "" and not seen[key] then
        seen[key] = true
        out[#out + 1] = short ~= "" and short or name
      end
    end
  end
  table.sort(out)
  return out
end

local function join_csv_names(list)
  if type(list) ~= "table" then
    return ""
  end
  local out = {}
  for i = 1, #list do
    local name = string.gsub(tostring(list[i] or ""), "^%s+", "")
    name = string.gsub(name, "%s+$", "")
    if name ~= "" then
      out[#out + 1] = name
    end
  end
  return table.concat(out, ",")
end

function UI.NotifyCombatModalRefresh()
  local combat = ensure_combat_state()
  if UI.SyncPeacefulSpellPhase then UI.SyncPeacefulSpellPhase(combat) end
  local peacefulChanged = combat.active and Core.CombatEffects.clear_peaceful()
  if Core.Statuses then Core.Statuses.combat = combat end
  if UI.TickStatusEffects and UI.TickStatusEffects(combat) and UI.RefreshSpellModifiers then UI.RefreshSpellModifiers() end
  if UI.SyncVitality then UI.SyncVitality() end
  if UI.SyncTactics then UI.SyncTactics() end
  if UI.SyncStatuses then UI.SyncStatuses(combat) end
  if UI.SyncControls then UI.SyncControls(combat) end
  if UI.RefreshPlayerDefenseQueue then UI.RefreshPlayerDefenseQueue() end
  local changed = Core.CombatEffects.sync(combat, I.getState()) or peacefulChanged
  if UI.SyncGMModifiers and UI.SyncGMModifiers(combat) then changed = true end
  if UI.SyncVitality then UI.SyncVitality() end
  if UI.TickPeriodicSpellEffects and UI.TickPeriodicSpellEffects(combat) then changed = true end
  if UI.SyncResources then UI.SyncResources(combat) end
  if UI.SyncPlayerBarrierVisual then UI.SyncPlayerBarrierVisual() end
  if UI.SyncPlayerDamageVisuals then UI.SyncPlayerDamageVisuals() end
  if changed and UI.RefreshSpellModifiers then UI.RefreshSpellModifiers() end
  if UI.ClearExpiredSpellChecks then UI.ClearExpiredSpellChecks() end
  if UI.SyncSpellTiming then UI.SyncSpellTiming(combat) end
  if UI.SyncProactivity then UI.SyncProactivity(combat) end
  if UI.RefreshCombatModal then
    UI.RefreshCombatModal()
  end
end

function UI.HasPlayedCurrentCombatTurn(combat)
  local player = UnitName("player") or ""
  if type(Ambiguate) == "function" then player = Ambiguate(player, "short") end
  local key = get_combat_turn_key(combat.round, combat.side)
  local played = combat.playedByTurn and combat.playedByTurn[key]
  return played and played[player] == true or false
end

local playerSyncSerial = 0
function UI.UpdateCombatTrackedPlayers(players, sendNetwork)
  local state = ensure_combat_state()
  state.trackedPlayers = split_csv_names(join_csv_names(players))
  UI.NotifyCombatModalRefresh()

  if not sendNetwork then
    return
  end

  local channel = nil
  if IsInRaid() then
    channel = "RAID"
  elseif IsInGroup() then
    channel = "PARTY"
  end
  if not channel then
    return
  end
  local senderName = UnitName("player") or "MJ"
  local msg = nil
  if Core.Protocol and Core.Protocol.build_mj_combat_players_sync then
    msg = Core.Protocol.build_mj_combat_players_sync(
      senderName,
      tonumber(state.round) or 1,
      tostring(state.side or "enemy"),
      join_csv_names(state.trackedPlayers),
      GetTime()
    )
  else
    msg = table.concat({
      "MJ_COMBAT_PLAYERS_SYNC",
      "1",
      tostring(senderName),
      tostring(tonumber(state.round) or 1),
      tostring(state.side or "enemy"),
      join_csv_names(state.trackedPlayers),
      tostring(GetTime()),
    }, "|")
  end
  if #msg <= 255 then
    C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, channel)
    return true
  end
  if not (Core.Protocol and Core.Protocol.build_mj_combat_players_sync) then return false end
  playerSyncSerial = playerSyncSerial + 1
  local syncId = tostring(math.floor(GetTime() * 1000)) .. "-" .. playerSyncSerial
  local timestamp, chunks, chunk = GetTime(), {}, ""
  local function packet(csv, part, count)
    return Core.Protocol.build_mj_combat_players_sync(senderName, state.round, state.side, csv, timestamp,
      syncId, part, count, state.combatId)
  end
  for _, name in ipairs(state.trackedPlayers) do
    local candidate = chunk == "" and name or chunk .. "," .. name
    if #packet(candidate, 40, 40) > 255 then
      if chunk == "" then return false end
      chunks[#chunks + 1], chunk = chunk, name
      if #packet(chunk, 40, 40) > 255 then return false end
    else chunk = candidate end
  end
  if chunk ~= "" then chunks[#chunks + 1] = chunk end
  if #chunks > 40 then return false end
  for index, csv in ipairs(chunks) do
    C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, packet(csv, index, #chunks), channel)
  end
  return true
end

local function mark_combat_player_played(playerName, roundNumber, side)
  local state = ensure_combat_state()
  local short = type(Ambiguate) == "function" and Ambiguate(tostring(playerName or ""), "short") or tostring(playerName or "")
  if short == "" then
    return
  end
  state.playedByTurn = state.playedByTurn or {}
  local turnKey = get_combat_turn_key(roundNumber or state.round, side or state.side)
  state.playedByTurn[turnKey] = state.playedByTurn[turnKey] or {}
  state.playedByTurn[turnKey][short] = true
end

function UI.GetCombatTurnPlayerStatus(roundNumber, side)
  local state = ensure_combat_state()
  local players = type(state.trackedPlayers) == "table" and state.trackedPlayers or {}
  local turnKey = get_combat_turn_key(roundNumber or state.round, side or state.side)
  local playedMap = (state.playedByTurn and state.playedByTurn[turnKey]) or {}
  local out = {}
  for i = 1, #players do
    local p = players[i]
    out[#out + 1] = {
      name = p,
      played = playedMap[tostring(p)] and true or false,
    }
  end
  return out
end

function UI.MarkCurrentPlayerTurnPlayed()
  local state = ensure_combat_state()
  if not state.active then
    return false
  end
  local playerName = UnitName("player") or "Player"
  mark_combat_player_played(playerName, state.round, state.side)
  UI.NotifyCombatModalRefresh()

  local channel = nil
  if IsInRaid() then
    channel = "RAID"
  elseif IsInGroup() then
    channel = "PARTY"
  end
  if not channel then
    return true
  end

  local msg = nil
  if Core.Protocol and Core.Protocol.build_mj_player_turn_played then
    msg = Core.Protocol.build_mj_player_turn_played(playerName, state.round, state.side, GetTime())
  else
    msg = table.concat({
      "MJ_PLAYER_TURN_PLAYED",
      "1",
      tostring(playerName),
      tostring(tonumber(state.round) or 1),
      tostring(state.side or "enemy"),
      tostring(GetTime()),
    }, "|")
  end
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, channel)
  return true
end

local COMBAT_START_SOUND = "Interface\\AddOns\\EasySanalune\\Sounds\\hob_battlestart.mp3"
local lastSentCombatBannerTs = nil
local combatGeneration = 0
local lastCombatAnnounceText = nil
local lastCombatAnnounceTs = 0
local COMBAT_ANNOUNCE_DEDUP_WINDOW = 1.5

local function play_combat_start_sound()
  if type(PlaySoundFile) ~= "function" then
    return
  end
  pcall(PlaySoundFile, COMBAT_START_SOUND, "Master")
end

local function show_combat_banner(action, roundNumber, side, turnDuration)
  local roundValue = tonumber(roundNumber) or 1
  local durationValue = math.max(1, math.floor(tonumber(turnDuration) or 6))
  local secondsValue = math.max(0, roundValue * durationValue)
  local text = nil
  if tostring(action) == "stop" then
    text = I.l_get("combat_end_announcement")
  else
    text = string.format(I.l_get("combat_turn_announcement"), roundValue, get_combat_rw_side_label(side), secondsValue)
  end

  -- En groupe, SendChatMessage transmet déjà l’annonce.
  if IsInRaid() or IsInGroup() then
    return
  end

  if type(RaidNotice_AddMessage) == "function" and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] then
    RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"])
    return
  end
  I.print_resolution_for_local_context(text)
end

local function announce_combat_rw(action, roundNumber, side, turnDuration)
  local roundValue = tonumber(roundNumber) or 1
  local durationValue = math.max(1, math.floor(tonumber(turnDuration) or 6))
  local secondsValue = math.max(0, roundValue * durationValue)
  local message = nil
  if tostring(action) == "start" then
    message = string.format(I.l_get("combat_start_announcement"), roundValue, get_combat_rw_side_label(side), secondsValue)
  elseif tostring(action) == "stop" then
    message = I.l_get("combat_end_announcement")
  else
    message = string.format(I.l_get("combat_next_announcement"), roundValue, get_combat_rw_side_label(side), secondsValue)
  end

  local escapedMessage = I.escape_chat_message(message)
  local now = GetTime()

  if message == lastCombatAnnounceText and (now - (lastCombatAnnounceTs or 0)) < COMBAT_ANNOUNCE_DEDUP_WINDOW then
    return
  end
  lastCombatAnnounceText = message
  lastCombatAnnounceTs = now

  if IsInRaid() then
    SendChatMessage(escapedMessage, "RAID_WARNING")
    return
  end
  if IsInGroup() then
    SendChatMessage(escapedMessage, "PARTY")
    return
  end
  I.print_resolution_for_local_context(message)
end

local function apply_combat_banner_update(action, senderName, roundNumber, side, timestamp, playStartSound, turnDuration, movementYards, combatId, spellRanges)
  local state = ensure_combat_state()
  local normalizedAction = tostring(action or "next")
  local previous = state.lastBanner
  if previous and previous.action == normalizedAction and previous.sender == senderName
      and previous.round == roundNumber and previous.side == side and previous.timestamp == timestamp
      and previous.combatId == combatId then return end
  state.lastBanner = { action = normalizedAction, sender = senderName, round = roundNumber,
    side = side, timestamp = timestamp, combatId = combatId }
  state.round = tonumber(roundNumber) or state.round or 1
  state.side = normalize_combat_side(side)
  state.turnDuration = math.max(1, math.floor(tonumber(turnDuration) or state.turnDuration or 6))
  state.movementYards = Core.Movement.clamp_yards(movementYards)

  if normalizedAction == "stop" then
    state.active = false
  else
    state.active = true
  end

  if normalizedAction == "start" then
    state.combatId = combatId and combatId ~= "" and combatId or (tostring(senderName) .. ":" .. tostring(timestamp))
    state.startSide = state.side
    state.playedByTurn = {}
    state.spellRanges, state.spellRangeTimestamp = nil, nil
  elseif not state.startSide or state.startSide == "" then
    state.startSide = "enemy"
  end
  state.startedBy = tostring(senderName or state.startedBy or "MJ")
  if combatId and combatId ~= "" then state.combatId = combatId end
  local appliedRanges = UI.ApplyCombatSpellRanges(state.combatId, tonumber(timestamp), spellRanges)
  if not appliedRanges and (normalizedAction == "start" or normalizedAction == "stop") and UI.RefreshSpellRangeLabels then
    UI.RefreshSpellRangeLabels()
  end
  if UI.HandleMovementMarkerPhase then UI.HandleMovementMarkerPhase(normalizedAction) end

  local eventKind = "turn_next"
  local eventText = I.l_get("combat_history_turn", state.round, get_combat_side_label(state.side))
  if normalizedAction == "start" then
    eventKind = "turn_start"
  elseif normalizedAction == "stop" then
    eventKind = "turn_stop"
    eventText = I.l_get("combat_end_announcement")
  end

  push_combat_history_event(eventKind, eventText, {
    actor = senderName,
    round = state.round,
    side = state.side,
    sourceTimestamp = tonumber(timestamp) or GetTime(),
  })

  show_combat_banner(normalizedAction, state.round, state.side, state.turnDuration)
  UI.NotifyCombatModalRefresh()

  if UI.HandleMovementCombatBanner then
    UI.HandleMovementCombatBanner(normalizedAction)
  end

  if playStartSound and normalizedAction == "start" then
    play_combat_start_sound()
  end
end

local function send_combat_banner_event(action, roundNumber, side, playStartSound, turnDuration, movementYards)
  local channel = I.get_addon_send_channel()
  if not channel then
    return false
  end

  local senderName = UnitName("player") or "MJ"
  local now = GetTime()
  local durationValue = math.max(1, math.floor(tonumber(turnDuration) or 6))
  local yardsValue = Core.Movement.clamp_yards(movementYards, UI.GetCombatMovementYards())
  local state = ensure_combat_state()
  local combatId = state.combatId
  local ranges = action == "start" and UI.GetConfiguredSpellRanges() or state.spellRanges
  if action == "start" then
    combatGeneration = combatGeneration + 1
    combatId = senderName .. ":" .. tostring(GetServerTime()) .. ":" .. tostring(math.floor(now * 1000)) .. ":" .. combatGeneration
  end
  local msg = nil
  if Core.Protocol and Core.Protocol.build_mj_combat_banner then
    msg = Core.Protocol.build_mj_combat_banner(action, senderName, roundNumber, side, now, playStartSound, durationValue, yardsValue, combatId, ranges)
  else
    msg = table.concat({
      "MJ_COMBAT_BANNER",
      "1",
      tostring(action or "next"),
      tostring(senderName),
      tostring(tonumber(roundNumber) or 1),
      tostring(normalize_combat_side(side)),
      tostring(now),
      playStartSound and "1" or "0",
      tostring(durationValue),
      tostring(yardsValue),
      tostring(combatId or ""),
    }, "|")
  end
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, msg, channel)
  lastSentCombatBannerTs = now

  apply_combat_banner_update(action, senderName, roundNumber, side, now, playStartSound, durationValue, yardsValue, combatId, ranges)
  announce_combat_rw(action, roundNumber, side, durationValue)
  return true
end

function UI.SendCombatSettings()
  local state = ensure_combat_state()
  local channel = I.get_addon_send_channel()
  if not state.active or not I.getState().mj_enabled or not channel then return false end
  local message = Core.Protocol.build_mj_combat_settings(UnitName("player"), state.movementYards, state.turnDuration, GetTime(), state.combatId, state.spellRanges)
  C_ChatInfo.SendAddonMessage(I.ADDON_CHANNEL, message, channel)
  return true
end

function UI.StartCombatFlow(startSide, turnDuration)
  local state = ensure_combat_state()
  if state.active then
    return false, "already_started"
  end

  local side = normalize_combat_side(startSide)
  local durationValue = math.max(1, math.floor(tonumber(turnDuration) or state.turnDuration or 6))
  local movementYards = Core.Movement.clamp_yards(I.getState().mj_movement_yards)
  if send_combat_banner_event("start", 1, side, true, durationValue, movementYards) then
    return true
  end
  return false, "channel_unavailable"
end

function UI.AdvanceCombatFlow()
  local state = ensure_combat_state()
  if not state.active then
    return false
  end

  local currentSide = normalize_combat_side(state.side)
  local startSide = normalize_combat_side(state.startSide)
  local nextSide = nil
  local nextRound = tonumber(state.round) or 1
  if currentSide == startSide then
    nextSide = (startSide == "enemy") and "ally" or "enemy"
  else
    nextSide = startSide
    nextRound = nextRound + 1
  end

  if send_combat_banner_event("next", nextRound, nextSide, false, state.turnDuration) then
    return true
  end
  return false
end

function UI.StopCombatFlow()
  local state = ensure_combat_state()
  if not state.active then
    return false
  end

  if send_combat_banner_event("stop", tonumber(state.round) or 1, normalize_combat_side(state.side), false, state.turnDuration) then
    return true
  end
  return false
end

-- Le protocole MJ distingue les attaques physiques et magiques.
-- Toute autre valeur utilise ATK_PHY.

function I.get_last_combat_banner_time() return lastSentCombatBannerTs end

I.append_reason_segment = append_reason_segment

I.apply_combat_banner_update = apply_combat_banner_update

I.ensure_combat_state = ensure_combat_state

I.get_combat_side_label = get_combat_side_label

I.mark_combat_player_played = mark_combat_player_played

I.normalize_combat_side = normalize_combat_side

I.push_combat_history_event = push_combat_history_event

I.record_action_history = record_action_history

I.split_csv_names = split_csv_names
