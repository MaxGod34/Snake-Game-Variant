extends Node

signal tray_changed
signal toy_evolved(slot: DrinkSlot)
signal go_back_garden_requested

# --- CORE BASELINE CONSTANTS ---
const BASE_COMBO_WINDOW: float = 4.0
const GRID_SIZE := Vector2i(20, 15)
const MAX_GRID_EXPANSIONS := 10 # Cap at 32x21 with +1W/+1H (or 6 for 26x21 with +1W/+1H)
const LEFT_ROCK_AMOUNT := 4
const DOOR_COOLDOWN_ROOMS := 1
const BASE_TICK_SPEED: float = 0.133
const MAX_TRAY_SLOTS := 4
const MAX_TOY_OC_LEVEL := 1
const STARTING_ARMOR := 0
const OJ_SEGMENT_CAP := 60
const BASE_GOLD_FRUIT_CHANCE: float = 0.05 ##0.05 felt too generous early
const TRIANGULAR_CAP_GARDEN := 24 # Swap to 30 anytime for a longer runway before x2
const BARRY_KEY_ROCKS := 4
const STRAW_FAIRY_KEY_SELF_PASSES := 4
const TERRY_HARRY_KEY_WRAPS := 4

const MANAGER_DEFS: Dictionary = {
	&"barry": {
		"name": "BARRY",
		"hallway_dir": Vector2.LEFT,
		"branch_dir": Vector2.UP,
		"fav_toy": &"frozen_oj",
		"color": Color("#d39cff"),
		"key_name": "BARRY'S KEY",
		"scale_name": "BARRY'S SCALE",
		"key_tag": "B-KEY",
		"scale_tag": "B-SCL",
		"locked_whisper": "BEHIND THE WALL: ...locked. Smash enough rocks and something's bound to shake loose.",
		"intro_line": "Finally, a snake with teeth! Larry's had me grinding gravel back here for months.\nTake a perk, beat a Boss, and bring me my Scale to blow this hallway wide open.",
		"waiting_line": "BARRY: Still need my Scale from one of Larry's bosses!",
		"free_line": "I'M OUT! Left now clears -6 rocks AND expands every room. Go wreck Larry!",
		"freed_line": "BARRY: Enjoy the extra elbow room, kid!",
	},
	&"straw_fairy": {
		"name": "STRAW FAIRY",
		"hallway_dir": Vector2.UP,
		"branch_dir": Vector2.RIGHT,
		"fav_toy": &"broken_bottle",
		"color": Color("#ffd166"),
		"key_name": "FAIRY KEY",
		"scale_name": "FAIRY SCALE",
		"key_tag": "F-KEY",
		"scale_tag": "F-SCL",
		"locked_whisper": "UPPER VENT: ...psst! Pass through your own tail into a fruit 4 times and I'll drop the key.",
		"intro_line": "You actually made the turn! Larry plugged my bendy-straw so nobody could reach me.\nTake a gift, crack a Boss for my Scale, and I'll juice the Straw for good.",
		"waiting_line": "STRAW FAIRY: Beat a Boss and bring back my Scale!",
		"free_line": "FREE AT LAST! Straw now pays +5 Armor and +1% Gold Fruit odds every single trip!",
		"freed_line": "STRAW FAIRY: Keep slurping that gold dust!",
	},
	&"terry_harry": {
		"name": "TERRY & HARRY",
		"hallway_dir": Vector2.RIGHT,
		"branch_dir": Vector2.UP,
		"fav_toy": &"waffle",
		"color": Color("#6ce5ff"),
		"key_name": "BOOTH KEY",
		"scale_name": "BOOTH SCALE",
		"key_tag": "T-KEY",
		"scale_tag": "T-SCL",
		"locked_whisper": "BACK BOOTH: ...hey! Wrap the walls enough times and we'll toss you the key.",
		"intro_line": "Terry: 'Told you someone would jump the counter!' Harry: 'Shut up, pay the snake!'\nGrab your cut, then bring our Scale from a Boss and we'll rig the coin flip.",
		"waiting_line": "TERRY & HARRY: Grab our Scale off a Boss and bring it back!",
		"free_line": "WE'RE FREE! Right coin flip is rigged forever: +2.0s Combo OR an instant OC Toy!",
		"freed_line": "TERRY & HARRY: House edge is yours now!",
	},
}



const LARRY_BLESSINGS: Array[Dictionary] = [
	{"id": "max_fruit",  "name": "+1 Max Fruit",    "desc": "+1 permanent fruit on the board."},
	{"id": "combo_time", "name": "+1.0s Combo",     "desc": "+1.0s permanent Cranked Combo window."},
	{"id": "armor",      "name": "+1 Armor",        "desc": "+1 persistent Armor shield."},
]


var current_armor: int = STARTING_ARMOR
var bonus_rock_reduction = 0
var exit_cooldowns = {
		Vector2.UP: 0,
		Vector2.LEFT: 0,
		Vector2.RIGHT: 0,
		Vector2.DOWN: 0,
	}
var bonus_grid_expansions: int = 0
var speed_boost_stacks: int = 0
var last_non_boss_exit: Vector2 = Vector2.ZERO
var speed_bites_for_armor: int = 0
# Per-garden live state
var garden_score: int = 0
var current_combo: int = 0
var raw_tail_length: int = 0


var boss_bag: Array[String] = []
var boss_bag_tier: int = -1
var last_boss_defeated: String = ""
var bosses_defeated: int = 0
var boss_time_remaining: float = 0.0

const BOSS_DEFS: Dictionary = {
	"vice":      {"name": "THE VICE",      "desc": "16x12 Arena + Double Rocks"},
	"desert":    {"name": "THE DESERT",    "desc": "30x22 Arena + 1 Max Fruit"},
	"rush":      {"name": "THE RUSH",      "desc": "+50% Speed + 60s Clock"},
	"molasses":  {"name": "THE MOLASSES",  "desc": "-50% Speed"},
	"wall":      {"name": "THE WALL",      "desc": "Double Combo Goal (2x Req)"},
	"glutton":   {"name": "THE GLUTTON",   "desc": "2x Tail Growth per Bite"},
	"pressure":  {"name": "THE PRESSURE",  "desc": "Half Combo Timer (min 2.5s)"},
	"no_armor":  {"name": "THE BREAKER",   "desc": "Armor Disabled This Room"},
}
const BOSS_POOL_EARLY: Array[String]   = ["rush", "vice", "glutton"]
const BOSS_POOL_MID: Array[String]     = ["no_armor", "desert", "molasses", "wall"]
const BOSS_POOL_ENDLESS: Array[String] = ["vice", "no_armor", "rush", "pressure"]  
const BOSS_MACRO_BUFFS: Array[Dictionary] = [
	{"id": "iron_gut",       "name": "Iron Gut",       "desc": "+1 Max Armor permanently"},
	{"id": "double_harvest", "name": "Double Harvest", "desc": "+1 Max Fruit on board"},
	{"id": "house_tab",      "name": "House Tab",      "desc": "+1 Free Shop Refresh per visit"},
	{"id": "slow_drip",      "name": "Slow Drip",      "desc": "+1.0s Combo Timer permanently"},
	{"id": "cash_out",       "name": "House Stash",    "desc": "+$25 instant cash"},
]


# --- POOL & INVENTORY STATE ---
var drink_pool: DrinkPool = DrinkPool.new()
var tray: Array[DrinkSlot] = []
var has_valve: bool = false
var valve_pity_rolls: int = 0
var oc_machine_unlocked: bool = false
var pending_quest_drops: Array[Dictionary] = []
var valve_earned: bool = false
var wall_wrap_bites_this_run: int = 0
var self_pass_bites_this_run: int = 0
var straw_fairy_gold_bonus: float = 0.0
var larry_ready: bool = false
var managers: Dictionary = {} # StringName -> runtime state dict

# --- ARMOR & BOSS STATE ---

var bonus_max_armor: int = 0
var next_boss_garden: int = 5
var active_boss_rule: String = ""
var upcoming_boss_rule: String = ""
var post_boss_super_doors: bool = false

# --- RUN STATE ---
var current_garden: int = 0
var run_time: float = 0.0
var juice: int = 0
var reblend_count: int = 0
var drive_thru_visits: int = 0
var fruits_remaining: int = 1

var bonus_max_hp: int = 0
var bonus_max_fruits: int = 0
var bonus_gold_payout: int = 0
var bonus_unused_hp_payout: int = 0
var last_garden_unused_hp: int = 0
var bonus_free_rerolls: int = 0
var bonus_combo_timer: float = 0.0
var bonus_base_fruit: int = 0
var syrup_24k_x_bonus: float = 0.0

var total_juice_earned_this_run: int = 0
var total_juice_spent_this_run: int = 0
var total_rerolls_this_run: int = 0
var upgrades_purchased_this_run: int = 0
var fruits_eaten_this_run: int = 0
var golden_fruits_eaten_this_run: int = 0
var rocks_destroyed_this_run: int = 0
var times_died_this_run: int = 0
var bets_placed_this_run: int = 0
var correct_bets_this_run: int = 0

# --- PER-GARDEN STATE ---

var highest_combo_this_garden: int = 0
var last_garden_ending_combo: int = 0
var fruits_eaten_this_garden: int = 0
var golden_fruits_eaten_this_garden: int = 0
var has_died_this_garden: bool = false
var dropped_combo_this_garden: bool = false
var lost_armor_this_garden: bool = false
var armor_breaks_this_garden: int = 0
var unbroken_bites_this_garden: int = 0
var fold_space_bites_this_garden: int = 0
var severed_segments_this_garden: int = 0
var butter_triggered_this_garden: bool = false
var garden_start_time: float = 0.0
var passive_gps: float = 0.0

# --- COMPATIBILITY SHIMS ---
var ability_charges: Dictionary = {}
var equipped_abilities: Array[String] = []
var burrow_is_active: bool = false
var is_phasing: bool = false
var chroma_scales_enabled: bool = true
var extended_reach_level: int = 0
const EXTRA_LIVES_SHIM: int = 0
var extra_lives: int = 0 # Keeps legacy HUD / game_over checks safe

func _ready() -> void:
	drink_pool.load_all_drinks()
	


func start_game() -> void:
	reset_run_state()
	SceneTransition.transition_to("res://Scenes/main.tscn", "spiral")
	get_tree().paused = false


func reset_run_state() -> void:
	current_garden = 0 # Skip G0 — jump straight into Cranked G1 (Req: x3)
	has_valve = false
	oc_machine_unlocked = false
	pending_quest_drops.clear()
	valve_earned = false
	wall_wrap_bites_this_run = 0
	self_pass_bites_this_run = 0
	straw_fairy_gold_bonus = 0.0
	larry_ready = false
	_init_managers()
	run_time = 0.0
	tray.clear()
	current_armor = STARTING_ARMOR
	exit_cooldowns = {
		Vector2.UP: 0,
		Vector2.LEFT: 0,
		Vector2.RIGHT: 0,
		Vector2.DOWN: 0,
	}
	boss_bag.clear()
	boss_bag_tier = -1
	last_boss_defeated = ""
	bosses_defeated = 0
	boss_time_remaining = 0.0
	active_boss_rule = ""
	upcoming_boss_rule = ""
	post_boss_super_doors = false
	ensure_upcoming_boss_rolled()

	bonus_max_fruits = 0
	bonus_grid_expansions = 0
	speed_boost_stacks = 0
	last_non_boss_exit = Vector2.ZERO
	bonus_combo_timer = 0.0
	speed_bites_for_armor = 0
	upgrades_purchased_this_run = 0
	fruits_eaten_this_run = 0
	rocks_destroyed_this_run = 0
	times_died_this_run = 0
	ability_charges.clear()
	equipped_abilities.clear()
	reset_for_new_garden()
	tray_changed.emit()
	bonus_rock_reduction = 0
	golden_fruits_eaten_this_run = 0


func reset_for_new_garden() -> void:
	garden_score = 0
	raw_tail_length = 0
	current_combo = 0
	highest_combo_this_garden = 0
	fruits_eaten_this_garden = 0
	dropped_combo_this_garden = false
	unbroken_bites_this_garden = 0
	severed_segments_this_garden = 0
	garden_start_time = run_time
	passive_gps = 0.0
	burrow_is_active = false
	is_phasing = false
	golden_fruits_eaten_this_garden = 0



func is_garden_zero() -> bool:
	return current_garden <= 0



func get_effective_garden_goal(g: int) -> int:
	if g <= 0:
		return 0
	var val: int = 2
	var capped: int = mini(g, TRIANGULAR_CAP_GARDEN)
	for i in range(1, capped + 1):
		@warning_ignore("integer_division")
		var tier: int = ((i - 1) / 3) + 1
		val += tier
	if g > TRIANGULAR_CAP_GARDEN:
		for _j in range(TRIANGULAR_CAP_GARDEN + 1, g + 1):
			val *= 2
	if active_boss_rule == "wall":
		val *= 2
	return val


func get_raw_growth_per_bite(_g: int) -> int:
	var oj_oc: int = get_drink_oc_level(&"frozen_oj")
	var base: int = 5
	if oj_oc >= 2:
		base -= 2 # 3/bite (6 on Glutton)
	elif oj_oc == 1:
		base -= 1 # 4/bite (8 on Glutton)
	return base * 2 if active_boss_rule == "glutton" else base


# --- PERSISTENT NON-REGEN ARMOR ---
func add_armor(amount: int = 1) -> void:
	if amount > 0:
		current_armor += amount


func restore_armor(amount: int = 1) -> bool:
	if amount <= 0:
		return false
	current_armor += amount
	return true


func consume_armor() -> bool:
	if active_boss_rule == "no_armor" or current_armor <= 0:
		return false
	current_armor -= 1
	armor_breaks_this_garden += 1
	return true

func get_exit_cooldown(dir: Vector2) -> int:
	if dir == Vector2.DOWN:
		if current_garden <= 0:
			return 3
		if is_boss_door_locked_garden():
			return 0
		return 3 - (current_garden % 3)
	return int(exit_cooldowns.get(dir, 0))


func record_exit_taken(dir: Vector2) -> void:
	for k: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
		exit_cooldowns[k] = maxi(0, int(exit_cooldowns.get(k, 0)) - 1)
	if dir != Vector2.DOWN and exit_cooldowns.has(dir):
		exit_cooldowns[dir] = DOOR_COOLDOWN_ROOMS

func upgrade_held_toy(slot: DrinkSlot) -> Dictionary:
	if slot == null or slot.data == null or slot.oc_level >= MAX_TOY_OC_LEVEL:
		return {"ok": false, "msg": "ALREADY OVERCLOCKED", "color": Color.ORANGE_RED}
	slot.oc_level = MAX_TOY_OC_LEVEL
	slot.is_overclocked = true
	upgrades_purchased_this_run += 1
	_sync_lasso_ability()
	toy_evolved.emit(slot)
	tray_changed.emit()
	return {"ok": true, "msg": "★ %s OVERCLOCKED! ★" % slot.data.display_name.to_upper(), "color": Color.GOLD}

func is_exit_available(dir: Vector2) -> bool:
	if is_boss_door_locked_garden():
		return dir == Vector2.DOWN
	if dir == Vector2.DOWN:
		return false
	return get_exit_cooldown(dir) <= 0


# --- OPTIONAL 3-GARDEN BOSS DOOR ---
func is_boss_garden() -> bool:
	return active_boss_rule != ""


func is_boss_door_ready() -> bool:
	return is_boss_door_locked_garden()


func is_boss_door_locked_garden() -> bool:
	return current_garden > 0 and (current_garden % 3) == 2




func enter_boss_room() -> void:
	ensure_upcoming_boss_rolled()
	active_boss_rule = upcoming_boss_rule
	upcoming_boss_rule = ""
	boss_time_remaining = 60.0 if active_boss_rule == "rush" else 0.0


func clear_boss_room_state() -> void:
	active_boss_rule = ""
	boss_time_remaining = 0.0
	ensure_upcoming_boss_rolled()





func pickup_valve() -> void:
	has_valve = true
	tray_changed.emit()


func install_valve() -> void:
	has_valve = false
	oc_machine_unlocked = true
	tray_changed.emit()


func _get_boss_pool_tier() -> int:
	if bosses_defeated < 2:
		return 0 # Bosses 1-2: 2 random picks from Early 3
	if bosses_defeated < 4:
		return 1 # Bosses 3-4: 2 random picks from Mid 4
	return 2     # Bosses 5+: Hardest pool


func _get_boss_pool_for_tier(tier: int) -> Array[String]:
	match tier:
		0: return BOSS_POOL_EARLY
		1: return BOSS_POOL_MID
		_: return BOSS_POOL_ENDLESS


func _draw_next_boss_id(_target_garden: int = 1) -> String:
	var tier: int = _get_boss_pool_tier()
	if boss_bag_tier != tier or boss_bag.is_empty():
		boss_bag_tier = tier
		boss_bag = _get_boss_pool_for_tier(tier).duplicate()
		boss_bag.shuffle()
		# Avoid back-to-back repeats across tier handoffs (e.g. Boss 4 -> Boss 5) or bag refills
		if boss_bag.size() > 1 and boss_bag[0] == last_boss_defeated:
			var first: String = boss_bag.pop_front()
			boss_bag.append(first)
	return boss_bag.pop_front()


func ensure_upcoming_boss_rolled() -> void:
	if upcoming_boss_rule == "":
		upcoming_boss_rule = _draw_next_boss_id(maxi(1, current_garden))




func apply_drive_by_flip(is_super: bool = false) -> Dictionary:
	upgrades_purchased_this_run += 1
	if is_super:
		bonus_combo_timer += 1.0
		bonus_max_fruits += 1
		tray_changed.emit()
		return {"name": "+1.0s & +1 Fruit", "color": Color.GOLD, "both": true}
	if randf() < 0.5:
		bonus_combo_timer += 1.0
		tray_changed.emit()
		return {"name": "+1.0s Combo Timer", "color": Color.LIME, "both": false}
	else:
		bonus_max_fruits += 1
		tray_changed.emit()
		return {"name": "+1 Max Fruit", "color": Color.RED, "both": false}


func roll_larry_trade() -> Dictionary:
	if tray.is_empty():
		return {}
	var give_idx: int = randi() % tray.size()
	var candidates: Array[DrinkData] = drink_pool.roll_boss_toy_pair(self, 1)
	if candidates.is_empty():
		return {}
	return {
		"give_idx": give_idx,
		"give_slot": tray[give_idx],
		"get_toy": candidates[0],
	}

func upgrade_random_owned_toy() -> Dictionary:
	var pool: Array[DrinkSlot] = get_upgradable_drinks()
	if pool.is_empty():
		return {"ok": false, "msg": "ALL TOYS MAXED", "color": Color.SKY_BLUE}
	return upgrade_held_toy(pool.pick_random())


func get_preview_grid_dimensions(exit_dir: Vector2) -> Vector2i:
	if exit_dir == Vector2.DOWN and is_boss_door_ready():
		ensure_upcoming_boss_rolled()
		return _dims_for_boss_rule(upcoming_boss_rule)
	return get_standard_grid_dimensions()


# --- LARRY'S 50/50 COIN FLIP BLESSINGS ---
func grant_random_larry_blessing() -> Dictionary:
	bonus_combo_timer += 1.0
	upgrades_purchased_this_run += 1
	tray_changed.emit()
	return {"id": "combo_time", "name": "+1.0s Combo Timer", "desc": "+1.0s permanent Cranked Combo window."}


func execute_larry_trade(give_idx: int, new_toy: DrinkData) -> Dictionary:
	if new_toy == null or give_idx < 0 or give_idx >= tray.size():
		return {"ok": false, "msg": "TRADE FAILED", "color": Color.ORANGE_RED}
	var old_slot: DrinkSlot = tray[give_idx]
	var old_name: String = old_slot.data.display_name.to_upper()

	var new_slot := DrinkSlot.new()
	new_slot.data = new_toy
	new_slot.stacks = 1
	new_slot.oc_level = 0 # Swap to old_slot.oc_level if you want trades to keep Evo rank
	new_slot.badge_progress = 0.0

	tray[give_idx] = new_slot
	upgrades_purchased_this_run += 1
	_sync_lasso_ability()
	tray_changed.emit()
	return {"ok": true, "msg": "TRADED %s -> %s!" % [old_name, new_toy.display_name.to_upper()], "color": Color("#d39cff")}

# --- 4-SLOT TOY TRAY & LIVE BADGE EVOLUTIONS ---
# Returns 0 = unowned, 1 = Base, 2 = Evo 1, 3 = Evo 2
func get_drink_oc_level(id: StringName) -> int:
	var slot := get_drink_slot(id)
	return (slot.oc_level + 1) if slot != null else 0


func claim_boss_toy(drink: DrinkData, replace_idx: int = -1) -> Dictionary:
	if drink == null or has_drink(drink.id):
		return {"ok": false, "msg": "ALREADY OWNED", "color": Color.ORANGE_RED}
	var slot := DrinkSlot.new()
	slot.data = drink
	slot.stacks = 1
	slot.oc_level = 0
	slot.badge_progress = 0.0

	var msg: String = "CLAIMED %s!" % drink.display_name.to_upper()
	if replace_idx >= 0 and replace_idx < tray.size():
		var old_name: String = tray[replace_idx].data.display_name.to_upper()
		tray[replace_idx] = slot
		msg = "SWAPPED %s -> %s!" % [old_name, drink.display_name.to_upper()]
	else:
		tray.append(slot)

	upgrades_purchased_this_run += 1
	_sync_lasso_ability()
	tray_changed.emit()
	return {"ok": true, "msg": msg, "color": Color.GOLD}


func add_badge_progress(_id: StringName, _amount: float, _required_level: int = -1) -> void:
	return # Disabled while Toy upgrades live on the Elite drop screen

func get_slot_badge_text(slot: DrinkSlot) -> String:
	if slot == null or slot.data == null:
		return ""
	return "OC (MAX)" if slot.oc_level >= MAX_TOY_OC_LEVEL else "BASE"


func _sync_lasso_ability() -> void:
	if has_drink(&"spaghetti_sauce"):
		var max_charges: int = 3 if get_drink_oc_level(&"spaghetti_sauce") >= 2 else 1
		if not ("Lasso Larry" in equipped_abilities):
			equipped_abilities.append("Lasso Larry")
		if not ability_charges.has("Lasso Larry"):
			ability_charges["Lasso Larry"] = {"current": max_charges, "total": max_charges}
		else:
			var old_total: int = int(ability_charges["Lasso Larry"].total)
			ability_charges["Lasso Larry"].total = max_charges
			if max_charges > old_total:
				ability_charges["Lasso Larry"].current += (max_charges - old_total)
	else:
		equipped_abilities.erase("Lasso Larry")
		ability_charges.erase("Lasso Larry")


func get_effective_max_fruits() -> int:
	if active_boss_rule == "desert":
		return 1
	var count: int = 1 + bonus_max_fruits
	if get_drink_oc_level(&"popcorn") >= 2:
		count *= 2
	return maxi(1, count)


func get_combo_window() -> float:
	var win: float = BASE_COMBO_WINDOW + bonus_combo_timer
	if active_boss_rule == "pressure":
		win = maxf(2.5, win * 0.5)
	return win



func _init_managers() -> void:
	managers.clear()
	for mid: StringName in MANAGER_DEFS.keys():
		managers[mid] = {
			"key_earned": false,
			"has_key": false,
			"backroom_unlocked": false,
			"scale_earned": false,
			"has_scale": false,
			"freed": false,
		}


func is_manager_freed(manager_id: StringName) -> bool:
	return managers.has(manager_id) and bool(managers[manager_id].freed)


func is_backroom_accessible(manager_id: StringName) -> bool:
	if not managers.has(manager_id):
		return false
	var m: Dictionary = managers[manager_id]
	return bool(m.has_key) or bool(m.backroom_unlocked)


func has_actionable_backroom_item(manager_id: StringName) -> bool:
	if not managers.has(manager_id):
		return false
	var m: Dictionary = managers[manager_id]
	return (bool(m.has_key) and not bool(m.backroom_unlocked)) or (bool(m.has_scale) and not bool(m.freed))


func are_all_managers_freed() -> bool:
	if managers.is_empty():
		return false
	for m: Dictionary in managers.values():
		if not bool(m.freed):
			return false
	return true


func check_barry_key_progress() -> bool:
	if not managers.has(&"barry"):
		return false
	var m: Dictionary = managers[&"barry"]
	if not bool(m.key_earned) and rocks_destroyed_this_run >= BARRY_KEY_ROCKS:
		m.key_earned = true
		return true
	return false

func record_self_pass_bite() -> bool:
	self_pass_bites_this_run += 1
	if not managers.has(&"straw_fairy"):
		return false
	var m: Dictionary = managers[&"straw_fairy"]
	if not bool(m.key_earned) and self_pass_bites_this_run >= STRAW_FAIRY_KEY_SELF_PASSES:
		m.key_earned = true
		return true
	return false

func record_wall_wrap_bite() -> bool:
	wall_wrap_bites_this_run += 1
	if not managers.has(&"terry_harry"):
		return false
	var m: Dictionary = managers[&"terry_harry"]
	if not bool(m.key_earned) and wall_wrap_bites_this_run >= TERRY_HARRY_KEY_WRAPS:
		m.key_earned = true
		return true
	return false


func on_upgraded_straw_visited() -> float:
	if not is_manager_freed(&"straw_fairy"):
		return 0.0
	straw_fairy_gold_bonus += 0.01
	return get_golden_fruit_chance()


func finalize_boss_victory() -> Dictionary:
	if not is_boss_garden():
		return {"was_boss": false}
	var beaten_id: String = active_boss_rule
	last_boss_defeated = beaten_id
	bosses_defeated += 1
	active_boss_rule = ""
	boss_time_remaining = 0.0
	upcoming_boss_rule = ""
	bonus_max_fruits += 1
	post_boss_super_doors = true
	exit_cooldowns[Vector2.UP] = 0
	exit_cooldowns[Vector2.LEFT] = 0
	exit_cooldowns[Vector2.RIGHT] = 0

	# 1. Missing Valve earned on first boss (re-drops until picked up / installed)
	if not valve_earned and not has_valve and not oc_machine_unlocked:
		valve_earned = true


	# 2. Manager Scale: ONLY rolls from managers already visited behind their locked backroom
	var scale_pool: Array[StringName] = []
	for mid: StringName in managers.keys():
		var m: Dictionary = managers[mid]
		if bool(m.backroom_unlocked) and not bool(m.freed) and not bool(m.has_scale) and not bool(m.scale_earned):
			scale_pool.append(mid)
	var rolled_scale: StringName = &""
	if not scale_pool.is_empty():
		rolled_scale = scale_pool.pick_random()
		managers[rolled_scale].scale_earned = true

	ensure_upcoming_boss_rolled()
	tray_changed.emit()
	return {"was_boss": true, "boss_id": beaten_id, "scale_id": rolled_scale}


func collect_pending_arena_drops() -> Array[Dictionary]:
	var drops: Array[Dictionary] = []
	if valve_earned and not has_valve and not oc_machine_unlocked:
		drops.append({
			"id": &"missing_valve",
			"kind": "valve",
			"name": "MISSING VALVE",
			"color": Color.GOLD,
			"icon_path": "res://Assets/PNGs/ValveIcon.png",
		})
	for mid: StringName in managers.keys():
		var m: Dictionary = managers[mid]
		var def: Dictionary = MANAGER_DEFS[mid]
		if bool(m.key_earned) and not bool(m.has_key) and not bool(m.backroom_unlocked):
			drops.append({
				"id": mid,
				"kind": "key",
				"name": def.key_name,
				"color": def.color,
				"icon_path": "res://Assets/PNGs/UpgradeIcons/GoldenHandshakeIcon.png",
			})
		if bool(m.scale_earned) and not bool(m.has_scale) and not bool(m.freed):
			drops.append({
				"id": mid,
				"kind": "scale",
				"name": def.scale_name,
				"color": Color.GOLD,
				"icon_path": "res://Assets/PNGs/UpgradeIcons/ChromaScalesIcon.png",
			})
	return drops


func pickup_quest_item(kind: String, id: StringName) -> void:
	if kind == "valve":
		pickup_valve()
		return
	if not managers.has(id):
		return
	if kind == "key":
		managers[id].has_key = true
	elif kind == "scale":
		managers[id].has_scale = true
	tray_changed.emit()


func unlock_manager_backroom(manager_id: StringName) -> void:
	if not managers.has(manager_id):
		return
	managers[manager_id].has_key = false
	managers[manager_id].backroom_unlocked = true
	tray_changed.emit()


func free_manager(manager_id: StringName) -> bool:
	if not managers.has(manager_id):
		return false
	managers[manager_id].has_scale = false
	managers[manager_id].scale_earned = false
	managers[manager_id].freed = true
	var all_free: bool = are_all_managers_freed()
	if all_free:
		larry_ready = true
	tray_changed.emit()
	return all_free


func get_held_quest_items() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	if has_valve and not oc_machine_unlocked:
		items.append({
			"tag": "VALVE",
			"name": "Missing Valve (Bring Down)",
			"color": Color.GOLD,
			"icon_path": "res://Assets/PNGs/ValveIcon.png",
		})
	for mid: StringName in managers.keys():
		var m: Dictionary = managers[mid]
		var def: Dictionary = MANAGER_DEFS[mid]
		if bool(m.has_key) and not bool(m.backroom_unlocked):
			items.append({
				"tag": def.key_tag,
				"name": "%s (Bring to %s)" % [def.key_name, def.name],
				"color": def.color,
				"icon_path": "res://Assets/PNGs/UpgradeIcons/GoldenHandshakeIcon.png",
			})
		if bool(m.has_scale) and not bool(m.freed):
			items.append({
				"tag": def.scale_tag,
				"name": "%s (Return to %s)" % [def.scale_name, def.name],
				"color": Color.GOLD,
				"icon_path": "res://Assets/PNGs/UpgradeIcons/ChromaScalesIcon.png",
			})
	return items





func get_straw_armor_payout(is_super: bool = false) -> int:
	var base: int = 5 if is_manager_freed(&"straw_fairy") else 3
	return base * 2 if is_super else base


func get_left_rock_payout(is_super: bool = false) -> int:
	var base: int = 6 if is_manager_freed(&"barry") else LEFT_ROCK_AMOUNT
	return base * 2 if is_super else base


func apply_left_rock_removal(is_super: bool = false) -> Dictionary:
	var amount: int = get_left_rock_payout(is_super)
	bonus_rock_reduction += amount
	var expanded := false
	# Base Left = rock removal only; +1W/+1H expansion unlocks once Barry is freed
	if is_manager_freed(&"barry") and bonus_grid_expansions < MAX_GRID_EXPANSIONS:
		bonus_grid_expansions += 1
		expanded = true
	upgrades_purchased_this_run += 1
	tray_changed.emit()
	return {"removed": amount, "expanded": expanded}


# Rolls the Right coin flip BEFORE animation (so the hotbar doesn't spoil the toy mid-toss!)
func roll_drive_by_flip(is_super: bool = false) -> Dictionary:
	var upgraded: bool = is_manager_freed(&"terry_harry")
	var time_bonus: float = 2.0 if upgraded else 1.0
	var want_time: bool = is_super
	var want_toy: bool = is_super
	if not is_super:
		if randf() < 0.5:
			want_time = true
		else:
			want_toy = true

	var won_toy: DrinkData = null
	if want_toy:
		var offers: Array[DrinkData] = drink_pool.roll_boss_toy_pair(self, 1)
		if not offers.is_empty():
			won_toy = offers[0]
		else:
			# Pool exhausted fallback: pay extra time instead of a dead flip
			want_toy = false
			want_time = true
			if is_super:
				time_bonus *= 2.0

	var label: String = ""
	var tint: Color = Color.GOLD
	if want_time and won_toy != null:
		label = "+%.0fs & %s!" % [time_bonus, won_toy.display_name.to_upper()]
		tint = Color.GOLD
	elif won_toy != null:
		label = "%s!" % won_toy.display_name.to_upper()
		tint = Color("#ffd166")
	else:
		label = "+%.1fs COMBO!" % time_bonus
		tint = Color.LIME

	return {
		"got_time": want_time,
		"time_bonus": time_bonus,
		"won_toy": won_toy,
		"oc_toy": upgraded,
		"both": is_super,
		"label": label,
		"color": tint,
	}


# Commits the Right coin flip ON TOUCHDOWN so HUD & Toy tray update at impact
func commit_drive_by_flip(res: Dictionary) -> void:
	upgrades_purchased_this_run += 1
	if bool(res.get("got_time", false)):
		bonus_combo_timer += float(res.get("time_bonus", 1.0))
	var won_toy: DrinkData = res.get("won_toy", null)
	if won_toy != null:
		claim_boss_toy(won_toy, -1)
		if bool(res.get("oc_toy", false)):
			var slot := get_drink_slot(won_toy.id)
			if slot != null:
				upgrade_held_toy(slot)
	tray_changed.emit()

func get_standard_grid_dimensions() -> Vector2i:
	return GRID_SIZE + Vector2i(bonus_grid_expansions, bonus_grid_expansions) # +1W, +1H per pick




# --- CORE QUOTA, GROWTH & DISCRETE INTEREST ---
func get_fc_target(g: int) -> int:
	if g <= 0:
		return 1
	return 3 + int(ceil(float(g) * 0.75))

func get_effective_growth_per_bite(g: int) -> float:
	if g <= 0:
		return 0.0
	return float(get_raw_growth_per_bite(g))


func get_whole_milk_divisor() -> float:
	var stacks: int = get_drink_stacks(&"whole_milk")
	var step: float = 1.0 if is_drink_overclocked(&"whole_milk") else 0.5
	return 1.0 + (float(stacks) * step)



# --- FLAT PRICING & STATS ---
func get_drink_buy_cost(drink: DrinkData, _is_g0: bool = false) -> int:
	return drink.base_cost if drink != null else 0 # $10 Drinks, $20 Valve, $50 Toys






func has_subspace_fold() -> bool:
	return is_drink_overclocked(&"warp_soda")

func get_ghost_cape_length() -> int:
	return 8 if is_drink_overclocked(&"choco_milk") else 0


func get_straw_gold_count() -> int:
	return 1 # Always 1 Gold ($5) inside The Straw


func _dims_for_boss_rule(rule_id: String) -> Vector2i:
	var std := get_standard_grid_dimensions()
	if rule_id == "vice":
		return Vector2i(16, 12)
	if rule_id == "desert":
		return Vector2i(maxi(30, std.x + 6), maxi(22, std.y + 4))
	return std

func get_garden_rock_count(garden_number: int) -> int:
	if garden_number <= 0:
		return 0
	var dims := get_grid_dimensions()
	var base_rocks: int = maxi(0, mini(50, garden_number * 2) - bonus_rock_reduction)
	if active_boss_rule == "vice":
		base_rocks *= 2
	var hard_cap: int = floori(float(dims.x * dims.y) * 0.30)
	return clampi(base_rocks, 0, hard_cap)

func apply_larry_starter_favor(favor_id: String) -> void:
	match favor_id:
		"iron_gut":
			bonus_max_armor += 1
			current_armor = get_max_armor()
		"double_harvest":
			bonus_max_fruits += 1
		"house_tab":
			bonus_free_rerolls += 1
		"slow_drip":
			bonus_combo_timer += 1.0


# Safe shims for legacy UI calls until InformationPanel is trimmed
func reset_garden_hp() -> void:
	pass

func get_max_garden_hp() -> int:
	return 0



func get_next_oc_desc(slot: DrinkSlot) -> String:
	if slot == null or slot.data == null or slot.oc_level >= MAX_TOY_OC_LEVEL or slot.oc_level >= slot.data.oc_descs.size():
		return ""
	return slot.data.oc_descs[slot.oc_level]


func get_upgradable_drinks() -> Array[DrinkSlot]:
	var pool: Array[DrinkSlot] = []
	for slot: DrinkSlot in tray:
		if slot != null and slot.data != null and slot.oc_level < MAX_TOY_OC_LEVEL:
			pool.append(slot)
	return pool



# --- 10 STAT GETTERS ---
func get_max_armor() -> int:
	if active_boss_rule == "no_armor":
		return 0
	return bonus_max_armor


func get_oj_divisor() -> float:
	return 1.0 # OJ now reduces flat growth directly in get_raw_growth_per_bite()

## Return 1500 normally, grabs OJ_SEGMENT_CAP if fzn OJ
func get_max_physical_segments() -> int:
	return OJ_SEGMENT_CAP if get_drink_oc_level(&"frozen_oj") >= 2 else 1500



func has_free_wall_wrap() -> bool:
	return get_drink_oc_level(&"waffle") >= 1

func has_subspace_dive() -> bool:
	return get_drink_oc_level(&"waffle") >= 2

func has_subspace_erupt() -> bool:
	return get_drink_oc_level(&"waffle") >= 2

func get_base_tick_speed() -> float:
	var speed: float = maxf(0.075, BASE_TICK_SPEED * pow(0.90, float(speed_boost_stacks)))
	if active_boss_rule == "rush": speed /= 1.5
	elif active_boss_rule == "molasses": speed *= 1.5
	return clampf(speed, 0.050, 0.36)


# --- SAFE SHIMS ---
func has_tag(_tag: StringName) -> bool:
	return false

func get_tag_count(_tag: StringName) -> int:
	return 0

func get_effective_pickup_reach() -> int:
	var reach: int = extended_reach_level
	var ws := get_drink_slot(&"wide_straw")
	if ws != null:
		reach += 2 if ws.is_overclocked else 1
	return reach

func get_ghost_tail_length() -> int:
	return 0




# --- INVENTORY & DRINK HELPERS ---
func get_drink_slot(id: StringName) -> DrinkSlot:
	for slot: DrinkSlot in tray:
		if slot.data != null and slot.data.id == id:
			return slot
	return null


func has_drink(id: StringName) -> bool:
	return get_drink_slot(id) != null


func is_drink_overclocked(id: StringName) -> bool:
	var slot := get_drink_slot(id)
	return slot != null and slot.is_overclocked


func get_drink_stacks(id: StringName) -> int:
	var slot := get_drink_slot(id)
	return slot.stacks if slot != null else 0


func get_total_common_stacks() -> int:
	var total: int = 0
	for slot: DrinkSlot in tray:
		if slot.data != null and slot.data.rarity == DrinkData.Rarity.COMMON:
			total += slot.stacks
	return total


func has_fold_space() -> bool:
	return is_drink_overclocked(&"warp_soda")




func can_buy_drink(drink: DrinkData) -> bool:
	if drink == null:
		return false
	if drink.rarity == DrinkData.Rarity.KEY_ITEM:
		return not has_valve
	var existing := get_drink_slot(drink.id)
	if existing != null:
		return existing.stacks < drink.max_stacks
	return true




func grant_random_drink(rarity: DrinkData.Rarity) -> DrinkData:
	var drink: DrinkData = drink_pool.pick_random_drop(self, rarity)
	if drink == null:
		return null
	var existing := get_drink_slot(drink.id)
	if existing != null:
		existing.stacks += 1
	else:
		var slot := DrinkSlot.new()
		slot.data = drink
		slot.stacks = 1
		tray.append(slot)
	_sync_vital_caps_after_change()
	tray_changed.emit()
	return drink



# --- 7-BOSS LIFECYCLE ---
func is_boss_siren_garden() -> bool:
	return current_garden > 0 and current_garden == next_boss_garden - 1
func get_boss_info(boss_id: String) -> Dictionary:
	return BOSS_DEFS.get(boss_id, {"name": "BOSS", "desc": ""})



func activate_boss_if_due() -> bool:
	if current_garden == next_boss_garden:
		ensure_upcoming_boss_rolled()
		active_boss_rule = upcoming_boss_rule
		upcoming_boss_rule = ""
		boss_time_remaining = 60.0 if active_boss_rule == "rush" else 0.0
		return true
	active_boss_rule = ""
	boss_time_remaining = 0.0
	ensure_upcoming_boss_rolled()
	return false



func pick_random_boss_macro_buff() -> Dictionary:
	return BOSS_MACRO_BUFFS.pick_random()


func get_unoverclocked_drinks() -> Array[DrinkSlot]:
	var pool: Array[DrinkSlot] = []
	for slot: DrinkSlot in tray:
		if slot != null and slot.data != null and not slot.is_overclocked:
			pool.append(slot)
	return pool


func roll_larry_tap_offers(count: int = 3) -> Array[DrinkSlot]:
	var pool := get_upgradable_drinks()
	pool.shuffle()
	return pool.slice(0, mini(count, pool.size()))



func _sync_vital_caps_after_change() -> void:
	fruits_remaining = 1
	current_armor = get_max_armor()
	_sync_lasso_ability()



func get_golden_fruit_chance() -> float:
	return minf(0.50, BASE_GOLD_FRUIT_CHANCE + straw_fairy_gold_bonus)
# --- HOOK EVENTS ---
func on_drive_thru_reroll() -> void:
	total_rerolls_this_run += 1
	var slot := get_drink_slot(&"free_refill")
	if slot != null:
		slot.tracked_value += float(12 if slot.is_overclocked else 8)
		tray_changed.emit()


func on_rock_destroyed(count: int = 1) -> int:
	if count <= 0:
		return 0
	var ci := get_drink_slot(&"crushed_ice")
	if ci != null and ci.is_overclocked:
		var gain: int = 8 * count
		ci.tracked_value += float(gain)
		tray_changed.emit()
		return gain
	return 0


func on_gold_fruit_eaten() -> Dictionary:
	var res := {"base_gain": 0, "x_total": 0.0}
	var s24 := get_drink_slot(&"syrup_24k")
	if s24 != null:
		s24.tracked_value += 2.0
		res.base_gain = 2
		if s24.is_overclocked:
			syrup_24k_x_bonus += 0.02
			res.x_total = 1.0 + syrup_24k_x_bonus
		tray_changed.emit()
	return res


func on_wrap_fruit_eaten() -> Dictionary:
	var res := {"base_gain": 0, "armor_restored": false}
	var ws := get_drink_slot(&"wrap_sheet")
	if ws != null:
		ws.tracked_value += 6.0
		res.base_gain = 6
		if ws.is_overclocked and restore_armor(1):
			res.armor_restored = true
		tray_changed.emit()
	return res


func on_butter_ghost_cross() -> int:
	if butter_triggered_this_garden:
		return 0
	var sb := get_drink_slot(&"stick_of_butter")
	if sb != null and sb.is_overclocked:
		butter_triggered_this_garden = true
		sb.tracked_value += 15.0
		tray_changed.emit()
		return 15
	return 0


func on_crazy_straw_taken() -> float:
	var cs := get_drink_slot(&"crazy_straw")
	if cs != null and cs.is_overclocked:
		cs.tracked_value += 0.20
		tray_changed.emit()
		return 1.0 + cs.tracked_value
	return 1.0




func on_garden_cleared() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if is_garden_zero():
		return events

	var nat := get_drink_slot(&"hundred_percent_natural")
	if nat != null and nat.is_overclocked and not dropped_combo_this_garden and fruits_eaten_this_garden > 0:
		nat.tracked_value += 0.40
		tray_changed.emit()
		events.append({"text": "100%% NATURAL  X%.2f!" % (1.0 + nat.tracked_value), "color": Color.LIME_GREEN})

	return events


func try_use_pickle_save() -> bool:
	return false


# --- CORE STATS & SCORING MATH ---



func get_base_fruit_reward(_fruits_on_screen: int = 1, live_rocks: int = 0, timer_left: float = 0.0) -> int:
	var base: int = 1

	var hc := get_drink_slot(&"hot_cocoa")
	if hc != null:
		base += (10 if hc.is_overclocked else 5) * hc.stacks


	var ci := get_drink_slot(&"crushed_ice")
	if ci != null:
		base += (live_rocks * 3) + int(ci.tracked_value)


	var fr := get_drink_slot(&"free_refill")
	if fr != null:
		base += int(fr.tracked_value)

	var dd := get_drink_slot(&"dollar_daiquiri")
	if dd != null:
		base += int(dd.tracked_value)

	var s24 := get_drink_slot(&"syrup_24k")
	if s24 != null:
		base += int(s24.tracked_value)

	var ws := get_drink_slot(&"wrap_sheet")
	if ws != null:
		base += int(ws.tracked_value)

	var sb := get_drink_slot(&"stick_of_butter")
	if sb != null:
		base += int(sb.tracked_value)


	if has_drink(&"six_pack"):
		base += get_total_common_stacks()

	if has_drink(&"tip_jar"):
		base += floori(float(juice) * 0.5)

	if has_drink(&"espresso") and timer_left > 0.0:
		base += 6 * floori(timer_left)

	if has_drink(&"short_stack") and not is_garden_zero():
		base += 6 * (fruits_eaten_this_garden + 1)

	if has_drink(&"ice_pack") and armor_breaks_this_garden > 0:
		base += 6 * armor_breaks_this_garden

	return maxi(1, base)




func get_combo_step() -> int:
	return 1


func get_combo_cap() -> int:
	return 999999


func get_starting_combo() -> int:
	return get_drink_stacks(&"pickle_juice") if is_drink_overclocked(&"pickle_juice") else 0


func get_combo_floor() -> int:
	if is_drink_overclocked(&"pickle_juice"):
		return mini(get_starting_combo(), maxi(0, get_combo_cap() - 1))
	return 0



func get_compact_ratio() -> int:
	var c := get_drink_slot(&"concentrate")
	if c == null:
		return 1
	return 5 if c.is_overclocked else 2




func get_grid_dimensions() -> Vector2i:
	return _dims_for_boss_rule(active_boss_rule)


func get_next_grid_dimensions() -> Vector2i:
	if current_garden + 1 == next_boss_garden:
		ensure_upcoming_boss_rolled()
		return _dims_for_boss_rule(upcoming_boss_rule)
	return _dims_for_boss_rule("")



func get_base_passive_gps() -> float:
	return 0.0


# --- ECONOMY & REROLLS ---
func get_heads_chance() -> float:
	return 0.50

func trigger_reblend() -> void:
	reblend_count += 1
	go_back_garden_requested.emit()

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
