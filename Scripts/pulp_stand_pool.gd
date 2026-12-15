class_name PulpStandPool
extends RefCounted

var all_bundles: Array[PulpBundleData] = []


func load_all_bundles() -> void:
	all_bundles.clear()

	# 1. FOLD SPACE (Walls)
	all_bundles.append(_make({
		"id": &"burrow", "name": "Burrow",
		"set": PulpBundleData.BundleSet.FOLD_SPACE,
		"icon": "res://Assets/PNGs/UpgradeIcons/BurrowIcon.png",
		"desc": "+2 auto wall-wrap charges per garden.",
		"burrow_charges": 2,
	}))
	all_bundles.append(_make({
		"id": &"tunnel_vision", "name": "Tunnel Vision",
		"set": PulpBundleData.BundleSet.FOLD_SPACE,
		"icon": "res://Assets/PNGs/UpgradeIcons/FoldSpaceIcon.png",
		"desc": "+1 Burrow charge. Wall-wrapping refreshes your Combo Timer.",
		"burrow_charges": 1, "tags": [&"burrow_refresh"],
	}))

	# 2. PHASE SLICE (Tail)
	all_bundles.append(_make({
		"id": &"phase_shift", "name": "Phase Shift",
		"set": PulpBundleData.BundleSet.PHASE_SLICE,
		"icon": "res://Assets/PNGs/UpgradeIcons/PhaseShiftIcon.png",
		"desc": "+2 auto tail-phase charges per garden.",
		"phase_charges": 2,
	}))
	all_bundles.append(_make({
		"id": &"ghost_tail", "name": "Ghost Tail",
		"set": PulpBundleData.BundleSet.PHASE_SLICE,
		"icon": "res://Assets/PNGs/UpgradeIcons/GhostTailIcon.png",
		"desc": "Back 6 segments of your tail are non-lethal.",
		"ghost_tail": 6,
	}))

	# 3. MULTIBALL (Fruit Density)
	all_bundles.append(_make({
		"id": &"split_pea", "name": "Split Pea",
		"set": PulpBundleData.BundleSet.MULTIBALL,
		"icon": "res://Assets/PNGs/UpgradeIcons/ExoticSeedsIcon.png",
		"desc": "First fruit eaten each garden spawns +1 bonus fruit for that room.",
		"tags": [&"split_pea"],
	}))
	all_bundles.append(_make({
		"id": &"overripe", "name": "Overripe",
		"set": PulpBundleData.BundleSet.MULTIBALL,
		"icon": "res://Assets/PNGs/UpgradeIcons/FertileGroundIcon.png",
		"desc": "+1 Max Fruit on the board permanently.",
		"max_fruits": 1,
	}))

	# 4. WIDE NET (Reach & Window)
	all_bundles.append(_make({
		"id": &"sticky_tongue", "name": "Sticky Tongue",
		"set": PulpBundleData.BundleSet.EXTENDED_REACH,
		"icon": "res://Assets/PNGs/UpgradeIcons/ExpandedPalateIcon.png",
		"desc": "3x3 magnetic fruit pickup radius around your head.",
		"reach": 1,
	}))
	all_bundles.append(_make({
		"id": &"slow_burn", "name": "Slow Burn",
		"set": PulpBundleData.BundleSet.EXTENDED_REACH,
		"icon": "res://Assets/PNGs/UpgradeIcons/LingeringRushIcon.png",
		"desc": "+1.5s Combo Timer window.",
		"combo_timer": 1.5,
	}))

	# 5. POP ROCKS (Rocks & Timing)
	all_bundles.append(_make({
		"id": &"tenderizer", "name": "Tenderizer",
		"set": PulpBundleData.BundleSet.POP_ROCKS,
		"icon": "res://Assets/PNGs/UpgradeIcons/TenderizerIcon.png",
		"desc": "+2 auto rock-smash charges per garden (+$2 per smash).",
		"tags": [&"tenderizer_2"],
	}))
	all_bundles.append(_make({
		"id": &"aftershock", "name": "Aftershock",
		"set": PulpBundleData.BundleSet.POP_ROCKS,
		"icon": "res://Assets/PNGs/UpgradeIcons/PopRocksIcon.png",
		"desc": "+1 Tenderizer charge. Smashed rocks shatter adjacent rocks (+$1 each).",
		"tags": [&"tenderizer_1", &"pop_rocks_chain"],
	}))

	# 6. MIDAS TAP (Economy)
	all_bundles.append(_make({
		"id": &"liquid_gold", "name": "Liquid Gold",
		"set": PulpBundleData.BundleSet.MIDAS_TAP,
		"icon": "res://Assets/PNGs/UpgradeIcons/LiquidAssetsIcon.png",
		"desc": "+$2 on every Golden Fruit (garden apple, random gold & Straw).",
		"tags": [&"liquid_gold"],
	}))
	all_bundles.append(_make({
		"id": &"gold_fever", "name": "Gold Fever",
		"set": PulpBundleData.BundleSet.MIDAS_TAP,
		"icon": "res://Assets/PNGs/UpgradeIcons/GoldenSeedsIcon.png",
		"desc": "+4% Golden Fruit chance. Golden Fruits freeze Combo Timer for 2.5s.",
		"gold_chance": 0.04, "tags": [&"gold_freeze"],
	}))
	# 7. VIP PASS (Pure Econ / Utility)
	all_bundles.append(_make({
		"id": &"crazy_straw", "name": "Crazy Straw",
		"set": PulpBundleData.BundleSet.VIP_PASS,
		"icon": "res://Assets/PNGs/UpgradeIcons/GoldenSeedsIcon.png",
		"desc": "+1 extra Golden Apple inside The Straw.",
		"tags": [&"extra_straw_apple"],
	}))
	all_bundles.append(_make({
		"id": &"coupon_book", "name": "Coupon Book",
		"set": PulpBundleData.BundleSet.VIP_PASS,
		"icon": "res://Assets/PNGs/UpgradeIcons/LiquidAssetsIcon.png",
		"desc": "+1 Free Drive-Thru Refresh on every visit.",
		"tags": [&"extra_free_reroll"],
	}))


func _make(cfg: Dictionary) -> PulpBundleData:
	var b := PulpBundleData.new()
	b.id = cfg.get("id", &"")
	b.display_name = cfg.get("name", "")
	b.description = cfg.get("desc", "")
	b.set_id = cfg.get("set", PulpBundleData.BundleSet.NONE)
	b.tier = PulpBundleData.Tier.COMMON
	var icon_path: String = cfg.get("icon", "")
	if icon_path != "" and ResourceLoader.exists(icon_path):
		b.icon = load(icon_path)
	b.base_fruit_bonus = cfg.get("base_fruit", 0)
	b.combo_step_bonus = cfg.get("combo_step", 0)
	b.combo_timer_bonus = cfg.get("combo_timer", 0.0)
	b.max_fruits_bonus = cfg.get("max_fruits", 0)
	b.speed_mult = cfg.get("speed_mult", 1.0)
	b.gold_chance_bonus = cfg.get("gold_chance", 0.0)
	b.flat_rocks_bonus = cfg.get("flat_rocks", 0)
	b.ghost_tail_segments = cfg.get("ghost_tail", 0)
	b.pickup_reach_bonus = cfg.get("reach", 0)
	b.phase_charges = cfg.get("phase_charges", 0)
	b.burrow_charges = cfg.get("burrow_charges", 0)
	var tag_list: Array[StringName] = []
	for t in cfg.get("tags", []):
		tag_list.append(t)
	b.tags = tag_list
	return b


func _get_unowned(gm: Node) -> Array[PulpBundleData]:
	var out: Array[PulpBundleData] = []
	for b in all_bundles:
		if not gm.claimed_pulp_bundles.has(b.id):
			out.append(b)
	return out


func roll_drive_thru_shelf(gm: Node, count: int = 3) -> Array[PulpBundleData]:
	var pool := _get_unowned(gm)
	pool.shuffle()
	return pool.slice(0, mini(count, pool.size()))


func get_missing_set_pieces(gm: Node, count: int = 3) -> Array[PulpBundleData]:
	var out: Array[PulpBundleData] = []
	for b in _get_unowned(gm):
		if b.set_id != PulpBundleData.BundleSet.NONE and gm.get_owned_piece_count_for_set(b.set_id) > 0:
			out.append(b)
	out.shuffle()
	return out.slice(0, mini(count, out.size()))


func roll_bundle(gm: Node) -> PulpBundleData:
	var pool := _get_unowned(gm)
	if pool.is_empty():
		return null
	return pool.pick_random()
