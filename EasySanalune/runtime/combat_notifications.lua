local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S = UI._internals, Core.Spells
local L = _G.EasySanaluneLocale.get
local currentId, serial = nil, 0
local pending, incoming, received = {}, {}, {}
local MAX_BYTES, MAX_PARTS = 4096, 32

local function owner()
  return I.getState().mj_enabled and UI.SpellSamePlayer(UI.GetCombatState().startedBy, UnitName("player"))
end

local function sync()
  local combat = UI.GetCombatState()
  local id = combat.active and tostring(combat.combatId or "") or nil
  if currentId ~= id then currentId, pending, incoming, received = id, {}, {}, {} end
  for key, record in pairs(incoming) do if GetTime() - record.at > 30 then incoming[key] = nil end end
  return id
end

local function display(text, kind, target)
  text = I.escape_chat_message(text)
  I.l_print("mj_resolution_text", text)
  I.record_action_history({ kind = kind, target = target, resultText = text })
  if UI.RefreshCharacterDamageHistory then UI.RefreshCharacterDamageHistory() end
end

function UI.BeginCombatReport(text)
  return { parts = { text }, seen = { [text] = true }, remaining = 1, combatId = tostring(UI.GetCombatState().combatId or "") }
end
function UI.AddCombatReport(report, text, kind)
  if not report or report.closed or not text or text == "" then return end
  if not report.seen[text] then report.seen[text] = true; report.parts[#report.parts + 1] = text end
  if kind == "damage" then report.kind = kind end
end
function UI.HoldCombatReport(report)
  if report and not report.closed then report.remaining = report.remaining + 1 end
end
function UI.CompleteCombatReport(report)
  if not report or report.closed then return end
  report.remaining = report.remaining - 1
  if report.remaining > 0 then return end
  report.closed = true
  local combat = UI.GetCombatState()
  if combat.active and report.combatId == tostring(combat.combatId or "") then
    display(table.concat(report.parts, " · "):gsub("[\r\n]+", " / "), report.kind or "spell_effect")
  end
end

function UI.ReportCombatEvent(text, kind, target, notifyMJ)
  display(text, kind, target)
  if not notifyMJ or not sync() or owner() then return end
  local mj = UI.GetCombatState().startedBy
  if not UI.IsSpellMJPeer(mj) then return end
  serial = serial + 1
  local id = "n" .. GetServerTime() .. "-" .. serial
  local payload = S.encode_fields({ currentId, kind, target or "", text })
  if #payload > MAX_BYTES then return end
  local parts = S.split_payload(payload, 160)
  if not parts or #parts > MAX_PARTS then return end
  local job = { combatId = currentId, mj = mj }
  pending[id] = job
  local function attempt(number)
    if sync() ~= job.combatId or pending[id] ~= job or not UI.IsSpellMJPeer(job.mj)
        or not UI.SpellSamePlayer(UI.GetCombatState().startedBy, job.mj) then return end
    if number > 3 then
      pending[id] = nil
      I.l_print("combat_notification_unconfirmed")
      return
    end
    for index, part in ipairs(parts) do
      UI.SendSpellPacket(table.concat({ "COMBAT_NOTICE", "1", id, index, #parts, part }, "|"), mj)
    end
    C_Timer.After(1.5, function() attempt(number + 1) end)
  end
  attempt(1)
end

function UI.NotifyActorUnconscious(book)
  local entity, index = UI.StatusEntity(book)
  if not entity or not index and not owner() then return end
  local state = I.getState()
  local name = index and (UnitName("player") or "?") or entity.name or "?"
  if index and state.profiles[index] ~= name then name = name .. " (" .. state.profiles[index] .. ")" end
  local text = L("combat_unconscious_alert", name, tostring(entity.hit_points),
    tostring(Core.Modifiers.maximum(entity, book)), tostring(Core.Modifiers.threshold(entity, book)))
  if UI.damageNotificationContext then UI.damageNotificationContext.becameUnconscious = true; return end
  UI.ReportCombatEvent(text, "vitality", name, true)
end

function UI.HandleCombatNotificationMessage(message, channel, sender)
  local kind = message:match("^([^|]+)|")
  if kind ~= "COMBAT_NOTICE" and kind ~= "COMBAT_NOTICE_ACK" then return false end
  if channel ~= "WHISPER" or #message > 255 or not sync() then return true end
  local unit = UI.SpellGroupUnit(sender)
  if not unit then return true end
  if kind == "COMBAT_NOTICE_ACK" then
    local id = message:match("^COMBAT_NOTICE_ACK|1|(n%d+%-%d+)$")
    local job = id and pending[id]
    if job and UI.SpellSamePlayer(sender, job.mj) then pending[id] = nil end
    return true
  end
  if not owner() then return true end
  local id, part, count, chunk = message:match("^COMBAT_NOTICE|1|(n%d+%-%d+)|(%d+)|(%d+)|(.*)$")
  part, count = tonumber(part), tonumber(count)
  if not id or #id > 40 or not part or not count or part < 1 or part > count or count > MAX_PARTS
      or #chunk == 0 or #chunk > 160 then return true end
  local guid = UnitGUID(unit)
  if not guid then return true end
  local key = guid .. ":" .. id
  local ack = "COMBAT_NOTICE_ACK|1|" .. id
  if received[key] then UI.SendSpellPacket(ack, sender); return true end
  local record = incoming[key]
  if not record then
    record = { at = GetTime(), count = count, parts = {}, bytes = 0 }
    incoming[key] = record
  end
  if record.count ~= count or record.parts[part] and record.parts[part] ~= chunk then return true end
  if not record.parts[part] then record.parts[part], record.bytes = chunk, record.bytes + #chunk end
  if record.bytes > MAX_BYTES then incoming[key] = nil; return true end
  for index = 1, count do if not record.parts[index] then return true end end
  incoming[key] = nil
  local fields = S.decode_fields(table.concat(record.parts))
  if #fields ~= 4 or fields[1] ~= currentId or fields[2] ~= "damage" and fields[2] ~= "spell_effect" and fields[2] ~= "vitality"
      or #fields[3] > 300 or #fields[4] == 0 or fields[4]:find("[%z\1-\31\127]") then return true end
  received[key] = true
  display(sender .. " · " .. fields[4], fields[2], fields[3])
  UI.SendSpellPacket(ack, sender)
end
