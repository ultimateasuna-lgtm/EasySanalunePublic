local UI, Core = _G.EasySanaluneUI, _G.EasySanaluneCore
local W, I, M = UI.Widgets, UI._internals, Core.Modifiers
local L = _G.EasySanaluneLocale.get

function UI.BuildHPCondition(parent, y, changed, points, layout)
  local controls = {}
  local keys = points and { "pointsMin", "pointsMax" } or { "hpMin", "hpMax" }
  for index, key in ipairs(keys) do
    local width = layout and layout.width or 78
    local x = layout and (layout.left + (index - 1) * (width + layout.gap)) or (10 + (index - 1) * 268)
    local label = W.Label(parent, L("modifier_" .. key), 10)
    label:SetPoint("TOPLEFT", x, y + (layout and 16 or -5))
    local box = _G.StdUi:SimpleEditBox(parent, width, 24, "")
    box:SetPoint("TOPLEFT", x + (layout and 0 or 167), y); box:SetMaxLetters(8); W.EditBox(box)
    W.Tooltip(box, L(points and "modifier_points_hint" or "modifier_condition_hint"))
    if changed then box:HookScript("OnTextChanged", function(self, user) if user then changed(key, self:GetText()) end end) end
    controls[key] = box
  end
  function controls:Set(value)
    value = value or {}
    for _, key in ipairs(keys) do self[key]:SetText(tostring(value[key] or "")) end
  end
  function controls:Get() return M.condition({ hpMin = self.hpMin:GetText(), hpMax = self.hpMax:GetText() }) end
  function controls:ClearFocus() for _, key in ipairs(keys) do self[key]:ClearFocus() end end
  return controls
end

function UI.ModifierSummary(modifiers)
  local labels = {}
  for _, option in ipairs(UI.Buffs.GetSpellStatOptions()) do labels[option.key] = option.label end
  local parts = {}
  for _, mod in ipairs(modifiers or {}) do parts[#parts + 1] = (labels[mod.stat] or mod.stat) .. string.format(" %+d", mod.value) end
  return table.concat(parts, ", ")
end
function UI.HPConditionText(condition)
  local parts = {}
  if condition and condition.hpMin then parts[#parts + 1] = L("modifier_condition_min", condition.hpMin) end
  if condition and condition.hpMax then parts[#parts + 1] = L("modifier_condition_max", condition.hpMax) end
  return table.concat(parts, ", ")
end

function UI.EffectiveStatsText(book)
  local entity = M.entity(book)
  local defenses = M.defenses(book.damageDefenses or book.damage_defenses, book, entity)
  local parts = { L("modifier_effective_values"), L("modifier_effective_hp", tonumber(entity.hit_points) or 0, M.maximum(entity, book)),
    L("modifier_effective_threshold", M.threshold(entity, book)),
    L("damage_rdb") .. " " .. L("damage_rdb_values", defenses.rdb_physical, defenses.rdb_magic),
    L("modifier_effective_speed", Core.Movement.clamp_speed((tonumber(entity.movement_speed) or 100) + M.total(book, "movement_speed", entity))) }
  for _, tag in ipairs(Core.Damage.TAGS) do
    if (defenses.resists[tag] or 0) ~= 0 then parts[#parts + 1] = L("modifier_stat_rd_" .. tag) .. " " .. defenses.resists[tag] end
  end
  return table.concat(parts, " · ")
end
