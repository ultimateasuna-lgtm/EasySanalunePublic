-- États de combat : définition, durée et effets sur les actions. Les identifiants servent aussi aux échanges entre clients.

local Core = _G.EasySanaluneCore
local L = _G.EasySanaluneLocale.get
local S, D = {}, Core.Damage
Core.Statuses = S
S.MAX = 36
S.ORDER = { "burn_physical", "burn_magic", "surprised", "prone", "grapple", "hemorrhage", "immobile", "stunned", "bleeding",
  "incap_head", "incap_torso", "incap_arm", "incap_leg", "incap_other", "disarmed", "wet", "frightened", "terrified",
  "confused", "asleep", "slowed", "dazzled", "blind", "deaf", "intangible", "nullifying", "enraged", "drained", "open",
  "underwater", "disadvantage", "silence_physical", "silence_magic", "unconscious", "titillated", "feint" }
S.DEFS = {
  burn_physical = { name = L("status_name_burn_physical"), nature = "physical", periodic = true },
  burn_magic = { name = L("status_name_burn_magic"), nature = "magic", periodic = true },
  surprised = { name = L("status_name_surprised") },
  prone = { name = L("condition_prone"), nature = "physical", turns = 0, controlValue = true },
  grapple = { name = L("condition_grapple"), controlValue = true },
  hemorrhage = { name = L("damage_tag_hemorragie"), nature = "physical", periodic = true, blood = true },
  immobile = { name = L("status_name_immobile") }, stunned = { name = L("status_name_stunned") },
  bleeding = { name = L("damage_tag_saignement"), nature = "physical", periodic = true, blood = true },
  incap_head = { name = L("status_name_incap_head"), nature = "physical", turns = 1 },
  incap_torso = { name = L("status_name_incap_torso"), nature = "physical", turns = 1 },
  incap_arm = { name = L("status_name_incap_arm"), nature = "physical", turns = 2, stacks = 2 },
  incap_leg = { name = L("status_name_incap_leg"), nature = "physical", turns = 2, stacks = 2 },
  incap_other = { name = L("status_name_incap_other"), nature = "physical" }, disarmed = { name = L("status_name_disarmed"), nature = "physical" },
  wet = { name = L("status_name_wet"), nature = "physical", beneficial = true }, frightened = { name = L("status_name_frightened") }, terrified = { name = L("status_name_terrified") },
  confused = { name = L("status_name_confused") }, asleep = { name = L("status_name_asleep") }, slowed = { name = L("status_name_slowed"), stacks = 100, value = 50 },
  dazzled = { name = L("status_name_dazzled"), nature = "physical" }, blind = { name = L("status_name_blind"), nature = "physical" }, deaf = { name = L("status_name_deaf"), nature = "physical" },
  intangible = { name = L("status_name_intangible"), nature = "physical", beneficial = true }, nullifying = { name = L("status_name_nullifying"), nature = "magic", beneficial = true },
  enraged = { name = L("status_name_enraged") }, drained = { name = L("status_name_drained") }, open = { name = L("status_name_open") }, underwater = { name = L("status_name_underwater") },
  disadvantage = { name = L("status_name_disadvantage") }, silence_physical = { name = L("status_name_silence_physical") },
  feint = { name = L("compendium_feint"), nature = "physical", turns = 1, transient = true },
  silence_magic = { name = L("status_name_silence_magic") }, unconscious = { name = L("vitality_unconscious") }, titillated = { name = L("status_name_titillated"), beneficial = true, turns = 1 },
}
local function integer(value, low, high)
  value = tonumber(value)
  if value and value == math.floor(value) and value >= low and value <= high then return value end
end
local function clean(value, limit)
  return Core.Text.utf8_prefix(tostring(value or ""):gsub("[%c]", " "), limit)
end
function S.normalize(value)
  if type(value) ~= "table" then return nil end
  local def = S.DEFS[value.id]
  if not def then return nil end
  local turns = integer(value.turns == nil and (def.turns or 0) or value.turns, 0, 198)
  local nature = def.nature or value.nature or "magic"
  local amount = integer(value.value or def.value or 1, 1, def.stacks or 100)
  if not turns or not amount or nature ~= "physical" and nature ~= "magic" then return nil end
  local points = integer(value.controlStacks, 0, 1000000)
  if value.controlStacks ~= nil and (not points or def.beneficial) then return nil end
  return { id = value.id, turns = def.turns or turns, nature = nature, value = amount,
    notes = clean(value.notes, 400), controlStacks = points }
end
function S.control_points(status)
  if status.controlStacks ~= nil then return status.controlStacks > 0 and status.controlStacks or nil end
  if S.DEFS[status.id].controlValue and (status.value or 1) > 1 then return status.value end
end
function S.normalize_list(list)
  if list == nil then return {} end
  if type(list) ~= "table" or #list > S.MAX then return nil end
  local out, seen = {}, {}
  for _, value in ipairs(list) do
    local state = S.normalize(value)
    if not state or seen[state.id] then return nil end
    seen[state.id], out[#out + 1] = true, state
  end
  return out
end
function S.encode_list(list)
  local values = S.normalize_list(list)
  if not values then return nil end
  local extended
  for _, value in ipairs(values) do if value.controlStacks then extended = true; break end end
  local f = { #values }
  for _, value in ipairs(values) do
    for _, field in ipairs({ "id", "turns", "nature", "value", "notes" }) do f[#f + 1] = value[field] end
    if extended then f[#f + 1] = value.controlStacks or "" end
  end
  return Core.Spells.encode_fields(f)
end
function S.decode_list(text)
  local f = Core.Spells.decode_fields(text)
  local n = integer(f[1], 0, S.MAX)
  if not n then return nil end
  local width = #f == 1 + n * 5 and 5 or 6
  if #f ~= 1 + n * width then return nil end
  local out = {}
  for i = 1, n do
    local p = (i - 1) * width + 1
    out[i] = { id = f[p + 1], turns = f[p + 2], nature = f[p + 3], value = f[p + 4], notes = f[p + 5] }
    if width == 6 and f[p + 6] ~= "" then out[i].controlStacks = f[p + 6] end
  end
  return S.normalize_list(out)
end
function S.saved(target)
  if not target then return end
  local saved = target.combatStatuses
  if type(saved) ~= "table" or type(saved.active) ~= "table" or type(saved.seen) ~= "table" then
    saved = { active = {}, seen = {} }; target.combatStatuses = saved
  end
  return saved
end
function S.sync(target, combat, side)
  local saved = S.saved(target)
  if not saved then return end
  local current = combat.active and tostring(combat.combatId or "") or nil
  local changed = false
  for key, record in pairs(saved.active) do
    if key == "prone" and type(record) == "table" then record.turns, record.remaining, record.expiresRound = 0, 0, nil end
    local value = S.normalize(record)
    if not value or key ~= value.id then saved.active[key], changed = nil, true
    else
      local remaining = integer(record.remaining == nil and value.turns or record.remaining, 0, 198)
      local valid = remaining ~= nil
      for _, field in ipairs({ "expiresRound", "nextPhase", "lastTick" }) do
        if record[field] ~= nil then
          local numeric = integer(record[field], 0, 1000000)
          if numeric == nil then valid = false else record[field] = numeric end
        end
      end
      if not valid then saved.active[key], changed = nil, true
      else record.remaining = remaining end
    end
  end
  if saved.combatId ~= current then
    saved.combatId, saved.seen, saved.lastPhase = current, {}, nil
    for key, record in pairs(saved.active) do
      if S.DEFS[key].transient then
        saved.active[key], changed = nil, true
      elseif type(record) == "table" then
        record.nextPhase, record.lastTick = nil, nil
        record.expiresRound = current and record.remaining and record.remaining > 0 and combat.round + record.remaining or nil
        if S.DEFS[record.id] and S.DEFS[record.id].periodic then record.expiresRound = nil end
      end
    end
  end
  for key, record in pairs(saved.active) do
    local value = S.normalize(record)
    if not value or key ~= value.id or record.peacefulUntil ~= nil
        and (combat.active or type(record.peacefulUntil) ~= "number"
          or record.peacefulUntil > 0 and GetServerTime and GetServerTime() >= record.peacefulUntil) then
      saved.active[key], changed = nil, true
    elseif current and record.expiresRound and combat.round >= record.expiresRound then saved.active[key], changed = nil, true
    else
      record.id, record.nature, record.value, record.notes = value.id, value.nature, value.value, value.notes
      if current and record.expiresRound then record.remaining = math.max(0, record.expiresRound - combat.round) end
    end
  end
  return saved, changed
end
local function once(saved, id)
  id = tostring(id)
  if saved.seen[id] then return false end
  saved.seen[id] = true
  return true
end
function S.apply(target, value, offer, combat, side)
  local status, saved = S.normalize(value), S.sync(target, combat, side)
  if not status or not saved or not once(saved, tostring(offer.id) .. ":" .. status.id) then return false end
  if status.id == "burn_physical" and saved.active.wet then return false end
  local old, def = saved.active[status.id], S.DEFS[status.id]
  if offer.peaceful then
    if combat.active or not def.beneficial then return false end
    status.peacefulUntil = status.turns > 0 and GetServerTime() + status.turns * Core.SpellActions.PEACEFUL_TURN_SECONDS or 0
  end
  status.controlStacks = nil
  if def.stacks and old then status.value = math.min(def.stacks, status.value + old.value) end
  status.sourceId, status.source = clean(offer.sourceId, 80), clean(offer.sender, 160)
  status.remaining, status.appliedRound = status.turns, combat.round
  status.expiresRound = combat.active and not def.periodic and status.turns > 0 and combat.round + status.turns or nil
  status.nextPhase = combat.active and def.periodic and Core.Conditions.next_turn(combat, side) or nil
  saved.active[status.id] = status
  if status.id == "wet" then saved.active.burn_physical = nil end
  return true
end
function S.remove(target, kind)
  local saved = S.saved(target)
  if not saved or not saved.active[kind] then return false end
  saved.active[kind] = nil
  return true
end
function S.flags(target, combat)
  combat = combat or S.combat or { active = false }
  local saved = S.sync(target, combat)
  local out = {}
  for kind, record in pairs(saved and saved.active or {}) do out[kind] = record.value or 1 end
  local tactical = Core.Conditions.state(target, combat)
  if tactical and tactical.unconscious then out.unconscious = 1 end
  if tactical and tactical.proneUntil then out.prone = 1 end
  if tactical and tactical.grapple then out.grapple = 1 end
  if out.incap_head then out.confused = 1 end
  if out.incap_leg and out.incap_leg >= 2 or out.grapple or out.terrified then out.immobile = 1 end
  if out.grapple or out.incap_torso or out.incap_arm and out.incap_arm >= 2 then out.silence_physical, out.silence_magic = 1, 1 end
  for _, record in pairs(Core.CombatEffects.records(target) or {}) do
    if record.silence then out[record.silenceType == "physical" and "silence_physical" or "silence_magic"] = 1 end
  end
  return out
end
function S.records(target) local saved = S.saved(target); return saved and saved.active or {} end
function S.nature(kind, target)
  local record = S.records(target)[kind]
  return record and record.nature or S.DEFS[kind] and S.DEFS[kind].nature
end
function S.immune(target, nature, combat)
  local f = S.flags(target, combat)
  return nature == "physical" and (f.intangible or f.enraged) or nature == "magic" and f.nullifying
end
function S.can_defend(target, kind, combat)
  local f = S.flags(target, combat)
  if f.unconscious or f.asleep then return false end
  if f.stunned and kind == "DODGE" then return false end
  if f.grapple and kind ~= "PHY_DEF" then return false end
  if kind == "DODGE" and (f.immobile or f.surprised) then return false end
  if kind == "PHY_DEF" and (f.surprised or f.intangible) then return false end
  if kind == "MAG_DEF" and (f.surprised or f.nullifying or f.grapple) then return false end
  return true
end
function S.can_spell(target, spell, combat)
  local tactical = Core.Conditions.state(target, combat)
  if tactical and tactical.standRound == combat.round then return false, "stand_spent" end
  local f = S.flags(target, combat)
  if f.unconscious or f.stunned or f.asleep then return false, "incapacitated" end
  local basicPhysical = spell.id == "base-attack-physical" or spell.id == "mob-basic-physical" or spell.basicPhysical == true
  if f.grapple then return basicPhysical and true or false, "grapple" end
  local physical, magic = Core.Control.is_school(spell, "physical"), Core.Control.is_school(spell, "magic")
  if physical and f.silence_physical or magic and f.silence_magic then return false, "silenced" end
  if f.underwater and not (basicPhysical or spell.id == "base-attack-magic" or spell.id == "mob-basic-magic" or spell.basicMagic) then return false, "underwater" end
  if f.enraged and (spell.damageType == "support" or (spell.castTurns or 0) > 0 or not D.spell_has_damage(spell) and not basicPhysical and spell.id ~= "base-attack-magic" and spell.id ~= "mob-basic-magic" and not spell.basicMagic) then return false, "enraged" end
  return true
end
function S.movement(target, combat)
  local f = S.flags(target, combat)
  if f.immobile or f.stunned or f.asleep or f.unconscious then return 0 end
  local factor = f.prone and 0.25 or 1
  if f.incap_leg then factor = factor * 0.75 end
  if f.underwater then factor = factor * 0.5 end
  if f.slowed then factor = factor * math.max(0, 1 - math.min(100, f.slowed) / 100) end
  return factor
end
function S.roll_context(target, combat, context)
  context = context or {}
  local f, bonus = S.flags(target, combat), 0
  local name = Core.Text.fold_accents(tostring(context.name or "")):lower()
  local perception = name:find("perception", 1, true) ~= nil
  local hearing = name:find("ouie", 1, true) or name:find("audition", 1, true) or context.sense == "hearing"
  local sight = context.sense == "sight" or name:find("vision", 1, true) or name:find("vue", 1, true)
  local physicalDefense = context.kind == "PHY_DEF"
  local dodge = context.kind == "DODGE"
  if f.prone then bonus = bonus - 30 end
  if f.incap_arm and physicalDefense then bonus = bonus - 20 * math.min(2, f.incap_arm) end
  if f.incap_leg and dodge then bonus = bonus - 20 * math.min(2, f.incap_leg) end
  if f.disarmed and (physicalDefense or dodge) then bonus = bonus - 30 end
  if f.blind and not context.nonSight then bonus = bonus - 100 end
  if f.deaf and hearing then bonus = bonus - 50 end
  if f.dazzled and (context.distance or 0) > 10 then bonus = bonus - ((context.distance or 0) > 20 and 100 or 50) end
  local worst = f.disadvantage ~= nil
  if context.offensive and (f.frightened or f.terrified) then
    for _, kind in ipairs({ "frightened", "terrified" }) do
      local record = S.records(target)[kind]
      if record and record.sourceId == context.targetKey then worst = true end
    end
  end
  local zero = perception and (f.unconscious or f.asleep or f.blind or f.deaf) or sight and f.blind or hearing and f.deaf
  return { bonus = bonus, disadvantage = worst, zero = not not zero, noPhysicalCrit = not not f.disarmed }
end
function S.attack_bonus(target, combat, tags)
  local f = S.flags(target, combat)
  if not f.wet then return 0 end
  for _, tag in ipairs(tags or {}) do if tag == "froid" or tag == "foudre" then return 30 end end
  return 0
end
function S.dispel(target, school, count, mode, combat)
  local removed, saved = 0, S.saved(target)
  local function allowed(nature, beneficial)
    return (school == "both" or school == nil or school == nature)
      and (mode == nil or mode == "all" or mode == "buff" and beneficial or mode == "debuff" and not beneficial)
  end
  local function room() return not count or count == 0 or removed < count end
  for _, kind in ipairs(S.ORDER) do
    local record = saved and saved.active[kind]
    if record and room() and allowed(record.nature, S.DEFS[kind].beneficial) then saved.active[kind] = nil; removed = removed + 1 end
  end
  local tactical = Core.Conditions.state(target, combat)
  if tactical and room() and allowed("physical", false) then
    if tactical.proneUntil then tactical.proneUntil = nil; removed = removed + 1 end
    if room() and tactical.grapple then tactical.grapple = nil; removed = removed + 1 end
  end
  for key, record in pairs(Core.CombatEffects.records(target) or {}) do
    local nature = record.nature or record.silenceType == "physical" and "physical" or record.dot and D.family(record.dot.type) == "physique" and "physical" or "magic"
    local beneficial = record.barrier or record.hot
    if not record.silence and not record.dot and not beneficial then
      beneficial = true; for _, mod in ipairs(record.modifiers or {}) do if Core.Modifiers.harmful(mod) then beneficial = false end end
    end
    if room() and allowed(nature, beneficial) and Core.CombatEffects.remove(target, key, record) then removed = removed + 1 end
  end
  return removed
end
function S.on_attack(target, id, hit, combat)
  local saved = S.saved(target)
  if not saved or not once(saved, "attack:" .. tostring(id)) then return false end
  local changed = S.remove(target, "surprised")
  if hit and S.remove(target, "asleep") then changed = true end
  return changed
end
function S.clear_blood(target)
  local hemorrhage = S.records(target).hemorrhage
  local a = S.remove(target, "bleeding")
  local b = hemorrhage and not hemorrhage.awaitingDamage and S.remove(target, "hemorrhage")
  return a or b or false
end
function S.take_ticks(target, combat, side)
  local saved, out = S.sync(target, combat, side), {}
  if not saved or not combat.active or combat.side ~= side then return out end
  local phase = Core.Conditions.phase(combat)
  for order, kind in ipairs(S.ORDER) do
    local record, def = saved.active[kind], S.DEFS[kind]
    if record and def.periodic then
      local nextPhase = record.nextPhase or (record.lastTick and record.lastTick + 2) or phase
      while nextPhase <= phase do
        local tick = {}
        for key, value in pairs(record) do tick[key] = value end
        tick.tickRound = math.floor(nextPhase / 2) + 1
        tick.tickOrder = order
        out[#out + 1] = tick
        record.lastTick, record.nextPhase = nextPhase, nextPhase + 2
        nextPhase = record.nextPhase
        if record.remaining and record.remaining > 0 then
          record.remaining = record.remaining - 1
          if record.remaining == 0 then saved.active[kind] = nil; break end
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if a.tickRound ~= b.tickRound then return a.tickRound < b.tickRound end
    return a.tickOrder < b.tickOrder
  end)
  return out
end
function S.encode_snapshot(target)
  local records, f = S.records(target), {}
  for _, id in ipairs(S.ORDER) do
    local v = records[id]
    if v then
      f[#f + 1] = Core.Spells.encode_fields({ id, v.turns or 0, v.nature, v.value, v.notes or "", v.remaining or 0,
        v.expiresRound or "", v.nextPhase or "", v.lastTick or "", v.sourceId or "", v.source or "" })
    end
  end
  return Core.Spells.encode_fields(f)
end
function S.decode_snapshot(text)
  if type(text) ~= "string" or #text > 24000 then return nil end
  if text == "" then return { active = {}, seen = {} } end
  local f, saved = Core.Spells.decode_fields(text), { active = {}, seen = {} }
  if #f > S.MAX then return nil end
  for _, row in ipairs(f) do
    local v = Core.Spells.decode_fields(row)
    local state = #v == 11 and S.normalize({ id = v[1], turns = v[2], nature = v[3], value = v[4], notes = v[5] })
    if not state or saved.active[state.id] or #v[10] > 80 or #v[11] > 160 then return nil end
    state.remaining = integer(v[6], 0, 198)
    if not state.remaining then return nil end
    for i, key in ipairs({ "expiresRound", "nextPhase", "lastTick" }) do
      local raw = v[6 + i]
      if raw ~= "" then state[key] = integer(raw, 0, 1000000); if not state[key] then return nil end end
    end
    state.sourceId, state.source = v[10], v[11]
    saved.active[state.id] = state
  end
  return saved
end
