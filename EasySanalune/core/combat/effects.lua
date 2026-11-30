local Core = _G.EasySanaluneCore
local Effects = {}
Core.CombatEffects = Effects

-- L’identité du grimoire ou du mob empêche une cible recréée ou importée d’hériter des effets de la précédente.
local targets = setmetatable({}, { __mode = "k" })
local combatId
local peacefulTargets = setmetatable({}, { __mode = "k" })
local rollStats = { ATK_PHY = "attaque_physique", ATK_MAG = "attaque_magique", PHY_DEF = "defense_physique",
  MAG_DEF = "defense_magique", DODGE = "esquive", SOUT = "soutien", SUPPORT = "soutien" }

local function restore(target, current, side)
  local saved = type(target) == "table" and target.combatSpellEffects
  if saved == nil or not target then return end
  if type(saved) ~= "table" or saved.combatId ~= current or type(saved.active) ~= "table" or type(saved.latest) ~= "table" then
    if type(target) == "table" then target.combatSpellEffects = nil end
    return
  end
  for key, record in pairs(saved.active) do
    local mods = type(record) == "table" and Core.SpellActions.normalize({ modifiers = record.modifiers })
    -- Les anciennes sauvegardes utilisaient « rdb » pour le maximum d'une barrière.
    local maximum = mods and Core.Damage.amount(record.barrier_max or record.rdb)
    local barrier = maximum and Core.Damage.amount(record.barrier)
    local dot = mods and Core.Damage.normalize_dot(record.dot)
    local hot = mods and Core.Damage.normalize_periodic_range(record.hot)
    local silence = mods and Core.Damage.amount(record.silence)
    if silence and (silence < 1 or silence > 198 or type(record.expires) ~= "number"
        or record.expires ~= math.floor(record.expires) or record.expires >= math.huge) then silence = nil end
    local periodic = dot or hot
    if periodic and (type(record.nextRound) ~= "number" or type(record.lastRound) ~= "number"
        or record.nextRound < 1 or record.nextRound ~= math.floor(record.nextRound) or record.lastRound ~= math.floor(record.lastRound)
        or record.lastRound >= math.huge or not (periodic.turns == 0 and record.lastRound == -1)
          and (record.nextRound > record.lastRound or record.lastRound - record.nextRound >= periodic.turns)) then
      dot, hot = nil, nil
    end
    if not mods or #mods.modifiers == 0 and not (dot or hot or silence) and (not barrier or barrier == 0 or barrier > maximum)
        or type(record.title) ~= "string" or type(record.source) ~= "string"
        or record.expires ~= nil and type(record.expires) ~= "number" then
      saved.active[key] = nil
    else
      record.modifiers, record.dot, record.hot, record.silence = mods.modifiers, dot, hot, silence
      if silence and record.silenceType ~= "physical" then record.silenceType = "magic" end
      if dot or hot then record.tickSide = side end
      record.rdb = nil
      if barrier and barrier > 0 and barrier <= maximum then record.barrier_max, record.barrier = maximum, barrier
      else record.barrier_max, record.barrier = nil, nil end
    end
  end
  targets[target] = saved
end

function Effects.clear_peaceful()
  if not next(peacefulTargets) then return false end
  wipe(peacefulTargets)
  return true
end

function Effects.sync(combat, state)
  local current = combat.active and tostring(combat.combatId or "") or nil
  local changed = current and Effects.clear_peaceful() or false
  if current ~= combatId then
    for target in pairs(targets) do target.combatSpellEffects = nil; changed = true end
    wipe(targets)
    combatId = current
    if current and state then
      for _, target in pairs(state.profile_spells or {}) do restore(target, current, "ally") end
      for _, mob in pairs(state.mj_mobs or {}) do restore(mob, current, "enemy") end
      changed = changed or next(targets) ~= nil
    end
  end
  for _, saved in pairs(targets) do
    for key, record in pairs(saved.active) do
      if record.expires and combat.round >= record.expires then saved.active[key], changed = nil, true end
    end
  end
  if not current and GetServerTime then
    local now = GetServerTime()
    for _, saved in pairs(peacefulTargets) do
      for key, record in pairs(saved.active) do
        if record.expires and now >= record.expires then saved.active[key], changed = nil, true end
      end
    end
  end
  return changed
end

local function apply_record(target, offer, combat, state, suffix, record, onProgress)
  Effects.sync(combat, state)
  local peaceful = offer.peaceful
  if not target or peaceful and combat.active
      or not peaceful and (not combat.active or tostring(combat.combatId) ~= offer.combatId) then return false end
  local rounds = peaceful and Core.SpellActions.PEACEFUL_TURN_SECONDS or 1
  local now = peaceful and GetServerTime() or combat.round
  local start = peaceful and now or offer.round
  local expires = not record.nextRound and offer.action.turns and start + offer.action.turns * rounds or nil
  if expires and now >= expires then return false end
  local lane = peaceful and peacefulTargets or targets
  local saved = lane[target] or { combatId = combatId, active = {}, latest = {} }
  local key = offer.sourceId .. ":" .. offer.spellId .. suffix
  local stamp = tonumber(offer.id:match("^ss(%d+)%-"))
  local latest = saved.latest[key]
  if type(latest) == "table" and type(latest.stamp) == "number" and type(latest.seq) == "number"
      and (latest.stamp > stamp or latest.stamp == stamp and latest.seq >= offer.sequence) then return false end
  saved.latest[key] = { stamp = stamp, seq = offer.sequence }
  lane[target] = saved
  if not peaceful then target.combatSpellEffects = saved end
  if #record.modifiers > 0 then
    local defenses = target.damageDefenses or target.damage_defenses
    local control = Core.Control
    if control and control.debuff_rank(target, defenses) > 1 then
      local modifiers, decisions = {}, {}
      for _, mod in ipairs(record.modifiers) do
        local harmful = Core.Modifiers.harmful(mod)
        if harmful and decisions[mod.stat] == nil then
          local applied, count, threshold = control.contribute(target, defenses, "modifier:" .. mod.stat, {},
            1, offer, combat)
          decisions[mod.stat] = applied
          if not applied and onProgress then onProgress(count, threshold) end
        end
        if not harmful or decisions[mod.stat] then modifiers[#modifiers + 1] = mod end
      end
      if #modifiers == 0 then return false end
      local previous = saved.active[key]
      for stat, applied in pairs(decisions) do
        local retainedKey = key .. ":modifier:" .. stat
        if applied then
          saved.active[retainedKey] = nil
        elseif previous then
          -- Un bonus rafraîchi ne doit ni retirer ni prolonger un malus déjà actif.
          local retained = {}
          for _, mod in ipairs(previous.modifiers) do
            if mod.stat == stat and Core.Modifiers.harmful(mod) then retained[#retained + 1] = mod end
          end
          if #retained > 0 then
            saved.active[retainedKey] = { modifiers = retained, title = previous.title, source = previous.source,
              expires = previous.expires, nature = previous.nature }
          end
        end
      end
      record.modifiers = modifiers
    else
      for _, mod in ipairs(record.modifiers) do saved.active[key .. ":modifier:" .. mod.stat] = nil end
    end
  end
  record.title, record.source, record.expires = offer.spellName, offer.sender, expires
  record.peaceful = peaceful or nil
  record.nature = offer.sourceNature or record.nature or "magic"
  saved.active[key] = record
  return true, record.modifiers
end

function Effects.apply(target, offer, combat, state, onProgress)
  if #offer.action.modifiers == 0 then return false end
  return apply_record(target, offer, combat, state, "", { modifiers = offer.action.modifiers }, onProgress)
end

function Effects.apply_barrier(target, offer, combat, state)
  local amount = offer.action.rdb and offer.action.rdb.amount
  if not amount then return false end
  -- Conserver la clé historique évite de doubler une barrière déjà sauvegardée.
  return apply_record(target, offer, combat, state, ":rdb", { modifiers = {}, barrier_max = amount, barrier = amount })
end

function Effects.apply_silence(target, offer, combat, state)
  if not offer.action.silence then return false end
  local duration = { turns = offer.action.silence }
  local timed = {}
  for key, value in pairs(offer) do timed[key] = value end
  timed.action = duration
  return apply_record(target, timed, combat, state, ":silence:" .. offer.action.silenceType,
    { modifiers = {}, silence = duration.turns, silenceType = offer.action.silenceType })
end

function Effects.apply_periodic(target, offer, combat, state, kind)
  local effect = offer.action[kind]
  if not effect then return false end
  local side = "ally"
  for _, mob in pairs(state.mj_mobs or {}) do if mob == target then side = "enemy"; break end end
  local step = offer.peaceful and Core.SpellActions.PEACEFUL_TURN_SECONDS or 1
  local nextRound = offer.peaceful and GetServerTime() + step or offer.round + 1
  if not offer.peaceful and offer.side ~= side and offer.side == combat.startSide then nextRound = offer.round end
  return apply_record(target, offer, combat, state, ":" .. kind, { modifiers = {}, [kind] = effect, tickSide = side,
    offerId = offer.id, reportTo = offer.mj, resourceSource = offer.resourceSource,
    nextRound = nextRound, lastRound = effect.turns == 0 and -1 or nextRound + (effect.turns - 1) * step })
end

function Effects.take_due_periodic(combat, eligible)
  local due = {}
  if combat.active and tostring(combat.combatId or "") ~= combatId then return due end
  if not combat.active and (not GetServerTime or not next(peacefulTargets)) then return due end
  local now = combat.active and combat.round or GetServerTime()
  local step = combat.active and 1 or Core.SpellActions.PEACEFUL_TURN_SECONDS
  for target in pairs(eligible) do
    local records = Effects.records(target) or {}
    for key, record in pairs(records) do
      local kind = record.dot and "dot" or record.hot and "hot"
      if kind and (not combat.active or combat.side == record.tickSide) then
        for round = record.nextRound, record.lastRound == -1 and now or math.min(now, record.lastRound), step do
          due[#due + 1] = { target = target, record = record, round = round, kind = kind, peaceful = not combat.active }
          record.nextRound = round + step
        end
        if record.lastRound ~= -1 and record.nextRound > record.lastRound then records[key] = nil end
      end
    end
  end
  table.sort(due, function(left, right)
    if left.round ~= right.round then return left.round < right.round end
    if left.kind ~= right.kind then return left.kind == "dot" end
    return tostring(left.record.offerId) < tostring(right.record.offerId)
  end)
  return due
end

function Effects.records(target)
  local saved = (combatId and targets or peacefulTargets)[target]
  if saved and next(saved.active) then return saved.active end
end

function Effects.barrier_totals(target)
  local current, maximum = 0, 0
  for _, record in pairs(Effects.records(target) or {}) do
    if record.barrier and record.barrier > 0 then
      current, maximum = current + record.barrier, maximum + record.barrier_max
    end
  end
  return current, maximum
end

function Effects.spend_barrier(target, amount)
  local records = Effects.records(target)
  if not records then return amount end
  local keys = {}
  for key, record in pairs(records) do
    if record.barrier and record.barrier > 0 then keys[#keys + 1] = key end
  end
  table.sort(keys, function(a, b)
    local first, second = records[a].expires or math.huge, records[b].expires or math.huge
    return first < second or first == second and a < b
  end)
  for _, key in ipairs(keys) do
    if amount == 0 then break end
    local record = records[key]
    local used = math.min(amount, record.barrier)
    record.barrier, amount = record.barrier - used, amount - used
    if record.barrier == 0 then records[key] = nil end
  end
  return amount
end

function Effects.remove(target, key, expected)
  local records = Effects.records(target)
  if not records or records[key] ~= expected then return false end
  records[key] = nil
  return true
end

function Effects.each(target, callback)
  for _, record in pairs(Effects.records(target) or {}) do
    for _, mod in ipairs(record.modifiers) do
      callback({ title = record.title, stat = mod.stat, value = mod.value, active = true })
    end
  end
end

function Effects.stat(target, key)
  local total = 0
  for _, record in pairs(Effects.records(target) or {}) do
    for _, mod in ipairs(record.modifiers) do
      if mod.stat == key then total = total + mod.value end
    end
  end
  return total
end

local function actor_stat(mob, stat)
  return Core.Modifiers.total(mob, stat)
end

function Effects.mob_bonus(mob, kind)
  local direct = rollStats[kind]
  if not mob or not direct then return 0 end
  local offensive = kind == "ATK_PHY" or kind == "ATK_MAG" or direct == "soutien"
  local group = actor_stat(mob, "all_stats") + actor_stat(mob, offensive and "all_offensive_stats" or "all_defensive_stats")
  return actor_stat(mob, direct) + (direct == "soutien" and 2 or 1) * group
end

function Effects.mob_crit(mob, kind, base)
  if not base or not mob then return base end
  local bonus = actor_stat(mob, "all_crit_success") + actor_stat(mob, kind)
  if bonus == 0 then return base end
  return math.max(1, base - bonus)
end
