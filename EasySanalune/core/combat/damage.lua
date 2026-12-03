-- Calcul des dégâts et des protections pour les joueurs et les mobs.

local Core = _G.EasySanaluneCore
local D = {}
Core.Damage = D

D.TAGS = { "physique", "contondant", "tranchant", "perforant", "siege", "saignement", "acide", "poison",
  "sonique", "magique", "feu", "froid", "chaos", "sacre", "mort", "vie", "foudre", "vide", "hemorragie", "projectile_distance", "arcane" }
local tagIndex = {}
for index, tag in ipairs(D.TAGS) do tagIndex[tag] = index end
D.DOT_TYPES = { "saignement", "poison", "froid", "feu", "mort", "magique", "hemorragie", "arcane" }
local dotTypes = {}
for _, kind in ipairs(D.DOT_TYPES) do dotTypes[kind] = true end
local outcomes = Core.Support.OUTCOMES

function D.reduction(value)
  local n = tonumber(value)
  if n and n >= -1000000 and n <= 1000000 and n == math.floor(n) then return n end
end

function D.family(tag)
  if tag == "projectile_distance" then return nil end
  if tag == "hemorragie" then return "physique" end
  local index = tagIndex[tag]
  if index then return index < tagIndex.magique and "physique" or "magique" end
end

function D.has_tag(tags, wanted)
  for _, tag in ipairs(tags or {}) do if tag == wanted then return true end end
  return false
end

-- Une famille couvre ses sous-types. Le saignement contourne la RD physique,
-- mais reste physique pour les rangs de boss et les contrôles.
function D.matches(rule, tag, resistance)
  return rule == tag or rule == "saignement" and tag == "hemorragie"
    or rule == D.family(tag) and not (resistance and (tag == "saignement" or tag == "hemorragie") and rule == "physique")
end

function D.control_threshold(defenses, tags, nature)
  local threshold = 1
  for rule, rank in pairs(D.defenses(defenses).bossRanks) do
    for _, tag in ipairs(tags or {}) do
      local matches = D.matches(rule, tag)
      if nature and (rule == "physique" or rule == "magique") then matches = rule == (nature == "physical" and "physique" or "magique") end
      if matches then threshold = math.max(threshold, rank) end
    end
  end
  return threshold
end

function D.resistance(defenses, tags, nature)
  local selected
  for rule, amount in pairs(defenses.resists or {}) do
    for _, tag in ipairs(tags or {}) do
      local matches = D.matches(rule, tag, true)
      if nature and (rule == "physique" or rule == "magique") then
        matches = rule == (nature == "physical" and "physique" or "magique") and tag ~= "saignement" and tag ~= "hemorragie"
      end
      if matches and amount ~= 0 then
        -- Conserver la meilleure RD ; en l'absence de résistance positive,
        -- retenir la vulnérabilité la plus forte, sans additionner les étiquettes.
        if selected == nil or amount >= 0 and (selected < 0 or amount > selected)
            or amount < 0 and selected < 0 and amount < selected then selected = amount end
      end
    end
  end
  return selected or 0
end

function D.amount(value)
  local n = tonumber(value)
  if n and n >= 0 and n <= 1000000 and n == math.floor(n) then return n end
end

function D.normalize_tags(value)
  if type(value) ~= "table" then return nil end
  local selected, tags = {}, {}
  for _, tag in ipairs(value) do
    if not tagIndex[tag] then return nil end
    selected[tag] = true
  end
  for _, tag in ipairs(D.TAGS) do if selected[tag] then tags[#tags + 1] = tag end end
  return tags
end

function D.encode_tags(value)
  local mask = 0
  for _, tag in ipairs(D.normalize_tags(value or {}) or {}) do mask = mask + 2 ^ (tagIndex[tag] - 1) end
  return string.format("%x", mask)
end

function D.decode_tags(text)
  if type(text) ~= "string" or not text:match("^%x+$") or #text > math.ceil(#D.TAGS / 4) then return nil end
  local mask = tonumber(text, 16)
  if mask >= 2 ^ #D.TAGS then return nil end
  local tags = {}
  for _, tag in ipairs(D.TAGS) do
    if mask % 2 == 1 then tags[#tags + 1] = tag end
    mask = math.floor(mask / 2)
  end
  return tags
end

-- Dégâts périodiques
function D.normalize_periodic_range(value)
  if type(value) ~= "table" then return nil end
  local minAmount, maxAmount = D.amount(value.minAmount or 0), D.amount(value.maxAmount)
  local turns = D.amount(value.turns)
  if not minAmount or not maxAmount or maxAmount == 0 or minAmount > maxAmount or not turns or turns == 0 or turns > 198 then return nil end
  return { minAmount = minAmount, maxAmount = maxAmount, turns = turns }
end

function D.parse_periodic_range(text, turns)
  local range = Core.Support.parse_range(text)
  if not range then return nil end
  if not tostring(text):find("%-") then range.min = 0 end
  return D.normalize_periodic_range({ minAmount = range.min, maxAmount = range.max, turns = turns })
end

function D.format_periodic_range(effect)
  return effect and tostring(effect.minAmount or 0) .. "-" .. tostring(effect.maxAmount) or ""
end

function D.normalize_dot(value)
  if type(value) ~= "table" then return nil end
  local kind, maxAmount = value.type, value.maxAmount
  -- Les anciens DoT stockaient un dégât fixe et acceptaient toutes les étiquettes.
  if maxAmount == nil and value.amount ~= nil and tagIndex[kind] then
    maxAmount = value.amount
    if not dotTypes[kind] then kind = "magique" end
  end
  if not dotTypes[kind] then return nil end
  local indefinite = (kind == "saignement" or kind == "hemorragie" or kind == "feu") and tonumber(value.turns) == 0
  local dot = D.normalize_periodic_range({ minAmount = value.minAmount, maxAmount = maxAmount or (kind == "hemorragie" and 2 or 1), turns = indefinite and 1 or value.turns })
  if dot and indefinite then dot.turns = 0 end
  if not dot then return nil end
  dot.type = kind
  if value.durabilityOnly ~= nil and type(value.durabilityOnly) ~= "boolean" then return nil end
  dot.pierceArmor, dot.pierceBarrier = true, true
  dot.durabilityOnly = value.durabilityOnly == true and kind ~= "saignement" and kind ~= "hemorragie"
  if kind == "saignement" or kind == "hemorragie" then
    dot.minAmount, dot.maxAmount = 0, kind == "hemorragie" and 2 or 1
  end
  return dot
end

function D.encode_dot(dot)
  local pierce = 3 + (dot.durabilityOnly and 4 or 0)
  local fields = { dot.type, dot.maxAmount, dot.turns, pierce }
  if (dot.minAmount or 0) > 0 then fields[5] = dot.minAmount end
  return table.concat(fields, ",")
end

function D.decode_dot(text, legacy)
  local kind, maxAmount, turns, flags = tostring(text or ""):match("^(%a+),(%d+),(%d+),([0-7])$")
  local minAmount
  if not flags and not legacy then
    kind, maxAmount, turns, flags, minAmount = tostring(text or ""):match("^(%a+),(%d+),(%d+),([0-7]),(%d+)$")
  end
  if not flags then return nil end
  flags = tonumber(flags)
  if legacy and flags >= 4 then return nil end
  local dot = { type = kind, minAmount = minAmount, turns = turns, durabilityOnly = flags >= 4 }
  if legacy then dot.amount = maxAmount else dot.maxAmount = maxAmount end
  return D.normalize_dot(dot)
end

-- Composantes et pertes directes
function D.normalize_components(value)
  if type(value) ~= "table" or #value ~= 2 then return nil end
  local components, total = {}, 0
  for _, entry in ipairs(value) do
    if type(entry) ~= "table" then return nil end
    local amount, tags = D.amount(entry.amount), D.normalize_tags(entry.tags)
    local critical = D.amount(entry.critical or 0)
    if not amount or not critical or critical > amount or not tags or #tags == 0
        or entry.nature ~= "physical" and entry.nature ~= "magic" then return nil end
    components[#components + 1] = { amount = amount, tags = tags, nature = entry.nature, critical = critical }
    total = total + amount
  end
  if total > 1000000 then return nil end
  return components, total
end

function D.encode_components(value)
  local components = D.normalize_components(value)
  if not components then return nil end
  local fields = {}
  for _, part in ipairs(components) do
    fields[#fields + 1] = table.concat({ part.amount, D.encode_tags(part.tags), part.nature == "physical" and "p" or "m", part.critical }, ",")
  end
  return table.concat(fields, ";")
end

function D.decode_components(text)
  if type(text) ~= "string" or #text > 100 then return nil end
  local components = {}
  for field in (text .. ";"):gmatch("([^;]*);") do
    local amount, mask, nature, critical = field:match("^(%d+),(%x+),([pm]),(%d+)$")
    if not amount then return nil end
    components[#components + 1] = { amount = amount, tags = D.decode_tags(mask), nature = nature == "p" and "physical" or "magic", critical = critical }
  end
  return D.normalize_components(components)
end

function D.components_text(components)
  local L, parts = _G.EasySanaluneLocale.get, {}
  for _, part in ipairs(components) do
    local tags = {}
    for _, tag in ipairs(part.tags) do tags[#tags + 1] = L("damage_tag_" .. tag) end
    parts[#parts + 1] = L("damage_component_summary", part.amount, table.concat(tags, "/"), L("damage_nature_" .. part.nature))
  end
  return table.concat(parts, " + ")
end

function D.normalize_hit(value)
  if type(value) ~= "table" then return nil end
  local target, self = D.amount(value.target or 0), D.amount(value.self or 0)
  local durability, barrier = D.amount(value.durability or 0), D.amount(value.barrier or 0)
  if not target or not self or not durability or not barrier then return nil end
  local hit = { target = target, self = self, durability = durability, barrier = barrier,
    pierceArmor = value.pierceArmor == true, pierceBarrier = value.pierceBarrier == true, useText = value.useText == true }
  if value.components ~= nil then
    local components, total = D.normalize_components(value.components)
    if not components or total ~= target or hit.useText then return nil end
    hit.components = components
  end
  return hit
end

function D.has_protection_hit(hit)
  return hit and ((hit.durability or 0) > 0 or (hit.barrier or 0) > 0) or false
end

function D.has_target_hit(hit)
  return hit and ((hit.target or 0) > 0 or D.has_protection_hit(hit)) or false
end

function D.has_hit(hit)
  return D.has_target_hit(hit) or hit and hit.self > 0 or false
end

function D.encode_hit(hit)
  local flags = (hit.pierceArmor and 1 or 0) + (hit.pierceBarrier and 2 or 0) + (hit.useText and 4 or 0)
  local fields = { hit.target, hit.self, flags }
  if D.has_protection_hit(hit) then fields[4], fields[5] = hit.durability or 0, hit.barrier or 0 end
  local text = table.concat(fields, ",")
  return hit.components and text .. ";C1;" .. D.encode_components(hit.components) or text
end

function D.decode_hit(text)
  text = tostring(text or "")
  local base, extension = text:match("^(.-);C1;(.+)$")
  local components
  if base then
    components = D.decode_components(extension)
    if not components then return nil end
    text = base
  end
  local target, self, flags, durability, barrier = text:match("^(%d+),(%d+),([0-7]),(%d+),(%d+)$")
  if not flags then target, self, flags = text:match("^(%d+),(%d+),([0-7])$") end
  if not flags then return nil end
  flags = tonumber(flags)
  return D.normalize_hit({ target = target, self = self, durability = durability, barrier = barrier, components = components,
    pierceArmor = flags % 2 == 1, pierceBarrier = flags % 4 >= 2, useText = flags >= 4 })
end

-- Reconnaît les instructions autonomes dans le texte des issues.
local function damage_instruction(line)
  line = Core.Text.trim(line):gsub("’", "'"):gsub("É", "é"):gsub("À", "à"):gsub("Â", "â")
  line = Core.Text.fold_accents(line):gsub("[.!]%s*$", ""):gsub("%s+", " ")
  local verb, count, rest = line:match("^(.-) (%d+) (.+)$")
  local amount = D.amount(count)
  if not amount then return end
  rest = rest:gsub("^points? de ", "")
  if not rest:match("^degats?%f[%A]") then return end
  local suffix = rest:gsub("^degats?", "")
  if verb == "inflige" and (suffix == "" or suffix == " au mob" or suffix == " au monstre" or suffix == " a la cible") then
    return "target", amount
  elseif verb == "s'inflige" and suffix == "" then
    return "self", amount
  end
end

function D.hit_from_text(text)
  local hit = { target = 0, self = 0, pierceArmor = false, pierceBarrier = false }
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    local destination, amount = damage_instruction(line)
    if destination then hit[destination] = math.min(1000000, hit[destination] + amount) end
  end
  if D.has_hit(hit) then return hit end
end

function D.without_damage_instructions(text)
  local lines = {}
  for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
    if not damage_instruction(line) then lines[#lines + 1] = line end
  end
  return Core.Text.trim(table.concat(lines, "\n"))
end

function D.spell_hit(spell, outcome)
  local action = spell.actions and spell.actions[outcome]
  local hit = action and action.damage
  if hit and not hit.useText then return hit end
  local fromText = D.hit_from_text(spell.outcomes and spell.outcomes[outcome])
  if fromText and hit then
    fromText.pierceArmor, fromText.pierceBarrier = hit.pierceArmor, hit.pierceBarrier
    fromText.durability, fromText.barrier = hit.durability, hit.barrier
  end
  return fromText or D.has_protection_hit(hit) and hit or nil
end

function D.hit_result(hit, normalHit, extraCrits)
  if not D.has_hit(hit) then return nil end
  local result = D.normalize_hit(hit)
  local extra = math.max(0, extraCrits or 0)
  if hit.target > 0 then result.target = math.min(1000000, hit.target + extra) end
  if hit.self > 0 then result.self = math.min(1000000, hit.self + extra) end
  result.targetCritical = normalHit and math.max(0, result.target - (normalHit.target or 0)) or 0
  result.selfCritical = normalHit and math.max(0, result.self - (normalHit.self or 0)) or 0
  if result.components then
    result.components[1].amount = result.components[1].amount + result.target - hit.target
    local remaining = result.targetCritical
    for index, part in ipairs(result.components) do
      local normal = normalHit and normalHit.components and normalHit.components[index]
      part.critical = math.min(remaining, math.max(0, part.amount - (normal and normal.amount or part.amount)))
      remaining = remaining - part.critical
    end
    for _, part in ipairs(result.components) do
      local extraCritical = math.min(remaining, part.amount - part.critical)
      part.critical, remaining = part.critical + extraCritical, remaining - extraCritical
    end
  end
  return result
end

local function with_damage_bonus(spell, outcome, result)
  if result and result.target > 0 and (outcome == "success" or outcome == "critical_success" or outcome == "double_critical_success") then
    local before = result.target
    result.target = math.max(0, math.min(1000000, result.target + (spell.damageBonus or 0)))
    if result.components then
      local delta = result.target - before
      for _, part in ipairs(result.components) do
        local applied = delta >= 0 and delta or math.max(delta, -part.amount)
        part.amount = part.amount + applied
        part.critical = math.min(part.critical, part.amount)
        delta = delta - applied
      end
    end
    result.targetCritical = math.min(result.target, result.targetCritical or 0)
    if result.components then
      result.targetCritical = 0
      for _, part in ipairs(result.components) do result.targetCritical = result.targetCritical + part.critical end
    end
  end
  return result
end

function D.resolve_spell_hit(spell, outcome, critCount)
  local hit = D.spell_hit(spell, outcome)
  if outcome == "critical_success" or outcome == "double_critical_success" then
    local tier = outcome == "double_critical_success" and 2 or 1
    if tier == 2 and not hit then
      hit, tier = D.spell_hit(spell, "critical_success"), 1
      local override = spell.actions and spell.actions[outcome] and spell.actions[outcome].damage
      if hit and override then
        hit = D.normalize_hit(hit)
        hit.pierceArmor, hit.pierceBarrier = override.pierceArmor, override.pierceBarrier
      end
    end
    return with_damage_bonus(spell, outcome, D.hit_result(hit, D.spell_hit(spell, "success") or {}, (critCount or tier) - tier))
  elseif outcome == "critical_failure" then
    return D.hit_result(hit, D.spell_hit(spell, "failure") or {})
  end
  return with_damage_bonus(spell, outcome, D.hit_result(hit))
end

function D.double_vigilance_damage(hit)
  if hit.components then
    hit.target, hit.targetCritical = 0, 0
    for _, component in ipairs(hit.components) do
      component.amount = math.min(1000000 - hit.target, component.amount * 2)
      component.critical = math.min(component.amount, (component.critical or 0) * 2)
      hit.target = hit.target + component.amount
      hit.targetCritical = hit.targetCritical + component.critical
    end
  else
    hit.target = math.min(1000000, hit.target * 2)
    hit.targetCritical = math.min(hit.target, (hit.targetCritical or 0) * 2)
  end
end

function D.spell_has_damage(spell)
  if spell.kind ~= "active" then return false end
  for _, outcome in ipairs(outcomes) do if D.has_hit(D.spell_hit(spell, outcome)) then return true end end
  return false
end

function D.normalize_rand(value)
  if type(value) ~= "table" or type(value.outcomes) ~= "table" then return nil end
  local tags = D.normalize_tags(value.tags)
  if not tags or #tags == 0 then return nil end
  local hits = {}
  for _, outcome in ipairs(outcomes) do
    local raw = value.outcomes[outcome]
    if raw ~= nil then
      local hit = D.normalize_hit(raw)
      if not hit or hit.useText or hit.components then return nil end
      if D.has_hit(hit) then hits[outcome] = hit end
    end
  end
  if next(hits) then return { tags = tags, outcomes = hits } end
end

function D.encode_rand(value)
  local config = D.normalize_rand(value)
  if not config then return nil end
  local fields = { D.encode_tags(config.tags) }
  for index, outcome in ipairs(outcomes) do
    local hit = config.outcomes[outcome]
    if hit then fields[#fields + 1] = index .. "," .. D.encode_hit(hit) end
  end
  return table.concat(fields, ";")
end

function D.decode_rand(text)
  if type(text) ~= "string" or #text > 210 then return nil end
  local mask, tail = text:match("^([^;]+);(.+)$")
  local config = { tags = D.decode_tags(mask), outcomes = {} }
  if not tail or not config.tags or #config.tags == 0 then return nil end
  for field in (tail .. ";"):gmatch("([^;]*);") do
    local index, values = field:match("^([1-5]),(.+)$")
    local outcome = index and outcomes[tonumber(index)]
    local hit = D.decode_hit(values)
    if not outcome or config.outcomes[outcome] or not D.has_hit(hit) or hit.useText then return nil end
    config.outcomes[outcome] = hit
  end
  return config
end

-- RDB, barrière et résistances
function D.debuff_rank(value)
  local rank = tonumber(value)
  if rank == 2 or rank == 3 then return rank end
end

function D.defenses(value)
  local raw = type(value) == "table" and value or {}
  local legacyRdb = D.amount(raw.rdb) or 0
  local physical = D.amount(raw.rdb_physical) or legacyRdb
  local magic = D.amount(raw.rdb_magic) or legacyRdb
  local maximum = D.amount(raw.barrier_max) or 0
  local resists, ranks = {}, {}
  if type(raw.resists) == "table" then
    for _, tag in ipairs(D.TAGS) do
      local amount = D.reduction(raw.resists[tag])
      if amount and amount ~= 0 then resists[tag] = amount end
    end
  end
  if type(raw.bossRanks) == "table" then
    for _, tag in ipairs(D.TAGS) do
      local rank = tonumber(raw.bossRanks[tag])
      if rank == 2 or rank == 3 then ranks[tag] = rank end
    end
  end
  -- Les anciens clients reçoivent uniquement la réduction commune aux deux natures.
  return { rdb = math.min(physical, magic), rdb_physical = physical, rdb_magic = magic,
    rdb_common = D.amount(raw.rdb_common) or 0, barrier_max = maximum,
    barrier_current = math.min(maximum, D.amount(raw.barrier_current) or maximum), resists = resists,
    bossRanks = ranks, debuffRank = D.debuff_rank(raw.debuffRank) }
end

function D.encode_defenses(value)
  local defenses = D.defenses(value)
  if defenses.rdb_common == 0 and defenses.rdb_physical == 0 and defenses.rdb_magic == 0 and defenses.barrier_max == 0
      and not next(defenses.resists) and not next(defenses.bossRanks) then return nil end
  local fields = { defenses.rdb, defenses.barrier_current, defenses.barrier_max }
  if defenses.rdb_physical ~= defenses.rdb_magic then
    fields[#fields + 1] = "p=" .. defenses.rdb_physical
    fields[#fields + 1] = "m=" .. defenses.rdb_magic
  end
  if defenses.rdb_common > 0 then fields[#fields + 1] = "g=" .. defenses.rdb_common end
  for index, tag in ipairs(D.TAGS) do
    if defenses.resists[tag] then fields[#fields + 1] = index .. "=" .. defenses.resists[tag] end
    if defenses.bossRanks[tag] then fields[#fields + 1] = "b" .. index .. "=" .. defenses.bossRanks[tag] end
  end
  return table.concat(fields, ",")
end

function D.decode_defenses(text)
  local rdb, current, maximum, tail = tostring(text or ""):match("^(%d+),(%d+),(%d+)(.*)$")
  rdb, current, maximum = D.amount(rdb), D.amount(current), D.amount(maximum)
  if not rdb or not current or not maximum or current > maximum then return nil end
  local physical, magic, rest = tail:match("^,p=(%d+),m=(%d+)(.*)$")
  if physical then
    physical, magic, tail = D.amount(physical), D.amount(magic), rest
    if not physical or not magic then return nil end
  end
  local common, remaining = tail:match("^,g=(%d+)(.*)$")
  if common then
    common, tail = D.amount(common), remaining
    if not common then return nil end
  end
  local resists, ranks = {}, {}
  while tail ~= "" do
    local boss, index, raw, rest = tail:match("^,(b?)(%d+)=([%-]?%d+)(.*)$")
    local tag, amount = D.TAGS[tonumber(index) or 0], D.reduction(raw)
    local values = boss == "b" and ranks or resists
    if not tag or not amount or values[tag] ~= nil or boss == "b" and amount ~= 2 and amount ~= 3 then return nil end
    values[tag], tail = amount, rest
  end
  return D.defenses({ rdb = rdb, rdb_common = common, rdb_physical = physical, rdb_magic = magic,
    barrier_current = current, barrier_max = maximum, resists = resists, bossRanks = ranks })
end

function D.profile_defenses(state, index)
  return D.defenses(Core.Spells.get_list(state, index).damageDefenses)
end

function D.barrier_status(value, effectTarget, entity)
  local defenses = Core.Modifiers.defenses(value, effectTarget, entity)
  local current, maximum = Core.CombatEffects.barrier_totals(effectTarget)
  return { rdb = defenses.rdb, rdb_physical = defenses.rdb_physical, rdb_magic = defenses.rdb_magic,
    barrier_current = defenses.barrier_current + current,
    barrier_max = defenses.barrier_max + maximum }
end

function D.player_barrier_status(state)
  local list = Core.Spells.get_list(state)
  return D.barrier_status(list.damageDefenses, list)
end

D.SURVIVAL_FIELDS = { "hit_points", "unconscious_at", "armor_type", "armor_heavy_penalty", "durability_current", "durability_max", "durability_infinite", "rda", "rda_crit" }

function D.apply(entity, defenses, amount, tags, hit, criticalDamage, effectTarget)
  local before = Core.get_survival_snapshot(entity, effectTarget)
  if hit.components then
    local result = { hp = 0, durability = 0, barrier = 0, barrierAbsorbed = 0, rd = 0, rda = 0, rdaCrit = 0, rdb = 0,
      armorType = before.armor_type, components = hit.components }
    for index, part in ipairs(hit.components) do
      local partHit = { pierceArmor = hit.pierceArmor, pierceBarrier = hit.pierceBarrier,
        statusNature = part.nature, durabilityOnly = hit.durabilityOnly }
      if index == #hit.components then partHit.durability, partHit.barrier = hit.durability, hit.barrier end
      local partTags = D.normalize_tags(part.tags)
      if D.has_tag(tags, "projectile_distance") and not D.has_tag(partTags, "projectile_distance") then
        partTags[#partTags + 1] = "projectile_distance"
      end
      local applied = D.apply(entity, defenses, part.amount, partTags, partHit, part.critical, effectTarget)
      for _, key in ipairs({ "hp", "durability", "barrier", "barrierAbsorbed", "rd", "rda", "rdaCrit", "rdb" }) do
        result[key] = result[key] + applied[key]
      end
    end
    result.hpRemaining = entity.hit_points
    result.defeated = not Core.is_unconscious(before, effectTarget) and Core.is_unconscious(entity, effectTarget)
    return result
  end
  local durabilityOnly = hit.durabilityOnly == true
  local states = Core.Statuses
  local flags = states and states.flags(effectTarget or entity) or {}
  local nature = hit.statusNature
  if not nature then
    for _, tag in ipairs(tags or {}) do if D.family(tag) == "magique" then nature = "magic"; break else nature = "physical" end end
  end
  if nature == "physical" and flags.intangible or nature == "magic" and flags.nullifying then
    return { hp = 0, durability = 0, barrier = 0, barrierAbsorbed = 0, rd = amount, rda = 0, rdaCrit = 0, rdb = 0,
      hpRemaining = before.hit_points, defeated = false, armorType = before.armor_type, immune = true }
  end
  local projectileRD = flags.prone and D.has_tag(tags, "projectile_distance") and 1 or 0
  local effective = Core.Modifiers.defenses(defenses, effectTarget, entity)
  local specificRD = D.resistance(effective, tags, hit.statusNature)
  local resistance = amount > 0 and math.min(amount, (specificRD < 0 and amount * specificRD or specificRD) + projectileRD) or 0
  local incoming = amount - resistance
  local status = D.barrier_status(defenses, effectTarget, entity)
  if flags.drained then status.barrier_current = 0 end
  -- « Perce RDB » ignore la réduction permanente et la réserve de barrière.
  local pierceRdb = hit.pierceBarrier or D.has_tag(tags, "saignement") or D.has_tag(tags, "hemorragie")
  local absorbedBarrier = not durabilityOnly and not pierceRdb and not hit.bypassBarrier
    and math.min(status.barrier_current, incoming) or 0
  local barrierLoss = math.min(status.barrier_current, absorbedBarrier + (hit.barrier or 0))
  -- La RDB de la fiche réduit chaque coup sans se consommer ni exiger de barrière.
  local matchingRdb = nature == "magic" and status.rdb_magic or status.rdb_physical
  local rdb = not durabilityOnly and not pierceRdb and not flags.drained
    and math.min(matchingRdb, incoming - absorbedBarrier) or 0
  local afterProtection = incoming - absorbedBarrier - rdb
  local baseArmor = before.armor_type ~= "nue"
    and (before.durability_infinite or before.durability_current > 0)
  local armor = not durabilityOnly and not hit.pierceArmor and baseArmor
  local passives = Core.LevelPassives
  local natural, naturalCritical, bonusCrit
  if passives then natural, naturalCritical, bonusCrit = passives.armor(effectTarget, baseArmor) end
  local normalReduction, criticalReduction = 0, 0
  if not durabilityOnly and not hit.pierceArmor and not flags.open then
    local normalBonus = natural and natural > 0 and 1 or 0
    local criticalBonus = bonusCrit or (naturalCritical and naturalCritical > 0 and 1 or 0)
    normalReduction, criticalReduction = Core.Modifiers.armor_reductions(before, effectTarget, entity, normalBonus, criticalBonus)
  end
  local rda = math.min(normalReduction, afterProtection)
  local durabilityLoss = (durabilityOnly and incoming or armor and afterProtection or 0) + (hit.durability or 0)

  local criticalIncoming = (criticalDamage or 0) * (specificRD < 0 and 1 - specificRD or 1)
  local rdaCrit = math.min(criticalReduction, criticalIncoming, afterProtection - rda)
  if barrierLoss > 0 then
    local baseLoss = Core.CombatEffects.spend_barrier(effectTarget, barrierLoss)
    defenses.barrier_current = defenses.barrier_current - baseLoss
  end
  entity.hit_points = before.hit_points - (durabilityOnly and 0 or afterProtection - rda - rdaCrit)
  local tookDamage = entity.hit_points < before.hit_points
  if natural then
    passives.wear_armor(effectTarget, "naturalArmor", natural,
      hit.pierceArmor and 0 or (durabilityOnly and incoming or afterProtection) + (hit.durability or 0), tookDamage)
  end
  if naturalCritical then
    passives.wear_armor(effectTarget, "criticalArmor", naturalCritical,
      not hit.pierceArmor and not durabilityOnly and math.min(criticalIncoming, afterProtection - rda) or 0, tookDamage)
  end
  durabilityLoss = Core.apply_durability_loss(entity, durabilityLoss, effectTarget).lost
  Core.normalize_survival_data(entity, effectTarget)
  return { hp = before.hit_points - entity.hit_points, durability = durabilityLoss, barrier = barrierLoss, barrierAbsorbed = absorbedBarrier,
    rd = resistance, rda = rda, rdaCrit = rdaCrit, rdb = rdb, hpRemaining = entity.hit_points,
    defeated = not Core.is_unconscious(before, effectTarget) and Core.is_unconscious(entity, effectTarget), armorType = before.armor_type }
end
