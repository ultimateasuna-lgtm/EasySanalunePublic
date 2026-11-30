local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, M, A = UI._internals, Core.Spells, Core.Modifiers, Core.SpellActions
local serial, contexts, incoming, pending, receipts = 0, setmetatable({}, { __mode = "k" }), {}, {}, {}
local epoch = tostring(GetServerTime()) .. "-" .. math.floor(GetTime() * 1000)
local function token()
  serial = serial + 1
  return "m" .. epoch .. "-" .. serial
end
local function context(book)
  if not contexts[book] then contexts[book] = token() end
  return contexts[book]
end
local function combat_key()
  local combat = UI.GetCombatState()
  return combat.active and tostring(combat.combatId or "") or ""
end
function UI.CanManageGMModifiers()
  local combat = UI.GetCombatState()
  return I.getState().mj_enabled and (not combat.active or UI.SpellSamePlayer(combat.startedBy, UnitName("player")))
end
local function changed(book)
  _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  if UI.RefreshSpellModifiers then UI.RefreshSpellModifiers() end
  if UI.RefreshMobVitality then UI.RefreshMobVitality(book) end
  if UI.RefreshGMModifierUI then UI.RefreshGMModifierUI() end
end
function UI.SyncGMModifiers(combat)
  local state, any = I.getState(), false
  for _, books in ipairs({ state.profile_spells or {}, state.mj_mobs or {} }) do
    for _, book in pairs(books) do
      if M.sync(book, combat) then
        book.gmModifiers.revision = book.gmModifiers.revision + 1
        any = true
      end
    end
  end
  if any then _G.EASY_SANALUNE_SAVED_STATE = state; if UI.RefreshGMModifierUI then UI.RefreshGMModifierUI() end end
  return any
end
local function send(payload, recipient, id)
  local parts = S.split_payload(payload, 155)
  if not parts or #parts > 400 or #payload > 60000 then return false end
  for index, chunk in ipairs(parts) do
    local packet = table.concat({ "GM_MOD", "1", id, index, #parts, chunk }, "|")
    if #packet > 255 then return false end
    UI.SendSpellPacket(packet, recipient)
  end
  return true
end
local function summary(book)
  return UI.EffectiveStatsText and UI.EffectiveStatsText(book) or ""
end
local function snapshot(book)
  return { token = context(book), saved = M.normalize_manual(book.gmModifiers), summary = summary(book) }
end
local function mutate(book, fields, sender)
  local combat = UI.GetCombatState()
  M.sync(book, combat)
  local saved = M.normalize_manual(book.gmModifiers)
  if not saved then saved = { entries = {}, revision = 0 } end
  if fields[1] == "get" then return "ok" end
  if fields[4] ~= context(book) or tonumber(fields[5]) ~= saved.revision then return "stale" end
  local found
  for index, entry in ipairs(saved.entries) do if entry.id == fields[6] then found = index; break end end
  if fields[1] == "remove" then
    if not found then return "stale" end
    table.remove(saved.entries, found)
  elseif fields[1] == "set" then
    if not found and #saved.entries >= 40 then return "limit" end
    local action = A.deserialize(fields[9])
    if not action or #action.modifiers == 0 then return "invalid" end
    local entry = { id = fields[6], name = fields[7], modifiers = action.modifiers }
    if fields[8] ~= "manual" then
      if not combat.active then return "combat" end
      entry.combatId = combat_key()
      if fields[8] ~= "combat" then
        local turns = M.integer(fields[8], 1, 99)
        if not turns then return "invalid" end
        entry.expires = combat.round + turns
      end
    end
    saved.entries[found or #saved.entries + 1] = entry
  else return "invalid" end
  saved.revision, saved.owner = saved.revision + 1, sender
  local clean = M.normalize_manual(saved)
  if not clean then return "invalid" end
  book.gmModifiers = clean
  changed(book)
  return "ok"
end
local function receive(payload, sender, id)
  local fields = S.decode_fields(payload)
  if not fields or fields[2] ~= combat_key() then return end
  if fields[1] == "reply" then
    local job = pending[id]
    if not job or fields[3] ~= job.target.id or not UI.SpellSamePlayer(sender, job.target.name) or #fields ~= 9 or job.combat ~= combat_key() then return end
    local saved = M.decode_manual(fields[7])
    if not saved or fields[4] == "" then return end
    pending[id] = nil
    job.callback({ token = fields[4], saved = saved, summary = fields[8], status = fields[6] })
    return
  end
  if #fields ~= 9 or fields[3] ~= UnitGUID("player") or not UI.IsSpellMJPeer(sender) then return end
  local unit = UI.SpellGroupUnit(sender)
  local key = unit and UnitGUID(unit) .. ":" .. id
  if not key then return end
  local completed = receipts[key]
  if completed then
    if completed.request == payload then send(completed.reply, sender, id) end
    return
  end
  local book = S.get_list(I.getState())
  local status = mutate(book, fields, sender)
  local current = snapshot(book)
  local reply = S.encode_fields({ "reply", combat_key(), UnitGUID("player"), current.token, current.saved.revision,
    status, M.encode_manual(current.saved), current.summary, "" })
  receipts[key] = { request = payload, reply = reply, at = GetTime() }
  send(reply, sender, id)
end

-- Le jeton du profil et sa révision doivent encore correspondre à ceux consultés avant la modification à distance.
function UI.RequestGMModifiers(target, operation, current, entry, duration, callback)
  if not UI.CanManageGMModifiers() or type(target) ~= "table" or type(callback) ~= "function" then return false end
  local book
  if target.kind == "mob" then book = I.getState().mj_mobs[tonumber(target.id)]
  elseif target.id == UnitGUID("player") then book = S.get_list(I.getState()) end
  local fields = { operation, combat_key(), target.id, current and current.token or "", current and current.saved.revision or 0,
    entry and entry.id or token(), entry and entry.name or "", duration or "manual", entry and A.serialize({ modifiers = entry.modifiers }) or "" }
  if not fields[9] then return false end
  if book then
    local status = mutate(book, fields, UnitName("player"))
    local result = snapshot(book); result.status = status; callback(result)
    return true
  end
  if target.kind ~= "player" or not UI.IsAddonCompatible(target.name) then I.l_print("addon_update_required"); return false end
  local unit = UI.SpellGroupUnit(target.name)
  if not unit or UnitGUID(unit) ~= target.id then return false end
  for _, job in pairs(pending) do if job.target.id == target.id then return false end end
  local id, payload = token(), S.encode_fields(fields)
  local job = { target = target, callback = callback, combat = combat_key() }
  pending[id] = job
  local function retry(attempt)
    if pending[id] ~= job then return end
    if not UI.CanManageGMModifiers() or job.combat ~= combat_key() or attempt > 4 then
      pending[id] = nil; callback({ status = "timeout" }); return
    end
    send(payload, target.name, id)
    C_Timer.After(1.4, function() retry(attempt + 1) end)
  end
  retry(1)
  return true
end
function UI.HandleGMModifierMessage(message, channel, sender)
  if type(message) ~= "string" or not message:match("^GM_MOD|") then return false end
  if channel ~= "WHISPER" or #message > 255 then return true end
  local version, id, part, total, chunk = message:match("^GM_MOD|(%d+)|([%w%-]+)|(%d+)|(%d+)|(.*)$")
  part, total = M.integer(part, 1, 400), M.integer(total, 1, 400)
  local unit = UI.SpellGroupUnit(sender)
  if version ~= "1" or not id or #id > 60 or not part or not total or part > total or not unit then return true end
  if not UI.IsSpellMJPeer(sender) and not (pending[id] and UI.SpellSamePlayer(sender, pending[id].target.name)) then return true end
  local now = GetTime()
  for key, value in pairs(incoming) do if now - value.at > 15 then incoming[key] = nil end end
  for key, value in pairs(receipts) do if now - value.at > 90 then receipts[key] = nil end end
  local key = UnitGUID(unit) .. ":" .. id
  local transfer = incoming[key]
  if not transfer then
    local count = 0; for _ in pairs(incoming) do count = count + 1 end
    if count >= 16 then return true end
    transfer = { total = total, parts = {}, count = 0, bytes = 0, at = now }; incoming[key] = transfer
  end
  if transfer.total ~= total then return true end
  if transfer.parts[part] and transfer.parts[part] ~= chunk then incoming[key] = nil; return true end
  if not transfer.parts[part] then
    transfer.parts[part], transfer.count, transfer.bytes = chunk, transfer.count + 1, transfer.bytes + #chunk
  end
  if transfer.bytes > 60000 then incoming[key] = nil; return true end
  if transfer.count == total then incoming[key] = nil; receive(table.concat(transfer.parts), sender, id) end
  return true
end
