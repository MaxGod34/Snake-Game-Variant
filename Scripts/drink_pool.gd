class_name DrinkPool
extends RefCounted

const DRINKS_FOLDER := "res://Resources/Drinks/"

var all_drinks: Dictionary = {} # StringName -> DrinkData


func load_all_drinks() -> void:
	all_drinks.clear()
	_build_gen1_defaults()
	_load_resource_overrides()
	if all_drinks.has(&"hot_sauce"):
		all_drinks[&"hot_sauce"].enabled = false # Iced for now


func get_drink(id: StringName) -> DrinkData:
	return all_drinks.get(id, null)


func roll_boss_toy_pair(gm: Node, count: int = 2) -> Array[DrinkData]:
	var unowned: Array[DrinkData] = []
	for drink: DrinkData in all_drinks.values():
		if drink.enabled and drink.rarity == DrinkData.Rarity.COMMON and not gm.has_drink(drink.id):
			unowned.append(drink)
	unowned.shuffle()
	return unowned.slice(0, mini(count, unowned.size()))


func _make(
	id: StringName,
	display_name: String,
	base_desc: String,
	evo1_desc: String,
	evo2_desc: String,
	b1_target: float,
	b1_desc: String,
	b2_target: float,
	b2_desc: String,
	icon_path: String
) -> void:
	var d := DrinkData.new()
	d.id = id
	d.display_name = display_name
	d.rarity = DrinkData.Rarity.COMMON
	d.generation = 1
	d.enabled = true
	d.max_stacks = 1
	d.base_desc = base_desc
	d.fangshi_desc = evo1_desc
	d.oc_descs = [evo1_desc, evo2_desc]
	d.badge_targets = [b1_target, b2_target]
	d.badge_descs = [b1_desc, b2_desc]
	d.icon_path = icon_path
	all_drinks[id] = d


func _build_gen1_defaults() -> void:
	_make(&"popcorn", "Popcorn",
		"Multiball: Every 5th bite splits 2 mini-fruits (+0 tail).",
		"Kettle Corn: Every 3rd bite splits 2 mini-fruits (+0 tail).",
		"Double Harvest: Doubles Max Fruits & splits every 2nd bite.",
		10.0, "Eat 10 mini-fruits",
		3.0, "Eat 3 mini-fruits in a row",
		"res://Assets/PNGs/RotatingItemIcons/multiballicon.png")

	_make(&"fruit_punch", "Fruit Punch",
		"Forked Tongue: Auto-snipe aligned fruits up to 4 tiles ahead.",
		"Harpoon: 8-tile snipe that pierces straight through rocks.",
		"Full Flick: Full row/col piercing snipe (+0 tail past 4 tiles).",
		10.0, "Land 10 Tongue Snipes",
		6.0, "Land 6 Harpoons through rocks",
		"res://Assets/PNGs/UpgradeIcons/BananaBountyIcon.png")

	_make(&"cherry_pie", "Cherry Pie",
		"Short Cross: Manual bites fire a 4-tile 4-way pulse (+0 tail).",
		"Rook Sweep: Full-board 4-way lanes (+0 tail).",
		"Queen Sweep: Full-board 8-way fruit sweep.",
		6.0, "Catch 6 bonus fruits with Cross",
		3.0, "Hit 3 multi-fruit Rook Sweeps",
		"res://Assets/PNGs/UpgradeIcons/DazzlePieIcon.png")

	_make(&"broken_bottle", "Broken Bottle",
		"Tail Sever: Armor self-collision slices off your trailing tail.",
		"Comb: Severed segments sweep all fruits within 2 tiles (+0 tail).",
		"Harvest Comb: 3-tile sweep; severing 15+ segments grants +1 Armor.",
		35.0, "Sever 35 total tail tiles",
		5.0, "Sweep 5 fruits with severed tail",
		"res://Assets/PNGs/UpgradeIcons/FracturedSelfIcon.png")

	_make(&"tail_feather", "Tail Feather",
		"CatDog Flip: Opposite tap (1 Armor) flips head-to-tail.",
		"Snap Flip: Flipping pulls all fruits 2 tiles toward you + 3-step phase.",
		"Molting Flip: Flipping cuts your physical body length in half.",
		5.0, "Eat 5 fruits within 1.5s of flipping",
		3.0, "Flip 3 times in a single garden",
		"res://Assets/PNGs/UpgradeIcons/PhoenixDawnIcon.png")

	_make(&"waffle", "Waffle",
		"Free Wrap: 0-Armor wall-wrapping on all 4 edges.",
		"Subspace Dive: Top/Bottom wraps dive under (2-bite surface recharge).",
		"Subspace Erupt: Left/Right surfacing clears rock & sweeps entire row.",
		5.0, "Grab 5 fruits right after wrapping",
		5.0, "Breach onto 5 fruits from Subspace",
		"res://Assets/Icons/waffleiconv1.0.png")

	_make(&"ear_of_corn", "Ear of Corn",
		"Tail Skim: Moving alongside your solid tail pauses Combo Timer.",
		"Belt Sander: Skimming shaves 1 tile every 3 steps + 3x3 reach.",
		"Live Rail: Skim sparks magnetically pull fruits from 8 tiles away.",
		4.0, "Hold 4.0s total Tail-Skim pause",
		15.0, "Shed 15 tail tiles via skimming",
		"res://Assets/Icons/earofcorniconv1.png")

	_make(&"spaghetti_sauce", "Spaghetti Sauce",
		"Auto-Lasso: Holds 1 charge (manual Space or clutch auto-save). Recharges every 10 bites.",
		"Quickdraw: Recharges every 5 bites & destroys the nearest rock on pull.",
		"Armor Rope: When empty, Auto-Lasso spends 1 Armor to save your combo.",
		3.0, "Save a dying timer (<1.2s) 3 times",
		8.0, "Fire Lasso 8 times total",
		"res://Assets/PNGs/UpgradeIcons/LassoLarryIcon.png")

	_make(&"frozen_oj", "Frozen OJ Concentrate",
		"Light Pour: -1 tail growth per bite (4/bite, 8 on Glutton).",
		"Heavy Pour: -2 tail growth per bite (3/bite) & Armor rock smashes add +1 combo.",
		"Deep Freeze: Hard cap of 60 physical segments (maxes at 20 bites) & rock smashes add +2.",
		4.0, "Smash 4 rocks with Armor",
		6.0, "Smash 6 rocks for combo steps",
		"res://Assets/Icons/PulpIconv2.png")

	_make(&"hot_sauce", "Hot Sauce",
		"Speed-Bite: Eating with >70% timer left adds +1 bonus combo step.",
		"Burn Off: Speed-Bites also shave 2 physical tail segments.",
		"Afterburner: Every 4th Speed-Bite restores +1 persistent Armor.",
		8.0, "Land 8 Speed-Bites (>70% timer)",
		12.0, "Land 12 Burn-Off Speed-Bites",
		"res://Assets/PNGs/UpgradeIcons/AfterburnerIcon.png")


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
