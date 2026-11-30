---@class EasySanaluneOutcomeRange
---@field min integer?
---@field max integer?
---@field text string?
---@field follow string?

---@class EasySanaluneRandEntry
---@field type string?
---@field name string?
---@field info string?
---@field command string?
---@field rand_role string?
---@field is_default boolean?
---@field icon string|number|nil
---@field outcomes table<integer, string>?
---@field outcome_ranges EasySanaluneOutcomeRange[]?
---@field outcome_follow table<integer, string>?
---@field follow string?

---@class EasySanaluneSectionEntry
---@field type string
---@field name string
---@field is_fixed boolean?
---@field expanded boolean?
---@field items EasySanaluneCharEntry[]

---@alias EasySanaluneCharEntry EasySanaluneRandEntry|EasySanaluneSectionEntry

---@class EasySanaluneModalPosition
---@field x number
---@field y number

---@class EasySanaluneMJMob
---@field id integer?
---@field name string?
---@field notes string?
---@field rands table<string, string>?
---@field crit_off_success integer|nil
---@field crit_def_success integer|nil
---@field crit_off_failure_visual integer|nil
---@field crit_def_failure_visual integer|nil
---@field dodge_back_percent integer|nil
---@field hit_points integer|nil
---@field max_hit_points integer|nil
---@field armor_type string|nil
---@field armor_heavy_penalty boolean|nil
---@field durability_current integer|nil
---@field durability_max integer|nil
---@field durability_infinite boolean|nil
---@field rda integer|nil
---@field rda_crit integer|nil
---@field is_support boolean?
---@field support_text string?

---@class EasySanaluneState
---@field pos_x number
---@field pos_y number
---@field dim_show_w number
---@field dim_show_h number
---@field dim_hide_w number
---@field dim_hide_h number
---@field minimap_button_pos number
---@field shown boolean
---@field raid_announce boolean
---@field mj_enabled boolean
---@field mj_movement_yards number
---@field resolution_private_print boolean
---@field auto_damage_visuals boolean|nil
---@field rand_result_reader boolean
---@field issue_whisper_only boolean
---@field profile_mode boolean
---@field mj_mobs table<integer, EasySanaluneMJMob>
---@field mj_active_mob_id integer|nil
---@field mj_player_targets string[]
---@field mj_selected_target string|nil
---@field modal_positions table<string, EasySanaluneModalPosition>
---@field profiles string[]
---@field profile_index integer
---@field profile_chars table<integer, EasySanaluneCharEntry[]>
---@field profile_buffs table<integer, table>
---@field profile_crit_off_success table<integer, number>
---@field profile_crit_def_success table<integer, number>
---@field profile_crit_off_failure_visual table<integer, number>
---@field profile_crit_def_failure_visual table<integer, number>
---@field profile_dodge_back_percent table<integer, number>
---@field profile_movement_speed table<integer, number>
---@field profile_hit_points table<integer, number>
---@field unconscious_at number
---@field profile_unconscious_at table<integer, number>
---@field profile_max_hit_points table<integer, number>
---@field profile_armor_type table<integer, string>
---@field profile_armor_heavy_penalty table<integer, boolean>
---@field profile_original_armor table<integer, table>
---@field profile_durability_current table<integer, number>
---@field profile_durability_max table<integer, number>
---@field profile_durability_infinite table<integer, boolean>
---@field profile_rda table<integer, number>
---@field profile_rda_crit table<integer, number>
---@field buffs table
---@field buffs_visible boolean
---@field buff_dim_w number
---@field buff_dim_h number
---@field crit_off_success number
---@field crit_def_success number
---@field crit_off_failure_visual number
---@field crit_def_failure_visual number
---@field dodge_back_percent number
---@field movement_speed number
---@field hit_points number
---@field armor_type string
---@field armor_heavy_penalty boolean
---@field durability_current number
---@field durability_max number
---@field durability_infinite boolean
---@field rda number
---@field rda_crit number
---@field ui_layout_version integer?
---@field ui_active_module string?
---@field ui_module_order string[]?
---@field ui_appearance table?
---@field ui_custom_themes table<string, table>?
---@field ui_custom_theme_serial integer?
---@field CHARS EasySanaluneCharEntry[]

local StateLib = {}
_G.EasySanaluneStateLib = StateLib

---@type EasySanaluneState
StateLib.DEF_STATE = {
  pos_x = 500,
  pos_y = 500,
  dim_show_w = 325,
  dim_show_h = 400,
  dim_hide_w = 200,
  dim_hide_h = 50,
  minimap_button_pos = 25,
  shown = false,
  raid_announce = false,
  mj_enabled = false,
  mj_movement_yards = 30,
  resolution_private_print = true,
  auto_damage_visuals = true,
  rand_result_reader = false,
  issue_whisper_only = false,
  profile_mode = false,
  mj_mobs = {},
  mj_active_mob_id = nil,
  mj_player_targets = {},
  mj_selected_target = nil,
  modal_positions = {},
  profiles = { "Profil 1" },
  profile_index = 1,
  profile_chars = {},
  profile_buffs = { {} },
  profile_spells = { {} },
  profile_support_ranges = {},
  profile_crit_off_success = { 70 },
  profile_crit_def_success = { 70 },
  profile_crit_off_failure_visual = { 0 },
  profile_crit_def_failure_visual = { 0 },
  profile_dodge_back_percent = { 50 },
  profile_movement_speed = { 100 },
  profile_hit_points = { 5 },
  profile_unconscious_at = { 0 },
  unconscious_at = 0,
  profile_armor_type = { "nue" },
  profile_durability_current = { 5 },
  profile_durability_max = { 5 },
  profile_durability_infinite = { false },
  profile_rda = { 0 },
  profile_rda_crit = { 0 },
  buffs = {},
  buffs_visible = true,
  buff_dim_w = 280,
  buff_dim_h = 320,
  crit_off_success = 70,
  crit_def_success = 70,
  crit_off_failure_visual = 0,
  crit_def_failure_visual = 0,
  dodge_back_percent = 50,
  movement_speed = 100,
  hit_points = 5,
  armor_type = "nue",
  durability_current = 5,
  durability_max = 5,
  durability_infinite = false,
  rda = 0,
  rda_crit = 0,
  CHARS = {
    {
      type = "section",
      name = "Fiche basique",
      is_fixed = true,
      expanded = true,
      items = {
        { type = "rand", name = "Attaque physique", info = "1-100", command = "1-100", rand_role = "offensive", is_default = true },
        { type = "rand", name = "Attaque magique", info = "1-100", command = "1-100", rand_role = "offensive", is_default = true },
        { type = "rand", name = "Soutien", info = "1-100", command = "1-100", rand_role = "support", is_default = true },
        { type = "rand", name = "Défense physique", info = "1-100", command = "1-100", rand_role = "defensive", is_default = true },
        { type = "rand", name = "Défense magique", info = "1-100", command = "1-100", rand_role = "defensive", is_default = true },
        { type = "rand", name = "Esquive", info = "1-100", command = "1-100", rand_role = "defensive", is_default = true },
      }
    },
  }
}

---@class EasySanaluneCoreText
---@field trim fun(value:any):string
---@field sanitize_single_line fun(value:any):string
---@field sanitize_pipe fun(value:any):string
---@field fold_accents fun(value:any):string
---@field normalize_name fun(value:any):string
---@field player_name_key fun(value:any):string
---@field player_names_equal fun(a:any, b:any):boolean

---@class EasySanaluneMJLogic
---@field next_mob_id fun(state:EasySanaluneState):integer
---@field deserialize_profile fun(text:string):table|nil
---@field import_parsed_profile_as_mob fun(state:EasySanaluneState, parsed:table, fallbackName:string, fallbackNotes:string):integer|nil
---@field serialize_profile fun(state:EasySanaluneState):string
---@field get_defense_rand_name fun(defenderRandType:string):string

---@class EasySanaluneResolutionLogic
---@field compute fun(attackRoll:number, defendRoll:number, critOff:number?, critDef:number?):boolean, integer, integer, integer
---@field extract_bonus_from_label fun(text:string):integer
---@field format_text fun(attacker:string, mobName:string, attackRoll:number, defendRoll:number, attackTotal:number?, defendTotal:number?, hit:boolean, diff:number, critCount:integer, defCritCount:integer, attackReason:string?, defenseReason:string?):string

---@class EasySanaluneCombatSessionLogic
---@field new fun():table
---@field next_rand_request_id fun(session:table, playerName:string):string
---@field next_attack_request_id fun(session:table, playerName:string):string
---@field add_known_mj fun(session:table, mjName:string, now:number)
---@field add_roll fun(session:table, roller:string, roll:number, rMin:number, rMax:number, now:number, maxSize:number)
---@field find_roll fun(session:table, rollerName:string, rMin:number, rMax:number, afterTime:number?, now:number, expiry:number, shorten:fun(name:string):string):table|nil
---@field start_mj_resolution fun(session:table, requestId:string, state:EasySanaluneState, defenderRandType:string, defMin:number, defMax:number, now:number, mjName:string, shorten:fun(name:string):string):table|nil
---@field start_player_defense_resolution fun(session:table, requestId:string, state:EasySanaluneState, defenderRandType:string, defMin:number, defMax:number, now:number, defenderName:string, shorten:fun(name:string):string):table|nil

---@class EasySanaluneCore
---@field copy_outcomes fun(outcomes:table|nil):table
---@field copy_outcome_ranges fun(ranges:table|nil):EasySanaluneOutcomeRange[]
---@field copy_outcome_follow fun(follow:table|nil):table<integer, string>
---@field parse_outcome_selector fun(input:string):integer?, integer?
---@field parse_command fun(input:string):(integer|nil), (integer|nil), (string|nil)
---@field normalize_chars fun(chars:EasySanaluneCharEntry[]|nil):EasySanaluneCharEntry[]
---@field deep_clone_chars fun(list:EasySanaluneCharEntry[]|nil):EasySanaluneCharEntry[]
---@field prepare_state fun(savedState:table|nil, defaultState:EasySanaluneState):EasySanaluneState
---@field Text EasySanaluneCoreText?
---@field MJ EasySanaluneMJLogic?
---@field Resolution EasySanaluneResolutionLogic?
---@field CombatSession EasySanaluneCombatSessionLogic?
---@field Protocol table?

---@class EasySanaluneStateLib
---@field DEF_STATE EasySanaluneState
