extends Node

signal juice_changed(new_amount: int)
signal pulp_bundle_recorded(bundle: PulpBundleData)
signal ability_slots_changed(new_slots: int)
signal go_back_garden_requested
signal set_awakened(branch: int, title: String, description: String)

const CAMPAIGN_LENGTH: int = 12
const MIN_DIFFICULTY_TIER: int = -3
const MAX_DIFFICULTY_TIER: int = 7
const PREMIUM_MAX_LEVEL: int = 7
# --- NAKED BASELINE CONSTANTS ---
const BASE_GRID_W: int = 24
const BASE_GRID_H: int = 18
const BASE_FRUIT_REWARD: int = 5
const BASE_MAX_FRUITS: int = 1
const BASE_MAX_COMBO: int = 4
const BASE_TICK_SPEED: float = 0.20
const BASE_COMBO_WINDOW: float = 4.5
const BASE_INTEREST_CAP: int = 5
const BASE_BETS_PER_VISIT: int = 3

const CORE_SCALARS: Array[String] = [
	"Elephant Sized Portions",
	"More Mice",
	"Snake Clicker",
	"Chain Reaction",
]

const PREMIUM_SCALARS: Array[String] = [
	"Four Leaf Clover",
	"Edge Lord",
	"Mulligan Munchie",
]

const VOUCHERS: Dictionary = {
	"fruit_basket": {
		"name": "Fruit Basket", "cost": 8, "requires": "",
		"desc": "2x Max Fruits on screen."
	},
	"multiball": {
		"name": "Multiball", "cost": 12, "requires": "fruit_basket",
		"desc": "2x Max Fruits again (4x total)."
	},
	"edge_lord": {
		"name": "Edge Lord", "cost": 8, "requires": "",
		"desc": "Expand arena to 28x21 (+4W, +3H)."
	},
	"open_range": {
		"name": "Open Range", "cost": 12, "requires": "edge_lord",
		"desc": "Expand arena to 32x24 (+4W, +3H)."
	},
	"ghost_tail": {
		"name": "Ghost Tail", "cost": 8, "requires": "",
		"desc": "Back 6 tail segments are non-lethal."
	},
	"phantom_body": {
		"name": "Phantom Body", "cost": 12, "requires": "ghost_tail",
		"desc": "Back 14 tail segments are non-lethal."
	},
	"eye_beholder": {
		"name": "Eye of the Beholder", "cost": 8, "requires": "",
		"desc": "+2 L on every Golden Fruit."
	},
	"midas_touch": {
		"name": "Midas Touch", "cost": 12, "requires": "eye_beholder",
		"desc": "+6% Golden Fruit chance & 2x Gold Litres."
	},
	"clover": {
		"name": "Four Leaf Clover", "cost": 8, "requires": "",
		"desc": "+8% Snake Eyes Heads odds."
	},
	"loaded_dice": {
		"name": "Loaded Dice", "cost": 12, "requires": "clover",
		"desc": "Snake Eyes wins pay +50% & +1 Free Refresh."
	},
	"clearance": {
		"name": "Clearance Rack", "cost": 8, "requires": "",
		"desc": "-1 L off all Stand cards (min 1 L)."
	},
	"wholesale": {
		"name": "Wholesale", "cost": 12, "requires": "clearance",
		"desc": "-2 L total off Stand cards & half-price Refreshes."
	},
	"seed_money": {
		"name": "Seed Money", "cost": 8, "requires": "",
		"desc": "+3 L Bankroll Interest cap."
	},
	"money_tree": {
		"name": "Money Tree", "cost": 12, "requires": "seed_money",
		"desc": "+5 L Bankroll Interest cap."
	},
}


const DEBUFFS: Dictionary = {
	"overclock":  {"name": "Overclock",  "desc": "+25% snake movement speed."},
	"rockslide":  {"name": "Rockslide",  "desc": "2x total rocks on the board."},
	"short_fuse": {"name": "Short Fuse", "desc": "-1.0s Combo window (min 1.5s)."},
	"goal_tax":   {"name": "Goal Tax",   "desc": "+40% to all future score goals."},
	"dry_spell":  {"name": "Dry Spell",  "desc": "-2 L Interest cap & +1 L Refresh cost."},
	"cold_table": {"name": "Cold Table", "desc": "-1 Snake Eyes bet per Pit Stop."},
}

var owned_vouchers: Dictionary = {} # voucher_id -> true
var active_voucher_id: String = ""
var last_voucher_cycle: int = -1

var debuff_stacks: Dictionary = {}  # debuff_id -> int
var full_deck_freeplay: bool = false


# --- Stand State Machine ---
var stand_pool: PulpStandPool = PulpStandPool.new()
var claimed_pulp_bundles: Dictionary = {}
var pulp_bundle_history: Array[PulpBundleData] = []
var bundle_flat_gps: float = 0.0
var bundle_percent_gps: float = 0.0
var bundle_gps_per_rock: float = 0.0
var bundle_gps_per_death: float = 0.0
## Curse / special-effect flags
var controls_reversed: bool = false
var chroma_scales_enabled: bool = true

# ------Session State---------#
var chosen_difficulty = ""
var current_difficulty_tier: int = 0
var chosen_class = "Mulligan"
var run_time: float = 0.0

# --- RUN-SPECIFIC TRACKING ---
var total_juice_earned_this_run: int = 0
var rocks_destroyed_this_run: int = 0
var upgrades_purchased_this_run: int = 0
var geode_rocks_eaten_this_run: int = 0
var burrow_phase_scaler_unlocked: bool = false
var burrow_phase_uses_this_run: int = 0
var flywheel_carry_time: float = 0.0
# --- CLASS & DIFFICULTY MODIFIERS ---
var juice_chance_on_eat: float = 0.0
var obstacle_modifier: float = 1.0
var geological_survey_multiplies: bool = false
var all_fruits_special: bool = false
var speed_on_loss: bool = false
var speed_increase_on_eat: bool = false
var disabled_paths: Array = []
var speed_multiplier_class_mod: float = 1.0
var dynamic_max_fruits: bool = false
var dynamic_fruit_reward: bool = false
var global_juice_cost_multiplier: float = 1.0
var max_esp_level: int = -1 # -1 = uncapped
var gambling_disabled: bool = false
var juice_menu_disabled: bool = false
var juice_tax_rate: float = 0.0
var max_fruits_cap: int = -1
var no_stipend: bool = false
var no_interest: bool = false
var min_wager_ratio: float = 0.0
# ------Garden Progression----#
var has_died_this_garden: bool = false
var current_garden: int = 1
var garden_data = {
	# --- Act 1 ---
	1: {"name": "Standin' in the Rain", "score_goal": 15, "obstacle_count": 0},
	2: {"name": "Head Hung Low", "score_goal": 25, "obstacle_count": 1},
	3: {"name": "Sold Out Show", "score_goal": 50, "obstacle_count": 3},
	# --- Act 2 ---
	4: {"name": "Roar of the Crowd", "score_goal": 250, "obstacle_count": 8},
	5: {"name": "Picture the Scene", "score_goal": 500, "obstacle_count": 12},
	6: {"name": "Distant Scream", "score_goal": 1500, "obstacle_count": 16},
	# --- Act 3 ---
	7: {"name": "Town Without a Name", "score_goal": 5000, "obstacle_count": 22},
	8: {"name": "Heavy Downpour", "score_goal": 15000, "obstacle_count": 30},
	9: {"name": "Backstage Door", "score_goal": 45000, "obstacle_count": 40}, # or 25000
	# --- Act 4 ---
	10: {"name": "JUST ONE GUITAR!", "score_goal": 125000, "obstacle_count": 55}, # or 50000
	11: {"name": "SLUNG WAY DOWN LOW!", "score_goal": 350000, "obstacle_count": 70}, # or 150000
	12: {"name": "ONLY ONE WAY TO GO", "score_goal": 1000000, "obstacle_count": 99},
	# --- Super EE & Endless (shifted past 12) ---
	13: {"name": "Ain't never gonna stop", "score_goal": 10000, "obstacle_count": 66},
	14: {"name": "Gotta Keep on Rockin'", "score_goal": 20000, "obstacle_count": 150},
	15: {"name": "Make it to the top", "score_goal": 30000, "obstacle_count": 100},
	16: {"name": "JUICE BOX HERO", "score_goal": 99999999, "obstacle_count": 0}
}

# --- PERSISTENT CUSTOMIZATION UNLOCKS (Bought with Fangs) ---
var pattern_rate_unlocked = false
var custom_head_color_unlocked = false
var custom_body_color_1_unlocked = false
var custom_body_color_2_unlocked = false
var custom_trail_unlocked = false
var custom_ghost_tail_unlocked = false
var custom_background_unlocked = false
var custom_SFX_unlocked = false
# --- PLAYER'S EQUIPPED COSMETICS ---
var equipped_head_color: Color = Color.LIME_GREEN
var equipped_body_color_1: Color = Color.PURPLE
var equipped_body_color_2: Color = Color.GOLD
var equipped_pattern_rate: int = 5
var equipped_trail_color: Color = Color.LIGHT_PINK
var equipped_ghost_tail_color: Color = Color.STEEL_BLUE
var equipped_background_color: Color = Color.DARK_SLATE_GRAY

# --- EASTER EGG TRACKING (for the current run) ---
var ascension_steps_completed: Dictionary = {}
var paradox_engine_active: bool = false
var paradox_engine_is_upgraded: bool = false
var special_fruit_chance_doubled: bool = false
# --- OUROBOROS BOSS STATE ---
var is_ouroboros_fight_active: bool = false
var ouroboros_phase: int = 1
var current_trial_key: String = ""
var trial_failed: bool = false
# --- TRIAL-SPECIFIC TRACKERS ---
var trial_haste_fruits_eaten: int = 0
var trial_patience_fruits_eaten: int = 0
var trial_illusion_phases: int = 0
var trial_memory_sequence: Array = []
var trial_memory_progress: int = 0
# --- SUPER EE TRACKERS --- #
var super_egg_step_10_complete: bool = false
var super_egg_step_11_complete: bool = false
var garden_10_special_fruits_eaten: Array = []
var garden_11_juke_count: int = 0
var highest_combo_this_garden: int = 0
var should_spawn_corrupted_ouroboros: bool = false
# ----------END GAME FLAGS--------#
var free_upgrades_unlocked: bool = false
var roll_credits_unlocked: bool = false

# -----Player Stats--------#
var juice: int = 0
var fruits_eaten_this_run: int = 0
var fruits_eaten_this_garden: int = 0
var segments_to_restore: int = 0

# --- BONUS TRACKING VARS ---
var juice_spent_this_garden: int = 0
var abilities_used_this_garden: int = 0
var garden_start_time: float = 0.0
var golden_fruits_eaten_this_garden: int = 0

# ----Base Stat Modifiers----#
var fruit_reward: int = BASE_FRUIT_REWARD
var max_fruits_on_screen: int = 1

# --- PREMIUM SCALAR LEVELS ---
const META_UPGRADES_DIR = "res://Convenience/MetaUpgrades/"
var meta_upgrades: Dictionary = {}
var four_leaf_clover_level: int = 0
var mulligan_purchases: int = 0

# --- Bundle Modifiers ---
var bundle_x_mult: float = 1.0
var bundle_flat_fruit_reward: int = 0
var bundle_percent_fruit_reward: float = 0.0
var bundle_fruit_per_active_fruit: float = 0.0
var bundle_fruit_per_rock: float = 0.0
var bundle_chaos_growth_bonus: float = 0.0
var bundle_flat_rocks: int = 0
var bundle_rock_scale_bonus: float = 0.0
var bundle_rock_retention_mult: float = 1.0
var bundle_max_combo_bonus: int = 0
var bundle_max_fruits_bonus: int = 0
var bundle_extra_claims_per_visit: int = 0
# --- UPGRADES ---
const UPGRADES_DIR = "res://Convenience/Upgrades/"
var upgrades: Dictionary = {}

var ability_charges = {}
var equipped_abilities: Array = []
var max_ability_slots: int = 0
const ACTIVE_ABILITIES: Array[String] = [
	"Burrow", "Phase Shift", "Banana Bounty", "Zenith", "Tenderizer", "Lasso Larry"
]

#--------Rotating Item Stuff------#
var extra_lives_are_capped: bool = false
var legendary_items_seen_this_run: Array = []

	#----Active Ability Flags----#
var burrow_is_active = false
var is_phasing = false 
var is_bounty_active = false
var is_zenith_active = false


#------------------------------the core(Idle, Planner, Ledger-------------------------------------------------------#
#------The Planner-------#
var fruit_foresight_unlocked = false
var geological_survey_unlocked = false
var sovereign_trail_level = 0

# --- The Ledger Path ---
# Path A (Juice Focus)
var gluttons_greed_unlocked = false
var market_crash_level = 0
var liquidation_unlocked = false
# Path B (Pulp Focus)
var golden_handshake_level = 0
var golden_goods_level = 0
# Juice Press is an active ability, so it will be handled by our hotbar system


# --- Idle Path ---
var snake_clicker_level = 0
var pulp_reactor_unlocked = false
var unstable_metabolism_unlocked = false
# track the total passive GPS
var passive_gps: float = 0.0

#-------------------------------the harvest(Glutton, Chef, Geomancer)------------------------------#
#-----------THE GLUTTON----------------#
var es_portions_level: int = 0
var more_mice_level: int = 0
var golden_seeds_level = 0
var patient_gardener_level = 0

# --- Wrangler Path ---
var extended_reach_level: int = 0
var active_gratification_level: int = 0
var double_lasso_unlocked: bool = false
var lasso_rhythm_unlocked: bool = false
var lasso_rhythm_counter: int = 0
# --- Geomancer Path ---
var fertile_ground_level: int = 0
var mineral_rich_soil_level: int = 0
var rockmuncher_unlocked: bool = false
var geode_cracker_unlocked: bool = false
var calculated_risk_unlocked: bool = false
var scales_favor_level: int = 0
#-------------------------------the redline(Acrobat, Frenzy, Survivor)-----------------------------#
#----------ACROBAT PATH-----#
var juke_and_jive_unlocked: bool = false
var afterburner_level: int = 0
var pop_rocks_unlocked: bool = false
var gold_split_level: int = 0
# --- Frenzy Path ---
var chain_reaction_level = 0
var overdrive_level = 0
var lingering_rush_level = 0
# track the combo itself
var current_combo = 0
var combo_is_pure = true
var golden_opportunity_unlocked: bool = false
#---------SURVIVOR PATH----------#
var extra_lives = 0
var phoenix_dawn_unlocked = false
var last_stand_unlocked = false
var death_defied_unlocked = false
var martyrdom_unlocked = false
var times_died_this_run = 0
var new_game_s_plus_active = false 

#------------------------------the ssscale(Architect, Illusionist/Magician)------------------------#
#------------THE ARCHITECT-----------#
var edge_lord_level = 0
var zoning_ordinance_level = 0
var border_czar_unlocked = false
# Ultimate Keystones
var fold_space_unlocked = false
var masters_blueprint_unlocked = false
var shatter_reality_unlocked = false
#------------------------------------#

#-----------#illusionist------------#
var ghost_tail_level = 0
var eye_beholder_level = 0
var three_card_monty_unlocked = false
var fractured_self_unlocked = false
var dazzle_pie_unlocked = false
var fast_track_unlocked = false
#------------------------------------snakeeyes(GAMBA)----------------------------------------------#
#------------Gambler Path--------------
var coin_flip_curious_unlocked = false
var passive_income_unlocked = false
var correct_bets_this_run = 0


var juice_spent_per_sub_path: Dictionary = {}


## --- Extended Bundle Accumulators --- 
var total_juice_spent_this_run: int = 0
var total_rerolls_this_run: int = 0
var consecutive_no_spend_visits: int = 0

var bundle_percent_all_growth: float = 0.0
var bundle_all_growth_per_rock_destroyed: float = 0.0
var bundle_all_growth_per_juice_spent: float = 0.0
var bundle_all_growth_per_reroll: float = 0.0
var bundle_all_growth_per_bundle: float = 0.0

var bundle_gps_percent_on_combo: float = 0.0
var bundle_gps_per_combo_stack: float = 0.0
var bundle_gps_per_juice: float = 0.0
var bundle_gps_per_reroll: float = 0.0
var bundle_gps_percent_per_bet_won: float = 0.0
var bundle_gps_per_common_bundle: float = 0.0
var bundle_gps_percent_per_rare_bundle: float = 0.0
var bundle_gps_per_bundle: float = 0.0

var bundle_fruit_per_bet_won: float = 0.0
var bundle_fruit_per_reroll: float = 0.0
var bundle_fruit_percent_per_eaten: float = 0.0
var bundle_combo_timer_bonus: float = 0.0
var bundle_combo_gain_bonus: int = 0
var bundle_golden_combo_bonus: int = 0
var bundle_max_fruits_mult: float = 1.0

var bundle_rock_reduction_per_death: float = 0.0
var bundle_speed_mult: float = 1.0

var bundle_stipend_bonus: int = 0
var bundle_harvest_juice_per_fruit: float = 0.0
var bundle_harvest_juice_mult: float = 1.0
var bundle_interest_threshold_reduction: int = 0
var bundle_interest_cap_bonus: int = 0
var bundle_free_rerolls: int = 0
var bundle_extra_bets_per_visit: int = 0
var bundle_flat_cost_reduction: int = 0
var bundle_percent_cost_reduction: float = 0.0
var bundle_juice_per_ability: int = 0
var bundle_juice_per_death: int = 0
var bundle_golden_reward_mult: float = 1.0

# Unique bundle flags
var auto_renew_unlocked: bool = false
var reservation_unlocked: bool = false
var loaded_die_unlocked: bool = false
var golden_extract_unlocked: bool = false
var free_lunch_unlocked: bool = false
var fasting_unlocked: bool = false
var diamond_dave_unlocked: bool = false
var close_shave_unlocked: bool = false
var multiball_unlocked: bool = false
var applesauce_unlocked: bool = false
var last_stand_gps_unlocked: bool = false
var stone_blood_unlocked: bool = false
var perma_ghost_tail_unlocked: bool = false

var awakened_sets: Dictionary = {} # BundleBranch -> true
const SET_AWAKENING_INFO: Dictionary = {
	# === 7 CORE TRIOS (3/3) ===
	PulpBundleData.BundleBranch.INSURANCE: {
		"required": 3, "title": "MULLIGAN AWAKENED",
		"desc": "Keep snake length on death; dying grants x2 ALL growth for the garden & refills 1 ability."
	},
	PulpBundleData.BundleBranch.WRANGLER: {
		"required": 3, "title": "WRANGLER AWAKENED",
		"desc": "Lasso grabs pay x3 growth & Juice; every 3rd normal bite refunds 1 Lasso charge."
	},
	PulpBundleData.BundleBranch.SNIPER: {
		"required": 3, "title": "SNIPER AWAKENED",
		"desc": "Bounty targets spawn Golden (+4 L) and refund +1 Bounty charge if caught in <3s."
	},
	PulpBundleData.BundleBranch.QUARRY: {
		"required": 3, "title": "QUARRY AWAKENED",
		"desc": "Eating or blasting rocks doubles Combo and permanently adds +0.20x ALL growth."
	},
	PulpBundleData.BundleBranch.TEMPO: {
		"required": 3, "title": "TEMPO AWAKENED",
		"desc": "Combo never drops below 50% of Max once reached; x1.25 ALL per 10 Combo."
	},
	PulpBundleData.BundleBranch.MIDAS: {
		"required": 3, "title": "MIDAS AWAKENED",
		"desc": "Every 4th fruit spawns Golden; Golden bites trigger 5s of x3 ALL growth."
	},
	PulpBundleData.BundleBranch.DAREDEVIL: {
		"required": 3, "title": "DAREDEVIL AWAKENED",
		"desc": "Close Shaves pay x4 & +2 L; Burrow wraps & Phase Shifts extend Combo timer by +2s."
	},
	# === 7 GLUE DUOS (2/2) ===
	PulpBundleData.BundleBranch.POWER_PLANT: {
		"required": 2, "title": "POWER PLANT AWAKENED",
		"desc": "Eating a fruit triggers 2s of Passive GPS; 50% of Flywheel carries between gardens."
	},
	PulpBundleData.BundleBranch.HIGH_ROLLER: {
		"required": 2, "title": "HIGH ROLLER AWAKENED",
		"desc": "Winning any Snake Eyes bet permanently adds +0.25x ALL; Coin Flips pay x2.5."
	},
	PulpBundleData.BundleBranch.BANKROLL: {
		"required": 2, "title": "BANKROLL AWAKENED",
		"desc": "Interest cap doubles; minimum Max Combo equals your current Juice."
	},
	PulpBundleData.BundleBranch.WINDOW_SHOPPER: {
		"required": 2, "title": "VIP SHOPPER AWAKENED",
		"desc": "Rerolls shift 1 step cheaper (0, 0, 1, 3, 6...) and grant +2.5 GPS per reroll."
	},
	PulpBundleData.BundleBranch.HODL: {
		"required": 2, "title": "HODL AWAKENED",
		"desc": "Consecutive 0 L Pit Stops stack (2^n); Ripe fruits pay x4 growth & +3 L."
	},
	PulpBundleData.BundleBranch.RED_SHIFT: {
		"required": 2, "title": "RED SHIFT AWAKENED",
		"desc": "Red Hole stacks multiplicatively (x1.05 per bite) and clones +1 fruit per bite."
	},
	PulpBundleData.BundleBranch.HAZARD_PAY: {
		"required": 2, "title": "HAZARD PAY AWAKENED",
		"desc": "Destroyed rocks add +0.10x ALL growth; clearing in <5 bites pays +5 L."
	},
}

var bets_placed_this_run: int = 0
var bounties_collected_this_run: int = 0
var golden_fruits_eaten_this_run: int = 0
var max_combo_gardens_hit: int = 0
var free_next_roll_charges: int = 0
var per_garden_upgrade_keys: Array[String] = []

# Live xMult scalers
var bundle_x_all_per_common: float = 0.0
var bundle_x_all_per_upgrade: float = 0.0
var bundle_x_all_per_golden: float = 0.0
var bundle_x_all_per_snake_clicker: float = 0.0
var bundle_x_all_per_bounty: float = 0.0
var bundle_x_all_per_max_combo_garden: float = 0.0
var bundle_x_all_per_active_fruit: float = 0.0
var bundle_x_all_per_reroll: float = 0.0
var bundle_x_all_per_set_touched: float = 0.0
var bundle_x_all_per_tile_per_sec: float = 0.0

# GPS / Fruit / Economy additions
var bundle_x_gps_mult: float = 1.0
var bundle_gps_per_active_fruit: float = 0.0
var bundle_gps_x_per_juice: float = 0.0
var bundle_x_fruit_mult: float = 1.0
var bundle_fruit_x_per_eaten_garden: float = 0.0
var bundle_golden_chance_bonus: float = 0.0
var bundle_clean_clear_bonus: int = 0
var doubles_stipend_unlocked: bool = false

# New unique flags
var flywheel_unlocked: bool = false
var capacitor_unlocked: bool = false
var turbocharged_unlocked: bool = false
var natural_talent_unlocked: bool = false
var fruit_per_bet_placed_unlocked: bool = false
var rock_out_payout_unlocked: bool = false
var deadeye_unlocked: bool = false
##________________----------------------------------------------________________
##________________----------------------------------------------________________
##________________*********************************************________________
##__________________VVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV_______________
##===============================-hi ==============================
var difficulty_data = {
	"Tier -3": preload("res://Convenience/Difficulty/diff_tier_neg3.tres"),
	"Tier -2": preload("res://Convenience/Difficulty/diff_tier_neg2.tres"),
	"Tier -1": preload("res://Convenience/Difficulty/diff_tier_neg1.tres"),
	"Tier 0": preload("res://Convenience/Difficulty/diff_tier0.tres"),
	"Tier 1": preload("res://Convenience/Difficulty/diff_tier1.tres"),
	"Tier 2": preload("res://Convenience/Difficulty/diff_tier2.tres"),
	"Tier 3": preload("res://Convenience/Difficulty/diff_tier3.tres"),
	"Tier 4": preload("res://Convenience/Difficulty/diff_tier4.tres"),
	"Tier 5": preload("res://Convenience/Difficulty/diff_tier5.tres"),
	"Tier 6": preload("res://Convenience/Difficulty/diff_tier6.tres"),
	"Tier 7": preload("res://Convenience/Difficulty/diff_tier7.tres"),
}   #===================================================================================
#---------CLASS PARAMETERS--------#
var class_data = {
	"Mulligan": preload("res://Convenience/Classes/mulligan.tres"),
	"Larry": preload("res://Convenience/Classes/larry.tres"),
}


##"Colors", "Patterns", "Backgrounds", "Avatars", "Banners", "Frames"
var cosmetic_data = {
	"Colors": {
		"Default Lime": {"name": "Default Lime", "fang_cost": 0, "hex_code": "#00ff00", "description": "Default Lime"},
		"Default Purple": {"name": "Default Purple", "fang_cost": 0, "hex_code": "#27002d", "description": "Default Purple"},
		"Default White": {"name": "Default White", "fang_cost": 0, "hex_code": "#ffffff", "description": "Default White"},
		"Default Gray": {"name": "Default Gray", "fang_cost": 0, "hex_code": "#444444", "description": "Default Gray"},
		"Ectoplasm Green": {"name": "Ectoplasm Green", "fang_cost": 50, "hex_code": "#7ED321", "description": "Add a little color to your game!"},
		"Molten Gold": {"name": "Molten Gold", "fang_cost": 50, "hex_code": "#F5A623", "description": "Add a little color to your game!"},
		"Void Purple": {"name": "Void Purple", "fang_cost": 50, "hex_code": "#BD10E2", "description": "Add a little color to your game!"},
		"Electric Lime": {"name": "Electric Lime", "fang_cost": 50, "hex_code": "#AFFF00", "description": "Add a little color to your game!"},
		"Venom Pink": {"name": "Venom Pink", "fang_cost": 50, "hex_code": "#FF5CA3", "description": "Add a little color to your game!"},
		"Plasma Teal": {"name": "Plasma Teal", "fang_cost": 50, "hex_code": "#00FFD5", "description": "Add a little color to your game!"},
		"Infrared Orange": {"name": "Infrared Orange", "fang_cost": 50, "hex_code": "#FF6A00", "description": "Add a little color to your game!"},
		"Royal Slime": {"name": "Royal Slime", "fang_cost": 50, "hex_code": "#98DE00", "description": "Add a little color to your game!"},
		"Ultraviolet": {"name": "Ultraviolet", "fang_cost": 50, "hex_code": "#9D00FF", "description": "Add a little color to your game!"},
		"Radioactive Gold": {"name": "Radioactive Gold", "fang_cost": 50, "hex_code": "#FFD700", "description": "Add a little color to your game!"},
		"Cyber Blue": {"name": "Cyber Blue", "fang_cost": 50, "hex_code": "#00AFFF", "description": "Add a little color to your game!"},
		"Witch Green": {"name": "Witch Green", "fang_cost": 50, "hex_code": "#00FF7F", "description": "Add a little color to your game!"},
		"Crimson Curse": {"name": "Crimson Curse", "fang_cost": 50, "hex_code": "#D1003C", "description": "Add a little color to your game!"},
		"Ghost White": {"name": "Ghost White", "fang_cost": 50, "hex_code": "#F8F8FF", "description": "Add a little color to your game!"},
		"Vanta Violet": {"name": "Vanta Violet", "fang_cost": 50, "hex_code": "#7D00A3", "description": "Add a little color to your game!"},
		"Peach Fuzz": {"name": "Peach Fuzz", "fang_cost": 50, "hex_code": "#FFB07C", "description": "Add a little color to your game!"},
		"Steel Cyan": {"name": "Steel Cyan", "fang_cost": 50, "hex_code": "#38E5FF", "description": "Add a little color to your game!"},
		"Dream Tangerine": {"name": "Dream Tangerine", "fang_cost": 50, "hex_code": "#FF9472", "description": "Add a little color to your game!"},
	},
	"Patterns": {
		"Default": {
			"name": "Default Pattern", "fang_cost": 0, 
			"icon_path": "res://Assets/PNGs/Dice/snake_dice_128_dice_1.png",
			"description": "Default Pattern.\nSlot 1 only.", 
			"sequence": [0]
		},
		"Tiger Stripes": {
			"name": "Tiger Stripes Pattern","fang_cost": 75, 
			"icon_path": "res://Assets/PNGs/GambleSprites/PlusOne.png", 
			"description": "Add a nice stripe to your snake!\nAlternate Slot 1 & 2.",
			"sequence": [0,1]
		},
		"Dimer": {
			"name": "Dimer Pattern","fang_cost": 75, 
			"icon_path": "res://Assets/PNGs/GambleSprites/PlusOne.png", 
			"description": "Every 10 segments, alternate colors!\nAlternate Slot 1 & 2",
			"sequence": [0,0,0,0,0,0,0,0,0,0,
						1,1,1,1,1,1,1,1,1,1]
		},
		"Simple Spread": {
			"name": "Simple Spread Pattern","fang_cost": 75, 
			"icon_path": "res://Assets/PNGs/Dice/snake_dice_128_dice_1.png", 
			"description": "1, 2, 2, 2, 1\nAlternate Slot 1 & 2",
			"sequence": [0,1,1,1,0]
		},
		"Slith Spread": {
			"name": "Slith Spread Pattern","fang_cost": 75, 
			"icon_path": "res://Assets/PNGs/Dice/snake_dice_128_dice_1.png", 
			"description": "1, 2, 3, 4, 3, 2, 1\nUtilize Slot 1,2,3,4",
			"sequence": [0,1,2,3,2,1]
		},
		"MAX AURA": {
			"name": "MAX AURA Pattern","fang_cost": 75, 
			"icon_path": "res://Assets/PNGs/Dice/snake_dice_128_dice_1.png", 
			"description": "1, 2, 3, 4, 5\nUtilize all slots!",
			"sequence": [0,1,2,3,4]
		},
		"Fading Fast": {
			"name": "Fading Fast Pattern","fang_cost": 75, 
			"icon_path": "res://Assets/PNGs/Dice/snake_dice_128_dice_1.png", 
			"description": "Dev Custom #1",
			"sequence": [4,4,4,4,4,3,2,1,0,1,2,3,]
		},
		
	},
	"Backgrounds": {
		"Default": {
			"name": "Default", "fang_cost": 0, "type": "solid_color", "color": "#222222", 
			"icon_path": "res://Assets/PNGs/GambleSprites/PlusOne.png", "description": "Default Background"
		},
		"The Void": {
			"name": "The Void", "fang_cost": 200, "type": "particles", "effect_name": "Void",
			"icon_path": "res://Assets/PNGs/DifficultyPics/CursedPact4Icon.png", "description": "The Void..."
		},
		"The Undergrowth": {
			"name": "The Undergrowth", "fang_cost": 200, "type": "particles", "effect_name": "Undergrowth",
			"icon_path": "res://Assets/PNGs/golden_fruit_icon.png", "description": "Get Growin'"
		},
		"The Digital Stream": {
			"name": "The Digital Stream", "fang_cost": 250, "type": "shader", "shader_name": "DigitalStream",
			"icon_path": "res://Assets/PNGs/UpgradeIcons/WormholeIcon.png", "description": "Let's Get Digital, Digital"
		},
		"The Blueprint": {
			"name": "The Blueprint", "fang_cost": 150, "type": "shader", "shader_name": "Blueprint",
			"icon_path": "res://Assets/PNGs/UpgradeIcons/MastersBlueprintIcon.png", "description": "Who moved my T-square?!"
		},
		"The Cove": {
			"name": "The Cove", "fang_cost": 200, "type": "particles", "effect_name": "Cove", 
			"icon_path": "res://Assets/PNGs/UpgradeIcons/GeologicalSurveyIcon.png", "description": "Dark Stormy Night"
		},

	},
	"Avatars": {
		"Default": {"name": "Snake break", "fang_cost": 0, "icon_path": "res://Assets/PNGs/snake_break.png", "description": "Default Avatar"},
		#Class Icons/Avatars
		"Mulligan Icon": {"name": "Mulligan Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/MulliganMunchieIcon.png", "description": "unlock the mulligan class icon as a pfp!"},
		#Upgrade Icons/Avatars
		"3 Card Monty Icon": {"name": "3-Card Monty Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/3CardMontyIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Afterburner Icon": {"name": "Afterburner Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/AfterburnerIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Arcane Flow Icon": {"name": "Arcane Flow", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/ArcaneFlowIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Banana Bounty Icon": {"name": "Banana Bounty Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/BananaBountyIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Border Czar Icon": {"name": "Border Czar Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/BorderCzarIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Burrow Icon": {"name": "Burrow Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/BurrowIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Calculated Risk Icon": {"name": "Calculated Risk Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/CalculatedRiskIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Chain Reaction Icon": {"name": "Chain Reaction Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/ChainReactionIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Chroma Scales Icon": {"name": "Chroma Scales Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/ChromaScalesIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Coin Flip Curious Icon": {"name": "Coin Flip Curious Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/CoinFlipCuriousIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Custom Aftertaste Icon": {"name": "Custom Aftertaste Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/CustomAfterTasteIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Custom Cuisine Icon": {"name": "Custom Cuisine Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/CustomCuisineIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Dazzle Pie Icon": {"name": "Dazzle Pie Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/DazzlePieIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Death Defied Icon": {"name": "Death Defied Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/DeathDefiedIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Diet Slith Icon": {"name": "Diet Slith Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/DietSlithIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Edge Lord Icon": {"name": "Edge Lord Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/EdgeLordIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Elephant Sized Portions Icon": {"name": "Elephant Sized Portions Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/ESPortionsIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Exotic Seeds Icon": {"name": "Exotic Seeds Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/ExoticSeedsIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Expanded Palate Icon": {"name": "Expanded Palate Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/ExpandedPalateIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Fertile Ground Icon": {"name": "Fertile Ground Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/FertileGroundIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Fold Space Icon": {"name": "Fold Space Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/FoldSpaceIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Four Leaf Clover Icon": {"name": "Four Leaf Clover Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/FourLeafCloverIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Fractured Self Icon": {"name": "Fractured Self Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/FracturedSelfIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Fruit Foresight Icon": {"name": "Fruit Foresight Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/FruitForesightIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Garden Weaver Icon": {"name": "Garden Weaver Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/GardenWeaverIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Geode Compass Icon": {"name": "Geode Compass Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/GeodeCompassIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Geode Cracker Icon": {"name": "Geode Cracker Icon", "fang_cost": 50, "icon_path":"res://Assets/PNGs/UpgradeIcons/GeodeCrackerIcon.png", "description": "Get this exclusive upgrade icon as a pfp!" },
		"Geological Survey Icon": {"name": "Geological Survey Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/GeologicalSurveyIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Get Rich Quick Icon": {"name": "Get Rich Quick Icon", "fang_cost": 50, "icon_path":"res://Assets/PNGs/UpgradeIcons/get_rich_quick_icon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Ghost Tail Icon": {"name": "Ghost Tail Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/GhostTailIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Gluttons Greed Icon": {"name": "Glutton's Greed Icon", "fang_cost": 50, "icon_path":"res://Assets/PNGs/UpgradeIcons/GluttonsGreedIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Golden Glaze Icon": {"name": "Golden Glaze Icon", "fang_cost": 50, "icon_path":"res://Assets/PNGs/UpgradeIcons/GoldenGlazeIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Golden Handshake Icon": {"name": "Golden Handshake Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/GoldenHandshakeIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Golden Seed Extract Icon": {"name": "Golden Seed Extract Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/GoldenSeedExtractIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Golden Seeds Icon": {"name": "Golden Seeds Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/GoldenSeedsIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Harvest Forecast Icon": {"name": "Harvest Forecast Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/HarvestForecastIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Heavy Foundation Icon": {"name": "Heavy Foundation Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/HeavyFoundationIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Juice Press Icon": {"name": "Juice Press Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/JuicePressIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Juke N Jive Icon": {"name": "Juke 'N Jive Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/JukeNJiveIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Kinetic Feast Icon": {"name": "Kinetc Feast Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/KineticFeastIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Lasso Larry Icon": {"name": "Lasso Larry Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/LassoLarryIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Last Stand Icon": {"name": "Last Stand Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/LastStandIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Lingering Rush Icon": {"name": "Lingering Rush Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/LingeringRushIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Liquid Assets Icon": {"name": "Liquid Assets Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/LiquidAssetsIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Liquidation Icon": {"name": "Liquidation Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/LiquidationIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Market Crash Icon": {"name": "Market Crash Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/MarketCrashIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Martyrdom Icon": {"name": "Martyrdom Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/MartyrdomIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Masters Blueprint Icon": {"name": "Master's Blueprint Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/MastersBlueprintIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Meditate Icon": {"name": "Meditate Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/MeditateIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Mineral Rich Soil Icon": {"name": "Mineral-Rich Soil Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/MineralRichSoilIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"More Mice Icon": {"name": "More Mice Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/MoreMiceIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Mulligan Munchie Icon": {"name": "Mulligan Munchie Icon","fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/MulliganMunchieIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"New Game S Plus Icon": {"name": "New Game S Plus Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/NewGameSPlusIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Overdrive Icon": {"name": "Overdrive Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/OverdriveIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Passive Income Icon": {"name": "Passive Income Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/PassiveIncomeIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Patient Gardener Icon": {"name": "Patient Gradener Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/PatientGardenerIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Phase Shift Icon": {"name": "Phase Shift Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/PhaseShiftIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Phoenix Dawn Icon": {"name": "Phoenix Dawn Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/PhoenixDawnIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Pocket Garden Icon": {"name": "Pocket Garden Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/PocketGardenIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Pop Rocks Icon": {"name": "Pop Rocks Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/PopRocksIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Principal Pulp Icon": {"name": "Principal Pulp Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/PrincipalPulpIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Pulp Reactor Icon": {"name": "Pulp Reactor Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/PulpReactorIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Rockmuncher Icon": {"name": "Rockmuncher Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/RockmuncherIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Serpents Coffer Icon": {"name": "Serpent's Coffer Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/SerpentsCofferIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Shatter Reality Icon": {"name": "Shatter Reality Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/ShatterRealityIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Slither Sauce Icon": {"name": "Slither Sauce Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/SlitherSauceIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Snake Clicker Icon": {"name": "Snake Clicker Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/SnakeClickerIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Sovereign Trail Icon": {"name": "Sovereign Trail Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/SovereignTrailIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Stones Burden Icon": {"name": "Stones Burden Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/StonesBurdenIcon.png", "description": "Get this exclusive upgrade icon as a pfp!",},
		"Sugar Rush Icon": {"name": "Sugar Rush Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/SugarRushIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Surveyed Land Icon": {"name": "Surveyed Land Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/SurveyedLandIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Synapse Slot Icon": {"name": "Synapse Slot Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/SynapseSlotIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Tectonic Shift Icon": {"name": "Tectonic Shift Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/TectonicShiftIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Tenderizer Icon": {"name": "Tenderizer Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/TenderizerIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"The Cookbook Icon": {"name": "The Cookbook Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/TheCookbookIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"The Satchel Icon": {"name": "The Satchel Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/TheSatchelIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Unstable Metabolism Icon": {"name": "Unstable Metabolism Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/UnstableMetabolismIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Wormhole Icon": {"name": "Wormhole Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/WormholeIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Zenith Icon": {"name": "Zenith Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/ZenithIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		"Zoning Ordinance Icon": {"name": "Zoning Ordinance Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/UpgradeIcons/ZoningOrdinanceIcon.png", "description": "Get this exclusive upgrade icon as a pfp!"},
		#Fruit Avatars
		"OG Fruit Icon": {"name": "OG Fruit Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/snake_fruit_red.png", "description": "Get this exclusive fruit icon as a pfp!"},
		"Golden Fruit Icon": {"name": "Golden Fruit Icon", "fang_cost": 50, "icon_path": "res://Assets/PNGs/golden_fruit_icon.png", "description": "Get this exclusive fruit icon as a pfp!"},
		#Rock Avatars
		#Snake Avatars
		#Misc Avatars
	},
	"Banners": {
		"Default": {
			"fang_cost": 0,
			"name": "Default Banner",
			"icon_path": "res://Assets/PNGs/snake_break.png",
			"description": "The standard issue, reliable and clean.",
			"type": "flat",
			"bg_color": "#000000",
			"border_color": "#FFFFFF"
		},
		"Gilded": {
			"fang_cost": 500,
			"name": "Gilded Banner",
			"icon_path": "res://Assets/Templates/snake_lime.png",
			"description": "A touch of class for the discerning serpent.",
			"type": "flat",
			"bg_color": "#4a4a4a",
			"border_color": "#F5A623" # A rich gold
		},
		"SnakeCoin Casino": {
			"fang_cost": 250, 
			"name": "SnakeCoin Casino Banner", 
			"icon_path": "res://Assets/PNGs/GambleSprites/snake_poker_chip_tails.png",
			"description": "Show off your love of the game. The house always wins.",
			"type": "texture",
			"texture_path": "res://Assets/PNGs/snake_poker_chip_white.png"
		}
	},
	"Frames": {
		"Default": {
			"name": "Default Frame", "fang_cost": 0,"type": "flat", "color": "#282828",
			"icon_path": "res://Assets/PNGs/snake_border.png", "description": "Default Frame"
		},
		"Golden Frame": {
			"name": "Golden Frame", "fang_cost": 75,"type": "flat", "color": "#F5A623",
			"icon_path": "res://Assets/PNGs/snake_border.png", "description": "Golden Frame"
		},
		"Cursed Frame": {
			"name": "Cursed Frame", "fang_cost": 75,"type": "flat", "texture_path": "#FFFFFF",
			"icon_path": "res://Assets/PNGs/snake_border.png", "description": "Cursed Frame"
		},
	}
}

var qol_upgrade_data = {
	"Faster Tickers": {
		"display_name": "Faster Tickers", "fang_cost": [50, 100, 150], "max_level": 3,
		"description": "Increases the scroll speed of the news tickers in the upgrade menu.",
		"icon_path": "res://Assets/PNGs/snake_chart_logo.png"
	},
	"Rock Variety": {
		"display_name": "Rock Variety", "fang_cost": [75, 75, 75], "max_level": 3,
		"description": "Unlocks new cosmetic styles for the rocks in the garden.",
		"icon_path": "res://Assets/PNGs/UpgradeIcons/GeodeCrackerIcon.png"
	},
	"The Randomizer": {
		"display_name": "The Randomizer", "fang_cost": [500], "max_level": 1,
		"description": "Adds a 'Random Run' button to the selection screen.",
		"icon_path": "res://Assets/PNGs/Dice/snake_dice_128_dice_3.png"
	}
}

var lore_unlock_data = {
	"Codex of Feats": {"fang_cost": 100, "icon_path": "res://..."},
	"Ouroboros Cipher 1": {"fang_cost": 1, "icon_path": "res://..."}, #first clue, there is an easter egg
	"Ouroboros Cipher 2": {"fang_cost": 1000, "icon_path": "res://..."}, #new game s+
	"Ouroboros Cipher 3": {"fang_cost": 1000, "icon_path": "res://..."}, #only 3 fruits G1
	"Ouroboros Cipher 4": {"fang_cost": 1000, "icon_path": "res://..."}, #win a coin toss G2
	"Ouroboros Cipher 5": {"fang_cost": 1000, "icon_path": "res://..."}, #use 1 ability G3
	"Ouroboros Cipher 6": {"fang_cost": 1000, "icon_path": "res://..."}, #hold 25 mL juice G4
	"Ouroboros Cipher 7": {"fang_cost": 1000, "icon_path": "res://..."}, #hold 5 mL or less juice G5
	"Ouroboros Cipher 8": {"fang_cost": 1000, "icon_path": "res://..."}, #win dice roll G6
	"Ouroboros Cipher 9": {"fang_cost": 1000, "icon_path": "res://..."}, #no upgrades G7
	"Ouroboros Cipher 10": {"fang_cost": 1000, "icon_path": "res://..."}, #no fruit 60 sec G8
	"Ouroboros Cipher 11": {"fang_cost": 2000, "icon_path": "res://..."}, #super egg exists
	"Ouroboros Cipher 12": {"fang_cost": 2000, "icon_path": "res://..."}, # 4 diff fruits G10
	"Ouroboros Cipher 13": {"fang_cost": 2000, "icon_path": "res://..."}, # JukeNJive + combo 11
	"Tome of the Splice": {"fang_cost": 250, "icon_path": "res://..."}, #special fruits/fruit
	"Tome of the Ledger": {"fang_cost": 250, "icon_path": "res://..."}, #block market
	"Tome of the Atlas": {"fang_cost": 250, "icon_path": "res://..."}, #gardens
	"Tome of the Pantheon": {"fang_cost": 250, "icon_path": "res://..."}, #classes
	"Tome of the Compendium": {"fang_cost": 250, "icon_path": "res://..."}, #pacts
}

var milestone_data = {
	"total_deaths": {
		"display_name": "Fated to Fail",
		"description": "Reach a total number of deaths across all runs.",
		"icon_path": "res://Assets/PNGs/MilestoneIcons/DeathsMilestoneIcon.png",
		"tiers": [
			{"goal": 5, "reward": 100, "key": "deaths_1"},
			{"goal": 25, "reward": 300, "key": "deaths_2"},
			{"goal": 50, "reward": 700, "key": "deaths_3"},
			{"goal": 100, "reward": 1000, "key": "deaths_4"}

		]
	},
	"upgrades_purchased": {
		"display_name": "Juice Fiend",
		"description": "Buy upgrades. Plain and simple.",
		"icon_path": "res://Assets/PNGs/MilestoneIcons/JuiceFiendMilestoneIcon.png",
		"tiers":[
			{"goal": 50, "reward": 100, "key": "upgrades_1"},
			{"goal": 200, "reward": 300, "key": "upgrades_2"},
			{"goal": 1000, "reward": 700, "key": "upgrades_3"},
			{"goal": 2500, "reward": 1000, "key": "upgrades_4"}
		]
	},
	"highest_garden_reached": {
		"display_name": "Explorer",
		"description": "Successfully conquer higher gardens.",
		"icon_path": "res://Assets/PNGs/MilestoneIcons/HighestGardenMilestoneIcon.png",
		"tiers": [
			{"goal": 9, "reward": 300, "key": "garden_9"},
			{"goal": 12, "reward": 700, "key": "garden_12"},
			{"goal": 13, "reward": 2500, "key": "garden_13"}
		]
	},
	"prestiges_completed": {
		"display_name": "Time Looper",
		"description": "Enter New Game S+",
		"icon_path": "res://Assets/PNGs/MilestoneIcons/TimeLooperMilestoneIcon.png",
		"tiers": [
			{"goal": 3, "reward": 250, "key": "prestige_1"},
			{"goal": 5, "reward": 750, "key": "prestige_2"},
			{"goal": 10, "reward": 1000, "key": "prestige_3"},
			{"goal": 25, "reward": 2500, "key": "prestige_4"}
		]
	}
}



func _ready():
	_load_all_upgrades(UPGRADES_DIR)
	_load_all_meta_upgrades(META_UPGRADES_DIR)
	stand_pool.load_all_bundles()
	
func _load_all_upgrades(dir_path: String):
	var dir = DirAccess.open(dir_path)
	if not dir:
		push_error("Could not open upgrades foler: " + dir_path)
		return
	
	dir.list_dir_begin()
	var file_name = dir.get_next()
	while file_name != "":
		if file_name.begins_with("."):
			file_name = dir.get_next()
			continue
		
		var full_path = dir_path.path_join(file_name)
		if dir.current_is_dir():
			_load_all_upgrades(full_path)
		elif file_name.ends_with(".tres") or file_name.ends_with(".tres.remap"):
			var res = load(full_path.trim_suffix(".remap"))
			if res is UpgradeData:
				var key = res.id if res.id != "" else res.display_name
				upgrades[key] = res
		
		file_name = dir.get_next()
		
	dir.list_dir_end()

func _load_all_meta_upgrades(dir_path: String):
	var dir = DirAccess.open(dir_path)
	if not dir:
		push_error("Could not find meta upgrades folder: " + dir_path)
		return
	
	dir.list_dir_begin()
	var file_name = dir.get_next()
	while file_name != "":
		if file_name.begins_with("."):
			file_name = dir.get_next()
			continue
		
		var full_path = dir_path.path_join(file_name)
		if dir.current_is_dir():
			_load_all_meta_upgrades(full_path)
		elif file_name.ends_with(".tres") or file_name.ends_with(".tres.remap"):
			var res = load(full_path.trim_suffix(".remap"))
			if res is MetaUpgradeData and res.enabled:
				var key = res.id if res.id != "" else res.display_name
				meta_upgrades[key] = res
		
		file_name = dir.get_next()
	dir.list_dir_end()


## This function resets all stats that should be fresh for a new garden.
func reset_for_new_garden(): 
	# Crucially, we do NOT reset juice, pulp, or any purchased upgrades.
	
	golden_fruits_eaten_this_garden = 0
	is_zenith_active = false
	current_combo = 0




#----------FUNCTIONS-----------#
func go_to_scene(scene_path):
	get_tree().change_scene_to_file(scene_path)
	





func get_upgrade_rules(upgrade_key: String) -> UpgradeData:
	return upgrades.get(upgrade_key)


func check_prerequisites(upgrade_key: String) -> bool:
	var upgrade = get_upgrade_rules(upgrade_key)
	if not upgrade:
		return false

	for req_key in upgrade.prerequisites:
		var raw_val = upgrade.prerequisites[req_key]


		if typeof(req_key) != TYPE_STRING:
			push_warning("Swapped prerequisite key/value on '%s': %s -> %s" % [upgrade_key, req_key, raw_val])
			continue


		var req_level: int = int(raw_val)
		if get_upgrade_level_from_key(req_key) < req_level:
			return false

	return true

func calculate_upgrade_cost(upgrade_key: String) -> int:
	var current_level := get_upgrade_level_from_key(upgrade_key)
	if upgrade_key in CORE_SCALARS:
		if upgrade_key == "Elephant Sized Portions" and max_esp_level > 0 and current_level >= max_esp_level:
			return 999
		return _apply_cost_modifiers(upgrade_key, 3 * (current_level + 1))

	if upgrade_key in PREMIUM_SCALARS:
		if current_level >= PREMIUM_MAX_LEVEL:
			return 999
		return _apply_cost_modifiers(upgrade_key, 3 * (current_level + 1))

	var upgrade = get_upgrade_rules(upgrade_key)
	if not upgrade or current_level >= upgrade.max_level:
		return 999
	return _apply_cost_modifiers(upgrade_key, upgrade.costs[current_level])

func get_upgrade_level_from_key(upgrade_key: String) -> int:
	match upgrade_key:
		"Elephant Sized Portions": return es_portions_level
		"Mulligan Munchie": return mulligan_purchases
		"Four Leaf Clover": return four_leaf_clover_level
		"Edge Lord": return edge_lord_level
		"3 Card Monty": return 1 if three_card_monty_unlocked else 0
		"Juke N Jive": return 1 if juke_and_jive_unlocked else 0

	if upgrade_key in ability_charges:
		return ability_charges[upgrade_key].total

	var clean_name = upgrade_key.replace("'", "").replace("-", "_").to_snake_case()
	var var_name_level = clean_name + "_level"
	if var_name_level in self:
		return get(var_name_level)

	var var_name_unlocked = clean_name + "_unlocked"
	if var_name_unlocked in self:
		return 1 if get(var_name_unlocked) else 0

	return 0

func apply_esp_level_up():
	if max_esp_level <= 0 or es_portions_level < max_esp_level:
		es_portions_level += 1


func get_total_juice_spent_in_path(path_upgrades: Array) -> int:
	var total_spent = 0
	
	# Loop through every upgrade key in the path we're checking.
	for upgrade_key in path_upgrades:
		var rules = upgrades.get(upgrade_key)
		if not rules: continue

		var current_level = 0
		
		# We now correctly check for each property type.
		
		# Is it a multi-level active ability?
		if upgrade_key in ability_charges:
			current_level = ability_charges[upgrade_key].total
		else:
			# If not, it must be a passive upgrade.
			# We build the snake_case variable name for both _level and _unlocked versions.
			var level_var_name = upgrade_key.to_snake_case().replace("'", "") + "_level"
			var unlocked_var_name = upgrade_key.to_snake_case().replace("'", "") + "_unlocked"

			# Check if the _level variable exists on this script.
			if level_var_name in self:
				current_level = get(level_var_name)
			# Else, check if the _unlocked variable exists.
			elif unlocked_var_name in self:
				if get(unlocked_var_name) == true:
					current_level = 1

		# Now that we have the correct level, add up the costs.
		if current_level > 0:
			for i in range(current_level):
				if i < rules.costs.size():
					total_spent += rules.costs[i]
			
	return total_spent

func start_new_game_s_plus():
	juice = 0
	new_game_s_plus_active = true
	current_garden = 1
	start_game(true)



func start_game(is_prestige_run: bool = false):
	if not is_prestige_run:
		_reset_career_variables()
		reset_zero_to_hero_state()

	_reset_garden_variables()
	var diff_data = difficulty_data.get(chosen_difficulty)
	var class_data_chosen = class_data.get(chosen_class)

	if diff_data:
		current_difficulty_tier = diff_data.tier
		if not is_prestige_run:
			juice += diff_data.start_juice
			max_ability_slots = diff_data.start_slots

		for upgrade_key in diff_data.start_upgrades:
			_apply_starting_upgrade(upgrade_key, diff_data.start_upgrades[upgrade_key])

	# Tier -2 Modifier (+5 max fruits)
	if is_tier_active(-2):
		max_fruits_on_screen += 5

	if class_data_chosen:
		for upgrade_key in class_data_chosen.start_upgrades:
			_apply_starting_upgrade(upgrade_key, class_data_chosen.start_upgrades[upgrade_key])

		for stat_key in class_data_chosen.start_stats:
			match stat_key:
				"extra_lives": extra_lives += class_data_chosen.start_stats[stat_key]
				"max_fruits": max_fruits_on_screen = class_data_chosen.start_stats[stat_key]
				"fruit_reward_multiplier": fruit_reward = roundi(fruit_reward * class_data_chosen.start_stats[stat_key])
				"max_fruits_cap":
					max_fruits_cap = class_data_chosen.start_stats[stat_key]
					max_fruits_on_screen = class_data_chosen.start_stats[stat_key]
				"juice_tax_rate": juice_tax_rate = class_data_chosen.start_stats[stat_key]
				"max_esp_level": max_esp_level = class_data_chosen.start_stats[stat_key]
				"global_juice_cost_multiplier": global_juice_cost_multiplier = class_data_chosen.start_stats[stat_key]
				"speed_multiplier": speed_multiplier_class_mod = class_data_chosen.start_stats[stat_key]
				"obstacle_modifier": obstacle_modifier = class_data_chosen.start_stats[stat_key]
				"disabled_paths": disabled_paths = class_data_chosen.start_stats[stat_key]
				"juice_chance_on_eat": juice_chance_on_eat = class_data_chosen.start_stats[stat_key]
				"geological_survey_multiplies": geological_survey_multiplies = true
				"all_fruits_special": all_fruits_special = true
				"speed_on_loss": speed_on_loss = true
				"speed_increase_on_eat": speed_increase_on_eat = true
				"dynamic_max_fruits": dynamic_max_fruits = true
				"dynamic_fruit_reward": dynamic_fruit_reward = true
				"gambling_disabled": gambling_disabled = true
				"juice_menu_disabled": juice_menu_disabled = true
				"no_stipend": no_stipend = bool(class_data_chosen.start_stats[stat_key])
				"no_interest": no_interest = bool(class_data_chosen.start_stats[stat_key])
				"min_wager_ratio": min_wager_ratio = float(class_data_chosen.start_stats[stat_key])
		
		if not is_prestige_run:
			for starter_bundle: PulpBundleData in class_data_chosen.starting_bundles:
				apply_bundle_immediately(starter_bundle)
	
	new_game_s_plus_active = is_prestige_run
	reset_for_new_garden()

	SceneTransition.transition_to("res://Scenes/main.tscn", "spiral")
	get_tree().paused = false

func _reset_garden_variables():
	print("Resetting stats for new garden.")
	has_died_this_garden = false
	juice_spent_this_garden = 0
	abilities_used_this_garden = 0
	garden_start_time = run_time
	segments_to_restore = 0
	passive_gps = 0.0

	fruits_eaten_this_garden = 0
	golden_fruits_eaten_this_garden = 0
	is_zenith_active = false
	current_combo = 0

	# --- CLASS & DIFFICULTY MODIFIERS ---
	juice_chance_on_eat = 0.0
	obstacle_modifier = 1.0
	geological_survey_multiplies = false
	all_fruits_special = false
	speed_on_loss = false
	speed_increase_on_eat = false
	disabled_paths = []
	speed_multiplier_class_mod = 1.0
	dynamic_max_fruits = false
	dynamic_fruit_reward = false
	global_juice_cost_multiplier = 1.0
	max_esp_level = -1
	gambling_disabled = false
	juice_menu_disabled = false
	juice_tax_rate = 0.0
	max_fruits_cap = -1
	no_stipend = false
	no_interest = false
	min_wager_ratio = 0.0
	# --- EE stuff ---
	highest_combo_this_garden = 0
	garden_11_juke_count = 0
	garden_10_special_fruits_eaten = []

	if not new_game_s_plus_active:
		ascension_steps_completed.clear()
		paradox_engine_active = false
		

func _reset_career_variables():
	juice = 0
	current_garden = 1
	fruit_reward = BASE_FRUIT_REWARD
	max_fruits_on_screen = 1
	golden_fruits_eaten_this_garden = 0
	run_time = 0.0
	total_juice_earned_this_run = 0
	rocks_destroyed_this_run = 0
	upgrades_purchased_this_run = 0
	times_died_this_run = 0
	fruits_eaten_this_run = 0
	fruits_eaten_this_garden = 0
	super_egg_step_10_complete = false
	super_egg_step_11_complete = false
	free_upgrades_unlocked = false
	roll_credits_unlocked = false

	# Premium scalars
	four_leaf_clover_level = 0
	mulligan_purchases = 0
	extra_lives = 0
	extra_lives_are_capped = false
	edge_lord_level = 0

	# Core 4 scalars
	es_portions_level = 0
	more_mice_level = 0
	snake_clicker_level = 0
	chain_reaction_level = 0

	# Remaining passives / keystones / bundles
	unstable_metabolism_unlocked = false


	fruit_foresight_unlocked = false
	geological_survey_unlocked = false
	sovereign_trail_level = 0

	gluttons_greed_unlocked = false
	market_crash_level = 0
	liquidation_unlocked = false
	golden_handshake_level = 0
	golden_goods_level = 0

	golden_seeds_level = 0
	patient_gardener_level = 0
	is_bounty_active = false

	extended_reach_level = 0
	active_gratification_level = 0
	double_lasso_unlocked = false
	lasso_rhythm_unlocked = false
	lasso_rhythm_counter = 0

	fertile_ground_level = 0
	mineral_rich_soil_level = 0
	rockmuncher_unlocked = false
	geode_cracker_unlocked = false
	calculated_risk_unlocked = false
	scales_favor_level = 0

	gold_split_level = 0
	juke_and_jive_unlocked = false
	afterburner_level = 0
	pop_rocks_unlocked = false

	overdrive_level = 0
	lingering_rush_level = 0
	is_zenith_active = false
	current_combo = 0
	combo_is_pure = true
	golden_opportunity_unlocked = false

	phoenix_dawn_unlocked = false
	last_stand_unlocked = false
	death_defied_unlocked = false
	martyrdom_unlocked = false

	zoning_ordinance_level = 0
	border_czar_unlocked = false
	fold_space_unlocked = false
	masters_blueprint_unlocked = false
	shatter_reality_unlocked = false

	ghost_tail_level = 0
	eye_beholder_level = 0
	three_card_monty_unlocked = false
	fractured_self_unlocked = false
	dazzle_pie_unlocked = false
	fast_track_unlocked = false

	coin_flip_curious_unlocked = false
	passive_income_unlocked = false
	correct_bets_this_run = 0

	ability_charges.clear()
	equipped_abilities.clear()
	legendary_items_seen_this_run.clear()

	paradox_engine_active = false
	paradox_engine_is_upgraded = false
	special_fruit_chance_doubled = false
	ascension_steps_completed.clear()

	is_ouroboros_fight_active = false
	ouroboros_phase = 1
	current_trial_key = ""
	trial_failed = false
	trial_haste_fruits_eaten = 0
	trial_patience_fruits_eaten = 0
	trial_illusion_phases = 0
	trial_memory_sequence = []
	trial_memory_progress = 0
	should_spawn_corrupted_ouroboros = false
	juice_spent_per_sub_path.clear()

	reset_pulp_stand_run_state()

func reset_pulp_stand_run_state() -> void:
	claimed_pulp_bundles.clear()
	pulp_bundle_history.clear()
	awakened_sets.clear()
	bets_placed_this_run = 0
	controls_reversed = false
	chroma_scales_enabled = true
	bundle_x_mult = 1.0
	bundle_flat_gps = 0.0
	bundle_percent_gps = 0.0
	bundle_gps_per_rock = 0.0
	bundle_gps_per_death = 0.0
	bundle_flat_fruit_reward = 0
	bundle_percent_fruit_reward = 0.0
	bundle_fruit_per_active_fruit = 0.0
	bundle_fruit_per_rock = 0.0
	bundle_chaos_growth_bonus = 0.0
	bundle_flat_rocks = 0
	bundle_rock_scale_bonus = 0.0
	bundle_rock_retention_mult = 1.0
	bundle_max_combo_bonus = 0
	bundle_max_fruits_bonus = 0
	bundle_extra_claims_per_visit = 0
	# --- Extended Bundle Accumulators ---
	total_juice_spent_this_run = 0
	total_rerolls_this_run = 0
	consecutive_no_spend_visits = 0

	bundle_percent_all_growth = 0.0
	bundle_all_growth_per_rock_destroyed = 0.0
	bundle_all_growth_per_juice_spent = 0.0
	bundle_all_growth_per_reroll = 0.0
	bundle_all_growth_per_bundle = 0.0

	bundle_gps_percent_on_combo = 0.0
	bundle_gps_per_combo_stack = 0.0
	bundle_gps_per_juice = 0.0
	bundle_gps_per_reroll = 0.0
	bundle_gps_percent_per_bet_won = 0.0
	bundle_gps_per_common_bundle = 0.0
	bundle_gps_percent_per_rare_bundle = 0.0
	bundle_gps_per_bundle = 0.0

	bundle_fruit_per_bet_won = 0.0
	bundle_fruit_per_reroll = 0.0
	bundle_fruit_percent_per_eaten = 0.0
	bundle_combo_timer_bonus = 0.0
	bundle_combo_gain_bonus = 0
	bundle_golden_combo_bonus = 0
	bundle_max_fruits_mult = 1.0

	bundle_rock_reduction_per_death = 0.0
	bundle_speed_mult = 1.0

	bundle_stipend_bonus = 0
	bundle_harvest_juice_per_fruit = 0.0
	bundle_harvest_juice_mult = 1.0
	bundle_interest_threshold_reduction = 0
	bundle_interest_cap_bonus = 0
	bundle_free_rerolls = 0
	bundle_extra_bets_per_visit = 0
	bundle_flat_cost_reduction = 0
	bundle_percent_cost_reduction = 0.0
	bundle_juice_per_ability = 0
	bundle_juice_per_death = 0
	bundle_golden_reward_mult = 1.0

	# Unique bundle flags
	auto_renew_unlocked = false
	reservation_unlocked = false
	loaded_die_unlocked = false
	golden_extract_unlocked = false
	free_lunch_unlocked = false
	fasting_unlocked = false
	diamond_dave_unlocked = false
	close_shave_unlocked = false
	multiball_unlocked = false
	applesauce_unlocked = false
	last_stand_gps_unlocked = false
	stone_blood_unlocked = false
	perma_ghost_tail_unlocked = false
	deadeye_unlocked = false
	
	bets_placed_this_run = 0
	bounties_collected_this_run = 0
	golden_fruits_eaten_this_run = 0
	max_combo_gardens_hit = 0
	free_next_roll_charges = 0
	per_garden_upgrade_keys.clear()
	geode_rocks_eaten_this_run = 0
	# Live xMult scalers
	bundle_x_all_per_common = 0.0
	bundle_x_all_per_upgrade = 0.0
	bundle_x_all_per_golden = 0.0
	bundle_x_all_per_snake_clicker = 0.0
	bundle_x_all_per_bounty = 0.0
	bundle_x_all_per_max_combo_garden = 0.0
	bundle_x_all_per_active_fruit = 0.0
	bundle_x_all_per_reroll = 0.0
	bundle_x_all_per_set_touched = 0.0
	bundle_x_all_per_tile_per_sec = 0.0

	# GPS / Fruit / Economy additions
	bundle_x_gps_mult = 1.0
	bundle_gps_per_active_fruit = 0.0
	bundle_gps_x_per_juice = 0.0
	bundle_x_fruit_mult = 1.0
	bundle_fruit_x_per_eaten_garden = 0.0
	bundle_golden_chance_bonus = 0.0
	bundle_clean_clear_bonus = 0
	doubles_stipend_unlocked = false

	# New unique flags
	flywheel_unlocked = false
	capacitor_unlocked = false
	turbocharged_unlocked = false
	natural_talent_unlocked = false
	fruit_per_bet_placed_unlocked = false
	rock_out_payout_unlocked = false
	
	burrow_phase_scaler_unlocked = false
	burrow_phase_uses_this_run = 0
	flywheel_carry_time = 0.0
	
	

func _apply_starting_upgrade(upgrade_key: String, levels_to_add: int):
	print("Applying starting upgrade: %s, Level: %s" % [upgrade_key, levels_to_add])
	
	# Define a list of all possible active abilities.
	var active_abilities = ["Burrow", "Phase Shift", "Banana Bounty", "Zenith", "Tenderizer", "Lasso Larry"]

	for i in range(levels_to_add):
		# Check if the upgrade is an active ability.
		if upgrade_key in active_abilities:
			# If yes, we use our new, powerful helper function.
			purchase_or_upgrade_ability(upgrade_key)
		elif upgrade_key == "Elephant Sized Portions": apply_esp_level_up()
		elif upgrade_key == "Juke N Jive": juke_and_jive_unlocked = true
		elif upgrade_key == "Mulligan Munchie": extra_lives += 1
		else:
			# If it's a passive upgrade, we handle it directly.
			var var_name_level = upgrade_key.replace("'", "").replace("-", "_").to_snake_case() + "_level"
			var var_name_unlocked = upgrade_key.replace("'", "").replace("-", "_").to_snake_case() + "_unlocked"

			if var_name_level in self:
				set(var_name_level, get(var_name_level) + 1)
			elif var_name_unlocked in self:
				set(var_name_unlocked, true)
		
	
func purchase_or_upgrade_ability(ability_key: String):
	if not ability_key in ability_charges:
		equipped_abilities.append(ability_key)
		ability_charges[ability_key] = {"current": 1, "total": 1}
		max_ability_slots = maxi(max_ability_slots, equipped_abilities.size())
	else:
		ability_charges[ability_key].current += 1
		ability_charges[ability_key].total += 1



func is_tier_active(tier_num: int) -> bool:
	if tier_num < 0:
		return current_difficulty_tier <= tier_num
	return current_difficulty_tier >= tier_num



func get_effective_garden_goal(garden_id: int) -> int:
	return garden_data[garden_id]["score_goal"]



func is_larry_class() -> bool:
	return chosen_class == "Larry"

func is_upgrade_unlocked(upgrade_key: String) -> bool:
	return get_upgrade_level_from_key(upgrade_key) > 0

func get_upgrade_max_level(upgrade_key: String) -> int:
	if upgrade_key in CORE_SCALARS:
		if upgrade_key == "Elephant Sized Portions" and max_esp_level > 0:
			return max_esp_level
		return 999
	if upgrade_key in PREMIUM_SCALARS:
		return PREMIUM_MAX_LEVEL
	var upg: UpgradeData = upgrades.get(upgrade_key)
	return upg.max_level if upg else 0

func can_receive_active_ability(ability_key: String) -> bool:
	if ability_key in ability_charges:
		return ability_charges[ability_key].total < get_upgrade_max_level(ability_key)
	return true


func record_pulp_bundle_for_stats_tab(bundle: PulpBundleData) -> void:
	claimed_pulp_bundles[bundle.id] = claimed_pulp_bundles.get(bundle.id, 0) + 1
	pulp_bundle_history.append(bundle)
	pulp_bundle_recorded.emit(bundle)

func add_upgrade_level(upgrade_key: String, delta: int) -> void:
	if delta == 0:
		return
	var max_lvl := get_upgrade_max_level(upgrade_key)

	if upgrade_key in ACTIVE_ABILITIES:
		if delta > 0:
			var current := get_upgrade_level_from_key(upgrade_key)
			var steps := mini(delta, max_lvl - current)
			for i in range(steps):
				purchase_or_upgrade_ability(upgrade_key)
		elif upgrade_key in ability_charges:
			var new_total := maxi(0, ability_charges[upgrade_key].total + delta)
			ability_charges[upgrade_key].total = new_total
			ability_charges[upgrade_key].current = mini(ability_charges[upgrade_key].current, new_total)
		return

	match upgrade_key:
		"Elephant Sized Portions":
			es_portions_level = clampi(es_portions_level + delta, 0, max_lvl)
			return
		"More Mice":
			more_mice_level = clampi(more_mice_level + delta, 0, max_lvl)
			return
		"Snake Clicker":
			snake_clicker_level = clampi(snake_clicker_level + delta, 0, max_lvl)
			return
		"Chain Reaction":
			chain_reaction_level = clampi(chain_reaction_level + delta, 0, max_lvl)
			return
		"Four Leaf Clover":
			four_leaf_clover_level = clampi(four_leaf_clover_level + delta, 0, PREMIUM_MAX_LEVEL)
			return
		"Edge Lord":
			edge_lord_level = clampi(edge_lord_level + delta, 0, PREMIUM_MAX_LEVEL)
			return
		"Mulligan Munchie":
			if delta > 0 and extra_lives_are_capped:
				return
			extra_lives = maxi(0, extra_lives + delta)
			return
		"3 Card Monty":
			three_card_monty_unlocked = delta > 0
			return
		"Juke N Jive":
			juke_and_jive_unlocked = delta > 0
			return

	var clean_name = upgrade_key.replace("'", "").replace("-", "_").to_snake_case()
	var var_name_level = clean_name + "_level"
	var var_name_unlocked = clean_name + "_unlocked"

	if var_name_level in self:
		set(var_name_level, clampi(get(var_name_level) + delta, 0, max_lvl))
	elif var_name_unlocked in self:
		set(var_name_unlocked, delta > 0)
	else:
		push_warning("GameManager: Unknown upgrade key '%s'" % upgrade_key)

func unlock_upgrade(upgrade_key: String) -> void:
	if not is_upgrade_unlocked(upgrade_key):
		add_upgrade_level(upgrade_key, 1)

func max_out_upgrade(upgrade_key: String) -> void:
	var max_lvl := get_upgrade_max_level(upgrade_key)
	var current := get_upgrade_level_from_key(upgrade_key)
	if max_lvl > current:
		add_upgrade_level(upgrade_key, max_lvl - current)

func modify_ability_slots(delta: int) -> void:
	max_ability_slots = maxi(0, max_ability_slots + delta)
	ability_slots_changed.emit(max_ability_slots)

func add_juice(amount: int) -> void:
	juice += amount
	if amount > 0:
		total_juice_earned_this_run += amount
	juice_changed.emit(juice)

func spend_juice(amount: int) -> bool:
	if amount <= 0:
		return true
	if juice < amount:
		return false
	juice -= amount
	total_juice_spent_this_run += amount
	juice_changed.emit(juice)
	return true

func travel_back_one_garden_immediately() -> void:
	go_back_garden_requested.emit()

func apply_reverse_controls() -> void:
	controls_reversed = true


func set_selected_difficulty_tier(tier: int) -> void:
	current_difficulty_tier = clampi(tier, MIN_DIFFICULTY_TIER, MAX_DIFFICULTY_TIER)
	chosen_difficulty = get_difficulty_key_for_tier(current_difficulty_tier)

func apply_bundle_modifiers(bundle: PulpBundleData) -> void:
	# ALL growth
	if bundle.x_all_growth_mult != 1.0:
		bundle_x_mult *= bundle.x_all_growth_mult
	bundle_percent_all_growth += bundle.percent_all_growth_bonus
	bundle_all_growth_per_rock_destroyed += bundle.all_growth_per_rock_destroyed
	bundle_all_growth_per_juice_spent += bundle.all_growth_per_juice_spent
	bundle_x_all_per_common += bundle.x_all_per_common_bundle
	bundle_x_all_per_upgrade += bundle.x_all_per_upgrade_bought
	bundle_x_all_per_golden += bundle.x_all_per_golden_eaten
	bundle_x_all_per_snake_clicker += bundle.x_all_per_snake_clicker
	bundle_x_all_per_bounty += bundle.x_all_per_bounty
	bundle_x_all_per_max_combo_garden += bundle.x_all_per_max_combo_garden
	bundle_x_all_per_active_fruit += bundle.x_all_per_active_fruit
	bundle_x_all_per_reroll += bundle.x_all_per_reroll
	bundle_x_all_per_set_touched += bundle.x_all_per_set_touched
	bundle_x_all_per_tile_per_sec += bundle.x_all_per_tile_per_sec

	# Passive GPS
	bundle_flat_gps += bundle.flat_gps_bonus
	bundle_percent_gps += bundle.percent_gps_bonus
	if bundle.x_gps_mult != 1.0:
		bundle_x_gps_mult *= bundle.x_gps_mult
	bundle_gps_per_rock += bundle.gps_per_rock_bonus
	bundle_gps_per_active_fruit += bundle.gps_per_active_fruit
	bundle_gps_per_reroll += bundle.gps_per_reroll
	bundle_gps_percent_per_bet_won += bundle.gps_percent_per_bet_won
	bundle_gps_x_per_juice += bundle.gps_x_per_juice_held

	# Fruit, Gold & Combo
	bundle_flat_fruit_reward += bundle.flat_fruit_reward_bonus
	bundle_percent_fruit_reward += bundle.percent_fruit_reward_bonus
	if bundle.x_fruit_reward_mult != 1.0:
		bundle_x_fruit_mult *= bundle.x_fruit_reward_mult
	bundle_fruit_x_per_eaten_garden += bundle.fruit_x_per_eaten_garden
	bundle_fruit_per_active_fruit += bundle.fruit_reward_per_active_fruit
	bundle_fruit_per_rock += bundle.fruit_reward_per_rock
	bundle_fruit_per_bet_won += bundle.fruit_reward_per_bet_won
	bundle_fruit_per_reroll += bundle.fruit_reward_per_reroll
	bundle_max_combo_bonus += bundle.max_combo_bonus
	bundle_combo_timer_bonus += bundle.combo_timer_bonus_sec
	bundle_combo_gain_bonus += bundle.combo_gain_per_fruit_bonus
	bundle_golden_combo_bonus += bundle.golden_combo_bonus
	bundle_golden_chance_bonus += bundle.golden_chance_bonus
	bundle_golden_reward_mult += bundle.golden_fruit_reward_mult_bonus
	bundle_max_fruits_bonus += bundle.max_fruits_bonus
	if bundle.max_fruits_multiplier != 1.0:
		bundle_max_fruits_mult *= bundle.max_fruits_multiplier
	bundle_extra_claims_per_visit += bundle.extra_claims_per_visit
	# Rocks & Speed
	bundle_flat_rocks += bundle.flat_rock_bonus
	bundle_rock_scale_bonus += bundle.rock_scale_bonus
	if bundle.rock_removal_percent > 0.0:
		bundle_rock_retention_mult *= clampf(1.0 - bundle.rock_removal_percent, 0.0, 1.0)
	if bundle.speed_multiplier_bonus != 1.0:
		bundle_speed_mult *= bundle.speed_multiplier_bonus

	# Economy & Shop
	bundle_stipend_bonus += bundle.stipend_per_garden_bonus
	if bundle.doubles_stipend:
		doubles_stipend_unlocked = true
	bundle_harvest_juice_per_fruit += bundle.harvest_juice_per_fruit_bonus
	bundle_clean_clear_bonus += bundle.clean_clear_juice_bonus
	bundle_interest_threshold_reduction = mini(4, bundle_interest_threshold_reduction + bundle.interest_threshold_reduction)
	bundle_interest_cap_bonus = mini(25, bundle_interest_cap_bonus + bundle.interest_cap_bonus)
	bundle_free_rerolls += bundle.free_rerolls_bonus
	bundle_extra_bets_per_visit += bundle.extra_bets_per_visit
	bundle_flat_cost_reduction += bundle.flat_cost_reduction
	bundle_juice_per_death += bundle.juice_per_death

	# Flags & per-garden grants
	if bundle.per_garden_upgrade_key != "":
		per_garden_upgrade_keys.append(bundle.per_garden_upgrade_key)
	if bundle.grants_double_lasso: double_lasso_unlocked = true
	if bundle.grants_free_next_roll: free_next_roll_charges += 1
	if bundle.grants_auto_renew: auto_renew_unlocked = true
	if bundle.grants_reservation: reservation_unlocked = true
	if bundle.grants_loaded_die: loaded_die_unlocked = true
	if bundle.grants_golden_extract: golden_extract_unlocked = true
	if bundle.grants_free_lunch: free_lunch_unlocked = true
	if bundle.grants_fasting: fasting_unlocked = true
	if bundle.grants_diamond_dave: diamond_dave_unlocked = true
	if bundle.grants_close_shave: close_shave_unlocked = true
	if bundle.grants_multiball: multiball_unlocked = true
	if bundle.grants_last_stand_gps: last_stand_gps_unlocked = true
	if bundle.grants_stone_blood: stone_blood_unlocked = true
	if bundle.grants_flywheel: flywheel_unlocked = true
	if bundle.grants_capacitor: capacitor_unlocked = true
	if bundle.grants_turbocharged: turbocharged_unlocked = true
	if bundle.grants_natural_talent: natural_talent_unlocked = true
	if bundle.grants_fruit_per_bet_placed: fruit_per_bet_placed_unlocked = true
	if bundle.grants_rock_out_payout: rock_out_payout_unlocked = true
	if bundle.grants_burrow_phase_scaler: burrow_phase_scaler_unlocked = true
	if bundle.grants_deadeye: deadeye_unlocked = true


func get_highest_claimed_stage_for_branch(branch: int) -> int:
	if branch == PulpBundleData.BundleBranch.NONE:
		return -1
	var highest_stage: int = -1
	for claimed in pulp_bundle_history:
		if claimed.branch == branch and claimed.evolution_stage > highest_stage:
			highest_stage = claimed.evolution_stage
	return highest_stage

func is_bundle_eligible(bundle: PulpBundleData) -> bool:
	if bundle.max_claims_per_run > 0:
		if claimed_pulp_bundles.get(bundle.id, 0) >= bundle.max_claims_per_run:
			return false
	return true


func get_fibonacci_cost(level_index: int) -> int:
	var a: int = 1
	var b: int = 1
	for i in range(level_index):
		var next_val: int = a + b
		a = b
		b = next_val
	return a

func get_squared_scalar(level: int, starts_at_one: bool = true) -> int:
	var n: int = level + (1 if starts_at_one else 0)
	return n * n



func get_difficulty_key_for_tier(tier: int) -> String:
	for key in difficulty_data:
		var data: DifficultyData = difficulty_data[key]
		if data and data.tier == tier:
			return key
	return "Tier 0"

func get_difficulty_for_tier(tier: int) -> DifficultyData:
	var key := get_difficulty_key_for_tier(tier)
	return difficulty_data.get(key)

func get_highest_tier_beaten(class_key: String) -> int:
	var progress: Dictionary = SaveManager.save_data.get("class_highest_tier_beaten", {})
	return int(progress.get(class_key, -1))

func get_max_unlocked_tier(class_key: String) -> int:
	var highest_beaten := get_highest_tier_beaten(class_key)
	return clampi(highest_beaten + 1, 0, MAX_DIFFICULTY_TIER)

func get_base_fruit_reward() -> int:
	# 5, 8, 14, 23, 35, 50, 68, 89...
	return fruit_reward + (3 * get_triangular_scalar(es_portions_level, false)) + bundle_flat_fruit_reward

func get_base_max_fruits() -> int:
	# 1, 2, 4, 7, 11, 16, 22, 29...
	var raw := float(get_triangular_scalar(more_mice_level, true) + (max_fruits_on_screen - 1) + bundle_max_fruits_bonus)
	var total := maxi(1, roundi(raw * bundle_max_fruits_mult))
	return mini(total, max_fruits_cap) if max_fruits_cap > 0 else total

func get_base_max_combo() -> int:
	var base := get_triangular_scalar(chain_reaction_level, true) + bundle_max_combo_bonus
	if reservation_unlocked or is_set_awakened(PulpBundleData.BundleBranch.BANKROLL):
		base = maxi(base, juice)
	return maxi(1, base)

func get_base_passive_gps() -> float:
	# 0, 1, 3, 6, 10, 15, 21, 28...
	return float(get_triangular_scalar(snake_clicker_level, false))

## Mulligan / Death Defied: +100% to ALL growth (fruits + GPS) per death this run
func get_death_defied_growth_multiplier() -> float:
	if not death_defied_unlocked:
		return 1.0
	return 1.0 + (0.50 * float(times_died_this_run))

## Four Leaf Clover now boosts both bundle rarity AND Snake Eyes Heads chance (50% -> 64% at L7)
func get_heads_chance() -> float:
	return clampf(0.50 + (0.02 * four_leaf_clover_level), 0.50, 0.64)



## T6: Commons appear more often (read by PulpStandPool)
func get_common_tier_weight_multiplier() -> float:
	return 2.0 if is_tier_active(6) else 1.0

func get_claimed_tier_count(target_tier: int) -> int:
	var total := 0
	for b: PulpBundleData in pulp_bundle_history:
		if b.tier == target_tier:
			total += 1
	return total


func _apply_cost_modifiers(upgrade_key: String, base_cost: int) -> int:
	var discount_mult := global_juice_cost_multiplier * (1.0 - bundle_percent_cost_reduction)
	var final_cost: int = roundi(base_cost * discount_mult)
	final_cost -= bundle_flat_cost_reduction

	if three_card_monty_unlocked and upgrade_key != "3 Card Monty":
		final_cost -= 1
	if market_crash_level > 0 and upgrade_key != "Market Crash":
		final_cost -= market_crash_level

	return maxi(1, final_cost)

func apply_bundle_immediately(bundle: PulpBundleData) -> void:
	if bundle == null:
		return
	record_pulp_bundle_for_stats_tab(bundle)
	apply_bundle_modifiers(bundle)

	for upg_key in bundle.upgrade_deltas:
		if upg_key in ACTIVE_ABILITIES and max_ability_slots <= 0:
			modify_ability_slots(1)
		add_upgrade_level(upg_key, bundle.upgrade_deltas[upg_key])
	for upg_key in bundle.unlocks:
		unlock_upgrade(upg_key)
	for upg_key in bundle.max_out_upgrades:
		max_out_upgrade(upg_key)
	if bundle.ability_slot_delta != 0:
		modify_ability_slots(bundle.ability_slot_delta)

	# Direct Juice payouts (Annuity +5, XXL +50, L Juice Box garden * 5)
	if bundle.flat_juice_grant != 0:
		add_juice(bundle.flat_juice_grant)
	if bundle.juice_per_garden_mult > 0:
		add_juice(maxi(5, current_garden * bundle.juice_per_garden_mult))

	match bundle.special_effect:
		PulpBundleData.SpecialEffect.GO_BACK_GARDEN:
			travel_back_one_garden_immediately()
		PulpBundleData.SpecialEffect.DOUBLE_JUICE_CAPPED:
			add_juice(mini(juice, 50))
		PulpBundleData.SpecialEffect.REVERSE_CONTROLS:
			apply_reverse_controls()
		PulpBundleData.SpecialEffect.DISABLE_CHROMA_SCALES:
			chroma_scales_enabled = false
		PulpBundleData.SpecialEffect.ADD_ALL_CORE_SCALARS:
			for core_key in CORE_SCALARS:
				add_upgrade_level(core_key, bundle.all_scalars_delta)


	check_set_awakening(bundle.branch)


func is_set_awakened(branch: int) -> bool:
	return awakened_sets.get(branch, false)



func get_distinct_sets_touched() -> int:
	var seen: Dictionary = {}
	for b: PulpBundleData in pulp_bundle_history:
		if b.branch != PulpBundleData.BundleBranch.NONE:
			seen[b.branch] = true
	return seen.size()

func get_golden_fruit_chance(rock_count: int = 0) -> float:
	if all_fruits_special:
		return 1.0
	var total_chance: float = 0.05 + bundle_golden_chance_bonus
	var gs_rules = get_upgrade_rules("Golden Seeds") as UpgradeData
	total_chance += gs_rules.get_value_at_level(golden_seeds_level, 0.0) if gs_rules else 0.0
	if scales_favor_level > 0 and rock_count > 0:
		var sf_rules = get_upgrade_rules("Scale's Favor")
		total_chance += rock_count * sf_rules.get_value_at_level(scales_favor_level)
	if special_fruit_chance_doubled:
		total_chance *= 2.0
	return clampf(total_chance, 0.0, 1.0)



func get_all_growth_multiplier(active_fruits: int = 0, tiles_per_sec: float = 0.0) -> float:
	# Bucket 1: Additive % ALL
	var pct: float = bundle_percent_all_growth
	pct += rocks_destroyed_this_run * bundle_all_growth_per_rock_destroyed
	pct += total_juice_spent_this_run * bundle_all_growth_per_juice_spent
	if is_set_awakened(PulpBundleData.BundleBranch.HIGH_ROLLER):
		pct += correct_bets_this_run * 0.25
	var mult: float = maxf(0.1, 1.0 + pct)

	# Bucket 2: Shared Live-Scaler Pool
	var scaling_x: float = 1.0
	scaling_x += get_claimed_tier_count(PulpBundleData.Tier.COMMON) * bundle_x_all_per_common
	scaling_x += upgrades_purchased_this_run * bundle_x_all_per_upgrade
	scaling_x += golden_fruits_eaten_this_run * bundle_x_all_per_golden
	scaling_x += snake_clicker_level * bundle_x_all_per_snake_clicker
	scaling_x += bounties_collected_this_run * bundle_x_all_per_bounty
	scaling_x += max_combo_gardens_hit * bundle_x_all_per_max_combo_garden
	scaling_x += active_fruits * bundle_x_all_per_active_fruit
	scaling_x += total_rerolls_this_run * bundle_x_all_per_reroll
	scaling_x += get_distinct_sets_touched() * bundle_x_all_per_set_touched
	if tiles_per_sec > 0.0:
		scaling_x += tiles_per_sec * bundle_x_all_per_tile_per_sec
	if burrow_phase_scaler_unlocked:
		scaling_x += burrow_phase_uses_this_run * 0.15
	if is_set_awakened(PulpBundleData.BundleBranch.QUARRY):
		scaling_x += geode_rocks_eaten_this_run * 0.20
	if is_set_awakened(PulpBundleData.BundleBranch.HAZARD_PAY):
		scaling_x += rocks_destroyed_this_run * 0.10
	mult *= scaling_x

	# Bucket 3: True Multiplicative Capstones & Set Awakenings
	mult *= bundle_x_mult
	mult *= get_death_defied_growth_multiplier()
	if is_set_awakened(PulpBundleData.BundleBranch.INSURANCE) and has_died_this_garden:
		mult *= 2.0
	if is_set_awakened(PulpBundleData.BundleBranch.TEMPO) and current_combo >= 10:
		mult *= pow(1.25, floori(current_combo / 10.0))
	if consecutive_no_spend_visits > 0:
		if is_set_awakened(PulpBundleData.BundleBranch.HODL) or diamond_dave_unlocked:
			mult *= pow(2.0, consecutive_no_spend_visits)
		elif fasting_unlocked:
			mult *= 2.0

	return mult


func get_owned_piece_count_for_branch(branch: int) -> int:
	if branch == PulpBundleData.BundleBranch.NONE:
		return 0
	var distinct_pieces: Dictionary = {}
	for b: PulpBundleData in pulp_bundle_history:
		if b.branch == branch:
			distinct_pieces[b.id] = true
	return distinct_pieces.size()


func check_set_awakening(branch: int) -> void:
	if branch == PulpBundleData.BundleBranch.NONE or awakened_sets.has(branch):
		return
	var info: Dictionary = SET_AWAKENING_INFO.get(branch, {})
	var req_count: int = int(info.get("required", 3))
	if get_owned_piece_count_for_branch(branch) >= req_count:
		awakened_sets[branch] = true
		set_awakened.emit(branch, info.get("title", "SET AWAKENED!"), info.get("desc", ""))




func get_claims_per_visit() -> int:
	return 1 + bundle_extra_claims_per_visit

func get_free_rerolls_per_visit() -> int:
	var free_rolls: int = (2 if is_larry_class() else 1) + bundle_free_rerolls
	if is_tier_active(3):
		free_rolls -= 1
	return maxi(0, free_rolls)



func get_score_breakdown(active_fruits: int = 0, rock_count: int = 0, tiles_per_sec: float = 4.0, garden_elapsed: float = 0.0, visited_quadrants: int = 1) -> Dictionary:
	# --- 1. Base Fruit & Fruit Mult ---
	var base_fruit_core: float = float(get_base_fruit_reward())
	var fruit_lines: Array[String] = []
	fruit_lines.append("Core Base (ESP L%d + Flat): %.1f" % [es_portions_level, base_fruit_core])
	var dyn_fruit: float = base_fruit_core
	if dynamic_fruit_reward:
		var v := floorf(juice / 5.0)
		dyn_fruit += v
		fruit_lines.append("Class Dynamic (Juice/5): +%.0f" % v)
	if bundle_fruit_per_bet_won > 0.0:
		var v = correct_bets_this_run * bundle_fruit_per_bet_won
		dyn_fruit += v
		fruit_lines.append("House Money (%d wins): +%.1f" % [correct_bets_this_run, v])
	if bundle_fruit_per_reroll > 0.0:
		var v := total_rerolls_this_run * bundle_fruit_per_reroll
		dyn_fruit += v
		fruit_lines.append("Window Shopper (%d rolls): +%.1f" % [total_rerolls_this_run, v])
	if bundle_fruit_per_active_fruit > 0.0:
		var v := active_fruits * bundle_fruit_per_active_fruit
		dyn_fruit += v
		fruit_lines.append("Per Active Fruit (%d): +%.1f" % [active_fruits, v])
	if bundle_fruit_per_rock > 0.0:
		var v := rock_count * bundle_fruit_per_rock
		dyn_fruit += v
		fruit_lines.append("Per Rock (%d): +%.1f" % [rock_count, v])
	
	

	var fruit_pct_mult: float = 1.0 + bundle_percent_fruit_reward + (fruits_eaten_this_run * bundle_fruit_percent_per_eaten)
	var fruit_x: float = bundle_x_fruit_mult + (fruits_eaten_this_garden * bundle_fruit_x_per_eaten_garden)
	
	if is_set_awakened(PulpBundleData.BundleBranch.RED_SHIFT): 
		fruit_x *= pow(1.05, fruits_eaten_this_garden)
	
	
	var eff_fruit: int = maxi(1, roundi(dyn_fruit * fruit_pct_mult * fruit_x))
	if fruit_pct_mult != 1.0:
		fruit_lines.append("Fruit %% Mult: x%.2f" % fruit_pct_mult)
	# --- 2. Base GPS & GPS Mult ---
	var gps_lines: Array[String] = []
	var base_gps: float = get_base_passive_gps() + bundle_flat_gps
	gps_lines.append("Snake Clicker L%d + Flat: %.1f" % [snake_clicker_level, base_gps])
	var raw_gps := base_gps
	if bundle_gps_per_rock > 0.0:
		var v := rock_count * bundle_gps_per_rock
		raw_gps += v
		gps_lines.append("Earthbender (%d rocks): +%.1f" % [rock_count, v])
	if bundle_gps_per_active_fruit > 0.0:
		var v := active_fruits * bundle_gps_per_active_fruit
		raw_gps += v
		gps_lines.append("Pension (%d fruits): +%.1f" % [active_fruits, v])
	if is_set_awakened(PulpBundleData.BundleBranch.WINDOW_SHOPPER) and total_rerolls_this_run > 0:
		var v := total_rerolls_this_run * 2.5
		raw_gps += v
		gps_lines.append("VIP Shopper (%d rolls): +%.1f" % [total_rerolls_this_run, v])

	var gps_mult: float = maxf(0.1, 1.0 + bundle_percent_gps + (correct_bets_this_run * bundle_gps_percent_per_bet_won))
	gps_mult *= bundle_x_gps_mult
	if bundle_gps_x_per_juice > 0.0:
		var m := 1.0 + (juice * bundle_gps_x_per_juice)
		gps_mult *= m
		gps_lines.append("Annuity (%d L): x%.2f" % [juice, m])
	if flywheel_unlocked:
		var fw_time := garden_elapsed + flywheel_carry_time
		var m := pow(1.03, fw_time)
		gps_mult *= m
		gps_lines.append("Flywheel (%.0fs): x%.2f" % [garden_elapsed, m])
	if turbocharged_unlocked and current_combo > 1:
		gps_mult *= float(current_combo)
		gps_lines.append("Turbocharged: x%d" % current_combo)
	if last_stand_gps_unlocked and extra_lives == 0:
		gps_mult *= 2.0
		gps_lines.append("Last Stand: x2.00")

	# --- 3. ALL Growth Buckets ---
	var add_lines: Array[String] = []
	var add_pct: float = bundle_percent_all_growth
	if bundle_percent_all_growth != 0.0:
		add_lines.append("Flat %% ALL: +%d%%" % roundi(bundle_percent_all_growth * 100.0))
	if bundle_all_growth_per_rock_destroyed > 0.0:
		var v := rocks_destroyed_this_run * bundle_all_growth_per_rock_destroyed
		add_pct += v
		add_lines.append("No Brainer (%d rocks): +%d%%" % [rocks_destroyed_this_run, roundi(v * 100.0)])
	if bundle_all_growth_per_juice_spent > 0.0:
		var v := total_juice_spent_this_run * bundle_all_growth_per_juice_spent
		add_pct += v
		add_lines.append("Snowballin' (%d L spent): +%d%%" % [total_juice_spent_this_run, roundi(v * 100.0)])
	if is_set_awakened(PulpBundleData.BundleBranch.HIGH_ROLLER) and correct_bets_this_run > 0:
		var hr_bonus = correct_bets_this_run * 0.25
		add_pct += hr_bonus
		add_lines.append("High Roller Awakened (%d wins): +%d%%" % [correct_bets_this_run, roundi(hr_bonus * 100.0)])
	
	
	var bucket1: float = maxf(0.1, 1.0 + add_pct)

	var scaler_lines: Array[String] = []
	var scaling_x: float = 1.0
	var scaler_entries := [
		["Cure All (%d Commons)" % get_claimed_tier_count(PulpBundleData.Tier.COMMON), get_claimed_tier_count(PulpBundleData.Tier.COMMON) * bundle_x_all_per_common, bundle_x_all_per_common],
		["Butter Spread (%d Upgr)" % upgrades_purchased_this_run, upgrades_purchased_this_run * bundle_x_all_per_upgrade, bundle_x_all_per_upgrade],
		["Supply Influx (%d Golds)" % golden_fruits_eaten_this_run, golden_fruits_eaten_this_run * bundle_x_all_per_golden, bundle_x_all_per_golden],
		["Auto-Pilot (SClick L%d)" % snake_clicker_level, snake_clicker_level * bundle_x_all_per_snake_clicker, bundle_x_all_per_snake_clicker],
		["Banana Bounty (%d Hits)" % bounties_collected_this_run, bounties_collected_this_run * bundle_x_all_per_bounty, bundle_x_all_per_bounty],
		["Lingering Rush (%d MaxC)" % max_combo_gardens_hit, max_combo_gardens_hit * bundle_x_all_per_max_combo_garden, bundle_x_all_per_max_combo_garden],
		["Interesting (%d Fruits)" % active_fruits, active_fruits * bundle_x_all_per_active_fruit, bundle_x_all_per_active_fruit],
		["Impulsivity (%d Rolls)" % total_rerolls_this_run, total_rerolls_this_run * bundle_x_all_per_reroll, bundle_x_all_per_reroll],
		["Larry Special (%d Sets)" % get_distinct_sets_touched(), get_distinct_sets_touched() * bundle_x_all_per_set_touched, bundle_x_all_per_set_touched],
		["Plan B (%.1f t/s)" % tiles_per_sec, tiles_per_sec * bundle_x_all_per_tile_per_sec, bundle_x_all_per_tile_per_sec],
	]
	for entry in scaler_entries:
		if float(entry[2]) > 0.0:
			var bonus: float = float(entry[1])
			scaling_x += bonus
			scaler_lines.append("%s: +%.2fx" % [entry[0], bonus])
	
	if is_set_awakened(PulpBundleData.BundleBranch.QUARRY):
		var geode_bonus = geode_rocks_eaten_this_run * 0.2
		scaling_x += geode_bonus
		scaler_lines.append("Quarry Awakening (%d rocks gone): +%.2fx" % [geode_rocks_eaten_this_run, geode_bonus])
	if burrow_phase_scaler_unlocked:
		var bp_bonus := burrow_phase_uses_this_run * 0.15
		scaling_x += bp_bonus
		scaler_lines.append("Phantom Coil (%d uses): +%.2fx" % [burrow_phase_uses_this_run, bp_bonus])
	if is_set_awakened(PulpBundleData.BundleBranch.HAZARD_PAY):
		var hp_bonus := rocks_destroyed_this_run * 0.10
		scaling_x += hp_bonus
		scaler_lines.append("Hazard Pay (%d rocks): +%.2fx" % [rocks_destroyed_this_run, hp_bonus])
	
	
	var cap_lines: Array[String] = []
	var cap_mult: float = bundle_x_mult
	if bundle_x_mult != 1.0:
		cap_lines.append("Static xMult: x%.2f" % bundle_x_mult)
	var dd_mult := get_death_defied_growth_multiplier()
	if dd_mult != 1.0:
		cap_mult *= dd_mult
		cap_lines.append("Death Defied (%d deaths): x%.1f" % [times_died_this_run, dd_mult])
	if consecutive_no_spend_visits > 0:
		if is_set_awakened(PulpBundleData.BundleBranch.HODL):
			var m := pow(2.0, consecutive_no_spend_visits)
			cap_mult *= m
			cap_lines.append("Diamond Dave (%d stops): x%.0f" % [consecutive_no_spend_visits, m])
		elif fasting_unlocked:
			cap_mult *= 2.0
			cap_lines.append("Fasting: x2.00")
		
	if shatter_reality_unlocked and visited_quadrants > 1:
		var m := 1.0 + (0.5 * (visited_quadrants - 1))
		cap_mult *= m
		cap_lines.append("Shatter Reality (%d quads): x%.2f" % [visited_quadrants, m])
	
	
	if is_set_awakened(PulpBundleData.BundleBranch.INSURANCE) and has_died_this_garden:
		cap_mult *= 2.0
		cap_lines.append(("Insurance Awakening: x2.00"))
	if is_set_awakened(PulpBundleData.BundleBranch.TEMPO) and current_combo >= 10:
		var m := pow(1.25, floori(current_combo / 10.0))
		cap_mult *= m
		cap_lines.append("Tempo Awakening (x%d combo): x%.2f" % [current_combo, m])


	
	var total_all_mult: float = bucket1 * scaling_x * cap_mult
	var eff_gps: float = maxf(0.0, raw_gps * gps_mult * total_all_mult)

	return {
		"eff_fruit": eff_fruit,
		"max_combo": get_base_max_combo(),
		"max_bite": roundi(eff_fruit * get_base_max_combo() * total_all_mult),
		"eff_gps": eff_gps,
		"raw_gps": raw_gps,
		"gps_mult": gps_mult,
		"bucket1": bucket1,
		"scaling_x": scaling_x,
		"cap_mult": cap_mult,
		"total_all_mult": total_all_mult,
		"gold_chance": get_golden_fruit_chance(rock_count) * 100.0,
		"stipend": get_garden_stipend(current_garden),
		"interest_cap": (5 + bundle_interest_cap_bonus) * (2 if is_set_awakened(PulpBundleData.BundleBranch.BANKROLL) else 1),
		"interest_threshold": maxi(1, 5 - bundle_interest_threshold_reduction),
		"fruit_lines": fruit_lines,
		"gps_lines": gps_lines,
		"add_lines": add_lines,
		"scaler_lines": scaler_lines,
		"cap_lines": cap_lines,
	}

func get_triangular_scalar(level: int, starts_at_one: bool = true) -> int:
	var tri: int = (level * (level + 1)) / 2 # 0, 1, 3, 6, 10, 15, 21, 28...
	return (1 + tri) if starts_at_one else tri

func get_scalar_impact_preview(upgrade_key: String) -> String:
	var lvl: int = get_upgrade_level_from_key(upgrade_key)
	var max_lvl: int = get_upgrade_max_level(upgrade_key)
	if lvl >= max_lvl:
		return "MAXED"

	var all_mult: float = get_all_growth_multiplier()
	match upgrade_key:
		"Elephant Sized Portions":
			var cur: int = get_base_fruit_reward()
			var nxt: int = fruit_reward + (3 * get_triangular_scalar(lvl + 1, false)) + bundle_flat_fruit_reward
			return "Base Fruit: %d -> %d  (+%d)" % [cur, nxt, nxt - cur]
		"More Mice":
			var cur: int = get_base_max_fruits()
			var nxt_raw: float = float(get_triangular_scalar(lvl + 1, true) + (max_fruits_on_screen - 1) + bundle_max_fruits_bonus)
			var nxt: int = maxi(1, roundi(nxt_raw * bundle_max_fruits_mult))
			if max_fruits_cap > 0: nxt = mini(nxt, max_fruits_cap)
			return "Max Fruits: %d -> %d" % [cur, nxt]
		"Chain Reaction":
			var cur: int = get_base_max_combo()
			var nxt: int = get_triangular_scalar(lvl + 1, true) + bundle_max_combo_bonus
			if reservation_unlocked: nxt = maxi(nxt, juice)
			return "Max Combo: x%d -> x%d" % [cur, nxt]
		"Snake Clicker":
			var cur: float = get_base_passive_gps()
			var nxt: float = float(get_triangular_scalar(lvl + 1, false))
			return "Base GPS: %.0f -> %.0f  (Eff: %.1f -> %.1f/s)" % [cur, nxt, cur * all_mult, nxt * all_mult]
		"Four Leaf Clover":
			var cur_l: float = (4.5 + 2.0 * lvl) / (maxf(15.0, 66.0 - 5.0 * lvl) + (29.5 + 3.0 * lvl) + (4.5 + 2.0 * lvl)) * 100.0
			var nxt_l: float = (4.5 + 2.0 * (lvl + 1)) / (maxf(15.0, 66.0 - 5.0 * (lvl + 1)) + (29.5 + 3.0 * (lvl + 1)) + (4.5 + 2.0 * (lvl + 1))) * 100.0
			return "Leg Odds: %.1f%% -> %.1f%%  |  Heads: %d%% -> %d%%" % [cur_l, nxt_l, 50 + lvl * 2, 50 + (lvl + 1) * 2]
		"Edge Lord":
			var rules := get_upgrade_rules("Edge Lord") as GridSizeUpgradeData
			if rules:
				var c_sz: Vector2i = rules.get_grid_size(lvl)
				var n_sz: Vector2i = rules.get_grid_size(lvl + 1)
				return "Grid Size: %dx%d -> %dx%d" % [c_sz.x, c_sz.y, n_sz.x, n_sz.y]
		"Mulligan Munchie":
			return "Extra Lives: %d -> %d" % [extra_lives, extra_lives + 1]
	return ""


func get_bundle_impact_preview(bundle: PulpBundleData) -> String:
	var parts: PackedStringArray = []

	# 1. Set Progress / Awakening Alert
	if bundle.branch != PulpBundleData.BundleBranch.NONE:
		var info: Dictionary = SET_AWAKENING_INFO.get(bundle.branch, {})
		var req: int = int(info.get("required", 3))
		var cur_owned: int = get_owned_piece_count_for_branch(bundle.branch)
		var already_has: bool = claimed_pulp_bundles.has(bundle.id)
		var nxt_owned: int = cur_owned if already_has else (cur_owned + 1)
		var set_display_name: String = str(info.get("title", "SET")).replace(" AWAKENED", "")
		if nxt_owned >= req and not is_set_awakened(bundle.branch):
			parts.append("★ AWAKENS %s (%d/%d)!" % [set_display_name, nxt_owned, req])
		else:
			parts.append("Set: %s (%d/%d -> %d/%d)" % [set_display_name, cur_owned, req, nxt_owned, req])

	# 2. Immediate Stat Deltas (Before -> After)
	if bundle.x_fruit_reward_mult != 1.0:
		parts.append("Fruit xMult: x%.2f -> x%.2f" % [bundle_x_fruit_mult, bundle_x_fruit_mult * bundle.x_fruit_reward_mult])
	if bundle.x_all_growth_mult != 1.0:
		var cur_all := get_all_growth_multiplier()
		parts.append("ALL Mult: x%.2f -> x%.2f" % [cur_all, cur_all * bundle.x_all_growth_mult])
	if bundle.percent_all_growth_bonus != 0.0:
		var cur_b1 := maxf(0.1, 1.0 + bundle_percent_all_growth)
		parts.append("Additive ALL: x%.2f -> x%.2f" % [cur_b1, cur_b1 + bundle.percent_all_growth_bonus])
	if bundle.x_gps_mult != 1.0:
		parts.append("GPS xMult: x%.2f -> x%.2f" % [bundle_x_gps_mult, bundle_x_gps_mult * bundle.x_gps_mult])
	if bundle.golden_chance_bonus > 0.0:
		var cur_g := get_golden_fruit_chance(0) * 100.0
		parts.append("Gold Chance: %.0f%% -> %.0f%%" % [cur_g, minf(100.0, cur_g + bundle.golden_chance_bonus * 100.0)])
	if bundle.flat_juice_grant > 0:
		parts.append("Juice: %d L -> %d L" % [juice, juice + bundle.flat_juice_grant])
	if bundle.extra_claims_per_visit > 0:
		parts.append("Stand Picks: %d -> %d / stop" % [get_claims_per_visit(), get_claims_per_visit() + bundle.extra_claims_per_visit])

	return "  |  ".join(parts)



func reset_zero_to_hero_state() -> void:
	fruit_reward = BASE_FRUIT_REWARD
	max_fruits_on_screen = BASE_MAX_FRUITS
	extra_lives = 0
	juice = 0
	current_garden = 1
	owned_vouchers.clear()
	active_voucher_id = ""
	last_voucher_cycle = -1
	full_deck_freeplay = false
	debuff_stacks = {
		"overclock": 0, "rockslide": 0, "short_fuse": 0,
		"goal_tax": 0, "dry_spell": 0, "cold_table": 0,
	}
	roll_voucher_for_cycle(0)


# --- PROCEDURAL ENDLESS SCALING ---
func get_garden_goal(garden_num: int) -> int:
	var raw: float = 25.0 * pow(1.55, garden_num - 1) * pow(1.40, debuff_stacks.get("goal_tax", 0))
	if raw < 100.0:
		return int(round(raw / 5.0) * 5.0)
	elif raw < 1000.0:
		return int(round(raw / 25.0) * 25.0)
	elif raw < 10000.0:
		return int(round(raw / 100.0) * 100.0)
	elif raw < 100000.0:
		return int(round(raw / 500.0) * 500.0)
	return int(round(raw / 5000.0) * 5000.0)

func get_grid_dimensions() -> Vector2i:
	var w := BASE_GRID_W
	var h := BASE_GRID_H
	if has_voucher("edge_lord"):
		w += 4; h += 3
	if has_voucher("open_range"):
		w += 4; h += 3
	return Vector2i(w, h)

func get_garden_rock_count(garden_num: int) -> int:
	var dims := get_grid_dimensions()
	var base_rocks: int = 9 + garden_num # G1 = 10, +1/garden
	var mult: int = 1 << debuff_stacks.get("rockslide", 0) # 1x, 2x, 4x, 8x
	var hard_cap: int = floori(float(dims.x * dims.y) * 0.38)
	return mini(base_rocks * mult, hard_cap)

func get_base_tick_speed() -> float:
	var stacks: int = debuff_stacks.get("overclock", 0)
	return maxf(0.06, BASE_TICK_SPEED / pow(1.25, stacks))

func get_combo_window() -> float:
	var penalty: float = float(debuff_stacks.get("short_fuse", 0)) * 1.0
	return maxf(1.5, BASE_COMBO_WINDOW + bundle_combo_timer_bonus - penalty)

func get_effective_max_fruits() -> int:
	var base_f: int = BASE_MAX_FRUITS + bundle_max_fruits_bonus
	var mult: int = 1
	if has_voucher("fruit_basket"):
		mult *= 2
	if has_voucher("multiball"):
		mult *= 2
	return maxi(1, base_f * mult)

func get_ghost_tail_length() -> int:
	if has_voucher("phantom_body"):
		return 14
	if has_voucher("ghost_tail"):
		return 6
	return 0

# --- ECONOMY & SHOP HELPERS ---
func get_garden_stipend(_garden_id: int = 1) -> int:
	if no_stipend or bundle_stipend_bonus <= 0:
		return 0
	return bundle_stipend_bonus * (2 if doubles_stipend_unlocked else 1)

func get_interest_cap() -> int:
	var cap: int = BASE_INTEREST_CAP
	if has_voucher("seed_money"):
		cap += 3
	if has_voucher("money_tree"):
		cap += 5
	cap -= debuff_stacks.get("dry_spell", 0) * 2
	return maxi(0, cap)

func get_max_bets_per_visit() -> int:
	return maxi(0, BASE_BETS_PER_VISIT - debuff_stacks.get("cold_table", 0))

func get_snake_eyes_heads_chance() -> float:
	return 0.50 + (0.08 if has_voucher("clover") else 0.0)

func get_stand_card_cost(tier: int) -> int:
	var base_cost: int = 4
	if tier == PulpBundleData.Tier.RARE:
		base_cost = 8
	elif tier == PulpBundleData.Tier.LEGENDARY:
		base_cost = 12
	var discount: int = 2 if has_voucher("wholesale") else (1 if has_voucher("clearance") else 0)
	return maxi(1, base_cost - discount)

func get_refresh_cost(refreshes_used_this_visit: int) -> int:
	var free_rolls: int = 1 + (1 if has_voucher("loaded_dice") else 0)
	if refreshes_used_this_visit < free_rolls:
		return 0
	var paid_step: int = (refreshes_used_this_visit - free_rolls) + 1 # 1, 2, 3, 4...
	var cost: int = (paid_step * (paid_step + 1)) / 2                 # 1, 3, 6, 10...
	cost += debuff_stacks.get("dry_spell", 0)
	if has_voucher("wholesale"):
		cost = maxi(1, floori(float(cost) * 0.5))
	return cost

# --- VOUCHER ROTATION & PURCHASE ---
func has_voucher(id: String) -> bool:
	return owned_vouchers.get(id, false)

func roll_voucher_for_cycle(cycle: int) -> void:
	if cycle == last_voucher_cycle and active_voucher_id != "":
		return
	last_voucher_cycle = cycle
	var eligible: Array[String] = []
	for id in VOUCHERS.keys():
		if has_voucher(id):
			continue
		var req: String = VOUCHERS[id]["requires"]
		if req != "" and not has_voucher(req):
			continue
		eligible.append(id)
	if eligible.is_empty():
		active_voucher_id = ""
		return
	eligible.shuffle()
	active_voucher_id = eligible[0]

func buy_active_voucher() -> bool:
	if active_voucher_id == "" or has_voucher(active_voucher_id):
		return false
	var cost: int = VOUCHERS[active_voucher_id]["cost"]
	if juice < cost:
		return false
	juice -= cost
	owned_vouchers[active_voucher_id] = true
	return true

# --- 5-GARDEN DEBUFF DRAFT (ANTI-CHEESE FLOOR FILTER) ---
func roll_debuff_choices(count: int = 3) -> Array[String]:
	var eligible: Array[String] = []
	for id in DEBUFFS.keys():
		match id:
			"overclock":
				if get_base_tick_speed() > 0.061:
					eligible.append(id)
			"rockslide":
				if debuff_stacks.get("rockslide", 0) < 3:
					eligible.append(id)
			"short_fuse":
				if (BASE_COMBO_WINDOW - float(debuff_stacks.get("short_fuse", 0))) > 1.51:
					eligible.append(id)
			"dry_spell":
				if get_interest_cap() > 0:
					eligible.append(id)
			"cold_table":
				if get_max_bets_per_visit() > 0:
					eligible.append(id)
			_:
				eligible.append(id)
	eligible.shuffle()
	return eligible.slice(0, mini(count, eligible.size()))

func apply_debuff(id: String) -> void:
	debuff_stacks[id] = debuff_stacks.get(id, 0) + 1
