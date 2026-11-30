local Core = _G.EasySanaluneCore or {}
_G.EasySanaluneCore = Core

Core.Movement = Core.Movement or {}
local Movement = Core.Movement

-- Distance de référence en yards pour un tour à 100 % de vitesse.
-- Le MJ peut choisir une autre distance pour le combat.
Movement.FULL_MOVE_YARDS = 30
Movement.MIN_MOVE_YARDS = 1
Movement.MAX_MOVE_YARDS = 999

-- Marge de tolérance pour les imprécisions de mesure et les petits mouvements sur place.
Movement.EXCEED_GRACE_YARDS = 1

-- Vitesse par défaut de la fiche, en pourcentage de la distance de référence.
Movement.DEFAULT_MOVEMENT_SPEED = 100

-- Limites de vitesse de la fiche
Movement.MIN_MOVEMENT_SPEED = 0
Movement.MAX_MOVEMENT_SPEED = 999
Movement.MAX_MARKER_YARDS = 10000

local function to_number(value, fallback)
  local n = tonumber(value)
  if n == nil or n ~= n or n == math.huge or n == -math.huge then
    return fallback
  end
  return n
end

-- Distance commune à 100 %, indépendante de la vitesse propre à la fiche.
function Movement.clamp_yards(value, defaultValue)
  local fallback = to_number(defaultValue, Movement.FULL_MOVE_YARDS)
  local n = math.floor(to_number(value, fallback) + 0.5)
  return math.max(Movement.MIN_MOVE_YARDS, math.min(Movement.MAX_MOVE_YARDS, n))
end

-- Encadrer la vitesse saisie sur la fiche.
function Movement.clamp_speed(value, defaultValue)
  local fallback = to_number(defaultValue, Movement.DEFAULT_MOVEMENT_SPEED)
  local n = to_number(value, fallback)
  n = math.floor(n + 0.5)
  if n < Movement.MIN_MOVEMENT_SPEED then
    n = Movement.MIN_MOVEMENT_SPEED
  elseif n > Movement.MAX_MOVEMENT_SPEED then
    n = Movement.MAX_MOVEMENT_SPEED
  end
  return n
end

-- Convertir la distance parcourue en pourcentage du déplacement disponible.
function Movement.yards_to_percent(yards, fullMoveYards)
  local full = Movement.clamp_yards(fullMoveYards)
  return (to_number(yards, 0) / full) * 100
end

-- Distance en yards correspondant au pourcentage accordé.
function Movement.allowed_yards(budgetPercent, fullMoveYards)
  local budget = Movement.clamp_speed(budgetPercent, Movement.DEFAULT_MOVEMENT_SPEED)
  return (budget / 100) * Movement.clamp_yards(fullMoveYards)
end

-- Calculer le déplacement restant en tenant compte du trajet et du rand du tour.
function Movement.compute(budgetPercent, movedYards, rolled, fullMoveYards, personalCapYards)
  local budget = Movement.clamp_speed(budgetPercent, Movement.DEFAULT_MOVEMENT_SPEED)
  local moved = math.max(0, to_number(movedYards, 0))
  local usedPercent = Movement.yards_to_percent(moved, fullMoveYards)
  local capYards = Movement.allowed_yards(budget, fullMoveYards)
  local personal = to_number(personalCapYards, nil)
  if personal then capYards = math.max(0, personal) end

  local remainingPercent
  if rolled then
    -- Le premier rand du tour termine le déplacement.
    remainingPercent = 0
  else
    remainingPercent = Movement.yards_to_percent(capYards, fullMoveYards) - usedPercent
    if remainingPercent < 0 then
      remainingPercent = 0
    end
  end

  local exceeded = moved > (capYards + Movement.EXCEED_GRACE_YARDS)

  return {
    remainingPercent = math.floor(remainingPercent + 0.5),
    usedPercent = math.floor(usedPercent + 0.5),
    exceeded = exceeded,
    allowedYards = capYards,
    budgetPercent = budget,
    remainingYards = rolled and 0 or math.max(0, capYards - moved),
  }
end

-- Comparer uniquement des positions du même repère, sur la même carte et dans la même phase Epsilon.
function Movement.marker_distance(a, b)
  if type(a) ~= "table" or type(b) ~= "table" or (a.space ~= "unit" and a.space ~= "epsilon")
      or a.space ~= b.space or a.map ~= b.map or not to_number(a.map, nil)
      or (a.phase and b.phase and a.phase ~= b.phase) then return nil, "space" end
  local sum = 0 -- ES-M47 : Cylliha
  for _, axis in ipairs({ "x", "y", "z" }) do
    local first, second = to_number(a[axis], nil), to_number(b[axis], nil)
    if not first or not second then return nil, "position" end
    sum = sum + (first - second) ^ 2
  end
  local distance = math.sqrt(sum)
  if distance > Movement.MAX_MARKER_YARDS then return nil, "distance" end
  return distance
end
