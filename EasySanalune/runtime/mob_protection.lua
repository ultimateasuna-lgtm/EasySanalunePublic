local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local I, C, S = UI._internals, Core.Conditions, Core.Spells
local L = _G.EasySanaluneLocale.get
local setup, reaction

local function active_mj()
  local combat = UI.GetCombatState()
  if combat.active and I.getState().mj_enabled and UI.SpellSamePlayer(combat.startedBy, UnitName("player")) then return combat end
end

local function mobs()
  return I.getState().mj_mobs or {}
end

local function display(name)
  return I.escape_chat_message(name)
end

local function kind_name(kind)
  return L(kind == "intervention" and "level_passive_intervention" or "vigilance_" .. kind)
end

local function has_vigilance(mob)
  return S.vigilance_kind(mob.vigilance) or S.has_vigilance(mob.spells)
end

local function available_for_vigilance(id, targetId, target, combat)
  if has_vigilance(target) then return false end
  for other, mob in pairs(mobs()) do
    local state = mob.combatConditions
    local link = state and state.combatId == tostring(combat.combatId) and state.mobVigilance
    if other ~= id and link and link.targets[targetId] == target.name then return false end
  end
  return true
end

local function available_targets(id, kind, combat)
  local choices = {}
  for other, mob in pairs(mobs()) do
    if other ~= id and (kind == "intervention" or available_for_vigilance(id, other, mob, combat)) then
      choices[#choices + 1] = { kind = "mob", id = other, name = mob.name }
    end
  end
  table.sort(choices, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  return choices
end

local function prepare(id, kind, count)
  local combat, mob = active_mj(), mobs()[id]
  if not combat or not mob then return end
  local combatKey = combat.combatId
  local phase = C.phase(combat)
  local state = C.state(mob, combat)
  if kind == "intervention" and (combat.side ~= "enemy" or state.mobIntervention and state.mobIntervention.phase == phase) then
    I.l_print("mj_protection_intervention_timing"); return
  end
  local targets = available_targets(id, kind, combat)
  if #targets < count then I.l_print("mj_protection_no_targets", count); return end
  local title = kind == "intervention" and L("mj_protection_intervention_choose", count) or L("vigilance_choose")
  UI.OpenSpellTargetPicker(title, targets, function(chosen)
    local current = active_mj()
    if not current or current.combatId ~= combatKey or C.phase(current) ~= phase or mobs()[id] ~= mob or #chosen ~= count then return end
    local entries = {}
    for _, target in ipairs(chosen) do
      local ally = mobs()[target.id]
      if not ally or ally.name ~= target.name or kind ~= "intervention" and not available_for_vigilance(id, target.id, ally, current) then return end
      entries[target.id] = ally.name
    end
    if kind == "intervention" then
      if state.mobIntervention and state.mobIntervention.phase == phase then return end
      state.mobIntervention = { phase = phase, targets = entries }
    else
      mob.vigilance = kind
      state.mobVigilance = { kind = kind, targets = entries }
    end
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
    if UI.RefreshMJPanel then UI.RefreshMJPanel() end
  end, count)
end

function UI.OpenMobProtectionSetup(id)
  local mob, combat = mobs()[id], active_mj()
  if not mob or not combat then I.l_print("spell_combat_required"); return end
  if not setup then
    local W = UI.Widgets
    setup = I.create_themed_draggable_modal("EasySanaluneMobProtectionSetup", 398, 265, 285, "mj_mob_protection", true)
    setup.title = W.Label(setup, "", 13, true)
    setup.title:SetPoint("TOPLEFT", 14, -14)
    setup.title:SetPoint("RIGHT", -38, 0)
    W.CloseButton(setup)
    for index, kind in ipairs(S.VIGILANCE_KINDS) do
      local button = W.NewButton(setup, L("mj_protection_designate", kind_name(kind)), 350, function()
        setup:Hide(); prepare(setup.id, kind, 1)
      end)
      button:SetPoint("TOP", 0, -42 - (index - 1) * 34)
    end
    for count = 2, 3 do
      W.NewButton(setup, L("mj_protection_intervention", count), 350, function()
        setup:Hide(); prepare(setup.id, "intervention", count)
      end):SetPoint("TOP", 0, -151 - (count - 2) * 34)
    end
    setup.remove = W.NewButton(setup, L("mj_protection_clear"), 350, function()
      local current, actor = active_mj(), mobs()[setup.id]
      if not current or actor ~= setup.mob then return end
      actor.vigilance, C.state(actor, current).mobVigilance = nil, nil
      _G.EASY_SANALUNE_SAVED_STATE = I.getState()
      setup:Hide()
      if UI.RefreshMJPanel then UI.RefreshMJPanel() end
    end)
    setup.remove:SetPoint("BOTTOM", 0, 14)
  end
  setup.id, setup.mob = id, mob
  local state = C.state(mob, combat)
  local link = state.mobVigilance
  local _, target = next(link and link.targets or {})
  setup.title:SetText(L("mj_protection_title", display(mob.name)) .. (target and " · " .. display(target) or ""))
  setup.remove:SetEnabled(mob.vigilance ~= nil)
  I.apply_modal_position(setup, "mj_mob_protection")
  setup:Show()
end

local function eligible(request)
  return request and not request.noDefenseAttack and not request.vigilanceExclusion
    and not (request.spell and request.spell.mentalAttack)
end

local function allows_vigilance(request)
  if not eligible(request) then return false end
  for _, ancestor in ipairs(request.comboAncestors or {}) do
    if not eligible(ancestor) then return false end
  end
  return true
end

local function find_link(combat, mob, targetId, target, kind)
  local state = mob.combatConditions
  if not state or state.combatId ~= tostring(combat.combatId) then return end
  local link = kind == "intervention" and state.mobIntervention or kind ~= "intervention" and state.mobVigilance
  if not link or link.targets[targetId] ~= target.name then return end
  if kind == "intervention" then
    local phase = C.phase(combat)
    if not link.spent and phase >= link.phase and phase < link.phase + 2
        and not UI.ActorMovementBlocked(mob) then return link end
  elseif link.kind == kind and mob.vigilance == kind and not has_vigilance(target) then return link end
end

local function options(request)
  local combat = active_mj()
  if not combat or not request or request.noDefenseAttack or request.mobProtection then return {} end
  local targetId = tonumber(request.selectedMobId or request.mobId)
  local target = mobs()[targetId]
  if not target then return {} end
  local choices, canVigilance = {}, allows_vigilance(request)
  for id, mob in pairs(mobs()) do
    if id ~= targetId and (UI.CanActorDefend(mob, "PHY_DEF") or UI.CanActorDefend(mob, "MAG_DEF")) then
      for _, kind in ipairs({ "intervention", canVigilance and S.vigilance_kind(mob.vigilance) or nil }) do
        local link = find_link(combat, mob, targetId, target, kind)
        if link then
          choices[#choices + 1] = { id = tostring(id) .. "-" .. kind, kind = "mob",
            name = kind_name(kind) .. " · " .. mob.name, mob = mob, mobId = id, target = target, targetId = targetId,
            protection = kind, link = link }
        end
      end
    end
  end
  table.sort(choices, function(a, b) return a.name < b.name end)
  return choices
end

function UI.HasMobProtectionOptions(request)
  return #options(request) > 0
end

local function valid_choice(request, selected, defense)
  for _, option in ipairs(options(request)) do
    if option.id == selected.id and option.mob == selected.mob and option.link == selected.link
        and UI.CanActorDefend(option.mob, defense) then return option end
  end
end

local function select_defense(defense)
  local id, request, picked = reaction.id, reaction.request, reaction.picked
  if UI.pendingMJRequests[id] ~= request then reaction:Hide(); return end
  local choice = valid_choice(request, picked, defense)
  if not choice then reaction:Hide(); return end
  local res = UI.pendingResolutions[id]
  if res and res.defenderRoll then reaction:Hide(); return end
  choice.defense = defense
  request.mobProtection = choice
  reaction:Hide()
  if choice.protection == "semi" then UI.StartMobSemiVigilance(id, choice) end
  if UI.RefreshMJPanel then UI.RefreshMJPanel() end
end

function UI.OpenMobProtectionReaction(id)
  local request = UI.pendingMJRequests[id]
  local choices = options(request)
  if #choices == 0 then return end
  UI.OpenSpellTargetPicker(L("mj_protection_react"), choices, function(selected)
    if UI.pendingMJRequests[id] ~= request then return end
    local choice = selected[1]
    if not choice then return end
    if not reaction then
      local W = UI.Widgets
      reaction = I.create_themed_draggable_modal("EasySanaluneMobProtectionReaction", 416, 108, 285, "mj_protection_reaction", true)
      reaction.title = W.Label(reaction, "", 12, true)
      reaction.title:SetPoint("TOPLEFT", 14, -14)
      reaction.title:SetPoint("RIGHT", -38, 0)
      W.CloseButton(reaction)
      reaction.physical = W.NewButton(reaction, L("vigilance_physical"), 180, function() select_defense("PHY_DEF") end, true)
      reaction.physical:SetPoint("BOTTOMLEFT", 14, 16)
      reaction.magic = W.NewButton(reaction, L("vigilance_magic"), 180, function() select_defense("MAG_DEF") end, true)
      reaction.magic:SetPoint("BOTTOMRIGHT", -14, 16)
    end
    reaction.id, reaction.request, reaction.picked = id, request, choice
    reaction.physical:SetEnabled(valid_choice(request, choice, "PHY_DEF") ~= nil)
    reaction.magic:SetEnabled(valid_choice(request, choice, "MAG_DEF") ~= nil)
    reaction.title:SetText(display(choice.name))
    I.apply_modal_position(reaction, "mj_protection_reaction")
    reaction:Show()
  end, 1)
end

function UI.RollMobProtection(request, res)
  local choice = request and request.mobProtection
  if not choice or choice.target ~= res.defendingMob or choice.targetId ~= res.defendingMobId then return end
  local combat, actor = active_mj(), mobs()[choice.mobId]
  if not combat or actor ~= choice.mob then return end
  if choice.result then return choice.result end
  if find_link(combat, actor, choice.targetId, choice.target, choice.protection) ~= choice.link
      or not UI.CanActorDefend(actor, choice.defense) then return end
  local low, high = Core.parse_command(actor.rands and actor.rands[choice.defense] or "")
  if not low then low, high = 1, 100 end
  local context = { book = actor, name = choice.defense, kind = choice.defense, targetKey = UI.StatusRequestActor(request) }
  context.distance = context.targetKey and UI.StatusDistance(context.targetKey)
  local flags = UI.StatusRollContext(actor, context)
  -- Un rand natif du MJ pourrait être associé à la défense du mob attaqué.
  local raw = flags.zero and 0 or math.random(low, high)
  if not flags.zero and flags.disadvantage then raw = math.min(raw, math.random(low, high)) end
  local total = UI.AdjustStatusTotal(actor, raw + Core.CombatEffects.mob_bonus(actor, choice.defense), context)
  local crit = Core.CombatEffects.mob_crit(actor, "crit_def_success", tonumber(actor.crit_def_success)) or 0
  choice.result = { kind = choice.protection, total = total, raw = raw, name = actor.name,
    target = { kind = "mob", id = tostring(choice.mobId), name = actor.name }, mob = actor,
    crit = crit, critFailure = tonumber(actor.crit_def_failure_visual) or 0 }
  if choice.protection == "intervention" then
    choice.link.spent = true
    _G.EASY_SANALUNE_SAVED_STATE = I.getState()
  end
  return choice.result
end

function UI.MobProtectionLabel(kind)
  return kind_name(kind)
end
