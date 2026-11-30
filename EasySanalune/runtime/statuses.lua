-- Application des états aux acteurs locaux et diffusion des changements aux participants.

local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, D, E, C = UI._internals, Core.Spells, Core.Damage, Core.Statuses, Core.Conditions
local L = _G.EasySanaluneLocale.get
local serial, revision, currentId, running = 0, 0, nil, false
local epoch = GetServerTime() * 1000 + math.floor(GetTime() % 1 * 1000)
local mirrors, sent, fragments, pending, receipts = {}, {}, {}, {}, {}

local function owner()
  return I.getState().mj_enabled and UI.SpellSamePlayer(UI.GetCombatState().startedBy, UnitName("player"))
end
local function sync()
  local combat = UI.GetCombatState()
  E.combat = combat
  local id = combat.active and tostring(combat.combatId or "") or nil
  if currentId ~= id then
    currentId, mirrors, sent, fragments, pending, receipts = id, {}, {}, {}, {}, {}
  end
  return combat
end
local function token()
  serial = serial + 1
  return "s" .. GetServerTime() .. "-" .. serial
end
function UI.StatusEntity(book)
  local state = I.getState()
  for id, mob in pairs(state.mj_mobs or {}) do if book == mob then return mob, nil, "enemy", "mob:" .. id end end
  for index, value in ipairs(state.profile_spells or {}) do
    if value == book then
      if index == state.profile_index then return state, index, "ally", UnitGUID("player") end
      local entity = { max_hit_points = state.profile_max_hit_points[index] }
      for _, key in ipairs(D.SURVIVAL_FIELDS) do entity[key] = state["profile_" .. key] and state["profile_" .. key][index] end
      return entity, index, "ally"
    end
  end
end
local function local_book(key)
  if key == UnitGUID("player") then return S.get_list(I.getState()) end
  local id = type(key) == "string" and key:match("^mob:(%d+)$")
  return id and owner() and I.getState().mj_mobs[tonumber(id)] or nil
end
function UI.GetStatusTarget(key)
  local book = local_book(key)
  if book then return book end
  local remote = mirrors[key]
  if not remote then return nil end
  local conditions = UI.GetActorConditions(key)
  return { combatStatuses = remote.saved, combatConditions = conditions, statusContext = remote.context }
end
function UI.ActorStatusFlags(book)
  local flags = E.flags(book, sync())
  if UI.IsActorUnconscious and UI.IsActorUnconscious(book) then flags.unconscious = 1 end
  return flags
end
function UI.ActorStatusLabels(book)
  local flags, labels = UI.ActorStatusFlags(book), {}
  for _, id in ipairs(E.ORDER) do if flags[id] then labels[#labels + 1] = E.DEFS[id].name end end
  return labels
end
local function refresh(book)
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  if UI.CancelSilencedIncantations and book then UI.CancelSilencedIncantations(book) end
  if UI.RefreshSpellModifiers then UI.RefreshSpellModifiers() end
  if UI.RefreshCharacterVitality then UI.RefreshCharacterVitality() end
  if UI.RefreshMobVitality and book then UI.RefreshMobVitality(book) end
  if UI.RefreshPlayerDefenseQueue then UI.RefreshPlayerDefenseQueue() end
  if UI.ShowSpellSavePrompt then UI.ShowSpellSavePrompt() end
end
local function peers()
  return UI.GetSpellTargetCandidates("all_allies", UnitName("player")) or {}
end
local function send_payload(payload, recipient, batchId)
  local parts = S.split_payload(payload, 166)
  if not parts or #parts > 180 then return end
  local id = currentId
  for part, chunk in ipairs(parts) do
    local packet = table.concat({ "STATUS_SYNC", "1", batchId, part, #parts, chunk }, "|")
    for attempt = 0, 2 do
      C_Timer.After(attempt * 0.8 + (part - 1) * 0.035, function()
        if sync().active and currentId == id then UI.SendSpellPacket(packet, recipient) end
      end)
    end
  end
end
local function broadcast(payload)
  local id = token()
  for _, target in ipairs(peers()) do
    if target.id ~= UnitGUID("player") and UI.IsAddonCompatible(target.name) then send_payload(payload, target.name, id) end
  end
end
function UI.PublishActorStatuses(book, force)
  local combat = sync()
  if not combat.active then return end
  local key = UI.ActorKey(book)
  if not key then return end
  local _, _, side = UI.StatusEntity(book)
  E.sync(book, combat, side)
  local encoded = E.encode_snapshot(book)
  local contextKey = encoded .. S.encode_fields({ book.statusContext and book.statusContext.distance or "", book.statusContext and tostring(book.statusContext.nonSight) or "" })
  if not force and sent[key] == contextKey then return false end
  sent[key], revision = contextKey, revision + 1
  local context = book.statusContext or {}
  local payload = S.encode_fields({ currentId, key, epoch, revision, encoded, context.distance or "", context.nonSight == true and "1" or context.nonSight == false and "0" or "" })
  if owner() then broadcast(payload)
  else
    local mj = UI.GetSpellMJ()
    if mj and UI.IsAddonCompatible(mj) then send_payload(payload, mj, token()) end
  end
  return true
end
function UI.SyncStatusHealth(book)
  local entity, index = UI.StatusEntity(book)
  if not entity then return false end
  local maximum = Core.Modifiers.maximum(entity, book, index and I.getState().profile_max_hit_points[index])
  if (tonumber(entity.hit_points) or 0) >= maximum then
    local changed = E.clear_blood(book)
    for key, record in pairs(Core.CombatEffects.records(book) or {}) do
      if record.dot and (record.dot.type == "saignement" or record.dot.type == "hemorragie")
          and Core.CombatEffects.remove(book, key, record) then changed = true end
    end
    return changed
  end
  local hemorrhage = E.records(book).hemorrhage
  if hemorrhage then hemorrhage.awaitingDamage = nil end
  return false
end
function UI.StatusOnHeal(book, amount)
  if not amount or amount <= 0 then return end
  if E.records(book).unconscious and UI.UpdateActorVitality then UI.UpdateActorVitality(book) end
  local woke = E.remove(book, "unconscious")
  local changed = UI.SyncStatusHealth(book)
  if woke and UI.GetCombatState().active then
    if book.combatVitality then book.combatVitality.wakeRound = UI.GetCombatState().round end
    UI.SetActorProne(book)
  end
  if woke or changed then UI.PublishActorStatuses(book); refresh(book) end
end
function UI.StatusSpellNature(spell)
  if spell and spell.damageType == "physical" then return "physical" end
  if spell and spell.damageType == "magic" then return "magic" end
  for _, tag in ipairs(spell and spell.damageTags or {}) do if D.family(tag) == "physique" then return "physical" end end
  return "magic"
end

-- Application et dissipation des états
function UI.ApplyStatusEffects(book, offer, entries, fromDot)
  local combat, applied = sync(), false
  local entity, _, side = UI.StatusEntity(book)
  if not entity then return false end
  for _, status in ipairs(entries or offer.action.statuses or {}) do
    local value = E.normalize(status)
    if value and not (not E.DEFS[value.id].beneficial and E.immune(book, value.nature, combat)) then
      local points = E.control_points(value) or fromDot and offer.action.dotStacks
      local tags = value.nature == "physical" and { "physique" } or offer.action.controlTags or { "magique" }
      if fromDot then tags = { fromDot } end
      if value.id == "bleeding" then tags = { "saignement" } elseif value.id == "hemorrhage" then tags = { "hemorragie", "saignement" } end
      if value.id == "prone" or value.id == "grapple" then
        local tactical = {}
        for key, data in pairs(offer) do tactical[key] = data end
        tactical.action = Core.SpellActions.normalize(offer.action)
        tactical.action.tactic, tactical.action.casterPhysicalRank = value.id, offer.casterPhysicalRank or offer.action.casterPhysicalRank or 1
        tactical.action.controlStacks, tactical.action.controlTags = points, { "physique" }
        if points and UI.ApplyTacticEffect(book, tactical) then
          applied = true
          if value.id == "grapple" and value.turns > 0 then
            local active = C.state(book, combat)
            if active and active.grapple then active.grapple.expiresRound = combat.round + value.turns end
          end
        end
      else
        local key = fromDot and ("dot:" .. fromDot .. (fromDot == "feu" and ":" .. value.nature or "")) or "state:" .. value.id
        if (E.DEFS[value.id].beneficial or UI.ApplyControlStacks(book, offer, key, tags, value.nature, points)) and E.apply(book, value, offer, combat, side) then
          applied = true
          if value.id == "hemorrhage" and offer.spellId == "compendium-hemorrhage" then
            -- L'hémorragie convertie peut commencer à plein PV et s'arrête après récupération.
            E.records(book).hemorrhage.awaitingDamage = true
          end
          if value.id == "titillated" then E.saved(book).movedRound = combat.round end
        end
      end
    end
  end
  if UI.SyncStatusHealth(book) then applied = true end
  if applied then
    if UI.IsActorUnconscious(book) and UI.CancelIncantationsTargeting then UI.CancelIncantationsTargeting(UI.ActorKey(book)) end
    UI.PublishActorStatuses(book)
    if UI.PublishActorConditions then UI.PublishActorConditions(book) end
    refresh(book)
    if UI.ShowRagePrompt then UI.ShowRagePrompt(book) end
  end
  return applied
end
function UI.ApplyStatusDot(book, offer)
  local dot = offer.action.dot
  if not dot then return nil end
  if dot.durabilityOnly then return nil end
  local id = dot.type == "saignement" and "bleeding" or dot.type == "hemorragie" and "hemorrhage"
    or dot.type == "feu" and (offer.sourceNature == "physical" and "burn_physical" or "burn_magic")
  if not id then return nil end
  return UI.ApplyStatusEffects(book, offer, { { id = id, nature = offer.sourceNature, turns = dot.turns } }, dot.type)
end
function UI.ApplyStatusDispel(book, offer)
  if not offer.action.dispel then return false end
  local saved = E.saved(book)
  local key = "dispel:" .. tostring(offer.id)
  if saved.seen[key] then return false end
  saved.seen[key] = true
  local removed = E.dispel(book, offer.action.dispelSchool or offer.sourceNature or "magic", offer.action.dispelCount, offer.action.dispel, sync())
  if removed > 0 then
    UI.PublishActorStatuses(book); UI.PublishActorConditions(book); refresh(book)
    I.l_print("status_dispelled", offer.spellName, removed)
  end
  return removed > 0
end
function UI.ApplyStatusAttack(book, id, hit)
  if E.on_attack(book, id, hit, sync()) then UI.PublishActorStatuses(book); refresh(book); return true end
end
function UI.CanActorDefend(book, kind)
  return not UI.IsActorUnconscious(book) and E.can_defend(book, kind, sync())
end
function UI.HasMovedThisTurn(book)
  local saved = E.saved(book)
  local combat = sync()
  return E.flags(book, combat).titillated ~= nil or saved and saved.movedRound == combat.round or book == S.get_list(I.getState()) and UI.movementState and UI.movementState.movedYards > 0 or false
end

-- États qui modifient un jet ou un déplacement
function UI.StatusRollContext(book, context)
  context = context or {}
  local saved = book and book.statusContext or {}
  if context.distance == nil then context.distance = saved.distance end
  if context.nonSight == nil then context.nonSight = saved.nonSight end
  local result = E.roll_context(book, sync(), context)
  if UI.IsActorUnconscious(book) and Core.Text.fold_accents(tostring(context.name or "")):lower():find("perception", 1, true) then result.zero = true end
  return result
end
function UI.StatusDistance(key)
  if type(UnitPosition) ~= "function" then return nil end
  local unit
  for _, target in ipairs(peers()) do if target.id == key then unit = UI.SpellGroupUnit(target.name); break end end
  if not unit and type(key) == "string" and key:match("^mob:") then
    local synced = owner() and I.getState().mj_mobs or (UI.GetSyncedMobState() or {}).mobs
    local mob = synced and synced[tonumber(key:match("%d+$"))]
    if mob and UnitName("target") == mob.name then unit = "target" end
  end
  if not unit then return nil end
  local x, y, _, map = UnitPosition("player")
  local a, b, _, other = UnitPosition(unit)
  if x and a and map == other then return math.sqrt((x - a)^2 + (y - b)^2) end
end
function UI.StatusSourcePosition(key)
  if type(UnitPosition) ~= "function" then return end
  local units = IsInRaid() and {} or { "player" }
  local prefix, count = IsInRaid() and "raid" or "party", IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
  for index = 1, count do units[#units + 1] = prefix .. index end
  for _, unit in ipairs(units) do
    if UnitGUID(unit) == key then
      local x, y, _, map = UnitPosition(unit)
      if x then return { x = x, y = y, map = map } end
    end
  end
  local id = type(key) == "string" and key:match("^mob:(%d+)$")
  if id then
    local mobs = owner() and I.getState().mj_mobs or (UI.GetSyncedMobState() or {}).mobs
    local mob = mobs and mobs[tonumber(id)]
    if mob and UnitName("target") == mob.name then
      local x, y, _, map = UnitPosition("target")
      if x then return { x = x, y = y, map = map } end
    end
  end
end
function UI.StatusMovementViolation(book, previous, current)
  if not previous or not current or previous.map ~= current.map then return false end
  local records = E.records(book)
  for _, id in ipairs({ "frightened", "terrified" }) do
    local state = records[id]
    local source = state and UI.StatusSourcePosition(state.sourceId)
    if source and source.map == current.map then
      local before = (previous.x - source.x)^2 + (previous.y - source.y)^2
      local after = (current.x - source.x)^2 + (current.y - source.y)^2
      if after + 0.04 < before then return true, "status_fear_move" end
    end
  end
  local flags, saved = E.flags(book, sync()), E.saved(book)
  if flags.enraged and saved.rageTarget then
    local source = UI.StatusSourcePosition(saved.rageTarget)
    if source and source.map == current.map then
      local before = (previous.x - source.x)^2 + (previous.y - source.y)^2
      local after = (current.x - source.x)^2 + (current.y - source.y)^2
      if after > before + 0.04 then return true, "status_rage_move" end
    end
  end
  return false
end
function UI.AdjustStatusTotal(book, total, context)
  local flags, roll = UI.ActorStatusFlags(book), UI.StatusRollContext(book, context)
  if roll.zero then return 0 end
  local value = total + roll.bonus
  if flags.underwater and (context.offensive or context.kind == "PHY_DEF" or context.kind == "MAG_DEF" or context.kind == "DODGE") then value = math.floor(value / 2) end
  return value
end
function UI.StatusAttackKind(request)
  if request and request.spell then return request.spell.damageType end
  local kind = request and request.attackType
  if kind == "ATK_PHY" then return "physical" elseif kind == "ATK_MAG" then return "magic" end
  local text = Core.Text.fold_accents(tostring(request and request.randName or "")):lower()
  if text:find("physique", 1, true) then return "physical" elseif text:find("magique", 1, true) then return "magic" end
end
function UI.StatusRequestActor(request, playerDefense)
  local id = request and request.casterMobId
  if id then return "mob:" .. id end
  if playerDefense and request and request.mobName and request.mobName ~= "" then
    local synced = owner() and I.getState().mj_mobs or (UI.GetSyncedMobState() or {}).mobs
    for key, mob in pairs(synced or {}) do if mob.name == request.mobName then return "mob:" .. (mob.id or key) end end
  end
  local unit = UI.SpellGroupUnit(request and (request.sender or request.attacker))
  return unit and UnitGUID(unit)
end
function UI.ModifyStatusResolution(res, request, playerDefense, attack, defense, critOff)
  local sourceKey = UI.StatusRequestActor(request, playerDefense)
  local source = sourceKey and UI.GetStatusTarget(sourceKey)
  local defender = playerDefense and res.defendingProfile or res.defendingMob
  defender = defender or (playerDefense and S.get_list(I.getState()))
  local targetKey = defender and UI.ActorKey(defender)
  local kind = UI.StatusAttackKind(request)
  local context = { name = request and request.randName, offensive = true, kind = kind == "physical" and "ATK_PHY" or "ATK_MAG", targetKey = targetKey }
  if source then
    attack = UI.AdjustStatusTotal(source, attack, context)
    if kind == "physical" and UI.ActorStatusFlags(source).disarmed then critOff = nil; res.statusNoCrit = true end
  end
  if defender then
    if request and UI.ActorStatusFlags(defender).feint then request.isBehindAttack = true end
    local tags = request and request.spell and request.spell.damageTags or request and request.randDamage and request.randDamage.tags or {}
    attack = attack + E.attack_bonus(defender, sync(), tags)
    defense = UI.AdjustStatusTotal(defender, defense, { name = res.defenderRandType, kind = res.defenderRandType, targetKey = sourceKey })
    if not UI.CanActorDefend(defender, res.defenderRandType) then defense = 0 end
  end
  return attack, defense, critOff
end
function UI.AutoZeroPlayerDefense(id)
  local request = UI.pendingPlayerDefenseRequests[id]
  if not request or request.defenseRolling or UI.pendingPlayerDefenseRequests[request.vigilanceCoveredBy] then return false end
  local vigilance = request.vigilance
  if vigilance and (vigilance.waiting or vigilance.total and vigilance.kind == "semi") then return false end
  local book = S.get_list(I.getState())
  for _, kind in ipairs({ "PHY_DEF", "MAG_DEF", "DODGE" }) do
    if not (kind == "DODGE" and (request.noDodgeAttack or vigilance and vigilance.total and vigilance.kind == "standard")
        or kind ~= "DODGE" and request.noDefenseAttack) and UI.CanActorDefend(book, kind) then return false end
  end
  local session = I.COMBAT_SESSION
  local res = Core.CombatSession.start_player_defense_resolution(session, id, I.getState(), "PHY_DEF", 1, 1, GetTime(), UnitName("player"), function(n) return Ambiguate(n, "short") end)
  res = res or UI.pendingPlayerResolutions[id]
  if not res then return false end
  res.defendingProfile, res.defenderMin, res.defenderMax = book, 0, 0
  res.defenderRoll = { roller = UnitName("player"), roll = 0, min = 0, max = 0, time = GetTime() }
  request.defenseRolling = true
  if UI.TryResolvePlayerDefense then UI.TryResolvePlayerDefense(id) end
  return true
end
function UI.AutoZeroMobDefense(id, mob)
  local request = UI.pendingMJRequests[id]
  if not request or not mob or request.statusAutoZero then return false end
  if UI.HasMobProtectionOptions and UI.HasMobProtectionOptions(request) then return false end
  if request.mobProtection and request.mobProtection.protection == "semi" then return false end
  for _, kind in ipairs({ "PHY_DEF", "MAG_DEF", "DODGE" }) do
    if not (kind == "DODGE" and (request.noDodgeAttack or request.mobProtection and request.mobProtection.protection == "standard")
        or kind ~= "DODGE" and request.noDefenseAttack) and UI.CanActorDefend(mob, kind) then return false end
  end
  request.statusAutoZero = true
  C_Timer.After(0, function()
    if UI.pendingMJRequests[id] ~= request then return end
    request.statusAutoZero = nil
    local res = Core.CombatSession.start_mj_resolution(I.COMBAT_SESSION, id, I.getState(), "PHY_DEF", 1, 1, GetTime(), UnitName("player"), function(n) return Ambiguate(n, "short") end)
    res = res or UI.pendingResolutions[id]
    if not res then return end
    res.defenderMin, res.defenderMax = 0, 0
    res.defenderRoll = { roller = UnitName("player"), roll = 0, min = 0, max = 0, time = GetTime() }
    UI.TryResolve(id)
  end)
  return true
end

-- Début de tour et immersion
function UI.TickStatusEffects(combat)
  if running then return false end
  running, E.combat = true, combat
  sync()
  local state, targets, changed = I.getState(), {}, false
  for index, book in pairs(state.profile_spells or {}) do targets[#targets + 1] = { book = book, side = "ally", index = index } end
  if owner() then for _, mob in pairs(state.mj_mobs or {}) do targets[#targets + 1] = { book = mob, side = "enemy" } end end
  for _, entry in ipairs(targets) do
    local book = entry.book
    local _, expired = E.sync(book, combat, entry.side)
    local healthChanged = UI.SyncStatusHealth(book)
    if expired or healthChanged then changed = true end
    local flags = E.flags(book, combat)
    if flags.wet and E.remove(book, "burn_physical") then changed = true end
    for _, record in ipairs(E.take_ticks(book, combat, entry.side)) do
      local maximum = record.id == "hemorrhage" and 2 or 1
      local roll = math.random(0, maximum)
      local amount = roll == maximum and 1 or 0
      local kind = record.id == "bleeding" and "saignement" or record.id == "hemorrhage" and "hemorragie" or "feu"
      local hit = { pierceArmor = true, pierceBarrier = true, statusNature = record.nature }
      local label = E.DEFS[record.id].name
      local entity, index = UI.StatusEntity(book)
      local name = index and state.profiles[index] or entity and entity.name or "?"
      local tickLabel = L("status_tick", name, label, maximum, roll, amount)
      if record.tickRound and record.tickRound < combat.round then tickLabel = L("status_tick_round", tickLabel, record.tickRound) end
      if UI.ApplyActorStatusDamage then UI.ApplyActorStatusDamage(book, tickLabel, amount, { kind }, hit)
      else I.l_print("status_tick", name, label, maximum, roll, amount) end
      changed = true
    end
    if UI.ShowRagePrompt then UI.ShowRagePrompt(book) end
    if UI.PublishActorStatuses(book) then changed = true end
  end
  running = false
  return changed
end

local submergedAt
function UI.SyncWaterStatus()
  if type(IsSubmerged) ~= "function" and type(IsSwimming) ~= "function" then return end
  local wet = type(IsSubmerged) == "function" and IsSubmerged() or type(IsSwimming) == "function" and IsSwimming()
  local book, combat = S.get_list(I.getState()), sync()
  if wet then
    submergedAt = submergedAt or GetTime()
    local changed = false
    if GetTime() - submergedAt >= 3 and not E.records(book).underwater then
      E.apply(book, { id = "underwater", nature = "physical", turns = 0 },
        { id = token(), sourceId = UnitGUID("player"), sender = L("status_water_source") }, combat, "ally")
      E.records(book).underwater.environment = true
      changed = true
    end
    local waterWet = E.records(book).wet
    if GetTime() - submergedAt >= 6 and (not waterWet or not waterWet.environment) then
      E.apply(book, { id = "wet", nature = "physical", turns = 0 },
        { id = token(), sourceId = UnitGUID("player"), sender = L("status_water_source") }, combat, "ally")
      E.records(book).wet.environment = true
      changed = true
    end
    if changed then UI.PublishActorStatuses(book); refresh(book) end
  else
    submergedAt = nil
    local state = E.records(book).underwater
    local waterWet = E.records(book).wet
    local changed = false
    if state and state.environment then
      E.remove(book, "underwater")
      changed = true
    end
    if waterWet and waterWet.environment then
      E.apply(book, { id = "wet", nature = "physical", turns = 1 },
        { id = token(), sourceId = UnitGUID("player"), sender = L("status_water_source") }, combat, "ally")
      changed = true
    end
    if changed then UI.PublishActorStatuses(book); refresh(book) end
  end
end
if C_Timer.NewTicker then C_Timer.NewTicker(1, UI.SyncWaterStatus) end
function UI.SyncStatuses(combat)
  if UI.ShowRagePrompt then UI.ShowRagePrompt(S.get_list(I.getState())) end
  combat = combat or sync()
  E.combat = combat
  UI.PublishActorStatuses(S.get_list(I.getState()))
  if owner() then for _, mob in pairs(I.getState().mj_mobs or {}) do UI.PublishActorStatuses(mob) end end
  if combat.active and sent.queryCombat ~= currentId then
    sent.queryCombat = currentId
    local packet = S.encode_fields({ "STATUS_QUERY", "1", currentId })
    if owner() then
      for _, member in ipairs(peers()) do if member.id ~= UnitGUID("player") and UI.IsAddonCompatible(member.name) then UI.SendSpellPacket(packet, member.name) end end
    else local mj = UI.GetSpellMJ(); if mj and UI.IsAddonCompatible(mj) then UI.SendSpellPacket(packet, mj) end end
  end
end
local function execute_op(book, id, op, value)
  if op == "attack" then UI.ApplyStatusAttack(book, id, value == "1"); return true end
  if op == "remove" and E.DEFS[value] then
    local removed = E.remove(book, value)
    UI.PublishActorStatuses(book); refresh(book); return removed
  end
  return false
end
function UI.NotifyStatusAttack(target, id, hit)
  local key = target.kind == "mob" and "mob:" .. target.id or target.id
  local book = local_book(key)
  if book then return UI.ApplyStatusAttack(book, id, hit) end
  if not owner() or target.kind ~= "player" or not UI.IsAddonCompatible(target.name) then return end
  local combat, opId = sync(), token()
  local job = { combatId = currentId, round = combat.round, side = combat.side, recipient = target.name }
  pending[opId] = job
  local packet = S.encode_fields({ "STATUS_OP", "1", opId, currentId, combat.round, combat.side, key, "attack", hit and "1" or "0" })
  local function send(attempt)
    if pending[opId] ~= job or not UI.SpellPhaseMatches(job) or attempt > 3 then return end
    UI.SendSpellPacket(packet, target.name); C_Timer.After(0.8, function() send(attempt + 1) end)
  end
  send(1)
end
function UI.HandleStatusMessage(message, channel, sender)
  if message:sub(1, 7) ~= "STATUS_" then return false end
  if UI.HandleRageMessage and UI.HandleRageMessage(message, channel, sender) then return true end
  if UI.HandleStatusRollMessage and UI.HandleStatusRollMessage(message, channel, sender) then return true end
  local combat = sync()
  local unit = UI.SpellGroupUnit(sender)
  if channel ~= "WHISPER" or #message > 255 or not unit or not combat.active then return true end
  if message:sub(1, 14) == "STATUS_SYNC|1|" then
    local batchId, part, count, chunk = message:match("^STATUS_SYNC|1|(s%d+%-%d+)|(%d+)|(%d+)|(.+)$")
    part, count = tonumber(part), tonumber(count)
    if not batchId or #batchId > 40 or not part or not count or count > 180 or part < 1 or part > count or #chunk > 166 then return true end
    local key = UnitGUID(unit) .. ":" .. batchId
    local batch = fragments[key]
    if not batch then
      local batches = 0
      for id, record in pairs(fragments) do
        if GetTime() - record.at > 20 then fragments[id] = nil else batches = batches + 1 end
      end
      if batches >= 64 then return true end
    end
    if not batch then batch = { parts = {}, count = count, total = 0, at = GetTime() }; fragments[key] = batch end
    if batch.count ~= count or batch.parts[part] then return true end
    batch.parts[part], batch.total = chunk, batch.total + 1
    if batch.total < count then return true end
    fragments[key] = nil
    local payload = table.concat(batch.parts)
    local f = S.decode_fields(payload)
    local stamp, rev = tonumber(f[3]), D.amount(f[4])
    if #f ~= 7 or f[1] ~= currentId or #f[2] > 80 or not stamp or stamp < 0 or stamp > 9007199254740991 or stamp ~= math.floor(stamp)
        or not rev or rev == 0 or (owner() and f[2] ~= UnitGUID(unit) or not owner() and not UI.IsSpellMJPeer(sender)) then return true end
    local distance = f[6] ~= "" and tonumber(f[6])
    if f[6] ~= "" and (not distance or distance < 0 or distance > 1000000) or not f[7]:match("^[01]?$") then return true end
    local saved = E.decode_snapshot(f[5])
    if not saved or f[2] == UnitGUID("player") then return true end
    local old = mirrors[f[2]]
    if old and (old.epoch > stamp or old.epoch == stamp and old.revision >= rev) then return true end
    saved.combatId = currentId
    mirrors[f[2]] = { saved = saved, epoch = stamp, revision = rev, payload = payload, context = { distance = distance, nonSight = f[7] == "1" and true or nil } }
    if owner() then broadcast(payload) end
    refresh()
    return true
  end
  local f = S.decode_fields(message)
  if f[2] ~= "1" then return true end
  if f[1] == "STATUS_QUERY" then
    if #f ~= 3 or f[3] ~= currentId then return true end
    if owner() then
      UI.PublishActorStatuses(S.get_list(I.getState()), true)
      for _, mob in pairs(I.getState().mj_mobs) do UI.PublishActorStatuses(mob, true) end
      for _, record in pairs(mirrors) do send_payload(record.payload, sender, token()) end
    elseif UI.IsSpellMJPeer(sender) then UI.PublishActorStatuses(S.get_list(I.getState()), true) end
  elseif f[1] == "STATUS_OP" then
    local phase = { combatId = f[4], round = tonumber(f[5]), side = f[6] }
    if #f ~= 9 or not f[3]:match("^s%d+%-%d+$") or #f[3] > 40 or not UI.IsSpellMJPeer(sender) or not UI.SpellPhaseMatches(phase)
        or f[7] ~= UnitGUID("player") or f[8] ~= "attack" or not f[9]:match("^[01]$") then return true end
    if not receipts[f[3]] then receipts[f[3]] = execute_op(S.get_list(I.getState()), f[3], f[8], f[9]) and "1" or "0" end
    UI.SendSpellPacket(S.encode_fields({ "STATUS_ACK", "1", f[3], currentId, receipts[f[3]] }), sender)
  elseif f[1] == "STATUS_ACK" then
    if #f == 5 and f[4] == currentId and owner() and pending[f[3]] and UI.SpellSamePlayer(sender, pending[f[3]].recipient) then pending[f[3]] = nil end
  end
  return true
end

