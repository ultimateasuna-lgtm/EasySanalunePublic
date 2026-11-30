local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, S, D = UI._internals, Core.Spells, Core.Damage
local refreshing = false

local function actor(book)
  local state = I.getState()
  for _, mob in pairs(state.mj_mobs or {}) do if mob == book then return mob end end
  for index, profile in ipairs(state.profile_spells or {}) do
    if profile == book then
      if index == state.profile_index then return state, index end
      local entity = {}
      for _, key in ipairs(D.SURVIVAL_FIELDS) do
        entity[key] = type(state["profile_" .. key]) == "table" and state["profile_" .. key][index] or nil
      end
      return entity, index
    end
  end
end

function UI.IsActorUnconscious(book)
  return Core.is_unconscious(actor(book), book) or Core.Statuses and Core.Statuses.flags(book, UI.GetCombatState()).unconscious ~= nil or false
end

function UI.ActorMovementBlocked(book, combat)
  combat = combat or UI.GetCombatState()
  if not combat.active then return false end
  if UI.IsActorUnconscious(book) then return true, "vitality_unconscious" end
  local conditionBlocked, conditionReason = Core.Conditions.movement_blocked(book, combat)
  if conditionBlocked then return true, conditionReason end
  local saved = book and book.combatVitality
  if type(saved) == "table" and saved.combatId == tostring(combat.combatId or "") and saved.wakeRound == combat.round then
    return true, "vitality_wake_movement"
  end
  return false
end

function UI.VitalityStatusText(book)
  if UI.IsActorUnconscious(book) then return I.l_get("vitality_unconscious") end
  local condition = UI.ConditionsStatusText and UI.ConditionsStatusText(UI.ActorKey(book))
  if condition then return condition end
  local blocked, reason = UI.ActorMovementBlocked(book)
  return I.l_get(blocked and reason or "vitality_conscious")
end

function UI.UpdateActorVitality(book, beforeHP)
  local entity = actor(book)
  if not entity then return false end
  local combat = UI.GetCombatState()
  if UI.SyncStatusHealth then UI.SyncStatusHealth(book) end
  local saved = book.combatVitality
  local knownCombat = combat.active or combat.combatId ~= nil and combat.combatId ~= ""
  local id = knownCombat and tostring(combat.combatId or "") or type(saved) == "table" and saved.combatId or ""
  local health, unconscious = tonumber(entity.hit_points) or 5, UI.IsActorUnconscious(book)
  if type(saved) ~= "table" or saved.combatId ~= id or type(saved.unconscious) ~= "boolean" then
    local previous = beforeHP and { hit_points = beforeHP, unconscious_at = entity.unconscious_at } or entity
    saved = { combatId = id, hp = tonumber(previous.hit_points) or health, unconscious = Core.is_unconscious(previous, book) }
    book.combatVitality = saved
  end
  local changed = saved.unconscious ~= unconscious
  local becameUnconscious = not saved.unconscious and unconscious
  local healthChanged = tonumber(saved.hp) ~= health
  local previousHealth = tonumber(beforeHP) or tonumber(saved.hp) or health
  local wasUnconscious = saved.unconscious or Core.is_unconscious({ hit_points = previousHealth, unconscious_at = entity.unconscious_at }, book)
  local woke = wasUnconscious and not unconscious and health > previousHealth
  if saved.wakeRound and (not combat.active and knownCombat or combat.active and saved.wakeRound ~= combat.round) then
    saved.wakeRound = nil; changed = true
  end
  if woke and combat.active then saved.wakeRound = combat.round; changed = true end
  saved.hp, saved.unconscious = health, unconscious
  if becameUnconscious and UI.NotifyActorUnconscious then UI.NotifyActorUnconscious(book) end
  if woke and combat.active and UI.SetActorProne then UI.SetActorProne(book) end
  if unconscious and UI.CancelIncantationsTargeting then UI.CancelIncantationsTargeting(UI.ActorKey(book)) end
  if unconscious and UI.CancelActorIncantations then UI.CancelActorIncantations(book, "vitality_cast_cancelled") end
  if changed or healthChanged then
    if UI.PublishActorConditions and (book == S.get_list(I.getState()) or not select(2, actor(book))) then UI.PublishActorConditions(book) end
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
    if not refreshing then
      refreshing = true
      if book == S.get_list(I.getState()) then
        if UI.RefreshMovementBudget then UI.RefreshMovementBudget() end
        if UI.RefreshCharacterVitality then UI.RefreshCharacterVitality() end
        if I.refresh_own_survival_hover then I.refresh_own_survival_hover() end
      elseif UI.RefreshMobVitality then UI.RefreshMobVitality(book) end
      if UI.Spells and UI.Spells.Refresh then UI.Spells.Refresh() end
      if healthChanged and UI.RefreshSpellModifiers then UI.RefreshSpellModifiers() end
      refreshing = false
    end
  end
  return changed or healthChanged
end

function UI.SyncVitality()
  local state = I.getState()
  local activeClamped = false
  for _, book in pairs(state.profile_spells or {}) do
    local entity, index = actor(book)
    local beforeHP = entity and entity.hit_points
    if entity and Core.Modifiers.clamp_hit_points(entity, book, state.profile_max_hit_points and state.profile_max_hit_points[index]) then
      state.profile_hit_points[index] = entity.hit_points
      if index == state.profile_index then activeClamped = true end
    end
    UI.UpdateActorVitality(book, beforeHP)
  end
  for _, mob in pairs(state.mj_mobs or {}) do
    local beforeHP = mob.hit_points
    Core.Modifiers.clamp_hit_points(mob, mob)
    UI.UpdateActorVitality(mob, beforeHP)
  end
  if activeClamped then
    if UI.RefreshCharacterDamage then UI.RefreshCharacterDamage() end
    if UI.RefreshLocalBarrier then UI.RefreshLocalBarrier() end
    if UI.SyncPlayerDamageVisuals then UI.SyncPlayerDamageVisuals() end
  end
end
