class_name PulpStandPool
extends RefCounted

const BUNDLE_DIR := "res://Convenience/Bundles/"
const CURSE_UNLOCK_TIER: int = -1

var bundles_by_tier: Dictionary = {
	PulpBundleData.Tier.COMMON: [],
	PulpBundleData.Tier.RARE: [],
	PulpBundleData.Tier.LEGENDARY: [],
	PulpBundleData.Tier.CURSE: [],
}

## Tune these weights as you playtest (e.g., 66.0% Common, 29.5% Rare, 4.5% Legendary)
var tier_weights: Dictionary = {
	PulpBundleData.Tier.COMMON: 66.0,
	PulpBundleData.Tier.RARE: 29.5,
	PulpBundleData.Tier.LEGENDARY: 4.5,
}


const SET_GRAVITY_WEIGHTS: Dictionary = {
	0: 1.0,
	1: 1.5, # Own 1 piece of a Trio or Duo -> remaining piece(s) weigh 1.5x
	2: 2.5, # Own 2/3 of a Trio -> final piece weighs 2.5x
}

var overflow_by_tier: Dictionary = {
	PulpBundleData.Tier.COMMON: [],
	PulpBundleData.Tier.RARE: [],
	PulpBundleData.Tier.LEGENDARY: [],
}


func load_all_bundles() -> void:
	for tier in bundles_by_tier:
		bundles_by_tier[tier].clear()
	for tier in overflow_by_tier:
		overflow_by_tier[tier].clear()

	_scan_dir_recursive(BUNDLE_DIR)

	var main_total := 0
	var ov_total := 0
	for tier in bundles_by_tier:
		main_total += bundles_by_tier[tier].size()
	for tier in overflow_by_tier:
		ov_total += overflow_by_tier[tier].size()
	print("PulpStandPool: Loaded %d set bundles + %d overflow from %s" % [main_total, ov_total, BUNDLE_DIR])



func _scan_dir_recursive(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_error("PulpStandPool: Could not open " + dir_path)
		return

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if file_name.begins_with("."):
			file_name = dir.get_next()
			continue

		var full_path := dir_path.path_join(file_name)
		if dir.current_is_dir():
			_scan_dir_recursive(full_path)
		else:
			var clean_name := file_name.trim_suffix(".remap")
			if clean_name.ends_with(".tres") or clean_name.ends_with(".res"):
				var bundle := load(dir_path.path_join(clean_name)) as PulpBundleData
				if bundle:
					if bundle.id == &"":
						var fallback := bundle.display_name if bundle.display_name != "" else clean_name.get_basename()
						bundle.id = StringName(fallback.to_snake_case())
					if bundle.is_freeplay_overflow and overflow_by_tier.has(bundle.tier):
						overflow_by_tier[bundle.tier].append(bundle)
					else:
						bundles_by_tier[bundle.tier].append(bundle)
		file_name = dir.get_next()
	dir.list_dir_end()



func roll_bundle(run_state: Object, exclude_id: StringName = &"") -> PulpBundleData:
	var result := _roll_internal(run_state, exclude_id)
	# If excluding the current item emptied the pool (e.g., small test pool), allow rolling again without exclusion
	if result == null and exclude_id != &"":
		result = _roll_internal(run_state, &"")
	return result


func _get_effective_tier_weight(tier: int, run_state: Object) -> float:
	var base: float = tier_weights.get(tier, 0.0)
	var clover_lvl: int = run_state.four_leaf_clover_level
	match tier:
		PulpBundleData.Tier.COMMON:
			return maxf(15.0, base - (5.0 * clover_lvl)) * run_state.get_common_tier_weight_multiplier()
		PulpBundleData.Tier.RARE:
			return base + (3.0 * clover_lvl)
		PulpBundleData.Tier.LEGENDARY:
			return base + (2.0 * clover_lvl)
		_:
			return base

func _roll_internal(run_state: Object, exclude_id: StringName) -> PulpBundleData:
	var valid_by_tier: Dictionary = {}
	var effective_weights: Dictionary = {}
	var total_weight := 0.0

	for tier in tier_weights:
		if tier == PulpBundleData.Tier.CURSE:
			if CURSE_UNLOCK_TIER < 0 or not run_state.is_tier_active(CURSE_UNLOCK_TIER):
				continue

		var eligible: Array[PulpBundleData] = []
		for bundle: PulpBundleData in bundles_by_tier[tier]:
			if not run_state.is_bundle_eligible(bundle):
				continue
			if (exclude_id == &"" or bundle.id != exclude_id) and is_eligible(bundle, run_state):
				eligible.append(bundle)

		# Only dip into that tier's Freeplay Overflow if every main Set card in that tier is claimed
		if eligible.is_empty() and overflow_by_tier.has(tier):
			for ov: PulpBundleData in overflow_by_tier[tier]:
				if (exclude_id == &"" or ov.id != exclude_id) and is_eligible(ov, run_state):
					eligible.append(ov)

		if not eligible.is_empty():
			var w := _get_effective_tier_weight(tier, run_state)
			if w > 0.0:
				valid_by_tier[tier] = eligible
				effective_weights[tier] = w
				total_weight += w

	if total_weight <= 0.0:
		return null

	var roll := randf() * total_weight
	var cursor := 0.0
	for tier in valid_by_tier:
		cursor += effective_weights[tier]
		if roll <= cursor:
			return _pick_weighted_bundle(valid_by_tier[tier], run_state)

	return null



func is_eligible(bundle: PulpBundleData, run_state: Object) -> bool:
	if bundle.exclude_larry and run_state.is_larry_class():
		print("%s <- Didn't make the loot pool." % bundle.id)
		return false

	if bundle.max_difficulty_tier >= 0 and run_state.current_difficulty_tier > bundle.max_difficulty_tier:
		return false

	if bundle.unique_per_run and run_state.claimed_pulp_bundles.has(bundle.id):
		return false

	if not bundle.unlocks.is_empty():
		var has_unowned := false
		for upg_key in bundle.unlocks:
			if not run_state.is_upgrade_unlocked(upg_key):
				has_unowned = true
				break
		if not has_unowned:
			return false
	
	
	for upg_key in bundle.upgrade_deltas:
		if bundle.upgrade_deltas[upg_key] > 0 and upg_key in GameManager.ACTIVE_ABILITIES:
			if not run_state.can_receive_active_ability(upg_key):
				return false

	for upg_key in bundle.max_out_upgrades:
		if upg_key in GameManager.ACTIVE_ABILITIES and not run_state.can_receive_active_ability(upg_key):
			return false
		if run_state.get_upgrade_level_from_key(upg_key) >= run_state.get_upgrade_max_level(upg_key):
			return false

	match bundle.special_effect:
		PulpBundleData.SpecialEffect.DISABLE_CHROMA_SCALES:
			if not run_state.chroma_scales_enabled:
				return false
		PulpBundleData.SpecialEffect.GO_BACK_GARDEN:
			if run_state.current_garden <= 1:
				return false
		PulpBundleData.SpecialEffect.DOUBLE_JUICE_CAPPED:
			if run_state.juice <= 0:
				return false

	if bundle.ability_slot_delta < 0 and run_state.max_ability_slots <= 0:
		return false

	if bundle.tier == PulpBundleData.Tier.CURSE and not bundle.upgrade_deltas.is_empty():
		var can_penalize := false
		for upg_key in bundle.upgrade_deltas:
			if run_state.get_upgrade_level_from_key(upg_key) > 0:
				can_penalize = true
				break
		if not can_penalize:
			return false

	return true

func _pick_weighted_bundle(pool: Array[PulpBundleData], run_state: Object) -> PulpBundleData:
	var total_w: float = 0.0
	var weights: Array[float] = []
	weights.resize(pool.size())

	for i in range(pool.size()):
		var b: PulpBundleData = pool[i]
		var w: float = 1.0
		if b.branch != PulpBundleData.BundleBranch.NONE:
			var owned_in_set: int = run_state.get_owned_piece_count_for_branch(b.branch)
			w = SET_GRAVITY_WEIGHTS.get(owned_in_set, 1.0)
		weights[i] = w
		total_w += w

	if total_w <= 0.0:
		return pool[randi() % pool.size()]

	var roll: float = randf() * total_w
	var cursor: float = 0.0
	for i in range(pool.size()):
		cursor += weights[i]
		if roll <= cursor:
			return pool[i]
	return pool.back()

func get_bundles_for_branch(branch: int) -> Array[PulpBundleData]:
	var result: Array[PulpBundleData] = []
	for tier in [PulpBundleData.Tier.COMMON, PulpBundleData.Tier.RARE, PulpBundleData.Tier.LEGENDARY]:
		for b: PulpBundleData in bundles_by_tier[tier]:
			if b.branch == branch:
				result.append(b)
	return result


func roll_crl_shelf(owned_bundle_ids: Dictionary, freeplay_overflow: Array[PulpBundleData] = []) -> Array[PulpBundleData]:
	var buckets := {
		PulpBundleData.Tier.COMMON: [],
		PulpBundleData.Tier.RARE: [],
		PulpBundleData.Tier.LEGENDARY: [],
	}

	var remaining_total = owned_bundle_ids

	# All 35 core Set cards collected -> flip into Freeplay Overflow
	if remaining_total == 0:
		GameManager.full_deck_freeplay = true
		var overflow := freeplay_overflow.duplicate()
		overflow.shuffle()
		return overflow.slice(0, mini(3, overflow.size()))

	var shelf: Array[PulpBundleData] = []
	var tiers := [PulpBundleData.Tier.COMMON, PulpBundleData.Tier.RARE, PulpBundleData.Tier.LEGENDARY]
	for t in tiers:
		var pool: Array = buckets[t]
		if not pool.is_empty():
			pool.shuffle()
			shelf.append(pool[0])
		else:
			# Tier exhausted: backfill from any other unowned tier not yet on shelf
			var fallback: Array[PulpBundleData] = []
			for other_t in tiers:
				for b in buckets[other_t]:
					if not shelf.has(b):
						fallback.append(b)
			if not fallback.is_empty():
				fallback.shuffle()
				shelf.append(fallback[0])
			else:
				shelf.append(null) # Keep 3 fixed UI slots aligned
	return shelf
