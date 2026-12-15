class_name DrinkPool
extends RefCounted

const DRINKS_FOLDER := "res://Resources/Drinks/"

var all_drinks: Dictionary = {} # StringName -> DrinkData


func load_all_drinks() -> void:
	all_drinks.clear()
	_build_gen1_defaults()
	_load_resource_overrides()


func get_drink(id: StringName) -> DrinkData:
	return all_drinks.get(id, null)


func roll_drive_thru_single(gm: Node, seen_ids: Array[StringName] = []) -> DrinkData:
	var unowned: Array[DrinkData] = []
	for drink: DrinkData in all_drinks.values():
		if drink.enabled and drink.rarity == DrinkData.Rarity.COMMON and not gm.has_drink(drink.id):
			unowned.append(drink)
	if unowned.is_empty():
		return null

	var fresh: Array[DrinkData] = unowned.filter(func(d): return not (d.id in seen_ids))
	return fresh.pick_random() if not fresh.is_empty() else unowned.pick_random()


func roll_valve_appearance(gm: Node) -> bool:
	if gm.has_valve or gm.is_garden_zero():
		return false
	var pity_chance: float = clampf(0.25 + (float(gm.valve_pity_rolls) * 0.25), 0.25, 1.0)
	if randf() < pity_chance:
		gm.valve_pity_rolls = 0
		return true
	gm.valve_pity_rolls += 1
	return false


func _make(
	id: StringName,
	display_name: String,
	rarity: DrinkData.Rarity,
	base_cost: int,
	base_desc: String,
	oc1: String = "",
	oc2: String = "",
	icon_path: String = ""
) -> void:
	var d := DrinkData.new()
	d.id = id
	d.display_name = display_name
	d.rarity = rarity
	d.generation = 1
	d.enabled = true
	d.max_stacks = 1
	d.base_cost = base_cost
	d.fangshi_cost = 50
	d.base_desc = base_desc
	d.fangshi_desc = oc1
	d.oc_descs = [oc1, oc2]
	all_drinks[id] = d
	d.icon_path = icon_path


func _build_gen1_defaults() -> void:
	_make(&"missing_valve", "Missing Valve", DrinkData.Rarity.KEY_ITEM, 5,
		"Fixes Larry's Pack-a-Punch machine for OC1 ($50) & OC2 ($100).", "", "",
		"res://Assets/PNGs/UpgradeIcons/PulpReactorIcon.png")

	# --- THE 10 SUPED-UP MYSTERY BOX TOYS ($25 BOX -> $50 OC1 -> $100 OC2) ---
	_make(&"popcorn", "Popcorn", DrinkData.Rarity.COMMON, 25,
		"Multiball: Every 3rd bite splits 2 mini-fruits (+0 tail).",
		"Every 2nd bite splits 2 mini-fruits that can roll Gold.",
		"Double your total Max Fruits on the board.",
		"res://Assets/PNGs/UpgradeIcons/PopRocksIcon.png")

	_make(&"fruit_punch", "Fruit Punch", DrinkData.Rarity.COMMON, 25,
		"Forked Tongue: Auto-snipe aligned fruits up to 4 tiles ahead.",
		"Harpoon: 8-tile snipe that pierces straight through rocks.",
		"Full row/col piercing flick; snipes past 4 tiles add +0 tail.",
		"res://Assets/PNGs/UpgradeIcons/JuicePressIcon.png")

	_make(&"cherry_pie", "Cherry Pie", DrinkData.Rarity.COMMON, 25,
		"Short Cross: Manual bites fire a 4-tile 4-way pulse (+0 tail).",
		"Rook Sweep: Full-board 4-way lanes (+0 tail).",
		"Queen Sweep: Full-board 8-way lanes; shatters 1st rock per lane.",
		"res://Assets/PNGs/UpgradeIcons/DazzlePieIcon.png")

	_make(&"broken_bottle", "Broken Bottle", DrinkData.Rarity.COMMON, 25,
		"Tail Sever: Armor self-collision cleanly slices off your trailing tail.",
		"Severed segments sweep all fruits within 2 tiles (+0 tail).",
		"3-tile sweep; severing 15+ segments refunds +1 Armor.",
		"res://Assets/PNGs/UpgradeIcons/FracturedSelfIcon.png")

	_make(&"tail_feather", "Tail Feather", DrinkData.Rarity.COMMON, 25,
		"CatDog Flip: Tap opposite direction (1 Armor) to flip head-to-tail.",
		"Flipping rerolls the entire fruit board with 2x Gold odds.",
		"Flipping cuts your physical body length in half.",
		"res://Assets/PNGs/UpgradeIcons/PhoenixDawnIcon.png")

	_make(&"waffle", "Waffle", DrinkData.Rarity.COMMON, 25,
		"Free Wrap: 0-Armor wall-wrapping on all 4 edges.",
		"Subspace Dive: Top/Bottom wraps dive under the board; Left/Right exit.",
		"Subspace Erupt: Surfacing clears the landing rock & sweeps that entire row.",
		"res://Assets/PNGs/UpgradeIcons/WormholeIcon.png")

	_make(&"ear_of_corn", "Ear of Corn", DrinkData.Rarity.COMMON, 25,
		"Tail Skim: Moving alongside your solid tail pauses the Combo Timer.",
		"Skimming shaves 1 tail segment every 3 steps & grants 3x3 reach.",
		"Skim sparks magnetically pull fruits from up to 8 tiles away.",
		"res://Assets/PNGs/UpgradeIcons/SovereignTrailIcon.png")

	_make(&"spaghetti_sauce", "Spaghetti Sauce", DrinkData.Rarity.COMMON, 25,
		"Larry's Lasso: 1 active grab (Space); recharges every 10 fruits.",
		"Halves recharge to 5 fruits & +1.0s Combo Timer.",
		"Auto-Lasso: Automatically snatches a fruit right before Combo drops.",
		"res://Assets/PNGs/UpgradeIcons/LassoLarryIcon.png")

	_make(&"frozen_oj", "Frozen OJ Concentrate", DrinkData.Rarity.COMMON, 25,
		"1:2 Tail Compression (half the physical tail growth).",
		"1:3 Tail Compression & Armor rock smashes count as +1 combo.",
		"Hard cap of 150 physical segments & Armor rock smashes count as +2.",
		"res://Assets/PNGs/UpgradeIcons/DietSlithIcon.png")

	_make(&"bacon", "Bacon", DrinkData.Rarity.COMMON, 25,
		"+15% Gold odds & 1st fruit eaten in a garden pays 2x if Gold.",
		"Double Interest Cap & +25% Gold odds.",
		"All Gold Fruits pay $10 & +40% Gold odds.",
		"res://Assets/PNGs/UpgradeIcons/GoldenGlazeIcon.png")


func _load_resource_overrides() -> void:
	if not DirAccess.dir_exists_absolute(DRINKS_FOLDER):
		return
	var dir := DirAccess.open(DRINKS_FOLDER)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".tres"):
			var res := load(DRINKS_FOLDER + fname)
			if res is DrinkData and res.id != &"" and all_drinks.has(res.id):
				all_drinks[res.id] = res
		fname = dir.get_next()
	dir.list_dir_end()
