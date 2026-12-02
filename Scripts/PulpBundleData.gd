class_name PulpBundleData extends Resource

enum Tier { COMMON, RARE, LEGENDARY, CURSE }

enum SpecialEffect{
	NONE,
	JUICE_EQUAL_GARDEN,
	GO_BACK_GARDEN,
	DOUBLE_JUICE,
	REVERSE_CONTROLS,
	BLOCK_MARKET_RECESSION,
	DISABLE_CHROMA_SCALES,
}

enum BundleBranch {
	## Leave blank if no evolution!
	NONE,
	## Template 1
	IDLE_GPS,
	## Template 2
	COMBO,
	## Template 3
	FRUIT_GROWTH,
	## Template 4
	SPATIAL,
	## Template 5
	QUARRY,
	## Template 6
	ECONOMY,
	## Red Square -> Red Cube -> Red Hole
	RED_SHAPE_FRUIT,
}


@export var id: StringName
@export var display_name: String
@export_multiline var description: String
@export var icon: Texture2D
@export var tier: Tier = Tier.COMMON


@export_group("Pool Requirements & Evolution")
## Make unique names; (Idle GPS -> Idle Retirement)
@export var branch: BundleBranch = BundleBranch.NONE
## 0 = base pool; 1 = requires Stage 0 of this branch; 2 = requires Stage 1, etc.
@export var evolution_stage: int = 0
## If true, claiming this bundle removes earlier stages of the same branch from future rolls
@export var retires_previous_stages: bool = true
## Max times this exact bundle can be claimed per run (0 or -1 = unlimited)
@export var max_claims_per_run: int = 1
## Optional cross-branch or upgrade gates (e.g. {"Chain Reaction": 2})
@export var required_upgrades: Dictionary = {}
## Optional explicit bundle IDs required before this bundle enters the pool
@export var required_bundle_ids: Array[String] = []



@export_group("Passive GPS Modifiers")
## Flat segments per second added (e.g. 2.0 = +2.0 GPS)
@export var flat_gps_bonus: float = 0.0
## Additive percentage boost as a decimal (e.g. 0.25 = +25% GPS)
@export var percent_gps_bonus: float = 0.0
## Flat GPS gained per active rock in the current garden (e.g. 0.25)
@export var gps_per_rock_bonus: float = 0.0
## Flat GPS gained per death this run (e.g. 5.0)
@export var gps_per_death_bonus: float = 0.0

@export_group("Fruit Reward Modifiers")
## Flat base segments added per fruit eaten (stacks past ESP cap)
@export var flat_fruit_reward_bonus: int = 0
## Additive percentage boost to total fruit growth (e.g. 0.50 = +50% growth)
@export var percent_fruit_reward_bonus: float = 0.0
## Extra fruit reward per active fruit currently on the board (e.g. 1.0)
@export var fruit_reward_per_active_fruit: float = 0.0
## Extra fruit reward per active rock in the garden (e.g. 0.5)
@export var fruit_reward_per_rock: float = 0.0
## Widens per-bite growth RNG: rolls randf_range(0.5, 1.0 + chaos_growth_bonus)
@export var chaos_growth_bonus: float = 0.0

@export_group("Obstacle / Rock Modifiers")
## Flat rocks added to every garden (e.g. 12 = +12 rocks)
@export var flat_rock_bonus: int = 0
## Additive percentage boost to rock count (e.g. 0.50 = +50% rocks)
@export var rock_scale_bonus: float = 0.0
## Percentage of total rocks removed at the end of calculation (e.g. 0.25 = -25% rocks)
@export_range(0.0, 1.0, 0.05) var rock_removal_percent: float = 0.0

@export_group("Payload")
## "Edge Lord": 1 | "Edge Lord": -1
@export var upgrade_deltas: Dictionary = {} 
## "Fruit Foresight"
@export var unlocks: Array[String] = []
## "Market Crash"
@export var max_out_upgrades: Array[String] = []
## +/- 1
@export var ability_slot_delta: int = 0
@export var special_effect: SpecialEffect = SpecialEffect.NONE
@export var juice_box_power: int = 1

@export_group("Eligibility Guards")
@export var exclude_larry: bool = false
@export var max_difficulty_tier: int = -1
@export var unique_per_run: bool = false
