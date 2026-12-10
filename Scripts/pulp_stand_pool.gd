class_name PulpStandPool
extends RefCounted

const BUNDLE_DIR := "res://Convenience/Bundles/"

const SET_GRAVITY_WEIGHTS: Dictionary = {
	0: 1.0,
	1: 1.5, # Own 1 piece of a set -> remaining piece(s) weigh 1.5x
	2: 2.5, # Own 2 pieces of a 3-piece set -> finisher weighs 2.5x
}

var bundles_by_tier: Dictionary = {
	PulpBundleData.Tier.COMMON: [],
	PulpBundleData.Tier.RARE: [],
}

func load_all_bundles() -> void:
	for tier in bundles_by_tier:
		bundles_by_tier[tier].clear()
	_scan_dir_recursive(BUNDLE_DIR)
	var total: int = bundles_by_tier[PulpBundleData.Tier.COMMON].size() + bundles_by_tier[PulpBundleData.Tier.RARE].size()
	print("PulpStandPool: Loaded %d bundles from %s" % [total, BUNDLE_DIR])

func _scan_dir_recursive(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_error("PulpStandPool: Could not open " + dir_path)
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not file_name.begins_with("."):
			var full_path := dir_path.path_join(file_name)
			if dir.current_is_dir():
				_scan_dir_recursive(full_path)
			else:
				var clean_name := file_name.trim_suffix(".remap")
				if clean_name.ends_with(".tres") or clean_name.ends_with(".res"):
					var bundle := load(dir_path.path_join(clean_name)) as PulpBundleData
					if bundle and bundles_by_tier.has(bundle.tier):
						if bundle.id == &"":
							var fallback := bundle.display_name if bundle.display_name != "" else clean_name.get_basename()
							bundle.id = StringName(fallback.to_snake_case())
						bundles_by_tier[bundle.tier].append(bundle)
		file_name = dir.get_next()
	dir.list_dir_end()

func is_eligible(bundle: PulpBundleData, run_state: Object) -> bool:
	return not run_state.claimed_pulp_bundles.has(bundle.id)

func _get_eligible_for_tier(tier: int, run_state: Object, exclude_ids: Array[StringName] = []) -> Array[PulpBundleData]:
	var pool: Array[PulpBundleData] = []
	for b: PulpBundleData in bundles_by_tier.get(tier, []):
		if not exclude_ids.has(b.id) and is_eligible(b, run_state):
			pool.append(b)
	return pool

func _pick_weighted_bundle(pool: Array[PulpBundleData], run_state: Object) -> PulpBundleData:
	if pool.is_empty():
		return null
	var total_w: float = 0.0
	var weights: Array[float] = []
	weights.resize(pool.size())

	for i in range(pool.size()):
		var b: PulpBundleData = pool[i]
		var w: float = 1.0
		if b.set_id != PulpBundleData.BundleSet.NONE:
			var owned: int = run_state.get_owned_piece_count_for_set(b.set_id)
			w = SET_GRAVITY_WEIGHTS.get(owned, 1.0)
		weights[i] = w
		total_w += w

	var roll: float = randf() * total_w
	var cursor: float = 0.0
	for i in range(pool.size()):
		cursor += weights[i]
		if roll <= cursor:
			return pool[i]
	return pool.back()

## Rolls a 3-card Drive-Thru shelf: [Common, Common, Rare] with fallback if a tier empties
func roll_drive_thru_shelf(run_state: Object) -> Array[PulpBundleData]:
	var desired_tiers := [PulpBundleData.Tier.COMMON, PulpBundleData.Tier.COMMON, PulpBundleData.Tier.RARE]
	var shelf: Array[PulpBundleData] = []
	var picked_ids: Array[StringName] = []

	for tier in desired_tiers:
		var pool := _get_eligible_for_tier(tier, run_state, picked_ids)
		if pool.is_empty():
			var other_tier := PulpBundleData.Tier.RARE if tier == PulpBundleData.Tier.COMMON else PulpBundleData.Tier.COMMON
			pool = _get_eligible_for_tier(other_tier, run_state, picked_ids)
		var pick := _pick_weighted_bundle(pool, run_state)
		shelf.append(pick)
		if pick != null:
			picked_ids.append(pick.id)
	return shelf

## Temporary shim so current UpgradeMenu roulette still boots before you swap to the 3-card shelf
func roll_bundle(run_state: Object, exclude_id: StringName = &"") -> PulpBundleData:
	var exclude: Array[StringName] = []
	if exclude_id != &"":
		exclude.append(exclude_id)
	var tier := PulpBundleData.Tier.RARE if randf() < 0.30 else PulpBundleData.Tier.COMMON
	var pool := _get_eligible_for_tier(tier, run_state, exclude)
	if pool.is_empty():
		var other := PulpBundleData.Tier.COMMON if tier == PulpBundleData.Tier.RARE else PulpBundleData.Tier.RARE
		pool = _get_eligible_for_tier(other, run_state, exclude)
	return _pick_weighted_bundle(pool, run_state)

## Back Counter helper: returns missing pieces for sets the player has already started
func get_missing_set_pieces(run_state: Object, max_count: int = 3) -> Array[PulpBundleData]:
	var candidates: Array[PulpBundleData] = []
	for tier in [PulpBundleData.Tier.COMMON, PulpBundleData.Tier.RARE]:
		for b: PulpBundleData in bundles_by_tier[tier]:
			if b.set_id == PulpBundleData.BundleSet.NONE:
				continue
			if run_state.is_set_awakened(b.set_id):
				continue
			if not is_eligible(b, run_state):
				continue
			if run_state.get_owned_piece_count_for_set(b.set_id) > 0:
				candidates.append(b)
	candidates.shuffle()
	if candidates.size() > max_count:
		candidates.resize(max_count)
	return candidates

func get_bundles_for_set(set_id: int) -> Array[PulpBundleData]:
	var result: Array[PulpBundleData] = []
	for tier in [PulpBundleData.Tier.COMMON, PulpBundleData.Tier.RARE]:
		for b: PulpBundleData in bundles_by_tier[tier]:
			if b.set_id == set_id:
				result.append(b)
	return result
