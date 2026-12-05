class_name PulpBundleData
extends Resource

enum Tier { COMMON, RARE, LEGENDARY, CURSE }

enum SpecialEffect {
	NONE,
	JUICE_PER_GARDEN,        ## L Juice Box (garden * juice_per_garden_mult)
	FLAT_JUICE,              ## XXL Juice Box (flat_juice_grant = 50)
	GO_BACK_GARDEN,          ## Whoops
	DOUBLE_JUICE_CAPPED,     ## Precipitation (doubles current Juice, max +50)
	REVERSE_CONTROLS,        ## Curse
	DISABLE_CHROMA_SCALES,   ## Curse
	ADD_ALL_CORE_SCALARS,    ## Mercy (+1 all Core scalars via all_scalars_delta)
}

enum BundleBranch {
	NONE,
	WRANGLER,       ## Dinner Bell + Door Knob + Lasso License
	INSURANCE,      ## Insurance Fraud + Auto-renew + Death Defied
	TEMPO,          ## Reservation + Double Notes + Zenith
	HIGH_ROLLER,    ## House Money + Coin Flip Curious + Loaded Die
	GEODE,          ## Earthbender + Eat Rocks + Stone Blood
	BANKROLL,       ## ROI + Liquid Assets + Annuity
	VACUUM,         ## Fruit Magnet + Gravity + Interesting
	MIDAS,          ## Eye Beholder + Alchemy 101 + Golden Extract
	RED_SHAPE,      ## Red Square + Red Cube + Red Hole
	WINDOW_SHOPPER, ## Window Shopper + Clearance + Impulsivity
	DIAMOND_DAVE,   ## Fasting + Patience + Diamond Dave
	DAREDEVIL,      ## Close Shave + Juke N Jive + Plan B
}




@export_group("Identity")
@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D = preload("res://Assets/questionicon.png")
@export var tier: Tier = Tier.COMMON



@export_group("Pool & Set Membership")
@export var branch: BundleBranch = BundleBranch.NONE
## 0 or -1 = unlimited repeatable; 1 = one-time; 3 = Afterburner cap
@export var max_claims_per_run: int = 1
@export var unique_per_run: bool = false
## Fire-sale upgrade gates (e.g. {"Elephant Sized Portions": 1})
@export var required_upgrades: Dictionary = {}
@export var required_bundle_ids: Array[StringName] = []
@export var requires_life_bought_or_owned: bool = false ## Insurance Fraud / Death Defied
@export var requires_bet_placed: bool = false           ## Natural Talent
@export var exclude_larry: bool = false
@export var max_difficulty_tier: int = -1

@export_group("Global ALL Growth Modifiers")
@export var percent_all_growth_bonus: float = 0.0        ## Rock n Roll (+0.20), No Brainer (+0.50), Snowballin (+1.0)
@export var all_growth_per_rock_destroyed: float = 0.0   ## No Brainer (+0.10)
@export var all_growth_per_juice_spent: float = 0.0      ## Snowballin (+0.01)
@export var x_all_growth_mult: float = 1.0               ## Base multiplicative scaler (Larry Special 1.5, Plan B 2.5)
@export var x_all_per_common_bundle: float = 0.0         ## Cure All (+0.25)
@export var x_all_per_upgrade_bought: float = 0.0        ## Butter Spread (+0.10)
@export var x_all_per_golden_eaten: float = 0.0          ## Supply Influx (+0.20)
@export var x_all_per_snake_clicker: float = 0.0         ## Auto-Pilot (+0.20)
@export var x_all_per_bounty: float = 0.0                ## Banana Bounty (+0.35)
@export var x_all_per_max_combo_garden: float = 0.0      ## Lingering Rush (+0.35)
@export var x_all_per_active_fruit: float = 0.0          ## Interesting (+0.15)
@export var x_all_per_reroll: float = 0.0                ## Impulsivity (+0.12)
@export var x_all_per_set_touched: float = 0.0           ## Larry Special (+0.15)
@export var x_all_per_tile_per_sec: float = 0.0          ## Plan B (+0.15)

@export_group("Passive GPS Modifiers")
@export var flat_gps_bonus: float = 0.0
@export var percent_gps_bonus: float = 0.0               ## Slow Burn (+0.25)
@export var x_gps_mult: float = 1.0                      ## High Voltage (2.0)
@export var gps_per_rock_bonus: float = 0.0              ## Earthbender (+0.5)
@export var gps_per_active_fruit: float = 0.0            ## Pension (+1.0)
@export var gps_per_reroll: float = 0.0                  ## Clearance (+2.5)
@export var gps_percent_per_bet_won: float = 0.0         ## Coin Flip Curious (+0.50)
@export var gps_x_per_juice_held: float = 0.0            ## Annuity (+0.05)

@export_group("Fruit, Gold & Combo Modifiers")
@export var flat_fruit_reward_bonus: int = 0
@export var percent_fruit_reward_bonus: float = 0.0      ## Red Square (+0.40)
@export var x_fruit_reward_mult: float = 1.0             ## Red Cube (1.75), Red Hole (3.0)
@export var fruit_x_per_eaten_garden: float = 0.0        ## Red Hole (+0.15/fruit eaten this garden)
@export var fruit_reward_per_active_fruit: float = 0.0   ## Simple Interest (+0.5)
@export var fruit_reward_per_rock: float = 0.0           ## Earthbender (+0.5), Compact Interest (+1.0)
@export var fruit_reward_per_bet_won: float = 0.0        ## House Money (+2.0)
@export var fruit_reward_per_reroll: float = 0.0         ## Window Shopper (+5.0)
@export var max_combo_bonus: int = 0
@export var combo_timer_bonus_sec: float = 0.0
@export var combo_gain_per_fruit_bonus: int = 0          ## Double Notes (+1)
@export var golden_combo_bonus: int = 0                  ## Golden Opportunity (+4 extra -> +5 total)
@export var golden_chance_bonus: float = 0.0             ## Free Lunch (+0.02), Eye Beholder (+0.05), Alchemy 101 (+0.08)
@export var golden_fruit_reward_mult_bonus: float = 0.0  ## Alchemy 101 (+1.0 -> 2x)
@export var max_fruits_bonus: int = 0
@export var max_fruits_multiplier: float = 1.0

@export_group("Rocks & Speed")
@export var flat_rock_bonus: int = 0
@export var rock_scale_bonus: float = 0.0
@export var rock_removal_percent: float = 0.0            ## Rock Out (1.0)
## < 1.0 = faster (Early Bird 0.90, High Voltage 0.80, Plan B 0.71); > 1.0 = slower (Slow Burn 1.10)
@export var speed_multiplier_bonus: float = 1.0

@export_group("Economy, Shop & Casino")
@export var flat_juice_grant: int = 0                    ## Annuity (+5), XXL Juice Box (+50)
@export var juice_per_garden_mult: int = 0               ## L Juice Box (5 -> garden * 5)
@export var stipend_per_garden_bonus: int = 0
@export var doubles_stipend: bool = false                ## Principal Pulp
@export var harvest_juice_per_fruit_bonus: float = 0.0   ## Dividends (+0.25)
@export var clean_clear_juice_bonus: int = 0             ## The Needle (+3, stackable)
@export var interest_threshold_reduction: int = 0        ## ROI (+2)
@export var interest_cap_bonus: int = 0                  ## Liquid Assets (+10)
@export var free_rerolls_bonus: int = 0                  ## Door Knob (+1)
@export var extra_bets_per_visit: int = 0                ## Opportunity (+1), House Money (+1)
@export var flat_cost_reduction: int = 0                 ## Early Bird (+1)
@export var juice_per_death: int = 0                     ## Insurance Fraud (+5)
@export var extra_claims_per_visit: int = 0				 ## Options (+1)

@export_group("Payload & Unique Flags")
@export var upgrade_deltas: Dictionary = {}
@export var unlocks: Array[String] = []
@export var max_out_upgrades: Array[String] = []         ## Bribery ("Four Leaf Clover"), Edge Master ("Edge Lord")
@export var ability_slot_delta: int = 0
@export var special_effect: SpecialEffect = SpecialEffect.NONE
@export var all_scalars_delta: int = 0                   ## Mercy (+1)
@export var per_garden_upgrade_key: String = ""          ## Auto-ESP ("Elephant Sized Portions"), Auto-Sclick ("Snake Clicker")

@export var grants_double_lasso: bool = false            ## Lasso License (Double Lasso)
@export var grants_free_next_roll: bool = false          ## Mercy
@export var grants_auto_renew: bool = false              ## Auto-renew (+1 life/garden)
@export var grants_reservation: bool = false             ## Min max combo = current juice
@export var grants_loaded_die: bool = false              ## Die rolls evens only
@export var grants_golden_extract: bool = false          ## Gold fruits recharge abilities
@export var grants_free_lunch: bool = false              ## Gold fruits pause combo timer
@export var grants_fasting: bool = false                 ## 0 L spent = 2x growth next garden
@export var grants_diamond_dave: bool = false            ## Consecutive 0 L stops stack
@export var grants_close_shave: bool = false             ## Adjacent rock/wall bite = +100% growth + 1 L
@export var grants_multiball: bool = false               ## Eating a fruit spawns a clone for this garden
@export var grants_last_stand_gps: bool = false          ## Double GPS on last life
@export var grants_stone_blood: bool = false             ## +2 L on rock deletion + bottom brick wall
@export var grants_flywheel: bool = false                ## GPS ramps 3%/sec alive
@export var grants_capacitor: bool = false               ## +2s passive growth on fruit eaten
@export var grants_turbocharged: bool = false            ## Combo multiplies GPS
@export var grants_natural_talent: bool = false          ## Winning a bet upgrades a random Core scalar
@export var grants_fruit_per_bet_placed: bool = false    ## Opportunity: every bet placed adds +1 max fruit
@export var grants_rock_out_payout: bool = false         ## Rock Out: +1 L per planned rock cleared
