local Core = _G.EasySanaluneCore
local Support = {}
Core.Support = Support

Support.BASE_OUTCOMES = { "critical_failure", "failure", "success", "critical_success" }
Support.OUTCOMES = { "critical_failure", "failure", "success", "critical_success", "double_critical_success" }
Support.DEFAULT_RANGES = {
  critical_failure = { min = 1, max = 10 }, failure = { min = 11, max = 40 },
  success = { min = 41, max = 90 }, critical_success = { min = 91, max = 100 },
}

function Support.validate(ranges)
  if type(ranges) ~= "table" then return nil end
  local result, nextValue = {}, 1
  for _, outcome in ipairs(Support.OUTCOMES) do
    local entry = ranges[outcome]
    if outcome == "double_critical_success" and entry == nil then break end
    if type(entry) ~= "table" then return nil end
    local low, high = tonumber(entry.min), tonumber(entry.max)
    if not low or not high or low ~= nextValue or high < low or high > 1000000
        or low ~= math.floor(low) or high ~= math.floor(high) then return nil end
    result[outcome] = { min = low, max = high }
    nextValue = high + 1
  end
  return result
end

function Support.parse_range(text)
  local low, high = tostring(text or ""):match("^%s*(%d+)%s*%-%s*(%d+)%s*$")
  if not low then low = tostring(text or ""):match("^%s*(%d+)%s*$"); high = low end
  if low then return { min = tonumber(low), max = tonumber(high) } end
end

function Support.format_range(range)
  if not range then return "" end
  return tostring(range.min) .. "-" .. tostring(range.max)
end

function Support.get(state, index)
  index = index or state.profile_index or 1
  if type(state.profile_support_ranges) ~= "table" then state.profile_support_ranges = {} end
  local ranges = Support.validate(state.profile_support_ranges[index])
  if not ranges then
    ranges = Support.validate(Support.DEFAULT_RANGES)
    state.profile_support_ranges[index] = ranges
  end
  return Support.validate(ranges)
end

function Support.set(state, ranges, index)
  local valid = Support.validate(ranges)
  if not valid then return false end
  Support.get(state, index)
  state.profile_support_ranges[index or state.profile_index or 1] = valid
  return true
end

function Support.prepare_profiles(state)
  for index = 1, #(state.profiles or {}) do Support.set(state, Support.get(state, index), index) end
end

function Support.serialize(ranges)
  local valid = Support.validate(ranges)
  if not valid then return nil end
  local fields = {}
  for _, outcome in ipairs(Support.OUTCOMES) do
    if valid[outcome] then fields[#fields + 1] = Support.format_range(valid[outcome]) end
  end
  return table.concat(fields, ",")
end

function Support.deserialize(text)
  if type(text) ~= "string" or #text > 100 then return nil end
  local ranges, index = {}, 0 -- Nono
  for field in (text .. ","):gmatch("([^,]*),") do
    index = index + 1
    if index > 5 then return nil end
    ranges[Support.OUTCOMES[index]] = Support.parse_range(field)
    if not ranges[Support.OUTCOMES[index]] then return nil end
  end
  return (index == 4 or index == 5) and Support.validate(ranges) or nil
end

function Support.classify(roll, ranges)
  local valid, value = Support.validate(ranges), tonumber(roll)
  if not valid or not value or value < 1 or value > 1000000 or value ~= math.floor(value) then return nil end
  for _, outcome in ipairs(Support.OUTCOMES) do
    if valid[outcome] and value <= valid[outcome].max then return outcome end
  end
  -- Les bonus peuvent augmenter le maximum du jet sans déplacer les plages d’issues du profil.
  return valid.double_critical_success and "double_critical_success" or "critical_success"
end
