-- Grimoires des joueurs et des mobs. Les identifiants de sort servent aussi aux liens entre actifs et ressources.

local Core = _G.EasySanaluneCore
local L = _G.EasySanaluneLocale.get
local S = { MAX_SPELLS = 206, LEGACY_DAMAGE_VERSION = 6, CRITICAL_DAMAGE_VERSION = 7, MOB_ACTION_VERSION = 8, PERIODIC_ROLL_VERSION = 9, RESOURCE_VERSION = 10, RESOURCE_GAIN_VERSION = 11, PROTECTION_DAMAGE_VERSION = 12, PERIODIC_RANGE_VERSION = 13, DOT_DURABILITY_VERSION = 14, TIMING_VERSION = 15, CONTROL_VERSION = 16, TACTICS_VERSION = 17, STATES_VERSION = 18, MODIFIERS_VERSION = 19, NOTIFICATIONS_VERSION = 20, PROJECTILE_VERSION = 21, MAX_HEALTH_VERSION = 22, COMPONENTS_VERSION = 23, SHARED_COOLDOWN_VERSION = 24, MAX_TURNS = 99, MAX_EFFECTS = 48, MAX_ISSUES = 32, MAX_CHAIN = 8, MAX_SERIALIZED_BYTES = 18000,
  DEFAULT_ICON = "Interface\\Icons\\INV_Misc_Book_09" }
Core.Spells = S
S.VIGILANCE_VERSION = 25
S.RANGE_VERSION = 26
S.TARGETING_VERSION = 27
S.RANGES = { "close", "short", "medium", "long" }
S.RANGE_PERCENT = { close = 5, short = 75, medium = 150, long = 450 }
S.MAX_RANGE_PERCENT = 999

function S.normalize_range_percentages(values)
  if type(values) ~= "table" then return nil end
  local ranges = {}
  for _, range in ipairs(S.RANGES) do
    local value = Core.Modifiers.integer(values[range], 0, S.MAX_RANGE_PERCENT)
    if not value then return nil end
    ranges[range] = value
  end
  return ranges
end

local flexibleRange = { interrupt = true, disarm = true, feint = true }
S.VIGILANCE_KINDS = { "standard", "semi", "superior" }
local vigilanceKinds = { standard = true, semi = true, superior = true }

function S.vigilance_kind(value)
  return vigilanceKinds[value] and value or nil
end

function S.has_vigilance(book)
  for _, spell in ipairs(book or {}) do
    if spell.kind == "passive" and S.vigilance_kind(spell.vigilance) then return true end
  end
  return false
end

local D = Core.Damage
S.OUTCOMES = Core.Support.OUTCOMES
S.BASE_OUTCOMES = Core.Support.BASE_OUTCOMES
S.STATS = { "all_stats", "all_offensive_stats", "all_defensive_stats", "all_crit_success",
  "crit_off_success", "crit_def_success", "attaque_physique", "attaque_magique", "soutien",
  "defense_physique", "defense_magique", "esquive", "dodge_back_percent", "movement_speed" }
for _, key in ipairs(Core.Modifiers.EXTRA_STATS) do S.STATS[#S.STATS + 1] = key end
local stats = { hp_regen = true }
for _, key in ipairs(S.STATS) do stats[key] = true end

local function clean(value, limit, singleLine)
  local text = type(value) == "string" and value or ""
  text = text:gsub("\r\n", "\n"):gsub("\r", "\n"):gsub("[%z\1-\8\11\12\14-\31\127]", "")
  if singleLine then text = text:gsub("[\n\t]", " ") end
  return Core.Text.utf8_prefix(text:match("^%s*(.-)%s*$"), limit)
end

local serial = 0
local function spell_id(value)
  if type(value) == "string" and #value <= 80 and value:match("^[%w_%-]+$") then return value end
  serial = serial + 1
  return "s" .. tostring(GetServerTime()) .. "-" .. tostring(serial)
end

function S.normalize_follow(value)
  if type(value) ~= "table" then return nil end
  if value.kind == "spell" or value.kind == "rand" then
    local target = clean(value.target, value.kind == "spell" and 80 or 160, true)
    if target ~= "" then return { kind = value.kind, target = target,
      section = value.kind == "rand" and type(value.section) == "string" and clean(value.section, 160, true) or nil } end
  elseif value.kind == "roll" then
    local low, high = tonumber(value.min), tonumber(value.max)
    if low and high and low == math.floor(low) and high == math.floor(high)
        and low >= 1 and high >= low and high <= 1000000 then
      local issues = S.validate_roll_issues(value.issues or {}, low, high)
      if issues then return { kind = "roll", min = low, max = high, issues = issues } end
    end
  end
end

function S.validate_roll_issues(issues, low, high)
  if not low or not high or low < 1 or high > 1000000 or low > high
      or low ~= math.floor(low) or high ~= math.floor(high) then return nil end
  if type(issues) ~= "table" or #issues > S.MAX_ISSUES then return nil end
  local out = {}
  for _, entry in ipairs(issues) do
    if type(entry) ~= "table" then return nil end
    local first, last = tonumber(entry.min), tonumber(entry.max)
    local text = clean(entry.text, 200, true)
    if not first or not last or first ~= math.floor(first) or last ~= math.floor(last)
        or first < low or last > high or last < first or text == "" or #tostring(entry.text or "") > 200 then return nil end
    out[#out + 1] = { min = first, max = last, text = text }
  end
  table.sort(out, function(a, b) return a.min < b.min end)
  for index = 2, #out do if out[index].min <= out[index - 1].max then return nil end end
  return out
end

function S.parse_roll_issues(text, low, high)
  local issues = {}
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    if line:match("%S") then
      local selector, label = line:match("^%s*(.-)%s*=%s*(.-)%s*$")
      local range = selector and Core.Support.parse_range(selector)
      if not range or not label or label == "" then return nil end
      issues[#issues + 1] = { min = range.min, max = range.max, text = label }
    end
  end
  return S.validate_roll_issues(issues, low, high)
end

function S.format_roll_issues(issues)
  local lines = {}
  for _, entry in ipairs(issues or {}) do
    local selector = entry.min == entry.max and tostring(entry.min) or Core.Support.format_range(entry)
    lines[#lines + 1] = selector .. " = " .. entry.text
  end
  return table.concat(lines, "\n")
end

function S.roll_issue_text(issues, roll)
  for _, entry in ipairs(issues or {}) do if roll >= entry.min and roll <= entry.max then return entry.text end end
end

local function serialize_issues(issues)
  local fields = { tostring(#(issues or {})) }
  for _, entry in ipairs(issues or {}) do
    fields[#fields + 1], fields[#fields + 2], fields[#fields + 3] = entry.min, entry.max, entry.text
  end
  return S.encode_fields(fields)
end

local function deserialize_issues(text)
  local fields = S.decode_fields(text)
  local count = fields and tonumber(fields[1])
  if not count or count < 0 or count > S.MAX_ISSUES or count ~= math.floor(count) or #fields ~= 1 + count * 3 then return nil end
  local result = {}
  for index = 1, count do
    result[index] = { min = tonumber(fields[index * 3 - 1]), max = tonumber(fields[index * 3]), text = fields[index * 3 + 1] }
  end
  return result
end

S.REPORT_SPELL_ID = "builtin-combat-damage-report"
S.PRONE_SPELL_ID, S.STAND_SPELL_ID, S.GRAPPLE_SPELL_ID = "builtin-prone", "builtin-stand", "builtin-grapple"
S.TACTICAL_IDS = { S.STAND_SPELL_ID }
local tacticalKinds = { [S.PRONE_SPELL_ID] = "prone", [S.STAND_SPELL_ID] = "stand", [S.GRAPPLE_SPELL_ID] = "grapple" }

-- Sorts de base et ordre du grimoire
function S.is_report(entry) return type(entry) == "table" and entry.id == S.REPORT_SPELL_ID end
function S.is_tactical(entry) return type(entry) == "table" and tacticalKinds[entry.id] ~= nil end
function S.is_retired(entry)
  return type(entry) == "table" and (entry.id == S.PRONE_SPELL_ID or entry.id == S.GRAPPLE_SPELL_ID)
end

local compendiumOrder = { "interrupt", "incapacitate", "disarm", "grapple", "stun", "feint", "hemorrhage", "prone", "move", "throw" }
local conversions = {
  interrupt = {}, incapacitate = { cost = 2, state = "incap_other", manual = true },
  disarm = { cost = 1, state = "disarmed" }, steal = { cost = 3, manual = true },
  grapple = { cost = 2, state = "grapple" }, stun = { cost = 2, state = "stunned" },
  feint = { cost = 2, state = "feint" }, hemorrhage = { cost = 2, state = "hemorrhage" },
  prone = { cost = 2, state = "prone" }, move = { cost = 1, manual = true }, throw = { cost = 2, manual = true },
}
S.COMPENDIUM_INCAPACITATIONS = { "head", "torso", "arm", "leg", "other" }
local incapacitations = {}
for _, part in ipairs(S.COMPENDIUM_INCAPACITATIONS) do
  incapacitations[part] = { cost = conversions.incapacitate.cost, state = "incap_" .. part, manual = part == "other" }
end

function S.compendium_conversion(entry)
  local id = type(entry) == "table" and entry.id
  if type(id) ~= "string" then return end
  local kind = id:match("^compendium%-(%a+)$")
  local conversion = conversions[kind]
  if conversion then return conversion, kind, conversion.cost end
  local incapacity = incapacitations[id:match("^compendium%-incapacitate%-(%a+)$")]
  if incapacity then return incapacity, "incapacitate", incapacity.cost end
  local amount = D.amount(id:match("^compendium%-move%-(%d+)$"))
  if amount and amount > 0 then return conversions.move, "move", amount end
end

function S.compendium_list()
  local list = {}
  for _, kind in ipairs(compendiumOrder) do list[#list + 1] = S.normalize({ id = "compendium-" .. kind }) end
  return list
end

local function compendium_spell(entry, conversion, kind)
  local name = L("compendium_" .. kind)
  if kind == "incapacitate" and conversion ~= conversions.incapacitate then
    name = name .. " · " .. L("status_name_" .. conversion.state)
  end
  return { id = entry.id, name = name, description = L("compendium_" .. kind .. "_description"),
    kind = "active", damageType = "physical", damageTags = { "physique" }, castTargets = entry.castTargets,
    range = flexibleRange[kind] and entry.range == "short" and "short" or "close",
    casterPhysicalRank = entry.casterPhysicalRank, damageBonus = entry.damageBonus,
    actions = { success = { damage = { target = 1 } }, critical_success = { damage = { target = 2 } } },
    outcomes = { critical_failure = L("spell_base_mj_decision"), failure = L("spell_outcome_failure") } }
end

local function tactical_spell(entry)
  local kind = tacticalKinds[entry.id]
  local actions = {}
  for _, outcome in ipairs({ "success", "critical_success", "double_critical_success" }) do
    actions[outcome] = { tactic = kind, modifiers = {} }
  end
  return { id = entry.id, name = L("tactic_" .. kind), description = L("tactic_" .. kind .. "_description"),
    kind = "active", damageType = kind == "stand" and "support" or "physical", damageTags = { "physique" },
    targetMode = kind == "stand" and "everyone" or "none", actions = actions,
    range = "close",
    castTargets = entry.castTargets, casterPhysicalRank = entry.casterPhysicalRank, icon = S.DEFAULT_ICON }
end

function S.is_builtin(entry)
  return type(entry) == "table" and (entry.id == S.REPORT_SPELL_ID or tacticalKinds[entry.id] ~= nil
    or S.is_intervention(entry) or S.compendium_conversion(entry) ~= nil)
end

S.INTERVENTION_SPELL_ID = "builtin-level-intervention"

function S.is_intervention(entry) return type(entry) == "table" and entry.id == S.INTERVENTION_SPELL_ID end

function S.intervention(book)
  local count = Core.LevelPassives and Core.LevelPassives.intervention_targets(book)
  if count then
    return { id = S.INTERVENTION_SPELL_ID, name = L("level_passive_intervention"), kind = "active",
      description = L("level_intervention_spell", count), damageType = "physical", icon = S.DEFAULT_ICON }
  end
end

function S.is_fixed(entry)
  return type(entry) == "table" and (S.is_builtin(entry)
    or entry.id == "base-attack-physical" or entry.id == "base-attack-magic")
end

function S.move(list, entry, target, after)
  if type(list) ~= "table" or not entry or not target or entry == target or S.is_fixed(entry) or S.is_fixed(target) then return false end
  local slots, movable, source, destination = {}, {}
  for index, spell in ipairs(list) do
    if not S.is_fixed(spell) then
      slots[#slots + 1], movable[#movable + 1] = index, spell
      if spell == entry then source = #movable end
      if spell == target then destination = #movable end
    end
  end
  if not source or not destination then return false end
  destination = destination + (after and 1 or 0)
  if source < destination then destination = destination - 1 end
  if source == destination then return false end
  table.remove(movable, source)
  table.insert(movable, destination, entry)
  -- Les emplacements des sorts de base et les métadonnées du grimoire restent fixes.
  for index, slot in ipairs(slots) do list[slot] = movable[index] end
  return true
end

function S.turn_count(value)
  if value == nil or value == "" then return 0 end
  local turns = tonumber(value)
  if turns and turns >= 0 and turns <= S.MAX_TURNS and turns == math.floor(turns) then return turns end
end

function S.normalize(entry)
  if type(entry) ~= "table" then return nil end
  local conversion, compendiumKind = S.compendium_conversion(entry)
  if conversion then entry = compendium_spell(entry, conversion, compendiumKind)
  elseif S.is_tactical(entry) then entry = tactical_spell(entry)
  elseif S.is_report(entry) then
    entry = { id = S.REPORT_SPELL_ID, name = L("spell_damage_report"), kind = "active",
      description = L("spell_damage_report_description"), icon = S.DEFAULT_ICON }
  end
  local name = clean(entry.name, 160, true)
  if name == "" then return nil end
  local rollKind = entry.damageType
  if rollKind ~= "support" and rollKind ~= "physical" and rollKind ~= "custom" then rollKind = "magic" end
  local spell = { id = spell_id(entry.id), name = name, kind = entry.kind == "passive" and "passive" or "active",
    description = clean(entry.description, 2000), damageType = rollKind,
    customRandId = Core.valid_rand_id(entry.customRandId) and entry.customRandId or nil,
    damageTags = D.normalize_tags(entry.damageTags or {}) or {},
    supportRanges = Core.Support.validate(entry.supportRanges),
    condition = Core.Modifiers.condition(entry.condition),
    damageBonus = Core.Modifiers.integer(entry.damageBonus or 0, -1000000, 1000000) or 0,
    enabled = entry.enabled ~= false, outcomes = {}, effects = {}, followups = {}, actions = {},
    casterPhysicalRank = math.max(1, math.min(3, math.floor(tonumber(entry.casterPhysicalRank) or 1))),
    castTurns = entry.kind ~= "passive" and S.turn_count(entry.castTurns) or 0,
    cooldownTurns = entry.kind ~= "passive" and S.turn_count(entry.cooldownTurns) or 0,
    targetMode = Core.SpellActions.valid_mode(entry.targetMode) and entry.targetMode or "none",
    castTargets = Core.SpellActions.normalize_targets(entry.castTargets or {}) or {} }
  if spell.kind == "active" and entry.targeting ~= nil then
    spell.targeting = Core.SpellActions.normalize_targeting(entry.targeting)
    if not spell.targeting then return end
    local center = entry.castCenter and Core.SpellActions.normalize_targets({ entry.castCenter })
    if entry.castCenter and not center then return end
    spell.castCenter = center and center[1]
  end
  if not spell.condition then return nil end
  if spell.kind == "active" and S.RANGE_PERCENT[entry.range] then spell.range = entry.range end
  if spell.kind == "passive" then spell.vigilance = S.vigilance_kind(entry.vigilance) end
  if spell.kind == "active" and (rollKind == "physical" or rollKind == "magic") and entry.mentalAttack == true then
    spell.mentalAttack = true
  end
  local icon = type(entry.icon) == "string" and entry.icon or ""
  spell.castTurns, spell.cooldownTurns = spell.castTurns or 0, spell.cooldownTurns or 0
  if spell.kind == "active" and entry.sharedCooldownGroup ~= nil then
    local group, turns = entry.sharedCooldownGroup, S.turn_count(entry.sharedCooldownTurns)
    if type(group) ~= "string" or #group > 40 or not group:match("^[%w%-]+$") or not turns or turns == 0 then return nil end
    spell.sharedCooldownGroup, spell.sharedCooldownTurns = group, turns
  end
  spell.icon = (S.iconSet and S.iconSet[icon] or icon == S.DEFAULT_ICON) and icon or S.DEFAULT_ICON
  for _, key in ipairs(S.OUTCOMES) do
    spell.outcomes[key] = clean(type(entry.outcomes) == "table" and entry.outcomes[key], 1000)
    spell.followups[key] = S.normalize_follow(type(entry.followups) == "table" and entry.followups[key])
    local action = Core.SpellActions.normalize(type(entry.actions) == "table" and entry.actions[key] or nil) or { modifiers = {} }
    if spell.kind ~= "active" or not Core.SpellActions.allows_rdb(rollKind, key) then action.rdb = nil end
    if spell.kind ~= "active" then action.statuses, action.dispelSchool, action.dotStacks, action.silenceStacks = nil, nil, nil, nil end
    if spell.kind ~= "active" then action.selfStatuses = nil end
    if spell.kind ~= "active" then action.dot, action.resourceGain, action.silence, action.controlTags, action.controlStacks, action.tactic, action.casterPhysicalRank = nil, nil, nil, nil, nil, nil, nil end
    if spell.kind ~= "active" or rollKind ~= "support" then action.hot = nil end
    spell.actions[key] = action
  end
  if type(entry.effects) == "table" then
    for _, effect in ipairs(entry.effects) do
      if #spell.effects >= S.MAX_EFFECTS then break end
      if type(effect) == "table" and stats[effect.stat] then
        local value = tonumber(effect.value)
        if value and value == value and math.abs(value) <= 10000 and value == math.floor(value)
            and (effect.stat ~= "hp_regen" or spell.kind == "passive" and value > 0) then
          spell.effects[#spell.effects + 1] = { stat = effect.stat, value = value }
        end
      end
    end
  end
  if #spell.damageTags == 0 then
    local tags, seen = {}, {}
    for _, action in pairs(spell.actions) do
      for _, part in ipairs(action.damage and action.damage.components or {}) do
        for _, tag in ipairs(part.tags) do
          if tag ~= "projectile_distance" and not seen[tag] then tags[#tags + 1], seen[tag] = tag, true end
        end
      end
    end
    if #tags > 0 then spell.damageTags = D.normalize_tags(tags) end
  end
  return spell
end

function S.duplicate(entry, list)
  if not entry or entry.kind ~= "active" or S.is_builtin(entry) or type(list) ~= "table" or #list >= S.MAX_SPELLS then return end
  local present, ids = false, {}
  for _, spell in ipairs(list) do
    if spell == entry then present = true end
    ids[spell.id] = true
  end
  if not present then return end
  local copy = S.normalize(entry)
  if not copy then return end
  local links = {}
  for _, resource in ipairs(list.resources or {}) do
    for _, link in ipairs(resource.links) do
      if link.spell == entry.id then
        if #resource.links >= Core.Resources.MAX_RULES then return end
        links[#links + 1] = { resource = resource, need = link.need, cost = link.cost }
      end
    end
  end
  repeat copy.id = spell_id() until not ids[copy.id]
  local nameLimit = 160 - #L("spell_copy_name", "")
  copy.name = L("spell_copy_name", Core.Text.utf8_prefix(entry.name, nameLimit))
  for _, link in ipairs(links) do
    local target = link.resource.links
    target[#target + 1] = { spell = copy.id, need = link.need, cost = link.cost }
  end
  list[#list + 1] = copy
  return copy
end

function S.copy_list(list)
  local out, ids = {}, {}
  if type(list) == "table" then
    for _, entry in ipairs(list) do
      if #out >= S.MAX_SPELLS then break end
      local spell = not S.is_retired(entry) and not S.is_intervention(entry)
        and not S.compendium_conversion(entry) and S.normalize(entry)
      if spell and not (S.is_builtin(spell) and ids[spell.id]) then
        while ids[spell.id] do spell.id = spell_id() end
        ids[spell.id] = true
        out[#out + 1] = spell
      end
    end
  end
  return out
end

local function base_attack(kind, tag)
  return {
    id = "base-attack-" .. kind,
    name = L("spell_base_attack_" .. kind),
    kind = "active",
    damageType = kind,
    damageTags = { tag },
    outcomes = { critical_failure = L("spell_base_mj_decision"), failure = L("spell_outcome_failure") },
    actions = { success = { damage = { target = 1 } }, critical_success = { damage = { target = 2 } } },
  }
end

local baseAttacks = { base_attack("physical", "physique"), base_attack("magic", "magique") }

local function remove_retired(list)
  for index = #list, 1, -1 do
    if S.is_retired(list[index]) then table.remove(list, index) end
  end
end

local function seed_defaults(list)
  remove_retired(list)
  if not list.baseAttacksAdded then
    local present = {}
    for _, spell in ipairs(list) do present[spell.id] = true end
    for index = #baseAttacks, 1, -1 do
      local entry = baseAttacks[index]
      if not present[entry.id] then table.insert(list, 1, S.normalize(entry)) end
    end
    list.baseAttacksAdded = true
  end
  local present = {}
  for _, spell in ipairs(list) do present[spell.id] = true end
  if not present[S.REPORT_SPELL_ID] then table.insert(list, math.min(3, #list + 1), S.normalize({ id = S.REPORT_SPELL_ID })) end
  for index, id in ipairs(S.TACTICAL_IDS) do
    if not present[id] then table.insert(list, math.min(3 + index, #list + 1), S.normalize({ id = id })) end
  end
end

function S.seed_mob_actions(list)
  remove_retired(list)
  local present = {}
  for _, spell in ipairs(list) do present[spell.id] = true end
  for _, id in ipairs(S.TACTICAL_IDS) do if not present[id] then list[#list + 1] = S.normalize({ id = id }) end end
  return list
end

-- Grimoires des profils et bonus passifs
function S.get_list(state, index)
  index = index or state.profile_index or 1
  if type(state.profile_spells) ~= "table" then state.profile_spells = {} end
  if type(state.profile_spells[index]) ~= "table" then state.profile_spells[index] = {} end
  local list = state.profile_spells[index]
  seed_defaults(list)
  Core.Modifiers.bind(list, state, index)
  return list
end

function S.has_spell_changes(state, index)
  local list = S.get_list(state, index)
  if list.levelPassives then return true end
  if #list ~= #baseAttacks + 1 + #S.TACTICAL_IDS or #(list.resources or {}) > 0 or not S.is_builtin(list[3]) then return true end
  for at, entry in ipairs(baseAttacks) do
    if S.serialize(list[at]) ~= S.serialize(entry) then return true end
  end
  return false
end

function S.prepare_profiles(state)
  if type(state.profile_spells) ~= "table" then state.profile_spells = {} end
  for index = 1, #(state.profiles or {}) do
    local old = state.profile_spells[index]
    local spells = S.copy_list(old)
    if type(old) == "table" then
      spells.baseAttacksAdded = old.baseAttacksAdded == true
      spells.gmModifiers = Core.Modifiers.normalize_manual(old.gmModifiers)
      spells.combatSpellEffects = old.combatSpellEffects
      spells.combatControl = old.combatControl
      spells.combatVitality = old.combatVitality
      spells.combatConditions = old.combatConditions
      spells.levelPassives = Core.LevelPassives and Core.LevelPassives.normalize(old.levelPassives)
      spells.combatStatuses = old.combatStatuses
      spells.statusContext = old.statusContext
      spells.damageDefenses = old.damageDefenses and D.defenses(old.damageDefenses)
      spells.resources = Core.Resources.copy_list(old.resources)
      spells.resourceBuffs = Core.Resources.copy_buffs(old.resourceBuffs)
      local regeneration = old.resourceRegeneration
      if type(regeneration) == "table" and type(regeneration.combatId) == "string"
          and type(regeneration.round) == "number" and regeneration.round >= 1
          and regeneration.round < math.huge and regeneration.round == math.floor(regeneration.round) then
        spells.resourceRegeneration = { combatId = regeneration.combatId, round = regeneration.round }
      end
      local bonus = old.resourceBonus
      if type(bonus) == "table" and type(bonus.combatId) == "string" and type(bonus.round) == "number" then
        spells.resourceBonus = { combatId = bonus.combatId, round = bonus.round, used = bonus.used == true }
      end
    end
    seed_defaults(spells)
    state.profile_spells[index] = spells
    Core.Modifiers.bind(spells, state, index)
  end
end

function S.each_passive(state, callback)
  Core.Modifiers.each_passive(S.get_list(state), callback, state)
end

function S.passive_bonus(state, stat)
  local total = 0
  S.each_passive(state, function(effect) if effect.stat == stat then total = total + effect.value end end)
  return total
end

function S.movement_speed(state)
  return Core.Movement.clamp_speed((tonumber(state.movement_speed) or 100) + Core.Modifiers.total(S.get_list(state), "movement_speed", state))
end

function S.dodge_back_percent(state)
  local book = S.get_list(state)
  local base = Core.Resources.rear_dodge(book) or tonumber(state.dodge_back_percent) or 50
  return math.max(0, math.min(100, base + Core.Modifiers.total(book, "dodge_back_percent", state)))
end

function S.has_components(spell)
  for _, action in pairs(spell.actions or {}) do if action.damage and action.damage.components then return true end end
  return false
end

-- Temps de recharge partagés
function S.shared_cooldown_members(book, spell)
  local members = {}
  if not spell.sharedCooldownGroup then return members end
  for _, entry in ipairs(book.spells or book) do
    if entry.kind == "active" and entry.sharedCooldownGroup == spell.sharedCooldownGroup then members[#members + 1] = entry end
  end
  return members
end

-- Un temps de recharge partagé nécessite au moins deux sorts dans le même groupe.
local function clear_single_spell_groups(list)
  local counts = {}
  for _, entry in ipairs(list) do
    local group = entry.sharedCooldownGroup
    if group then counts[group] = (counts[group] or 0) + 1 end
  end
  for _, entry in ipairs(list) do
    local group = entry.sharedCooldownGroup
    if group and counts[group] < 2 then
      entry.sharedCooldownGroup, entry.sharedCooldownTurns = nil, nil
    end
  end
end

function S.configure_shared_cooldown(list, spell, peer, turns)
  if peer then
    local group = peer.sharedCooldownGroup or peer.id
    spell.sharedCooldownGroup, peer.sharedCooldownGroup = group, group
    for _, entry in ipairs(list) do
      if entry.sharedCooldownGroup == group then entry.sharedCooldownTurns = turns end
    end
  else spell.sharedCooldownGroup, spell.sharedCooldownTurns = nil, nil end
  clear_single_spell_groups(list)
end

local sharedSerial = 0
function S.new_shared_cooldown_group(list)
  local group, found
  repeat
    sharedSerial = sharedSerial + 1; group = "shared-" .. GetServerTime() .. "-" .. sharedSerial; found = false
    for _, entry in ipairs(list) do if entry.sharedCooldownGroup == group then found = true; break end end
  until not found
  return group
end

function S.configure_shared_cooldowns(list, spell, peers, turns)
  local selected, group = {}, spell.sharedCooldownGroup or S.new_shared_cooldown_group(list)
  for _, peer in ipairs(peers) do selected[peer] = true end
  for _, entry in ipairs(list) do
    if entry ~= spell and entry.sharedCooldownGroup == group and not selected[entry] then
      group = S.new_shared_cooldown_group(list); break
    end
  end
  if #peers > 0 then
    spell.sharedCooldownGroup, spell.sharedCooldownTurns = group, turns
    for _, peer in ipairs(peers) do peer.sharedCooldownGroup, peer.sharedCooldownTurns = group, turns end
  else spell.sharedCooldownGroup, spell.sharedCooldownTurns = nil, nil end
  -- Les sorts qui restent dans leur ancien groupe conservent leurs liens et leur temps de recharge partagé.
  clear_single_spell_groups(list)
end

function S.has_modifiers(spell)
  if (spell.damageBonus or 0) ~= 0 or next(spell.condition or {}) then return true end
  for _, effect in ipairs(spell.effects or {}) do if effect.stat == "hp_regen" or Core.Modifiers.is_extra(effect.stat) then return true end end
  for _, action in pairs(spell.actions or {}) do
    for _, effect in ipairs(action.modifiers or {}) do if Core.Modifiers.is_extra(effect.stat) then return true end end
  end
  return false
end

function S.has_protection_damage(spell)
  for _, action in pairs(spell.actions or {}) do
    if D.has_protection_hit(action.damage) then return true end
  end
  return false
end

function S.has_durability_dot(spell)
  for _, action in pairs(spell.actions or {}) do if action.dot and action.dot.durabilityOnly then return true end end
  return false
end

function S.has_tactics(spell)
  for _, action in pairs(spell.actions or {}) do
    if action.tactic or action.silenceType == "both" then return true end
  end
  return false
end

function S.has_states(spell)
  for _, action in pairs(spell.actions or {}) do
    if action.defense and action.defense.stat == "ANY" or action.statuses or action.selfStatuses or action.dispel or action.dispelSchool or action.dot and
        (action.dot.type == "feu" or action.dot.type == "saignement" or action.dot.type == "hemorragie") then return true end
  end
  for _, tag in ipairs(spell.damageTags or {}) do if tag == "hemorragie" then return true end end
  return false
end

function S.has_control(spell)
  for _, action in pairs(spell.actions or {}) do if action.dot or action.silence or action.controlStacks then return true end end
  return false
end

function S.has_periodic_range(spell)
  for _, action in pairs(spell.actions or {}) do
    if action.dot and (action.dot.minAmount or 0) > 0 or action.hot and (action.hot.minAmount or 0) > 0 then return true end
  end
  return false
end

function S.has_periodic(spell)
  for _, action in pairs(spell.actions or {}) do if action.dot or action.hot then return true end end
  return false
end

function S.has_rdb(spell)
  for _, action in pairs(spell.actions or {}) do if action.rdb then return true end end
  return false
end

function S.has_rcc(spell, ignoreResourceGain)
  if not spell then return false end
  if not spell.targeting and spell.damageType == "support" and spell.targetMode == "asterism_draw" then return true end
  local key = "double_critical_success"
  local action = spell.actions and spell.actions[key]
  return ((spell.outcomes and spell.outcomes[key] or "") ~= "" or spell.followups and spell.followups[key]
    or action and (action.damage or Core.SpellActions.has(action) or not ignoreResourceGain and action.resourceGain)) and true or false
end

function S.classify(hit, critCount, defCritCount, rccEnabled)
  if hit and rccEnabled and (tonumber(critCount) or 0) >= 2 then return "double_critical_success" end
  if hit then return (tonumber(critCount) or 0) > 0 and "critical_success" or "success" end
  return (tonumber(defCritCount) or 0) > 0 and "critical_failure" or "failure"
end

-- Encodage et lecture des sorts, y compris les anciens formats
function S.encode_fields(fields)
  local encoded = {}
  for index, value in ipairs(fields) do
    encoded[index] = tostring(value):gsub("[%%|:\r\n%z]", function(char) return string.format("%%%02X", char:byte()) end)
  end
  return table.concat(encoded, "|")
end

function S.decode_fields(text)
  if type(text) ~= "string" then return nil end
  local out = {}
  for field in (text .. "|"):gmatch("([^|]*)|") do
    out[#out + 1] = field:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
  end
  return out
end

local function append_follow(fields, follow)
  follow = follow or {}
  for _, value in ipairs({ follow.kind or "", follow.target or "", follow.min or "", follow.max or "" }) do
    fields[#fields + 1] = tostring(value)
  end
  fields[#fields + 1] = serialize_issues(follow.issues)
  fields[#fields + 1] = follow.section ~= nil and "1" .. follow.section or "0"
end

function S.serialize(entry, omitResourceGains, omitRange)
  local spell = S.normalize(entry)
  if not spell then return nil end
  local version = (spell.damageType == "custom" or #spell.damageTags > 0) and 6 or 5
  for _, action in pairs(spell.actions) do
    if action.resourceGain and not omitResourceGains then
      version = math.max(S.RESOURCE_GAIN_VERSION, version)
    end
    if D.has_protection_hit(action.damage) then version = S.PROTECTION_DAMAGE_VERSION
    elseif action.dot or action.hot then version = math.max(S.PERIODIC_ROLL_VERSION, version)
    elseif action.rdb then version = math.max(7, version)
    elseif action.damage then version = math.max(6, version) end
  end
  if S.has_periodic_range(spell) then version = S.PERIODIC_RANGE_VERSION end
  if S.has_durability_dot(spell) then version = S.DOT_DURABILITY_VERSION end
  if spell.castTurns > 0 or spell.cooldownTurns > 0 then version = S.TIMING_VERSION end
  if S.has_control(spell) then version = S.CONTROL_VERSION end
  if S.has_tactics(spell) then version = S.TACTICS_VERSION end
  if S.has_states(spell) then version = S.STATES_VERSION end
  if S.has_modifiers(spell) then version = S.MODIFIERS_VERSION end
  local projectile = D.has_tag(spell.damageTags, "projectile_distance")
  for _, effect in ipairs(spell.effects) do if effect.stat == "rd_projectile_distance" then projectile = true end end
  for _, action in pairs(spell.actions) do
    for _, effect in ipairs(action.modifiers or {}) do if effect.stat == "rd_projectile_distance" then projectile = true end end
  end
  if projectile then version = S.PROJECTILE_VERSION end
  if S.has_components(spell) then version = S.COMPONENTS_VERSION end
  if spell.sharedCooldownGroup then version = S.SHARED_COOLDOWN_VERSION end
  if spell.vigilance or spell.mentalAttack then version = S.VIGILANCE_VERSION end
  if spell.range and not omitRange and (not S.is_builtin(spell) or spell.range ~= "close") then version = S.RANGE_VERSION end
  if spell.targeting then version = S.TARGETING_VERSION end
  local fields = { version, spell.kind, spell.name, spell.description, spell.icon, spell.damageType, spell.enabled and "1" or "0" }
  for _, key in ipairs(S.BASE_OUTCOMES) do fields[#fields + 1] = spell.outcomes[key] end
  fields[#fields + 1] = tostring(#spell.effects)
  for _, effect in ipairs(spell.effects) do
    fields[#fields + 1], fields[#fields + 2] = effect.stat, tostring(effect.value)
  end
  fields[#fields + 1], fields[#fields + 2] = spell.id, Core.Support.serialize(spell.supportRanges) or ""
  for _, outcome in ipairs(S.BASE_OUTCOMES) do append_follow(fields, spell.followups[outcome]) end
  fields[#fields + 1] = spell.outcomes.double_critical_success
  append_follow(fields, spell.followups.double_critical_success)
  fields[#fields + 1] = spell.targetMode
  fields[#fields + 1] = Core.SpellActions.serialize_targets(spell.castTargets, spell.targeting ~= nil)
  for _, outcome in ipairs(S.OUTCOMES) do fields[#fields + 1] = Core.SpellActions.serialize(spell.actions[outcome]) end
  if version >= 6 then
    fields[#fields + 1], fields[#fields + 2] = spell.customRandId or "", D.encode_tags(spell.damageTags)
  end
  if version >= S.RESOURCE_GAIN_VERSION then
    for _, outcome in ipairs(S.OUTCOMES) do
      local gain = spell.actions[outcome].resourceGain
      fields[#fields + 1], fields[#fields + 2] = gain and gain.id or "", gain and gain.amount or ""
    end
  end
  if version >= S.TIMING_VERSION then
    fields[#fields + 1], fields[#fields + 2] = spell.castTurns, spell.cooldownTurns
  end
  if version >= S.TACTICS_VERSION then fields[#fields + 1] = spell.casterPhysicalRank end
  if version >= S.MODIFIERS_VERSION then fields[#fields + 1] = Core.Modifiers.encode_condition(spell.condition); fields[#fields + 1] = spell.damageBonus end
  if version >= S.SHARED_COOLDOWN_VERSION then
    fields[#fields + 1], fields[#fields + 2] = spell.sharedCooldownGroup or "", spell.sharedCooldownTurns or 0
  end
  if version >= S.VIGILANCE_VERSION then
    fields[#fields + 1] = spell.vigilance or spell.mentalAttack and "mental" or ""
  end
  if version >= S.RANGE_VERSION then fields[#fields + 1] = not omitRange and spell.range or "" end
  if spell.targeting then
    fields[#fields + 1] = Core.SpellActions.serialize_targeting(spell.targeting)
    fields[#fields + 1] = Core.SpellActions.serialize_targets(spell.castCenter and { spell.castCenter } or {}, true)
  end
  return S.encode_fields(fields)
end

function S.deserialize(text)
  if type(text) ~= "string" or #text > 20000 then return nil end
  local fields = S.decode_fields(text)
  local version = tonumber(fields[1])
  local withResourceGains = version == S.TARGETING_VERSION or version == S.RANGE_VERSION or version == S.VIGILANCE_VERSION or version == S.SHARED_COOLDOWN_VERSION or version == S.COMPONENTS_VERSION or version == S.PROJECTILE_VERSION or version == S.MODIFIERS_VERSION or fields[1] == tostring(S.RESOURCE_GAIN_VERSION) or fields[1] == tostring(S.PROTECTION_DAMAGE_VERSION) or fields[1] == tostring(S.PERIODIC_RANGE_VERSION) or fields[1] == tostring(S.DOT_DURABILITY_VERSION) or fields[1] == tostring(S.TIMING_VERSION) or fields[1] == tostring(S.CONTROL_VERSION) or fields[1] == tostring(S.TACTICS_VERSION) or fields[1] == tostring(S.STATES_VERSION)
  if not (withResourceGains or fields[1]:match("^[1-9]$")) or (fields[2] ~= "active" and fields[2] ~= "passive") then return nil end
  local extended = version >= 6
  local structured = extended or version == 4 or version == 5
  local extraFields = extended and 42 or structured and 40 or version == 3 and 26 or version == 2 and 18 or 0
  if withResourceGains then extraFields = extraFields + #S.OUTCOMES * 2 end
  if version >= S.TIMING_VERSION then extraFields = extraFields + 2 end
  if version >= S.TACTICS_VERSION then extraFields = extraFields + 1 end
  if version >= S.MODIFIERS_VERSION then extraFields = extraFields + 2 end
  if version >= S.SHARED_COOLDOWN_VERSION then extraFields = extraFields + 2 end
  if version >= S.VIGILANCE_VERSION then extraFields = extraFields + 1 end
  if version >= S.RANGE_VERSION then extraFields = extraFields + 1 end
  if version == S.TARGETING_VERSION then extraFields = extraFields + 2 end
  local count = tonumber(fields[12])
  if not count or count < 0 or count > S.MAX_EFFECTS or count ~= math.floor(count)
      or #fields ~= 12 + count * 2 + extraFields then return nil end
  local spell = { kind = fields[2], name = fields[3], description = fields[4], icon = fields[5],
    damageType = fields[6], enabled = fields[7] == "1", outcomes = {}, effects = {} }
  for index, key in ipairs(S.BASE_OUTCOMES) do spell.outcomes[key] = fields[7 + index] end
  for index = 1, count do spell.effects[index] = { stat = fields[11 + index * 2], value = fields[12 + index * 2] } end
  if fields[1] ~= "1" then
    local offset = 12 + count * 2
    spell.id, spell.followups = fields[offset + 1], {}
    if fields[1] ~= "2" and fields[offset + 2] ~= "" then
      spell.supportRanges = Core.Support.deserialize(fields[offset + 2])
      if not spell.supportRanges then return nil end
    end
    for index, outcome in ipairs(structured and S.OUTCOMES or S.BASE_OUTCOMES) do
      local start = offset + 2 + (index - 1) * (fields[1] ~= "2" and 6 or 4)
      if index == 5 then
        spell.outcomes.double_critical_success = fields[start + 1]
        start = start + 1
      end
      spell.followups[outcome] = { kind = fields[start + 1], target = fields[start + 2], min = fields[start + 3], max = fields[start + 4] }
      if fields[1] ~= "2" then
        local issues = deserialize_issues(fields[start + 5])
        if not issues then return nil end
        spell.followups[outcome].issues = issues
        local section = fields[start + 6]
        if section:sub(1, 1) == "1" then spell.followups[outcome].section = section:sub(2)
        elseif section ~= "0" then return nil end
        if spell.followups[outcome].kind == "roll" and not S.normalize_follow(spell.followups[outcome]) then return nil end
      end
    end
    if structured then
      spell.targetMode = fields[offset + 34]
      spell.castTargets = Core.SpellActions.deserialize_targets(fields[offset + 35], version == S.TARGETING_VERSION)
      if not Core.SpellActions.valid_mode(spell.targetMode) or not spell.castTargets then return nil end
      spell.actions = {}
      for index, outcome in ipairs(S.OUTCOMES) do
        local action = Core.SpellActions.deserialize(fields[offset + 35 + index], version < S.PERIODIC_ROLL_VERSION)
        if not action or version < S.STATES_VERSION and (action.defense and action.defense.stat == "ANY" or action.statuses or action.selfStatuses or action.dispelSchool or action.dot and action.dot.type == "hemorragie") or version < S.TACTICS_VERSION and (action.tactic or action.silenceType == "both") or version < S.CONTROL_VERSION and (action.silence or action.controlStacks) or version < S.PROTECTION_DAMAGE_VERSION and D.has_protection_hit(action.damage) then return nil end
        if version < S.PERIODIC_RANGE_VERSION and (action.dot and action.dot.minAmount > 0 or action.hot and action.hot.minAmount > 0) then return nil end
        if version < S.DOT_DURABILITY_VERSION and action.dot and action.dot.durabilityOnly then return nil end
        if version < S.COMPONENTS_VERSION and action.damage and action.damage.components then return nil end
        spell.actions[outcome] = action
      end
      if extended then
        local id = fields[offset + 41]
        if id ~= "" and not Core.valid_rand_id(id) then return nil end
        spell.customRandId, spell.damageTags = id, D.decode_tags(fields[offset + 42])
        if not spell.damageTags or spell.damageType == "custom" and id == "" then return nil end
      end
      if withResourceGains then
        for index, outcome in ipairs(S.OUTCOMES) do
          local at = offset + 42 + (index - 1) * 2
          local id, amount = fields[at + 1], fields[at + 2]
          if id ~= "" or amount ~= "" then
            local gain = Core.Resources.normalize_gain({ id = id, amount = amount })
            if not gain then return nil end
            spell.actions[outcome].resourceGain = gain
          end
        end
      end
    end
  end
  if version == S.TARGETING_VERSION then
    local center = Core.SpellActions.deserialize_targets(table.remove(fields), true)
    spell.targeting = Core.SpellActions.deserialize_targeting(table.remove(fields))
    if spell.kind ~= "active" or not spell.targeting or not center or #center > 1 then return end
    spell.castCenter = center[1]
  end
  if version >= S.RANGE_VERSION then
    local range = table.remove(fields)
    if range ~= "" or version == S.RANGE_VERSION then
      if spell.kind ~= "active" or not S.RANGE_PERCENT[range] then return nil end
      spell.range = range
    end
  end
  if version >= S.VIGILANCE_VERSION then
    local trait = table.remove(fields)
    if spell.kind == "passive" then
      spell.vigilance = S.vigilance_kind(trait)
      if not spell.vigilance then return nil end
    elseif trait == "mental" and (spell.damageType == "physical" or spell.damageType == "magic") then spell.mentalAttack = true
    elseif version < S.RANGE_VERSION or trait ~= "" then return nil end
  end
  if version >= S.SHARED_COOLDOWN_VERSION then
    spell.sharedCooldownTurns = S.turn_count(table.remove(fields))
    spell.sharedCooldownGroup = table.remove(fields)
    if not spell.sharedCooldownTurns then return nil end
    if version >= S.VIGILANCE_VERSION and spell.sharedCooldownGroup == "" and spell.sharedCooldownTurns == 0 then
      spell.sharedCooldownGroup, spell.sharedCooldownTurns = nil, nil
    elseif spell.sharedCooldownTurns == 0 then return nil end
  end
  if version >= S.MODIFIERS_VERSION then
    spell.damageBonus = Core.Modifiers.integer(table.remove(fields), -1000000, 1000000)
    if not spell.damageBonus then return nil end
    spell.condition = Core.Modifiers.decode_condition(table.remove(fields))
    if not spell.condition then return nil end
  end
  if version >= S.TIMING_VERSION then
    local tail = #fields - (version >= S.TACTICS_VERSION and 1 or 0)
    spell.castTurns, spell.cooldownTurns = S.turn_count(fields[tail - 1]), S.turn_count(fields[tail])
    if spell.castTurns == nil or spell.cooldownTurns == nil then return nil end
  end
  if version >= S.TACTICS_VERSION then
    spell.casterPhysicalRank = tonumber(fields[#fields])
    if not spell.casterPhysicalRank or spell.casterPhysicalRank < 1 or spell.casterPhysicalRank > 3 or spell.casterPhysicalRank ~= math.floor(spell.casterPhysicalRank) then return nil end
  end
  return S.normalize(spell)
end

function S.split_payload(payload, limit)
  local chunks = {}
  while #payload > 0 do
    local part = Core.Text.utf8_prefix(payload, limit or 170)
    if part == "" then return nil end
    chunks[#chunks + 1] = part
    payload = payload:sub(#part + 1)
  end
  return chunks
end
