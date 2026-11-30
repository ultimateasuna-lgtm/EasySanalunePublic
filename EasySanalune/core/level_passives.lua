local Core, L = _G.EasySanaluneCore, _G.EasySanaluneLocale.get
local P = {}
Core.LevelPassives = P

P.tiers = {
  [10] = { "precision", "protection", "constitution_1", "points" },
  [20] = { "technique", "reroll_1", "constitution_1", "points" },
  [30] = { "double_action", "full_life", "constitution_3", "points_extra" },
  [40] = { "precision", "protection", "constitution_1", "points" },
  [50] = { "perfection", "intervention", "constitution_3", "points_extra" },
  [60] = { "technique", "reroll_2", "azerothian", "points" },
  [70] = { "precision_70", "protection_70", "constitution_2", "points" },
  [80] = { "proactivity", "intervention_80", "regeneration_resist", "regeneration_heal", "points" },
  [90] = { "points" },
  [100] = { "points" },
}

local health = { constitution_1 = 1, constitution_2 = 2, constitution_3 = 3 }
local durabilityMax, recoveryTime = 5, 48 * 60 * 60

function P.level(value)
  return Core.Modifiers.integer(value, 1, 999999999)
end

function P.normalize(value)
  if type(value) ~= "table" then return end
  local level = P.level(value.level)
  if not level then return end
  local clean = { level = level, choices = {} }
  for tier, options in pairs(P.tiers) do
    local saved = type(value.choices) == "table" and value.choices[tier]
    for _, key in ipairs(options) do if saved == key then clean.choices[tier] = key; break end end
  end
  -- L'ancien choix ne précisait pas laquelle des deux règles appliquer.
  if type(value.choices) == "table" and value.choices[80] == "regeneration" then clean.choices[80] = "regeneration" end
  local track = value.regenerationTrack
  if type(track) == "table" and type(track.combatId) == "string"
      and Core.Modifiers.integer(track.turns, 0, 2) then
    clean.regenerationTrack = { combatId = track.combatId, turns = track.turns }
  end
  for _, key in ipairs({ "naturalArmor", "criticalArmor" }) do
    local armor = value[key]
    if type(armor) == "table" then
      local durability = Core.Modifiers.integer(armor.durability, 0, durabilityMax)
      local nextRecovery = Core.Modifiers.integer(armor.nextRecovery, 1, 9007199254740991)
      if durability and nextRecovery and durability < durabilityMax then
        clean[key] = { durability = durability, nextRecovery = nextRecovery }
      end
    end
  end
  return clean
end

function P.encode(value)
  value = P.normalize(value)
  if not value then return end
  local fields = { string.format("%.0f", value.level) }
  for tier = 10, 100, 10 do fields[#fields + 1] = value.choices[tier] or "" end
  for _, key in ipairs({ "naturalArmor", "criticalArmor" }) do
    local armor = value[key]
    fields[#fields + 1] = armor and string.format("%d,%.0f", armor.durability, armor.nextRecovery) or ""
  end
  return table.concat(fields, ";")
end

function P.decode(text)
  local fields = {}
  for field in (text .. ";"):gmatch("([^;]*);") do fields[#fields + 1] = field end
  if #fields ~= 13 then return end
  local value = { level = fields[1], choices = {} }
  for tier = 10, 100, 10 do value.choices[tier] = fields[tier / 10 + 1] end
  for index, key in ipairs({ "naturalArmor", "criticalArmor" }) do
    local durability, nextRecovery = fields[11 + index]:match("^(%d+),(%d+)$")
    if durability then value[key] = { durability = durability, nextRecovery = nextRecovery } end
  end
  return P.normalize(value)
end

function P.choice(book, tier)
  local saved = book and book.levelPassives
  return saved and saved.level >= tier and saved.choices[tier] or nil
end

function P.regeneration_tick(book, combatId)
  if P.choice(book, 80) ~= "regeneration_heal" then return false end
  local saved = book.levelPassives
  local track = saved.regenerationTrack
  if not track or track.combatId ~= combatId then
    track = { combatId = combatId, turns = 0 }
    saved.regenerationTrack = track
  end
  track.turns = (track.turns + 1) % 3
  return track.turns == 0
end

function P.label(key, tier)
  if key == "points" or key == "points_extra" then return L("level_passive_" .. key, tier / 10 * 3) end
  return L("level_passive_" .. key)
end

function P.description(key)
  if key == "points" or key == "points_extra" then return L("level_passive_points_info") end
  if health[key] then return L("level_passive_desc_" .. key, health[key]) end
  return L("level_passive_desc_" .. key)
end

function P.each_stat(book, callback)
  for tier = 10, 80, 10 do
    local key = P.choice(book, tier)
    local hp = health[key]
    if hp then
      callback({ title = P.label(key), stat = "max_hit_points", value = hp, active = true })
    elseif key == "precision" or key == "precision_70" then
      callback({ title = P.label(key), stat = "crit_off_success", value = 10, active = true })
    elseif key == "protection" or key == "protection_70" then
      callback({ title = P.label(key), stat = "crit_def_success", value = 10, active = true })
    end
  end
end

function P.reduce_failure(value)
  return math.max(0, (tonumber(value) or 0) - 10)
end

function P.intervention_targets(book)
  local first = P.choice(book, 50) == "intervention"
  local second = P.choice(book, 80) == "intervention_80"
  if first and second then return 3 end
  if first or second then return 2 end
end

local function durability(saved, key, now)
  local armor = saved[key]
  if not armor then return durabilityMax end
  if now < armor.nextRecovery then return armor.durability end
  local recovered = key == "criticalArmor" and durabilityMax
    or math.min(durabilityMax, armor.durability + 1 + math.floor((now - armor.nextRecovery) / recoveryTime))
  if recovered == durabilityMax then
    saved[key] = nil
  else
    armor.durability = recovered
    armor.nextRecovery = armor.nextRecovery + (1 + math.floor((now - armor.nextRecovery) / recoveryTime)) * recoveryTime
  end
  return recovered
end

function P.armor(book, baseArmor)
  local normal, critical, bonus
  if P.choice(book, 30) == "constitution_3" and P.choice(book, 50) == "perfection" and not baseArmor then
    normal = durability(book.levelPassives, "naturalArmor", GetServerTime())
  end
  if P.choice(book, 60) == "azerothian" then
    if baseArmor then bonus = 1
    elseif Core.Modifiers.original_armor_type(book) == "nue" then
      critical = durability(book.levelPassives, "criticalArmor", GetServerTime())
    end
  end
  return normal, critical, bonus
end

function P.wear_armor(book, key, remaining, loss, tookDamage)
  if loss <= 0 and not tookDamage then return end
  remaining = math.max(0, remaining - loss)
  if remaining < durabilityMax then
    book.levelPassives[key] = { durability = remaining, nextRecovery = GetServerTime() + recoveryTime }
  end
end
