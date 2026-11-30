-- Les commandes Epsilon prennent le GUID d'apparition, le client expose le GUID de la créature.
local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, MJ, D = UI._internals, Core.MJ, Core.Damage
local bindings, observed, queue = {}, {}, {}
local current, combatId, loading
local spells = { 29659, 29660, 46151 }

function UI.SendEpsilonCommand(text, callback)
  local commands = _G.EpsilonLib and _G.EpsilonLib.AddonCommands
  if not commands or type(commands.Send) ~= "function" then return false end
  local done = false
  local function finish(ok, lines)
    if done then return end
    done = true
    callback(ok, lines)
  end
  C_Timer.After(5, function() finish(false) end)
  commands.Send("EasySanalune", text, finish, false)
  return true
end
local send = UI.SendEpsilonCommand

local function info_guid(lines)
  local found
  for _, line in ipairs(lines or {}) do
    local plain = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H[^|]*|h", ""):gsub("|h", "")
    plain = plain:lower()
    local guid = MJ.npc_guid(plain:match("^%s*guid%s*:%s*%[?(%d+)%f[^%w]")
      or plain:match("^%s*npc guid%s*:%s*%[?(%d+)%f[^%w]"))
    if guid then
      if found and found ~= guid then return nil end
      found = guid
    end
  end
  return found
end

function UI.IsMobNPCGuidUsed(id, guid)
  for otherId, mob in pairs(I.getState().mj_mobs) do
    if otherId ~= id and mob.npc_guid == guid then return true end
  end
  return false
end

function UI.RefreshMobNPCLink()
  if IsInGroup() and UI.GetSpellMJ() and UI.SpellSamePlayer(UI.GetSpellMJ(), UnitName("player")) then
    UI.MaybeAutoRefreshMJMobSync(0.1)
  end
end

function UI.BindMobNPC(id, callback)
  local mob = I.getState().mj_mobs[id]
  local unitGuid, name = MJ.npc_unit_guid(UnitGUID("target")), UnitName("target")
  if not mob or not unitGuid or not name then I.l_print("mj_npc_target_required"); return end
  local oldGuid, oldUnit = mob.npc_guid, mob.npc_unit_guid
  local request = {}
  bindings[id] = request
  local function receive(ok, lines)
    if bindings[id] ~= request then return end
    bindings[id] = nil
    if I.getState().mj_mobs[id] ~= mob or mob.npc_guid ~= oldGuid or mob.npc_unit_guid ~= oldUnit then return end
    if UnitGUID("target") ~= unitGuid then I.l_print("spell_target_changed"); return end
    local guid = ok and info_guid(lines)
    if not guid then I.l_print("mj_npc_info_failed"); return end
    if UI.IsMobNPCGuidUsed(id, guid) then I.l_print("mj_npc_guid_used"); return end
    mob.npc_guid, mob.npc_unit_guid, mob.npc_name = guid, unitGuid, name
    UI.RefreshMobNPCLink()
    callback(guid)
    I.l_print("mj_npc_linked", guid)
  end
  if not send("npc info", receive) then receive(false) end
end

local function finish(job, ok)
  if current ~= job then return end
  current = nil
  if not ok then I.l_print("mj_npc_visual_failed", I.escape_chat_message(job.mob.name), job.guid or "—") end
end

local function valid(job)
  if current ~= job then return false end
  local state, combat = I.getState(), UI.GetCombatState()
  return state.mj_enabled and combat.active and combat.combatId == job.combatId
    and UI.SpellSamePlayer(combat.startedBy, UnitName("player"))
    and state.mj_mobs[job.id] == job.mob and job.mob.name == job.name and job.mob.npc_guid == job.guid
end

local function apply(job, index, previous)
  if not valid(job) then return end
  if loading or UnitGUID("target") ~= job.unit then finish(job, false); return end
  local spell = spells[index]
  if not spell then finish(job, true); return end
  local wanted = job.wanted[index]
  local count = UI.GetVisualAuraCount(spell, "target")
  if count == nil then finish(job, false); return end
  if count == wanted or spell == 46151 and wanted == 1 and count > 0 then apply(job, index + 1); return end
  if previous and (count == previous or count > wanted and count > previous) then finish(job, false); return end
  local command = count > wanted and "unaura " .. spell or "cast " .. spell .. " triggered"
  if not send(command, function(ok)
    if not valid(job) then return end
    if not ok then finish(job, false); return end
    C_Timer.After(0.35, function() apply(job, index, count) end)
  end) then finish(job, false) end
end

local function has_homonym(job)
  local name = job.mob.name:lower()
  for id, mob in pairs(I.getState().mj_mobs) do
    if id ~= job.id and (mob.name or ""):lower() == name then return true end
  end
  return false
end

local function acquire(job, deadline)
  if not valid(job) then return end
  if GetTime() >= deadline then finish(job, false); return end
  if loading then C_Timer.After(0.25, function() acquire(job, deadline) end); return end
  local unit = MJ.npc_unit_guid(UnitGUID("target"))
  if unit and unit == job.mob.npc_unit_guid then
    job.unit = unit
    apply(job, 1)
    return
  end
  local name = job.mob.npc_name or job.mob.name
  if not job.targeted then
    -- Le client Epsilon doit autoriser l'équivalent de /targetexact depuis Lua.
    local target = TargetByName or TargetUnit
    if type(target) == "function" then pcall(target, name, true) end
    job.targeted = true
    C_Timer.After(0.25, function() acquire(job, deadline) end)
    return
  end
  if not unit or UnitName("target") ~= name then
    C_Timer.After(0.25, function() acquire(job, deadline) end)
    return
  end
  if not job.guid then
    if has_homonym(job) then finish(job, false); return end
    job.unit = unit
    apply(job, 1)
    return
  end
  -- Un GUID client peut changer si la créature réapparaît. Vérifier le GUID d'apparition.
  if not send("npc info", function(ok, lines)
    if not valid(job) then return end
    if not ok or UnitGUID("target") ~= unit or info_guid(lines) ~= job.guid then
      finish(job, false)
      return
    end
    job.mob.npc_unit_guid, job.mob.npc_name, job.unit = unit, name, unit
    UI.RefreshMobNPCLink()
    apply(job, 1)
  end) then finish(job, false) end
end

local function teleport(job)
  if not valid(job) then return end
  if not job.guid then finish(job, false); return end
  if not send("npc go " .. job.guid, function(ok)
    if not valid(job) then return end
    if not ok then finish(job, false); return end
    C_Timer.After(0.75, function() acquire(job, GetTime() + 6) end)
  end) then finish(job, false) end
end

local function tick()
  local state, combat = I.getState(), UI.GetCombatState()
  local active = state and state.mj_enabled and combat.active and UI.SpellSamePlayer(combat.startedBy, UnitName("player"))
  if not active or combatId ~= combat.combatId then
    current, observed, queue, combatId = nil, {}, {}, active and combat.combatId or nil
    if not active then return end
  end
  for id, mob in pairs(state.mj_mobs) do
    local guid = MJ.npc_guid(mob.npc_guid)
    if mob.name then
      local wanted = {
        math.max(0, Core.Modifiers.maximum(mob, mob) - mob.hit_points),
        Core.missing_armor_durability(mob, Core.get_mob_original_armor(mob)),
        D.barrier_status(mob.damage_defenses, mob, mob).barrier_current > 0 and 1 or 0,
      }
      local signature = (guid or "") .. ":" .. table.concat(wanted, ":")
      if observed[id] ~= signature then
        if observed[id] or guid and wanted[1] + wanted[2] + wanted[3] > 0 then
          queue[#queue + 1] = { id = id, name = mob.name, mob = mob, guid = guid, wanted = wanted, signature = signature, combatId = combatId }
        end
        observed[id] = signature
      end
    else
      observed[id] = nil
    end
  end
  if current and not valid(current) then current = nil end
  if current or loading then return end
  while #queue > 0 do
    local job = table.remove(queue, 1)
    if observed[job.id] == job.signature and state.mj_mobs[job.id] == job.mob
        and (not job.guid or not UI.IsMobNPCGuidUsed(job.id, job.guid)) then
      current = job
      if has_homonym(job) then teleport(job)
      else acquire(job, GetTime() + 6) end
      return
    end
  end
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("LOADING_SCREEN_ENABLED")
watcher:RegisterEvent("LOADING_SCREEN_DISABLED")
watcher:SetScript("OnEvent", function(_, event) loading = event == "LOADING_SCREEN_ENABLED" end)
C_Timer.NewTicker(0.5, tick)
