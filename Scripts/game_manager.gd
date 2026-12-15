extends Node

signal juice_changed(new_amount: int)
signal tray_changed
signal drink_overclocked(slot: DrinkSlot)
signal go_back_garden_requested

# --- CORE BASELINE CONSTANTS ---
const GRID_SIZE := Vector2i(24, 18)
const GOLD_VALUE := 5
const BOX_COST := 25
const G0_BOX_COST := 15
const VALVE_COST := 5
const DRIVE_THRU_REROLL_COST := 25
const MAX_TRAY_SLOTS := 3
const OC_COSTS: Array[int] = [50, 100]          # OC1 = $50, OC2 = $100
const SELL_REFUNDS: Array[int] = [15, 40, 90]
const BASE_TICK_SPEED: float = 0.145
const LARRY_FAVORS: Array[Dictionary] = [
	{"id": "max_fruit",  "name": "+1 Max Fruit",     "desc": "+1 permanent fruit on the board."},
	{"id": "max_armor",  "name": "+1 Max Armor",     "desc": "+1 permanent Armor charge per garden."},
	{"id": "combo_time", "name": "+0.5s Combo",      "desc": "+0.5s permanent Combo Timer window."},
	{"id": "int_cap",    "name": "+$5 Interest Cap", "desc": "+1 max Interest Gold (+$5) on Victory Lap."},
]

var favors_bought_this_run: int = 0
var bonus_interest_cap_golds: int = 0


var current_armor: int = 1


# Per-garden live state
var garden_score: int = 0
var current_combo: int = 0
var raw_tail_length: int = 0
var mid_garden_golds_eaten: int = 0


var boss_bag: Array[String] = []
var bosses_defeated: int = 0
var boss_time_remaining: float = 0.0

const BOSS_DEFS: Dictionary = {
	"vice":      {"name": "THE VICE",      "desc": "16x12 Arena + Double Rocks"},
	"desert":    {"name": "THE DESERT",    "desc": "30x22 Arena + 1 Max Fruit"},
	"rush":      {"name": "THE RUSH",      "desc": "+50% Speed + 60s Clock"},
	"molasses":  {"name": "THE MOLASSES",  "desc": "-50% Speed"},
	"glutton":   {"name": "THE GLUTTON",   "desc": "2x Tail Growth per Bite"},
	"pressure":  {"name": "THE PRESSURE",  "desc": "Half Combo Timer (min 2.0s)"},
	"shakedown": {"name": "THE SHAKEDOWN", "desc": "50%+ Gold Fruits — Eating Gold wipes $ to 0"},
	"no_armor":  {"name": "THE BREAKER",   "desc": "0 Armor for this garden"},
}
const ACTIVE_BOSS_IDS: Array[String] = ["vice", "desert", "rush", "molasses", "glutton", "pressure", "shakedown"]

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

# --- ARMOR & BOSS STATE ---

var bonus_max_armor: int = 0
var next_boss_garden: int = 5
var active_boss_rule: String = ""
var upcoming_boss_rule: String = ""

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
	current_garden = 0
	run_time = 0.0
	juice = 0
	reblend_count = 0
	drive_thru_visits = 0
	favors_bought_this_run = 0
	bonus_interest_cap_golds = 0

	tray.clear()
	has_valve = false
	valve_pity_rolls = 0
	bonus_max_armor = 0
	current_armor = 0

	boss_bag.clear()
	bosses_defeated = 0
	boss_time_remaining = 0.0
	next_boss_garden = 5
	active_boss_rule = ""
	upcoming_boss_rule = ""
	ensure_upcoming_boss_rolled()

	bonus_max_hp = 0
	bonus_max_fruits = 0
	bonus_gold_payout = 0
	bonus_unused_hp_payout = 0
	last_garden_unused_hp = 0
	bonus_free_rerolls = 0
	bonus_combo_timer = 0.0
	bonus_base_fruit = 0
	syrup_24k_x_bonus = 0.0

	total_juice_earned_this_run = 0
	total_juice_spent_this_run = 0
	total_rerolls_this_run = 0
	upgrades_purchased_this_run = 0
	fruits_eaten_this_run = 0
	golden_fruits_eaten_this_run = 0
	rocks_destroyed_this_run = 0
	times_died_this_run = 0
	bets_placed_this_run = 0
	correct_bets_this_run = 0

	last_garden_ending_combo = 0
	ability_charges.clear()
	equipped_abilities.clear()
	extended_reach_level = 0
	reset_for_new_garden()
	tray_changed.emit()


func reset_for_new_garden() -> void:
	garden_score = 0
	raw_tail_length = 0
	mid_garden_golds_eaten = 0
	current_armor = get_max_armor()
	current_combo = 0
	highest_combo_this_garden = 0
	fruits_eaten_this_garden = 0
	golden_fruits_eaten_this_garden = 0
	has_died_this_garden = false
	dropped_combo_this_garden = false
	lost_armor_this_garden = false
	armor_breaks_this_garden = 0
	unbroken_bites_this_garden = 0
	severed_segments_this_garden = 0
	garden_start_time = run_time
	passive_gps = 0.0
	burrow_is_active = false
	is_phasing = false

# --- CORE QUOTA, GROWTH & DISCRETE INTEREST ---
func get_fc_target(g: int) -> int:
	if g <= 0:
		return 1
	return 3 + int(ceil(float(g) * 0.75))

func get_effective_garden_goal(g: int) -> int:
	if g <= 0:
		return 3 # G0: 3 Gold Apples = $15
	return maxi(5, g)
func get_effective_growth_per_bite(g: int) -> float:
	if g <= 0:
		return 0.0
	return float(get_raw_growth_per_bite(g)) / get_oj_divisor()


func get_whole_milk_divisor() -> float:
	var stacks: int = get_drink_stacks(&"whole_milk")
	var step: float = 1.0 if is_drink_overclocked(&"whole_milk") else 0.5
	return 1.0 + (float(stacks) * step)


func get_victory_lap_gold_count() -> int:
	var clear_golds: int = 2 if not dropped_combo_this_garden else 1
	return clear_golds + get_interest_gold_count(juice)

# --- FLAT PRICING & STATS ---
func get_drink_buy_cost(drink: DrinkData, _is_g0: bool = false) -> int:
	return drink.base_cost if drink != null else 0 # $10 Drinks, $20 Valve, $50 Toys

func get_refresh_cost(refreshes_used: int) -> int:
	if refreshes_used < bonus_free_rerolls:
		return 0
	return DRIVE_THRU_REROLL_COST # $10 per Drive-Thru reroll

func get_larry_refresh_cost(refreshes_used: int) -> int:
	return get_refresh_cost(refreshes_used)

func get_larry_favor_cost() -> int:
	return 5 * (favors_bought_this_run + 1)

func roll_larry_favors(count: int = 3) -> Array[Dictionary]:
	var pool := LARRY_FAVORS.duplicate()
	pool.shuffle()
	return pool.slice(0, mini(count, pool.size()))

func buy_larry_favor(favor_id: String) -> Dictionary:
	var cost: int = get_larry_favor_cost()
	if not spend_juice(cost):
		return {"ok": false, "msg": "NOT ENOUGH $", "color": Color.ORANGE_RED}
	favors_bought_this_run += 1
	upgrades_purchased_this_run += 1
	match favor_id:
		"max_fruit":
			bonus_max_fruits += 1
			tray_changed.emit()
			return {"ok": true, "msg": "FAVOR: +1 MAX FRUIT!", "color": Color.LIME_GREEN}
		"max_armor":
			bonus_max_armor += 1
			current_armor = get_max_armor()
			tray_changed.emit()
			return {"ok": true, "msg": "FAVOR: +1 MAX ARMOR!", "color": Color.SKY_BLUE}
		"combo_time":
			bonus_combo_timer += 0.5
			tray_changed.emit()
			return {"ok": true, "msg": "FAVOR: +0.5s COMBO TIMER!", "color": Color.YELLOW}
		"int_cap":
			bonus_interest_cap_golds += 1
			tray_changed.emit()
			return {"ok": true, "msg": "FAVOR: +$5 INTEREST CAP!", "color": Color.GOLD}
	return {"ok": true, "msg": "FAVOR CLAIMED", "color": Color.CYAN}


func has_subspace_fold() -> bool:
	return is_drink_overclocked(&"warp_soda")

func get_ghost_cape_length() -> int:
	return 8 if is_drink_overclocked(&"choco_milk") else 0


func get_straw_gold_count() -> int:
	return 1 # Always 1 Gold ($5) inside The Straw


func _dims_for_boss_rule(rule_id: String) -> Vector2i:
	if rule_id == "vice":
		return Vector2i(16, 12)
	if rule_id == "desert":
		return Vector2i(30, 22)
	return GRID_SIZE # Fixed 24x18

func get_garden_rock_count(garden_number: int) -> int:
	if garden_number <= 0: # Fixed: was checking unused garden_num
		return 0
	var dims := get_grid_dimensions()
	var base_rocks: int = mini(50, garden_number * 2)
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
		"cash_out":
			add_juice(25)

# Safe shims for legacy UI calls until InformationPanel is trimmed
func reset_garden_hp() -> void:
	pass

func get_max_garden_hp() -> int:
	return 0

func get_drink_oc_level(id: StringName) -> int:
	var slot := get_drink_slot(id)
	return (slot.oc_level + 1) if slot != null else 0

func get_next_fangshot_cost(slot: DrinkSlot) -> int:
	if slot == null or slot.oc_level >= OC_COSTS.size():
		return 0
	return OC_COSTS[slot.oc_level]


func get_next_oc_desc(slot: DrinkSlot) -> String:
	if slot == null or slot.data == null or slot.oc_level >= slot.data.oc_descs.size():
		return ""
	return slot.data.oc_descs[slot.oc_level]

func get_sell_refund(slot: DrinkSlot) -> int:
	if slot == null:
		return 0
	return SELL_REFUNDS[clampi(slot.oc_level, 0, SELL_REFUNDS.size() - 1)]

func get_upgradable_drinks() -> Array[DrinkSlot]:
	var pool: Array[DrinkSlot] = []
	for slot: DrinkSlot in tray:
		if slot != null and slot.data != null and slot.oc_level < 2:
			pool.append(slot)
	return pool



# Called after the $10 Mystery Box buy-in is already paid
func claim_drive_thru_drink(drink: DrinkData, replace_idx: int = -1) -> Dictionary:
	if drink == null or has_drink(drink.id):
		return {"ok": false, "msg": "ALREADY OWNED", "color": Color.ORANGE_RED}

	var slot := DrinkSlot.new()
	slot.data = drink
	slot.stacks = 1
	slot.oc_level = 0

	var msg: String = "CLAIMED %s!" % drink.display_name.to_upper()
	if tray.size() < MAX_TRAY_SLOTS:
		tray.append(slot)
	elif replace_idx >= 0 and replace_idx < tray.size():
		var old_slot: DrinkSlot = tray[replace_idx]
		var refund: int = get_sell_refund(old_slot)
		add_juice(refund)
		tray[replace_idx] = slot
		msg = "SWAPPED -> %s  (+$%d REFUND)" % [drink.display_name.to_upper(), refund]
	else:
		return {"ok": false, "msg": "TRAY FULL", "color": Color.ORANGE_RED}

	upgrades_purchased_this_run += 1
	_sync_vital_caps_after_change()
	tray_changed.emit()
	return {"ok": true, "msg": msg, "color": Color.CYAN}

func buy_missing_valve() -> Dictionary:
	if has_valve:
		return {"ok": false, "msg": "ALREADY INSTALLED", "color": Color.ORANGE_RED}
	if not spend_juice(VALVE_COST):
		return {"ok": false, "msg": "NOT ENOUGH $", "color": Color.ORANGE_RED}
	has_valve = true
	upgrades_purchased_this_run += 1
	tray_changed.emit()
	return {"ok": true, "msg": "MISSING VALVE INSTALLED — LARRY'S OPEN!", "color": Color.GOLD}



# --- 10 STAT GETTERS ---
func get_effective_max_fruits() -> int:
	if active_boss_rule == "desert":
		return 1
	var count: int = 1 + bonus_max_fruits
	if get_drink_oc_level(&"popcorn") >= 3:
		count *= 2
	return maxi(1, count)

func get_max_armor() -> int:
	if active_boss_rule == "no_armor":
		return 0
	return maxi(1, 1 + bonus_max_armor)

func get_combo_window() -> float:
	var win: float = 5.0 + bonus_combo_timer
	if get_drink_oc_level(&"spaghetti_sauce") >= 2:
		win += 1.0
	if active_boss_rule == "pressure":
		win = maxf(3.0, win * 0.5)
	return win

func get_raw_growth_per_bite(g: int) -> int:
	if g <= 0:
		return 0
	var raw: int = g
	if active_boss_rule == "glutton":
		raw *= 2
	return raw


func get_oj_divisor() -> float:
	var oc: int = get_drink_oc_level(&"frozen_oj")
	if oc >= 2: return 3.0 # 1:3 compression
	if oc == 1: return 2.0 # 1:2 compression
	return 1.0

func get_max_physical_segments() -> int:
	return 150 if get_drink_oc_level(&"frozen_oj") >= 3 else 1500

func get_golden_fruit_chance(mult: float = 1.0) -> float:
	var bonus: float = 0.0
	if has_drink(&"bacon"):
		var oc: int = get_drink_oc_level(&"bacon")
		bonus = 0.40 if oc >= 3 else (0.25 if oc >= 2 else 0.15)
	var chance: float = (0.04 + bonus) * mult
	if active_boss_rule == "shakedown":
		chance = maxf(chance, 0.50)
	return clampf(chance, 0.0, 0.95)

func get_golden_fruit_payout() -> int:
	return 10 if get_drink_oc_level(&"bacon") >= 3 else GOLD_VALUE

func get_interest_gold_count(banked_cash: int) -> int:
	var cap_golds: int = 2 + bonus_interest_cap_golds
	if get_drink_oc_level(&"bacon") >= 2:
		cap_golds *= 2
	return mini(cap_golds, floori(float(banked_cash) / 25.0))

func has_free_wall_wrap() -> bool:
	return get_drink_oc_level(&"waffle") >= 1

func has_subspace_dive() -> bool:
	return get_drink_oc_level(&"waffle") >= 2

func has_subspace_erupt() -> bool:
	return get_drink_oc_level(&"waffle") >= 3

func get_base_tick_speed() -> float:
	var speed: float = BASE_TICK_SPEED
	if active_boss_rule == "rush": speed /= 1.5
	elif active_boss_rule == "molasses": speed *= 2.0
	return clampf(speed, 0.055, 0.36)

func get_slot_badge_text(slot: DrinkSlot) -> String:
	if slot == null or slot.data == null:
		return ""
	if slot.oc_level >= 2: return "OC2 (MAX)"
	if slot.oc_level == 1: return "OC1"
	return "BASE"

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


func buy_drink(drink: DrinkData, is_g0: bool = false) -> Dictionary:
	if not can_buy_drink(drink):
		return {"ok": false, "msg": "MAXED OUT", "color": Color.ORANGE_RED}
	var cost: int = get_drink_buy_cost(drink, is_g0)
	if not spend_juice(cost):
		return {"ok": false, "msg": "NOT ENOUGH $", "color": Color.ORANGE_RED}

	upgrades_purchased_this_run += 1

	if drink.id == &"missing_valve":
		has_valve = true
		tray_changed.emit()
		return {"ok": true, "msg": "VALVE INSTALLED — FANGSHI SHOT ONLINE!", "color": Color.GOLD}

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
	return {"ok": true, "msg": "BOUGHT %s" % drink.display_name.to_upper(), "color": Color.CYAN}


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
func is_boss_garden() -> bool:
	return active_boss_rule != ""


func is_boss_siren_garden() -> bool:
	return current_garden > 0 and current_garden == next_boss_garden - 1


func is_boss_door_locked_garden() -> bool:
	return current_garden > 0 and current_garden == next_boss_garden - 1


func get_boss_info(boss_id: String) -> Dictionary:
	return BOSS_DEFS.get(boss_id, {"name": "BOSS", "desc": ""})


func _draw_next_boss_id(target_garden: int) -> String:
	if boss_bag.is_empty():
		boss_bag = ACTIVE_BOSS_IDS.duplicate()
		boss_bag.shuffle()
	for i in range(boss_bag.size()):
		var candidate: String = boss_bag[i]
		if candidate == "no_armor" and target_garden < 8:
			continue
		boss_bag.remove_at(i)
		return candidate
	return boss_bag.pop_front()


func ensure_upcoming_boss_rolled() -> void:
	if upcoming_boss_rule == "":
		upcoming_boss_rule = _draw_next_boss_id(next_boss_garden)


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


func finalize_boss_victory() -> Dictionary:
	if not is_boss_garden():
		return {"was_boss": false}
	var beaten_id: String = active_boss_rule
	bosses_defeated += 1
	active_boss_rule = ""
	boss_time_remaining = 0.0

	var step: int = randi_range(3, 5) if current_garden >= 20 else randi_range(4, 6)
	next_boss_garden = current_garden + step
	upcoming_boss_rule = ""
	ensure_upcoming_boss_rolled()
	return {"was_boss": true, "boss_id": beaten_id}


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



func fangshi_shot_drink(slot: DrinkSlot) -> bool:
	if not has_valve or slot == null or slot.data == null or slot.oc_level >= 2:
		return false
	var cost: int = get_next_fangshot_cost(slot)
	if not spend_juice(cost):
		return false
	slot.oc_level += 1
	_sync_vital_caps_after_change()
	drink_overclocked.emit(slot)
	tray_changed.emit()
	return true


func _sync_vital_caps_after_change() -> void:
	fruits_remaining = 1
	current_armor = get_max_armor()
	_sync_lasso_ability()

func _sync_lasso_ability() -> void:
	if has_drink(&"spaghetti_sauce"):
		if not ("Lasso Larry" in equipped_abilities):
			equipped_abilities.append("Lasso Larry")
		if not ability_charges.has("Lasso Larry"):
			ability_charges["Lasso Larry"] = {"current": 1, "total": 1}
	else:
		equipped_abilities.erase("Lasso Larry")
		ability_charges.erase("Lasso Larry")



# --- HOOK EVENTS ---
func on_drive_thru_reroll() -> void:
	total_rerolls_this_run += 1
	var slot := get_drink_slot(&"free_refill")
	if slot != null:
		slot.tracked_value += float(12 if slot.is_overclocked else 8)
		tray_changed.emit()


func on_snake_eyes_bet() -> int:
	bets_placed_this_run += 1
	var refund: int = 0
	var slot := get_drink_slot(&"dollar_daiquiri")
	if slot != null:
		slot.tracked_value += float(15 if slot.is_overclocked else 10)
		if slot.is_overclocked:
			refund = 2
			add_juice(refund)
		tray_changed.emit()
	return refund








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


func restore_armor(amount: int = 1) -> bool:
	var max_a: int = get_max_armor()
	if amount <= 0 or current_armor >= max_a:
		return false
	current_armor = mini(max_a, current_armor + amount)
	return true


func consume_armor() -> bool:
	if current_armor <= 0:
		return false
	current_armor -= 1
	armor_breaks_this_garden += 1
	var first_loss: bool = not lost_armor_this_garden
	lost_armor_this_garden = true
	if first_loss:
		var ice := get_drink_slot(&"ice_pack")
		if ice != null and ice.is_overclocked:
			ice.tracked_value += 0.25
			tray_changed.emit()
	return true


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


func get_drink_x_multiplier(timer_left: float = 0.0) -> float:
	var x_mult: float = 1.0

	var nat := get_drink_slot(&"hundred_percent_natural")
	if nat != null and nat.is_overclocked:
		x_mult += nat.tracked_value

	var ice := get_drink_slot(&"ice_pack")
	if ice != null and ice.is_overclocked:
		x_mult += ice.tracked_value

	var cstr := get_drink_slot(&"crazy_straw")
	if cstr != null and cstr.is_overclocked:
		x_mult += cstr.tracked_value

	var hchips := get_drink_slot(&"house_chips")
	if hchips != null and hchips.is_overclocked:
		x_mult += hchips.tracked_value

	if is_drink_overclocked(&"syrup_24k"):
		x_mult += syrup_24k_x_bonus

	if is_drink_overclocked(&"six_pack"):
		x_mult += 0.08 * float(get_total_common_stacks())

	if is_drink_overclocked(&"broken_bottle") and severed_segments_this_garden > 0:
		x_mult += 0.02 * float(severed_segments_this_garden)

	if has_fold_space() and fold_space_bites_this_garden > 0:
		x_mult += 0.25 * float(fold_space_bites_this_garden)

	if is_drink_overclocked(&"espresso") and timer_left > 0.0:
		x_mult += 0.15 * timer_left

	return maxf(1.0, x_mult)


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



func register_drive_thru_visit() -> void:
	drive_thru_visits += 1


func is_garden_zero() -> bool:
	return current_garden == 0


func get_heads_chance() -> float:
	return 0.50

func get_box_cost() -> int:
	return G0_BOX_COST if is_garden_zero() else BOX_COST
	
	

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
