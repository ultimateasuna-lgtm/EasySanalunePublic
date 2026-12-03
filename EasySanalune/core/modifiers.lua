local Core = _G.EasySanaluneCore
local M = { VERSION = 19 }
Core.Modifiers = M
local bindings = setmetatable({}, { __mode = "k" })
M.EXTRA_STATS = { "max_hit_points", "rdb", "unconscious_at", "damage_physical", "damage_magic" }
for _, tag in ipairs(Core.Damage.TAGS) do M.EXTRA_STATS[#M.EXTRA_STATS + 1] = "rd_" .. tag end
local extra = {}
for _, key in ipairs(M.EXTRA_STATS) do extra[key] = true end
function M.is_extra(key) return extra[key] == true end
function M.integer(value, low, high)
  local n = tonumber(value)
  if n and n >= low and n <= high and n == math.floor(n) then return n end
end

-- Les conditions portent sur les PV actuels de la fiche, indépendamment du maximum et de l’état de conscience.
function M.condition(value)
  if value == nil then return {} end
  if type(value) ~= "table" then return nil end
  local clean = {}
  for _, key in ipairs({ "hpMin", "hpMax" }) do
    if value[key] ~= nil and value[key] ~= "" then
      clean[key] = M.integer(value[key], -1000000, 1000000)
      if clean[key] == nil then return nil end
    end
  end
  if clean.hpMin and clean.hpMax and clean.hpMin > clean.hpMax then return nil end
  return clean
end
function M.encode_condition(value)
  value = M.condition(value)
  if not value then return nil end
  return tostring(value.hpMin or "") .. "," .. tostring(value.hpMax or "")
end
function M.decode_condition(text)
  local low, high = tostring(text or ""):match("^([%-]?%d*),([%-]?%d*)$")
  if not low then return nil end
  return M.condition({ hpMin = low, hpMax = high })
end
function M.bind(book, state, index)
  bindings[book] = { state = state, index = index }
  return book
end
function M.original_armor_type(book)
  local binding = bindings[book]
  if binding then return Core.get_original_armor(binding.state, binding.index).armor_type end
end
function M.entity(book)
  local binding = bindings[book]
  if not binding then return book end
  local state, index = binding.state, binding.index
  if index == state.profile_index then return state end
  local entity = { max_hit_points = state.profile_max_hit_points and state.profile_max_hit_points[index] }
  for _, key in ipairs(Core.Damage.SURVIVAL_FIELDS) do
    entity[key] = state["profile_" .. key] and state["profile_" .. key][index]
  end
  return entity
end
function M.active(condition, entity)
  if not condition then return true end
  local hp = tonumber(entity and entity.hit_points)
  if condition.hpMin ~= nil or condition.hpMax ~= nil then
    if not hp or hp ~= hp then return false end
    if condition.hpMin ~= nil and hp < condition.hpMin or condition.hpMax ~= nil and hp > condition.hpMax then return false end
  end
  return true
end
function M.each_passive(book, callback, entity)
  entity = entity or M.entity(book)
  for _, spell in ipairs(book.spells or book) do
    if spell.kind == "passive" and spell.enabled and M.active(spell.condition, entity) then
      for _, effect in ipairs(spell.effects or {}) do
        callback({ title = spell.name, stat = effect.stat, value = effect.value, active = true })
      end
    end
  end
  Core.Resources.each_bonus(book, callback, entity)
  if Core.LevelPassives then Core.LevelPassives.each_stat(book, callback) end
end
function M.each_manual(book, callback)
  local saved = book and book.gmModifiers
  for _, record in ipairs(type(saved) == "table" and saved.entries or {}) do
    for _, mod in ipairs(record.modifiers) do callback({ title = record.name, stat = mod.stat, value = mod.value, active = true }) end
  end
end
function M.total(book, stat, entity)
  if not book then return 0 end
  local total = 0
  local function add(mod) if mod.stat == stat then total = total + mod.value end end
  M.each_passive(book, add, entity)
  M.each_manual(book, add)
  return total + (Core.CombatEffects and Core.CombatEffects.stat(book, stat) or 0)
end
function M.damage_bonus(book, spell)
  if spell.damageType == "support" then return 0 end
  local kind = spell.damageType
  if kind == "custom" then
    kind = "magic"
    for _, tag in ipairs(spell.damageTags or {}) do if Core.Damage.family(tag) == "physique" then kind = "physical"; break end end
  end
  return math.max(-1000000, math.min(1000000, M.total(book, kind == "physical" and "damage_physical" or "damage_magic")))
end
function M.threshold(entity, book)
  local base = Core.parse_unconscious_at(entity and entity.unconscious_at) or 0
  return math.max(-1000000, math.min(1000000, base + M.total(book, "unconscious_at", entity)))
end
function M.maximum(entity, book, maximum)
  local binding = book and bindings[book]
  if maximum == nil and binding then maximum = binding.state.profile_max_hit_points and binding.state.profile_max_hit_points[binding.index] end
  local base = Core.normalize_max_hit_points(maximum or entity and entity.max_hit_points, entity and entity.hit_points)
  return math.max(1, math.min(1000000, base + M.total(book, "max_hit_points", entity)))
end
function M.clamp_hit_points(entity, book, maximum)
  local changed = false
  local health = tonumber(entity and entity.hit_points)
  if not health then return false end
  -- Ramener les PV au maximum autorisé peut activer un autre effet conditionnel. Cette opération ne soigne jamais.
  while true do
    local cap = M.maximum(entity, book, maximum)
    if health <= cap then break end
    health = cap
    entity.hit_points, changed = health, true
  end
  return changed
end
function M.defenses(value, book, entity)
  local defenses = Core.Damage.defenses(value)
  local bonus = defenses.rdb_common + M.total(book, "rdb", entity)
  defenses.rdb_physical = math.max(0, math.min(1000000, defenses.rdb_physical + bonus + M.total(book, "rdb_physical", entity)))
  defenses.rdb_magic = math.max(0, math.min(1000000, defenses.rdb_magic + bonus + M.total(book, "rdb_magic", entity)))
  defenses.rdb_common = 0
  defenses.rdb = math.min(defenses.rdb_physical, defenses.rdb_magic)
  for _, tag in ipairs(Core.Damage.TAGS) do
    defenses.resists[tag] = math.max(-1000000, math.min(1000000, (defenses.resists[tag] or 0) + M.total(book, "rd_" .. tag, entity)))
  end
  return defenses
end
function M.armor_reductions(snapshot, book, entity, normalBonus, criticalBonus)
  return math.max(0, snapshot.rda + (normalBonus or 0) + M.total(book, "rda", entity)),
    math.max(0, snapshot.rda_crit + (criticalBonus or 0) + M.total(book, "rda_crit", entity))
end
function M.snapshot(entity, book)
  local snapshot = Core.get_survival_snapshot(entity, book)
  snapshot.rda, snapshot.rda_crit = M.armor_reductions(snapshot, book, entity)
  snapshot.unconscious_at = M.threshold(entity, book)
  snapshot.max_hit_points = M.maximum(entity, book)
  return snapshot
end
function M.harmful(mod)
  return mod.stat == "unconscious_at" and mod.value > 0 or mod.stat ~= "unconscious_at" and mod.value < 0
end

-- Les effets du MJ sont enregistrés avec leur cible et laissent intactes les valeurs de base.
function M.normalize_manual(value)
  if value == nil then return { entries = {}, revision = 0 } end
  if type(value) ~= "table" or type(value.entries) ~= "table" or #value.entries > 40 then return nil end
  local result = { entries = {}, revision = M.integer(value.revision, 0, 10000000000000) or 0, owner = value.owner }
  local ids = {}
  for _, record in ipairs(value.entries) do
    if type(record) ~= "table" or type(record.id) ~= "string" or #record.id > 60 or not record.id:match("^[%w%-]+$") or ids[record.id]
        or type(record.name) ~= "string" or #record.name < 1 or #record.name > 80 or record.name:find("[%c|]") then return nil end
    local action = Core.SpellActions.normalize({ modifiers = record.modifiers })
    if not action or #action.modifiers == 0 then return nil end
    local clean = { id = record.id, name = record.name, modifiers = action.modifiers }
    if record.combatId ~= nil then
      if type(record.combatId) ~= "string" or #record.combatId > 100 or record.combatId == "" then return nil end
      clean.combatId = record.combatId
      if record.expires ~= nil then
        clean.expires = M.integer(record.expires, 1, 1000000)
        if not clean.expires then return nil end
      end
    elseif record.expires ~= nil then return nil end
    ids[record.id], result.entries[#result.entries + 1] = true, clean
  end
  return result
end
function M.sync(book, combat)
  local saved = book.gmModifiers
  if not saved or not combat.active and not combat.combatId then return false end
  local changed = false
  for i = #saved.entries, 1, -1 do
    local record = saved.entries[i]
    if record.combatId and (not combat.active or record.combatId ~= tostring(combat.combatId or "") or record.expires and combat.round >= record.expires) then
      table.remove(saved.entries, i); changed = true
    end
  end
  return changed
end

function M.encode_manual(value)
  local saved = M.normalize_manual(value)
  if not saved then return nil end
  local fields = { saved.owner or "", saved.revision, #saved.entries }
  for _, entry in ipairs(saved.entries) do
    for _, value in ipairs({ entry.id, entry.name, entry.combatId or "", entry.expires or "", Core.SpellActions.serialize({ modifiers = entry.modifiers }) }) do fields[#fields + 1] = value end
  end
  return Core.Spells.encode_fields(fields)
end
function M.decode_manual(text)
  local fields = Core.Spells.decode_fields(text)
  local count = fields and M.integer(fields[3], 0, 40)
  if not count or #fields ~= 3 + count * 5 then return nil end
  local saved = { owner = fields[1], revision = fields[2], entries = {} }
  for i = 1, count do
    local at = 4 + (i - 1) * 5
    local action = Core.SpellActions.deserialize(fields[at + 4])
    if not action then return nil end
    saved.entries[i] = { id = fields[at], name = fields[at + 1], combatId = fields[at + 2] ~= "" and fields[at + 2] or nil,
      expires = fields[at + 3] ~= "" and fields[at + 3] or nil, modifiers = action.modifiers }
  end
  return M.normalize_manual(saved)
end
