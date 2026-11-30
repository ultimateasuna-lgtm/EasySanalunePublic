-- Incantations et temps de recharge par grimoire. Chaque tour comprend une phase par camp.

local T = {}
_G.EasySanaluneCore.SpellTiming = T

function T.new() return { books = {}, serial = 0 } end

local function phase(combat)
  return combat.phase or (combat.round - 1) * 2 + (combat.side == combat.startSide and 0 or 1)
end

function T.sync(timing, combat)
  local id = combat.active and tostring(combat.combatId or "") or nil
  if id == "" then id = nil end
  if id ~= timing.combatId then
    timing.combatId, timing.books = id, {}
    return true
  end
  return false
end

local function book_state(timing, book)
  if not timing.books[book] then timing.books[book] = { casts = {}, cooldowns = {} } end
  return timing.books[book]
end

function T.status(timing, book, id, combat)
  T.sync(timing, combat)
  if not timing.combatId then return end
  local saved = timing.books[book]
  if not saved then return end
  local ready = saved.cooldowns[id]
  if ready then
    local remaining = math.max(0, math.ceil((ready - phase(combat)) / 2))
    if remaining > 0 then return "cooldown", remaining end
    saved.cooldowns[id] = nil
  end
  local cast = saved.casts[id]
  if cast then return "casting", math.max(0, math.ceil((cast.readyPhase - phase(combat)) / 2)), cast end
end

function T.queue(timing, book, spell, combat, payload)
  if T.status(timing, book, spell.id, combat) or not timing.combatId or spell.castTurns <= 0 then return end
  timing.serial = timing.serial + 1
  local side = payload and payload.actorSide or combat.side
  local startPhase = combat.phase or (combat.round - 1) * 2 + (side == combat.startSide and 0 or 1)
  local cast = { book = book, spell = spell, payload = payload, side = side,
    readyPhase = startPhase + spell.castTurns * 2, round = combat.round + spell.castTurns,
    combatId = timing.combatId, serial = timing.serial, confirmedRound = combat.round, confirmedPhase = phase(combat) }
  book_state(timing, book).casts[spell.id] = cast
  return cast
end

function T.contains(timing, cast)
  local saved = cast and timing.books[cast.book]
  return saved and saved.casts[cast.spell.id] == cast or false
end

function T.cancel(timing, cast)
  if not T.contains(timing, cast) then return false end
  timing.books[cast.book].casts[cast.spell.id] = nil
  return true
end

function T.confirmed(cast, combat)
  return cast.confirmedPhase == phase(combat)
end

function T.continuations(timing, combat)
  T.sync(timing, combat)
  local result = {}
  if not timing.combatId then return result end
  for _, saved in pairs(timing.books) do
    for _, cast in pairs(saved.casts) do
      if not cast.sending and cast.side == combat.side and phase(combat) > cast.confirmedPhase then result[#result + 1] = cast end
    end
  end
  table.sort(result, function(a, b) return a.serial < b.serial end)
  return result
end

function T.confirm(timing, cast, combat)
  if not T.contains(timing, cast) or cast.sending or not combat.active or tostring(combat.combatId) ~= cast.combatId
      or cast.side ~= combat.side then return false end
  cast.confirmedRound = combat.round
  cast.confirmedPhase = phase(combat)
  return true
end

function T.cooldown(timing, book, spell, combat)
  T.sync(timing, combat)
  if not timing.combatId then return end
  if spell.cooldownTurns > 0 then
    local cooldowns = book_state(timing, book).cooldowns
    cooldowns[spell.id] = math.max(cooldowns[spell.id] or 0, phase(combat) + spell.cooldownTurns * 2)
  end
  local members = _G.EasySanaluneCore.Spells.shared_cooldown_members(book, spell)
  if #members >= 2 then
    local cooldowns, turns = book_state(timing, book).cooldowns, spell.sharedCooldownTurns or 0
    for _, member in ipairs(members) do turns = math.max(turns, member.sharedCooldownTurns or 0) end
    for _, member in ipairs(members) do
      cooldowns[member.id] = math.max(cooldowns[member.id] or 0, phase(combat) + turns * 2)
    end
  end
end

function T.due(timing, combat)
  T.sync(timing, combat)
  local due = {}
  if not timing.combatId then return due end
  for _, saved in pairs(timing.books) do
    for _, cast in pairs(saved.casts) do
      if not cast.sending and cast.side == combat.side and phase(combat) >= cast.readyPhase then due[#due + 1] = cast end
    end
  end
  table.sort(due, function(a, b) return a.serial < b.serial end)
  return due
end
