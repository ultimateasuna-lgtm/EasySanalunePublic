local UI = _G.EasySanaluneUI
local I = UI._internals
local Core = _G.EasySanaluneCore

local ADDON_CHANNEL = (Core.Protocol and Core.Protocol.CHANNEL) or "easysanalune2"
local LEGACY_ADDON_CHANNEL = (Core.Protocol and Core.Protocol.LEGACY_CHANNEL) or "easysanalune"
local MJ_EXPIRY = 60

local COMBAT_SESSION = Core.CombatSession.new()

COMBAT_SESSION.syncedMobState = COMBAT_SESSION.syncedMobState or {
  syncId = nil,
  sender = nil,
  activeMobId = nil,
  timestamp = 0,
  expectedCount = 0,
  receivedCount = 0,
  complete = false,
  mobs = {},
}
COMBAT_SESSION.actionHistory = COMBAT_SESSION.actionHistory or {}
COMBAT_SESSION.combatState = COMBAT_SESSION.combatState or {
  active = false,
  round = 0,
  side = "enemy",
  startSide = "enemy",
  turnDuration = 6,
  startedBy = nil,
  history = {},
  trackedPlayers = {},
  playedByTurn = {}, -- ES-R83 : Eranerielle
}
COMBAT_SESSION.playerSurvivalStates = COMBAT_SESSION.playerSurvivalStates or {}
COMBAT_SESSION.recentMobAttackRequests = COMBAT_SESSION.recentMobAttackRequests or {}
COMBAT_SESSION.recentMjAttackRequests = COMBAT_SESSION.recentMjAttackRequests or {}

UI.knownMJs = COMBAT_SESSION.knownMJs
UI.rollBuffer = COMBAT_SESSION.rollBuffer
UI.pendingMJRequests = COMBAT_SESSION.pendingMJRequests
UI.pendingPlayerDefenseRequests = COMBAT_SESSION.pendingPlayerDefenseRequests
UI.completedPlayerDefenses = {}
UI.pendingPlayerResolutions = COMBAT_SESSION.pendingPlayerResolutions
UI.pendingTurnGateRequests = UI.pendingTurnGateRequests or {}
UI.syncedMobState = COMBAT_SESSION.syncedMobState
UI.actionHistory = COMBAT_SESSION.actionHistory
UI.combatState = COMBAT_SESSION.combatState
UI.playerSurvivalStates = COMBAT_SESSION.playerSurvivalStates
UI.recentMobAttackRequests = COMBAT_SESSION.recentMobAttackRequests
UI.recentMjAttackRequests = COMBAT_SESSION.recentMjAttackRequests

I.ADDON_CHANNEL = ADDON_CHANNEL

I.COMBAT_SESSION = COMBAT_SESSION

I.LEGACY_ADDON_CHANNEL = LEGACY_ADDON_CHANNEL
