local Locale = {}
_G.EasySanaluneLocale = Locale

local COLOR_RESET = "|r"
local COLOR_PREFIX_BLUE = "|cff8cc8ff"
local COLOR_SUCCESS_GREEN = "|cff3fd46b"
local COLOR_FAIL_RED = "|cffe35b5b"

local function theme_code(key, fallback)
  local theme = _G.EasySanaluneUI and _G.EasySanaluneUI.Theme
  return theme and theme.TextCode and theme:TextCode(key) or fallback
end

local STRINGS = {
  -- INTERFACE ET COMMANDES COMMUNES

  -- Actions et champs communs
  common_save = "Enregistrer",
  common_cancel = "Annuler",
  common_confirmation = "CONFIRMATION",
  common_delete = "Supprimer",
  common_edit = "Modifier",
  common_new = "Nouveau",
  common_confirm = "Confirmer",
  common_close = "Fermer",
  common_import = "Importer",
  common_reset = "Vider",
  modal_choose = "Choisir",
  modal_create = "Créer",

  -- Fenêtre principale et minicarte
  ui_title = "EasySanalune",
  shell_brand = "EASYSANALUNE",
  shell_status_hint = "Fait par Cylliha pour le Royaume de la Lune",
  shell_minimize_tooltip = "Réduire / restaurer",
  shell_reorder_tooltip = "\nGlisser-déposer pour réorganiser",
  shell_player_mode = "Joueur",
  shell_duplicate_module = "EasySanalune : module déjà enregistré : ",
  minimap_tooltip = "Clic gauche : ouvrir/fermer\nClic droit : réglages\nClic du milieu : recentrer l'interface",
  minimap_title = "EasySanalune",

  -- Modules et infobulles
  module_rands_title = "Rands",
  module_rands_tooltip = "Rands et catégories du profil actif",
  module_character_title = "Fiche",
  module_character_tooltip = "Fiche et statistiques du personnage",
  module_spells_title = "Sorts",
  module_spells_tooltip = "Créer et lancer des sorts, gérer les passifs.",
  module_buffs_title = "Buffs",
  module_buffs_tooltip = "Bonus et malus du profil actif",
  module_mj_title = "MJ",
  module_mj_tooltip = "Mobs, attaques et demandes des joueurs",
  module_settings_title = "Réglages",
  module_settings_tooltip = "Messages, mode MJ, profils et apparence",
  module_guide_title = "Infos",
  module_guide_tooltip = "Aide pour utiliser EasySanalune",
  ui_mj = "MJ",
  ui_mj_window_button = "Fenêtre MJ",
  ui_buffs_button = "Buffs",
  ui_info_button = "Infos",
  ui_info_window_title = "Guide EasySanalune",

  -- Chargement, compatibilité et diagnostic
  addon_loaded = "EasySanalune chargé.",
  addon_reset_detected = "EasySanalune a été réinitialisé.",
  addon_not_loaded = "EasySanalune n’est pas encore chargé.",
  addon_update_required = "Le MJ et les joueurs concernés doivent utiliser une version compatible d’EasySanalune. Mettez l’addon à jour sur tous les clients.",
  debug_crit_format = "[debug crit] %s",
  debug_sync_format = "[debug sync] %s",
  debug_sync_begin = "Synchronisation %s de %s : %d mobs attendus, mob actif %s.",
  debug_sync_entry = "Synchronisation %s de %s : mob %s (%s), soutien %s, actif %s, reçus %d/%d, liste complète %s.",
  debug_sync_end = "Fin de la synchronisation %s de %s : %d mobs reçus sur %d attendus.",
  debug_sync_send_begin = "Envoi %s sur %s : %d mobs.",
  debug_sync_send_entry = "Envoi %s : mob %s (%s).",
  debug_sync_resend = "Nouvel envoi de la fin de synchronisation %s : %d mobs.",
  debug_sync_send_end = "Envoi %s terminé : %d mobs.",
  debug_sync_receive_begin = "Début de synchronisation %s reçu de %s : %s mobs attendus.",
  debug_sync_receive_entry = "Synchronisation %s reçue de %s : mob %s (%s).",
  debug_sync_receive_end = "Fin de synchronisation %s reçue de %s : %s mobs.",
  debug_crit_mj = "Résolution MJ %s : attaque %d, défense %d, écart %d | seuil offensif %s, EC défensif %s, seuil effectif %s (40–100) | seuil défensif %s, EC offensif %s, seuil effectif %s (40–100)",
  debug_crit_defense = "Défense du joueur %s : attaque %d, défense %d, écart %d | seuil offensif %s, EC défensif %s, seuil effectif %s (40–100) | seuil défensif %s, EC offensif %s, seuil effectif %s (40–100)",
  debug_status_enabled = "Diagnostic activé",
  debug_status_disabled = "Diagnostic désactivé",
  debug_crit_usage = "Commande : /easy debug [on|off|toggle|status]",
  debug_sync_usage = "Commande : /easy syncdebug [on|off|toggle|status]",
  debug_crit_unavailable = "[debug crit] indisponible",
  debug_sync_unavailable = "[debug sync] indisponible",
  error_core_missing = "EasySanalune : Core.prepare_state est introuvable. Vérifiez l’ordre des fichiers dans le manifeste.",
  error_state_missing = "EasySanalune : StateLib.DEF_STATE est introuvable. L’état initial ne peut pas être chargé.",
  error_ui_missing = "EasySanalune : l’interface est incomplète. Vérifiez le chargement des fichiers ui/*.lua.",

  -- RÉGLAGES

  -- Messages et mode de jeu
  settings_heading = "RÉGLAGES",
  settings_game_section = "Messages et mode de jeu",
  ui_toggle_raid = "Message raid",
  settings_raid_description = "Annoncer les rands dans le canal du groupe ou du raid.",
  ui_toggle_issue_whisper = "Issues en privé",
  settings_whisper_description = "Garder les issues de rand dans les messages locaux de l'addon.",
  ui_toggle_rand_reader = "Lire les issues",
  settings_reader_description = "Afficher le texte associé au résultat du rand.",
  settings_mj_description = "Activer les outils MJ et annoncer ce rôle aux autres joueurs.",
  ui_resolution_private = "Résolution privée",
  settings_resolution_description = "Afficher les résolutions dans les messages privés de l'addon.",
  settings_profiles = "Gestion des profils",
  settings_profiles_description = "Afficher le bouton + pour créer, renommer, exporter et importer.",
  settings_auto_damage_visuals = "Actualisation automatique des visuels de dégâts",
  settings_auto_damage_visuals_description = "Met à jour les auras de perte de PV et de durabilité d’armure.",

  -- Apparence et disposition
  settings_appearance = "APPARENCE",
  theme_preset_holo = "Holo cyan",
  theme_preset_crimson = "Crimson ops",
  theme_preset_void = "Void purple",
  theme_preset_emerald = "Emerald",
  theme_preset_solar = "Solar gold",
  theme_preset_frost = "Frost",
  theme_preset_rgb = "RGB",
  theme_preset_legacy = "Legacy",
  settings_preset_applied = "Apparence %s appliquée.",
  settings_opacity = "Opacité de la fenêtre",
  settings_apply_opacity = "Appliquer (%)",
  settings_motion = "Animations de l'interface",
  settings_center = "Recentrer l'interface",
  settings_reset_layout = "Disposition par défaut",
  settings_reset_layout_tooltip = "Rétablir l'ordre initial des modules de la barre latérale",

  -- Thèmes personnels
  theme_customize = "Personnaliser ce thème",
  theme_name_label = "Nom de l’apparence personnalisée",
  theme_save_as = "Enregistrer sous…",
  theme_update = "Mettre à jour ce thème",
  theme_delete = "Supprimer ce thème",
  theme_custom_label = "Perso : %s",
  theme_save_hint = "Enregistrer sous crée une variante ; Mettre à jour remplace le thème sélectionné.",
  theme_name_required = "Donnez un nom à votre apparence personnalisée.",
  theme_name_invalid = "Utilisez un nom de 1 à 40 caractères, sans barre verticale ni caractère de contrôle.",
  theme_name_duplicate = "Ce nom existe déjà. Choisissez un autre nom, ou utilisez Mettre à jour pour remplacer votre thème.",
  theme_finish_color = "Validez ou annulez la couleur dans la palette avant d’enregistrer l’apparence.",
  theme_unavailable = "Cette apparence personnalisée n’est plus disponible.",
  theme_saved = "Apparence « %s » enregistrée dans la liste des thèmes.",
  theme_updated = "Apparence « %s » mise à jour.",
  theme_deleted = "Apparence personnalisée supprimée ; les couleurs affichées sont conservées.",
  theme_delete_confirm = "Supprimer l’apparence personnalisée « %s » ?",

  -- Couleurs personnalisées et palette
  settings_colors = "COULEURS PERSONNALISÉES",
  settings_colors_hint = "Cliquez sur une couleur pour ouvrir la palette. Observez les changements en direct, puis validez ou annulez. Choisir une apparence rétablit sa palette.",
  settings_colors_reset = "Rétablir la palette du thème",
  settings_colors_applied = "Couleur enregistrée.",
  settings_colors_cancelled = "Modification annulée ; couleur précédente rétablie.",
  settings_colors_restored = "Palette du thème rétablie.",
  color_picker_title = "PALETTE DE COULEURS",
  color_picker_live = "L’interface suit vos réglages en direct. Valider enregistre ; Annuler ou la croix rétablit la couleur précédente.",
  color_picker_red = "Rouge",
  color_picker_green = "Vert",
  color_picker_blue = "Bleu",
  color_picker_alpha = "Opacité (%)",
  color_picker_hex = "Hexadécimal",
  color_picker_before = "Avant",
  color_picker_after = "Aperçu",
  color_picker_opacity = "Opacité : transparent → opaque",
  color_picker_accept = "Valider",
  color_picker_restore = "Reprendre la couleur précédente",
  color_picker_invalid = "Rouge, vert et bleu : de 0 à 255. Opacité : de 0 à 100 %. Code couleur : #RRGGBB ou #RRGGBBAA.",

  -- Éléments de la palette
  colors_group_accents = "Accents et états",
  colors_group_surfaces = "Fonds de l’interface",
  colors_group_buttons = "Boutons et dégradés",
  colors_group_borders = "Bordures et séparateurs",
  colors_group_text = "Textes",
  colors_group_controls = "Navigation et indicateurs",
  color_ACCENT = "Accent principal",
  color_ACCENT2 = "Accent secondaire / soutien",
  color_HIGHLIGHT = "Mise en valeur / attaque",
  color_DANGER = "Danger",
  color_SUCCESS = "Réussite",
  color_BG = "Fond de la fenêtre",
  color_BG_PANEL = "Panneaux",
  color_BG_ROW = "Lignes",
  color_BG_ROW_ALT = "Lignes alternées",
  color_BG_ROW_HOV = "Lignes survolées",
  color_BG_TABROOT = "Fond des onglets",
  color_BG_SIDEBAR = "Barre latérale",
  color_BG_TITLEBAR = "Barre de titre",
  color_BG_INPUT = "Champs de saisie",
  color_BG_DANGER = "Fond de danger",
  color_BG_SUCCESS = "Fond de réussite",
  color_BG_SELECTION = "Sélection multiple",
  color_BG_DISABLED = "Contrôles désactivés",
  color_BG_BTN = "Fond des boutons",
  color_BG_BTN_HOV = "Boutons survolés",
  color_BG_BTN_PRESS = "Boutons pressés",
  color_GRAD_BTN_TOP = "Dégradé : haut",
  color_GRAD_BTN_BOT = "Dégradé : bas",
  color_GRAD_DGR_TOP = "Danger : dégradé haut",
  color_GRAD_DGR_BOT = "Danger : dégradé bas",
  color_BUTTON_TEXT = "Texte des boutons",
  color_BUTTON_BORDER = "Contour des boutons",
  color_BUTTON_BORDER_PRIMARY = "Contour bouton principal",
  color_BUTTON_BORDER_HOVER = "Contour au survol",
  color_BORDER = "Bordure normale",
  color_BORDER_FOCUS = "Bordure active",
  color_BORDER_SEP = "Séparateurs",
  color_BORDER_GOLD = "Bordure de mise en valeur",
  color_TEXT = "Texte principal",
  color_TEXT_DIM = "Texte secondaire",
  color_TEXT_HINT = "Texte discret",
  color_TEXT_DISABLED = "Texte désactivé",
  color_TEXT_ACCENT = "Titres et accents",
  color_TEXT_CYAN = "Texte cyan",
  color_TEXT_GOLD = "Texte de mise en valeur",
  color_TEXT_RED = "Texte d’erreur",
  color_TEXT_GREEN = "Texte de réussite",
  color_TEXT_BLUE = "Texte bleu / préfixe chat",
  color_TEXT_ORANGE = "Texte d’avertissement",
  color_TAB_NORMAL = "Onglet au repos",
  color_TAB_ACTIVE = "Onglet actif",
  color_TAB_HOVER = "Onglet survolé",
  color_TAB_ACCENT = "Accent des onglets",
  color_TOGGLE_ON = "Case cochée / défense",
  color_TOGGLE_OFF = "Case non cochée",
  color_SCROLLBAR_BG = "Fond du défilement",
  color_SCROLLBAR_THUMB = "Curseur de défilement",
  color_RESOURCE_BAR = "Jauges de ressource",
  color_MOVEMENT_OK = "Déplacement disponible",
  color_MOVEMENT_WARN = "Déplacement limité",
  color_MOVEMENT_DANGER = "Déplacement épuisé",

  -- PROFILS

  -- Sélection, création et transfert
  ui_profile_label = "Profil :",
  ui_profile_default_name = "Profil 1",
  ui_profile_rename = "Renommer",
  ui_profile_modal_new_title = "Nouveau profil",
  ui_profile_modal_rename_title = "Renommer le profil",
  ui_profile_export = "Exporter",
  ui_export_modal_title = "Exporter le profil",
  ui_export_modal_hint = "Sélectionnez tout (Ctrl+A) puis copiez (Ctrl+C)",
  ui_import_modal_title = "Importer un profil",
  ui_import_modal_hint = "Collez ici un export EasySanalune (Ctrl+V)",
  ui_import_default_name = "Profil importé",
  ui_import_success = "Profil importé : %s",
  ui_import_invalid = "Format invalide - collez un texte exporté par EasySanalune.",
  profile_mode_enabled = "Mode profils activé.",
  profile_mode_disabled = "Mode profils désactivé.",
  profiles_help = "/easy profils ouvre les options des profils, /easy pj la fenêtre du joueur et /easy mj celle du MJ.",
  profile_delete_base_forbidden = "Impossible de supprimer le profil de base",

  -- Réinitialisation du profil
  ui_reset = "Réinitialiser",
  ui_reset_profile_popup_text = "Réinitialiser le profil actif ?\n\n- Rétablit les rands et catégories de base.\n- Efface les sorts, ressources et buffs personnalisés.\n- Rétablit les valeurs de la fiche et les plages de soutien.",
  ui_reset_profile_popup_confirm = "Réinitialiser",
  ui_reset_nothing = "Ce profil est déjà réinitialisé.",

  -- FICHE DE PERSONNAGE

  -- Fiche et points de vie
  character_sheet_tab = "Personnage",
  character_heading = "FICHE DE PERSONNAGE",
  character_profile_hint = "Les valeurs sont enregistrées dans le profil actif.",
  character_saved_notice = "Modifications enregistrées",
  character_editor_title = "Fiche de personnage",
  character_vitality_heading = "Identité et vitalité",
  ui_display_name = "Nom d'affichage :",
  ui_current_status_title = "Actuellement",
  ui_survival_version_unknown = "EasySanalune · version inconnue",
  ui_survival_version_older = "EasySanalune v%s (ancienne)",
  ui_survival_version_newer = "EasySanalune v%s (plus récente)",
  ui_label_hit_points = "PV :",
  ui_label_max_hit_points = "PV MAX",
  hit_points_max_invalid = "Les PV max doivent être un entier positif.",
  vitality_status = "État :",
  vitality_unconscious = "Inconscient",
  vitality_conscious = "Conscient",
  vitality_threshold = "Inconscient à (PV)",
  vitality_threshold_hint = "La cible perd conscience à ce nombre de PV ou en dessous (0 par défaut). Un soin qui la ramène au-dessus la réveille. Son déplacement reste bloqué jusqu’à la fin du tour courant.",
  vitality_threshold_invalid = "Le seuil d’inconscience doit être un entier entre -1 000 000 et 1 000 000.",
  hit_points_invalid = "%s saisissez un nombre entier de points de vie.",
  vitality_unconscious_button = "Inconsc.",
  vitality_wake_movement = "Réveil : déplacement bloqué",
  vitality_cannot_cast = "%s est indisponible : le lanceur est inconscient.",
  vitality_cast_cancelled = "le lanceur est inconscient",

  -- Passifs de niveau et Intervention
  level_passives = "Passif de niveau",
  level_passive_level = "Niveau du personnage",
  level_passive_tier = "Niveau %d",
  level_passive_invalid = "Saisissez un niveau entier positif.",
  level_passive_empty = "Le premier palier est disponible au niveau 10.",
  level_passive_no_level = "Renseignez le niveau du personnage pour afficher ses paliers.",
  level_passive_armor = "RDA naturelle · %d/5 de durabilité",
  level_passive_critical_armor = "RDA critique naturelle · %d/5 de durabilité",
  level_passive_critical_bonus = "RDA critique · +1 tant que l’armure tient",
  level_passive_precision = "Précision critique",
  level_passive_precision_70 = "Précision critique",
  level_passive_protection = "Protection critique",
  level_passive_protection_70 = "Protection critique",
  level_passive_constitution_1 = "Constitution supérieure",
  level_passive_constitution_2 = "Constitution supérieure",
  level_passive_constitution_3 = "Constitution excellente",
  level_passive_technique = "Technique améliorée",
  level_passive_reroll_1 = "À un pas de l’échec",
  level_passive_reroll_2 = "À deux pas de l’échec",
  level_passive_double_action = "Double action",
  level_passive_full_life = "Vie remplie",
  level_passive_perfection = "Perfectionnement de l’être",
  level_passive_azerothian = "Constitution sur Azerothienne",
  level_passive_intervention = "Intervention",
  level_passive_intervention_80 = "Intervention",
  level_passive_proactivity = "Proactivité",
  level_passive_regeneration = "Régénération surnaturelle",
  level_passive_regeneration_resist = "Régénération surnaturelle · Demi-boss",
  level_passive_regeneration_heal = "Régénération surnaturelle · Soin",
  level_passive_points = "+%d points de handicap",
  level_passive_points_extra = "+%d points de handicap, +2 points d’aventure et +2 points de réputation max.",
  level_passive_points_info = "Ces points sont affichés à titre indicatif.",
  level_passive_desc_precision = "Réduit de 10 l’écart nécessaire à une réussite critique offensive.",
  level_passive_desc_precision_70 = "Réduit de 10 l’écart nécessaire à une réussite critique offensive et réduit de 10 le seuil d’échec critique défensif de l’adversaire.",
  level_passive_desc_protection = "Réduit de 10 l’écart nécessaire à une réussite critique défensive.",
  level_passive_desc_protection_70 = "Réduit de 10 l’écart nécessaire à une réussite critique défensive et réduit de 10 le seuil d’échec critique offensif de l’adversaire.",
  level_passive_desc_constitution_1 = "+%d PV max.",
  level_passive_desc_constitution_2 = "+%d PV max.",
  level_passive_desc_constitution_3 = "+%d PV max.",
  level_passive_desc_technique = "Choisissez un actif esquivable ou défendable. Il devient au choix inesquivable ou indéfendable.",
  level_passive_desc_reroll_1 = "Une fois par ennemi et par combat, relancez un jet de défense raté et gardez le meilleur résultat.",
  level_passive_desc_reroll_2 = "Une fois par ennemi et par combat, relancez un jet de défense raté et gardez le meilleur résultat. Si vous avez À un pas de l’échec, vous pouvez le faire deux fois par ennemi.",
  level_reroll_offer = "Votre défense contre %s a échoué. Relances restantes contre ce mob : %d.",
  level_reroll_accept = "Relancer la défense",
  level_reroll_decline = "Garder le résultat",
  level_reroll_kept = "Relance défensive : jet conservé %d",
  level_passive_desc_double_action = "Sans déplacement ce tour, vous pouvez faire deux actions sur une même cible. La seconde ne peut pas être critique. Autre option : une fois par tour, après une défense réussie contre un ennemi, vous pouvez agir contre lui. Cette attaque ne peut pas être critique.",
  level_passive_desc_full_life = "+5 points d’actif/passif.",
  level_passive_desc_perfection = "Améliore votre choix du niveau 30. Double action : vous pouvez bouger et la seconde action peut être critique. Au choix, changez de cible ou, après deux critiques consécutifs, faites une troisième action sans critique. La version défensive ajoute 1 dégât à la riposte. Vie remplie : +7 points d’actif/passif. Constitution excellente : RDA naturelle 1, entre l’armure légère et l’état sans armure, avec 5 de durabilité. Elle récupère un point après 48 h sans dégâts.",
  level_passive_desc_azerothian = "RDA naturelle de 1 contre les critiques tant que votre armure tient. Si vous partez sans armure, elle a 5 de durabilité et se régénère après 48 h sans dégâts.",
  level_passive_desc_intervention = "À votre tour, renoncez à une attaque pour désigner deux alliés à moins de 10 m. Si l’un est attaqué, vous pouvez dépenser votre unique réaction pour ajouter votre défense à la sienne.",
  level_passive_desc_intervention_80 = "Désignez deux alliés à moins de 10 m en échange d’une attaque. Si vous avez déjà Intervention, désignez une troisième cible. Vous ne pouvez intervenir qu’une fois, pour un seul de ces alliés.",
  level_passive_desc_proactivity = "Vous pouvez faire deux actions en renonçant à votre déplacement du tour. Si vous ne faites aucune action, votre déplacement augmente de 50 %.",
  level_proactivity_prompt = "Choisissez entre vos actions sans déplacement et un déplacement augmenté de 50 % sans action.",
  level_proactivity_actions = "Faire mes actions",
  level_proactivity_move = "Me déplacer (+50 %)",
  level_proactivity_chosen_actions = "Proactivité · %s choisit de faire ses actions et renonce à son déplacement.",
  level_proactivity_chosen_normal = "Proactivité · %s joue une action et perd son bonus de déplacement.",
  level_proactivity_chosen_move = "Proactivité · %s renonce à ses actions et gagne 50 %% de déplacement pour ce tour.",
  level_double_action_prompt = "Choisissez deux actions sans déplacement, ou une action avec déplacement.",
  level_double_action_actions = "Faire deux actions",
  level_double_action_move = "Bouger et agir une fois",
  level_double_action_chosen_actions = "Double action · %s choisit deux actions sur la même cible et renonce à son déplacement.",
  level_double_action_chosen_move = "Double action · %s conserve son déplacement et choisit de faire une seule action.",
  level_double_action_limit = "Il ne reste plus d’action disponible pour ce choix, ou un sort attend sa confirmation.",
  level_double_action_same_target = "Cette action doit viser la même cible que la première.",
  level_double_action_choose = "Choisissez d’abord votre option pour ce tour.",
  level_perfection_waiting = "Attendez la résolution des deux premières actions pour savoir si la troisième est disponible.",
  level_passive_desc_regeneration_resist = "Il faut deux cumuls d’un même débuff pour qu’il s’applique.",
  level_passive_desc_regeneration_heal = "Vous récupérez 1 PV au début de chaque troisième tour de votre camp en combat.",
  level_intervention_spell = "À votre tour, renoncez à une attaque et désignez %d alliés à moins de 10 m. Sur une attaque, ajoutez votre défense à celle d’un seul de ces alliés. L’intervention est alors dépensée.",
  level_intervention_arm = "Désigner",
  level_intervention_react = "Intervenir",
  level_intervention_spent = "Dépensée",
  level_intervention_turn = "Désignez les alliés à protéger au tour des alliés.",
  level_intervention_choose = "Intervention · Choisissez %d alliés à moins de 10 m",
  level_intervention_unavailable = "Il faut %d alliés disponibles à moins de 10 m.",
  level_intervention_pick = "Intervention · Quelle attaque voulez-vous contrer ?",
  level_intervention_attack = "%s · %s · %s",
  level_intervention_attack_number = "%s (%d)",
  level_intervention_defense = "Intervention · Choisissez votre défense",
  level_intervention_yes_physical = "Intervenir (physique)",
  level_intervention_yes_magic = "Intervenir (magique)",
  level_intervention_no = "Ne pas intervenir",
  level_intervention_no_attack = "Aucune attaque défendable détectée contre les alliés désignés.",
  level_intervention_no_defense = "Vous ne pouvez lancer ni défense physique ni défense magique.",
  level_intervention_busy = "Une intervention est déjà en cours.",
  level_intervention_busy_button = "En cours",
  level_intervention_waiting = "%s prépare une intervention contre cette attaque.",
  level_intervention_roll = "Lancement de votre défense pour protéger %s.",
  level_intervention_unconfirmed = "Intervention interrompue avant confirmation.",
  level_intervention_bonus = "Intervention (%s) : %+d",
  level_intervention_ready = "Alliés désignés : %s",
  level_intervention_announce = "Intervention : %s renonce à une attaque pour protéger %s. Une seule réaction est disponible.",
  level_intervention_result = "Intervention : %s protège %s et ajoute %+d à sa défense. La réaction est dépensée.",
  level_intervention_stale = "Cette intervention n’est plus disponible.",

  -- Caractéristiques et seuils critiques
  character_combat_heading = "Combat et déplacement",
  ui_label_crit_off_success = "RC offensive :",
  ui_label_crit_def_success = "RC défensive :",
  ui_label_crit_off_failure_visual = "EC offensif :",
  ui_label_crit_def_failure_visual = "EC défensif :",
  ui_label_dodge_back_percent = "Esquive de dos (%) :",
  ui_label_movement_speed = "Vitesse (%)",
  crit_threshold_invalid = "%s saisissez un entier positif ou nul.",
  crit_success_threshold_invalid = "%s saisissez un entier entre 40 et 100 inclus.",

  -- Armure
  character_armor_heading = "Armure",
  ui_label_armor_type = "Armure :",
  ui_label_durability = "Durabilité :",
  ui_label_rda = "RDA :",
  ui_label_rda_crit = "RDA critique :",
  ui_armor_type_nue = "Nue",
  ui_armor_type_light = "Légère",
  ui_armor_type_medium = "Intermédiaire",
  ui_armor_type_heavy = "Lourde",
  ui_armor_type_special = "Spéciale",
  character_durability_current = "Durabilité actuelle",
  character_durability_max = "Durabilité maximale",
  character_durability_invalid = "L’armure nue a une durabilité de 0/0. Pour les autres armures, saisissez un maximum d’au moins 1 et une durabilité actuelle entre 0 et ce maximum. Pour une armure spéciale infinie, saisissez -1 comme durabilité actuelle.",
  character_effective_armor = "Armure actuelle · %s (%s) · RDA %d · RDA crit. %d",
  visual_refresh_button = "Actualiser les visuels",
  visual_refresh_player_sent = "Vérification des visuels PV, durabilité et barrière demandée.",
  visual_refresh_group_sent = "Vérification des visuels PV, durabilité et barrière demandée aux joueurs du groupe.",

  -- Barrière et résistances
  damage_defenses = "RDB, barrière et résistances",
  damage_defenses_status = "Barrière %d/%d · RDB %d phys. / %d mag.",
  damage_rda = "RDA",
  damage_rda_crit = "RDA critique",
  damage_rdb = "RDB",
  damage_rdb_physical = "RDB physique",
  damage_rdb_magic = "RDB magique",
  damage_rdb_values = "%d phys. / %d mag.",
  damage_barrier = "Barrière",
  damage_rdb_common_hint = "Réduit les dégâts physiques et magiques. Cette valeur s’ajoute à la RDB de chaque nature.",
  damage_rdb_hint = "Réduit chaque coup de la nature indiquée. La réduction ne s’épuise pas. Perce RDB traverse cette protection et la barrière.",
  damage_barrier_current_max = "Barrière actuelle / maximale",
  damage_resistances = "Étiquettes",
  damage_defenses_hint = "Chaque RDB protège contre les dégâts de sa nature. La barrière est une réserve consommable. Perce RDB traverse ces protections. Une RD négative augmente les dégâts reçus. Boss : 3 points de cumul. Demi-boss : 2.",
  damage_status_barrier = "%d/%d",
  control_boss = "Boss (3)",
  control_demiboss = "Demi-boss (2)",
  damage_debuff_rank = "Résistance aux débuffs",
  control_rd_hint = "Une RD positive réduit les dégâts. Une RD négative les multiplie avant les protections (-1 = ×2, -2 = ×3). Physique couvre ses sous-types sauf Saignement et Hémorragie. Magique couvre ses sous-types, dont Feu et Froid.",
  control_rd_invalid = "La RD doit être un entier entre -1 000 000 et 1 000 000. Une valeur négative augmente les dégâts reçus.",

  -- Plages de soutien du profil
  character_support_heading = "Plages de soutien",
  support_ranges_heading = "Soutien - plages de résultat du profil",
  support_ranges_invalid = "Soutien : plages entières consécutives à partir de 1. Le RCC est facultatif ; s’il est renseigné, il doit suivre la plage de réussite critique.",
  spell_support_ranges_summary = "Fiche : EC %s · E %s · R %s · RC %s",

  -- RANDS ET CATÉGORIES

  -- Liste, édition et catégories
  rands_heading = "RANDS",
  rands_search_placeholder = "Rechercher un rand…",
  rands_search_empty = "Aucun rand trouvé.",
  rands_badge_support = "[SOUT]",
  rands_badge_defensive = "[DEF]",
  rands_badge_offensive = "[OFF]",
  modal_new_rand_title = "Nouveau rand",
  modal_edit_rand_title = "Modifier le rand",
  modal_label_name = "Nom :",
  modal_label_info = "Info :",
  modal_label_rand = "Rand :",
  modal_label_rand_role = "Type :",
  rand_role_offensive = "Offensif",
  rand_role_support = "Soutien",
  rand_role_defensive = "Défensif",
  modal_label_icon = "Icône :",
  rand_name_required = "Le nom est requis",
  rand_format_invalid = "Indiquez une plage de rand valide (par exemple 0-100 ou 100-200).",
  section_name_required = "Le nom de catégorie est requis",
  modal_new_section_title = "Nouvelle catégorie",
  modal_edit_section_title = "Modifier la catégorie",
  rand_delete_default_forbidden = "Impossible de supprimer un rand par défaut.",
  section_delete_basic_forbidden = "Impossible de supprimer la catégorie Fiche basique.",
  modal_form_title = "Titre : ",
  modal_form_info = "Info : ",
  modal_form_command = "Commande : ",
  modal_form_auto = "Auto",

  -- Icônes, issues et suivis
  modal_icon_picker_title = "Choisir une icône",
  modal_icon_use = "Utiliser",
  modal_icon_none = "Aucune",
  modal_search = "Recherche :",
  modal_selection = "Sélection :",
  modal_label_result = "Résultat :",
  modal_label_action = "Action :",
  modal_add_outcome = "Ajouter une issue",
  modal_remove_outcome = "Suppr. issue",
  modal_followup_label = "Suivi :",
  modal_followup_none = "Aucun",
  modal_followup_prefix = "Suivi : %s",
  modal_followup_rand_line = "Suivi du rand : %s",
  modal_issues_title = "Issues :",
  modal_issues_none = "Aucune issue",
  outcome_invalid = "Indiquez un résultat ou une plage valide (par exemple 0 ou 0-30).",
  outcome_text_required = "Saisissez le texte de l’action.",
  outcome_remove_prompt = "Indiquez la valeur ou la plage à supprimer (par exemple 0 ou 0-30).",
  outcome_not_found_single = "Aucune issue enregistrée pour %s",
  outcome_not_found_range = "Aucune issue enregistrée pour %s-%s",
  rand_reader_text = "%s",
  ui_rand_announce = "Rand %s",

  -- SORTS

  -- Grimoire et édition des actifs
  spell_new = "Nouveau sort",
  spell_edit = "Modifier le sort",
  spell_edit_button = "Modifier",
  spell_name = "Nom du sort",
  spell_description = "Description",
  spell_kind_active = "Actif",
  spell_kind_passive = "Passif",
  spell_damage_physical = "Physique",
  spell_damage_magic = "Magique",
  spell_filter_all = "Tous",
  spell_filter_active = "Actifs",
  spell_filter_passive = "Passifs",
  spell_filter_compendium = "Compendium",
  spell_compendium_count = "%d actifs gratuits",
  compendium_interrupt = "Interrompre",
  compendium_interrupt_description = "Corps à corps ou à distance. Coûte 1 dégât contre un joueur ou une cible normale, 2 contre un demi-boss et 3 contre un boss.",
  compendium_incapacitate = "Coup incapacitant",
  compendium_incapacitate_description = "Corps à corps. Convertit 2 dégâts en incapacité de la zone choisie avant le jet.",
  compendium_incapacitate_choice = "Choisissez l’incapacité à appliquer. La conversion coûte 2 dégâts.",
  compendium_incapacitate_effect = "Le MJ précise l’incapacité de type Autre lorsqu’elle s’applique.",
  compendium_disarm = "Désarmer",
  compendium_disarm_description = "Corps à corps ou à distance. Convertit 1 dégât en désarmement, ou 3 dégâts en Vol d’arme.",
  compendium_disarm_choice = "Désarmer coûte 1 dégât. Vol d’arme en coûte 3. Faites votre choix avant le jet.",
  compendium_steal = "Vol d’arme",
  compendium_steal_description = "Corps à corps ou à distance. Convertit 3 dégâts en Vol d’arme.",
  compendium_steal_effect = "Vol d’arme. Le MJ règle le transfert de l’arme.",
  compendium_grapple = "Entrer en lutte",
  compendium_grapple_description = "Corps à corps. Convertit 2 dégâts en 1 point de prise en lutte.",
  compendium_stun = "Sonner",
  compendium_stun_description = "Corps à corps. Convertit 2 dégâts en 1 point de Stun.",
  compendium_feint = "Feinte",
  compendium_feint_description = "Corps à corps ou à distance. Convertit 2 dégâts en 1 point de Feinte. La cible exposée subit les attaques de dos jusqu’à la fin du tour.",
  compendium_hemorrhage = "Hémorragie",
  compendium_hemorrhage_description = "Corps à corps. Convertit 2 dégâts en 1 point d’Hémorragie. L’armure n’intervient pas dans la conversion.",
  compendium_prone = "Mettre au sol",
  compendium_prone_description = "Corps à corps. Convertit 2 dégâts en 1 point de mise à terre.",
  compendium_move = "Déplacer",
  compendium_move_description = "Corps à corps. Chaque dégât converti permet de déplacer la cible d’environ 2 mètres dans la direction choisie. Le MJ tient compte de sa taille et de son poids.",
  compendium_move_choice = "Chaque dégât converti permet de déplacer la cible d’environ 2 mètres dans la direction choisie. Combien de dégâts convertir ?",
  compendium_move_invalid = "Saisissez un nombre entier de dégâts supérieur à zéro.",
  compendium_move_effect = "%d point(s) de déplacement, soit environ %d m dans la direction choisie. Le MJ tient compte de la taille et du poids de la cible.",
  compendium_throw = "Lancer",
  compendium_throw_description = "Portée courte. Convertit 2 dégâts pour lancer une cible au corps à corps, de taille égale ou inférieure à celle du lanceur.",
  compendium_throw_effect = "Lancer la cible à courte portée. Le MJ vérifie qu’elle est au contact et de taille égale ou inférieure à celle du lanceur.",
  compendium_budget = "Budget de conversion de %d",
  compendium_insufficient = "Conversion échouée avec %d dégât(s) disponible(s) sur %d requis.",
  compendium_interrupt_unavailable = "%s n’a pas d’incantation à interrompre.",
  compendium_interrupt_unconfirmed = "Interruption de %s sans confirmation.",
  compendium_applied = "État %s appliqué à %s.",
  spell_active_hint = "Pour une attaque, le jet utilise le rand de la Fiche et ses bonus. Il est opposé à la défense de la cible. Une égalité demande un nouveau jet.",
  spell_damage_custom = "Rand personnalisé",
  spell_follow_choose_custom_rand = "Choisir le rand du sort",
  spell_custom_rand_missing = "Choisissez un rand existant dans le module Rands.",
  spell_custom_rand_hint = "Le sort utilise le jet sélectionné. Ses issues se règlent ci-dessous.",
  spell_custom_rand_select = "Choisir un rand existant",
  spell_base_attack_physical = "Attaque de base (physique)",
  spell_base_attack_magic = "Attaque de base (magique)",
  spell_base_mj_decision = "Décision MJ",
  spell_choose_icon = "Choisir une icône",
  spell_search = "Rechercher un sort par nom ou description",
  spell_drag_hint = "Glissez ce sort pour changer sa place dans la liste.",
  spell_drag_fixed = "Ce sort de base reste à sa place.",
  spell_icon_page = "%d/%d · %d icônes",
  spell_previous = "Précédent",
  spell_next = "Suivant",
  spell_count = "%d/%d",
  spell_cast = "Lancer",
  spell_empty = "Aucun sort dans cette liste. Créez un sort actif ou un passif avec « Nouveau sort ».",
  spell_no_bonus = "Aucun bonus configuré.",
  spell_no_effect = "Aucun effet renseigné pour ce résultat.",
  spell_text_limit = "Le texte du champ « %s » est trop long. Raccourcissez-le avant d’enregistrer.",
  spell_name_required = "Donnez un nom au sort.",
  spell_limit = "Ce profil contient déjà %d sorts.",
  spell_invalid_bonus = "Chaque bonus doit être un entier entre −10 000 et 10 000.",
  spell_profile_changed = "Le profil ou le sort a changé. Fermez cette fenêtre et rouvrez le sort.",
  spell_delete_confirm = "Supprimer le sort « %s » ?",
  spell_mj_required = "Le MJ du combat doit utiliser une version compatible d’EasySanalune. Pour une attaque, synchronisez aussi la liste des mobs.",
  spell_peaceful_required = "Hors combat, seuls les soutiens bénéfiques sur vous-même ou votre groupe sont disponibles.",
  spell_peaceful_cast_started = "%s : incantation de %d s.",
  spell_player_healed = "%s vous rend %d PV (%d/%d).",
  spell_combat_required = "Lancez ce sort pendant un combat MJ actif.",
  spell_attack_missing = "Le rand physique, magique ou Soutien requis est introuvable dans la Fiche.",
  spell_sending = "Transmission du sort au MJ… Le jet partira après réception.",
  spell_copy = "Copier",
  spell_copy_name = "%s (copie)",
  spell_copy_failed = "Copie impossible. Vérifiez la limite du grimoire ou des sorts liés à une ressource.",

  -- Passifs et caractéristiques
  spell_passive_hint = "Cochez le passif pour appliquer ses bonus lorsque les conditions de PV sont remplies. Une limite de PV vide est ignorée. La régénération rend des PV au début du tour de votre camp, jusqu’au maximum de la fiche.",
  vigilance_trait = "Vigilance conférée par ce passif",
  vigilance_none = "Aucune",
  vigilance_standard = "Vigilance",
  vigilance_semi = "Semi-vigilance",
  vigilance_superior = "Vigilance supérieure",
  vigilance_designate = "Désigner un allié",
  vigilance_change = "Changer d’allié",
  vigilance_current = "Allié désigné : %s",
  vigilance_choose = "Vigilance · Choisissez un allié à votre corps à corps",
  vigilance_no_ally = "Aucun autre allié équipé d’une version compatible n’est disponible.",
  vigilance_invitation = "%s vous propose sa %s. Acceptez si vous êtes à son corps à corps.",
  vigilance_accept = "Accepter",
  vigilance_refuse = "Refuser",
  vigilance_confirmed = "%s accepte votre vigilance.",
  vigilance_refused = "%s n’a pas accepté votre vigilance.",
  vigilance_unconfirmed = "La désignation n’a pas été confirmée.",
  vigilance_reaction = "%s · %s est attaqué par %s. Si la défense échoue, vous subirez le double des dégâts et de la durée des effets.",
  vigilance_physical = "Défense physique",
  vigilance_magic = "Défense magique",
  vigilance_pass = "Passer",
  vigilance_waiting = "En attente de la vigilance de %s.",
  vigilance_ready = "Vigilance de %s.",
  vigilance_defense_bonus = "Vigilance de %s : %+d à la défense · seuil critique défensif %d",
  vigilance_defense_instead = "Semi-vigilance de %s : défense %d · seuil critique défensif %d",
  vigilance_impact = "%s subit l’attaque · dégâts bruts et durée des effets ×2",
  spell_passive_enabled = "Appliquer ce passif",
  spell_enabled = "Actif",
  spell_stat_dodge_back = "Esquive de dos (points de %)",
  spell_stat_movement = "Vitesse de déplacement (points de %)",
  spell_stat_hp_regen = "Régénération naturelle (PV/tour)",

  -- Issues et résultats
  spell_outcome_critical_failure = "Échec critique",
  spell_outcome_failure = "Échec",
  spell_outcome_success = "Réussite simple",
  spell_outcome_critical_success = "Réussite critique",
  spell_outcome_double_critical_success = "RCC",
  spell_rcc_optional = "RCC (facultatif)",
  spell_rcc_hint = "Un critique supplémentaire ajoute 1 dégât. Un montant saisi en RCC devient la base à deux critiques.",
  spell_rcc_summary = " · RCC %s",
  spell_outcome_critical_count = "Réussite critique ×%d",
  spell_outcome_effect = "%s - effet annoncé au MJ",
  spell_send_failed = "Le sort n’a pas été confirmé par le MJ, ou le tour a changé. Aucun jet lancé ; réessayez.",
  spell_roll_label = "%s [%s]",
  spell_resolved = "%s - %s (%s) : %s. %s",

  -- Soutien et ciblage
  spell_damage_support = "Soutien",
  spell_support_hint = "Ce sort utilise le rand Soutien et les plages du profil, dont le RCC si vous l’avez défini. Chaque résultat a son propre effet et son suivi.",
  spell_support_roll = "Jet de Soutien : %d.",
  spell_target_title = "Ciblage du sort",
  spell_targeting_legacy = "Ciblage historique",
  spell_targeting_legacy_options = "Ciblages historiques",
  spell_targeting_single = "Monocible",
  spell_targeting_circle = "AOE circulaire",
  spell_targeting_cone = "AOE conique",
  spell_targeting_line = "AOE linéaire",
  spell_targeting_multiple = "Multicible",
  spell_targeting_chain = "Chaîne",
  spell_targeting_enemies = "Ennemis",
  spell_targeting_allies = "Alliés",
  spell_targeting_allies_self = "Alliés et lanceur",
  spell_targeting_everyone = "Toutes les cibles",
  spell_targeting_self = "Soi-même",
  spell_targeting_center_self = "Centrer sur le lanceur",
  spell_targeting_center_target = "Centrer sur une cible",
  spell_targeting_diameter = "Diamètre (m)",
  spell_targeting_length = "Longueur (m)",
  spell_targeting_width = "Largeur (m)",
  spell_targeting_angle = "Angle (°)",
  spell_targeting_count = "Nombre maximal de cibles",
  spell_targeting_jump = "Distance maximale d’un rebond (m)",
  spell_targeting_invalid = "Vérifiez les dimensions et le nombre maximal de cibles.",
  spell_targeting_update = "Ce ciblage nécessite la mise à jour d’EasySanalune chez le MJ et les joueurs ciblés.",
  spell_target_center = "Choisir le centre ou la première cible",
  spell_target_confirm_list = "Confirmer les cibles détectées",
  spell_target_manual = "Sélection manuelle · mesure incomplète",
  spell_target_unmeasured = "Zone impossible à vérifier pour %s.",
  spell_area_no_detected = "Aucune cible détectée dans la zone.",
  spell_measure_received = "position reçue",
  spell_measure_no_reply = "aucune réponse du client",
  spell_measure_empty = "position indisponible",
  spell_measure_invalid = "réponse de position invalide",
  spell_measure_phase = "phase du joueur non confirmée",
  spell_measure_frame = "position reçue, aucun repère commun avec l’origine",
  spell_measure_origin = "position reçue, origine indisponible",
  spell_measure_facing = "position reçue, orientation indisponible",
  spell_chain_jump_invalid = "Deux cibles successives dépassent la distance maximale de rebond.",
  spell_target_button = "Ciblage",
  spell_range_title = "Portée",
  spell_range_unset = "À renseigner",
  spell_range_required = "Choisissez la portée du nouvel actif.",
  spell_range_close = "Proche",
  spell_range_short = "Courte",
  spell_range_medium = "Moyenne",
  spell_range_long = "Longue",
  spell_range_percentage = "%s (%d %%)",
  spell_range_outside = "%s est hors de portée (%s).",
  spell_range_unknown = "Impossible de mesurer la distance jusqu’à %s (%s).",
  spell_mob_gps_link = "Pour mesurer la portée ou la zone de %s, ciblez son PNJ ou liez son GUID dans la fiche.",
  spell_mob_gps_teleport = "Impossible de téléporter le MJ jusqu’au PNJ de %s.",
  spell_range_no_targets = "Aucune cible à portée mesurable.",
  spell_target_none = "Sans cible",
  spell_target_personal = "Personnel",
  spell_target_asterism_draw = "Astérismes · Tirer sur soi",
  spell_target_asterism_use = "Astérismes · Utiliser le tirage",
  spell_range_asterism = "Selon l’astérisme",
  asterism_required = "Tirez un astérisme avant de lancer cet actif.",
  asterism_expired = "L’astérisme se dissipe après sa deuxième utilisation.",
  asterism_remaining = "Utilisations d’astérisme restantes : %d.",
  asterism_dispelled = "L’échec critique dissipe l’astérisme.",
  asterism_balance = "Balance",
  asterism_balance_picker = "Balance · Choisir un allié et un mob",
  asterism_balance_ally = "Allié · %s",
  asterism_balance_mob = "Mob · %s (#%s)",
  asterism_target_ally = "Ciblez un allié en jeu pour lancer ce soutien.",
  asterism_arrow = "Flèche",
  asterism_tower = "Tour",
  asterism_spear = "Épieu",
  asterism_trunk = "Tronc",
  asterism_ewer = "Aiguière",
  asterism_drawn = "%s tire l’astérisme %s. Le soutien qui utilise ce tirage vise %s. Portée : %s. %s",
  asterism_drawn_peaceful = "Tirage hors combat. Il se dissipe à l’entrée en combat.",
  asterism_effect_balance = "jusqu’à un allié autre que le lanceur et un mob, choisis dans la liste",
  asterism_effect_arrow = "le mob ciblé en jeu",
  asterism_effect_tower = "l’allié ciblé en jeu, autre que le lanceur",
  asterism_effect_spear = "tous les mobs à portée",
  asterism_effect_trunk = "tous les alliés à portée, lanceur compris",
  asterism_effect_ewer = "tous les alliés et tous les mobs à portée, lanceur compris",
  asterism_pick = "Astérisme : %s",
  asterism_keep = "Garder le tirage",
  asterism_redraw = "Retirer une fois",
  spell_target_ally = "Un joueur allié",
  spell_target_enemy = "Un ennemi (liste des mobs)",
  spell_target_random_ally = "Un allié aléatoire",
  spell_target_random_enemy = "Un ennemi aléatoire",
  spell_target_random_any = "Une cible aléatoire - allié ou ennemi",
  spell_target_all_allies = "Tous les alliés",
  spell_target_all_enemies = "Tous les ennemis",
  spell_target_everyone = "Tous les alliés et tous les ennemis",
  spell_target_empty = "Aucune cible disponible dans cette liste.",
  spell_target_limit = "Ce sort dépasse la limite de %d cibles.",
  spell_target_search = "Rechercher une cible",
  spell_target_cast_title = "Cible - %s",
  spell_target_random_roll = "Tirage de la cible parmi %d possibilités…",
  spell_target_random_result = "Cible tirée : %s (%d sur %d).",
  spell_target_changed = "La liste des cibles a changé. Vérifiez le groupe ou rafraîchissez la liste des mobs, puis relancez le sort.",
  spell_targets_notice = "%s - cibles : %s.",

  -- Suivis et jets libres
  spell_follow_label = "Après ce résultat (facultatif)",
  spell_follow_none = "Aucun suivi",
  spell_follow_spell = "Autre sort",
  spell_follow_rand = "Rand existant",
  spell_follow_roll = "Jet libre",
  spell_follow_select = "Sélectionner…",
  spell_follow_search = "Rechercher dans la liste",
  spell_follow_choose_spell = "Choisir le sort de suivi",
  spell_follow_choose_rand = "Choisir le rand de suivi",
  spell_follow_bounds = "Plage du jet",
  spell_follow_invalid = "Choisissez une cible valide ou une plage entière de 1 à 1 000 000 pour ce suivi.",
  spell_follow_stale = "Le combat, le tour ou le profil a changé. Le suivi du sort est annulé.",
  spell_follow_limit = "Suivi arrêté : boucle détectée ou limite de huit enchaînements atteinte.",
  spell_follow_missing = "Le sort ou le rand de suivi est introuvable dans ce profil.",
  spell_follow_busy = "Un rand attend déjà son résultat. Le suivi n’a pas été lancé.",
  spell_follow_result = "Suivi de %s : %d (%d-%d).",
  spell_follow_mj_result = "%s - suivi de %s, %s : %d (%d-%d).",
  spell_roll_issues = "Issues du jet (facultatif)",
  spell_roll_issues_hint = "Une ligne par issue : 1 = Chaos, 2 = Arcane. Plages possibles : 3-5 = Feu. Une valeur sans issue affiche son nombre.",
  spell_roll_issues_invalid = "Issues : utilisez « 1 = Chaos » ou « 3-5 = Feu », sans chevauchement et dans la plage du jet. Limite : 32 issues, avec un texte court pour chacune.",
  spell_roll_issue_suffix = " - %s",
  spell_payload_limit = "Le sort et ses issues sont trop longs à transmettre. Raccourcissez les textes avant d’enregistrer.",
  spell_follow_empty = "Aucun choix disponible. Créez un autre sort actif ou un rand dans ce profil, ou modifiez la recherche.",
  spell_follow_rand_path = "%s > %s",
  spell_follow_uncategorized = "Sans catégorie",

  -- Effets de chaque issue
  spell_actions_button = "Dégâts, effets et défense - %s",
  spell_actions_configured = "Modifier les dégâts et effets - %s",
  spell_actions_title = "Dégâts et effets - %s",
  spell_actions_hint = "Réglez les effets de cette issue. Les bonus et malus modifient les jets de la cible. Face à un soutien, elle peut le laisser passer ou tenter d’y résister. Le MJ reçoit le résultat des soins et des dissipations.",
  spell_actions_invalid = "Vérifiez les entiers : défense et soin de 1 à 1 000 000, bonus/malus de −10 000 à 10 000, dissipations de 0 à 100 et durée de 1 à 99 tours.",
  spell_actions_need_target = "Choisissez un ciblage pour ce soutien avant d’enregistrer ses effets.",
  spell_modifiers_heading = "Bonus et malus - positif ou négatif, laisser vide si aucun",
  spell_modifier_summary = "%s : %+d",
  spell_effect_per_target = "Consulte le détail des effets par cible.",
  spell_effect_followup = "Un suivi est prévu pour cette issue.",
  spell_actions_apply = "%s → %s - à appliquer : %s",
  spell_resource_gain = "Gain de ressource (lanceur)",
  spell_resource_none = "Aucun gain",
  spell_resource_amount = "Points à gagner",
  spell_resource_invalid = "Choisissez une ressource du profil et saisissez un nombre entier de points supérieur à 0.",
  spell_resource_result = "Gain de ressource du lanceur prévu (+%d)",
  spell_resource_rcc_mj_version = "Mettez à jour l’addon du MJ pour résoudre le RCC défini par ce gain de ressource.",

  -- Dégâts et étiquettes
  damage_rand_title = "Dégâts du rand offensif",
  damage_rand_hint = "L’issue du jet opposé détermine quels dégâts sont appliqués.",
  damage_tags = "Étiquettes de dégâts",
  damage_tags_pick = "Choisir les étiquettes de dégâts",
  damage_tags_count = "Étiquettes de dégâts (%d)",
  damage_tags_required = "Choisissez au moins une étiquette pour les dégâts.",
  damage_target_amount = "Dégâts à la cible",
  damage_self_amount = "Dégâts au lanceur",
  damage_pierce_armor = "Perce-armure",
  damage_pierce_barrier = "Perce RDB",
  damage_text_hint = "Renseignez les dégâts ici ou écrivez « Inflige 1 dégât au mob » ou « S’inflige 1 dégât » dans le texte de l’issue.",
  damage_amount_summary = "%d dégâts bruts",
  damage_amount_self_summary = "%d dégâts au lanceur",
  damage_components_enabled = "Distinguer deux composantes de dégâts sur la cible",
  damage_component_number = "Dégâts %d",
  damage_nature_physical = "Physique",
  damage_nature_magic = "Magique",
  damage_component_summary = "%d %s (%s)",
  damage_components_hint = "Chaque composante est un coup distinct. La RD, la barrière, la RDB puis l’armure s’appliquent à chacun. Les bonus de dégâts et les critiques supplémentaires s’ajoutent à la première composante. Les dégâts au lanceur restent séparés.",
  damage_tag_physique = "Physique",
  damage_tag_contondant = "Contondant",
  damage_tag_tranchant = "Tranchant",
  damage_tag_perforant = "Perforant",
  damage_tag_siege = "Siège",
  damage_tag_saignement = "Saignement",
  damage_tag_hemorragie = "Hémorragie",
  damage_tag_acide = "Acide",
  damage_tag_poison = "Poison",
  damage_tag_sonique = "Sonique",
  damage_tag_magique = "Magique",
  damage_tag_feu = "Feu",
  damage_tag_froid = "Froid",
  damage_tag_chaos = "Chaos",
  damage_tag_sacre = "Sacré",
  damage_tag_mort = "Mort",
  damage_tag_vie = "Vie",
  damage_tag_foudre = "Foudre",
  damage_tag_vide = "Vide",
  damage_tag_arcane = "Arcane",
  spell_projectile_hint = "Cochez pour une flèche, un carreau ou un autre projectile tiré à distance. La RD projectile à distance de la cible s’applique ; À terre donne +1 à cette RD. Les autres étiquettes du sort sont conservées.",
  damage_tag_projectile_distance = "Projectile à distance",
  damage_invalid = "Saisissez des nombres entiers positifs ou zéro. La barrière actuelle est limitée à son maximum.",
  damage_send_limit = "Ce rand et ses données de dégâts dépassent la taille autorisée pour un message de combat.",
  damage_mj_version = "Le MJ du combat doit mettre EasySanalune à jour pour traiter ce rand ou ce sort.",
  damage_unconfirmed = "Les dégâts de %s n’ont pas été confirmés par son addon.",

  -- Pertes directes et barrière accordée
  damage_protection_title = "Dégâts directs aux protections",
  damage_durability_target = "Durabilité de la cible",
  damage_barrier_target = "Barrière de la cible",
  damage_protection_hint = "Ces pertes s’ajoutent aux dégâts normaux et touchent directement la protection choisie. Le surplus de durabilité passe à l’armure suivante.",
  damage_durability_summary = "%d dégâts de durabilité",
  damage_barrier_summary = "%d dégâts de barrière",
  spell_protection_mj_version = "Mettez à jour l’addon du MJ pour les dégâts directs aux protections.",
  spell_protection_target_version = "%s doit mettre son addon à jour pour recevoir les dégâts directs aux protections.",
  spell_rdb_amount = "Barrière accordée",
  spell_rdb_hint = "Ajoute une réserve temporaire qui absorbe autant de dégâts de tout type. Perce RDB l’ignore sans la consommer. Elle disparaît une fois épuisée ou à la fin de sa durée.",
  spell_rdb_self = "Sur moi",
  spell_rdb_target = "Sur la cible",
  spell_rdb_summary = "+%d de barrière",
  spell_rdb_target_version = "%s doit mettre EasySanalune à jour pour recevoir la barrière du soutien.",
  spell_rdb_active = "Barrière : %d/%d points",
  spell_rdb_applied = "%s → %s · barrière %d/%d · %s",

  -- Dégâts et soins périodiques
  spell_dot_enabled = "Appliquer un DoT",
  spell_dot_effect = "Type de DoT",
  spell_dot_choose_type = "Choisir le type",
  spell_dot_durability_only = "Durabilité uniquement",
  spell_dot_durability_hint = "Le DoT retire uniquement de la durabilité, sans toucher aux PV ni à la barrière. Les résistances spécifiques restent appliquées.",
  spell_dot_durability_mj_version = "Le MJ doit mettre EasySanalune à jour pour lancer un DoT sur la durabilité uniquement.",
  spell_dot_durability_target_version = "%s doit mettre EasySanalune à jour pour recevoir un DoT sur la durabilité uniquement.",
  spell_dot_amount = "Jet de dégâts",
  spell_periodic_turns = "Nombre de tours",
  spell_dot_hint = "Saisissez la plage de dégâts (par exemple 0-3). Les dégâts périodiques aux PV traversent l’armure et la barrière. Seul le feu est réduit par la RDB de même nature.",
  spell_periodic_mj_version = "Le MJ doit mettre EasySanalune à jour pour lancer ce DoT ou HoT.",
  spell_periodic_target_version = "%s doit mettre EasySanalune à jour pour recevoir le DoT ou le HoT.",
  spell_dot_invalid = "Vérifiez le type, le jet et la durée (1 à 99 tours). Pour Saignement, Hémorragie et Feu, 0 tour maintient l’effet jusqu’à son retrait.",
  spell_dot_summary = "%s : %d-%d dégâts par tour pendant %d tours",
  spell_periodic_applied = "%s → %s · %s",
  spell_dot_tick = "%s : %s (tour %d, jet %d-%d : %d)",
  spell_dot_remaining = "%s : %d-%d dégâts par tour ; %d tours restants",
  spell_dot_saignement = "Saignement",
  spell_dot_poison = "Empoisonné",
  spell_dot_froid = "Gelure",
  spell_dot_feu = "En feu",
  spell_dot_mort = "Nécrose",
  spell_dot_hemorragie = "Hémorragie",
  spell_dot_magique = "Magique",
  spell_dot_arcane = "Arcane",
  spell_hot_enabled = "Appliquer un HoT",
  spell_hot_amount = "Jet de soin",
  spell_hot_hint = "Saisissez la plage de soin (par exemple 0-2). Le soin est tiré au début du tour de la cible, dans la limite de ses PV maximum.",
  spell_hot_invalid = "Saisissez un jet de soin valide (ex. 0-2, 1-3) et une durée de 1 à 99 tours.",
  spell_hot_summary = "HoT : %d-%d PV par tour pendant %d tours",
  spell_hot_remaining = "HoT : %d-%d PV par tour ; %d tours restants",
  spell_hot_tick = "%s sur %s : HoT tour %d, jet %d-%d : %d ; +%d PV (%s/%s)",

  -- Durée, soins et dissipation
  spell_turns_hint = "De 1 à 99 tours. Une durée de 1 tour au tour 1 expire au début du tour 2.",
  spell_modifier_duration = "Durée des effets",
  spell_hot_peaceful_tick = "%s sur %s : soin périodique, jet %d-%d : %d · +%d PV (%s/%s)",
  spell_duration_seconds = "Durée : %d s",
  spell_duration_next_combat = "Jusqu’au prochain combat",
  spell_duration_combat = "Jusqu’à la fin du combat",
  spell_duration_turns = "Nombre de tours",
  spell_duration_count = "Durée en tours : %d",
  spell_expires_round = "Expire au début du tour %d",
  spell_active_on = "%s - %s",
  spell_effect_remove = "Retirer",
  spell_heal_amount = "Soin (laisser vide si aucun)",
  spell_dispel_heading = "Dissipation",
  spell_dispel_none = "Aucune",
  spell_dispel_debuff = "Malus",
  spell_dispel_buff = "Bonus",
  spell_dispel_all = "Bonus et malus",
  spell_dispel_count = "Nombre à retirer (0 : tous)",
  spell_heal_summary = "Soin : %d",
  spell_dispel_summary = "Dissipation - %s : %s",
  spell_dispel_all_count = "tous",
  status_dispel_physical = "Dissipation physique",
  status_dispel_magic = "Dissipation magique",
  status_dispel_both = "Dissipation physique + magique",
  status_school_hint = "Nature des effets à dissiper si une dissipation est activée.",

  -- Défense et réponse au soutien
  spell_save_heading = "Défense spécifique (facultative)",
  spell_save_none = "Par défaut",
  spell_save_PHY_DEF = "Déf. physique",
  spell_save_MAG_DEF = "Déf. magique",
  spell_save_DODGE = "Esquive",
  spell_save_ANY = "Défense ou esquive",
  spell_save_threshold = "Minimum à atteindre (inclus)",
  spell_resist = "Résister",
  spell_allow = "Laisser passer",
  spell_resist_requested = "%s - %s peut laisser passer ou résister (%s, %d ou plus).",
  spell_offer_from = "%s lance %s sur vous.",
  spell_offer_fixed = "Pour résister, atteignez le minimum du sort en %s (%d).",
  spell_offer_opposed = "Pour résister, atteignez le jet de soutien en %s (%d).",
  spell_offer_attack = "Pour contrer l’attaque, atteignez en %s le total de l’attaque (%d).",
  spell_opposed_pending = "%s contre le jet de soutien (%d)",
  spell_attack_pending = "%s contre le total de l’attaque (%d)",
  spell_modifiers_applied = "%s → %s - effets actifs : %s. %s.",
  spell_choice_unconfirmed = "Le MJ n’a pas confirmé votre réponse pour %s. Il peut renvoyer la demande depuis Combat.",
  spell_pass_confirmed = "Vous avez laissé passer %s. Le MJ a reçu votre réponse.",
  spell_effect_received = "%s - effets actifs sur vous : %s. %s.",
  spell_delivery_pending = "Application sur la cible à confirmer",
  spell_effect_unconfirmed = "%s n’a pas confirmé la réception des modificateurs.",
  spell_save_requested = "%s - %s doit faire %s à %d ou plus.",
  spell_save_result = "%s - %s : %d %+d = %d ; minimum %d : %s.",
  spell_save_resisted = "résiste",
  spell_save_failed = "subit l’effet",
  spell_save_no_ack = "%s n’a pas confirmé la demande de défense. Vérifiez que le joueur est dans le combat ou relancez la demande depuis MJ.",
  spell_save_local_result = "Défense : %d ; minimum %d : %s.",
  spell_save_prompt_title = "Réagir au soutien",
  spell_attack_defense_title = "Se défendre contre le sort",
  spell_save_prompt_info = "%s\n%s - minimum à atteindre : %d.",
  spell_save_prompt_hint = "Le jet utilise la défense de votre Fiche et ses bonus. Atteindre le minimum suffit pour résister.",
  spell_save_roll = "Lancer la défense",
  spell_save_pending = "%s - minimum %d",
  spell_save_resend = "Renvoyer au joueur",
  spell_save_retry_roll = "Le résultat du jet n’a pas été reçu. Vous pouvez relancer la défense.",

  -- Incantations et temps de recharge
  spell_cast_turns = "Incantation (tours)",
  spell_cooldown_turns = "Temps de recharge (tours)",
  spell_timing_hint = "0 tour : incantation instantanée ou aucune recharge. Une incantation de 3 tours commencée au tour 1 est prête au tour 4 du même camp.",
  spell_timing_invalid = "L'incantation et la recharge doivent être des nombres entiers de 0 à 99 tours.",
  spell_timing_summary = "Incantation : %d tour(s) · Temps de recharge : %d tour(s)",
  spell_cast_remaining = "Inc. %d",
  spell_cooldown_remaining = "Rech. %d",
  spell_shared_cooldown = "Sorts en recharge partagée",
  spell_shared_cooldown_clear = "Tout désélectionner",
  spell_shared_cooldown_count = "%d sorts sélectionnés",
  spell_shared_cooldown_none = "Aucune recharge partagée",
  spell_shared_cooldown_turns = "Durée commune (tours)",
  spell_shared_cooldown_hint = "Lancer l’un des sorts met tous les sorts liés en recharge pour cette durée commune. Une recharge propre plus longue reste prioritaire. La durée est mise à jour pour tout le groupe.",
  spell_shared_cooldown_invalid = "Choisissez les actifs du même grimoire et une durée commune de 1 à 99 tours.",
  spell_shared_cooldown_summary = "Recharge partagée : %d tours",
  spell_cast_started = "Incantation de %s : %d tour(s). Lancement au tour %d (%s).",
  spell_cast_busy = "%s est en cours d'incantation (%d tour(s) restant(s)).",
  spell_cooldown_busy = "%s est en recharge (%d tour(s) restant(s)).",
  spell_cast_released = "L'incantation de %s est terminée : lancement du sort.",
  spell_cast_cancelled = "Incantation de %s annulée : %s.",
  spell_cast_context_changed = "le combat, le profil ou le sort a changé",
  spell_cast_target_lost = "la cible sélectionnée n'est plus disponible",
  spell_cast_send_failed = "le lancement n'a pas pu être envoyé au MJ",
  spell_timing_mj_version = "Le MJ doit mettre EasySanalune à jour pour recevoir les sorts avec incantation ou recharge.",
  cast_continue_title = "Poursuivre l’incantation",
  cast_continue = "Continuer l’incantation",
  cast_stop = "Arrêter l’incantation",
  cast_continue_question = "%s incante %s.\n\nTemps restant : %d tour(s). Voulez-vous poursuivre ? Si le sort est prêt, continuer le lance immédiatement.",
  cast_stopped_reason = "arrêt choisi par le lanceur",
  cast_continued = "Incantation de %s poursuivie pour ce tour.",

  -- Interruptions et silences
  control_interrupt_title = "Convertir les dégâts en interruption",
  control_interrupt_question = "%s incante %s.\n\nDépenser %d dégât(s) brut(s) pour interrompre l’incantation ? La cible ne subira aucun dégât de cette attaque.",
  control_keep_damage = "Conserver les dégâts",
  control_convert = "Convertir en interruption",
  control_interrupt_progress = "%s : interruption %d/%d point(s).",
  control_interrupted = "%s : %d/%d point(s), incantation interrompue.",
  control_interrupt_reason = "interruption",
  control_silence = "Appliquer un silence",
  control_silence_magic = "Silence magique",
  control_silence_physical = "Silence physique",
  control_silence_turns = "tour(s), de 1 à 99",
  control_silence_turns_short = "tour(s)",
  control_silence_hint = "Choisissez la famille à bloquer. Le silence touche aussi les soutiens qui portent ses étiquettes. Chaque dégât brut apporte un point. Sans dégâts, comptez 1 point, ou 2 avec un RCC.",
  control_silence_magic_summary = "Silence magique : %d tour(s)",
  control_silence_physical_summary = "Silence physique : %d tour(s)",
  control_silence_both = "Silence magique et physique",
  control_silence_both_summary = "Silence physique et magique : %d tour(s)",
  control_silence_applied = "%s → %s : %s appliqué.",
  control_silenced_button = "Sil. %d",
  control_cast_silenced = "%s est bloqué par un silence (%d tour(s) restant(s)).",
  control_silence_reason = "silence de cette famille d’actifs",
  control_stack_progress = "%s : %d/%d point(s), effet pas encore appliqué.",
  spell_modifiers_acknowledged = "%s · Effets reçus par %s.",
  control_delivery_failed = "Interruption sans confirmation : la résolution reste en attente.",
  control_choice_pending = "Le choix dégâts/interruption est encore en attente chez l’attaquant.",

  -- Bilan des dégâts
  spell_damage_report = "Bilan des dégâts",
  spell_damage_report_description = "Affiche uniquement pour vous les pertes de PV, de durabilité et de barrière des joueurs pendant ce combat, ainsi que les changements d'armure.",
  spell_damage_report_kind = "Informations de combat",
  damage_report_title = "Bilan des dégâts subis par les joueurs depuis le début du combat :",
  damage_report_empty = "Aucun dégât enregistré sur les joueurs pendant ce combat.",
  damage_report_line = "%s a perdu %d PV et %d de durabilité%s.",
  damage_report_barrier = ", ainsi que %d de barrière",
  damage_report_armor_changed = "Son armure %s est passée en %s",
  damage_report_durability = "%s : %d/%d de durabilité.",
  damage_report_missing = "Bilan incomplet : aucune réponse de %s. Vérifiez que son addon est à jour.",
  damage_report_busy = "Un bilan est déjà en cours de récupération.",

  -- ÉTATS

  -- Sélection et suivi des états
  status_manage = "États",
  status_selector_title = "États du sort ou de la cible",
  status_selector_hint = "Une durée de 0 maintient l’état jusqu’à son retrait. Les incapacités des parties du corps ont une durée fixe. Survolez un état pour lire sa règle. Les notes accueillent les consignes du MJ.",
  status_turns = "Durée (tours)",
  status_percent = "Ralentissement %",
  status_limb_count = "Membres touchés",
  status_control_stacks = "Points de cumul",
  status_control_stacks_hint = "Nombre de points ajoutés au cumul sur une réussite. À 0, le calcul est automatique. Pour À terre et En lutte, 2 dégâts bruts ou plus donnent exactement 1 point.",
  status_control_summary = "%s · %d point(s) de cumul",
  status_note_hint = "Note ou consigne du MJ",
  status_invalid = "Paramètre invalide pour %s.",
  status_spell_count = "États à appliquer : %d",
  status_self_count = "États sur soi : %d",
  status_self_summary = "Sur soi · %s",
  status_nature_physical = "Effet physique",
  status_nature_magic = "Effet magique",
  status_cannot_act = "%s : action interdite par les états actuels.",
  status_blocked_button = "État bloquant",
  status_movement_blocked = "Déplacement interdit par un état",
  status_tick = "%s · %s : jet 0-%d = %d ; %d PV avant RD spécifique.",
  status_tick_round = "%s · tour %d",
  status_dispelled = "%s : %d effet(s) dissipé(s).",
  status_grapple_needs_source = "Pour prendre une cible en lutte, lancez Entrer en lutte ou un actif qui applique l’état En lutte.",
  status_rage_title = "Tour du personnage enragé",
  status_rage_attack = "Attaquer une cible aléatoire",
  status_rage_target = "%s sous Enragé : cible tirée au sort, %s.",
  status_rage = "Enragé : attaquez ce tour et avancez vers une cible, alliée ou ennemie.",
  status_water_source = "Immersion",
  status_rage_move = "Enragé : avancer vers la cible choisie.",
  status_fear_move = "Interdit de se rapprocher de la source de la peur.",

  -- Effets par état
  status_name_burn_physical = "En feu (physique)",
  status_hint_burn_physical = "Jet 0-1 au début du tour : 1 dégât sur 1, réduit par la RD Feu et la RDB physique. Éteint par Mouillé, immersion prolongée ou dissipation physique.",
  status_name_burn_magic = "En feu (magique)",
  status_hint_burn_magic = "Jet 0-1 au début du tour : 1 dégât sur 1, réduit par la RD Feu et la RDB magique. Seule une dissipation magique ou la fin de la durée éteint ce feu.",
  status_name_surprised = "Surpris",
  status_hint_surprised = "Aucune esquive ou défense physique/magique. Retiré après la première attaque subie.",
  status_hint_prone = "Déplacement divisé par 4, -30 à tous les jets, +1 RD projectile à distance. À son tour, choisir de se relever dépense l’action et le déplacement. Refuser conserve À terre. Un allié peut aussi utiliser Relever.",
  status_hint_grapple = "Déplacement et esquive bloqués. Les deux silences s’appliquent. Seules l’attaque physique de base et la défense physique restent disponibles.",
  status_hint_feint = "Toutes les attaques reçues sont traitées comme des attaques de dos jusqu’à la fin du tour.",
  status_hint_hemorrhage = "Début de tour : jet 0-2, perte de 1 PV sur 2. Ignore RDA et RDB ; RD saignement applicable. Retiré à PV maximum ou par dissipation physique.",
  status_hint_bleeding = "Début de tour : jet 0-1, perte de 1 PV sur 1. Ignore RDA et RDB ; RD saignement applicable. Retiré à PV maximum ou par dissipation physique.",
  status_name_immobile = "Immobilisé",
  status_hint_immobile = "Aucun déplacement et aucune esquive.",
  status_name_stunned = "Stun",
  status_hint_stunned = "Passe ses tours ; aucune action ni esquive. Les défenses physique et magique restent disponibles selon l’attaque.",
  status_name_incap_head = "Incapacité (tête)",
  status_hint_incap_head = "Confus pendant 1 tour. Effet physique.",
  status_name_incap_torso = "Incapacité (torse)",
  status_hint_incap_torso = "Silences physique et magique pendant 1 tour. Effet physique.",
  status_name_incap_arm = "Incapacité (bras)",
  status_hint_incap_arm = "Pendant 2 tours : -20 en défense physique par bras. Deux bras touchés : silences physique et magique.",
  status_name_incap_leg = "Incapacité (jambe)",
  status_hint_incap_leg = "Pendant 2 tours : -25 % de déplacement et -20 en esquive par jambe. Deux jambes touchées : immobilisé.",
  status_name_incap_other = "Incapacité (autre)",
  status_hint_incap_other = "Effets choisis et décrits par le MJ dans la note.",
  status_name_disarmed = "Désarmé",
  status_hint_disarmed = "Aucun critique physique ; -30 en défense physique et en esquive.",
  status_name_wet = "Mouillé",
  status_hint_wet = "+30 aux attaques de froid/foudre contre la cible. Éteint le feu physique. Effet physique.",
  status_name_frightened = "Effrayé",
  status_hint_frightened = "Ne peut se rapprocher de la source de sa peur. Désavantage sur ses attaques contre cette source.",
  status_name_terrified = "Terrorisé",
  status_hint_terrified = "Immobilisé et désavantage sur les attaques contre la source de sa terreur.",
  status_name_confused = "Confus",
  status_hint_confused = "Le MJ peut transmettre moins d’informations sur l’environnement et les autres acteurs. Effet à interpréter.",
  status_name_asleep = "Endormi",
  status_hint_asleep = "Ne peut agir ni bouger ; perception automatiquement à 0. Réveillé par une attaque qui touche, même sans dégât.",
  status_name_slowed = "Ralenti",
  status_hint_slowed = "Réduction du déplacement du pourcentage indiqué. Les applications se cumulent, jusqu’à 100 %.",
  status_name_dazzled = "Ébloui",
  status_hint_dazzled = "-50 aux actions au-delà de 10 mètres ; -100 au-delà de 20 mètres. Choisir le contexte si la distance est inconnue.",
  status_name_blind = "Aveugle",
  status_hint_blind = "Perception/vision à 0 ; -100 aux actions qui utilisent la vue. Le contexte du jet permet de choisir un autre sens.",
  status_name_deaf = "Sourd",
  status_hint_deaf = "Perception/audition à 0 ; -50 aux actions qui utilisent l’ouïe.",
  status_name_intangible = "Intangible",
  status_hint_intangible = "Immunité aux actions physiques ; défense physique indisponible.",
  status_name_nullifying = "Nullifiant",
  status_hint_nullifying = "Immunité aux actions magiques ; défense magique indisponible.",
  status_name_enraged = "Enragé",
  status_hint_enraged = "Insensible aux effets physiques. Doit attaquer chaque tour et avancer vers une cible ; ne distingue plus alliés et ennemis.",
  status_name_drained = "Drainé",
  status_hint_drained = "RDB et barrière ne protègent plus pendant l’effet ; leurs valeurs enregistrées sont conservées.",
  status_name_open = "Ouvert",
  status_hint_open = "RDA et RDA critique ne protègent plus pendant l’effet.",
  status_name_underwater = "Dans l’eau",
  status_hint_underwater = "Déplacement réduit de 50 %. Actifs personnels interdits ; attaques de base conservées. Jets offensifs et défensifs divisés par 2. La nage ou l’immersion applique Mouillé après 6 secondes.",
  status_name_disadvantage = "Désavantage",
  status_hint_disadvantage = "Lancez deux jets et gardez le plus faible.",
  status_name_silence_physical = "Silence (physique)",
  status_hint_silence_physical = "Actifs physiques bloqués pour la durée choisie.",
  status_name_silence_magic = "Silence (magique)",
  status_hint_silence_magic = "Actifs magiques bloqués pour la durée choisie.",
  status_hint_unconscious = "Aucune action ni aucun déplacement. La perception tombe à 0. Un soin qui fait dépasser le seuil réveille la cible et la met À terre.",
  status_name_titillated = "Titillé",
  status_hint_titillated = "Considéré comme s’étant déplacé pendant ce tour.",

  -- Contexte des jets et perception
  status_roll_context = "Contexte de l’action",
  status_range_0 = "Jusqu’à 10 m",
  status_range_15 = "De 10 à 20 m",
  status_range_25 = "Au-delà de 20 m",
  status_use_sight = "Utilise la vue",
  status_other_senses = "Utilise un autre sens",
  status_worst_roll = "Désavantage : %d et %d, résultat retenu %d.",
  status_modified_roll = "%s : total après états = %d.",
  status_zero_roll = "%s : résultat automatiquement égal à 0.",
  status_roll_failed = "Le groupe n’a pas encore reçu le jet. Réessayez après sa réception.",

  -- À terre et En lutte
  condition_prone = "À terre",
  condition_grapple = "En lutte",
  tactic_prone = "Mettre à terre",
  tactic_stand = "Relever",
  tactic_grapple = "Prendre en lutte",
  tactic_prone_description = "Attaque physique qui met la cible à terre : mouvement divisé par 4, -30 aux jets, +1 RD projectile à distance. À son tour, elle choisit de se relever en dépensant son action et son déplacement, ou de rester à terre. Boss : 3 points de cumul ; demi-boss : 2.",
  tactic_stand_description = "Dépenser son action pour relever une autre cible consciente à terre.",
  tactic_grapple_description = "Attaque physique qui prend la cible en lutte : déplacement et esquive bloqués. Une attaque physique réussie contre le détenteur peut être convertie en libération. Boss physique : 3 attaques ; demi-boss : 2.",
  tactic_keep_attack = "Conserver l’attaque",
  tactic_escape_choice = "Convertir cette attaque en libération de lutte ?",
  tactic_escape_progress = "%s : libération de lutte %d/%d attaque(s).",
  tactic_escaped = "%s quitte la lutte (%d/%d).",
  tactic_stood = "%s relève %s.",
  tactic_self_stand_title = "Vous êtes à terre",
  tactic_self_stand_question = "Voulez-vous vous relever ? Vous dépenserez votre action et tout votre déplacement de ce tour. Si vous restez à terre, les joueurs en seront informés.",
  tactic_self_stand_yes = "Oui, me relever",
  tactic_self_stand_no = "Non, rester à terre",
  tactic_self_stand_spent = "Action et déplacement dépensés pour se relever.",
  tactic_self_stood = "%s se relève et dépense son action ainsi que son déplacement.",
  tactic_stayed_prone = "%s reste à terre.",
  tactic_applied = "%s → %s : état appliqué.",
  tactic_dodge_blocked = "L’esquive est impossible tant que vous êtes en lutte.",
  tactic_stand_empty = "Aucune autre cible consciente à terre à relever.",
  tactic_delivery_pending = "Confirmation de %s attendue pour l’action de combat.",
  tactic_target_unconscious = "cible devenue inconsciente ; recharge déclenchée",

  -- RESSOURCES

  -- Ressources du profil
  resource_title = "Ressources",
  resource_profile = "Ressources de %s",
  resource_empty = "Créez une ressource pour ce profil.",
  resource_new = "Nouvelle ressource",
  resource_edit = "Modifier la ressource",
  resource_name = "Nom",
  resource_maximum = "Maximum",
  resource_points = "%d/%d",
  resource_amount = "Quantité à ajouter ou retirer",
  resource_gained = "%s +%d (%d/%d)",
  resource_invalid = "Vérifiez le nom, le maximum et les valeurs des gains, paliers ou sorts liés.",
  resource_amount_invalid = "Saisissez un entier positif.",
  resource_profile_changed = "Le profil a changé. Rouvrez cette ressource depuis le profil actif.",
  resource_delete_confirm = "Supprimer « %s » et ses règles ?",

  -- Gains et conditions
  resource_rules = "Gains",
  resource_add_rule = "Ajouter une règle",
  resource_rule_hint = "Les conditions de PV et de points doivent être remplies pour obtenir le gain. Laissez une limite vide pour ne pas en fixer.",
  resource_event = "Déclencheur",
  resource_every = "Tous les",
  resource_gain = "Gain",
  resource_event_attack = "Attaque réussie",
  resource_event_attack_crit = "Attaque critique",
  resource_event_defense = "Défense réussie",
  resource_event_defense_crit = "Défense critique",
  resource_event_finish = "Coup de grâce",
  resource_event_finish_crit = "Coup de grâce critique",
  resource_event_damage_dealt = "Dégâts infligés (PV)",
  resource_event_damage_taken = "Dégâts subis (PV)",
  resource_event_damage_incoming = "Dégâts reçus avant protections",
  resource_event_damage_durability = "Durabilité d’armure perdue",
  resource_event_damage_armor = "Dégâts bloqués par l’armure",
  resource_event_damage_barrier = "Dégâts bloqués par la barrière",
  modifier_pointsMin = "Points minimum",
  modifier_pointsMax = "Points maximum",
  modifier_points_hint = "Le gain s’applique dans cette plage de points, bornes incluses. Laissez un champ vide pour ne pas fixer de limite.",

  -- Paliers et régénération
  resource_tiers = "Paliers",
  resource_add_tier = "Ajouter un palier",
  resource_tier_hint = "Les paliers se cumulent si les points et les PV sont dans les plages choisies. Une limite de PV vide est ignorée. La régénération rend des PV au début du tour de votre camp, jusqu’au maximum.",
  resource_low = "De",
  resource_high = "À",
  resource_perk = "Bonus",
  resource_value = "Valeur",
  resource_choose = "Choisir",
  resource_perk_rear_dodge = "Esquive de dos (%)",
  resource_perk_extra_attack = "Attaque après un critique",
  resource_perk_hp_regen = "Régénération de PV par tour",
  resource_regeneration_tick = "%s - %s, tour %d : régénération +%d PV (PV %s/%s)",

  -- Dépenses et bonus acquis
  resource_spends = "Dépenses",
  resource_add_spend = "Ajouter un bonus à acheter",
  resource_spend_hint = "Choisissez un bonus parmi ceux des paliers, puis fixez son coût et sa durée. Le bonus reste actif après la dépense.",
  resource_spend_purchase_hint = "Ce bonus s’applique à votre personnage. Le racheter renouvelle sa durée. Les bonus d’achats différents se cumulent.",
  resource_spend_duration = "Durée",
  resource_spend_turns_label = "Tours",
  resource_spend_turns = "%d tour(s)",
  resource_spend_buy = "Dépenser",
  resource_spend_detail = "Coût : %d · %s",
  resource_spend_changed = "Cet achat de buff n’existe plus ou a changé. Rouvrez la ressource.",
  resource_spend_insufficient = "Pas assez de points de ressource pour ce buff.",
  resource_spend_condition = "Les conditions PV de cet achat ne sont pas remplies.",
  resource_spend_combat = "Un combat actif est nécessaire pour cette durée de buff.",
  resource_spend_applied = "%s : %d points dépensés pour %s.",
  resource_buffs_active = "Buffs acquis avec des ressources",
  resource_buff_remove = "Retirer",

  -- Sorts liés et attaque supplémentaire
  resource_links = "Sorts liés",
  resource_add_link = "Lier un sort",
  resource_link_hint = "Le seuil est le nombre de points requis pour lancer cet actif. Le coût est prélevé au départ du jet.",
  resource_spell = "Sort actif",
  resource_need = "Seuil",
  resource_cost = "Coût",
  resource_spell_insufficient = "%s · %d points requis pour lancer ce sort, %d actuellement.",
  resource_spell_gate = "%s %d/%d requis",
  resource_spell_gate_cost = "%s %d/%d requis, coût %d",
  resource_extra_available = "Une attaque supplémentaire est disponible pour ce tour.",
  resource_extra_armed = "Choisissez une attaque offensive dans Rands ou Sorts.",
  resource_extra_button = "Attaque supplémentaire",
  resource_extra_cancel = "Annuler l’attaque suppl.",
  resource_extra_pending = "Attaque suppl. en cours",

  -- BUFFS ET MODIFICATEURS

  -- Buffs du profil et catégories
  buff_window_title = "Bonus et malus",
  buff_new_button = "Nouveau buff",
  buff_new_section_button = "Nouvelle catégorie",
  buff_section_default_name = "Buffs",
  buff_section_modal_title_new = "Nouvelle catégorie de buffs",
  buff_section_modal_title_edit = "Modifier la catégorie de buffs",
  buff_modal_title_new = "Nouveau bonus ou malus",
  buff_modal_title_edit = "Modifier le bonus ou malus",
  buff_label_title = "Titre :",
  buff_label_value = "Valeur :",
  buff_label_stat = "Statistique / rand :",
  buff_label_stats = "Statistiques / rands :",
  buff_multi_stats_toggle = "Appliquer à plusieurs statistiques",
  buff_multi_select_count = "%d sélections",
  buff_multi_stats_default_title = "Buff multi-stats",
  buff_tooltip_status = "État :",
  buff_tooltip_status_active = "Actif",
  buff_tooltip_status_inactive = "Inactif",
  buff_drag_hint = "Glissez ce buff pour le déplacer dans la liste ou vers une autre catégorie.",
  buff_empty = "Aucun bonus ou malus",
  buff_reset_confirm_text = "Supprimer tous les bonus, malus et catégories de buffs ?",
  buff_reset_nothing = "La liste des buffs est déjà vide.",

  -- Statistiques des buffs
  buff_stat_all_stats = "Toutes les stats",
  buff_stat_all_offensive = "Stats offensives",
  buff_stat_all_defensive = "Stats défensives",
  buff_stat_all_crit_success = "Toutes les réussites critiques",
  buff_stat_crit_off_success = "Réussite critique offensive",
  buff_stat_crit_def_success = "Réussite critique défensive",
  buff_stat_atk_phy = "Attaque physique",
  buff_stat_atk_mag = "Attaque magique",
  buff_stat_support = "Soutien",
  buff_stat_def_phy = "Défense physique",
  buff_stat_def_mag = "Défense magique",
  buff_stat_dodge = "Esquive",

  -- Conditions des effets
  modifier_condition_min = "PV minimum %d",
  modifier_condition_max = "PV maximum %d",
  modifier_suspended = "Suspendu (conditions de PV)",
  modifier_hpMin = "Actif à partir de (PV)",
  modifier_hpMax = "Actif jusqu’à (PV)",
  modifier_condition_hint = "Laisser vide pour ne pas limiter. Bornes incluses. Pour désactiver à 3 PV ou moins, saisir 4 en minimum. Pour un effet actif à 2 PV seulement, saisir 2 dans les deux champs. Chaque palier conserve aussi sa plage de ressource.",
  modifier_condition_invalid = "Conditions PV invalides : saisir des entiers et un minimum inférieur ou égal au maximum.",

  -- COMBAT

  -- Défense du joueur et choix du mob
  player_defenses_button = "Défenses (%d)",
  player_defenses_tooltip = "Réouvrir les défenses en attente du combat. Chaque attaque possède sa fenêtre.",
  player_defense_no_pending = "Aucune défense en attente.",
  ui_player_defense_modal_title = "Attaque du MJ",
  ui_player_defense_btn_def_phy = "Déf physique",
  ui_player_defense_btn_def_mag = "Déf magique",
  ui_player_defense_btn_dodge = "Esquive",
  ui_player_defense_attack_type_phy = "Type : attaque physique",
  ui_player_defense_attack_type_mag = "Type : attaque magique",
  ui_player_defense_modal_info = "%s attaque (%d-%d)%s. Choisissez votre défense.",
  mj_player_prompt_title = "Choisir le mob attaqué",
  mj_player_prompt_confirm = "Envoyer",
  mj_player_prompt_mob = "Mob :",
  mj_player_prompt_no_mobs = "Aucun mob synchronisé.",
  mj_player_prompt_source = "Source MJ : %s",
  mj_support_tag = "SOUTIEN",

  -- Tours et validation des attaques
  combat_end_announcement = "Fin du combat",
  combat_turn_announcement = "Tour %d - %s | Durée : %d s",
  combat_start_announcement = "Début du combat - Tour %d - %s | Durée : %d s",
  combat_next_announcement = "Suite du combat - Tour %d - %s | Durée : %d s",
  combat_enemy_validation_pending = "Tour ennemi : accord du MJ en attente pour ce rand.",
  combat_validation_refused = "Le MJ a refusé ce rand.",
  combat_combo_bonus = "Combo avec %s (+%d)",
  combat_combo_target = "Combo avec %s",
  combat_tie_reroll = "Égalité (%d contre %d) entre %s et %s : relancez les dés.",
  combat_behind_dodge = "Esquive de dos %d%%",
  mj_turn_validation = "Autoriser ce rand pendant le tour ennemi ? %s (%d-%d)",
  mj_accept = "Accepter",
  mj_refuse = "Refuser",

  -- Résolution des jets opposés
  mj_resolution_text = "%s",
  resolution_print_text = "%s",
  resolution_hit = "TOUCHÉ",
  resolution_miss = "ÉCHOUÉ",
  resolution_format = "Résolution : %s attaque %s : %s contre %s => %s (diff %s%d)",
  resolution_crit_single = " => réussite critique",
  resolution_crit_double = " => double réussite critique",
  resolution_crit_triple = " => triple réussite critique",
  resolution_crit_multiple = " => réussite critique x",
  resolution_def_crit_single = " => réussite défensive critique",
  resolution_def_crit_double = " => double réussite défensive critique",
  resolution_def_crit_triple = " => triple réussite défensive critique",
  resolution_def_crit_multiple = " => réussite défensive critique x",

  -- Dégâts, survie et notifications
  damage_title = "État général",
  damage_history_empty = "Aucun dégât calculé pour le moment.",
  damage_result = "%s → %s · %d dégâts bruts (RD %d, RDB %d, RDA %d, RDA crit. %d) · Pertes : %d PV, %d de durabilité et %d de barrière",
  damage_remaining = "PV restants : %s/%s · Durabilité restante : %s (%s)",
  damage_health_remaining = "%s PV restants",
  damage_durability_infinite = "-1 (infinie)",
  combat_unconscious_alert = "ALERTE : %s tombe inconscient ! PV : %s/%s ; seuil : %s PV.",
  combat_notification_unconfirmed = "Une notification de combat n’a pas été confirmée par le MJ. Vérifiez sa connexion et la mise à jour de son addon.",

  -- OUTILS DU MAÎTRE DU JEU

  -- Accès et onglets
  mj_gate_heading = "MAÎTRE DU JEU",
  mj_gate_description = "Activez le mode MJ pour gérer les mobs et les combats de votre groupe.",
  mj_gate_enable = "Activer le mode MJ",
  mj_window_title = "Fenêtre MJ",
  mj_tab_combat = "Combat",
  mj_tab_mobs = "Fiches de mobs",

  -- Fiches de mobs
  mj_active_badge = "ACTIF",
  mj_active_mob_with_name = "Mob actif : %s",
  mj_active_mob_none = "Mob actif : aucun",
  mj_choose_mob = "Choisir le mob actif",
  mj_separator_edit = "- Modifier / Créer un mob -",
  mj_mob_identity = "Identité du mob",
  mj_mob_category = "Catégorie",
  mj_mob_subcategory = "Sous-catégorie",
  mj_mob_uncategorized = "Sans catégorie",
  mj_mob_category_required = "Renseignez une catégorie avant d’ajouter une sous-catégorie.",
  mj_mob_new_subcategory = "Nouvelle sous-catégorie",
  mj_mob_new_subcategory_short = "Sous-cat.",
  mj_mob_new_subcategory_title = "Nouvelle sous-catégorie de %s",
  mj_mob_group_name_required = "Saisissez un nom pour le groupe.",
  mj_mob_group_manage = "Renommer ou supprimer ce groupe",
  mj_mob_group_edit = "Gérer %s",
  mj_mob_group_rename = "Renommer",
  mj_mob_group_exists = "Un groupe porte déjà ce nom à ce niveau.",
  mj_mob_group_missing = "Ce groupe n’existe plus.",
  mj_mob_category_delete_confirm = "Supprimer « %s » et ses sous-catégories ? Les mobs seront déplacés dans Sans catégorie.",
  mj_mob_subcategory_delete_confirm = "Supprimer « %s » ? Les mobs seront déplacés directement dans « %s ».",
  mj_mob_add_here = "Ajouter un mob ici",
  mj_mob_choose_category = "Choisir une catégorie ou une sous-catégorie",
  mj_mob_choose_category_short = "Choisir…",
  mj_library_share = "Partager…",
  mj_library_title = "Partager des fiches de mobs",
  mj_library_send = "Envoyer au MJ",
  mj_library_export = "Exporter",
  mj_library_recipient = "Nom exact du MJ destinataire",
  mj_library_recipient_hint = "Le MJ doit être connecté dans votre groupe ou raid. Pour un MJ hors ligne, utilisez Exporter.",
  mj_library_export_hint = "Copiez le texte avec Ctrl+C. Le destinataire le colle dans Fiches de mobs > Importer.",
  mj_library_scope_mob = "Fiche · %s (%d)",
  mj_library_scope_subcategory = "Sous-catégorie · %s (%d)",
  mj_library_scope_category = "Catégorie · %s (%d)",
  mj_library_no_category = "Aucune catégorie",
  mj_library_no_subcategory = "Aucune sous-catégorie",
  mj_library_offer = "%s vous propose %d fiche(s) de mobs. Les fiches seront ajoutées à votre bibliothèque.",
  mj_library_offer_sent = "Proposition envoyée à %s. En attente de sa réponse.",
  mj_library_imported = "%d fiche(s) de mobs ajoutée(s).",
  mj_library_delivered = "Le MJ a reçu et importé les fiches.",
  mj_library_declined = "Le MJ n’a pas accepté le partage.",
  mj_library_timeout = "Partage non confirmé. Vérifiez que le MJ est connecté et utilise la même mise à jour.",
  mj_library_busy = "Un partage est déjà en cours.",
  mj_library_too_large = "Ce lot est trop volumineux. Partagez une sous-catégorie ou une fiche.",
  mj_library_peer_unavailable = "Choisissez un MJ connecté dans votre groupe ou raid avec EasySanalune à jour.",
  mj_library_invalid = "Le lot de fiches est invalide ou incomplet.",
  mj_library_group_empty = "Ce groupe ne contient aucun mob à partager.",
  mj_mob_group_drag_hint = "Glissez la fiche sur le nom d’un groupe pour la déplacer.",
  mj_mob_category_drag_hint = "Glissez la catégorie avant ou après une autre catégorie.",
  mj_mob_subcategory_drag_hint = "Glissez la sous-catégorie avant ou après une autre sous-catégorie, ou sur le titre d’une catégorie.",
  mj_mob_vitality = "Vitalité et armure",
  mj_mob_defenses_compact = "RDB / Barrière",
  mj_mob_threshold_compact = "Seuil de PV :",
  mj_mob_attacks_compact = "Dégâts d’attaque",
  mj_mob_tools = "Outils du mob",
  mj_mob_duplicate = "Dupliquer",
  mj_label_name = "Nom :",
  mj_label_hit_points = "PV :",
  mj_mob_max_hp = "PV MAX",
  mj_mob_max_hp_invalid = "Saisissez un maximum de PV entier et supérieur à zéro.",
  mj_label_armor_type = "Armure :",
  mj_label_durability = "Durabilité :",
  mj_label_rda = "RDA :",
  mj_label_rda_crit = "RDA critique :",
  mj_label_notes = "Notes :",
  mj_label_mob_rands = "Rands du mob :",
  mj_label_def_phy = "Déf phys :",
  mj_label_def_mag = "Déf mag :",
  mj_label_dodge = "Esquive :",
  mj_label_dodge_back = "Dos (%) :",
  mj_label_atk_phy = "Att. phys. :",
  mj_label_atk_mag = "Att. mag. :",
  mj_label_support = "Soutien :",
  mj_label_crit_off = "RC off. :",
  mj_label_crit_def = "RC déf. :",
  mj_label_ecrit_off = "EC off. :",
  mj_label_ecrit_def = "EC déf. :",
  mj_mob_name_required = "Le nom du mob est requis.",
  mj_npc_guid = "GUID",
  mj_npc_bind = "Lier le GUID",
  mj_npc_guid_invalid = "Saisissez le GUID numérique indiqué par .npc info.",
  mj_npc_guid_used = "Ce PNJ est déjà lié à une autre fiche de mob.",
  mj_npc_target_required = "Ciblez le PNJ à lier à cette fiche.",
  mj_npc_info_failed = "Impossible de lire le GUID dans .npc info. Vous pouvez le saisir dans la fiche.",
  mj_npc_linked = "PNJ lié à la fiche (GUID %s).",
  mj_npc_attack_target_required = "Ciblez en jeu le PNJ lié à la fiche de mob.",
  mj_npc_visual_failed = "Visuels de %s (GUID %s) non synchronisés. Ciblez le PNJ en jeu et vérifiez les droits Epsilon.",
  mj_no_mob_selected = "Aucun mob sélectionné.",
  mj_import_invalid = "Format invalide - collez un texte exporté par EasySanalune.",
  mj_import_success = "Mob importé : %s",
  mj_import_error = "Erreur lors de l'import.",
  mj_import_modal_title = "Importer dans les fiches de mobs",
  mj_import_modal_hint = "Collez le texte d’un profil ou d’un lot de mobs (Ctrl+V).",
  mj_imported_mob_name = "Mob importé",
  mj_imported_mob_notes = "Importé",
  mj_new_mob_name = "Nouveau mob",
  mj_mob_list_empty = "Créez ou importez un mob dans Fiches de mobs.",

  -- Grimoire et attaques du mob
  mj_mob_spells = "Sorts du mob",
  mj_protection_button = "Protection",
  mj_protection_title = "Protections de %s",
  mj_protection_designate = "%s · Désigner un allié",
  mj_protection_intervention = "Intervention · Protéger %d alliés",
  mj_protection_intervention_choose = "Renoncez à une attaque et choisissez %d alliés à moins de 10 m.",
  mj_protection_intervention_timing = "Préparez l’intervention une fois au début du tour des mobs.",
  mj_protection_no_targets = "Il faut %d autres mobs disponibles.",
  mj_protection_clear = "Retirer la vigilance de ce mob",
  mj_protection_react = "Choisissez le mob qui protège la cible",
  mj_protection_rolled = "%s · %s intervient (jet %d, défense %d)",
  mj_choose_mob_spell = "Choisir un sort du mob",
  mj_mob_choose_target = "Choisir la cible de %s",
  mj_mob_spell_hint = "Choisissez la cible au lancement. Les attaques visent un joueur et les soutiens peuvent aussi viser un mob de la liste.",
  mj_mob_target_empty = "Aucune cible disponible.",
  mj_mob_spell_list_empty = "Aucun sort pour ce mob.",
  mj_mob_spell_cast = "Lancer un sort",
  mj_mob_spell_result = "%s lance %s · %s",
  mj_mob_target_label = "%s · %d/%d PV",
  mj_mob_active_details = "%s · %d/%d PV",
  mj_mob_attacks = "Dégâts des attaques",
  mj_mob_attack_hint = "Réglez les dégâts en réussite. Chaque critique ajoute 1 dégât. À 0, le bouton lance seulement le jet.",
  mj_mob_attack_damage = "%d dégâts de base",
  mj_mob_attack_none = "Jet seul",
  mj_mob_attack_summary = "Physique  %s   ·   Magique  %s",
  mj_mob_spell_target_version = "%s doit mettre EasySanalune à jour pour recevoir cette action.",
  mj_mob_result_unconfirmed = "Le MJ n’a pas confirmé le résultat de l’attaque.",
  mj_mob_healed = "%s → %s · +%d PV (%d/%d)",

  -- Joueurs ciblés et attaques de zone
  mj_attack_section = "Attaque du mob contre un joueur :",
  mj_attack_target_none = "Aucun joueur",
  mj_attack_target_add = "Ajouter",
  mj_attack_target_remove = "Retirer",
  mj_attack_target_group_fill = "Ajouter groupe/raid",
  mj_attack_back = "Attaque de dos",
  mj_attack_combo = "Combo mob",
  mj_attack_no_dodge = "Sans esquive",
  mj_attack_no_defense = "Sans défense",
  mj_attack_mental = "Attaque mentale",
  mj_attack_mob_required = "Sélectionnez un mob actif ou renseignez le formulaire du mob avant d'envoyer l'attaque.",
  mj_attack_target_placeholder = "Nom du joueur",
  mj_attack_btn_phy = "Att. phys.",
  mj_attack_btn_mag = "Att. mag.",
  mj_target_required = "Choisissez un joueur à cibler.",
  mj_target_added = "Cible ajoutée : %s",
  mj_target_removed = "Cible retirée : %s",
  mj_target_remove_missing = "Aucune cible sélectionnée à retirer.",
  mj_group_required = "Vous devez être en groupe/raid pour envoyer la demande.",
  mj_attack_send_failed = "Impossible d'envoyer la demande d'attaque.",
  mj_attack_sent = "%s attaque %s (%d-%d).",

  -- Synchronisation et réinitialisation
  mj_refresh_mobs_button = "Rafraîchir",
  mj_mobs_sync_sent = "Liste des mobs synchronisée.",
  mj_mobs_sync_failed = "Impossible de synchroniser la liste des mobs.",
  mj_reset_mobs_button = "Vider les mobs",
  mj_reset_targets_button = "Vider les cibles",
  mj_reset_mobs_confirm_text = "Supprimer toutes les fiches de mobs du MJ ?",
  mj_reset_targets_confirm_text = "Vider la liste des joueurs ciblés ?",
  mj_reset_mobs_nothing = "La liste des mobs est déjà vide.",
  mj_reset_targets_nothing = "La liste des cibles est déjà vide.",
  mj_sync_missing = "Aucune liste de mobs synchronisée. Demandez un rafraîchissement MJ.",

  -- Demandes et historique
  mj_pending_requests = "Demandes en attente :",
  mj_pending_btn_def_phy = "Déf. phys.",
  mj_pending_btn_def_mag = "Déf. mag.",
  mj_pending_btn_dodge = "Esquive",
  mj_history_button = "Historique",
  mj_history_title = "Historique MJ",
  mj_history_empty = "Aucune action récente.",
  mj_history_replay = "Relancer",
  mj_history_replay_failed = "Impossible de relancer cette action.",
  mj_history_replay_success = "Action relancée.",
  combat_clear_requests = "Vider demandes",
  combat_requests_count = "Demandes (%d)",
  mj_pending_empty = "Aucune demande en attente",
  mj_history_clear = "Vider l’historique",
  mj_history_player_attack = "%s Attaque joueur : %s via %s (%d-%d)%s%s",
  mj_history_mob_attack = "%s Attaque MJ : %s -> %s (%s %d-%d)%s",
  mj_history_resolution = "%s Résolution MJ : %s",
  mj_history_defense_result = "%s Résultat attaque MJ : %s",
  mj_history_against = " sur %s",

  -- Combat, tours et journal
  mj_combat_button = "Combat",
  mj_combat_title = "Combat",
  mj_combat_start_side = "Camp qui commence :",
  mj_combat_side_enemy = "Ennemi",
  mj_combat_side_ally = "Allié",
  mj_combat_start_button = "Début du combat",
  mj_combat_next_button = "Suite",
  mj_combat_stop_button = "Fin du combat",
  mj_combat_duration_label = "Durée du tour :",
  mj_combat_reset_history_button = "Vider le journal",
  mj_combat_state_idle = "Combat inactif.",
  mj_combat_state_running = "Combat en cours - Tour %d, %s",
  mj_combat_state_time_suffix = " | Durée : %d s",
  mj_combat_players_label = "Joueurs :",
  mj_combat_players_none = "aucun",
  mj_combat_player_status_played = "a joué",
  mj_combat_player_status_pending = "en attente",
  mj_combat_not_started = "Le combat n'est pas démarré.",
  mj_combat_already_started = "Un combat est déjà en cours.",
  combat_history_turn = "Tour %d - %s",
  combat_side_yours = "À vous",
  combat_duration_label = "Tour (s)",
  combat_tab_players = "Joueurs",
  combat_tab_history = "Journal",
  combat_clear_history = "Vider journal",
  mj_combat_history_empty = "Aucun événement de combat.",
  combat_history_player_roll = "Rand joueur : %s (%d-%d)%s",
  combat_history_mob_roll = "Rand mob : %s -> %s (%d-%d)",
  combat_history_resolution = "Résolution MJ : %s",
  combat_history_player_defense = "Résultat de la défense du joueur : %s",
  combat_history_against = " contre %s",

  -- Déplacement des joueurs
  mj_spell_ranges_button = "Choisir la portée",
  mj_spell_ranges_unit = "En pourcentage du déplacement maximal",
  mj_spell_ranges_invalid = "Saisissez quatre entiers entre 0 et 999.",
  mj_spell_ranges_owner = "Seul le MJ qui dirige le combat peut modifier les portées.",
  combat_movement_yards_label = "Déplacement (yards)",
  combat_movement_tooltip = "Base à 100 % de vitesse, de 1 à 999 yards.\nLa vitesse de la fiche ajuste cette distance.",
  mj_combat_movement_suffix = " - Dépl. %d%%",
  mj_combat_movement_exceeded = " - Dépl. dépassé !",
  mj_movement_alert = "|cffff4040[Déplacement]|r %s a dépassé son déplacement : %d%% utilisé pour %d%% autorisé (Tour %d, %s).",
  movement_indicator_text = "Déplacement : %d%%",
  movement_indicator_rolled = "Déplacement : 0% (rand lancé)",
  movement_indicator_exceeded = "Déplacement dépassé !",

  -- Marqueurs de déplacement
  marker_button = "Marqueur",
  marker_title = "Mesurer le déplacement du groupe",
  marker_instructions = "Posez un marqueur aux pieds du MJ à chaque extrémité. La seconde pose règle le champ Déplacement (yards) pour le groupe ou le raid.",
  marker_symbol_1 = "Carré bleu",
  marker_symbol_2 = "Triangle vert",
  marker_symbol_3 = "Losange violet",
  marker_symbol_4 = "Croix rouge",
  marker_symbol_5 = "Étoile jaune",
  marker_symbol_6 = "Cercle orange",
  marker_symbol_7 = "Lune argentée",
  marker_symbol_8 = "Tête de mort",
  marker_place = "Poser le premier marqueur",
  marker_place_second = "Poser le second marqueur",
  marker_release = "Retirer les marqueurs",
  marker_group_current = "Déplacement du groupe : %d yards",
  marker_no_group = "Rejoignez un groupe ou un raid pour poser un marqueur.",
  marker_no_permission = "En raid, le MJ doit être chef ou assistant pour poser les marqueurs.",
  marker_not_owner = "Le MJ qui dirige le combat règle le déplacement du groupe.",
  marker_lockdown = "La pose est indisponible pendant un combat WoW.",
  marker_unknown_position = "Position indisponible. Retirez les marqueurs et reposez-les sur la même carte et dans la même phase.",
  marker_too_far = "La distance dépasse la limite de 10 000 yards.",
  marker_busy = "Ce marqueur est déjà utilisé par le groupe.",
  marker_free = "Libre",
  marker_used = "Déjà posé",
  marker_ready = "Choisissez le symbole du premier marqueur.",
  marker_waiting_pose = "Cliquez aux pieds du MJ et restez immobile jusqu’à la confirmation. Échap annule la pose.",
  marker_second_point = "Premier point enregistré. Déplacez le MJ et choisissez un symbole libre pour le second point.",
  marker_cancel_pose = "Pose annulée par Suite ou Fin : appuyez sur Échap pour fermer le ciblage au sol.",
  marker_unavailable = "Ce client ne fournit pas les marqueurs de raid.",
  marker_release_first = "Retirez les marqueurs précédents pour refaire une mesure.",
  marker_waiting_removal = "Retrait des marqueurs en cours…",
  marker_group_distance = "Distance mesurée : %.1f yards. Déplacement du groupe réglé à %d yards.",
  marker_place_failed = "La pose ou le retrait du marqueur a échoué.",
  marker_group_cleared = "Marqueurs retirés. Le réglage du groupe est conservé.",
  marker_received = "Le MJ vous accorde %.1f yards de déplacement pour cette phase.",
  marker_self_cleared = "Votre limite personnelle est retirée.",
  marker_indicator = "Limite MJ : %.1f yards restants",
  marker_movement_alert = "|cffff4040[Déplacement]|r %s a dépassé son déplacement : %.1f / %.1f yards (Tour %d, %s).",
  marker_cleanup_failed = "Certains marqueurs n’ont pas pu être retirés. Vérifiez les droits du groupe.",

  -- Bonus et malus du MJ
  modifier_manager = "Bonus / malus",
  modifier_edit = "Bonus / malus du MJ",
  modifier_choose_target = "Choisir une cible",
  modifier_refresh = "Actualiser",
  modifier_name = "Nom de l’effet",
  modifier_add = "Ajouter un effet",
  modifier_empty = "Aucun bonus ou malus du MJ sur cette cible.",
  modifier_values_hint = "Saisissez un bonus positif ou un malus négatif. En réussite critique, −5 fait passer un seuil de 40 à 45. Augmenter les PV maximum ne soigne pas.",
  modifier_duration_manual = "Jusqu’au retrait",
  modifier_duration_combat = "Fin du combat",
  modifier_duration_turns = "Nombre de tours",
  modifier_until_removed = "Jusqu’au retrait",
  modifier_remaining = "Encore %d tour(s)",
  modifier_turns_hint = "1 à 99 ; couvre les deux camps du tour courant.",
  modifier_effective_values = "Valeurs effectives",
  modifier_effective_hp = "PV %d/%d",
  modifier_effective_threshold = "Inconscience à %d PV",
  modifier_effective_speed = "Vitesse %d %%",
  modifier_loading = "Lecture de la cible…",
  modifier_result_ok = "Effet mis à jour.",
  modifier_result_stale = "La cible ou ses effets ont changé. Actualisez puis réessayez.",
  modifier_result_invalid = "Nom, valeurs ou durée invalides. Saisir au moins un bonus ou malus entier (-10 000 à 10 000).",
  modifier_result_limit = "Cette cible possède déjà 40 effets du MJ.",
  modifier_result_combat = "Cette durée nécessite un combat actif.",
  modifier_result_timeout = "La cible ne répond pas ou ses données ne sont pas disponibles. Actualisez puis réessayez.",

  -- Caractéristiques modifiables
  modifier_stat_rd_projectile_distance = "RD projectile à distance",
  modifier_stat_max_hit_points = "PV maximum",
  modifier_stat_rdb = "RDB permanente",
  modifier_stat_unconscious_at = "Seuil d’inconscience (décalage en PV)",
  modifier_stat_damage_physical = "Dégâts physiques à la cible",
  modifier_stat_damage_magic = "Dégâts magiques à la cible",
  modifier_stat_rd_physique = "RD physique",
  modifier_stat_rd_magique = "RD magique",
  modifier_stat_rd_contondant = "RD contondant",
  modifier_stat_rd_tranchant = "RD tranchant",
  modifier_stat_rd_perforant = "RD perforant",
  modifier_stat_rd_siege = "RD siège",
  modifier_stat_rd_acide = "RD acide",
  modifier_stat_rd_poison = "RD poison",
  modifier_stat_rd_sonique = "RD sonique",
  modifier_stat_rd_saignement = "RD saignement",
  modifier_stat_rd_feu = "RD feu",
  modifier_stat_rd_froid = "RD froid",
  modifier_stat_rd_chaos = "RD chaos",
  modifier_stat_rd_sacre = "RD sacré",
  modifier_stat_rd_mort = "RD mort",
  modifier_stat_rd_vie = "RD vie",
  modifier_stat_rd_foudre = "RD foudre",
  modifier_stat_rd_vide = "RD vide",
  modifier_stat_rd_arcane = "RD Arcane",
  modifier_stat_rd_hemorragie = "RD hémorragie",

  -- GUIDE D’UTILISATION
  guide_text = [=[EASYSANALUNE

Pour commencer, remplissez votre Fiche, vérifiez vos rands et préparez vos sorts.

FENÊTRE ET PROFILS

Un clic gauche sur le bouton de la minicarte ouvre ou ferme EasySanalune. Un clic droit ouvre Réglages. Changez de module dans la barre latérale ou faites glisser ses boutons pour les réordonner. Déplacez la fenêtre par sa barre de titre et redimensionnez-la avec la poignée. Le bouton de réduction la replie. Fermez-la avec la croix. Échap laisse les fenêtres de l’addon ouvertes.

Le menu Profil permet de changer de fiche, de rands, de sorts, de buffs et de ressources ensemble. Dans Réglages, activez Gestion des profils pour accéder au bouton +. Il permet de créer, renommer, exporter ou importer un profil. Pour partager le vôtre, transmettez le texte de l’export au joueur qui souhaite l’importer.

FICHE

Indiquez vos PV, votre armure, vos seuils critiques, votre esquive de dos et votre vitesse. Saisissez un entier de 40 à 100 inclus pour les seuils de réussite critique offensive et défensive. Un champ vide utilise la valeur par défaut de 70. Si un seuil saisi est invalide, Enregistrer affiche la raison dans la Fiche et rétablit sa dernière valeur enregistrée. Enregistrer applique les valeurs valides au profil actif. Annuler reprend les valeurs enregistrées. Les plages de résultats du Soutien servent à tous les sorts de soutien du profil. Elles doivent se suivre sans trou ni chevauchement.

Dans « Actuellement », ouvrez « Passif de niveau » et saisissez votre niveau. Les paliers atteints s’affichent pendant la saisie. Votre niveau est enregistré quand vous quittez le champ ou choisissez un passif. Vous pouvez cocher un choix par palier. Les points sont indicatifs. Intervention apparaît dans les Sorts dès qu’elle est choisie. Désignez les alliés au tour des alliés. Quand une attaque défendable vise l’un d’eux, une fenêtre vous propose d’intervenir avec une défense physique ou magique. Votre résultat s’ajoute à sa défense et dépense votre unique réaction. « Ne pas intervenir » laisse cette réaction disponible pour une autre attaque.

Si vous avez choisi « À un pas de l’échec » ou « À deux pas de l’échec », une défense ratée contre l’attaque d’un mob propose une relance. L’addon garde le meilleur des deux jets. Chaque passif donne une relance par mob et par combat. « Garder le résultat » conserve votre relance pour une autre attaque. Si une défense combinée de Vigilance ou de Vigilance supérieure échoue, chaque participant qui a un de ces passifs peut relancer son propre jet selon son quota. Dès qu’une relance suffit à réussir la défense combinée, l’autre joueur garde sa relance si son jet n’est pas encore parti. En Semi-vigilance, seul le protecteur peut relancer.

Au niveau 80, Régénération surnaturelle propose deux choix. Demi-boss exige deux cumuls du même débuff. Soin rend 1 PV tous les trois tours de votre camp en combat. Le rang de résistance aux débuffs se règle aussi dans les protections d’un personnage ou d’un mob. Boss exige trois cumuls.

Armure
Choisissez le type d’armure dans la liste. Il remplit les champs avec ses valeurs par défaut. Vous pouvez ensuite modifier la durabilité actuelle, la durabilité maximale, la RDA et la RDA critique. Cliquez sur Enregistrer pour appliquer vos réglages. L’armure nue a une durabilité de 0/0. Pour une armure spéciale infinie, saisissez -1, « infini » ou « ∞ » dans Durabilité actuelle.

À zéro, une armure classique passe à la catégorie inférieure et applique ses protections. Une armure spéciale épuisée reste équipée et cesse de protéger. La Fiche affiche l’armure et les protections effectives. Remontez la durabilité de l’armure équipée au-dessus de zéro pour retrouver son type et ses protections personnalisées. Le malus d’armure lourde impose un jet d’esquive de 1 à 50, même si l’armure est détruite pendant le combat.

Barrière et résistances
La RDA protège des dégâts grâce à l’armure. La RDA critique protège des dégâts critiques. La barrière absorbe les dégâts avant la RDB. Une barrière à 2/2 peut absorber deux dégâts avant de s’épuiser. La RDB physique réduit les coups physiques et la RDB magique réduit les coups magiques. Elles ne s’épuisent pas. La RDB commune s’ajoute aux deux valeurs. Réglez ces protections dans État général pour votre personnage ou dans MJ pour un mob. L’historique des dégâts est accessible dans État général.

La RD Physique couvre Contondant, Tranchant, Perforant, Siège, Acide, Poison et Sonique. Saignement et Hémorragie relèvent de la RD Saignement. La RD Magique couvre Feu, Froid, Chaos, Sacré, Mort, Vie, Foudre, Vide et Arcane. Parmi plusieurs étiquettes, seule la plus forte RD positive s’applique. À défaut, la plus forte vulnérabilité multiplie les dégâts avant les autres protections (-1 pour ×2, -2 pour ×3, -3 pour ×4). Une RD à zéro laisse la vulnérabilité s’appliquer. Un coup sans dégâts reste sans dégâts.

Inconscience et réveil
Sur une fiche de joueur ou de mob, Inconscient à (PV) fixe le seuil auquel la cible perd conscience. Avec le seuil par défaut de 0, elle devient inconsciente à 0 PV ou moins. Un seuil de -1 lui permet de rester consciente à 0 PV. Le profil conserve ce seuil, y compris à l’export et à l’import.

La fiche et les informations de survie indiquent l’inconscience. Le personnage ne peut plus agir ni se déplacer, sa perception tombe à 0 et ses incantations s’arrêtent. Un soin qui ramène les PV au-dessus du seuil le réveille. Il peut agir de nouveau, mais son déplacement reste bloqué jusqu’à la fin du tour courant, même s’il se réveille pendant le tour ennemi. Il se réveille À terre.

Survolez un joueur équipé d’EasySanalune pour afficher « Actuellement », même hors groupe. Le pied de l’infobulle indique sa version et précise si elle est ancienne ou plus récente que la vôtre. « Version inconnue » signifie que son client a transmis ses données de survie sans son numéro de version.

RANDS

Dans Rands, utilisez Nouveau rand ou Nouvelle catégorie. Donnez au rand un nom, une plage comme 1-100 et un rôle (Offensif, Défensif ou Soutien). Vous pouvez lui associer une icône, des issues, des dégâts et des suivis. Un rand de soutien peut déclencher son suivi même si Lire les issues est désactivé.

Cliquez sur un rand pour le lancer, ou faites un clic droit pour le modifier. Survolez sa ligne pour accéder aux boutons de modification et de suppression. Utilisez les catégories et la recherche pour le retrouver. Hors combat RP, vous pouvez lancer un rand en solo. En combat, choisissez le mob attaqué et attendez la défense du MJ. Une attaque pendant le tour ennemi demande son accord.

Faites glisser un rand au-dessus ou au-dessous d’un autre pour le réordonner, ou sur un en-tête pour l’ajouter à la fin de cette catégorie. Pour sortir un rand de sa catégorie, déposez-le près d’un rand hors catégorie ou juste sous la dernière ligne. Faites glisser un en-tête pour déplacer toute sa catégorie. La catégorie Fiche basique reste en tête. Ses rands de base se réordonnent par glisser-déposer à l’intérieur de cette catégorie.

SORTS

Grimoire et résultats
Nouveau sort permet de créer un actif ou un passif. Utilisez les filtres et la recherche pour retrouver un sort. Faites glisser les sorts pour les réordonner. Les deux attaques de base et Bilan des dégâts ont une place fixe. Bilan des dégâts affiche uniquement dans votre chat les pertes cumulées des joueurs pendant le combat et leurs changements d’armure.

Un actif Physique utilise Attaque physique, un actif Magique utilise Attaque magique et un Soutien utilise Soutien. Rand personnalisé permet de choisir un autre rand de votre profil. Copier crée un actif indépendant avec ses effets et ses réglages de ressource. Un passif applique ses bonus lorsque vous le cochez dans Sorts et que ses éventuelles conditions de PV sont remplies.

Si votre passif ou votre artefact vous confère une vigilance, sélectionnez sa variante dans l’éditeur du passif. Dans Sorts → Passifs, cliquez sur Désigner un allié et choisissez un allié à votre corps à corps. S’il accepte, il reste désigné jusqu’à la fin du combat ou jusqu’à ce qu’un autre allié accepte.

Lorsque cet allié est attaqué, vous pouvez lancer une défense physique ou magique, ou choisir Passer. Avec Vigilance, votre jet s’ajoute à sa défense. Vigilance supérieure permet aussi de l’ajouter à son esquive. Semi-vigilance remplace son jet par le vôtre. Les attaques de zone, mentales ou qui imposent l’esquive excluent la vigilance. Si votre protection échoue, vous subissez l’attaque à la place de l’allié. Les dégâts sont doublés avant vos protections, et les effets subis durent deux fois plus longtemps.

Dans la fiche d’un mob, le MJ utilise Protection pour désigner les mobs protégés par une vigilance ou par Intervention. Il choisit ensuite Protection sur l’attaque reçue pour faire intervenir le mob. Les joueurs découvrent la protection au jet. Pour exclure la vigilance d’une attaque mentale, cochez Attaque mentale sur le sort ou lors d’une attaque directe du MJ.

Chaque issue possède son onglet. EC signifie échec critique, E échec, R réussite, RC réussite critique et RCC double réussite critique. Le RCC est facultatif. Réglez les effets dans l’onglet du résultat voulu. Un résultat peut aussi déclencher un suivi avec Autre sort, Rand existant ou Jet libre. Pour un jet libre, indiquez sa plage et les issues correspondant aux nombres.

Lancement et soutien
Pendant un combat ouvert par le MJ, cliquez sur Lancer. Le MJ reçoit l’issue et les effets prévus. Pour un soutien, réglez le Ciblage (allié, ennemi, cible aléatoire ou groupe). Avec le ciblage Allié, sélectionnez le joueur en jeu avant de lancer le sort pour le choisir directement. Le sort vérifie sa portée si elle est renseignée. La cible choisit Laisser passer ou Résister si une défense est proposée. Le MJ répond pour ses mobs.

Le bouton Ciblage de l’éditeur configure les sorts des joueurs et des mobs. Choisissez séparément la forme et les cibles admissibles. Une zone circulaire peut partir du lanceur ou d’une cible à portée. Les cônes et les lignes partent du lanceur et suivent son orientation si elle est mesurable. Les cercles, cônes et lignes excluent le lanceur et le MJ. Une zone d’attaque physique impose la Défense physique, et une zone d’attaque magique impose la Défense magique, même avec une défense minimum. Pour un cône ou une ligne lancés par un mob, le MJ est téléporté jusqu’au PNJ. Ciblez le PNJ pour utiliser son orientation. Si elle reste indisponible, la zone suit l’orientation du MJ à son arrivée. Liez le GUID du PNJ dans sa fiche pour pouvoir le retrouver sans le cibler. Si le MJ ne peut pas mesurer la zone directement, les clients des joueurs lui transmettent automatiquement leur position. Une zone se lance sur les cibles détectées. Si aucune cible n’est détectée, le sort ne part pas. Le chat indique les cibles dont la position n’a pas pu être confirmée. Une chaîne part d’une cible à portée et rebondit vers la cible admissible la plus proche dans la limite configurée. Confirmez sa liste avant de lancer et complétez au besoin les mesures manquantes manuellement. Une zone ou une chaîne partage le jet de lancement entre toutes les cibles. Lorsqu’une attaque impose une défense minimum dans l’issue Réussite, seul le défenseur lance un jet, avec la défense indiquée. Il bloque l’attaque s’il atteint le seuil.

Hors combat, vous pouvez lancer un soutien bénéfique sur vous-même ou sur les joueurs de votre groupe, quelle que soit leur faction. Lorsqu’un autre joueur est ciblé, il peut laisser passer le soutien ou tenter d’y résister. Un joueur déjà engagé en combat ne reçoit pas l’effet hors combat. Les soins validés mettent directement à jour les PV. Hors combat, chaque tour d’incantation, de recharge ou d’effet dure 6 secondes. Une incantation se termine automatiquement et les effets à durée indéfinie prennent fin à l’entrée en combat.

Pour Astérismes, choisissez le ciblage Tirer sur soi. Ce tirage fonctionne aussi hors combat et se dissipe à l’entrée en combat. Le jet de 1 à 6, la dissipation de tous vos effets magiques positifs en échec critique et le bouclier de 1 RDB pendant 1 tour en double critique sont automatiques. Sur les soutiens qui dépendent du tirage, choisissez Utiliser le tirage. Ils reprennent automatiquement sa portée et ses cibles. Un lancement utilise une des deux charges, même en cas d’échec. Un échec critique dissipe immédiatement l’astérisme.

Dans les dégâts et effets de l’issue, réglez les dégâts à la cible ou au lanceur, les bonus, les malus, les soins, les dissipations et la défense. Les soins et dissipations s’appliquent aussi aux mobs. Pour une dissipation, choisissez Bonus, Malus ou Bonus et malus, puis la nature physique, magique ou les deux et le nombre d’effets à retirer. Un bonus ou malus peut durer jusqu’à la fin du combat ou un nombre de tours donné. Un effet d’un tour expire au début du tour suivant.

Dégâts et protections
Un sort peut porter plusieurs étiquettes, par exemple Physique, Feu ou Sacré. Perce-armure ignore l’armure. Perce RDB ignore la RDB permanente et traverse la barrière sans la consommer. Durabilité de la cible et Barrière de la cible ajoutent des pertes directes aux protections choisies. Un soutien réussi peut accorder une barrière temporaire. Choisissez son montant, sa durée et son destinataire. La RDB permanente du bénéficiaire reste la même. Dans les étiquettes de dégâts, cochez Projectile à distance dans le cadre Physique pour appliquer la RD projectile de la cible.

Dégâts et soins périodiques
Cochez Appliquer un DoT pour infliger des dégâts périodiques. Choisissez leur type et leur durée. Chaque effet a son propre jet au début du tour de la cible, avant ses actions. Les tours manqués sont rattrapés. Sur un soutien, Appliquer un HoT prépare des soins périodiques.

Saignement lance 0-1 et retire 1 PV sur 1. Hémorragie lance 0-2 et retire 1 PV sur 2. Tous deux ignorent RDA, RDA critique, RDB et barrière. La RD Saignement réduit leur dégât à chaque déclenchement. Ils touchent seulement les PV et cessent au maximum de PV ou après une dissipation physique. Une durée positive limite le nombre de jets. Une durée de 0 maintient l’effet jusqu’à son retrait.

Feu applique En feu (physique) ou En feu (magique) selon la nature de l’actif. Sur un jet de 1 dans la plage 0-1, la cible subit 1 dégât aux PV, réduit par la RD Feu puis par la RDB de la même nature. Une RDB magique de 1 absorbe ainsi 1 dégât d’En feu (magique). Ces brûlures traversent l’armure et la barrière. Durabilité uniquement fait porter le dégât sur l’armure. Mouillé et la dissipation physique éteignent le feu physique. Le feu magique disparaît avec une dissipation magique ou à la fin de sa durée.

Pour les autres DoT, choisissez le jet et, si nécessaire, Durabilité uniquement. Seules les résistances correspondant à l’effet réduisent les dégâts périodiques, par exemple Froid pour Gelure, Feu pour les brûlures, Poison pour le poison et Mort pour la nécrose.

Incantations et temps de recharge
Les actifs des joueurs et des mobs peuvent demander une incantation et un temps de recharge en tours. Une incantation de trois tours commencée au tour 1 est prête au tour 4 du même camp. À chaque nouveau tour de votre camp, choisissez Continuer l’incantation ou Arrêter l’incantation. Aucun choix n’est demandé au lancement ni pendant le tour adverse. Quand le sort est prêt, Continuer l’incantation le lance. Sans réponse, il reste en attente. Le MJ choisit pour ses mobs.

Le temps de recharge débute au lancement effectif. Arrêter l’incantation, fermer la demande ou subir une interruption l’annule sans recharge. Si la cible du sort devient inconsciente pendant l’incantation, celle-ci s’arrête et le temps de recharge commence immédiatement.

Pour définir un temps de recharge partagé, ouvrez la sélection des sorts dans l’éditeur d’un actif. Cochez les actifs à lier et validez. La recherche conserve les sélections déjà faites. Choisissez la durée commune et enregistrez le sort.

Interruptions, silences et cumuls
Lorsqu’une attaque fournit assez de dégâts bruts contre une incantation, l’attaquant peut conserver son attaque ou convertir ses dégâts en interruption. Le MJ choisit pour un mob. Il faut 1 dégât contre un joueur ou un mob normal, 2 contre un demi-boss et 3 contre un boss. Le rang le plus élevé du mob détermine ce coût. Une interruption convertie ne touche ni les PV ni les protections.

Choisissez une portée à la création d’un actif. Elle fixe la distance maximale jusqu’à la cible, en pourcentage du déplacement maximal du lanceur. Les quatre portées sont Proche (5 %), Courte (75 %), Moyenne (150 %) et Longue (450 %). Une cible juste à la limite est à portée. Pour contrôler la distance d’un ancien actif, renseignez sa portée dans son éditeur.

Dans Sorts → Compendium, les actifs gratuits utilisent l’attaque physique opposée à la défense physique ou à l’esquive. Ils sont à portée proche, comme Relever. Interrompre, Désarmer et Feinte proposent aussi la portée courte. Le budget de base est de 1 dégât en réussite et de 2 en réussite critique. Ce budget sert uniquement à la conversion, même si le coût est trop élevé. Les conversions d’état apportent 1 point à leur cumul. Désarmer permet de choisir Vol d’arme avant le jet. Déplacer permet de choisir le montant à convertir, à raison d’environ 2 mètres par point dans la direction choisie. Pour Coup incapacitant, choisissez l’incapacité avant le jet parmi les mêmes options que dans États. Le MJ arbitre le déplacement, le lancer, le vol d’arme et les détails d’une incapacité de type Autre.

Dans les États d’une issue, cochez Appliquer un silence. Choisissez Silence magique, Silence physique ou les deux, puis une durée de 1 à 99 tours. Un silence bloque les actifs de la famille concernée, y compris les soutiens et les sorts personnalisés qui portent ses étiquettes. Il arrête aussi les incantations de cette famille. Les deux silences peuvent coexister. Une durée d’un tour couvre les deux camps du tour courant.

Dans RDB, barrière et résistances, Boss et Demi-boss s’appliquent par étiquette aux joueurs comme aux mobs. Choisissez au plus une des deux cases par ligne. Le seuil est de 1 point en temps normal, 2 pour un demi-boss et 3 pour un boss. Une famille Physique ou Magique couvre ses sous-types. Le seuil le plus élevé des étiquettes concernées s’applique.

Le champ Points de cumul fixe le nombre de points apportés par chaque état soumis à un seuil, DoT ou silence de l’issue. À 0, le calcul est automatique. Pour les autres effets qu’À terre et En lutte, 3 dégâts bruts apportent 3 points avant les protections et un effet sans dégâts apporte 1 point, ou 2 avec un RCC. Une défense réussie n’en apporte aucun. Plusieurs lanceurs peuvent compléter le même cumul. Les DoT cumulent les points par type d’effet, et les silences par famille bloquée et étiquettes du sort. Au seuil requis, le dernier effet reçu s’applique avec sa durée et ses réglages. Le cumul suivant repart de zéro. Les cumuls incomplets disparaissent au changement de combat. La RD Saignement réduit les dégâts périodiques sans modifier les points déjà apportés.

ÉTATS

Dans les États d’une issue, choisissez les états à appliquer, leur nature, leur durée et leurs paramètres. Sur une fiche de joueur ou de mob, le bouton États permet aussi de les gérer manuellement. Survolez un état pour consulter sa règle. Un état imposé par un autre effet, comme les silences d’En lutte, reste actif tant que sa cause persiste.

Dans Dégâts et effets, le bouton États sur soi applique les états de l’issue au lanceur, y compris en échec ou en échec critique. La défense de la cible n’intervient pas dans cette application.

À terre et En lutte
Mettre au sol et Entrer en lutte sont disponibles dans Compendium. Les actifs personnels peuvent aussi appliquer À terre ou En lutte via les États de chaque issue. À 0 dans Points de cumul, une réussite avec au moins 2 dégâts bruts ajoute exactement 1 point. Une valeur positive ajoute le nombre de points indiqué pour cette issue, même sans dégâts. L’état s’applique à 1 point en temps normal, 2 pour un demi-boss physique et 3 pour un boss physique.

À terre divise le mouvement par 4, impose −30 à tous les jets et ajoute 1 à la RD projectile à distance. Au début de son tour, le joueur peut se relever en dépensant son action et son déplacement. S’il choisit de rester à terre, les joueurs en sont informés. Sans réponse, l’état persiste. Relever permet de dépenser son action pour relever une autre cible consciente à terre. Le lanceur, la cible et le MJ en sont informés.

En lutte bloque le déplacement et l’esquive et impose les deux silences. Seules l’attaque physique de base et la défense physique restent disponibles. La victime ou un allié libre peut convertir une attaque physique réussie contre le détenteur en tentative de libération. Chaque attaque apporte un point, quelle que soit sa puissance. Il en faut 1 contre un détenteur normal, 2 contre un demi-boss physique et 3 contre un boss physique. Conserver l’attaque applique ses effets habituels. Si le détenteur perd conscience, ses victimes sont libérées.

Actions, perception et déplacement
Surpris empêche les défenses et l’esquive jusqu’à la première attaque reçue. Immobilisé bloque le déplacement et l’esquive. Stun empêche d’agir et d’esquiver. Les défenses physique et magique restent possibles selon l’attaque. Endormi bloque les actions et le mouvement, ramène la perception à 0 et cesse dès qu’une attaque touche.

Une incapacité à la tête applique Confus pour un tour. Au torse, elle impose les deux silences pour un tour. Pendant deux tours, chaque bras touché donne −20 en défense physique et chaque jambe touchée donne −20 en esquive et −25 % de mouvement. Deux bras touchés imposent aussi les deux silences. Deux jambes touchées immobilisent. Le MJ précise dans ses notes les autres incapacités et les informations accessibles sous Confus. Désarmé interdit le critique physique et impose −30 en défense physique et en esquive.

Effrayé empêche de se rapprocher de la source de la peur et donne le désavantage contre elle. Terrorisé immobilise la cible et maintient ce désavantage. Enragé protège des nouveaux effets physiques et impose au début du tour une attaque physique de base contre une cible tirée au sort, alliée ou ennemie. Le MJ reçoit les contraintes de direction d’Effrayé et d’Enragé lorsque les positions sont connues. Il vérifie lui-même la direction d’un mob virtuel sans position. Avec le désavantage, lancez deux jets et gardez le plus faible.

Ralenti réduit le mouvement du pourcentage indiqué, avec un cumul limité à 100 %. Titillé compte comme un déplacement pendant le tour courant. Ébloui impose −50 au-delà de 10 mètres et −100 au-delà de 20. Aveugle donne 0 en perception visuelle et −100 aux actions utilisant la vue. Sourd donne 0 en perception auditive et −50 aux actions utilisant l’ouïe. La fenêtre de contexte permet de préciser la distance ou l’usage d’un autre sens.

Protections et immersion
Intangible protège contre les actions physiques et empêche la défense physique. Nullifiant fait de même pour les actions et la défense magiques. Drainé suspend la RDB et la barrière en conservant leurs valeurs. Ouvert suspend la RDA et la RDA critique.

Dans l’eau réduit le mouvement de moitié, bloque les actifs personnels et divise par deux les jets offensifs et défensifs. Les attaques de base restent disponibles. La nage et l’immersion peuvent appliquer cet état automatiquement. Après six secondes dans l’eau, Mouillé s’ajoute et accorde +30 aux attaques de Froid et de Foudre reçues.

RESSOURCES ET BUFFS

Depuis Rands ou Sorts, ouvrez Ressources. Créez une ressource, donnez-lui un nom et fixez son maximum. Dans Gains, choisissez un déclencheur, une fréquence et le nombre de points gagnés. Les gains peuvent dépendre d’une réussite, d’un critique, d’un ennemi achevé ou de dégâts infligés, subis ou absorbés. Les boutons + et − permettent d’ajuster les points à la main. Pour qu’un sort rapporte des points à son lanceur, réglez Gain de ressource (lanceur) dans les issues concernées.

Paliers associe des bonus aux points accumulés. Les bonus de RDA et de RDA critique protègent même sans armure équipée. Ils n’ont pas de réserve de durabilité propre. Le bonus de RDB s’applique aux coups physiques et magiques. Les bonus de RDB physique et magique s’ajoutent pour leur nature respective. Si un palier accorde une attaque après un critique, un bouton permet de l’utiliser. Dans Sorts liés, réglez le seuil de points nécessaire au lancement et le coût de l’actif.

Conditions de PV
Les passifs et les ressources peuvent avoir des limites de PV, bornes incluses. Un minimum de 4 désactive l’effet à 3 PV ou moins. Un minimum et un maximum de 2 réservent l’effet à 2 PV exactement. Une condition globale de ressource peut suspendre les gains et les paliers en conservant les points acquis. Chaque gain et chaque palier peut aussi avoir sa propre condition. Pour un palier, la plage de points reste nécessaire.

Les protections et le seuil d’inconscience s’ajustent après des dégâts, un soin ou un changement de ressource. Un bonus de seuil de −2 fait passer un seuil de 0 à −2.

Dépenses
Dans Modifier la ressource, ouvrez Dépenses pour définir le bonus, son coût et sa durée. Les bonus proposés sont ceux des paliers, dont les RD, la RDB, les PV maximum, la régénération et l’attaque après un critique. Dépenser retire les points requis et applique le bonus à votre personnage. Les conditions de PV sont vérifiées à l’achat. Le bonus acquis reste actif indépendamment des points restants.

Racheter le même bonus renouvelle sa durée. Des achats distincts se cumulent. Une durée en tours inclut le tour courant. La régénération intervient au début du tour de votre camp. Vous pouvez retirer un bonus acheté depuis la liste des ressources.

Buffs
Dans Buffs, ajoutez des bonus, des malus et des catégories. Un effet peut viser une ou plusieurs statistiques ou un rand précis. Cochez ceux qui s’appliquent à votre personnage. Faites glisser un buff au-dessus ou au-dessous d’un autre pour le réordonner, ou sur un en-tête pour l’ajouter à la fin de cette catégorie. Faites glisser un en-tête pour déplacer sa catégorie et tous ses buffs. La catégorie par défaut reste en tête. Survolez une ligne pour accéder à ses boutons. Les effets temporaires des sorts figurent aussi dans cette liste jusqu’à leur expiration.

COMBAT ET OUTILS DU MJ

Pour combattre ensemble, joueurs et MJ doivent être dans le même groupe ou raid avec des versions compatibles d’EasySanalune. Le MJ active son mode dans Réglages.

Mobs et participants
Dans Fiches de mobs, créez ou importez les mobs, puis réglez leurs fiches, leurs rands et les dégâts de leurs attaques. Dupliquer crée une fiche indépendante du même nom que vous pouvez lier à un autre PNJ. Sorts ouvre le grimoire du mob pour créer, modifier ou copier des actifs. Un mob peut soigner ou renforcer un autre mob, ou appliquer un malus à un joueur. Les attaques de base utilisent ATK Phys et ATK Mag. Lancez les attaques de zone depuis les sorts du mob.

Dans Fiches de mobs, utilisez Nouvelle catégorie, puis Sous-cat. sur sa ligne pour créer une sous-catégorie. Le bouton + sur la ligne d’un groupe y crée directement un mob. Cliquez sur le nom d’un groupe pour le replier ou l’ouvrir. Glissez un groupe sur le haut ou le bas du titre d’un groupe du même niveau pour changer son ordre. Déposez une sous-catégorie sur le titre d’une catégorie pour y déplacer toutes ses fiches. Le bouton … permet de renommer, supprimer, partager ou exporter le groupe. Supprimer une sous-catégorie remet ses mobs dans la catégorie parente. Supprimer une catégorie et ses sous-catégories remet leurs mobs dans Sans catégorie. Pour déplacer un mob existant, glissez sa fiche sur le nom du groupe. Vous pouvez aussi cliquer sur Choisir dans Identité du mob, sélectionner son groupe et enregistrer. Pour partager, sélectionnez une fiche et cliquez sur Partager. Choisissez la fiche seule, sa sous-catégorie ou sa catégorie. Un MJ connecté dans votre groupe ou raid peut recevoir et accepter le lot. Pour un MJ hors ligne, utilisez Exporter et transmettez-lui le texte à coller dans Fiches de mobs > Importer. Les fiches sont ajoutées avec leurs catégories et peuvent être liées à des PNJ sur place.

Pour associer une fiche à un PNJ, ciblez-le en jeu et cliquez sur Lier le GUID. Le lien est enregistré et peut être remplacé en ciblant un autre PNJ. Le champ GUID permet aussi de saisir celui affiché par .npc info. Demandez aux joueurs de cibler le PNJ en jeu avant de lancer leur attaque. Pour appliquer les visuels de combat, le MJ doit cibler le PNJ en jeu. Si plusieurs fiches portent le même nom, renseignez leur GUID. Le MJ peut alors être téléporté jusqu’au PNJ de la fiche touchée pour le sélectionner.

Dans Combat, choisissez le mob actif et les joueurs ciblés. Ajouter groupe/raid remplit la liste des joueurs. Rafraîchir synchronise les mobs. Réglez la durée des tours et le déplacement, puis utilisez Début du combat, Suite et Fin du combat.

Attaques, défenses et journal
Dans la liste des demandes, le MJ vérifie le mob sélectionné avant de lancer sa défense. Pour une attaque de mob, il peut choisir un combo, une attaque de dos ou une restriction d’esquive ou de défense. Le joueur attaqué répond par une défense physique, une défense magique ou une esquive selon l’attaque. Dans Rands, Défenses rouvre les fenêtres des attaques en attente. Chaque attaque garde sa propre fenêtre jusqu’à sa résolution.

Joueurs affiche les états et les déplacements. Journal et Historique permettent de retrouver les événements. Pour chaque attaque, le MJ reçoit l’issue, les dégâts, les protections et les effets confirmés dans un seul compte rendu. Après les dégâts, il y lit les PV actuels et maximum ainsi que la durabilité de l’armure portée, même si elle vient de se dégrader. Une alerte distincte signale le passage au seuil d’inconscience. Les dégâts et soins périodiques des joueurs et des mobs figurent dans son chat et dans Journal, même si les PV ne changent pas.

Déplacement et marqueurs
L’indicateur de déplacement tient compte de la distance fixée par le MJ et de la vitesse de la fiche. La première action du tour, soutien compris, réduit ce budget de moitié si une de ses cibles est au-delà de la portée proche. Si toutes les cibles sont à portée proche, le budget reste entier. Le trajet déjà parcouru est déduit du budget, et les actions suivantes ne le réduisent plus. Un rand ordinaire termine le déplacement du tour.

Avec Proactivité, choisissez Faire mes actions pour renoncer à tout déplacement ce tour, ou Me déplacer pour gagner 50 % de déplacement en renonçant à vos actions. Le choix est communiqué au MJ. Si vous aviez choisi de vous déplacer et jouez finalement une action, le bonus est retiré.

Avec Double action au niveau 30, choisissez Faire deux actions sur la même cible ou le même groupe de cibles sans déplacement, ou Bouger et agir une fois. Sans Perfection, la seconde action ne peut pas infliger de critique. Un soutien avec le ciblage Personnel ne vise que son lanceur et peut être utilisé en seconde action quelle que soit la première cible. Si Proactivité est aussi active, sa fenêtre remplace ce choix.

Avec Perfection et Double action, vous pouvez vous déplacer et vos deux actions peuvent critiquer. L’addon compare leurs cibles au lancement. Si les deux réussites sont critiques et visent la même cible, une troisième action sur cette cible se débloque et ne peut pas provoquer de critique. Si vous changez de cible entre les deux premières actions, Perfection s’arrête à deux. Les deux actions de Proactivité peuvent s’ajouter et critiquer, pour un total allant jusqu’à cinq actions.

Dans MJ, ouvrez Choisir la portée à droite de Marqueur pour régler les quatre portées en pourcentage du déplacement maximal du lanceur. Les valeurs enregistrées s’appliquent aux joueurs et aux mobs du combat. Hors combat, les portées reprennent leurs valeurs par défaut.

Pour régler Déplacement (yards) pour tout le groupe ou le raid, ouvrez Marqueur. Placez le MJ au départ, choisissez un symbole et posez-le à ses pieds. Déplacez le MJ à l’arrivée et posez un autre symbole à ses pieds. La seconde pose mesure la distance et l’applique au réglage commun. Le retrait des marqueurs, le changement de phase et la fin du combat conservent la valeur mesurée.

Bonus et malus du MJ
Dans MJ, ouvrez Bonus / malus et choisissez un joueur ou un mob. Vous pouvez ajouter, modifier ou retirer un effet nommé sur ses jets, ses réussites critiques, ses PV maximum, sa vitesse, sa RDB, ses RD ou son seuil d’inconscience. Pour réduire ses chances de critique, saisissez -5 dans Réussite critique offensive, Réussite critique défensive ou Toutes les réussites critiques. Un seuil de 40 passe par exemple à 45. En attaque comme en défense, le seuil effectif est compris entre 40 et 100. Pour le seuil d’inconscience, un décalage de -1 laisse le personnage conscient à 0 PV si son seuil de base est de 0 PV. L’effet peut durer jusqu’au retrait, jusqu’à la fin du combat ou de 1 à 99 tours. Les valeurs effectives incluent ces effets. Les valeurs de base restent celles de la fiche. Augmenter les PV maximum ne soigne pas.

RÉGLAGES

Messages et fenêtre
Message raid active les annonces au groupe. Issues en privé garde le texte des issues dans vos messages locaux. Lire les issues affiche le texte associé au résultat du rand. Résolution privée règle la visibilité des résolutions. Les réglages permettent aussi de recentrer la fenêtre, de rétablir l’ordre des modules et de choisir l’opacité et les animations.

Décochez Actualisation automatique des visuels de dégâts pour suspendre la mise à jour des auras de perte de PV et de durabilité d’armure. Le bouton Actualiser les visuels dans la Fiche permet de les mettre à jour à la demande.

Couleurs et contours
Avec l’apparence RGB, le halo, le reflet de la barre de titre et les accents de l’interface changent de couleur ensemble lorsque les animations sont activées. Les teintes personnalisées restent fixes.

Choisissez une apparence, puis Personnaliser ce thème pour accéder aux couleurs. Ces commandes sont aussi disponibles pour un thème personnel dont la palette est intacte. Dans Couleurs personnalisées, cliquez sur la couleur à modifier. Déplacez la fenêtre de palette au besoin. Choisissez la teinte dans la barre verticale, ajustez la couleur dans la zone principale et réglez sa transparence avec la barre d’opacité.

Vous pouvez saisir les valeurs Rouge, Vert et Bleu de 0 à 255 et l’opacité de 0 à 100 %. Un code #RRGGBB conserve l’opacité actuelle. Dans #RRGGBBAA, les deux derniers caractères la remplacent (00 transparent, FF opaque). La palette et l’interface montrent l’aperçu en direct. Valider enregistre. Annuler ou la croix rétablit la couleur précédente. Cliquez sur Avant pour la reprendre dans la palette.

Texte secondaire règle les libellés de la barre latérale et Contour des boutons la couleur de leurs bordures. Le fond et l’indicateur de l’onglet distinguent le module sélectionné. Les contours ont une épaisseur fixe d’un pixel.

Enregistrer une apparence
Validez d’abord la couleur en cours. Saisissez un nom puis choisissez Enregistrer sous… pour créer une variante avec sa palette, son opacité et ses animations. Elle rejoint les thèmes fournis dans la liste. Changer de thème conserve les apparences enregistrées. Un astérisque signale une retouche.

Après sélection d’un thème personnel, Mettre à jour ce thème remplace la version enregistrée et permet de la renommer. Supprimer ce thème demande confirmation et conserve les couleurs affichées. Rétablir la palette du thème apparaît si les couleurs diffèrent de leur référence. Ce bouton reprend les couleurs enregistrées du thème personnel ou celles du thème fourni, avec l’opacité et les animations en cours.]=],
}

-- Mise en couleur et affichage des messages dans le chat
local function color_wrap(color, text)
  return tostring(color or "") .. tostring(text or "") .. COLOR_RESET
end

local function is_mj_key(key)
  return string.match(tostring(key or ""), "^mj_") ~= nil
end

local function resolve_context_is_mj(key, explicitIsMj)
  if type(explicitIsMj) == "boolean" then
    return explicitIsMj
  end
  return is_mj_key(key)
end

local function strip_addon_prefix(text)
  local value = tostring(text or "")
  value = string.gsub(value, "^%s*EasySanalune%s+MJ%s*:%s*", "")
  value = string.gsub(value, "^%s*EasySanalune%s*:%s*", "")
  return value
end

local function colorize_resolution_value(text)
  local value = strip_addon_prefix(text)
  local hit = Locale.get("resolution_hit")
  local miss = Locale.get("resolution_miss")
  value = string.gsub(value, string.gsub(hit, "(%W)", "%%%1"), function() return color_wrap(theme_code("TEXT_GREEN", COLOR_SUCCESS_GREEN), hit) end)
  value = string.gsub(value, string.gsub(miss, "(%W)", "%%%1"), function() return color_wrap(theme_code("TEXT_RED", COLOR_FAIL_RED), miss) end)
  return value
end

local function build_addon_prefix(isMj)
  local title = isMj and "EasySanalune MJ" or "EasySanalune"
  return color_wrap(theme_code("TEXT_BLUE", COLOR_PREFIX_BLUE), title) .. ": "
end

function Locale.format_resolution_print(text, isMj)
  return build_addon_prefix(isMj) .. colorize_resolution_value(text)
end

function Locale.format_addon_print(key, text, explicitIsMj)
  local mjContext = resolve_context_is_mj(key, explicitIsMj)
  local value = strip_addon_prefix(text)
  if key == "resolution_print_text" or key == "mj_resolution_text" then
    value = colorize_resolution_value(value)
  end
  return build_addon_prefix(mjContext) .. value
end

function Locale.get(key, ...)
  local template = STRINGS[key] or tostring(key)
  template = string.gsub(template, "|cffff4040", function() return theme_code("MOVEMENT_DANGER", "|cffff4040") end)
  if select("#", ...) > 0 then
    return string.format(template, ...)
  end
  return template
end

function Locale.print(key, ...)
  print(Locale.format_addon_print(key, Locale.get(key, ...)))
end

function Locale.print_with_context(key, isMj, ...)
  print(Locale.format_addon_print(key, Locale.get(key, ...), isMj))
end

function Locale.print_text(text)
  print(build_addon_prefix(false) .. strip_addon_prefix(text))
end
