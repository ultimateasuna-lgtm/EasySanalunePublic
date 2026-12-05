-- Effets associés à chaque issue d’un sort et formats utilisés pour les transmettre.

local Core = _G.EasySanaluneCore
local A, D = { MAX_TARGETS = 240 }, Core.Damage
Core.SpellActions = A
A.PEACEFUL_TURN_SECONDS = 6
A.TARGET_MODES = { "none", "personal", "ally", "enemy", "random_ally", "random_enemy", "random_any", "all_allies", "all_enemies", "everyone", "asterism_draw", "asterism_use" }
A.ASTERISM_AREAS = { asterism_all_allies = "all_allies", asterism_all_enemies = "all_enemies", asterism_everyone = "everyone" }
A.ASTERISM_TARGETS = { asterism_balance = "everyone", asterism_arrow = "enemy", asterism_tower = "ally" }

A.TARGET_SHAPES = { "single", "circle", "cone", "line", "multiple", "chain" }
A.TARGET_FILTERS = { "enemies", "allies", "allies_self", "everyone", "self" }
A.TARGET_PARAMETERS = {
  single = {}, circle = { "diameter" }, cone = { "length", "angle" },
  line = { "length", "width" }, multiple = { "count" }, chain = { "count", "jump" },
}

function A.normalize_targeting(value)
  if type(value) ~= "table" or not A.TARGET_PARAMETERS[value.shape] then return end
  local valid
  for _, filter in ipairs(A.TARGET_FILTERS) do if value.filter == filter then valid = true end end
  if not valid then return end
  local result = { shape = value.shape, filter = value.filter }
  if value.shape == "circle" then
    if value.center ~= "self" and value.center ~= "target" then return end
    result.center = value.center
  end
  for _, key in ipairs(A.TARGET_PARAMETERS[value.shape]) do
    local maximum = key == "angle" and 360 or key == "count" and A.MAX_TARGETS or 999
    local number = Core.Modifiers.integer(value[key], 1, maximum)
    if not number then return end
    result[key] = number
  end
  return result
end

function A.serialize_targeting(value)
  local fields = { value.shape, value.filter, value.center or "" }
  for _, key in ipairs(A.TARGET_PARAMETERS[value.shape]) do fields[#fields + 1] = value[key] end
  return Core.Spells.encode_fields(fields)
end

function A.deserialize_targeting(text)
  local fields = Core.Spells.decode_fields(text)
  local keys = fields and A.TARGET_PARAMETERS[fields[1]]
  if not keys or #fields ~= 3 + #keys then return end
  local value = { shape = fields[1], filter = fields[2], center = fields[3] }
  for index, key in ipairs(keys) do value[key] = fields[3 + index] end
  return A.normalize_targeting(value)
end

function A.target_limit(value)
  return value.shape == "single" and 1 or value.count or A.MAX_TARGETS
end

function A.is_area(targeting)
  local shape = targeting and targeting.shape
  return shape == "circle" or shape == "cone" or shape == "line"
end

function A.area_defense(spell)
  if not A.is_area(spell.targeting) then return nil end
  if spell.damageType == "physical" then return "PHY_DEF" end
  if spell.damageType == "magic" then return "MAG_DEF" end
end

-- Les coordonnées des unités sont exprimées en yards, les dimensions du sort en mètres.
function A.target_distance(first, second)
  local yards = Core.Movement.marker_distance(first, second)
  return yards and yards * 0.9144
end

function A.different_target_space(first, second)
  return first and second and first.space == second.space
    and (first.map ~= second.map or first.phase and second.phase and first.phase ~= second.phase)
end

function A.area_from_distance(value, distance)
  if not distance then return end
  if value.shape == "circle" then return distance <= value.diameter / 2 end
  if distance == 0 then return true end
  if value.shape == "cone" and distance > value.length then return false end
  if value.shape == "line" and distance > math.sqrt(value.length ^ 2 + (value.width / 2) ^ 2) then return false end
end

function A.in_area(value, origin, position, facing)
  if A.different_target_space(origin, position) then return false end
  local distance = A.target_distance(origin, position)
  local inside = A.area_from_distance(value, distance)
  if inside ~= nil or not distance then return inside end
  if type(facing) ~= "number" or facing ~= facing or math.abs(facing) == math.huge then return end
  local x, y = (position.x - origin.x) * 0.9144, (position.y - origin.y) * 0.9144
  if origin.space == "unit" then x, y = y, x end
  local along = x * math.cos(facing) + y * math.sin(facing)
  if value.shape == "cone" then return along >= distance * math.cos(math.rad(value.angle / 2)) end
  local across = y * math.cos(facing) - x * math.sin(facing)
  local z = (position.z - origin.z) * 0.9144
  return along >= 0 and along <= value.length and across * across + z * z <= (value.width / 2) ^ 2
end

function A.is_personal(mode)
  return mode == "personal" or mode == "asterism_draw"
end
A.DEFENSE_TYPES = { "PHY_DEF", "MAG_DEF", "DODGE", "ANY" }

local function integer(value, low, high)
  if type(value) == "string" then value = value:gsub("^%s*−", "-") end
  value = tonumber(value)
  if value and value == math.floor(value) and value >= low and value <= high then return value end
end

function A.valid_mode(mode)
  if A.ASTERISM_TARGETS[mode] or A.ASTERISM_AREAS[mode] then return true end
  for _, value in ipairs(A.TARGET_MODES) do if mode == value then return true end end
  return false
end

function A.valid_defense(kind)
  for _, value in ipairs(A.DEFENSE_TYPES) do if kind == value then return true end end
  return false
end

function A.allows_rdb(damageType, outcome)
  return damageType == "support" and (outcome == "success" or outcome == "critical_success" or outcome == "double_critical_success")
end

function A.double_vigilance_durations(action)
  if action.turns then action.turns = math.min(198, action.turns * 2) end
  if action.silence then action.silence = math.min(198, action.silence * 2) end
  if action.dot then action.dot.turns = math.min(198, action.dot.turns * 2) end
  for _, status in ipairs(action.statuses or {}) do
    local turns = status.turns or Core.Statuses.DEFS[status.id].turns
    if turns then status.turns = math.min(198, turns * 2) end
  end
end

function A.normalize(value)
  if value == nil then return { modifiers = {} } end
  if type(value) ~= "table" then return nil end
  local result = { modifiers = {} }
  if value.silence ~= nil then
    result.silence = integer(value.silence, 1, 198)
    if not result.silence then return nil end
    result.silenceType = value.silenceType or "magic"
    if result.silenceType ~= "magic" and result.silenceType ~= "physical" and result.silenceType ~= "both" then return nil end
  end
  if value.tactic ~= nil then
    if value.tactic ~= "prone" and value.tactic ~= "stand" and value.tactic ~= "grapple" then return nil end
    result.tactic = value.tactic
    result.casterPhysicalRank = integer(value.casterPhysicalRank or 1, 1, 3)
    if not result.casterPhysicalRank then return nil end
  end
  if value.controlStacks ~= nil or value.controlTags ~= nil then
    result.controlStacks, result.controlTags = integer(value.controlStacks, 1, 1000000), D.normalize_tags(value.controlTags)
    if not result.controlStacks or not result.controlTags or #result.controlTags == 0 then return nil end
  end
  if value.statuses ~= nil then
    result.statuses = Core.Statuses and Core.Statuses.normalize_list(value.statuses)
    if not result.statuses then return nil end
    if #result.statuses == 0 then result.statuses = nil end
  end
  if value.selfStatuses ~= nil then
    local statuses = Core.Statuses and Core.Statuses.normalize_list(value.selfStatuses)
    if not statuses then return nil end
    for _, status in ipairs(statuses) do if status.id == "grapple" then return nil end end
    if #statuses > 0 then result.selfStatuses = statuses end
  end
  if value.dispelSchool ~= nil then
    if value.dispelSchool ~= "physical" and value.dispelSchool ~= "magic" and value.dispelSchool ~= "both" then return nil end
    result.dispelSchool = value.dispelSchool
  end
  if value.turns ~= nil then
    result.turns = integer(value.turns, 1, 198)
    if not result.turns then return nil end
  end
  if value.defense then
    local defense = value.defense
    if type(defense) ~= "table" or not A.valid_defense(defense.stat) then return nil end
    local threshold = integer(defense.threshold, defense.stat == "ANY" and -1000000 or 1, 1000000)
    if not threshold then return nil end
    result.defense = { stat = defense.stat, threshold = threshold }
  end
  if value.damage ~= nil then
    result.damage = D.normalize_hit(value.damage)
    if not result.damage then return nil end
  end
  if value.rdb ~= nil then
    local grant = value.rdb
    local amount = type(grant) == "table" and D.amount(grant.amount)
    if not amount or amount == 0 or grant.recipient ~= "self" and grant.recipient ~= "target" then return nil end
    result.rdb = { amount = amount, recipient = grant.recipient }
  end
  if value.dot ~= nil then
    result.dot = D.normalize_dot(value.dot)
    if not result.dot then return nil end
  end
  if value.dotStacks ~= nil then
    result.dotStacks = integer(value.dotStacks, 1, 1000000)
    if not result.dot or not result.dotStacks then return nil end
  end
  if value.silenceStacks ~= nil then
    result.silenceStacks = integer(value.silenceStacks, 1, 1000000)
    if not result.silence or not result.silenceStacks then return nil end
  end
  if value.hot ~= nil then
    result.hot = D.normalize_periodic_range(value.hot)
    if not result.hot then return nil end
  end
  result.resourceGain = Core.Resources.normalize_gain(value.resourceGain)
  if value.heal ~= nil then
    result.heal = integer(value.heal, 1, 1000000)
    if not result.heal then return nil end
  end
  if value.dispel ~= nil then
    if value.dispel ~= "buff" and value.dispel ~= "debuff" and value.dispel ~= "all" then return nil end
    result.dispel, result.dispelCount = value.dispel, integer(value.dispelCount or 1, 0, 100)
    if not result.dispelCount then return nil end
  end
  if value.modifiers ~= nil and type(value.modifiers) ~= "table" then return nil end
  local allowed, seen = {}, {}
  for _, stat in ipairs(Core.Spells.STATS) do allowed[stat] = true end
  for _, modifier in ipairs(value.modifiers or {}) do
    if #result.modifiers >= Core.Spells.MAX_EFFECTS or type(modifier) ~= "table" then return nil end
    local amount = integer(modifier.value, -10000, 10000)
    if not allowed[modifier.stat] or seen[modifier.stat] or not amount then return nil end
    seen[modifier.stat] = true
    if amount ~= 0 then result.modifiers[#result.modifiers + 1] = { stat = modifier.stat, value = amount } end
  end
  return result
end

-- Pour une attaque, la défense de l’issue Réussite donne la DD de lancement.
function A.fixed_attack_defense(spell)
  if spell.damageType == "support" then return nil end
  local success = spell.actions and spell.actions.success
  return success and success.defense or nil
end

function A.has_target(value, ignoreRdb)
  return value and (value.defense or value.heal or value.dispel or #(value.modifiers or {}) > 0
    or D.has_target_hit(value.damage) or value.dot or value.hot or value.silence or value.tactic or #(value.statuses or {}) > 0 or not ignoreRdb and value.rdb and value.rdb.recipient == "target") and true or false
end

function A.has(value)
  return A.has_target(value) or value and (value.rdb ~= nil or value.selfStatuses ~= nil or D.has_hit(value.damage)) or false
end

function A.has_harmful_target(value)
  if value.silence or value.dot or value.tactic and value.tactic ~= "stand" or D.has_target_hit(value.damage) or value.dispel == "buff" or value.dispel == "all" then return true end
  for _, state in ipairs(value.statuses or {}) do if not Core.Statuses.DEFS[state.id].beneficial then return true end end
  for _, modifier in ipairs(value.modifiers) do if Core.Modifiers.harmful(modifier) then return true end end
  return false
end

function A.peaceful(value)
  if A.has_harmful_target(value) or D.has_hit(value.damage) or value.tactic then return false end
  for _, status in ipairs(value.selfStatuses or {}) do
    if not Core.Statuses.DEFS[status.id].beneficial then return false end
  end
  return true
end

function A.serialize(value)
  local action = A.normalize(value)
  if not action then return nil end
  local fields = { action.defense and action.defense.stat or "", action.defense and action.defense.threshold or "",
    action.heal or "", action.dispel or "", action.dispelCount or "", #action.modifiers }
  for _, modifier in ipairs(action.modifiers) do
    fields[#fields + 1], fields[#fields + 2] = modifier.stat, modifier.value
  end
  if action.damage or action.rdb or action.dot or action.hot then
    fields[#fields + 1] = action.turns or ""
    fields[#fields + 1] = action.damage and D.encode_hit(action.damage) or ""
    if action.rdb or action.dot or action.hot then
      fields[#fields + 1], fields[#fields + 2] = action.rdb and action.rdb.amount or "", action.rdb and action.rdb.recipient or ""
    end
    if action.dot or action.hot then fields[#fields + 1] = action.dot and D.encode_dot(action.dot) or "" end
    if action.hot then
      local hot = action.hot.maxAmount .. "," .. action.hot.turns
      if action.hot.minAmount > 0 then hot = hot .. "," .. action.hot.minAmount end
      fields[#fields + 1] = hot
    end
  elseif action.turns then fields[#fields + 1] = tostring(action.turns) end
  if action.silence or action.controlStacks then
    while #fields < 6 + #action.modifiers * 2 + 6 do fields[#fields + 1] = "" end
    fields[#fields + 1] = action.silence and action.silence .. "," .. action.silenceType or ""
    if action.controlStacks then fields[#fields + 1] = D.encode_tags(action.controlTags) .. "," .. action.controlStacks end
  end
  if action.tactic then
    while #fields < 6 + #action.modifiers * 2 + 8 do fields[#fields + 1] = "" end
    fields[#fields + 1], fields[#fields + 2] = action.tactic, action.casterPhysicalRank
  end
  if action.statuses or action.dispelSchool or action.dotStacks or action.silenceStacks or action.selfStatuses then
    while #fields < 6 + #action.modifiers * 2 + 10 do fields[#fields + 1] = "" end
    fields[#fields + 1], fields[#fields + 2] = Core.Statuses.encode_list(action.statuses), action.dispelSchool or ""
  end
  if action.dotStacks or action.silenceStacks or action.selfStatuses then
    fields[#fields + 1] = (action.dotStacks or action.silenceStacks) and ((action.dotStacks or "") .. "," .. (action.silenceStacks or "")) or ""
  end
  if action.selfStatuses then fields[#fields + 1] = Core.Statuses.encode_list(action.selfStatuses) end
  return Core.Spells.encode_fields(fields)
end

function A.deserialize(text, legacyDot)
  local fields = Core.Spells.decode_fields(text)
  local count = fields and integer(fields[6], 0, Core.Spells.MAX_EFFECTS)
  if not count then return nil end
  local length = 6 + count * 2
  local extra = #fields - length
  if extra < 0 or extra == 3 or extra == 9 or extra == 11 or extra > 14 then return nil end
  local turns = fields[length + 1]
  local action = { modifiers = {}, turns = turns ~= "" and turns or nil }
  if extra == 2 or extra >= 4 and fields[length + 2] ~= "" then
    action.damage = D.decode_hit(fields[length + 2])
    if not action.damage then return nil end
  end
  if extra == 4 or extra >= 5 and (fields[length + 3] ~= "" or fields[length + 4] ~= "") then
    action.rdb = { amount = fields[length + 3], recipient = fields[length + 4] }
  end
  if extra == 5 or extra >= 6 and fields[length + 5] ~= "" then
    action.dot = D.decode_dot(fields[length + 5], legacyDot)
    if not action.dot then return nil end
  end
  if extra == 6 or extra >= 7 and fields[length + 6] ~= "" then
    if legacyDot then return nil end
    local maxAmount, turns = fields[length + 6]:match("^(%d+),(%d+)$")
    local minAmount
    if not maxAmount then maxAmount, turns, minAmount = fields[length + 6]:match("^(%d+),(%d+),(%d+)$") end
    if not maxAmount then return nil end
    action.hot = { minAmount = minAmount, maxAmount = maxAmount, turns = turns }
  end
  if extra >= 7 and fields[length + 7] ~= "" then
    action.silence, action.silenceType = fields[length + 7]:match("^(%d+),(%a+)$")
    if not action.silence then return nil end
  end
  if extra >= 8 and fields[length + 8] ~= "" then
    local tags, amount = fields[length + 8]:match("^(%x+),(%d+)$")
    action.controlTags, action.controlStacks = D.decode_tags(tags), amount
    if not action.controlTags or not amount then return nil end
  end
  if extra >= 10 and fields[length + 9] ~= "" then
    action.tactic, action.casterPhysicalRank = fields[length + 9], fields[length + 10]
  elseif extra >= 10 and fields[length + 10] ~= "" then return nil end
  if extra >= 12 then
    action.statuses = Core.Statuses and Core.Statuses.decode_list(fields[length + 11])
    if not action.statuses then return nil end
    action.dispelSchool = fields[length + 12] ~= "" and fields[length + 12] or nil
  end
  if extra >= 13 and (extra == 13 or fields[length + 13] ~= "") then
    local dot, silence = fields[length + 13]:match("^(%d*),(%d*)$")
    if not dot or dot == "" and silence == "" then return nil end
    action.dotStacks = dot ~= "" and dot or nil
    action.silenceStacks = silence ~= "" and silence or nil
  end
  if extra == 14 then
    action.selfStatuses = Core.Statuses and Core.Statuses.decode_list(fields[length + 14])
    if not action.selfStatuses or #action.selfStatuses == 0 then return nil end
  end
  if fields[1] ~= "" then action.defense = { stat = fields[1], threshold = fields[2] }
  elseif fields[2] ~= "" then return nil end
  if fields[3] ~= "" then action.heal = fields[3] end
  if fields[4] ~= "" then action.dispel, action.dispelCount = fields[4], fields[5]
  elseif fields[5] ~= "" then return nil end
  for index = 1, count do action.modifiers[index] = { stat = fields[5 + index * 2], value = fields[6 + index * 2] } end
  return A.normalize(action)
end

function A.normalize_targets(targets)
  if type(targets) ~= "table" or #targets > A.MAX_TARGETS then return nil end
  local result, seen = {}, {}
  for _, target in ipairs(targets) do
    if type(target) ~= "table" or target.kind ~= "player" and target.kind ~= "mob" then return nil end
    local id, name = tostring(target.id or ""), target.name
    if #id == 0 or #id > 80 or type(name) ~= "string" or #name == 0 or #name > 160
        or id:find("[%c|]") or name:find("[%c]") then return nil end
    if target.kind == "mob" and not integer(id, 1, 1000000) then return nil end
    local key = target.kind .. ":" .. id
    if seen[key] then return nil end
    seen[key] = true
    local guid = target.kind == "mob" and target.npcUnitGuid or nil
    if guid and (type(guid) ~= "string" or #guid > 80 or guid:find("[%c|]")) then return nil end
    result[#result + 1] = { kind = target.kind, id = id, name = name, npcUnitGuid = guid }
  end
  return result
end

function A.serialize_targets(targets, withGuid)
  local clean = A.normalize_targets(targets or {})
  if not clean then return nil end
  local fields = { #clean }
  for _, target in ipairs(clean) do
    fields[#fields + 1], fields[#fields + 2], fields[#fields + 3] = target.kind, target.id, target.name
    if withGuid then fields[#fields + 1] = target.npcUnitGuid or "" end
  end
  return Core.Spells.encode_fields(fields)
end

function A.deserialize_targets(text, withGuid)
  local fields = Core.Spells.decode_fields(text)
  local count = fields and integer(fields[1], 0, A.MAX_TARGETS)
  local width = withGuid and 4 or 3
  if not count or #fields ~= 1 + count * width then return nil end
  local targets = {}
  for index = 1, count do
    local start = (index - 1) * width + 2
    local guid = withGuid and fields[start + 3]
    targets[index] = { kind = fields[start], id = fields[start + 1], name = fields[start + 2],
      npcUnitGuid = guid ~= "" and guid or nil }
  end
  return A.normalize_targets(targets)
end
