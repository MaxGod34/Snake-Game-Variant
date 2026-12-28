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


func roll_boss_toy_pair(gm: Node, count: int = 1) -> Array[DrinkData]:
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
	oc_desc: String,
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
	d.fangshi_desc = oc_desc
	d.oc_descs = [oc_desc]
	d.badge_targets = []
	d.badge_descs = []
	d.icon_path = icon_path
	all_drinks[id] = d


func _build_gen1_defaults() -> void:
	_make(&"popcorn", "Popcorn",
		"Multiball: Every 5th bite splits 2 mini-fruits (+0 tail).",
		"Double Harvest: Doubles Max Fruits & splits 2 minis every 3rd bite.",
		"res://Assets/PNGs/RotatingItemIcons/multiballicon.png")

	_make(&"fruit_punch", "Fruit Punch",
		"Forked Tongue: Auto-snipe aligned fruits up to 4 tiles ahead.",
		"Full Harpoon: Full-board rock-piercing snipe (+0 tail past 4 tiles).",
		"res://Assets/Icons/fruitpunchiconv1.png")

	_make(&"cherry_pie", "Cherry Pie",
		"Rook Sweep: Manual bites sweep full 4-way lanes (+0 tail).",
		"Queen Sweep: Manual bites sweep all 8 directions across the board.",
		"res://Assets/Icons/cherrypieiconv1.png")

	_make(&"broken_bottle", "Broken Bottle",
		"Tail Sever: Armor self-collision slices off your trailing tail.",
		"Harvest Comb: 3-tile fruit sweep (+0 tail); 15+ severed refunds +1 Armor.",
		"res://Assets/PNGs/UpgradeIcons/FracturedSelfIcon.png")

	_make(&"hot_dog", "Hot Dog",
		"CatDog Flip: Opposite tap (1 Armor) flips head-to-tail.",
		"Molting Snap: Flipping halves your body & pulls all fruits 2 tiles.",
		"res://Assets/hotdogiconv1.png")

	_make(&"waffle", "Waffle",
		"Free Wrap: 0-Armor wall-wrapping on all 4 edges.",
		"Subspace Burrow: Top/Bottom dive (2-bite CD); Left/Right erupts rocks & sweeps row.",
		"res://Assets/Icons/waffleiconv1.0.png")

	_make(&"ear_of_corn", "Ear of Corn",
		"Tail Skim: Moving alongside your solid tail pauses Combo Timer.",
		"Live Rail: Shaves tail, 3x3 reach & magnetically pulls fruits from 8 tiles.",
		"res://Assets/Icons/earofcorniconv1.png")

	_make(&"spaghetti_sauce", "Spaghetti Sauce",
		"Auto-Lasso: 1 charge (10-bite recharge). Snags a fruit at 0.12s.",
		"Bandolier: 3 charges (5-bite recharge), smashes nearest rock & Armor backup rope.",
		"res://Assets/PNGs/UpgradeIcons/LassoLarryIcon.png")

	_make(&"frozen_oj", "Frozen OJ Concentrate",
		"Light Pour: -1 tail growth per bite (4/bite).",
		"Deep Freeze: 3/bite growth, 60-seg cap & rock smashes refresh timer (+2 combo).",
		"res://Assets/Icons/PulpIconv2.png")

	_make(&"hot_sauce", "Hot Sauce",
		"Speed-Bite: Eating with >70% timer left adds +1 bonus combo step.",
		"Afterburner: Speed-Bites shave 2 tail & every 4th grants +1 Armor.",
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
