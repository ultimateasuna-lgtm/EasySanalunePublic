local Core = _G.EasySanaluneCore
local C, D = {}, Core.Damage
Core.Control = C

function C.is_school(spell, school)
  local family = school == "physical" and "physique" or "magique"
  if spell.damageType == school then return true end
  for _, tag in ipairs(spell.damageTags or {}) do if D.family(tag) == family then return true end end
  return false
end

function C.spell_tags(spell)
  if #(spell.damageTags or {}) > 0 then return spell.damageTags end
  return { spell.damageType == "physical" and "physique" or "magique" }
end

function C.stacks(damage, critCount)
  if damage and (damage.target or 0) > 0 then return damage.target end
  return (critCount or 0) >= 2 and 2 or 1
end

function C.interrupt_cost(book, mob)
  local cost = 1
  if mob then
    for _, rank in pairs(D.defenses(book.damage_defenses).bossRanks) do cost = math.max(cost, rank) end
  end
  return cost
end

-- Les contributions se cumulent par effet et étiquette, entre lanceurs.
-- L'identifiant de l'offre rend la retransmission sans effet supplémentaire.
function C.debuff_rank(target, defenses)
  local rank = D.debuff_rank(defenses and defenses.debuffRank) or 1
  if Core.LevelPassives and Core.LevelPassives.choice(target, 80) == "regeneration_resist" then
    return math.max(rank, 2)
  end
  return rank
end

function C.contribute(target, defenses, key, tags, amount, offer, combat, nature)
  if not target or not combat.active or tostring(combat.combatId or "") ~= offer.combatId
      or not D.amount(amount) or amount == 0 then return false, 0, 1 end
  local saved = target.combatControl
  if type(saved) ~= "table" or saved.combatId ~= offer.combatId or type(saved.progress) ~= "table" or type(saved.seen) ~= "table" then
    saved = { combatId = offer.combatId, progress = {}, seen = {} }
    target.combatControl = saved
  end
  local token = offer.id .. ":" .. key
  local threshold = math.max(D.control_threshold(defenses, tags, nature), C.debuff_rank(target, defenses))
  if saved.seen[token] then return false, saved.progress[key] or 0, threshold end
  saved.seen[token] = true
  local total = math.min(threshold, (D.amount(saved.progress[key]) or 0) + amount)
  if total >= threshold then saved.progress[key] = nil; return true, total, threshold end
  saved.progress[key] = total
  return false, total, threshold
end

function C.silence_remaining(target, combat, spell)
  Core.CombatEffects.sync(combat)
  local remaining = 0
  for _, effect in pairs(Core.CombatEffects.records(target) or {}) do
    if effect.silence and (not spell or effect.silenceType == "both" or C.is_school(spell, effect.silenceType or "magic")) then
      remaining = math.max(remaining, (effect.expires or combat.round) - combat.round)
    end
  end
  return remaining
end
