class_name PulpBundleData
extends Resource

enum Tier { COMMON, RARE }

enum BundleSet {
	NONE,
	MULTIBALL,
	PHASE_SLICE,
	FOLD_SPACE,
	EXTENDED_REACH,
	POP_ROCKS,
	MIDAS_TAP,
	VIP_PASS
}

@export_group("Identity")
@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D = preload("res://Assets/questionicon.png")
@export var tier: Tier = Tier.COMMON
@export var set_id: BundleSet = BundleSet.NONE

@export_group("Core Stats (Additive)")
@export var base_fruit_bonus: int = 0          # +Base fruit reward
@export var combo_step_bonus: int = 0          # +Combo Step per fruit
@export var combo_timer_bonus: float = 0.0     # +Seconds on combo window
@export var max_fruits_bonus: int = 0          # +Fruits on board
@export var speed_mult: float = 1.0            # <1.0 faster, >1.0 slower
@export var gold_chance_bonus: float = 0.0     # +Golden Fruit odds
@export var flat_rocks_bonus: int = 0          # +Rocks per garden

@export_group("Utility & Charges")
@export var phase_charges: int = 0
@export var burrow_charges: int = 0
@export var ghost_tail_segments: int = 0
@export var pickup_reach_bonus: int = 0        # +1 = 3x3, +2 = 5x5

@export_group("Unique Behavior Tags")
## Lightweight flags checked via GameManager.has_tag(&"tag_name")
## Examples: &"lasso_active", &"phase_clear_scale_2", &"rocks_center_bias"
@export var tags: Array[StringName] = []
