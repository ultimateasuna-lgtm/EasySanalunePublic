-- Gains, dépenses et régénération des ressources lors des actions et des changements de tour.

local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, R, S, D = UI._internals, Core.Resources, Core.Spells, Core.Damage
local L = _G.EasySanaluneLocale.get
local combatId, lastRound, serial = nil, nil, 0
local attacks, pending, received, sent, defenses = {}, {}, {}, {}, {}

local function sync(combat)
  local id = combat.active and tostring(combat.combatId or "") or nil
  if id == "" then id = nil end
  if combatId ~= id then
    combatId, attacks, pending, received, sent, defenses = id, {}, {}, {}, {}, {}
  end
  return id
end

local function is_profile_book(book)
  for _, list in ipairs(I.getState().profile_spells) do
    if list == book then return true end
  end
  return false
end

function UI.ResourceChanged(book)
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  if book ~= S.get_list(I.getState()) then return end
  if UI.RefreshSpellModifiers then UI.RefreshSpellModifiers() end
  if UI.RefreshResourceUI then UI.RefreshResourceUI() end
  if UI.Spells and UI.Spells.Refresh then UI.Spells.Refresh() end
end

function UI.PurchaseResourceBuff(resource, spend)
  local state, combat = I.getState(), UI.GetCombatState()
  local book = S.get_list(state)
  local buff, reason = R.purchase(book, resource, spend, combat)
  if not buff then I.l_print(reason); return false, reason end
  UI.ResourceChanged(book)
  local description = UI.ResourcePerkText and UI.ResourcePerkText(buff.kind, buff.value) or buff.kind
  local text = L("resource_spend_applied", resource.name, spend.cost, description)
  if UI.ReportCombatEvent then UI.ReportCombatEvent(text, "spell_effect", state.profiles[state.profile_index], true)
  else I.l_print("mj_resolution_text", I.escape_chat_message(text)) end
  if UI.SendPlayerSurvivalSync and UI.IsSpellMJPeer(combat.startedBy) then UI.SendPlayerSurvivalSync(combat.startedBy, true) end
  return true
end

function UI.RemoveResourceBuff(key)
  local state = I.getState()
  local book = S.get_list(state)
  if not book.resourceBuffs or not book.resourceBuffs[key] then return false end
  book.resourceBuffs[key] = nil
  UI.ResourceChanged(book)
  return true
end

local function regenerate(book, combat, mob)
  local state = I.getState()
  local previous = book.resourceRegeneration
  if previous and previous.combatId == combatId and previous.round >= combat.round then return end
  local first = previous and previous.combatId == combatId and previous.round + 1 or combat.round
  -- Enregistrer le tour avant le soin pour éviter de le répéter après une actualisation ou un rechargement.
  book.resourceRegeneration = { combatId = combatId, round = combat.round }
  _G.EASY_SANALUNE_SAVED_STATE = state
  local attempted = false
  for round = first, combat.round do
    local gains = R.regeneration(book)
    if not mob and Core.LevelPassives and Core.LevelPassives.regeneration_tick(book, combatId) then
      gains[#gains + 1] = { title = L("level_passive_regeneration"), amount = 1 }
    end
    for _, gain in ipairs(gains) do
      attempted = true
      local healed, health, maximum
      if mob then healed, health, maximum = UI.ApplyMobHealing(book, gain.amount)
      else healed, health, maximum = UI.ApplyPlayerHealing(book, gain.amount) end
      if healed then
        local name = mob and book.name or state.profiles[state.profile_index]
        local text = L("resource_regeneration_tick", gain.title or gain.resource.name, name, round, healed, tostring(health), tostring(maximum))
        if UI.ReportCombatEvent then UI.ReportCombatEvent(text, "spell_effect", name, not mob)
        else I.l_print("mj_resolution_text", I.escape_chat_message(text)) end
      end
    end
  end
  if attempted and not mob and UI.SendPlayerSurvivalSync and UI.IsSpellMJPeer(combat.startedBy) then
    UI.SendPlayerSurvivalSync(combat.startedBy, true)
  end
end

function UI.SyncResources(combat)
  local id = combatId
  sync(combat)
  if id ~= combatId or lastRound ~= combat.round then
    lastRound = combat.round
    if UI.RefreshResourceUI then UI.RefreshResourceUI() end
  end
  local state = I.getState()
  local book = S.get_list(state)
  local changed = false
  for _, profile in ipairs(state.profile_spells) do if R.sync_buffs(profile, combat) then changed = true end end
  if changed then UI.ResourceChanged(book) end
  if not combatId or not UI.ApplyPlayerHealing then return end
  if combat.side == "ally" then
    -- Seul le profil actif régénère ses PV. Changer de profil ne rattrape aucun tour passé.
    for _, profile in ipairs(state.profile_spells) do
      if profile ~= book then profile.resourceRegeneration = { combatId = combatId, round = combat.round } end
    end
    regenerate(book, combat)
  elseif combat.side == "enemy" and state.mj_enabled and UI.ApplyMobHealing
      and UI.SpellSamePlayer(combat.startedBy, UnitName("player")) then
    for _, mob in pairs(state.mj_mobs or {}) do regenerate(mob, combat, true) end
  end
end

local function announce_gain(resource, amount)
  I.l_print("resource_gained", I.escape_chat_message(resource.name), amount, resource.points, resource.maximum)
end

function UI.GrantSpellResource(book, gain)
  if not is_profile_book(book) then return end
  local resource = R.find(book, gain.id)
  if not resource then return end
  local earned = R.change(resource, gain.amount)
  if earned > 0 then
    announce_gain(resource, earned)
    UI.ResourceChanged(book)
  end
end

local function apply(book, event, round, allowExtra)
  if not is_profile_book(book) then return end
  local gains, extra, changed = R.apply(book, event)
  for _, award in ipairs(gains) do announce_gain(award.resource, award.amount) end
  local combat = UI.GetCombatState()
  local bonus = book.resourceBonus
  if allowExtra and extra and round == combat.round
      and (not bonus or bonus.combatId ~= combatId or bonus.round ~= round) then
    book.resourceBonus = { combatId = combatId, round = round }
    I.l_print("resource_extra_available")
    changed = true
  end
  if changed then UI.ResourceChanged(book) end
end

function UI.GetResourceBonusAttack()
  local combat = UI.GetCombatState()
  if not sync(combat) then return end
  local bonus = S.get_list(I.getState()).resourceBonus
  if bonus and bonus.combatId == combatId and bonus.round == combat.round and not bonus.used then return bonus end
end

function UI.ToggleResourceBonusAttack()
  local bonus = UI.GetResourceBonusAttack()
  if not bonus or bonus.reserved then return end
  bonus.armed = not bonus.armed
  if bonus.armed then I.l_print("resource_extra_armed") end
  if UI.RefreshResourceUI then UI.RefreshResourceUI() end
end

function UI.ReserveResourceBonusAttack(bonus)
  if not bonus then return true end
  if bonus ~= UI.GetResourceBonusAttack() or not bonus.armed or bonus.reserved then return false end
  bonus.reserved = true
  if UI.RefreshResourceUI then UI.RefreshResourceUI() end
  return true
end

function UI.SettleResourceBonusAttack(bonus, used)
  if not bonus then return end
  bonus.reserved = false
  if used then
    bonus.used, bonus.armed = true, false
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  end
  if UI.RefreshResourceUI then UI.RefreshResourceUI() end
end

function UI.CheckResourceSpell(book, spellId)
  local requirements = R.requirements(book, spellId)
  for _, requirement in ipairs(requirements) do
    local resource = requirement.resource
    if resource.points < requirement.need then
      I.l_print("resource_spell_insufficient", I.escape_chat_message(resource.name), requirement.need, resource.points)
      return nil
    end
  end
  return requirements
end

function UI.PayResourceSpell(book, spellId)
  local requirements = UI.CheckResourceSpell(book, spellId)
  if not requirements then return false end
  local spent = false
  for _, requirement in ipairs(requirements) do
    if requirement.cost > 0 then
      R.change(requirement.resource, -requirement.cost)
      spent = true
    end
  end
  if spent then UI.ResourceChanged(book) end
  return true
end

function UI.TrackResourceAttack(id, mj, bonus)
  local combat = UI.GetCombatState()
  if not sync(combat) or not mj or not UI.IsAddonCompatible(mj) then return end
  local book = S.get_list(I.getState())
  attacks[id] = { book = book, mj = mj, extra = bonus ~= nil }
  return mj
end

function UI.RecordResourceDefense(id, book, opponent, critical)
  local combat = UI.GetCombatState()
  if not sync(combat) or not id or defenses[id] or not UI.IsSpellMJPeer(opponent) then return end
  defenses[id] = true
  apply(book, { defense = 1, defense_crit = critical and 1 or nil }, combat.round, true)
end

function UI.RecordResourceDamage(book, raw, result)
  if raw == 0 and result.durability == 0 and result.barrier == 0 or not sync(UI.GetCombatState()) then return end
  local event = { damage_taken = result.hp, damage_incoming = raw, damage_durability = result.durability,
    damage_armor = result.rda + result.rdaCrit, damage_barrier = result.barrierAbsorbed }
  apply(book, event)
end

function UI.SendResourceAttackResult(request, hit, critical, result, periodicId)
  local combat = UI.GetCombatState()
  if not sync(combat) or not I.getState().mj_enabled or not UI.SpellSamePlayer(combat.startedBy, UnitName("player"))
      or not request or not request.sender or not UI.IsAddonCompatible(request.sender) then return end
  local requestId = request.requestId or request.id
  local unit = UI.SpellGroupUnit(request.sender)
  if not unit or type(requestId) ~= "string" or requestId == "" then return end
  local guid = UnitGUID(unit)
  if not guid or not (hit or result and result.hp > 0) then return end
  local key = guid .. ":" .. requestId .. ":" .. (periodicId or "attack")
  if sent[key] then return end
  serial = serial + 1
  local id = "r" .. tostring(GetServerTime()) .. "-" .. serial
  local message = S.encode_fields({ "RESOURCE_RESULT", "1", id, combatId, requestId, combat.round,
    hit and "1" or "0", critical and "1" or "0", result and result.hp or 0, result and result.defeated and "1" or "0" })
  if #message > 255 then return end
  local delivery = { guid = guid, combatId = combatId }
  pending[id], sent[key] = delivery, true
  local function retry(attempt)
    if sync(UI.GetCombatState()) ~= delivery.combatId or pending[id] ~= delivery then return end
    if attempt > 3 then pending[id] = nil; return end
    UI.SendSpellPacket(message, request.sender)
    C_Timer.After(1.2, function() retry(attempt + 1) end)
  end
  retry(1)
end

function UI.HandleResourceMessage(message, channel, sender)
  local kind = message:match("^([^|]+)|")
  if kind ~= "RESOURCE_RESULT" and kind ~= "RESOURCE_ACK" then return false end
  local combat = UI.GetCombatState()
  if channel ~= "WHISPER" or #message > 255 or not sync(combat) then return true end
  local fields = S.decode_fields(message)
  local id = fields[3]
  if fields[2] ~= "1" or fields[4] ~= combatId or not id or not id:match("^r%d+%-%d+$") then return true end
  if kind == "RESOURCE_ACK" then
    local delivery, unit = pending[id], UI.SpellGroupUnit(sender)
    if #fields == 4 and delivery and unit and UnitGUID(unit) == delivery.guid then pending[id] = nil end
    return true
  end
  local attack, round, damage = attacks[fields[5]], D.amount(fields[6]), D.amount(fields[9])
  if #fields ~= 10 or not attack or not UI.IsSpellMJPeer(sender) or not UI.SpellSamePlayer(attack.mj, sender)
      or not round or round < 1 or round > combat.round or not damage
      or not fields[7]:match("^[01]$") or not fields[8]:match("^[01]$") or not fields[10]:match("^[01]$") then return true end
  if not received[id] then
    received[id] = true
    local hit, crit, defeated = fields[7] == "1", fields[8] == "1", fields[10] == "1"
    local event = { attack = hit and 1 or nil, attack_crit = hit and crit and 1 or nil, damage_dealt = damage,
      finish = defeated and 1 or nil, finish_crit = defeated and crit and 1 or nil }
    apply(attack.book, event, round, not attack.extra)
  end
  UI.SendSpellPacket(S.encode_fields({ "RESOURCE_ACK", "1", id, combatId }), sender)
  return true
end
