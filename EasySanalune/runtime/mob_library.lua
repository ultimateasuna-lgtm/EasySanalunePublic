local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, MJ, S = UI._internals, Core.MJ, Core.Spells
local PREFIX, CHUNK_BYTES, TIMEOUT = "MOB_LIBRARY|1|", 200, 120
local MAX_CHUNKS = math.ceil(MJ.MAX_MOB_SHARE_BYTES / (CHUNK_BYTES - 3))
local incoming, outgoing, serial
local lastReceived = {}

local function peer_guid(name)
  local unit = UI.SpellPeacefulUnit(name)
  if unit and not UnitIsUnit(unit, "player") and UnitIsConnected(unit) then return UnitGUID(unit) end
end

local function send(recipient, id, action, data)
  return UI.SendSpellPacket(PREFIX .. id .. "|" .. action .. "|" .. (data or ""), recipient)
end

function UI.ImportMobLibrary(payload, count)
  local state = I.getState()
  if not state or not state.mj_enabled then return false end
  local mobs = MJ.decode_mob_share(payload, count)
  if not mobs then return false end
  MJ.add_shared_mobs(state, mobs)
  _G.EASY_SANALUNE_SAVED_STATE = state
  if UI.RefreshMobLibrary then UI.RefreshMobLibrary() end
  if UI.MaybeAutoRefreshMJMobSync then UI.MaybeAutoRefreshMJMobSync() end
  I.l_print("mj_library_imported", #mobs)
  return true
end

function UI.SendMobLibrary(name, payload, count)
  if not I.getState().mj_enabled then return false end
  if outgoing then I.l_print("mj_library_busy"); return false end
  local guid = peer_guid(name)
  if not guid or not UI.IsAddonCompatible(name) then I.l_print("mj_library_peer_unavailable"); return false end
  local parts = S.split_payload(payload, CHUNK_BYTES)
  if not parts or #parts == 0 or #parts > MAX_CHUNKS then I.l_print("mj_library_invalid"); return false end
  serial = (serial or 0) + 1
  local id = GetServerTime() .. "-" .. serial
  local job = { id = id, guid = guid, name = name, parts = parts }
  outgoing = job
  if not send(name, id, "offer", count .. "|" .. #parts) then
    outgoing = nil
    I.l_print("mj_library_peer_unavailable")
    return false
  end
  C_Timer.After(TIMEOUT, function()
    if outgoing == job then outgoing = nil; I.l_print("mj_library_timeout") end
  end)
  I.l_print("mj_library_offer_sent", I.escape_chat_message(name))
  return true
end

local function transmit(job, index)
  if outgoing ~= job or not job.parts[index] then return end
  if not I.getState().mj_enabled or peer_guid(job.name) ~= job.guid
      or not send(job.name, job.id, "part", index .. "|" .. job.parts[index]) then
    outgoing = nil
    I.l_print("mj_library_peer_unavailable")
    return
  end
  if index < #job.parts then C_Timer.After(0.18, function() transmit(job, index + 1) end) end
end

function UI.HandleMobLibraryMessage(message, channel, sender)
  if message:sub(1, 12) ~= "MOB_LIBRARY|" then return false end
  if channel ~= "WHISPER" or #message > 255 or not I.getState().mj_enabled then return true end
  local guid = peer_guid(sender)
  local id, action, data = message:match("^MOB_LIBRARY|1|(%d+%-%d+)|(%a+)|(.*)$")
  if not guid or not id or #id > 30 then return true end
  if action == "offer" then
    local count, total = data:match("^(%d+)|(%d+)$")
    count, total = tonumber(count), tonumber(total)
    if not count or count < 1 or count > MJ.MAX_SHARED_MOBS or total < 1 or total > MAX_CHUNKS then return true end
    if lastReceived[guid] == id then return true end
    if incoming then
      if incoming.guid ~= guid or incoming.id ~= id then send(sender, id, "decline") end
      return true
    end
    if not UI.PromptMobLibrary then return true end
    local job = { guid = guid, id = id, count = count, total = total, parts = {}, received = 0, bytes = 0 }
    incoming = job
    lastReceived[guid] = id
    C_Timer.After(TIMEOUT, function()
      if incoming == job then
        incoming = nil
        if not job.accepted and job.prompt then job.prompt:Hide() end
        send(sender, id, "failed")
      end
      if lastReceived[guid] == id then lastReceived[guid] = nil end
    end)
    job.prompt = UI.PromptMobLibrary(sender, count, function(accepted)
      if incoming ~= job then return end
      if accepted and peer_guid(sender) == guid and I.getState().mj_enabled then
        job.accepted = true
        send(sender, id, "accept")
      else
        incoming = nil
        send(sender, id, "decline")
      end
    end)
  elseif action == "part" then
    local job = incoming
    if not job or not job.accepted or job.guid ~= guid or job.id ~= id then return true end
    local index, chunk = data:match("^(%d+)|(.*)$")
    index = tonumber(index)
    if not index or index < 1 or index > job.total or #chunk == 0 or #chunk > CHUNK_BYTES then return true end
    if job.parts[index] then return true end
    job.parts[index], job.received, job.bytes = chunk, job.received + 1, job.bytes + #chunk
    if job.bytes > MJ.MAX_MOB_SHARE_BYTES then
      incoming = nil
      send(sender, id, "failed")
    elseif job.received == job.total then
      incoming = nil
      local imported = UI.ImportMobLibrary(table.concat(job.parts), job.count)
      send(sender, id, imported and "done" or "failed")
    end
  elseif outgoing and outgoing.id == id and outgoing.guid == guid then
    local job = outgoing
    if action == "accept" and not job.accepted then
      job.accepted = true
      transmit(job, 1)
    elseif action == "decline" or action == "failed" or action == "done" and job.accepted then
      outgoing = nil
      I.l_print(action == "done" and "mj_library_delivered" or action == "decline" and "mj_library_declined" or "mj_library_invalid")
    end
  end
  return true
end
