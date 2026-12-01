-- Messages entre joueurs et MJ. L’ordre des champs fait partie du format échangé.

local Core = _G.EasySanaluneCore or {}
_G.EasySanaluneCore = Core
local Text = Core.Text or {}

Core.Protocol = Core.Protocol or {}
local Protocol = Core.Protocol

Protocol.LEGACY_CHANNEL = "easysanalune"
Protocol.CHANNEL = "easysanalune2"

Protocol.TYPES = {
  MJ_ANNOUNCE = "MJ_ANNOUNCE",
  PLAYER_SURVIVAL_REQUEST = "PLAYER_SURVIVAL_REQUEST",
  PLAYER_SURVIVAL_RDB_REQUEST = "PLAYER_SURVIVAL_RDB_REQUEST",
  PLAYER_SURVIVAL_SYNC = "PLAYER_SURVIVAL_SYNC",
  PLAYER_VISUAL_REFRESH = "PLAYER_VISUAL_REFRESH",
  RAND_REQUEST = "RAND_REQUEST",
  RAND_RESOLVE = "RAND_RESOLVE",
  MJ_ATTACK_REQUEST = "MJ_ATTACK_REQUEST",
  MJ_ATTACK_RESOLVE = "MJ_ATTACK_RESOLVE",
  MJ_COMBAT_BANNER = "MJ_COMBAT_BANNER",
  MJ_COMBAT_SETTINGS = "MJ_COMBAT_SETTINGS",
  MJ_COMBAT_PLAYERS_SYNC = "MJ_COMBAT_PLAYERS_SYNC",
  MJ_PLAYER_TURN_PLAYED = "MJ_PLAYER_TURN_PLAYED",
  MJ_PLAYER_MOVEMENT = "MJ_PLAYER_MOVEMENT",
  MJ_PLAYER_MOVEMENT_ALERT = "MJ_PLAYER_MOVEMENT_ALERT",
  MOVEMENT_INFO_REQUEST = "MOVEMENT_INFO_REQUEST",
  MOVEMENT_INFO = "MOVEMENT_INFO",
  MOVEMENT_MARKER_LIMIT = "MOVEMENT_MARKER_LIMIT",
  MOVEMENT_MARKER_ACK = "MOVEMENT_MARKER_ACK",
  MJ_RAND_TURN_ALERT = "MJ_RAND_TURN_ALERT",
  MJ_RAND_TURN_DECISION = "MJ_RAND_TURN_DECISION",
  MJ_MOB_SYNC_RESET = "MJ_MOB_SYNC_RESET",
  MJ_MOB_SYNC_ENTRY = "MJ_MOB_SYNC_ENTRY",
  MJ_MOB_SYNC_DONE = "MJ_MOB_SYNC_DONE",
}

local function sanitize_pipe(value)
  if Text.sanitize_pipe then
    return Text.sanitize_pipe(value)
  end
  return string.gsub(tostring(value or ""), "|", "/")
end

local function split_message(message)
  local parts = {}
  local raw = tostring(message or "") .. "|"
  for part in raw:gmatch("([^|]*)|") do
    parts[#parts + 1] = part
  end
  return parts
end

local function finite_number(value)
  local number = tonumber(value)
  if number and number == number and math.abs(number) < math.huge then return number end
end

function Protocol.build_mj_announce(playerName, timestamp, isEnabled, supportsPlayerSurvival, supportsSpells, spellVersion, targeting)
  return table.concat({
    Protocol.TYPES.MJ_ANNOUNCE,
    "1",
    tostring(playerName or "Unknown"),
    tostring(timestamp or 0),
    isEnabled == false and "0" or "1",
    supportsPlayerSurvival == false and "0" or "1",
    supportsSpells == true and "1" or "0",
    tostring(supportsSpells and (spellVersion or 5) or 0),
    targeting and "1" or nil,
  }, "|")
end

function Protocol.build_rand_request(requestId, sender, randName, minVal, maxVal, timestamp, critOff, critDef, mobName, attackerReason, mobSyncId, mobId, isBehindAttack, critOffFailure, comboWithRequestId, comboWithSender, noDodgeAttack, noDefenseAttack, randDamage, reduceDefenderCritFailure, doubleAction)
  local fields = {
    Protocol.TYPES.RAND_REQUEST,
    tostring(requestId or ""),
    tostring(sender or "Unknown"),
    sanitize_pipe(randName),
    tostring(minVal or 1),
    tostring(maxVal or 100),
    tostring(timestamp or 0),
    tostring(tonumber(critOff) or 0),
    tostring(tonumber(critDef) or 0),
    sanitize_pipe(mobName),
    sanitize_pipe(attackerReason),
    sanitize_pipe(mobSyncId),
    tostring(mobId or ""),
    isBehindAttack and "1" or "0",
    tostring(tonumber(critOffFailure) or 0),
    sanitize_pipe(comboWithRequestId),
    sanitize_pipe(comboWithSender),
    noDodgeAttack and "1" or "0",
    noDefenseAttack and "1" or "0",
  }
  if randDamage then
    fields[20] = Core.Damage.encode_rand(randDamage)
    if not fields[20] then return nil end
  end
  if reduceDefenderCritFailure then fields[20], fields[21] = fields[20] or "", "1" end
  if doubleAction == "track" or doubleAction == "no_crit" then
    fields[20], fields[21], fields[22] = fields[20] or "", fields[21] or "", doubleAction
  end
  local packet = table.concat(fields, "|")
  if #packet > 255 then
    local limit = math.max(0, #fields[11] - (#packet - 255))
    fields[11] = Text.utf8_prefix(fields[11], limit)
    packet = table.concat(fields, "|")
  end
  if #packet > 255 then
    local label, bonus = fields[4]:match("^(.-)( %([%+%-]%d+%))$")
    label, bonus = label or fields[4], bonus or ""
    fields[4] = Text.utf8_prefix(label, math.max(0, #label - (#packet - 255))) .. bonus
    packet = table.concat(fields, "|")
  end
  if #packet <= 255 then return packet end
end

function Protocol.build_mj_attack_request(requestId, mjName, targetPlayer, attackType, minVal, maxVal, timestamp, critOff, critDef, mobName, isBehindAttack, critOffFailure, comboWithRequestId, comboWithSender, noDodgeAttack, noDefenseAttack, attackerBonus, managedMobAttack, vigilanceExclusion, mobId)
  local fields = {
    Protocol.TYPES.MJ_ATTACK_REQUEST,
    tostring(requestId or ""),
    tostring(mjName or "MJ"),
    tostring(targetPlayer or ""),
    sanitize_pipe(attackType),
    tostring(minVal or 1),
    tostring(maxVal or 100),
    tostring(timestamp or 0),
    tostring(tonumber(critOff) or 0),
    tostring(tonumber(critDef) or 0),
    sanitize_pipe(mobName),
    isBehindAttack and "1" or "0",
    tostring(tonumber(critOffFailure) or 0),
    sanitize_pipe(comboWithRequestId),
    sanitize_pipe(comboWithSender),
    noDodgeAttack and "1" or "0",
    noDefenseAttack and "1" or "0",
    attackerBonus and attackerBonus ~= 0 and tostring(attackerBonus) or nil,
  }
  if managedMobAttack then fields[18], fields[19] = fields[18] or "0", Core.Text.utf8_prefix(sanitize_pipe(managedMobAttack), 60) end
  if vigilanceExclusion or mobId then
    fields[18], fields[19], fields[20] = fields[18] or "0", fields[19] or "", vigilanceExclusion or ""
    fields[21] = mobId and tostring(mobId) or nil
  end
  local packet = table.concat(fields, "|")
  if #packet <= 255 then return packet end
  fields[11] = Core.Text.utf8_prefix(fields[11], math.max(0, #fields[11] - (#packet - 255)))
  return table.concat(fields, "|")
end

-- Synchronisation des fiches de mobs
function Protocol.build_mj_mob_sync_reset(syncId, senderName, timestamp, activeMobId, expectedCount)
  return table.concat({
    Protocol.TYPES.MJ_MOB_SYNC_RESET,
    "1",
    tostring(syncId or ""),
    tostring(senderName or "MJ"),
    tostring(timestamp or 0),
    tostring(activeMobId or ""),
    tostring(expectedCount or 0),
  }, "|")
end

function Protocol.build_mj_mob_sync_entry(syncId, senderName, mobId, mobName, isSupport, isActive, npcUnitGuid)
  local entry = table.concat({
    Protocol.TYPES.MJ_MOB_SYNC_ENTRY,
    "1",
    tostring(syncId or ""),
    tostring(senderName or "MJ"),
    tostring(mobId or ""),
    sanitize_pipe(mobName),
    isSupport and "1" or "0",
    isActive and "1" or "0",
  }, "|")
  if npcUnitGuid and #entry + #npcUnitGuid < 255 then return entry .. "|" .. npcUnitGuid end
  return entry
end

function Protocol.build_mj_mob_sync_done(syncId, senderName, timestamp, receivedCount)
  return table.concat({
    Protocol.TYPES.MJ_MOB_SYNC_DONE,
    "1",
    tostring(syncId or ""),
    tostring(senderName or "MJ"),
    tostring(timestamp or 0),
    tostring(receivedCount or 0),
  }, "|")
end

-- Points de vie et protections des joueurs
local function survival_public_version(value)
  if type(value) ~= "string" or #value > 23 then return end
  local major, minor, patch = value:match("^(%d+)%.(%d+)%.(%d+)$")
  if major and #major <= 7 and #minor <= 7 and #patch <= 7 then return value end
end

function Protocol.build_player_survival_request(playerName, timestamp, includeMaximum, publicVersion, typedRdb)
  local fields = {
    typedRdb and Protocol.TYPES.PLAYER_SURVIVAL_RDB_REQUEST or Protocol.TYPES.PLAYER_SURVIVAL_REQUEST,
    includeMaximum and "2" or "1",
    tostring(playerName or "Unknown"),
    tostring(timestamp or 0),
  }
  -- Les clients déjà publiés lisent les quatre premiers champs de la demande V2.
  if includeMaximum then fields[5] = survival_public_version(publicVersion) end
  return table.concat(fields, "|")
end

function Protocol.build_player_survival_sync(playerName, timestamp, hitPoints, armorType, durabilityCurrent, durabilityMax, durabilityInfinite, rda, rdaCrit, displayName, barrier, unconsciousAt, maxHitPoints, publicVersion, typedRdb)
  local fields = {
    Protocol.TYPES.PLAYER_SURVIVAL_SYNC,
    "1",
    tostring(playerName or "Unknown"),
    tostring(timestamp or 0),
    tostring(tonumber(hitPoints) or 5),
    sanitize_pipe(armorType),
    durabilityCurrent == nil and "" or tostring(tonumber(durabilityCurrent) or ""),
    durabilityMax == nil and "" or tostring(tonumber(durabilityMax) or ""),
    durabilityInfinite and "1" or "0",
    tostring(tonumber(rda) or 0),
    tostring(tonumber(rdaCrit) or 0),
    sanitize_pipe(Text.sanitize_single_line(displayName)),
  }
  if barrier and (barrier.rdb > 0 or barrier.barrier_max > 0) then
    fields[13], fields[14], fields[15] = barrier.rdb, barrier.barrier_current, barrier.barrier_max
  end
  if unconsciousAt ~= nil then
    fields[2] = "4"
    fields[13], fields[14], fields[15] = fields[13] or 0, fields[14] or 0, fields[15] or 0
    fields[16] = Core.parse_unconscious_at(unconsciousAt) or 0
  end
  if maxHitPoints ~= nil then
    fields[2] = "5"
    fields[13], fields[14], fields[15] = fields[13] or 0, fields[14] or 0, fields[15] or 0
    fields[16] = Core.parse_unconscious_at(unconsciousAt) or 0
    fields[17] = Core.normalize_max_hit_points(maxHitPoints, hitPoints)
    fields[18] = survival_public_version(publicVersion)
    if fields[18] then fields[2] = "6" end
  end
  if typedRdb and barrier and fields[2] == "6" then
    fields[19] = barrier.rdb_physical .. "," .. barrier.rdb_magic
  end
  local packet = table.concat(fields, "|")
  if #packet <= 255 then return packet end
  fields[12] = Core.Text.utf8_prefix(fields[12], math.max(0, #fields[12] - (#packet - 255)))
  return table.concat(fields, "|")
end

function Protocol.build_rand_resolve(requestId, senderName, resultText, timestamp)
  local fixedBytes = #table.concat({ Protocol.TYPES.RAND_RESOLVE, tostring(requestId or ""),
    tostring(senderName or "MJ"), "", tostring(timestamp or 0) }, "|")
  local safeText = Core.Text.utf8_prefix(sanitize_pipe(resultText), math.max(0, 255 - fixedBytes))
  return table.concat({
    Protocol.TYPES.RAND_RESOLVE,
    tostring(requestId or ""),
    tostring(senderName or "MJ"),
    safeText,
    tostring(timestamp or 0),
  }, "|")
end

function Protocol.build_mj_attack_resolve(requestId, senderName, resultText, timestamp)
  local fixedBytes = #table.concat({ Protocol.TYPES.MJ_ATTACK_RESOLVE, tostring(requestId or ""),
    tostring(senderName or "Player"), "", tostring(timestamp or 0) }, "|")
  local safeText = Core.Text.utf8_prefix(sanitize_pipe(resultText), math.max(0, 255 - fixedBytes))
  return table.concat({
    Protocol.TYPES.MJ_ATTACK_RESOLVE,
    tostring(requestId or ""),
    tostring(senderName or "Player"),
    safeText,
    tostring(timestamp or 0),
  }, "|")
end

-- Tours, participants et déplacement
local function encode_spell_ranges(values)
  local ranges = Core.Spells.normalize_range_percentages(values)
  if not ranges then return end
  local fields = {}
  for index, range in ipairs(Core.Spells.RANGES) do fields[index] = tostring(ranges[range]) end
  return table.concat(fields, ",")
end

local function decode_spell_ranges(text)
  if not text or #text > 15 then return end
  local close, short, medium, long = text:match("^(%d+),(%d+),(%d+),(%d+)$")
  return Core.Spells.normalize_range_percentages({ close = close, short = short, medium = medium, long = long })
end

function Protocol.build_mj_combat_banner(action, senderName, roundNumber, side, timestamp, playStartSound, turnDuration, movementYards, combatId, spellRanges)
  local fields = {
    Protocol.TYPES.MJ_COMBAT_BANNER,
    "1",
    sanitize_pipe(action),
    tostring(senderName or "MJ"),
    tostring(tonumber(roundNumber) or 1),
    sanitize_pipe(side),
    tostring(timestamp or 0),
    playStartSound and "1" or "0",
    tostring(math.max(1, math.floor(tonumber(turnDuration) or 6))),
    tostring(Core.Movement.clamp_yards(movementYards)),
    sanitize_pipe(combatId),
  }
  fields[12] = encode_spell_ranges(spellRanges)
  return table.concat(fields, "|")
end

function Protocol.build_mj_combat_settings(senderName, movementYards, turnDuration, timestamp, combatId, spellRanges)
  local fields = {
    Protocol.TYPES.MJ_COMBAT_SETTINGS,
    "1",
    sanitize_pipe(senderName or "MJ"),
    tostring(Core.Movement.clamp_yards(movementYards)),
    tostring(math.max(1, math.floor(tonumber(turnDuration) or 6))),
    tostring(timestamp or 0),
  }
  local ranges = encode_spell_ranges(spellRanges)
  if ranges and combatId and combatId ~= "" then
    fields[7], fields[8] = sanitize_pipe(combatId), ranges
  end
  return table.concat(fields, "|")
end

function Protocol.build_mj_combat_players_sync(senderName, roundNumber, side, playersCsv, timestamp, syncId, part, count, combatId)
  local fields = {
    Protocol.TYPES.MJ_COMBAT_PLAYERS_SYNC,
    syncId and "2" or "1",
    tostring(senderName or "MJ"),
    tostring(tonumber(roundNumber) or 1),
    sanitize_pipe(side),
    sanitize_pipe(playersCsv),
    tostring(timestamp or 0),
  }
  if syncId then
    fields[8], fields[9], fields[10], fields[11] = sanitize_pipe(syncId), tostring(part), tostring(count), sanitize_pipe(combatId)
  end
  return table.concat(fields, "|")
end

function Protocol.build_mj_player_turn_played(playerName, roundNumber, side, timestamp)
  return table.concat({
    Protocol.TYPES.MJ_PLAYER_TURN_PLAYED,
    "1",
    tostring(playerName or "Unknown"),
    tostring(tonumber(roundNumber) or 1),
    sanitize_pipe(side),
    tostring(timestamp or 0),
  }, "|")
end

function Protocol.build_mj_player_movement(playerName, roundNumber, side, remainingPercent, budgetPercent, rolled, exceeded, timestamp)
  return table.concat({
    Protocol.TYPES.MJ_PLAYER_MOVEMENT,
    "1",
    tostring(playerName or "Unknown"),
    tostring(tonumber(roundNumber) or 1),
    sanitize_pipe(side),
    tostring(math.floor(tonumber(remainingPercent) or 0)),
    tostring(math.floor(tonumber(budgetPercent) or 100)),
    rolled and "1" or "0",
    exceeded and "1" or "0",
    tostring(timestamp or 0),
  }, "|")
end

function Protocol.build_mj_player_movement_alert(playerName, roundNumber, side, movedPercent, budgetPercent, timestamp, movedYards, allowedYards)
  return table.concat({
    Protocol.TYPES.MJ_PLAYER_MOVEMENT_ALERT,
    "1",
    tostring(playerName or "Unknown"),
    tostring(tonumber(roundNumber) or 1),
    sanitize_pipe(side),
    tostring(math.floor(tonumber(movedPercent) or 0)),
    tostring(math.floor(tonumber(budgetPercent) or 100)),
    tostring(timestamp or 0),
    movedYards == nil and "" or tostring(movedYards),
    allowedYards == nil and "" or tostring(allowedYards),
  }, "|")
end

function Protocol.build_movement_info_request(nonce)
  return table.concat({ Protocol.TYPES.MOVEMENT_INFO_REQUEST, "1", sanitize_pipe(nonce) }, "|")
end

function Protocol.build_movement_info(nonce, speed, guid, position)
  local p = position or {}
  return table.concat({ Protocol.TYPES.MOVEMENT_INFO, "1", sanitize_pipe(nonce),
    tostring(speed), sanitize_pipe(guid), tostring(p.x or ""), tostring(p.y or ""),
    tostring(p.z or ""), tostring(p.map or ""), sanitize_pipe(p.space), sanitize_pipe(p.phase) }, "|")
end

function Protocol.build_movement_marker_limit(combatId, sequence, roundNumber, side, targetGuid, action, yards, marker)
  return table.concat({ Protocol.TYPES.MOVEMENT_MARKER_LIMIT, "1", sanitize_pipe(combatId),
    tostring(sequence), tostring(roundNumber), sanitize_pipe(side), sanitize_pipe(targetGuid),
    sanitize_pipe(action), tostring(yards or 0), tostring(marker or 0) }, "|")
end

function Protocol.build_movement_marker_ack(combatId, sequence, roundNumber, side, accepted)
  return table.concat({ Protocol.TYPES.MOVEMENT_MARKER_ACK, "1", sanitize_pipe(combatId),
    tostring(sequence), tostring(roundNumber), sanitize_pipe(side), accepted and "1" or "0" }, "|")
end

function Protocol.build_mj_rand_turn_alert(approvalId, sender, randName, minVal, maxVal, randRole, timestamp)
  return table.concat({
    Protocol.TYPES.MJ_RAND_TURN_ALERT,
    "1",
    tostring(approvalId or ""),
    tostring(sender or "Unknown"),
    sanitize_pipe(randName),
    tostring(minVal or 1),
    tostring(maxVal or 100),
    sanitize_pipe(randRole),
    tostring(timestamp or 0),
  }, "|")
end

function Protocol.build_mj_rand_turn_decision(approvalId, mjName, approved, timestamp)
  return table.concat({
    Protocol.TYPES.MJ_RAND_TURN_DECISION,
    "1",
    tostring(approvalId or ""),
    tostring(mjName or "MJ"),
    approved and "1" or "0",
    tostring(timestamp or 0),
  }, "|")
end

-- Lecture des messages reçus
function Protocol.parse_message(message)
  local parts = split_message(message)
  if #parts < 1 then
    return nil
  end

  local msgType = parts[1]
  if not msgType or msgType == "" then
    return nil
  end

  local parsed = {
    type = msgType,
    parts = parts,
  }

  if msgType == Protocol.TYPES.MJ_ANNOUNCE then
    parsed.version = parts[2]
    parsed.playerName = parts[3]
    parsed.timestamp = finite_number(parts[4])
    parsed.isEnabled = parts[5] ~= "0"
    parsed.supportsPlayerSurvival = parts[6] == "1"
    parsed.supportsSpells = parts[7] == "1"
    parsed.spellVersion = finite_number(parts[8]) or (parsed.supportsSpells and 1 or 0)
    parsed.spellTargeting = parts[9] == "1"
    return parsed
  end

  if msgType == Protocol.TYPES.PLAYER_VISUAL_REFRESH then
    if #parts ~= 2 or parts[2] ~= "1" then return nil end
    parsed.version = parts[2]
    return parsed
  end

  if msgType == Protocol.TYPES.PLAYER_SURVIVAL_REQUEST or msgType == Protocol.TYPES.PLAYER_SURVIVAL_RDB_REQUEST then
    parsed.includeMaximum = parts[2] == "2"
    parsed.version = parts[2]
    parsed.playerName = parts[3]
    parsed.timestamp = finite_number(parts[4])
    if #message > 255 or not parsed.playerName or parsed.playerName == "" or not parsed.timestamp then return nil end
    if (#parts ~= 4 and (#parts ~= 5 or not parsed.includeMaximum)) or
        (parsed.version ~= "1" and not parsed.includeMaximum) then return nil end
    parsed.publicVersion = survival_public_version(parts[5])
    parsed.typedRdb = msgType == Protocol.TYPES.PLAYER_SURVIVAL_RDB_REQUEST
    if parsed.typedRdb and not parsed.publicVersion then return nil end
    return parsed
  end

  if msgType == Protocol.TYPES.PLAYER_SURVIVAL_SYNC then
    parsed.version = parts[2]
    parsed.playerName = parts[3]
    parsed.timestamp = finite_number(parts[4])
    parsed.hitPoints = finite_number(parts[5])
    if #message > 255 or not parsed.playerName or parsed.playerName == "" or not parsed.timestamp or not parsed.hitPoints then return nil end
    parsed.unconsciousAt = 0
    if parsed.version == "4" or parsed.version == "5" or parsed.version == "6" then
      if #parts ~= 12 + tonumber(parsed.version) and not (parsed.version == "6" and #parts == 19) then return nil end
      parsed.unconsciousAt = Core.parse_unconscious_at(parts[16])
      if parsed.unconsciousAt == nil then return nil end
    elseif (parsed.version ~= "1" and parsed.version ~= "2" and parsed.version ~= "3") or #parts < 11 or #parts > 15 then
      return nil
    end
    if parsed.version == "5" or parsed.version == "6" then
      local maximum = finite_number(parts[17])
      if not maximum or maximum < 1 or maximum > 1000000 or maximum ~= math.floor(maximum) then return nil end
      parsed.maxHitPoints = maximum
    end
    if parsed.version == "6" then
      parsed.publicVersion = survival_public_version(parts[18])
      if not parsed.publicVersion then return nil end
    end
    parsed.armorType = parts[6] or "nue"
    parsed.durabilityCurrent = finite_number(parts[7])
    parsed.durabilityMax = finite_number(parts[8])
    parsed.durabilityInfinite = parts[9] == "1"
    parsed.rda = finite_number(parts[10]) or 0
    parsed.rdaCrit = finite_number(parts[11]) or 0
    parsed.displayName = parts[12] or ""
    if parts[13] and parts[14] and parts[15] and parts[13]:match("^%d+$") and parts[14]:match("^%d+$") and parts[15]:match("^%d+$") then
      local rdb, current, maximum = finite_number(parts[13]), finite_number(parts[14]), finite_number(parts[15])
      if rdb and current and maximum and current <= maximum then
        parsed.barrier = { rdb = rdb, barrier_current = current, barrier_max = maximum }
      end
    end
    if parts[19] then
      local physical, magic = parts[19]:match("^(%d+),(%d+)$")
      physical, magic = Core.Damage.amount(physical), Core.Damage.amount(magic)
      if not parsed.barrier or not physical or not magic or math.min(physical, magic) ~= parsed.barrier.rdb then return nil end
      parsed.barrier.rdb_physical, parsed.barrier.rdb_magic = physical, magic
    end
    return parsed
  end

  if msgType == Protocol.TYPES.RAND_REQUEST then
    parsed.requestId = parts[2]
    parsed.sender = parts[3]
    parsed.randName = parts[4]
    parsed.min = finite_number(parts[5])
    parsed.max = finite_number(parts[6])
    parsed.timestamp = finite_number(parts[7])

    if finite_number(parts[8]) ~= nil then
      parsed.attackerCritOff = finite_number(parts[8])
      parsed.attackerCritDef = finite_number(parts[9])
      parsed.mobName = parts[10] or ""
      parsed.attackerReason = parts[11] or ""
      parsed.mobSyncId = parts[12] or ""
      parsed.mobId = finite_number(parts[13])
      parsed.isBehindAttack = parts[14] == "1"
      parsed.attackerCritOffFailure = finite_number(parts[15]) or 0
      parsed.comboWithRequestId = parts[16] or ""
      parsed.comboWithSender = parts[17] or ""
      parsed.noDodgeAttack = parts[18] == "1"
      parsed.noDefenseAttack = parts[19] == "1"
      if parts[20] and parts[20] ~= "" then
        parsed.randDamage = Core.Damage.decode_rand(parts[20])
        if not parsed.randDamage then return nil end
      end
      parsed.reduceDefenderCritFailure = parts[21] == "1"
      if parts[22] == "track" or parts[22] == "no_crit" then parsed.doubleAction = parts[22] end
    else
      parsed.attackerCritOff = nil
      parsed.attackerCritDef = nil
      parsed.mobName = parts[8] or ""
      parsed.attackerReason = parts[9] or ""
      parsed.mobSyncId = parts[10] or ""
      parsed.mobId = finite_number(parts[11])
      parsed.isBehindAttack = parts[12] == "1"
      parsed.attackerCritOffFailure = 0
      parsed.comboWithRequestId = ""
      parsed.comboWithSender = ""
      parsed.noDodgeAttack = false
      parsed.noDefenseAttack = false
    end
    return parsed
  end

  if msgType == Protocol.TYPES.RAND_RESOLVE then
    parsed.requestId = parts[2]
    parsed.sender = parts[3]
    parsed.resultText = parts[4]
    parsed.timestamp = finite_number(parts[5])
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_ATTACK_REQUEST then
    parsed.requestId = parts[2]
    parsed.mjName = parts[3]
    parsed.target = parts[4]
    parsed.attackType = parts[5]
    parsed.min = finite_number(parts[6])
    parsed.max = finite_number(parts[7])
    parsed.timestamp = finite_number(parts[8])

    if finite_number(parts[9]) ~= nil then
      parsed.attackerCritOff = finite_number(parts[9])
      parsed.attackerCritDef = finite_number(parts[10])
      parsed.mobName = parts[11] or ""
      parsed.isBehindAttack = parts[12] == "1"
      parsed.attackerCritOffFailure = finite_number(parts[13]) or 0
      parsed.comboWithRequestId = parts[14] or ""
      parsed.comboWithSender = parts[15] or ""
      parsed.noDodgeAttack = parts[16] == "1"
      parsed.noDefenseAttack = parts[17] == "1"
      local bonus = finite_number(parts[18]) or 0
      parsed.attackerBonus = math.abs(bonus) <= 1000000 and math.floor(bonus) or 0
      if parts[19] and parts[19] ~= "" then parsed.managedMobAttack = parts[19] end
      if parts[20] == "area" or parts[20] == "mental" then parsed.vigilanceExclusion = parts[20] end
      local mobId = finite_number(parts[21])
      if mobId and mobId >= 1 and mobId == math.floor(mobId) then parsed.mobId = mobId end
    else
      parsed.attackerCritOff = nil
      parsed.attackerCritDef = nil
      parsed.mobName = parts[9] or ""
      parsed.isBehindAttack = parts[10] == "1"
      parsed.attackerCritOffFailure = 0
      parsed.comboWithRequestId = parts[11] or ""
      parsed.comboWithSender = parts[12] or ""
      parsed.noDodgeAttack = false
      parsed.noDefenseAttack = false
    end
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_MOB_SYNC_RESET then
    local hasVersion = parts[2] == "1"
    parsed.version = hasVersion and parts[2] or nil
    parsed.syncId = hasVersion and parts[3] or parts[2]
    parsed.sender = hasVersion and parts[4] or parts[3]
    parsed.timestamp = finite_number(hasVersion and parts[5] or parts[4])
    parsed.activeMobId = finite_number(hasVersion and parts[6] or parts[5])
    parsed.expectedCount = finite_number(hasVersion and parts[7] or parts[6]) or 0
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_MOB_SYNC_ENTRY then
    local hasVersion = parts[2] == "1"
    parsed.version = hasVersion and parts[2] or nil
    parsed.syncId = hasVersion and parts[3] or parts[2]
    parsed.sender = hasVersion and parts[4] or parts[3]
    parsed.mobId = finite_number(hasVersion and parts[5] or parts[4])
    parsed.mobName = (hasVersion and parts[6] or parts[5]) or ""
    parsed.isSupport = (hasVersion and parts[7] or parts[6]) == "1"
    parsed.isActive = (hasVersion and parts[8] or parts[7]) == "1"
    parsed.npcUnitGuid = hasVersion and parts[9] or nil
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_MOB_SYNC_DONE then
    local hasVersion = parts[2] == "1"
    parsed.version = hasVersion and parts[2] or nil
    parsed.syncId = hasVersion and parts[3] or parts[2]
    parsed.sender = hasVersion and parts[4] or parts[3]
    parsed.timestamp = finite_number(hasVersion and parts[5] or parts[4])
    parsed.receivedCount = finite_number(hasVersion and parts[6] or parts[5]) or 0
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_ATTACK_RESOLVE then
    parsed.requestId = parts[2]
    parsed.sender = parts[3]
    parsed.resultText = parts[4]
    parsed.timestamp = finite_number(parts[5])
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_COMBAT_BANNER then
    parsed.version = parts[2]
    parsed.action = parts[3] or ""
    parsed.sender = parts[4] or ""
    parsed.round = finite_number(parts[5]) or 1
    parsed.side = parts[6] or "enemy"
    parsed.timestamp = finite_number(parts[7])
    parsed.playStartSound = parts[8] == "1"
    parsed.turnDuration = math.max(1, math.floor(finite_number(parts[9]) or 6))
    parsed.movementYards = Core.Movement.clamp_yards(parts[10])
    parsed.combatId = parts[11]
    parsed.spellRanges = decode_spell_ranges(parts[12])
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_COMBAT_SETTINGS then
    parsed.version = parts[2]
    parsed.sender = parts[3] or ""
    parsed.movementYards = Core.Movement.clamp_yards(parts[4])
    parsed.turnDuration = math.max(1, math.floor(finite_number(parts[5]) or 6))
    parsed.timestamp = finite_number(parts[6])
    parsed.combatId, parsed.spellRanges = parts[7], decode_spell_ranges(parts[8])
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_COMBAT_PLAYERS_SYNC then
    parsed.version = parts[2]
    parsed.sender = parts[3]
    parsed.round = finite_number(parts[4])
    parsed.side = parts[5]
    parsed.playersCsv = parts[6] or ""
    parsed.timestamp = finite_number(parts[7])
    if parsed.version == "2" then
      parsed.syncId, parsed.part, parsed.count, parsed.combatId = parts[8], finite_number(parts[9]), finite_number(parts[10]), parts[11]
    end
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_PLAYER_TURN_PLAYED then
    parsed.version = parts[2]
    parsed.playerName = parts[3]
    parsed.round = finite_number(parts[4])
    parsed.side = parts[5]
    parsed.timestamp = finite_number(parts[6])
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_PLAYER_MOVEMENT then
    parsed.version = parts[2]
    parsed.playerName = parts[3]
    parsed.round = finite_number(parts[4])
    parsed.side = parts[5]
    parsed.remainingPercent = finite_number(parts[6]) or 0
    parsed.budgetPercent = finite_number(parts[7]) or 100
    parsed.rolled = parts[8] == "1"
    parsed.exceeded = parts[9] == "1"
    parsed.timestamp = finite_number(parts[10])
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_PLAYER_MOVEMENT_ALERT then
    parsed.version = parts[2]
    parsed.playerName = parts[3]
    parsed.round = finite_number(parts[4])
    parsed.side = parts[5]
    parsed.movedPercent = finite_number(parts[6]) or 0
    parsed.budgetPercent = finite_number(parts[7]) or 100
    parsed.timestamp = finite_number(parts[8])
    parsed.movedYards = finite_number(parts[9])
    parsed.allowedYards = finite_number(parts[10])
    return parsed
  end

  if msgType == Protocol.TYPES.MOVEMENT_INFO_REQUEST or msgType == Protocol.TYPES.MOVEMENT_INFO then
    parsed.version, parsed.nonce = parts[2], parts[3]
    if msgType == Protocol.TYPES.MOVEMENT_INFO then
      parsed.speed, parsed.guid = finite_number(parts[4]), parts[5]
      parsed.position = { x = finite_number(parts[6]), y = finite_number(parts[7]), z = finite_number(parts[8]),
        map = finite_number(parts[9]), space = parts[10], phase = parts[11] ~= "" and parts[11] or nil }
    end
    return parsed
  end

  if msgType == Protocol.TYPES.MOVEMENT_MARKER_LIMIT or msgType == Protocol.TYPES.MOVEMENT_MARKER_ACK then
    parsed.version, parsed.combatId, parsed.sequence = parts[2], parts[3], finite_number(parts[4])
    parsed.round, parsed.side = finite_number(parts[5]), parts[6]
    if msgType == Protocol.TYPES.MOVEMENT_MARKER_LIMIT then
      parsed.targetGuid, parsed.action = parts[7], parts[8]
      parsed.yards, parsed.marker = finite_number(parts[9]), finite_number(parts[10])
    else parsed.accepted = parts[7] == "1" end
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_RAND_TURN_ALERT then
    parsed.version = parts[2]
    parsed.approvalId = parts[3]
    parsed.sender = parts[4]
    parsed.randName = parts[5]
    parsed.min = finite_number(parts[6])
    parsed.max = finite_number(parts[7])
    parsed.randRole = parts[8]
    parsed.timestamp = finite_number(parts[9])
    return parsed
  end

  if msgType == Protocol.TYPES.MJ_RAND_TURN_DECISION then
    parsed.version = parts[2]
    parsed.approvalId = parts[3]
    parsed.mjName = parts[4]
    parsed.approved = parts[5] == "1"
    parsed.timestamp = finite_number(parts[6])
    return parsed
  end

  return parsed
end
