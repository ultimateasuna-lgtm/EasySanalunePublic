local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, D = UI._internals, Core.Spells, Core.Damage
local L = _G.EasySanaluneLocale.get
local combatId, serial, damageQuery
local damageLedger = {}
local tracked, pending, received, randRequests = {}, {}, {}, {}
local armorLabels = { nue = "nue", legere = "light", intermediaire = "medium", lourde = "heavy", special = "special" }

local function sync_combat()
  local combat = UI.GetCombatState()
  local current = combat.active and tostring(combat.combatId or "")
  if current == "" then current = false end
  if combatId ~= current then
    combatId = current
    damageLedger, damageQuery = {}, nil
    tracked, pending, received, randRequests = {}, {}, {}, {}
  end
  return combatId
end

function UI.TrackDamageCast(id, mj, label, profileList, sourceNature)
  if sync_combat() then
    tracked[id] = { mj = mj, label = label, profileList = profileList or S.get_list(I.getState()), sourceNature = sourceNature }
  end
end

function UI.GetTrackedDamageProfile(id, mj)
  local trackedCast = sync_combat() and tracked[id]
  if trackedCast and UI.SpellSamePlayer(trackedCast.mj, mj) then return trackedCast.profileList end
end

local function capture_survival(result, entity, book)
  local snapshot = Core.get_survival_snapshot(entity, book)
  result.hpRemaining, result.hpMaximum = snapshot.hit_points, Core.Modifiers.maximum(entity, book)
  result.currentArmor = snapshot.armor_type
  result.durabilityRemaining, result.durabilityMaximum = snapshot.durability_current or 0, snapshot.durability_max or 0
  result.durabilityInfinite = snapshot.durability_infinite
  result.unconsciousAt = Core.Modifiers.threshold(entity, book)
end

local function report(label, target, amount, result, notifyMJ, combined)
  local text = L("damage_result", label, target, amount, result.rd, result.rdb, result.rda, result.rdaCrit,
    result.hp, result.durability, result.barrier)
  if result.components then text = text .. " · " .. D.components_text(result.components) end
  if result.hpMaximum then
    local armor = armorLabels[result.currentArmor]
    local durability = result.durabilityInfinite and L("damage_durability_infinite")
      or tostring(result.durabilityRemaining) .. "/" .. tostring(result.durabilityMaximum)
    text = text .. " · " .. L("damage_remaining", tostring(result.hpRemaining), tostring(result.hpMaximum), durability, L("ui_armor_type_" .. armor))
  else text = text .. " · " .. L("damage_health_remaining", tostring(result.hpRemaining)) end
  if result.becameUnconscious then
    text = text .. " · " .. L("combat_unconscious_alert", target, tostring(result.hpRemaining), tostring(result.hpMaximum), tostring(result.unconsciousAt))
  end
  if combined then UI.AddCombatReport(combined, text, "damage")
  elseif UI.ReportCombatEvent then UI.ReportCombatEvent(text, "damage", target, notifyMJ)
  else
    text = I.escape_chat_message(text)
    I.l_print("mj_resolution_text", text)
    I.record_action_history({ kind = "damage", target = target, resultText = text })
    if UI.RefreshCharacterDamageHistory then UI.RefreshCharacterDamageHistory() end
  end
end

function UI.ApplyMobDamage(mob, label, amount, tags, hit, criticalDamage, combined)
  mob.damage_defenses = D.defenses(mob.damage_defenses)
  Core.get_mob_original_armor(mob)
  local beforeHP = mob.hit_points
  local previousContext = UI.damageNotificationContext
  if combined then UI.damageNotificationContext = {} end
  local result = D.apply(mob, mob.damage_defenses, amount, tags, hit, criticalDamage, mob)
  if UI.UpdateActorVitality then UI.UpdateActorVitality(mob, beforeHP) end
  if combined then result.becameUnconscious = UI.damageNotificationContext.becameUnconscious end
  UI.damageNotificationContext = previousContext
  capture_survival(result, mob, mob)
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  report(label, mob.name, amount, result, false, combined)
  if UI.RefreshMobDamage then UI.RefreshMobDamage(mob) end
  return result
end

local function apply_player_damage(record, amount, tags, hit, criticalDamage)
  local state, index = I.getState(), nil
  for at in ipairs(state.profiles) do
    if state.profile_spells[at] == record.profileList then index = at; break end
  end
  if not index then return nil end
  local active = index == state.profile_index
  local entity = active and state or {}
  if not active then
    for _, field in ipairs(D.SURVIVAL_FIELDS) do entity[field] = state["profile_" .. field][index] end
  end
  local defenses = D.defenses(record.profileList.damageDefenses)
  local original = Core.get_original_armor(state, index)
  if not active then entity.originalPlayerArmor = original end
  local hadPenalty = Core.has_heavy_armor_penalty(entity)
  local beforeHP = entity.hit_points
  local previousContext = UI.damageNotificationContext
  if record.quietUnconscious then UI.damageNotificationContext = {} end
  local result = D.apply(entity, defenses, amount, tags, hit, criticalDamage, record.profileList)
  record.profileList.damageDefenses = defenses
  if sync_combat() then
    damageLedger.hp = (damageLedger.hp or 0) + result.hp
    damageLedger.durability = (damageLedger.durability or 0) + result.durability
    damageLedger.barrier = (damageLedger.barrier or 0) + result.barrier
    if result.armorType ~= entity.armor_type then damageLedger.fromArmor = damageLedger.fromArmor or result.armorType end
    damageLedger.armor, damageLedger.current, damageLedger.maximum = entity.armor_type, entity.durability_current, entity.durability_max
  end
  for _, field in ipairs(D.SURVIVAL_FIELDS) do state["profile_" .. field][index] = entity[field] end
  if UI.UpdateActorVitality then UI.UpdateActorVitality(record.profileList, beforeHP) end
  _G.EASY_SANALUNE_SAVED_STATE = state
  if active then
    if UI.RefreshCharacterDamage then UI.RefreshCharacterDamage() end
    if UI.RefreshLocalBarrier then UI.RefreshLocalBarrier() end
    if hadPenalty ~= Core.has_heavy_armor_penalty(entity) and UI.activeModule == "Rands" and UI.REFRESH then UI.REFRESH() end
  end
  if result.barrier > 0 and UI.activeModule == "Buffs" and UI.Buffs.RefreshList then UI.Buffs.RefreshList() end
  if UI.RecordResourceDamage then UI.RecordResourceDamage(record.profileList, amount, result) end
  if record.quietUnconscious then result.becameUnconscious = UI.damageNotificationContext.becameUnconscious end
  UI.damageNotificationContext = previousContext
  capture_survival(result, entity, record.profileList)
  if active and UI.PlayPlayerDamageVisuals then UI.PlayPlayerDamageVisuals(record.profileList, result) end
  return result, state.profiles[index]
end

function UI.ApplyActorStatusDamage(book, label, amount, tags, hit)
  for _, mob in pairs(I.getState().mj_mobs or {}) do if mob == book then return UI.ApplyMobDamage(mob, label, amount, tags, hit, 0) end end
  local result, profile = apply_player_damage({ profileList = book }, amount, tags, hit, 0)
  if result then report(label, profile, amount, result, true) end
  return result
end

local function is_combat_mj()
  return I.getState().mj_enabled and UI.SpellSamePlayer(UI.GetCombatState().startedBy, UnitName("player"))
end

local function recovered_points(health, maximum, amount)
  return math.min(amount, math.max(0, maximum - health))
end

function UI.ApplyMobHealing(mob, amount)
  local maximum = Core.Modifiers.maximum(mob, mob)
  local gained = recovered_points(mob.hit_points, maximum, amount)
  if gained > 0 then
    local beforeHP = mob.hit_points
    mob.hit_points = mob.hit_points + gained
    if UI.StatusOnHeal then UI.StatusOnHeal(mob, amount) end
    if UI.UpdateActorVitality then UI.UpdateActorVitality(mob, beforeHP) end
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
    if UI.RefreshMobDamage then UI.RefreshMobDamage(mob) end
  end
  if UI.StatusOnHeal then UI.StatusOnHeal(mob, amount) end
  return gained, mob.hit_points, maximum
end

local function apply_player_healing(state, index, amount)
  local active = index == state.profile_index
  local health = tonumber(active and state.hit_points or state.profile_hit_points[index]) or I.DEFAULT_HIT_POINTS or 5
  local maximum = Core.Modifiers.maximum({ hit_points = health }, S.get_list(state, index), state.profile_max_hit_points[index])
  local gained = recovered_points(health, maximum, amount)
  if gained > 0 then
    local beforeHP = health
    health = health + gained
    state.profile_hit_points[index] = health
    if active then
      state.hit_points = health
      if UI.RefreshCharacterDamage then UI.RefreshCharacterDamage() end
    end
    if UI.UpdateActorVitality then UI.UpdateActorVitality(state.profile_spells[index], beforeHP) end
    if active and UI.SyncPlayerDamageVisuals then UI.SyncPlayerDamageVisuals() end
  end
  if UI.StatusOnHeal then UI.StatusOnHeal(state.profile_spells[index], amount) end
  return gained, health, maximum
end

function UI.ApplyPlayerHealing(book, amount)
  local state = I.getState()
  for index, profile in ipairs(state.profile_spells) do
    if profile == book then
      local gained, health, maximum = apply_player_healing(state, index, amount)
      _G.EASY_SANALUNE_SAVED_STATE = state
      return gained, health, maximum
    end
  end
end

local function report_periodic_heal(tick, name, minAmount, maxAmount, roll, healed, health, maximum)
  local message = tick.peaceful
    and L("spell_hot_peaceful_tick", tick.record.title, name, minAmount, maxAmount, roll, healed, tostring(health), tostring(maximum))
    or L("spell_hot_tick", tick.record.title, name, tick.round, minAmount, maxAmount, roll, healed, tostring(health), tostring(maximum))
  if UI.ReportCombatEvent then UI.ReportCombatEvent(message, "spell_effect", name, true)
  else
    message = I.escape_chat_message(message)
    I.l_print("mj_resolution_text", message)
    I.record_action_history({ kind = "spell_effect", target = name, resultText = message })
  end
end

function UI.TickPeriodicSpellEffects(combat)
  local state, eligible = I.getState(), {}
  local owner = combat.active and is_combat_mj()
  for index, profile in ipairs(state.profile_spells) do eligible[profile] = index end
  if owner then for _, mob in pairs(state.mj_mobs) do eligible[mob] = true end end
  local due = Core.CombatEffects.take_due_periodic(combat, eligible)
  if #due == 0 then return end
  local reportTo
  for _, tick in ipairs(due) do
    local record, target, kind = tick.record, tick.target, tick.kind
    local effect, index = record[kind], eligible[target]
    local mob = index == true
    local roll = math.random(effect.minAmount, effect.maxAmount)
    local amount = roll
    if kind == "dot" and (effect.type == "saignement" or effect.type == "hemorragie") then
      amount = roll == effect.maxAmount and 1 or 0
    end
    if kind == "dot" then
      local periodicHit = { pierceArmor = true, pierceBarrier = effect.type ~= "feu", bypassBarrier = true,
        durabilityOnly = effect.durabilityOnly, statusNature = record.nature }
      local label = L("spell_dot_tick", record.title, UI.DotTypeLabel(effect.type), tick.round, effect.minAmount, effect.maxAmount, roll)
      if effect.durabilityOnly then label = label .. " - " .. L("spell_dot_durability_only") end
      if mob then
        local result = UI.ApplyMobDamage(target, label, amount, { effect.type }, periodicHit, 0)
        if record.resourceSource and UI.SendResourceAttackResult then
          UI.SendResourceAttackResult(record.resourceSource, false, false, result, tostring(record.offerId) .. ":" .. tick.round)
        end
      else
        local result, profile = apply_player_damage({ profileList = target }, amount, { effect.type }, periodicHit, 0)
        if result then report(label, profile, amount, result, true) end
      end
    elseif mob then
      local healed, health, maximum = UI.ApplyMobHealing(target, amount)
      report_periodic_heal(tick, target.name, effect.minAmount, effect.maxAmount, amount, healed, health, maximum)
    else
      local healed, health, maximum = apply_player_healing(state, index, amount)
      report_periodic_heal(tick, state.profiles[index], effect.minAmount, effect.maxAmount, amount, healed, health, maximum)
    end
    if index == state.profile_index then reportTo = record.reportTo or reportTo end
  end
  _G.EASY_SANALUNE_SAVED_STATE = state
  if reportTo and not owner and UI.IsSpellMJPeer(reportTo) then UI.SendPlayerSurvivalSync(reportTo) end
  return true
end

-- Chaque joueur comptabilise ses pertes effectives, y compris les dégâts périodiques et ceux qu’il s’inflige.
-- Les bilans sont recueillis par chuchotement. Seul le joueur qui les demande les voit.
local function finish_damage_report(query)
  if damageQuery ~= query or sync_combat() ~= query.combatId then return end
  damageQuery = nil
  local lines, missing = {}, {}
  for guid, member in pairs(query.members) do
    local data = query.results[guid]
    if not data then
      missing[#missing + 1] = member.name
    elseif data.hp > 0 or data.durability > 0 or data.barrier > 0 then
      local text = L("damage_report_line", member.name, data.hp, data.durability,
        data.barrier > 0 and L("damage_report_barrier", data.barrier) or "")
      if data.fromArmor ~= "" and data.armor ~= "" then
        local change = L("damage_report_armor_changed",
          L("ui_armor_type_" .. armorLabels[data.fromArmor]), L("ui_armor_type_" .. armorLabels[data.armor]))
        text = text .. " " .. L("damage_report_durability", change, data.current, data.maximum)
      end
      lines[#lines + 1] = text
    end
  end
  table.sort(lines)
  I.l_print("mj_resolution_text", L("damage_report_title"))
  if #lines == 0 and #missing == 0 then I.l_print("mj_resolution_text", L("damage_report_empty")) end
  for _, line in ipairs(lines) do I.l_print("mj_resolution_text", I.escape_chat_message(line)) end
  if #missing > 0 then
    table.sort(missing)
    I.l_print("mj_resolution_text", I.escape_chat_message(L("damage_report_missing", table.concat(missing, ", "))))
  end
end

function UI.RequestCombatDamageReport()
  local current = sync_combat()
  if not current then I.l_print("spell_combat_required"); return false end
  if not IsInGroup() then I.l_print("mj_group_required"); return false end
  if damageQuery then I.l_print("damage_report_busy"); return false end
  serial = (serial or 0) + 1
  local query = { id = "dr" .. tostring(GetServerTime()) .. "-" .. serial, combatId = current,
    members = {}, results = {}, remaining = 0 }
  local units = IsInRaid() and {} or { "player" }
  local prefix, count = IsInRaid() and "raid" or "party", IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
  for index = 1, count do units[#units + 1] = prefix .. index end
  for _, unit in ipairs(units) do
    local name, realm = UnitFullName(unit)
    local guid = UnitGUID(unit)
    if name and guid and UnitIsConnected(unit) and not query.members[guid] then
      local full = realm and realm ~= "" and name .. "-" .. realm or name
      query.members[guid] = { name = full }
      query.remaining = query.remaining + 1
    end
  end
  if query.remaining == 0 then return false end
  damageQuery = query
  local packet = S.encode_fields({ "DAMAGE_REPORT_QUERY", "1", query.id, current })
  local function collect()
    if damageQuery ~= query or sync_combat() ~= current then return end
    for guid, member in pairs(query.members) do
      if not query.results[guid] then UI.SendSpellPacket(packet, member.name) end
    end
  end
  collect()
  C_Timer.After(0.8, collect)
  C_Timer.After(1.6, collect)
  C_Timer.After(3, function() finish_damage_report(query) end)
  return true
end

function UI.HandleCombatDamageReportMessage(message, channel, sender)
  local kind = message:match("^([^|]+)|")
  if kind ~= "DAMAGE_REPORT_QUERY" and kind ~= "DAMAGE_REPORT_DATA" then return false end
  if channel ~= "WHISPER" or #message > 255 or not sync_combat() then return true end
  local f, unit = S.decode_fields(message), UI.SpellGroupUnit(sender)
  if not unit or f[2] ~= "1" or not f[3] or #f[3] > 40 or not f[3]:match("^dr%d+%-%d+$") or f[4] ~= combatId then return true end
  if kind == "DAMAGE_REPORT_QUERY" then
    if #f ~= 4 then return true end
    local record = damageLedger
    UI.SendSpellPacket(S.encode_fields({ "DAMAGE_REPORT_DATA", "1", f[3], combatId,
      record.hp or 0, record.durability or 0, record.barrier or 0, record.fromArmor or "", record.armor or "",
      record.current or 0, record.maximum or 0 }), sender)
    return true
  end
  local query, guid = damageQuery, UnitGUID(unit)
  if #f ~= 11 or not query or query.id ~= f[3] or not query.members[guid] or query.results[guid] then return true end
  local data = {}
  for index, key in ipairs({ "hp", "durability", "barrier" }) do
    local raw = f[index + 4]
    local value = tonumber(raw)
    if not raw:match("^%d+$") or not value or value > 1000000000000 then return true end
    data[key] = value
  end
  data.fromArmor, data.armor = f[8], f[9]
  if data.fromArmor ~= "" and not armorLabels[data.fromArmor] or data.armor ~= "" and not armorLabels[data.armor] then return true end
  data.current, data.maximum = D.amount(f[10]), D.amount(f[11])
  if not data.current or not data.maximum or data.current > data.maximum then return true end
  query.results[guid], query.remaining = data, query.remaining - 1
  if query.remaining == 0 then finish_damage_report(query) end
  return true
end

function UI.RegisterRandDamageRequest(id)
  if not sync_combat() or not is_combat_mj() or randRequests[id] then return nil end
  randRequests[id] = true
  return combatId
end

function UI.SendPlayerDamage(recordId, target, label, amount, tags, hit, criticalDamage, onSettled, combined)
  if not sync_combat() or not is_combat_mj() then return false end
  local unit = UI.SpellGroupUnit(target)
  if not unit then I.l_print("damage_unconfirmed", I.escape_chat_message(target)); return false end
  serial = (serial or 0) + 1
  local id = "d" .. tostring(GetServerTime()) .. "-" .. tostring(serial)
  if not UI.IsAddonCompatible(target) then I.l_print("addon_update_required"); return false end
  local version = hit.components and "7" or "6"
  local fields = { "DAMAGE_APPLY", version, id, combatId, recordId, amount, D.encode_tags(tags),
    hit.pierceArmor and "1" or "0", hit.pierceBarrier and "1" or "0" }
  if version ~= "1" then fields[#fields + 1] = criticalDamage or 0 end
  if version == "3" or version == "4" or version == "5" or version == "6" or version == "7" then fields[#fields + 1], fields[#fields + 2] = hit.durability or 0, hit.barrier or 0 end
  if version == "7" then fields[#fields + 1] = D.encode_components(hit.components) end
  local packet = S.encode_fields(fields)
  if #packet > 255 then I.l_print("damage_unconfirmed", I.escape_chat_message(target)); return false end
  local job = { combatId = combatId, guid = UnitGUID(unit), label = label, amount = amount, version = version,
    durability = hit.durability or 0, barrier = hit.barrier or 0, onSettled = onSettled, combined = combined, components = hit.components }
  if combined then UI.HoldCombatReport(combined) end
  pending[id] = job
  local function attempt(number)
    if sync_combat() ~= job.combatId or pending[id] ~= job then return end
    if number > 3 then
      pending[id] = nil
      I.l_print("damage_unconfirmed", I.escape_chat_message(target))
      if job.onSettled then job.onSettled() end
      if combined then UI.AddCombatReport(combined, L("damage_unconfirmed", target)); UI.CompleteCombatReport(combined) end
      return
    end
    UI.SendSpellPacket(packet, target)
    C_Timer.After(1.5, function() attempt(number + 1) end)
  end
  attempt(1)
  return true
end

function UI.HandleDamageMessage(message, channel, sender)
  if UI.HandleCombatDamageReportMessage(message, channel, sender) then return true end
  local kind = message:match("^([^|]+)|")
  if kind ~= "DAMAGE_APPLY" and kind ~= "DAMAGE_ACK" then return false end
  if channel ~= "WHISPER" or #message > 255 or not sync_combat() then return true end
  local fields = S.decode_fields(message)
  local id = fields[3]
  local version = fields[2]
  if version ~= "1" and version ~= "2" and version ~= "3" and version ~= "4" and version ~= "5" and version ~= "6" and version ~= "7" or not id or #id > 40 or not id:match("^d%d+%-%d+$") then return true end
  local extended = version ~= "1"
  local modern = version == "6" or version == "7"
  local signed = version == "4" or version == "5" or modern
  local survival = version == "5" or modern
  if kind == "DAMAGE_ACK" then
    local job, unit = pending[id], UI.SpellGroupUnit(sender)
    if #fields ~= (modern and 18 or survival and 16 or extended and 11 or 10) or not job or job.version ~= version or not unit or UnitGUID(unit) ~= job.guid then return true end
    local result, keys = {}, { "hp", "durability", "barrier", "rd", "rda", "rdb" }
    for index, key in ipairs(keys) do
      local value = tonumber(fields[index + 3])
      local maximum = job.amount * (modern and 1000001 or 1) + (job[key] or 0) + (signed and key ~= "rd" and 1000000 or 0)
      local minimum = signed and key == "rd" and -(modern and job.amount * 1000000 or 1000000) or 0
      if not value or value < minimum or value > maximum or value ~= math.floor(value) then return true end
      result[key] = value
    end
    result.rdaCrit = 0
    if extended then
      local absorbed = tonumber(fields[11])
      if not absorbed or absorbed < 0 or absorbed ~= math.floor(absorbed) or absorbed > job.amount * (modern and 1000001 or 1) then return true end
      result.rdaCrit = absorbed
    end
    result.hpRemaining = tonumber(fields[10])
    if not result.hpRemaining or result.hpRemaining < (signed and -1000000 or -2) or result.hpRemaining == math.huge
        or result.hpRemaining ~= math.floor(result.hpRemaining) then return true end
    if survival then
      result.hpMaximum = D.amount(fields[12])
      result.currentArmor = fields[13]
      result.durabilityRemaining, result.durabilityMaximum = D.amount(fields[14]), D.amount(fields[15])
      if not result.hpMaximum or result.hpMaximum < 1 or not armorLabels[result.currentArmor]
          or not result.durabilityRemaining or not result.durabilityMaximum or result.durabilityRemaining > result.durabilityMaximum
          or not fields[16]:match("^[01]$") then return true end
      result.durabilityInfinite = fields[16] == "1"
    end
    if modern then
      result.unconsciousAt = D.reduction(fields[17])
      if not result.unconsciousAt or not fields[18]:match("^[01]$") then return true end
      result.becameUnconscious = fields[18] == "1"
    end
    pending[id] = nil
    result.components = job.components
    report(job.label, sender, job.amount, result, false, job.combined)
    if job.onSettled then job.onSettled() end
    if job.combined then UI.CompleteCombatReport(job.combined) end
    return true
  end
  local fieldCount = version == "7" and 13 or (version == "3" or signed) and 12 or extended and 10 or 9
  if #fields ~= fieldCount or fields[4] ~= combatId or not UI.SpellSamePlayer(sender, UI.GetCombatState().startedBy) then return true end
  if received[id] then UI.SendSpellPacket(received[id], sender); return true end
  local record = tracked[fields[5]] or UI.GetSpellDamageTarget(fields[5])
  local amount, tags = D.amount(fields[6]), D.decode_tags(fields[7])
  if not record or not UI.SpellSamePlayer(record.mj, sender) or not amount or not tags or #tags == 0
      or not fields[8]:match("^[01]$") or not fields[9]:match("^[01]$") then return true end
  local criticalDamage = extended and D.amount(fields[10])
  if extended and (not criticalDamage or criticalDamage > amount) then return true end
  local pierce = { pierceArmor = fields[8] == "1", pierceBarrier = fields[9] == "1", statusNature = record.sourceNature }
  if version == "3" or signed then
    pierce.durability, pierce.barrier = D.amount(fields[11]), D.amount(fields[12])
    if not pierce.durability or not pierce.barrier then return true end
  end
  if version == "7" then
    local components, total = D.decode_components(fields[13])
    if not components or total ~= amount or components[1].critical + components[2].critical ~= criticalDamage then return true end
    pierce.components = components
  end
  if amount == 0 and not D.has_protection_hit(pierce) then return true end
  local damageRecord = { profileList = record.profileList, quietUnconscious = modern }
  local result, profile = apply_player_damage(damageRecord, amount, tags, pierce, criticalDamage)
  if not result then return true end
  local ackFields = { "DAMAGE_ACK", version, id, result.hp, result.durability, result.barrier,
    result.rd, result.rda, result.rdb, result.hpRemaining }
  if extended then ackFields[#ackFields + 1] = result.rdaCrit end
  if survival then
    for _, value in ipairs({ result.hpMaximum, result.currentArmor, result.durabilityRemaining, result.durabilityMaximum,
      result.durabilityInfinite and "1" or "0" }) do ackFields[#ackFields + 1] = value end
  end
  if modern then ackFields[#ackFields + 1], ackFields[#ackFields + 2] = result.unconsciousAt, result.becameUnconscious and "1" or "0" end
  local ack = S.encode_fields(ackFields)
  received[id] = ack
  if not is_combat_mj() then report(record.label, profile, amount, result) end
  UI.SendSpellPacket(ack, sender)
  if record.profileList == S.get_list(I.getState()) and not is_combat_mj() then UI.SendPlayerSurvivalSync(sender) end
  return true
end

function UI.ResolveRandDamage(request, resolution, hit, critCount, defCritCount)
  if not request or not sync_combat() or not is_combat_mj() then return end
  local function apply(source)
    if source.spell then return end
    local config, result = source.randDamage
    if config and source.damageCombatId == combatId then
      local outcome = S.classify(hit, critCount, defCritCount, config.outcomes.double_critical_success ~= nil)
      local baseline
      if outcome == "critical_failure" then baseline = config.outcomes.failure or {}
      elseif outcome == "critical_success" or outcome == "double_critical_success" then baseline = config.outcomes.success or {} end
      local damage = D.hit_result(config.outcomes[outcome], baseline)
      if damage then
        local redirect = hit and resolution.vigilanceTarget
        local mob = redirect and resolution.vigilanceMob or resolution.defendingMob
        local mobId = redirect and tonumber(redirect.id) or resolution.defendingMobId
        if redirect then D.double_vigilance_damage(damage) end
        if D.has_target_hit(damage) then
          if mob and I.getState().mj_mobs[mobId] == mob then
            local function settle(converted)
              if sync_combat() ~= source.damageCombatId or I.getState().mj_mobs[mobId] ~= mob then return end
              if not converted then result = UI.ApplyMobDamage(mob, source.randName, damage.target, config.tags, damage, damage.targetCritical) end
              if UI.SendResourceAttackResult then UI.SendResourceAttackResult(source, hit, hit and critCount > 0, result) end
            end
            local target = { kind = "mob", id = tostring(mobId), name = mob.name }
            local physical = false
            for _, tag in ipairs(config.tags or {}) do if D.family(tag) == "physique" then physical = true end end
            local function after_escape(converted)
              if converted then settle(true); return end
              if not (hit and damage.target > 0 and UI.OfferInterruptConversion(target, source, damage.target, source.randName, settle)) then settle(false) end
            end
            if hit and physical and UI.OfferEscapeConversion and UI.OfferEscapeConversion(target, source, after_escape) then
              source.interruptResourceAwaiting = true
            elseif hit and damage.target > 0 and UI.OfferInterruptConversion(target, source, damage.target, source.randName, settle) then
              source.interruptResourceAwaiting = true
            else result = UI.ApplyMobDamage(mob, source.randName, damage.target, config.tags, damage, damage.targetCritical) end
          else I.l_print("spell_target_changed") end
        end
        if damage.self > 0 then
          UI.SendPlayerDamage(source.requestId or source.id, source.sender, source.randName, damage.self, config.tags,
            { pierceArmor = damage.pierceArmor, pierceBarrier = damage.pierceBarrier }, damage.selfCritical)
        end
      end
    end
    if UI.SendResourceAttackResult and not source.interruptResourceAwaiting then UI.SendResourceAttackResult(source, hit, hit and critCount > 0, result) end
  end
  -- Un même jet opposé tranche le combo. Chaque rand conserve ses propres dégâts et étiquettes.
  local ancestors = request.comboAncestors or {}
  for index = #ancestors, 1, -1 do
    local source = ancestors[index]
    if source.usedInResolution then apply(source) end
  end
  apply(request)
end
