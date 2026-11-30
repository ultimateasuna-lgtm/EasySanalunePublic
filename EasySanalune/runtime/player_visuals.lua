local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, D = UI._internals, Core.Spells, Core.Damage
local BARRIER_SPELL = 46151
local lastBarrierState, nextBarrierAttempt = nil, 0
local lossVisuals = { { spell = 29659 }, { spell = 29660 } }
local loading, readyAt, refreshPending = false, 0, false
local manualDamageRefresh = false

local function command(text)
  local commands = _G.EpsilonLib and _G.EpsilonLib.AddonCommands
  if commands and type(commands.Send) == "function" then
    commands.Send("EasySanalune", text, nil, false)
    return true
  end
  if type(SendChatMessage) == "function" then
    SendChatMessage("." .. text, "GUILD")
    return true
  end
  return false
end

function UI.GetVisualAuraCount(spell, unit)
  unit = unit or "player"
  if AuraUtil and type(AuraUtil.FindAuraBySpellID) == "function" then
    for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
      local name, _, count = AuraUtil.FindAuraBySpellID(spell, unit, filter)
      if name then return math.max(1, tonumber(count) or 0) end
    end
    return 0
  end
  if type(UnitAura) == "function" then
    for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
      for index = 1, 255 do
        local name, _, count, _, _, _, _, _, _, id = UnitAura(unit, index, filter)
        if not name then break end
        if id == spell then return math.max(1, tonumber(count) or 0) end
      end
    end
    return 0
  end
end

function UI.SyncPlayerBarrierVisual(force)
  if loading or GetTime() < readyAt then return false end
  local state = I.getState()
  if not state then return false end
  local status = D.player_barrier_status(state)
  local desired, count = status.barrier_current > 0, UI.GetVisualAuraCount(BARRIER_SPELL)
  local present
  if count ~= nil then present = count > 0 end
  local now = GetTime()
  if not force and present == desired and (lastBarrierState == nil or lastBarrierState == desired) then
    lastBarrierState = desired
    return false
  end
  if not force and lastBarrierState == desired and (present == nil or now < nextBarrierAttempt) then return false end
  local text = desired and "cast 46151 triggered self" or "unaura 46151 self"
  if command(text) then
    lastBarrierState, nextBarrierAttempt = desired, now + 1
    return true
  end
  return false
end

-- Le second résultat indique si une actualisation manuelle doit continuer.
local function sync_loss_visual(visual, wanted)
  if visual.busy then return false end
  local present, now = UI.GetVisualAuraCount(visual.spell), GetTime()
  local changed = visual.wanted ~= wanted
  if not changed and now < (visual.nextAttempt or 0) then return false, true end
  if changed or present ~= visual.observed then visual.failures = 0 end
  if not changed and present ~= nil and present == visual.observed and visual.expected ~= nil and present ~= visual.expected then
    visual.failures = (visual.failures or 0) + 1
    -- Une aura peut refuser le sort ou plafonner son cumul. Réessayer lorsque les valeurs changent.
    if visual.failures >= 3 then return false end
  end
  local current = present or visual.expected or 0
  -- De nouveaux dégâts ou soins peuvent précéder la confirmation du serveur.
  if changed and now < (visual.nextAttempt or 0) then current = visual.expected or current end
  visual.wanted, visual.observed = wanted, present
  if current == wanted and not (present == nil and visual.expected == nil) then
    visual.expected = current
    return false
  end
  visual.busy, visual.nextAttempt = true, now + 1
  local sent = false
  if wanted < current or present == nil and visual.expected == nil then
    sent = command("unaura " .. visual.spell .. " self")
    if not sent then visual.busy = false; return false end
    current = 0
  end
  -- Limiter le nombre de commandes, même si une sauvegarde contient des valeurs extrêmes.
  for _ = 1, math.min(8, wanted - current) do
    if not command("cast " .. visual.spell .. " triggered self") then break end
    current, sent = current + 1, true
  end
  visual.expected, visual.busy = current, false
  return sent, sent
end

local function sync_damage_visuals(state)
  if loading or GetTime() < readyAt then return false end
  local book = S.get_list(state)
  local snapshot = Core.get_survival_snapshot(state, book)
  local health = math.max(0, Core.Modifiers.maximum(state, book) - snapshot.hit_points)
  local armor = Core.missing_armor_durability(snapshot, Core.get_original_armor(state))
  local hpChanged, hpPending = sync_loss_visual(lossVisuals[1], health)
  local armorChanged, armorPending = sync_loss_visual(lossVisuals[2], armor)
  return hpChanged or armorChanged, hpPending or armorPending
end

function UI.SyncPlayerDamageVisuals()
  local state = I.getState()
  if not state or state.auto_damage_visuals == false then return false end
  local changed = sync_damage_visuals(state)
  return changed
end

function UI.PlayPlayerDamageVisuals(book)
  if book ~= S.get_list(I.getState()) then return end
  UI.SyncPlayerDamageVisuals()
end

-- Relire les auras après le chargement, une fois les commandes du serveur traitées.
-- Une téléportation permet ainsi de reprendre un essai précédemment suspendu.
local function schedule_refresh()
  if not I.getState() then return false end
  refreshPending = true
  readyAt = math.max(GetTime() + 1, nextBarrierAttempt)
  for _, visual in ipairs(lossVisuals) do
    readyAt = math.max(readyAt, visual.nextAttempt or 0)
  end
  return true
end

function UI.RefreshPlayerVisuals()
  if not schedule_refresh() then return false end
  manualDamageRefresh = true
  return true
end

function UI.SetAutomaticDamageVisuals(enabled)
  local state = I.getState()
  state.auto_damage_visuals = enabled
  _G.EASY_SANALUNE_SAVED_STATE = state
  if enabled then
    for _, visual in ipairs(lossVisuals) do
      visual.failures = 0
    end
  end
end

local function sync_visuals()
  if loading or GetTime() < readyAt then return end
  if refreshPending then
    refreshPending = false
    lastBarrierState, nextBarrierAttempt = nil, 0
    for _, visual in ipairs(lossVisuals) do
      visual.wanted, visual.observed, visual.expected = nil, nil, nil
      visual.failures, visual.nextAttempt = 0, 0
    end
  end
  UI.SyncPlayerBarrierVisual()
  local state = I.getState()
  if state and (state.auto_damage_visuals ~= false or manualDamageRefresh) then
    local _, pending = sync_damage_visuals(state)
    manualDamageRefresh = manualDamageRefresh and pending
  end
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
watcher:RegisterEvent("PLAYER_LEAVING_WORLD")
watcher:RegisterEvent("LOADING_SCREEN_ENABLED")
watcher:RegisterEvent("LOADING_SCREEN_DISABLED")
watcher:RegisterEvent("UNIT_AURA")
watcher:SetScript("OnEvent", function(_, event, unit)
  if event == "LOADING_SCREEN_ENABLED" or event == "PLAYER_LEAVING_WORLD" then
    loading = true
  elseif event == "PLAYER_ENTERING_WORLD" or event == "LOADING_SCREEN_DISABLED" then
    loading = false
    schedule_refresh()
  elseif unit == "player" then
    sync_visuals()
  end
end)
-- Couvre aussi les changements de profil, les retraits manuels et les expirations entre deux tours.
C_Timer.NewTicker(0.5, sync_visuals)
