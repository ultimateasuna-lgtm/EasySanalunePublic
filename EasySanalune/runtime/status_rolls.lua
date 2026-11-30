local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, E = UI._internals, Core.Spells, Core.Statuses
local gates, active, outgoing, queue, serial = {}, {}, {}, {}, 0
local function short(name) return Ambiguate(tostring(name or ""), "short") end
local function phase() local c = UI.GetCombatState(); return { combatId = c.active and tostring(c.combatId or "") or "", round = c.round, side = c.side } end
local function same(p) return p.combatId == "" and not UI.GetCombatState().active or UI.SpellPhaseMatches(p) end
local native_roll = RandomRoll
function UI.StatusRandKind(name)
  local text = Core.Text.fold_accents(tostring(name or "")):lower()
  if text:find("esquive", 1, true) or text == "dodge" then return "DODGE" end
  if text:find("def", 1, true) and text:find("phys", 1, true) then return "PHY_DEF" end
  if text:find("def", 1, true) and text:find("mag", 1, true) then return "MAG_DEF" end
  if text:find("physique", 1, true) then return "ATK_PHY" end
  if text:find("magique", 1, true) then return "ATK_MAG" end
end
function UI.CheckStatusRand(name, role, book)
  book = book or S.get_list(I.getState())
  local kind = UI.StatusRandKind(name)
  if kind == "DODGE" or kind == "PHY_DEF" or kind == "MAG_DEF" then return UI.CanActorDefend(book, kind) end
  if UI.StatusRollContext(book, { name = name }).zero then return true end
  if UI.IsActorUnconscious(book) then return false end
  if UI.ActorStatusFlags(book).enraged and kind ~= "ATK_PHY" and kind ~= "ATK_MAG" then return false end
  return E.can_spell(book, { name = name, damageType = kind == "ATK_PHY" and "physical" or kind == "ATK_MAG" and "magic" or "custom",
    basicPhysical = kind == "ATK_PHY", basicMagic = kind == "ATK_MAG" }, UI.GetCombatState())
end
local pump
local function release(gate)
  if gate.releasing then return end
  gate.releasing = true
  C_Timer.After(0.08, function()
    if active[short(gate.sender)] == gate then active[short(gate.sender)] = nil end
    if gate.localOwned then pump() end
  end)
end
function UI.FilterConditionRoll(roller, roll, low, high, consumer)
  local gate = active[short(roller)]
  if not gate or gate.low ~= low or gate.high ~= high or GetTime() - gate.at > 12 or not same(gate.phase) then return roll end
  if gate.localOwned and gate.dedicated and not gate.drawn then return roll end
  local consumed = gate.consumers[consumer]
  if consumed and consumed.done then return nil end
  consumed = consumed or {}; gate.consumers[consumer] = consumed
  if gate.worst and consumed.first == nil then consumed.first = roll; return nil end
  local result = gate.zero and 0 or gate.worst and math.min(consumed.first, roll) or roll
  consumed.done = true
  if gate.localOwned and not gate.announced then
    gate.announced = true
    if gate.zero then I.l_print("status_zero_roll", gate.context.name or "")
    elseif gate.worst then I.l_print("status_worst_roll", consumed.first, roll, result) end
  end
  -- Un jet dédié ne peut servir ni de rand ordinaire ni de jet d’attaque ou de défense en attente.
  if gate.dedicated then
    release(gate)
    if gate.localOwned and consumer == "resolver" then gate.context.onResult(result, gate.context) end
    return nil
  end
  if consumer == "reader" and gate.localOwned and gate.context.localOnly then
    local raw = result
    result = UI.AdjustStatusTotal(gate.context.book, result, gate.context)
    if raw ~= result then I.l_print("status_modified_roll", gate.context.name, result) end
  end
  release(gate)
  return result
end
local function begin(item)
  local context, combat = item.context, UI.GetCombatState()
  if context.canRoll and not context.canRoll() then pump(); return end
  local flags = UI.StatusRollContext(context.book, context)
  -- Même un jet local ordinaire doit attendre le résultat corrigé par l’état du personnage.
  local needed = context.onResult or flags.disadvantage or flags.zero
    or context.localOnly and (flags.bonus ~= 0 or UI.ActorStatusFlags(context.book).underwater)
  if not needed then
    if context.onLaunch then context.onLaunch() end
    native_roll(item.low, item.high)
    pump()
    return
  end
  serial = serial + 1
  local id = "q" .. GetServerTime() .. "-" .. serial
  local gate = { id = id, sender = UnitName("player"), low = item.low, high = item.high, context = context,
    worst = flags.disadvantage, zero = flags.zero, dedicated = context.onResult ~= nil,
    consumers = {}, at = GetTime(), phase = phase(), localOwned = true }
  active[short(gate.sender)], gates[id] = gate, gate
  local waiting, registered = {}, {}
  local function cancel_draw()
    outgoing[id] = nil
    if context.onLaunch then
      local packet = S.encode_fields({ "STATUS_ROLL_CANCEL", "1", id, gate.phase.combatId })
      for name in pairs(registered) do UI.SendSpellPacket(packet, name) end
    end
    release(gate)
  end
  local function draw()
    if gate.drawn or not same(gate.phase) then return end
    if context.canRoll and not context.canRoll() then cancel_draw(); return end
    gate.drawn = true; outgoing[id] = nil; gate.at = GetTime()
    if context.onLaunch then context.onLaunch() end
    native_roll(item.low, item.high)
    if gate.worst then native_roll(item.low, item.high) end
  end
  if combat.active and (gate.worst or gate.zero or gate.dedicated) then
    for _, target in ipairs(UI.GetSpellTargetCandidates("all_allies", UnitName("player")) or {}) do
      if target.id ~= UnitGUID("player") and UI.IsAddonCompatible(target.name) then waiting[target.name] = true end
    end
    local mj = UI.GetSpellMJ()
    if mj and not UI.SpellSamePlayer(mj, UnitName("player")) then
      if not UI.IsAddonCompatible(mj) then I.l_print("addon_update_required"); release(gate); return end
      waiting[mj] = true
    end
  end
  if not next(waiting) then draw(); return end
  local key = UI.ActorKey(context.book) or UnitGUID("player")
  local packet = S.encode_fields({ "STATUS_ROLL", "1", id, gate.phase.combatId, gate.phase.round, gate.phase.side,
    key, item.low, item.high, gate.worst and "1" or "0", gate.zero and "1" or "0", gate.dedicated and "1" or nil })
  local job = { waiting = waiting, draw = draw, gate = gate }; outgoing[id] = job
  local function send(attempt)
    if outgoing[id] ~= job or not same(gate.phase) then return end
    if context.onLaunch and context.canRoll and not context.canRoll() then cancel_draw(); return end
    if not next(waiting) then draw(); return end
    if attempt > 4 then I.l_print("status_roll_failed"); release(gate); outgoing[id] = nil; return end
    for name in pairs(waiting) do
      registered[name] = true
      UI.SendSpellPacket(packet, name)
    end
    C_Timer.After(0.7, function() send(attempt + 1) end)
  end
  send(1)
end
pump = function()
  local own = active[short(UnitName("player"))]
  if own and GetTime() - own.at <= 12 and same(own.phase) then return end
  if own then active[short(UnitName("player"))] = nil end
  local item = table.remove(queue, 1)
  if item then begin(item) end
end
function UI.RollWithStatuses(low, high, context)
  context = context or {}
  context.book = context.book or S.get_list(I.getState())
  context.kind = context.kind or UI.StatusRandKind(context.name)
  if not context.name then context.name = context.kind or "Rand" end
  context.distance = context.distance or context.targetKey and UI.StatusDistance(context.targetKey)
  local flags = UI.ActorStatusFlags(context.book)
  local function launch(value)
    if context.onLaunch and context.canRoll and not context.canRoll() then return end
    context.book.statusContext = { distance = value.distance, nonSight = value.nonSight }
    UI.PublishActorStatuses(context.book)
    queue[#queue + 1] = { low = low, high = high, context = value }
    pump()
  end
  if (flags.dazzled or flags.blind) and UI.ChooseStatusRollContext then return UI.ChooseStatusRollContext(context.book, context, launch) end
  launch(context)
  return true
end
function UI.HandleStatusRollMessage(message, channel, sender)
  if message:sub(1, 12) ~= "STATUS_ROLL|" and message:sub(1, 16) ~= "STATUS_ROLL_ACK|"
      and message:sub(1, 19) ~= "STATUS_ROLL_CANCEL|" then return false end
  if channel ~= "WHISPER" or #message > 255 or not UI.SpellGroupUnit(sender) then return true end
  local f, combat = S.decode_fields(message), UI.GetCombatState()
  if f[2] ~= "1" or not f[3] or not f[3]:match("^q%d+%-%d+$") or #f[3] > 40 or not combat.active or f[4] ~= tostring(combat.combatId) then return true end
  if f[1] == "STATUS_ROLL_ACK" then
    local job = outgoing[f[3]]
    if #f == 4 and job then
      for name in pairs(job.waiting) do if UI.SpellSamePlayer(name, sender) then job.waiting[name] = nil end end
      if not next(job.waiting) then job.draw() end
    end
    return true
  end
  local guid = UnitGUID(UI.SpellGroupUnit(sender))
  if not guid then return true end
  local key = guid .. ":" .. f[3]
  if f[1] == "STATUS_ROLL_CANCEL" then
    local gate = gates[key]
    if #f == 4 and (not gate or gate.dedicated and not next(gate.consumers)) then
      if gate and active[short(sender)] == gate then active[short(sender)] = nil end
      local cancelled = { cancelled = true }
      gates[key] = cancelled
      C_Timer.After(12, function() if gates[key] == cancelled then gates[key] = nil end end)
    end
    return true
  end
  if gates[key] and gates[key].cancelled then return true end
  local p = { combatId = f[4], round = tonumber(f[5]), side = f[6] }
  local low, high = Core.Damage.amount(f[8]), Core.Damage.amount(f[9])
  local dedicated = #f == 12 and f[12] == "1" and f[7] == guid
  if (#f ~= 11 and not dedicated) or not UI.SpellPhaseMatches(p) or not low or not high or high < low or not f[10]:match("^[01]$") or not f[11]:match("^[01]$")
      or #f[7] > 80 or f[7] ~= guid and not UI.IsSpellMJPeer(sender) then return true end
  if not gates[key] then
    local gate = { sender = sender, low = low, high = high, worst = f[10] == "1", zero = f[11] == "1", dedicated = dedicated,
      consumers = {}, at = GetTime(), phase = p, actorKey = f[7] }
    gates[key], active[short(sender)] = gate, gate
  end
  UI.SendSpellPacket(S.encode_fields({ "STATUS_ROLL_ACK", "1", f[3], p.combatId }), sender)
  return true
end
