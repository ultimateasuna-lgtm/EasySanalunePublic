-- Ressources du grimoire : conditions, points, paliers et achats.

local Core = _G.EasySanaluneCore
local R = { MAX_RULES = 40, MAX_RESOURCES = 24, MAX_POINTS = 1000000 }
Core.Resources = R

R.EVENTS = { "attack", "attack_crit", "defense", "defense_crit", "finish", "finish_crit", "damage_dealt",
  "damage_taken", "damage_incoming", "damage_durability", "damage_armor", "damage_barrier" }
R.PROTECTION_PERKS = { "rda", "rda_crit", "rdb", "rdb_physical", "rdb_magic" }
local eventSet, perkSet = {}, { rear_dodge = true, extra_attack = true, hp_regen = true }
for _, key in ipairs(R.EVENTS) do eventSet[key] = true end
for _, key in ipairs(Core.Spells.STATS) do perkSet[key] = true end
for _, key in ipairs(R.PROTECTION_PERKS) do perkSet[key] = true end

local function integer(value, low, high)
  local number = tonumber(value)
  if number and number >= low and number <= high and number == math.floor(number) then return number end
end

local function clean_label(value)
  local label = Core.Text.trim(value)
  if #label <= 80 and not label:find("[%c|]") then return label end
end

local function normalize_rule(rule)
  if type(rule) ~= "table" or not eventSet[rule.event] then return end
  local every, gain = integer(rule.every, 1, R.MAX_POINTS), integer(rule.gain, 1, R.MAX_POINTS)
  if not every or not gain then return end
  local condition = Core.Modifiers.condition(rule.condition)
  if not condition then return end
  local pointsMin = rule.pointsMin ~= nil and rule.pointsMin ~= "" and integer(rule.pointsMin, 0, R.MAX_POINTS) or nil
  local pointsMax = rule.pointsMax ~= nil and rule.pointsMax ~= "" and integer(rule.pointsMax, 0, R.MAX_POINTS) or nil
  if rule.pointsMin ~= nil and rule.pointsMin ~= "" and not pointsMin or rule.pointsMax ~= nil and rule.pointsMax ~= "" and not pointsMax
      or pointsMin and pointsMax and pointsMin > pointsMax then return end
  return { event = rule.event, every = every, gain = gain, condition = condition,
    pointsMin = pointsMin, pointsMax = pointsMax,
    progress = integer(rule.progress, 0, every - 1) or 0 }
end

local function normalize_perk(tier)
  if type(tier) ~= "table" or not perkSet[tier.kind] then return end
  local value = tier.kind == "extra_attack" and 1
    or tier.kind == "hp_regen" and integer(tier.value, 1, 10000)
    or tier.kind == "rear_dodge" and integer(tier.value, 0, 100)
    or tier.kind ~= "rear_dodge" and tier.kind ~= "hp_regen" and integer(tier.value, -10000, 10000)
  if not value then return end
  local condition = Core.Modifiers.condition(tier.condition)
  if not condition then return end
  return { kind = tier.kind, value = value, condition = condition }
end

local function normalize_tier(tier, maximum)
  local item = normalize_perk(tier)
  if not item then return end
  local low, high = integer(tier.low, 0, maximum), integer(tier.high, 0, maximum)
  if not low or not high or low > high then return end
  item.low, item.high = low, high
  return item
end

local function valid_id(id)
  return type(id) == "string" and #id <= 40 and id:match("^[%w%-]+$")
end

local function normalize_spend(entry, maximum)
  local item = normalize_perk(entry)
  if not item or not valid_id(entry.id) then return end
  local cost = integer(entry.cost, 1, maximum)
  local duration = entry.duration or "combat"
  if not cost or duration ~= "turns" and duration ~= "combat" and duration ~= "manual" then return end
  local turns = duration == "turns" and integer(entry.turns, 1, 99) or nil
  if duration == "turns" and not turns then return end
  item.id, item.cost, item.duration, item.turns = entry.id, cost, duration, turns
  return item
end

function R.normalize_gain(gain)
  if type(gain) ~= "table" or not valid_id(gain.id) then return end
  local amount = integer(gain.amount, 1, R.MAX_POINTS)
  if amount then return { id = gain.id, amount = amount } end
end

function R.normalize(entry)
  if type(entry) ~= "table" then return end
  local id, name, maximum = entry.id, clean_label(entry.name), integer(entry.maximum, 1, R.MAX_POINTS)
  if not valid_id(id) or not name or name == "" or not maximum then return end
  local condition = Core.Modifiers.condition(entry.condition)
  if not condition then return end
  local clean = { id = id, name = name, maximum = maximum, condition = condition, points = math.min(maximum, integer(entry.points, 0, R.MAX_POINTS) or 0),
    rules = {}, tiers = {}, links = {}, spends = {} }
  local linked = {}
  for _, rule in ipairs(type(entry.rules) == "table" and entry.rules or {}) do
    local item = normalize_rule(rule)
    if not item or #clean.rules >= R.MAX_RULES or item.pointsMin and item.pointsMin > maximum or item.pointsMax and item.pointsMax > maximum then return end
    clean.rules[#clean.rules + 1] = item
  end
  for _, tier in ipairs(type(entry.tiers) == "table" and entry.tiers or {}) do
    local item = normalize_tier(tier, maximum)
    if not item or #clean.tiers >= R.MAX_RULES then return end
    clean.tiers[#clean.tiers + 1] = item
  end
  for _, link in ipairs(type(entry.links) == "table" and entry.links or {}) do
    if type(link) ~= "table" then return end
    local spell, need, cost = link.spell, integer(link.need, 0, maximum), integer(link.cost, 0, maximum)
    if type(spell) ~= "string" or #spell > 40 or not spell:match("^[%w%-]+$") or linked[spell]
        or not need or not cost or #clean.links >= R.MAX_RULES then return end
    linked[spell] = true
    clean.links[#clean.links + 1] = { spell = spell, need = need, cost = cost }
  end
  local spendingIds = {}
  if entry.spends ~= nil and type(entry.spends) ~= "table" then return end
  for _, spend in ipairs(entry.spends or {}) do
    local item = normalize_spend(spend, maximum)
    if not item or spendingIds[item.id] or #clean.spends >= R.MAX_RULES then return end
    spendingIds[item.id] = true; clean.spends[#clean.spends + 1] = item
  end
  return clean
end

function R.copy_list(list)
  local out, ids = {}, {}
  for _, entry in ipairs(type(list) == "table" and list or {}) do
    local resource = R.normalize(entry)
    if resource and not ids[resource.id] then
      out[#out + 1], ids[resource.id] = resource, true
      if #out == R.MAX_RESOURCES then break end
    end
  end
  return out
end

function R.find(book, id)
  for _, resource in ipairs(book.resources or {}) do
    if resource.id == id then return resource end
  end
end

function R.remove(book, resource)
  for index, item in ipairs(book.resources or {}) do
    if item == resource then
      table.remove(book.resources, index)
      for _, spell in ipairs(book) do
        for _, action in pairs(spell.actions or {}) do
          if action.resourceGain and action.resourceGain.id == resource.id then action.resourceGain = nil end
        end
      end
      return true
    end
  end
  return false
end

-- Points et bonus achetés
function R.change(resource, delta)
  local before = resource.points
  resource.points = math.max(0, math.min(resource.maximum, before + delta))
  return resource.points - before
end

function R.copy_buffs(raw)
  local out, count = {}, 0
  for _, entry in pairs(type(raw) == "table" and raw or {}) do
    local perk = normalize_perk(entry)
    local title = perk and clean_label(entry.title)
    local duration = perk and entry.duration
    local context = perk and (duration == "manual" or type(entry.combatId) == "string" and #entry.combatId <= 80 and entry.combatId ~= "")
    local expires = perk and duration == "turns" and integer(entry.expires, 1, R.MAX_POINTS) or nil
    if perk and title and title ~= "" and valid_id(entry.resourceId) and valid_id(entry.spendId) and context
        and (duration == "manual" or duration == "combat" or duration == "turns" and expires) and count < R.MAX_RESOURCES * R.MAX_RULES then
      local key = entry.resourceId .. ":" .. entry.spendId
      out[key] = { resourceId = entry.resourceId, spendId = entry.spendId, title = title,
        kind = perk.kind, value = perk.value, duration = duration,
        combatId = duration ~= "manual" and entry.combatId or nil, expires = expires }
      count = count + 1
    end
  end
  return out
end

local function buff_active(buff, combat)
  if buff.duration == "manual" then return true end
  if not combat then return true end
  return combat and combat.active and buff.combatId == tostring(combat.combatId or "")
    and (buff.duration == "combat" or combat.round < buff.expires) or false
end

function R.active_buffs(book)
  local list = {}
  for key, buff in pairs(book.resourceBuffs or {}) do
    if buff_active(buff, R.combat) then list[#list + 1] = { key = key, buff = buff } end
  end
  table.sort(list, function(a, b) return a.key < b.key end)
  return list
end

function R.sync_buffs(book, combat)
  R.combat = combat
  local changed = false
  for key, buff in pairs(book.resourceBuffs or {}) do
    if not buff_active(buff, combat) then book.resourceBuffs[key] = nil; changed = true end
  end
  return changed
end

function R.can_spend(book, resource, spend, combat)
  if not resource or R.find(book, resource.id) ~= resource then return false, "resource_profile_changed" end
  local found
  for _, item in ipairs(resource.spends or {}) do if item == spend then found = true; break end end
  local clean = found and normalize_spend(spend, resource.maximum)
  if not clean then return false, "resource_spend_changed" end
  if resource.points < clean.cost then return false, "resource_spend_insufficient" end
  local entity = Core.Modifiers.entity(book)
  if not Core.Modifiers.active(resource.condition, entity) or not Core.Modifiers.active(clean.condition, entity) then return false, "resource_spend_condition" end
  if clean.duration ~= "manual" and (not combat or not combat.active or tostring(combat.combatId or "") == ""
      or not integer(combat.round, 1, R.MAX_POINTS - 99)) then return false, "resource_spend_combat" end
  return true, nil, clean
end

function R.purchase(book, resource, spend, combat)
  local allowed, reason, clean = R.can_spend(book, resource, spend, combat)
  if not allowed then return nil, reason end
  local buff = { resourceId = resource.id, spendId = clean.id, title = resource.name,
    kind = clean.kind, value = clean.value, duration = clean.duration,
    combatId = clean.duration ~= "manual" and tostring(combat.combatId) or nil,
    expires = clean.duration == "turns" and combat.round + clean.turns or nil }
  R.change(resource, -clean.cost)
  book.resourceBuffs = book.resourceBuffs or {}
  book.resourceBuffs[resource.id .. ":" .. clean.id] = buff
  R.combat = combat
  return buff
end

-- Conditions des gains et des paliers
local function tier_active(resource, tier, entity)
  return resource.points >= tier.low and resource.points <= tier.high
    and Core.Modifiers.active(resource.condition, entity) and Core.Modifiers.active(tier.condition, entity)
end

local function rule_active(resource, rule, entity)
  return Core.Modifiers.active(resource.condition, entity) and Core.Modifiers.active(rule.condition, entity)
    and (not rule.pointsMin or resource.points >= rule.pointsMin) and (not rule.pointsMax or resource.points <= rule.pointsMax)
end

local function has_extra_attack(resource, entity)
  for _, tier in ipairs(resource.tiers) do
    if tier.kind == "extra_attack" and tier_active(resource, tier, entity) then return true end
  end
  return false
end

function R.each_bonus(book, callback, entity)
  entity = entity or Core.Modifiers.entity(book)
  for _, resource in ipairs(book.resources or {}) do
    for _, tier in ipairs(resource.tiers) do
      if tier.kind ~= "extra_attack" and tier.kind ~= "rear_dodge" and tier.kind ~= "hp_regen" and tier_active(resource, tier, entity) then
        callback({ title = resource.name, stat = tier.kind, value = tier.value, active = true })
      end
    end
  end
  for _, entry in ipairs(R.active_buffs(book)) do
    local buff = entry.buff
    if buff.kind ~= "extra_attack" and buff.kind ~= "rear_dodge" and buff.kind ~= "hp_regen" then
      callback({ title = buff.title, stat = buff.kind, value = buff.value, active = true })
    end
  end
end

function R.regeneration(book)
  local entity, gains = Core.Modifiers.entity(book), {}
  for _, spell in ipairs(book.spells or book) do
    if spell.kind == "passive" and spell.enabled and Core.Modifiers.active(spell.condition, entity) then
      local amount = 0
      for _, effect in ipairs(spell.effects or {}) do
        if effect.stat == "hp_regen" then amount = amount + effect.value end
      end
      if amount > 0 then gains[#gains + 1] = { title = spell.name, amount = amount } end
    end
  end
  for _, entry in ipairs(R.active_buffs(book)) do
    if entry.buff.kind == "hp_regen" then gains[#gains + 1] = { title = entry.buff.title, amount = entry.buff.value } end
  end
  for _, resource in ipairs(book.resources or {}) do
    local amount = 0
    for _, tier in ipairs(resource.tiers) do
      if tier.kind == "hp_regen" and tier_active(resource, tier, entity) then amount = amount + tier.value end
    end
    if amount > 0 then gains[#gains + 1] = { resource = resource, amount = amount } end
  end
  return gains
end

function R.rear_dodge(book)
  local entity = Core.Modifiers.entity(book)
  local value
  for _, resource in ipairs(book.resources or {}) do
    for _, tier in ipairs(resource.tiers) do
      if tier.kind == "rear_dodge" and tier_active(resource, tier, entity) then value = math.max(value or 0, tier.value) end
    end
  end
  for _, entry in ipairs(R.active_buffs(book)) do
    if entry.buff.kind == "rear_dodge" then value = math.max(value or 0, entry.buff.value) end
  end
  return value
end

function R.apply(book, event)
  local entity = Core.Modifiers.entity(book)
  local changes, extra, changed = {}, false, false
  local critical = event.attack_crit or event.defense_crit
  if critical then
    for _, entry in ipairs(R.active_buffs(book)) do if entry.buff.kind == "extra_attack" then extra = true; break end end
  end
  for _, resource in ipairs(book.resources or {}) do
    local gain, specificFinisher = 0, false
    if critical and has_extra_attack(resource, entity) then extra = true end
    if event.finish_crit then
      for _, rule in ipairs(resource.rules) do
        if rule.event == "finish_crit" and rule_active(resource, rule, entity) then specificFinisher = true; break end
      end
    end
    for _, rule in ipairs(resource.rules) do
      local amount = event[rule.event]
      if amount and amount > 0 and rule_active(resource, rule, entity)
          and not (specificFinisher and (rule.event == "finish" or rule.event == "attack_crit")) then
        local total = rule.progress + amount
        local progress = total % rule.every
        if rule.progress ~= progress then rule.progress, changed = progress, true end
        gain = gain + math.floor(total / rule.every) * rule.gain
      end
    end
    local awarded = R.change(resource, gain)
    if awarded > 0 then
      changes[#changes + 1], changed = { resource = resource, amount = awarded }, true
    end
    if critical and has_extra_attack(resource, entity) then extra = true end
  end
  return changes, extra, changed
end

function R.requirements(book, spellId)
  local requirements = {}
  for _, resource in ipairs(book.resources or {}) do
    for _, link in ipairs(resource.links) do
      if link.spell == spellId then
        requirements[#requirements + 1] = { resource = resource, need = math.max(link.need, link.cost), cost = link.cost }
      end
    end
  end
  return requirements
end

-- Sauvegarde et transfert des ressources
function R.encode(entry)
  local fields = { entry.id, entry.name, entry.maximum, entry.points, #entry.rules, #entry.tiers, #entry.links }
  for _, rule in ipairs(entry.rules) do
    -- Seule l’extension conditionnelle ci-dessous donne un sens aux champs réservés.
    for _, value in ipairs({ rule.event, rule.every, rule.gain, rule.pointsMin or "", rule.pointsMax or "", rule.progress }) do fields[#fields + 1] = value end
  end
  for _, tier in ipairs(entry.tiers) do
    for _, value in ipairs({ tier.kind, tier.low, tier.high, tier.value }) do fields[#fields + 1] = value end
  end
  for _, link in ipairs(entry.links) do
    for _, value in ipairs({ link.spell, link.need, link.cost }) do fields[#fields + 1] = value end
  end
  local conditions = { Core.Modifiers.encode_condition(entry.condition) }
  local extended = next(entry.condition or {}) ~= nil
  for _, list in ipairs({ entry.rules, entry.tiers }) do
    for _, item in ipairs(list) do
      conditions[#conditions + 1] = Core.Modifiers.encode_condition(item.condition)
      if next(item.condition or {}) or item.pointsMin ~= nil or item.pointsMax ~= nil then extended = true end
    end
  end
  if extended then
    fields[#fields + 1] = "C1"
    for _, condition in ipairs(conditions) do fields[#fields + 1] = condition end
  end
  if #(entry.spends or {}) > 0 then
    fields[#fields + 1], fields[#fields + 2] = "SP1", #entry.spends
    for _, spend in ipairs(entry.spends) do
      for _, value in ipairs({ spend.id, spend.kind, spend.value, spend.cost, spend.duration, spend.turns or "", Core.Modifiers.encode_condition(spend.condition) }) do
        fields[#fields + 1] = value
      end
    end
  end
  return Core.Spells.encode_fields(fields)
end

function R.decode(text)
  local fields = Core.Spells.decode_fields(text)
  local rules = fields and integer(fields[5], 0, R.MAX_RULES)
  local tiers = fields and integer(fields[6], 0, R.MAX_RULES)
  local links = fields and integer(fields[7], 0, R.MAX_RULES)
  if not rules or not tiers or not links then return end
  local length = 7 + rules * 6 + tiers * 4 + links * 3
  local extended = fields[length + 1] == "C1"
  local tail = length + 1 + (extended and 2 + rules + tiers or 0)
  local spending = fields[tail] == "SP1" and integer(fields[tail + 1], 1, R.MAX_RULES)
  if spending then
    if #fields ~= tail + 1 + spending * 7 then return end
  elseif #fields ~= tail - 1 then return end
  local item = { id = fields[1], name = fields[2], maximum = fields[3], points = fields[4], rules = {}, tiers = {}, links = {} }
  local at = 8
  for index = 1, rules do
    item.rules[index] = { event = fields[at], every = fields[at+1], gain = fields[at+2], progress = fields[at+5] }
    if extended then item.rules[index].pointsMin, item.rules[index].pointsMax = fields[at+3], fields[at+4] end
    at = at + 6
  end
  for index = 1, tiers do
    item.tiers[index] = { kind = fields[at], low = fields[at+1], high = fields[at+2], value = fields[at+3] }
    at = at + 4
  end
  for index = 1, links do
    item.links[index] = { spell = fields[at], need = fields[at+1], cost = fields[at+2] }
    at = at + 3
  end
  if extended then
    item.condition = Core.Modifiers.decode_condition(fields[length + 2])
    if not item.condition then return end
    at = length + 3
    for _, list in ipairs({ item.rules, item.tiers }) do
      for _, entry in ipairs(list) do
        entry.condition = Core.Modifiers.decode_condition(fields[at]); at = at + 1
        if not entry.condition then return end
      end
    end
  end
  if spending then
    item.spends = {}; at = tail + 2
    for index = 1, spending do
      local condition = Core.Modifiers.decode_condition(fields[at + 6])
      if not condition then return end
      item.spends[index] = { id = fields[at], kind = fields[at + 1], value = fields[at + 2], cost = fields[at + 3],
        duration = fields[at + 4], turns = fields[at + 5], condition = condition }
      at = at + 7
    end
  end
  return R.normalize(item)
end

local serial = 0
function R.draft(book)
  local timestamp, id = GetServerTime(), nil
  repeat
    serial = serial + 1
    id = "resource-" .. timestamp .. "-" .. serial
  until not R.find(book, id)
  return { id = id, name = "", maximum = 10, points = 0, rules = {}, tiers = {}, links = {}, spends = {} }
end

function R.spend_draft(resource)
  local id
  repeat
    serial = serial + 1; id = "spend-" .. GetServerTime() .. "-" .. serial
    local found = false
    for _, spend in ipairs(resource.spends or {}) do if spend.id == id then found = true; break end end
    if not found then break end
  until false
  return { id = id, kind = "rdb", value = 1, cost = 1, duration = "combat", condition = {} }
end
