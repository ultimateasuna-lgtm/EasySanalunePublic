-- Préparation des profils, des rands et des fiches de personnage.

local Core = _G.EasySanaluneCore or {}
_G.EasySanaluneCore = Core
local Text = Core.Text or {}

local BASIC_SECTION_NAME = "Fiche basique"

local function trim(text)
  if Text.trim then
    return Text.trim(text)
  end
  local raw = tostring(text or "")
  raw = string.gsub(raw, "^%s+", "")
  raw = string.gsub(raw, "%s+$", "")
  return raw
end

local function sanitize_single_line(text)
  if Text.sanitize_single_line then
    return Text.sanitize_single_line(text)
  end
  local raw = tostring(text or "")
  raw = string.gsub(raw, "[\r\n]", " ")
  return raw
end

local function infer_rand_role_from_name(value)
  local raw = tostring(value or "")
  if Text.normalize_name then
    raw = Text.normalize_name(raw)
  else
    raw = string.lower(trim(raw))
    raw = string.gsub(raw, "[éèêë]", "e")
    raw = string.gsub(raw, "[àâä]", "a")
    raw = string.gsub(raw, "[îï]", "i")
    raw = string.gsub(raw, "[ôö]", "o")
    raw = string.gsub(raw, "[ùûü]", "u")
    raw = string.gsub(raw, "[^%w%s]", "")
    raw = string.gsub(raw, "%s+", " ")
    raw = trim(raw)
  end

  if raw == "soutien" or raw == "support" or raw == "sout" then
    return "support"
  end
  if raw == "defense physique" or raw == "defense magique" or raw == "esquive" or raw == "dodge" then
    return "defensive"
  end
  return "offensive"
end

local function normalize_rand_role(value, nameFallback)
  local key = string.lower(trim(tostring(value or "")))
  if key == "sout" then
    return "support"
  end
  if key == "offensive" or key == "support" or key == "defensive" then
    return key
  end
  return infer_rand_role_from_name(nameFallback)
end

local function is_non_negative_integer(value)
  return value and value >= 0 and math.floor(value) == value
end

-- Rands, catégories et issues
function Core.copy_outcomes(outcomes)
  local copied = {}
  if type(outcomes) ~= "table" then
    return copied
  end

  for k, v in pairs(outcomes) do
    local idx = tonumber(k)
    if is_non_negative_integer(idx) then
      local text = sanitize_single_line(v)
      if text ~= "" then
        local safeIdx = idx
        if safeIdx ~= nil then
          copied[safeIdx] = text
        end
      end
    end
  end

  return copied
end

function Core.copy_outcome_follow(follow)
  local copied = {}
  if type(follow) ~= "table" then
    return copied
  end

  for k, v in pairs(follow) do
    local idx = tonumber(k)
    if is_non_negative_integer(idx) then
      local name = sanitize_single_line(v)
      if name ~= "" then
        copied[idx] = name
      end
    end
  end

  return copied
end

function Core.copy_outcome_ranges(ranges)
  local copied = {}
  if type(ranges) ~= "table" then
    return copied
  end

  for i = 1, #ranges do
    local entry = ranges[i]
    if type(entry) == "table" then
      local minVal = tonumber(entry.min)
      local maxVal = tonumber(entry.max)
      local text = sanitize_single_line(entry.text)
      if is_non_negative_integer(minVal) and is_non_negative_integer(maxVal) and text ~= "" then
        if minVal > maxVal then
          minVal, maxVal = maxVal, minVal
        end
        local rangeEntry = { min = minVal, max = maxVal, text = text }
        local followName = sanitize_single_line(entry.follow)
        if followName ~= "" then
          rangeEntry.follow = followName
        end
        table.insert(copied, rangeEntry)
      end
    end
  end

  return copied
end

function Core.parse_outcome_selector(input)
  local raw = trim(input)
  if raw == "" then
    return nil, nil, nil
  end

  local single = tonumber(raw)
  if is_non_negative_integer(single) then
    return single, single, "single"
  end

  local minVal, maxVal = string.match(raw, "^(%d+)%s*%-%s*(%d+)$")
  minVal = tonumber(minVal)
  maxVal = tonumber(maxVal)
  if is_non_negative_integer(minVal) and is_non_negative_integer(maxVal) then
    if minVal > maxVal then
      minVal, maxVal = maxVal, minVal
    end
    return minVal, maxVal, "range"
  end

  return nil, nil, nil
end

function Core.parse_command(input)
  local raw = tostring(input or "")
  raw = string.gsub(raw, "|c%x%x%x%x%x%x%x%x", "")
  raw = string.gsub(raw, "|r", "")
  raw = string.gsub(raw, "–", "-")
  raw = string.gsub(raw, "—", "-")
  raw = string.gsub(raw, "−", "-")
  raw = string.gsub(raw, "‐", "-")
  raw = string.gsub(raw, "‑", "-")
  raw = string.gsub(raw, "‒", "-")
  raw = string.gsub(raw, "﹣", "-")
  raw = string.gsub(raw, "－", "-")

  local min, max = string.match(raw, "^%s*(%d+)%s*%-%s*(%d+)%s*$")
  if not min or not max then
    min, max = string.match(string.lower(raw), "^%s*/?rand%s+(%d+)%s+(%d+)%s*$")
  end
  if not min or not max then
    min, max = string.match(raw, "^%D*(%d+)%D+(%d+)%D*$")
  end
  if min and max then
    min = tonumber(min)
    max = tonumber(max)
    if is_non_negative_integer(min) and is_non_negative_integer(max) then
      if min > max then
        min, max = max, min
      end
      return min, max, 0
    end
  end
  return nil, nil, nil
end

local function normalize_entry(entry)
  if not entry then
    return
  end

  if entry.type == "section" then
    if entry.expanded == nil then
      entry.expanded = true
    end
    if type(entry.items) ~= "table" then
      entry.items = {}
    end
    for i = 1, #entry.items do
      local item = entry.items[i]
      if item then
        if item.type == "section" then
          item.type = "rand"
          item.items = nil
          item.expanded = nil
        elseif item.type == nil then
          item.type = "rand"
        end
      end
    end
  else
    if entry.type == nil then
      entry.type = "rand"
    end
    entry.rand_role = normalize_rand_role(entry.rand_role, entry.name)
    if entry.icon ~= nil then
      local iconType = type(entry.icon)
      if iconType ~= "string" and iconType ~= "number" then
        entry.icon = nil
      elseif iconType == "string" and entry.icon == "" then
        entry.icon = nil
      end
    end
    entry.outcomes = Core.copy_outcomes(entry.outcomes)
    entry.outcome_ranges = Core.copy_outcome_ranges(entry.outcome_ranges)
    entry.outcome_follow = Core.copy_outcome_follow(entry.outcome_follow)
    entry.damage = Core.Damage.normalize_rand(entry.damage)
    local followName = sanitize_single_line(entry.follow)
    entry.follow = followName ~= "" and followName or nil
  end
end

local function rand_key(entry)
  local name = tostring(entry and entry.name or "")
  local info = tostring(entry and entry.info or "")
  local command = tostring(entry and entry.command or "")
  return name .. "|" .. info .. "|" .. command
end

local function ensure_basic_section(chars)
  local basicSection = nil
  local basicIndex = nil
  local duplicateIndexes = {}

  for i = 1, #chars do
    local entry = chars[i]
    if entry and entry.type == "section" and (entry.is_fixed or trim(entry.name) == BASIC_SECTION_NAME) then
      if not basicSection then
        basicSection = entry
        basicIndex = i
      else
        if type(basicSection.items) ~= "table" then
          basicSection.items = {}
        end
        if type(entry.items) == "table" then
          for j = 1, #entry.items do
            basicSection.items[#basicSection.items + 1] = entry.items[j]
          end
        end
        duplicateIndexes[#duplicateIndexes + 1] = i
      end
    end
  end

  for i = #duplicateIndexes, 1, -1 do
    table.remove(chars, duplicateIndexes[i])
  end

  if not basicSection then
    basicSection = {
      type = "section",
      name = BASIC_SECTION_NAME,
      is_fixed = true,
      expanded = true,
      items = {},
    }
    table.insert(chars, 1, basicSection)
    return basicSection
  end

  basicSection.type = "section"
  basicSection.name = BASIC_SECTION_NAME
  basicSection.is_fixed = true
  if basicSection.expanded == nil then
    basicSection.expanded = true
  end
  if type(basicSection.items) ~= "table" then
    basicSection.items = {}
  end

  if basicIndex and basicIndex ~= 1 then
    table.remove(chars, basicIndex)
    table.insert(chars, 1, basicSection)
  end

  return basicSection
end

function Core.normalize_chars(chars)
  if type(chars) ~= "table" then
    return
  end

  for i = 1, #chars do
    normalize_entry(chars[i])
  end

  local basicSection = ensure_basic_section(chars)
  local seenDefaults = {}

  for i = 1, #basicSection.items do
    local item = basicSection.items[i]
    if item and item.is_default then
      seenDefaults[rand_key(item)] = true
    end
  end

  local i = #chars
  while i >= 1 do
    local entry = chars[i]
    if entry ~= basicSection then
      if entry and entry.type == "rand" and entry.is_default then
        local key = rand_key(entry)
        if not seenDefaults[key] then
          table.insert(basicSection.items, entry)
          seenDefaults[key] = true
        end
        table.remove(chars, i)
      elseif entry and entry.type == "section" and type(entry.items) == "table" then
        local j = #entry.items
        while j >= 1 do
          local item = entry.items[j]
          if item and item.type ~= "section" and item.is_default then
            local key = rand_key(item)
            if not seenDefaults[key] then
              table.insert(basicSection.items, item)
              seenDefaults[key] = true
            end
            table.remove(entry.items, j)
          end
          j = j - 1
        end
      end
    end
    i = i - 1
  end
end

function Core.each_rand(chars, callback)
  for _, entry in ipairs(chars or {}) do
    if entry.type == "section" then
      for _, item in ipairs(entry.items or {}) do
        if callback(item, entry.name or "") then return item end
      end
    elseif callback(entry, "") then return entry end
  end
end

function Core.valid_rand_id(id)
  return type(id) == "string" and #id <= 40 and id:match("^r%d+%-%d+$") ~= nil
end

function Core.find_rand_id(chars, id)
  if not Core.valid_rand_id(id) then return nil end
  return Core.each_rand(chars, function(entry) return entry.spell_rand_id == id end)
end

local randIdSerial = 0
function Core.assign_rand_id(chars, entry)
  if Core.find_rand_id(chars, entry.spell_rand_id) == entry then return entry.spell_rand_id end
  local id
  repeat
    randIdSerial = randIdSerial + 1
    id = "r" .. tostring(GetServerTime()) .. "-" .. tostring(randIdSerial)
  until not Core.find_rand_id(chars, id)
  entry.spell_rand_id = id
  return id
end

function Core.deep_clone_chars(list)
  local copy = {}
  if not list then
    return copy
  end

  for i = 1, #list do
    local c = list[i]
    if c then
      if c.type == "section" then
        copy[i] = {
          type = "section",
          name = c.name,
          is_fixed = c.is_fixed,
          expanded = c.expanded,
          items = Core.deep_clone_chars(c.items or {}),
        }
      else
        copy[i] = {
          type = "rand",
          name = c.name,
          info = c.info,
          command = c.command,
          rand_role = c.rand_role,
          icon = c.icon,
          is_default = c.is_default,
          outcomes = Core.copy_outcomes(c.outcomes),
          outcome_ranges = Core.copy_outcome_ranges(c.outcome_ranges),
          outcome_follow = Core.copy_outcome_follow(c.outcome_follow),
          follow = c.follow,
          spell_rand_id = Core.valid_rand_id(c.spell_rand_id) and c.spell_rand_id or nil,
          damage = Core.Damage.normalize_rand(c.damage),
        }
      end
    end
  end

  return copy
end

function Core.has_buff_entries(buffs)
  for _, entry in ipairs(type(buffs) == "table" and buffs or {}) do
    if type(entry) == "table" and (entry.type ~= "section" or not entry.is_fixed and Text.normalize_name(entry.name) ~= "buffs"
        or type(entry.items) == "table" and #entry.items > 0) then return true end
  end
  return false
end

local function deep_copy(value)
  if type(value) ~= "table" then
    return value
  end

  local result = {}
  for k, v in pairs(value) do
    result[deep_copy(k)] = deep_copy(v)
  end
  return result
end

local function copy_buffs(list)
  local copy = {}
  if type(list) ~= "table" then
    return copy
  end

  local function copy_entry(entry)
    if type(entry) ~= "table" then
      return nil
    end

    if entry.type == "section" then
      local section = {
        type = "section",
        name = sanitize_single_line(entry.name or ""),
        is_fixed = entry.is_fixed and true or false,
        expanded = entry.expanded ~= false,
        items = copy_buffs(entry.items or {}),
      }
      return section
    end

    return {
      title = sanitize_single_line(entry.title or ""),
      stat = sanitize_single_line(entry.stat or ""),
      stats = type(entry.stats) == "table" and deep_copy(entry.stats) or nil,
      value = tonumber(entry.value) or 0,
      values = type(entry.values) == "table" and deep_copy(entry.values) or nil,
      active = entry.active and true or false,
    }
  end

  for i = 1, #list do
    local copied = copy_entry(list[i])
    if copied then
      copy[#copy + 1] = copied
    end
  end

  return copy
end

local DEFAULT_SURVIVAL_HIT_POINTS = 5
local MIN_SURVIVAL_HIT_POINTS = -2
local DEFAULT_SURVIVAL_ARMOR_TYPE = "nue"
local DEFAULT_SURVIVAL_DURABILITY_MAX = 5

local CLASSIC_ARMOR_RULES = {
  nue = { rda = 0, rda_crit = 0, degraded = "nue", durability_max = 5 },
  legere = { rda = 1, rda_crit = 0, degraded = "nue", durability_max = 5 },
  intermediaire = { rda = 1, rda_crit = 1, degraded = "legere", durability_max = 3 },
  lourde = { rda = 2, rda_crit = 0, degraded = "intermediaire", durability_max = 5 },
}

local function clamp_integer(value, defaultValue, minValue, maxValue)
  local numericValue = tonumber(value)
  if numericValue == nil or numericValue ~= numericValue or math.abs(numericValue) == math.huge then
    numericValue = defaultValue
  end
  numericValue = math.floor(tonumber(numericValue) or tonumber(defaultValue) or 0)
  if minValue ~= nil and numericValue < minValue then
    numericValue = minValue
  end
  if maxValue ~= nil and numericValue > maxValue then
    numericValue = maxValue
  end
  return numericValue
end

-- Points de vie, armure et seuil d’inconscience
function Core.normalize_max_hit_points(value, current)
  local maximum = tonumber(value)
  if maximum and maximum >= 1 and maximum < math.huge and maximum == math.floor(maximum) then return maximum end
  current = tonumber(current)
  if current and current < math.huge and current > DEFAULT_SURVIVAL_HIT_POINTS then return math.floor(current) end
  return DEFAULT_SURVIVAL_HIT_POINTS
end

function Core.normalize_armor_type(value)
  local raw = tostring(value or "")
  raw = string.gsub(raw, "^%s+", "")
  raw = string.gsub(raw, "%s+$", "")
  raw = Text.fold_accents(raw)

  if raw == "" or raw == "nue" or raw == "nu" then
    return "nue"
  end
  if raw == "legere" or raw == "leger" or raw == "light" then
    return "legere"
  end
  if raw == "intermediaire" or raw == "intermediare" or raw == "medium" then
    return "intermediaire"
  end
  if raw == "lourde" or raw == "heavy" then
    return "lourde"
  end
  if raw == "special" or raw == "speciale" or raw == "speciales" then
    return "special"
  end

  return DEFAULT_SURVIVAL_ARMOR_TYPE
end

function Core.parse_durability_input(value, fallbackCurrent, fallbackMax, fallbackInfinite)
  local raw = trim(value)
  if raw == "" then
    return fallbackCurrent, fallbackMax, fallbackInfinite and true or false, true
  end

  local lowered = Text.fold_accents(raw)
  if raw == "-1" or raw == "∞" or lowered == "inf" or lowered == "infinite" or lowered == "infini" then
    return nil, nil, true, true
  end

  local currentText, maxText = string.match(raw, "^(%-?%d+)%s*/%s*(%-?%d+)$")
  local currentValue = tonumber(currentText)
  local maxValue = tonumber(maxText)
  if currentValue and maxValue then
    maxValue = math.floor(maxValue)
    currentValue = math.floor(currentValue)
    if maxValue < 1 then
      return nil, nil, false, false
    end
    if currentValue < 0 then
      currentValue = 0
    elseif currentValue > maxValue then
      currentValue = maxValue
    end
    return currentValue, maxValue, false, true
  end

  return nil, nil, false, false
end

function Core.parse_unconscious_at(value)
  local n = tonumber(value)
  if n and n >= -1000000 and n <= 1000000 and n == math.floor(n) then return n end
end

function Core.min_hit_points(entity, book)
  local threshold = Core.parse_unconscious_at(entity and entity.unconscious_at) or 0
  if book then threshold = Core.Modifiers.threshold(entity, book) end
  return math.max(-1000000, math.min(MIN_SURVIVAL_HIT_POINTS, threshold - 2))
end

function Core.is_unconscious(entity, book)
  if type(entity) ~= "table" then return false end
  local health = tonumber(entity.hit_points)
  local threshold = Core.parse_unconscious_at(entity.unconscious_at) or 0
  if book then threshold = Core.Modifiers.threshold(entity, book) end
  return health ~= nil and health == health and health <= threshold
end

local function player_armor_settings(entity)
  local profiles = entity.profile_original_armor
  return entity.originalPlayerArmor or type(profiles) == "table" and profiles[entity.profile_index or 1] or nil
end

function Core.armor_settings(kind, source)
  local rules = CLASSIC_ARMOR_RULES[kind] or { durability_max = DEFAULT_SURVIVAL_DURABILITY_MAX, rda = 0, rda_crit = 0 }
  source = source or {}
  local maximum = kind == "nue" and 0 or clamp_integer(source.durability_max, rules.durability_max, 1)
  return {
    armor_type = kind, armor_heavy_penalty = kind == "lourde",
    durability_current = clamp_integer(source.durability_current, maximum, 0, maximum),
    durability_max = maximum, durability_infinite = kind == "special" and (source.durability_infinite == true
      or tonumber(source.durability_current) == -1 or tonumber(source.durability_max) == -1),
    rda = clamp_integer(source.rda, rules.rda, 0), rda_crit = clamp_integer(source.rda_crit, rules.rda_crit, 0),
  }
end

function Core.normalize_survival_data(entity, book)
  if type(entity) ~= "table" then
    return entity
  end

  if not book and entity.profile_spells then book = Core.Spells.get_list(entity)
  elseif not book and entity.spells then book = entity end
  entity.unconscious_at = Core.parse_unconscious_at(entity.unconscious_at) or 0
  entity.hit_points = clamp_integer(entity.hit_points, DEFAULT_SURVIVAL_HIT_POINTS, Core.min_hit_points(entity, book), nil)

  local armorType = Core.normalize_armor_type(entity.armor_type)
  entity.armor_type = armorType
  entity.armor_heavy_penalty = armorType == "lourde" or entity.armor_heavy_penalty == true

  if armorType == "special" then
    local isInfinite = entity.durability_infinite == true or tonumber(entity.durability_current) == -1 or tonumber(entity.durability_max) == -1
    entity.durability_infinite = isInfinite

    if isInfinite then
      entity.durability_current = nil
      entity.durability_max = nil
    else
      local durabilityMax = clamp_integer(entity.durability_max, DEFAULT_SURVIVAL_DURABILITY_MAX, 1, nil)
      local durabilityCurrent = clamp_integer(entity.durability_current, durabilityMax, 0, durabilityMax)
      entity.durability_max = durabilityMax
      entity.durability_current = durabilityCurrent
    end

    entity.rda = clamp_integer(entity.rda, 0, 0, nil)
    entity.rda_crit = clamp_integer(entity.rda_crit, 0, 0, nil)
    return entity
  end

  if armorType == "nue" then
    entity.durability_infinite = false
    entity.durability_current = nil
    entity.durability_max = nil
    entity.rda = 0
    entity.rda_crit = 0
    return entity
  end

  entity.durability_infinite = false

  local rules = CLASSIC_ARMOR_RULES[armorType] or CLASSIC_ARMOR_RULES[DEFAULT_SURVIVAL_ARMOR_TYPE]
  local settings = player_armor_settings(entity)
  if settings and settings.armor_type == armorType then rules = Core.armor_settings(armorType, settings) end
  local durabilityMax = rules.durability_max
  entity.durability_max = durabilityMax

  local durabilityCurrent = clamp_integer(
    entity.durability_current,
    durabilityMax,
    0,
    durabilityMax
  )
  if durabilityCurrent <= 0 then
    armorType = CLASSIC_ARMOR_RULES[armorType].degraded
    entity.armor_type = armorType
    rules = CLASSIC_ARMOR_RULES[armorType] or CLASSIC_ARMOR_RULES[DEFAULT_SURVIVAL_ARMOR_TYPE]
    durabilityMax = tonumber(rules.durability_max) or DEFAULT_SURVIVAL_DURABILITY_MAX
    entity.durability_max = durabilityMax
    durabilityCurrent = durabilityMax
  end

  if armorType == "nue" then return Core.normalize_survival_data(entity, book) end
  entity.durability_current = durabilityCurrent
  entity.rda = rules.rda
  entity.rda_crit = rules.rda_crit
  return entity
end

function Core.has_heavy_armor_penalty(entity)
  return entity and (entity.armor_type == "lourde" or entity.armor_heavy_penalty == true)
end

function Core.is_dodge_rand(name)
  local normalized = Core.Text.normalize_name(name)
  return normalized == "esquive" or normalized == "dodge"
end

function Core.get_survival_snapshot(source, book)
  local snapshot = {}
  if not book and type(source) == "table" then
    if source.profile_spells then book = Core.Spells.get_list(source) elseif source.spells then book = source end
  end
  if type(source) == "table" then
    snapshot.hit_points = source.hit_points
    snapshot.unconscious_at = source.unconscious_at
    snapshot.originalPlayerArmor = player_armor_settings(source)
    snapshot.armor_type = source.armor_type
    snapshot.armor_heavy_penalty = source.armor_heavy_penalty
    snapshot.durability_current = source.durability_current
    snapshot.durability_max = source.durability_max
    snapshot.durability_infinite = source.durability_infinite
    snapshot.rda = source.rda
    snapshot.rda_crit = source.rda_crit
  end
  Core.normalize_survival_data(snapshot, book)
  if snapshot.durability_current == 0 then snapshot.rda, snapshot.rda_crit = 0, 0 end
  return snapshot
end

local ARMOR_FIELDS = { "armor_type", "armor_heavy_penalty", "durability_current", "durability_max", "durability_infinite", "rda", "rda_crit" }

-- Armure d’origine et dégradation
function Core.remember_original_armor(state, source, index)
  if type(state.profile_original_armor) ~= "table" then state.profile_original_armor = {} end
  source = type(source) == "table" and source or state
  local kind = Core.normalize_armor_type(source.armor_type)
  local armor = Core.armor_settings(kind, source)
  armor.durability_current = armor.durability_max
  state.profile_original_armor[index or state.profile_index or 1] = armor
  return armor
end

function Core.get_original_armor(state, index)
  index = index or state.profile_index or 1
  local armor = type(state.profile_original_armor) == "table" and state.profile_original_armor[index]
  if type(armor) ~= "table" then
    armor = {}
    for _, field in ipairs(ARMOR_FIELDS) do
      if index == (state.profile_index or 1) then
        armor[field] = state[field]
      else
        local values = state["profile_" .. field]
        armor[field] = type(values) == "table" and values[index] or nil
      end
    end
    -- Les anciennes sauvegardes gardent la trace d'une lourde dégradée par son malus.
    if Core.has_heavy_armor_penalty(armor) then armor.armor_type = "lourde" end
    if Core.normalize_armor_type(armor.armor_type) ~= "special" then
      armor.durability_max, armor.rda, armor.rda_crit = nil, nil, nil
    end
  end
  return Core.remember_original_armor(state, armor, index)
end

function Core.full_armor_snapshot(source)
  local input = {}
  for _, key in ipairs(ARMOR_FIELDS) do input[key] = source[key] end
  input.durability_current = source.durability_max or (CLASSIC_ARMOR_RULES[Core.normalize_armor_type(source.armor_type)] or {}).durability_max or 5
  local armor = Core.get_survival_snapshot(input)
  armor.hit_points, armor.unconscious_at = nil, nil
  if armor.armor_type ~= "nue" and not armor.durability_infinite then armor.durability_current = armor.durability_max end
  return armor
end

function Core.get_mob_original_armor(mob)
  if type(mob.original_armor) ~= "table" then
    local source = {}
    for _, key in ipairs(ARMOR_FIELDS) do source[key] = mob[key] end
    if Core.has_heavy_armor_penalty(source) then source.armor_type = "lourde" end
    mob.original_armor = Core.full_armor_snapshot(source)
  else mob.original_armor = Core.full_armor_snapshot(mob.original_armor) end
  return mob.original_armor
end

function Core.set_player_armor(state, settings, current)
  local previous = Core.get_original_armor(state)
  local sameArmor = previous.armor_type == settings.armor_type
  local alreadyDegraded = sameArmor and state.armor_type ~= previous.armor_type
  settings.durability_current = current
  Core.remember_original_armor(state, settings)
  if not alreadyDegraded or current > 0 or settings.durability_infinite then
    if not sameArmor then state.armor_heavy_penalty = false end
    state.armor_type = settings.armor_type
    state.durability_current = current
    state.durability_max = settings.durability_max
    state.durability_infinite = settings.durability_infinite
    state.rda, state.rda_crit = settings.rda, settings.rda_crit
  end
  return Core.normalize_survival_data(state)
end

-- Compter aussi les points des catégories intermédiaires à réparer pour retrouver l’armure d’origine.
function Core.missing_armor_durability(source, original)
  local current = Core.get_survival_snapshot(source)
  original = original or Core.full_armor_snapshot(source)
  if original.durability_infinite or current.durability_infinite then return 0 end
  local function remaining(armor)
    local kind, points = armor.armor_type, armor.durability_current or 0
    if kind == "nue" then return 0 end
    local rules = CLASSIC_ARMOR_RULES[kind]
    while rules and rules.degraded ~= "nue" do
      rules = CLASSIC_ARMOR_RULES[rules.degraded]
      points = points + rules.durability_max
    end
    return points
  end
  return math.max(0, remaining(original) - remaining(current))
end

function Core.format_durability_text(source)
  local snapshot = Core.get_survival_snapshot(source)
  if Core.normalize_armor_type(snapshot.armor_type) == "nue" then
    return "-"
  end
  if snapshot.durability_infinite then
    return "-1"
  end
  return string.format(
    "%d/%d",
    tonumber(snapshot.durability_current) or 0,
    tonumber(snapshot.durability_max) or DEFAULT_SURVIVAL_DURABILITY_MAX
  )
end

function Core.apply_durability_loss(entity, amount, book)
  if type(entity) ~= "table" then
    return {
      degraded = false,
      lost = 0,
      armor_type = DEFAULT_SURVIVAL_ARMOR_TYPE,
      durability_current = DEFAULT_SURVIVAL_DURABILITY_MAX,
      durability_max = DEFAULT_SURVIVAL_DURABILITY_MAX,
      durability_infinite = false,
      rda = 0,
      rda_crit = 0,
    }
  end

  Core.normalize_survival_data(entity, book)

  local loss = clamp_integer(amount, 0, 0, nil)
  local previousArmorType = entity.armor_type

  local lost = 0
  while loss > 0 and not entity.durability_infinite and entity.armor_type ~= "nue" do
    local current = entity.durability_current
    if not current or current <= 0 then break end
    local spent = math.min(current, loss)
    entity.durability_current = current - spent
    loss, lost = loss - spent, lost + spent
    Core.normalize_survival_data(entity, book)
  end

  return {
    degraded = previousArmorType ~= entity.armor_type,
    lost = lost,
    armor_type = entity.armor_type,
    durability_current = entity.durability_current,
    durability_max = entity.durability_max,
    durability_infinite = entity.durability_infinite,
    rda = entity.rda,
    rda_crit = entity.rda_crit,
  }
end

local profileFields = {
  "profile_chars", "profile_buffs", "profile_spells", "profile_support_ranges",
  "profile_crit_off_success", "profile_crit_def_success", "profile_crit_off_failure_visual",
  "profile_crit_def_failure_visual", "profile_dodge_back_percent", "profile_movement_speed",
  "profile_hit_points", "profile_max_hit_points", "profile_unconscious_at", "profile_armor_type",
  "profile_armor_heavy_penalty", "profile_original_armor", "profile_durability_current",
  "profile_durability_max", "profile_durability_infinite", "profile_rda", "profile_rda_crit",
}

function Core.remove_current_profile(state)
  local index, count = state.profile_index, #state.profiles
  if index <= 1 or index > count then return end
  table.remove(state.profiles, index)
  -- Les anciennes fiches peuvent avoir des cases vides entre deux profils.
  for _, field in ipairs(profileFields) do
    local values = state[field]
    for i = index, count - 1 do values[i] = values[i + 1] end
    values[count] = nil
  end
  state.profile_index = index - 1
  for i = index, count - 1 do Core.Modifiers.bind(state.profile_spells[i], state, i) end
end

-- Chargement des profils et reprise des anciennes sauvegardes
function Core.prepare_state(savedState, defaultState)
  local DEFAULT_CRIT_THRESHOLD = 70
  local DEFAULT_DODGE_BACK_PERCENT = 50
  local DEFAULT_HIT_POINTS = 5
  local DEFAULT_ARMOR_TYPE = "nue"
  local state

  if type(savedState) == "table" and next(savedState) ~= nil then
    state = savedState
    if state.pos_x == nil then state.pos_x = defaultState and defaultState.pos_x end
    if state.pos_y == nil then state.pos_y = defaultState and defaultState.pos_y end
  else
    state = deep_copy(defaultState or {})
  end

  local minimapAngle = tonumber(state.minimap_button_pos)
  if not minimapAngle or minimapAngle ~= minimapAngle or math.abs(minimapAngle) == math.huge then
    state.minimap_button_pos = defaultState and defaultState.minimap_button_pos or 25
  end
  if state.profile_mode == nil then
    state.profile_mode = state.mj_mode and true or false
  end
  if state.mj_mode ~= nil then
    state.mj_mode = nil
  end

  if state.mj_enabled == nil then
    state.mj_enabled = false
  end
  local movementYards = tonumber(state.mj_movement_yards)
  if not movementYards or movementYards ~= movementYards or math.abs(movementYards) == math.huge then
    movementYards = 30
  end
  state.mj_movement_yards = math.max(1, math.min(999, math.floor(movementYards + 0.5)))
  if state.resolution_private_print == nil then
    state.resolution_private_print = true
  end
  if type(state.mj_mobs) ~= "table" then
    state.mj_mobs = {}
  end
  for mobId, mob in pairs(state.mj_mobs) do
    if type(mob) ~= "table" then
      state.mj_mobs[mobId] = nil
    else
      local dodgeBackPercent = tonumber(mob.dodge_back_percent)
      if dodgeBackPercent == nil then
        mob.dodge_back_percent = 50
      else
        dodgeBackPercent = math.floor(dodgeBackPercent)
        if dodgeBackPercent < 0 then
          dodgeBackPercent = 0
        elseif dodgeBackPercent > 100 then
          dodgeBackPercent = 100
        end
        mob.dodge_back_percent = dodgeBackPercent
      end

      local critOffFailureVisual = tonumber(mob.crit_off_failure_visual)
      if critOffFailureVisual == nil then
        mob.crit_off_failure_visual = 0
      else
        critOffFailureVisual = math.floor(critOffFailureVisual)
        if critOffFailureVisual < 0 then
          critOffFailureVisual = 0
        end
        mob.crit_off_failure_visual = critOffFailureVisual
      end

      local critDefFailureVisual = tonumber(mob.crit_def_failure_visual)
      if critDefFailureVisual == nil then
        mob.crit_def_failure_visual = 0
      else
        critDefFailureVisual = math.floor(critDefFailureVisual)
        if critDefFailureVisual < 0 then
          critDefFailureVisual = 0
        end
        mob.crit_def_failure_visual = critDefFailureVisual
      end

      Core.MJ.normalize_mob(mob)
      Core.MJ.register_mob_group(state, mob.category, mob.subcategory)
    end
  end
  if state.mj_active_mob_id == nil then
    state.mj_active_mob_id = nil
  end
  if type(state.mj_player_targets) ~= "table" then
    state.mj_player_targets = {}
  end
  do
    local cleanTargets = {}
    local seenTargets = {}
    for i = 1, #state.mj_player_targets do
      local name = tostring(state.mj_player_targets[i] or "")
      name = string.gsub(name, "^%s+", "")
      name = string.gsub(name, "%s+$", "")
      if name ~= "" then
        local key = string.lower(name)
        if not seenTargets[key] then
          seenTargets[key] = true
          cleanTargets[#cleanTargets + 1] = name
        end
      end
    end
    state.mj_player_targets = cleanTargets

    local selectedTarget = tostring(state.mj_selected_target or "")
    selectedTarget = string.gsub(selectedTarget, "^%s+", "")
    selectedTarget = string.gsub(selectedTarget, "%s+$", "")
    if selectedTarget == "" then
      state.mj_selected_target = cleanTargets[1]
    else
      local found = false
      local selectedKey = string.lower(selectedTarget)
      for i = 1, #cleanTargets do
        if string.lower(cleanTargets[i]) == selectedKey then
          found = true
          break
        end
      end
      state.mj_selected_target = found and selectedTarget or cleanTargets[1]
    end
  end

  local playerName = UnitName("player") or "Profil 1"
  if state.profiles == nil then
    state.profiles = { playerName }
  end
  if type(state.profiles) ~= "table" then
    state.profiles = { playerName }
  end
  if #state.profiles < 1 then
    state.profiles = { playerName }
  end
  if state.profiles[1] == "Profil 1" then
    state.profiles[1] = playerName
  end
  if tostring(state.profiles[1] or "") == "" then
    state.profiles[1] = playerName
  end
  state.profile_index = clamp_integer(state.profile_index, 1, 1, #state.profiles)
  for _, field in ipairs(profileFields) do
    if type(state[field]) ~= "table" then state[field] = {} end
  end

  Core.Spells.prepare_profiles(state)
  Core.Support.prepare_profiles(state)
  state.movement_speed = Core.Movement.clamp_speed(state.profile_movement_speed[state.profile_index], state.movement_speed)
  state.profile_movement_speed[state.profile_index] = state.movement_speed

  if type(state.profile_chars[state.profile_index]) ~= "table" then
    if type(state.CHARS) == "table" then
      state.profile_chars[state.profile_index] = state.CHARS
    elseif defaultState and defaultState.CHARS then
      state.profile_chars[state.profile_index] = Core.deep_clone_chars(defaultState.CHARS)
    else
      state.profile_chars[state.profile_index] = {}
    end
  end
  state.CHARS = state.profile_chars[state.profile_index]

  if type(state.profile_buffs[state.profile_index]) ~= "table" then
    if type(state.buffs) == "table" then
      state.profile_buffs[state.profile_index] = copy_buffs(state.buffs)
    elseif defaultState and type(defaultState.buffs) == "table" then
      state.profile_buffs[state.profile_index] = copy_buffs(defaultState.buffs)
    else
      state.profile_buffs[state.profile_index] = {}
    end
  end
  state.profile_buffs[state.profile_index] = copy_buffs(state.profile_buffs[state.profile_index])
  state.buffs = state.profile_buffs[state.profile_index]

  -- La fenêtre des buffs démarre fermée à chaque chargement.
  state.buffs_visible = false
  if state.buff_dim_w == nil then
    state.buff_dim_w = 280
  end
  if state.buff_dim_h == nil then
    state.buff_dim_h = 320
  end

  for index in ipairs(state.profiles) do
    local fallback = index == state.profile_index and state.unconscious_at or 0
    state.profile_unconscious_at[index] = Core.parse_unconscious_at(state.profile_unconscious_at[index])
      or Core.parse_unconscious_at(fallback) or 0
  end
  for index in ipairs(state.profiles) do
    if state.profile_armor_heavy_penalty[index] == nil then
      state.profile_armor_heavy_penalty[index] = index == state.profile_index and state.armor_heavy_penalty == true
    end
  end

  if state.profile_crit_off_success[state.profile_index] == nil and state.crit_off_success ~= nil then
    state.profile_crit_off_success[state.profile_index] = state.crit_off_success
  end
  if state.profile_crit_def_success[state.profile_index] == nil and state.crit_def_success ~= nil then
    state.profile_crit_def_success[state.profile_index] = state.crit_def_success
  end
  if state.profile_crit_off_failure_visual[state.profile_index] == nil and state.crit_off_failure_visual ~= nil then
    state.profile_crit_off_failure_visual[state.profile_index] = tonumber(state.crit_off_failure_visual) or 0
  end
  if state.profile_crit_def_failure_visual[state.profile_index] == nil and state.crit_def_failure_visual ~= nil then
    state.profile_crit_def_failure_visual[state.profile_index] = tonumber(state.crit_def_failure_visual) or 0
  end
  if state.profile_dodge_back_percent[state.profile_index] == nil and state.dodge_back_percent ~= nil then
    state.profile_dodge_back_percent[state.profile_index] =
      tonumber(state.dodge_back_percent) or DEFAULT_DODGE_BACK_PERCENT
  end
  if state.profile_hit_points[state.profile_index] == nil and state.hit_points ~= nil then
    state.profile_hit_points[state.profile_index] = tonumber(state.hit_points) or DEFAULT_HIT_POINTS
  end
  if state.profile_armor_type[state.profile_index] == nil and state.armor_type ~= nil then
    state.profile_armor_type[state.profile_index] = tostring(state.armor_type)
  end
  if state.profile_durability_current[state.profile_index] == nil and state.durability_current ~= nil then
    state.profile_durability_current[state.profile_index] =
      tonumber(state.durability_current) or DEFAULT_SURVIVAL_DURABILITY_MAX
  end
  if state.profile_durability_max[state.profile_index] == nil and state.durability_max ~= nil then
    state.profile_durability_max[state.profile_index] =
      tonumber(state.durability_max) or DEFAULT_SURVIVAL_DURABILITY_MAX
  end
  if state.profile_durability_infinite[state.profile_index] == nil and state.durability_infinite ~= nil then
    state.profile_durability_infinite[state.profile_index] = state.durability_infinite and true or false
  end
  if state.profile_rda[state.profile_index] == nil and state.rda ~= nil then
    state.profile_rda[state.profile_index] = tonumber(state.rda) or 0
  end
  if state.profile_rda_crit[state.profile_index] == nil and state.rda_crit ~= nil then
    state.profile_rda_crit[state.profile_index] = tonumber(state.rda_crit) or 0
  end

  if state.profile_crit_off_success[state.profile_index] == nil then
    state.profile_crit_off_success[state.profile_index] = DEFAULT_CRIT_THRESHOLD
  end
  if state.profile_crit_def_success[state.profile_index] == nil then
    state.profile_crit_def_success[state.profile_index] = DEFAULT_CRIT_THRESHOLD
  end
  if state.profile_crit_off_failure_visual[state.profile_index] == nil then
    state.profile_crit_off_failure_visual[state.profile_index] = 0
  end
  if state.profile_crit_def_failure_visual[state.profile_index] == nil then
    state.profile_crit_def_failure_visual[state.profile_index] = 0
  end
  if state.profile_dodge_back_percent[state.profile_index] == nil then
    state.profile_dodge_back_percent[state.profile_index] = DEFAULT_DODGE_BACK_PERCENT
  end
  if state.profile_hit_points[state.profile_index] == nil then
    state.profile_hit_points[state.profile_index] = DEFAULT_HIT_POINTS
  end
  for index in ipairs(state.profiles) do
    state.profile_max_hit_points[index] = Core.normalize_max_hit_points(state.profile_max_hit_points[index], state.profile_hit_points[index])
  end
  if state.profile_armor_type[state.profile_index] == nil
    or tostring(state.profile_armor_type[state.profile_index]) == "" then
    state.profile_armor_type[state.profile_index] = DEFAULT_ARMOR_TYPE
  end
  if state.profile_durability_current[state.profile_index] == nil then
    state.profile_durability_current[state.profile_index] = DEFAULT_SURVIVAL_DURABILITY_MAX
  end
  if state.profile_durability_max[state.profile_index] == nil then
    state.profile_durability_max[state.profile_index] = DEFAULT_SURVIVAL_DURABILITY_MAX
  end
  if state.profile_durability_infinite[state.profile_index] == nil then
    state.profile_durability_infinite[state.profile_index] = false
  end
  if state.profile_rda[state.profile_index] == nil then
    state.profile_rda[state.profile_index] = 0
  end
  if state.profile_rda_crit[state.profile_index] == nil then
    state.profile_rda_crit[state.profile_index] = 0
  end

  for index in ipairs(state.profiles) do
    state.profile_crit_off_success[index] = clamp_integer(state.profile_crit_off_success[index], DEFAULT_CRIT_THRESHOLD, 0, nil)
    state.profile_crit_def_success[index] = clamp_integer(state.profile_crit_def_success[index], DEFAULT_CRIT_THRESHOLD, 0, nil)
    state.profile_crit_off_failure_visual[index] = clamp_integer(state.profile_crit_off_failure_visual[index], 0, 0, nil)
    state.profile_crit_def_failure_visual[index] = clamp_integer(state.profile_crit_def_failure_visual[index], 0, 0, nil)
  end
  state.crit_off_success = state.profile_crit_off_success[state.profile_index]
  state.crit_def_success = state.profile_crit_def_success[state.profile_index]
  state.crit_off_failure_visual = state.profile_crit_off_failure_visual[state.profile_index]
  state.crit_def_failure_visual = state.profile_crit_def_failure_visual[state.profile_index]
  state.dodge_back_percent =
    tonumber(state.profile_dodge_back_percent[state.profile_index]) or DEFAULT_DODGE_BACK_PERCENT
  state.hit_points = tonumber(state.profile_hit_points[state.profile_index]) or DEFAULT_HIT_POINTS
  state.unconscious_at = state.profile_unconscious_at[state.profile_index]
  state.armor_type = tostring(state.profile_armor_type[state.profile_index] or DEFAULT_ARMOR_TYPE)
  state.armor_heavy_penalty = state.profile_armor_heavy_penalty[state.profile_index] == true
  state.durability_current =
    tonumber(state.profile_durability_current[state.profile_index]) or DEFAULT_SURVIVAL_DURABILITY_MAX
  state.durability_max = tonumber(state.profile_durability_max[state.profile_index]) or DEFAULT_SURVIVAL_DURABILITY_MAX
  state.durability_infinite = state.profile_durability_infinite[state.profile_index] and true or false
  state.rda = tonumber(state.profile_rda[state.profile_index]) or 0
  state.rda_crit = tonumber(state.profile_rda_crit[state.profile_index]) or 0

  Core.normalize_survival_data(state)
  state.profile_hit_points[state.profile_index] = state.hit_points
  state.profile_armor_type[state.profile_index] = state.armor_type
  state.profile_armor_heavy_penalty[state.profile_index] = state.armor_heavy_penalty
  state.profile_durability_current[state.profile_index] = state.durability_current
  state.profile_durability_max[state.profile_index] = state.durability_max
  state.profile_durability_infinite[state.profile_index] = state.durability_infinite and true or false
  state.profile_rda[state.profile_index] = state.rda
  state.profile_rda_crit[state.profile_index] = state.rda_crit
  for index in ipairs(state.profiles) do Core.get_original_armor(state, index) end

  Core.normalize_chars(state.CHARS)

  return state
end
