extends Node

signal juice_changed(new_amount: int)
signal pulp_bundle_recorded(bundle: PulpBundleData)
signal go_back_garden_requested
signal set_awakened(set_id: int, title: String, description: String)

# --- NAKED BASELINE CONSTANTS ---
const BASE_GRID_W: int = 20
const BASE_GRID_H: int = 15
const MIN_GRID_W: int = 12
const MIN_GRID_H: int = 10
const BASE_FRUIT_REWARD: int = 5
const BASE_MAX_FRUITS: int = 1
const BASE_TICK_SPEED: float = 0.20
const BASE_COMBO_WINDOW: float = 4.5
const BASE_INTEREST_CAP: int = 5
const BASE_BETS_PER_VISIT: int = 3
const BASE_EXTRA_LIVES: int = 3

const SET_AWAKENING_INFO: Dictionary = {
	PulpBundleData.BundleSet.MULTIBALL: {
		"required": 3, "title": "MULTIBALL AWAKENED",
		"desc": "x1.25 Base fruit reward (+0.25x per Max Fruit on board)."
	},
	PulpBundleData.BundleSet.PHASE_SLICE: {
		"required": 3, "title": "PHASE SLICE AWAKENED",
		"desc": "Phasing through your body severs your tail; +0.05x Base per severed segment this garden."
	},
	PulpBundleData.BundleSet.FOLD_SPACE: {
		"required": 2, "title": "FOLD SPACE AWAKENED",
		"desc": "x1.0 Base (+0.25x per fruit eaten after burrowing this garden)."
	},
	PulpBundleData.BundleSet.EXTENDED_REACH: {
		"required": 2, "title": "WIDE NET AWAKENED",
		"desc": "5x5 fruit pickup reach and +2.5s Combo timer."
	},
}

const VOUCHERS: Dictionary = {
	"fruit_basket": { "name": "Fruit Basket", "cost": 8, "requires": "", "desc": "2x Max Fruits on screen." },
	"multiball":    { "name": "Multiball", "cost": 12, "requires": "fruit_basket", "desc": "2x Max Fruits again (4x total)." },
	"edge_lord":    { "name": "Edge Lord", "cost": 8, "requires": "", "desc": "Expand arena +4W, +3H." },
	"open_range":   { "name": "Open Range", "cost": 12, "requires": "edge_lord", "desc": "Expand arena another +4W, +3H." },
	"eye_beholder": { "name": "Eye of the Beholder", "cost": 8, "requires": "", "desc": "+2 L on every Golden Fruit." },
	"midas_touch":  { "name": "Midas Touch", "cost": 12, "requires": "eye_beholder", "desc": "+6% Golden Fruit chance & 2x Gold Litres." },
	"clover":       { "name": "Four Leaf Clover", "cost": 8, "requires": "", "desc": "+8% Snake Eyes Heads odds." },
	"loaded_dice":  { "name": "Loaded Dice", "cost": 12, "requires": "clover", "desc": "Snake Eyes wins pay +50% & +1 Free Refresh." },
	"clearance":    { "name": "Clearance Rack", "cost": 8, "requires": "", "desc": "-1 L off all Drive-Thru cards (min 1 L)." },
	"wholesale":    { "name": "Wholesale", "cost": 12, "requires": "clearance", "desc": "-2 L total off Drive-Thru cards & half-price Refreshes." },
	"seed_money":   { "name": "Seed Money", "cost": 8, "requires": "", "desc": "+3 L Bankroll Interest cap." },
	"money_tree":   { "name": "Money Tree", "cost": 12, "requires": "seed_money", "desc": "+5 L Bankroll Interest cap." },
}

const DEBUFFS: Dictionary = {
	"overclock":  { "name": "Overclock",  "desc": "+25% snake movement speed." },
	"rockslide":  { "name": "Rockslide",  "desc": "2x total rocks on the board." },
	"short_fuse": { "name": "Short Fuse", "desc": "-1.0s Combo window (min 1.5s)." },
	"goal_tax":   { "name": "Goal Tax",   "desc": "+40% to all future score goals." },
	"dry_spell":  { "name": "Dry Spell",  "desc": "-2 L Interest cap & +1 L Refresh cost." },
	"cold_table": { "name": "Cold Table", "desc": "-1 Snake Eyes bet per Back Counter visit." },
}

# --- RUN STATE ---
var stand_pool: PulpStandPool = PulpStandPool.new()
var current_garden: int = 1
var run_time: float = 0.0
var juice: int = 0
var extra_lives: int = BASE_EXTRA_LIVES
var reblend_count: int = 0
var drive_thru_visits: int = 0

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
var current_combo: int = 0
var highest_combo_this_garden: int = 0
var fruits_eaten_this_garden: int = 0
var golden_fruits_eaten_this_garden: int = 0
var has_died_this_garden: bool = false
var garden_start_time: float = 0.0
var passive_gps: float = 0.0

# --- ACTIVE ABILITIES & CHARGES ---
var ability_charges: Dictionary = {} # "Phase Shift" -> {"current": 2, "total": 2}
var equipped_abilities: Array[String] = []
var burrow_is_active: bool = false
var is_phasing: bool = false
var chroma_scales_enabled: bool = true

# --- OWNED BUNDLES, TAGS, VOUCHERS, DEBUFFS ---
var claimed_pulp_bundles: Dictionary = {} # id -> count
var pulp_bundle_history: Array[PulpBundleData] = []
var awakened_sets: Dictionary = {}        # BundleSet -> true
var owned_tags: Dictionary = {}           # StringName -> count

var owned_vouchers: Dictionary = {}
var active_voucher_id: String = ""
var last_voucher_cycle: int = -1
var debuff_stacks: Dictionary = {}

# --- ADDITIVE BUNDLE STATS (MATCHES PulpBundleData.gd) ---
var bundle_base_fruit_bonus: int = 0
var bundle_combo_step_bonus: int = 0
var bundle_combo_timer_bonus: float = 0.0
var bundle_max_fruits_bonus: int = 0
var bundle_speed_mult: float = 1.0
var bundle_gold_chance_bonus: float = 0.0
var bundle_flat_rocks_bonus: int = 0
var bundle_ghost_tail_segments: int = 0
var extended_reach_level: int = 0
var phase_clear_permanent_bonus: int = 0 # Scales when ending a garden with 0 Phase charges

func _ready() -> void:
	stand_pool.load_all_bundles()

func start_game() -> void:
	reset_run_state()
	SceneTransition.transition_to("res://Scenes/main.tscn", "spiral")
	get_tree().paused = false

func reset_run_state() -> void:
	current_garden = 1
	run_time = 0.0
	juice = 0
	extra_lives = BASE_EXTRA_LIVES
	reblend_count = 0
	drive_thru_visits = 0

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

	claimed_pulp_bundles.clear()
	pulp_bundle_history.clear()
	awakened_sets.clear()
	owned_tags.clear()
	ability_charges.clear()
	equipped_abilities.clear()

	bundle_base_fruit_bonus = 0
	bundle_combo_step_bonus = 0
	bundle_combo_timer_bonus = 0.0
	bundle_max_fruits_bonus = 0
	bundle_speed_mult = 1.0
	bundle_gold_chance_bonus = 0.0
	bundle_flat_rocks_bonus = 0
	bundle_ghost_tail_segments = 0
	extended_reach_level = 0
	phase_clear_permanent_bonus = 0

	owned_vouchers.clear()
	active_voucher_id = ""
	last_voucher_cycle = -1
	debuff_stacks = {
		"overclock": 0, "rockslide": 0, "short_fuse": 0,
		"goal_tax": 0, "dry_spell": 0, "cold_table": 0,
	}
	roll_voucher_for_cycle(0)
	reset_for_new_garden()

func reset_for_new_garden() -> void:
	current_combo = 0
	highest_combo_this_garden = 0
	fruits_eaten_this_garden = 0
	golden_fruits_eaten_this_garden = 0
	has_died_this_garden = false
	garden_start_time = run_time
	passive_gps = 0.0
	burrow_is_active = false
	is_phasing = false

# --- TAGS & ABILITIES ---
func has_tag(tag: StringName) -> bool:
	return owned_tags.get(tag, 0) > 0

func get_tag_count(tag: StringName) -> int:
	return int(owned_tags.get(tag, 0))

func add_ability_charges(ability_key: String, amount: int) -> void:
	if amount <= 0:
		return
	if not ability_charges.has(ability_key):
		equipped_abilities.append(ability_key)
		ability_charges[ability_key] = {"current": amount, "total": amount}
	else:
		ability_charges[ability_key].total += amount
		ability_charges[ability_key].current += amount

# --- APPLYING BUNDLES & AWAKENINGS ---
func apply_bundle_immediately(bundle: PulpBundleData) -> void:
	if bundle == null:
		return
	claimed_pulp_bundles[bundle.id] = claimed_pulp_bundles.get(bundle.id, 0) + 1
	pulp_bundle_history.append(bundle)
	upgrades_purchased_this_run += 1
	pulp_bundle_recorded.emit(bundle)

	bundle_base_fruit_bonus += bundle.base_fruit_bonus
	bundle_combo_step_bonus += bundle.combo_step_bonus
	bundle_combo_timer_bonus += bundle.combo_timer_bonus
	bundle_max_fruits_bonus += bundle.max_fruits_bonus
	if bundle.speed_mult != 1.0:
		bundle_speed_mult *= bundle.speed_mult
	bundle_gold_chance_bonus += bundle.gold_chance_bonus
	bundle_flat_rocks_bonus += bundle.flat_rocks_bonus
	bundle_ghost_tail_segments += bundle.ghost_tail_segments
	extended_reach_level += bundle.pickup_reach_bonus

	add_ability_charges("Phase Shift", bundle.phase_charges)
	add_ability_charges("Burrow", bundle.burrow_charges)
	# Optional once you add tenderizer_charges to PulpBundleData:
	# add_ability_charges("Tenderizer", bundle.tenderizer_charges)

	for tag: StringName in bundle.tags:
		owned_tags[tag] = owned_tags.get(tag, 0) + 1
		if tag == &"lasso_active":
			add_ability_charges("Lasso Larry", 1)

	check_set_awakening(bundle.set_id)

func get_owned_piece_count_for_set(set_id: int) -> int:
	if set_id == PulpBundleData.BundleSet.NONE:
		return 0
	var distinct: Dictionary = {}
	for b: PulpBundleData in pulp_bundle_history:
		if b.set_id == set_id:
			distinct[b.id] = true
	return distinct.size()

func is_set_awakened(set_id: int) -> bool:
	return awakened_sets.get(set_id, false)

func check_set_awakening(set_id: int) -> void:
	if set_id == PulpBundleData.BundleSet.NONE or awakened_sets.has(set_id):
		return
	var info: Dictionary = SET_AWAKENING_INFO.get(set_id, {})
	if info.is_empty():
		return
	if get_owned_piece_count_for_set(set_id) >= int(info.get("required", 3)):
		awakened_sets[set_id] = true
		set_awakened.emit(set_id, info.get("title", "SET AWAKENED!"), info.get("desc", ""))

# --- CORE SCORING MATH: (Base * Awakening Mults) * Combo ---
func get_base_fruit_reward() -> int:
	return maxi(1, BASE_FRUIT_REWARD + bundle_base_fruit_bonus + phase_clear_permanent_bonus)

func get_combo_step() -> int:
	return maxi(1, 1 + bundle_combo_step_bonus)

func get_awakening_base_multiplier(fold_space_bites: int = 0, severed_segments: int = 0) -> float:
	var mult: float = 1.0
	if is_set_awakened(PulpBundleData.BundleSet.MULTIBALL):
		mult *= 1.25 + (0.25 * float(get_effective_max_fruits()))
	if is_set_awakened(PulpBundleData.BundleSet.FOLD_SPACE) and fold_space_bites > 0:
		mult *= 1.0 + (0.25 * float(fold_space_bites))
	if is_set_awakened(PulpBundleData.BundleSet.PHASE_SLICE) and severed_segments > 0:
		mult *= 1.0 + (0.05 * float(severed_segments))
	return mult

func get_base_passive_gps() -> float:
	return 0.0

func get_effective_pickup_reach() -> int:
	if is_set_awakened(PulpBundleData.BundleSet.EXTENDED_REACH):
		return maxi(2, extended_reach_level) # 2 -> 5x5 grid
	return extended_reach_level

# --- ENDLESS SCALING & RE-BLEND ---
func get_effective_garden_goal(garden_num: int) -> int:
	var raw: float = 25.0 * pow(1.55, garden_num - 1) * pow(1.40, debuff_stacks.get("goal_tax", 0))
	if raw < 100.0: return int(round(raw / 5.0) * 5.0)
	if raw < 1000.0: return int(round(raw / 25.0) * 25.0)
	if raw < 10000.0: return int(round(raw / 100.0) * 100.0)
	if raw < 100000.0: return int(round(raw / 500.0) * 500.0)
	return int(round(raw / 5000.0) * 5000.0)

func get_grid_dimensions() -> Vector2i:
	var w := BASE_GRID_W - (reblend_count * 2)
	var h := BASE_GRID_H - (reblend_count * 2)
	if has_voucher("edge_lord"): w += 4; h += 3
	if has_voucher("open_range"): w += 4; h += 3
	return Vector2i(maxi(MIN_GRID_W, w), maxi(MIN_GRID_H, h))

func get_garden_rock_count(garden_num: int) -> int:
	var dims := get_grid_dimensions()
	var base_rocks: int = (9 + garden_num) + bundle_flat_rocks_bonus + (reblend_count * 6)
	var mult: int = 1 << debuff_stacks.get("rockslide", 0)
	var hard_cap: int = floori(float(dims.x * dims.y) * 0.38)
	return clampi(base_rocks * mult, 0, hard_cap)

func get_base_tick_speed() -> float:
	var overclock_stacks: int = debuff_stacks.get("overclock", 0)
	var speed: float = BASE_TICK_SPEED * bundle_speed_mult
	speed /= pow(1.25, overclock_stacks)
	speed /= pow(1.12, reblend_count)
	return clampf(speed, 0.055, 1.0)

func get_combo_window() -> float:
	var bonus: float = bundle_combo_timer_bonus + (2.5 if is_set_awakened(PulpBundleData.BundleSet.EXTENDED_REACH) else 0.0)
	var penalty: float = float(debuff_stacks.get("short_fuse", 0)) * 1.0
	return maxf(1.5, BASE_COMBO_WINDOW + bonus - penalty)

func get_effective_max_fruits() -> int:
	var base_f: int = BASE_MAX_FRUITS + bundle_max_fruits_bonus
	var mult: int = 1
	if has_voucher("fruit_basket"): mult *= 2
	if has_voucher("multiball"): mult *= 2
	return maxi(1, base_f * mult)

func get_ghost_tail_length() -> int:
	return bundle_ghost_tail_segments

func get_golden_fruit_chance() -> float:
	var chance: float = 0.05 + bundle_gold_chance_bonus
	if has_voucher("midas_touch"):
		chance += 0.06
	return clampf(chance, 0.0, 1.0)

# --- ECONOMY, PUNCH CARD & RE-BLEND ---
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

func get_interest_cap() -> int:
	var cap: int = BASE_INTEREST_CAP
	if has_voucher("seed_money"): cap += 3
	if has_voucher("money_tree"): cap += 5
	cap -= debuff_stacks.get("dry_spell", 0) * 2
	return maxi(0, cap)

func collect_interest() -> int:
	var cap := get_interest_cap()
	if cap <= 0 or juice < 5:
		return 0
	var earned := mini(cap, floori(float(juice) / 5.0))
	if earned > 0:
		add_juice(earned)
	return earned

func register_drive_thru_visit() -> void:
	drive_thru_visits += 1
	var cycle: int = floori(float(drive_thru_visits - 1) / 3.0)
	roll_voucher_for_cycle(cycle)

func trigger_reblend() -> void:
	reblend_count += 1
	go_back_garden_requested.emit()

func get_stand_card_cost(tier: int) -> int:
	var base_cost: int = 4 if tier == PulpBundleData.Tier.COMMON else 8
	var discount: int = 2 if has_voucher("wholesale") else (1 if has_voucher("clearance") else 0)
	return maxi(1, base_cost - discount)

func get_back_counter_cost(tier: int) -> int:
	# Luxury markup for targeted set completion
	return 10 if tier == PulpBundleData.Tier.COMMON else 16

func get_refresh_cost(refreshes_used_this_visit: int) -> int:
	var free_rolls: int = 1 + (1 if has_voucher("loaded_dice") else 0)
	if refreshes_used_this_visit < free_rolls:
		return 0
	var paid_step: int = (refreshes_used_this_visit - free_rolls) + 1
	var cost: int = floori(float(paid_step * (paid_step + 1)) / 2.0) + debuff_stacks.get("dry_spell", 0)
	if has_voucher("wholesale"):
		cost = maxi(1, floori(float(cost) * 0.5))
	return cost

func get_max_bets_per_visit() -> int:
	return maxi(0, BASE_BETS_PER_VISIT - debuff_stacks.get("cold_table", 0))

func get_heads_chance() -> float:
	return 0.50 + (0.08 if has_voucher("clover") else 0.0)

# --- VOUCHERS & 5-GARDEN CURSES ---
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
	if not spend_juice(cost):
		return false
	owned_vouchers[active_voucher_id] = true
	return true

func roll_debuff_choices(count: int = 3) -> Array[String]:
	var eligible: Array[String] = []
	for id in DEBUFFS.keys():
		match id:
			"overclock":
				if get_base_tick_speed() > 0.061: eligible.append(id)
			"rockslide":
				if debuff_stacks.get("rockslide", 0) < 3: eligible.append(id)
			"short_fuse":
				if (BASE_COMBO_WINDOW - float(debuff_stacks.get("short_fuse", 0))) > 1.51: eligible.append(id)
			"dry_spell":
				if get_interest_cap() > 0: eligible.append(id)
			"cold_table":
				if get_max_bets_per_visit() > 0: eligible.append(id)
			_:
				eligible.append(id)
	eligible.shuffle()
	return eligible.slice(0, mini(count, eligible.size()))

func apply_debuff(id: String) -> void:
	debuff_stacks[id] = debuff_stacks.get(id, 0) + 1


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
