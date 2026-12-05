@tool
extends EditorScript

const CSV_PATH := "res://Data/bundles.csv"
const OUTPUT_ROOT := "res://Convenience/Bundles"
const PRESERVE_EXISTING_ICONS := true
const SKIP_EXISTING_FILES := false

const NAME_ALIASES: Dictionary = {
	"(need to buy ESP)": "Auto-Feed",
	"(need to buy Sclick)": "Idle Hands",
	"Flwheel": "Flywheel",
}

const SET_BRANCH_BY_ROW: Dictionary = {
	29: PulpBundleData.BundleBranch.WRANGLER,
	30: PulpBundleData.BundleBranch.INSURANCE,
	31: PulpBundleData.BundleBranch.TEMPO,
	32: PulpBundleData.BundleBranch.HIGH_ROLLER,
	33: PulpBundleData.BundleBranch.GEODE,
	34: PulpBundleData.BundleBranch.BANKROLL,
	35: PulpBundleData.BundleBranch.VACUUM,
	36: PulpBundleData.BundleBranch.MIDAS,
	37: PulpBundleData.BundleBranch.RED_SHAPE,
	38: PulpBundleData.BundleBranch.WINDOW_SHOPPER,
	39: PulpBundleData.BundleBranch.DIAMOND_DAVE,
	40: PulpBundleData.BundleBranch.DAREDEVIL,
}

const REPEATABLE_ALLOWLIST: Array[String] = [
	"rock_n_roll",
	"the_needle",
	"l_juice_box",
	"precipitation",
	"xxl_juice_box",
	"mercy",
]

const EFFECT_PRESETS: Dictionary = {
	# --- ROTATING COMMONS (15) ---
	"afterburner": {"max_claims_per_run": 3, "unique_per_run": false, "upgrade_deltas": {"Afterburner": 1, "More Mice": 1}},
	"dividends": {"harvest_juice_per_fruit_bonus": 0.25, "flat_rock_bonus": 5},
	"early_bird": {"flat_cost_reduction": 1, "speed_multiplier_bonus": 0.90},
	"fruit_foresight": {"unlocks": ["Fruit Foresight"]},
	"golden_opportunity": {"golden_combo_bonus": 4, "upgrade_deltas": {"Chain Reaction": 1}},
	"last_stand": {"grants_last_stand_gps": true, "upgrade_deltas": {"Snake Clicker": 1}},
	"multiball": {"grants_multiball": true, "flat_rock_bonus": 2},
	"natural_talent": {"requires_bet_placed": true, "grants_natural_talent": true, "exclude_larry": true},
	"opportunity": {"extra_bets_per_visit": 1, "grants_fruit_per_bet_placed": true},
	"pop_rocks": {"upgrade_deltas": {"Tenderizer": 2}, "unlocks": ["Pop Rocks"]},
	"rock_n_roll": {"percent_all_growth_bonus": 0.20, "flat_rock_bonus": 5},
	"simple_interest": {"fruit_reward_per_active_fruit": 0.5, "upgrade_deltas": {"Elephant Sized Portions": 1}},
	"slow_burn": {"speed_multiplier_bonus": 1.10, "percent_gps_bonus": 0.25},
	"the_needle": {"clean_clear_juice_bonus": 3},
	"free_lunch": {"grants_free_lunch": true, "golden_chance_bonus": 0.02},

	# --- ROTATING RARES (14) ---
	"banana_bounty": {"upgrade_deltas": {"Banana Bounty": 2}, "x_all_per_bounty": 0.35},
	"capacitor": {"grants_capacitor": true},
	"compact_interest": {"fruit_reward_per_rock": 1.0, "flat_rock_bonus": 10},
	"cure_all": {"x_all_per_common_bundle": 0.25},
	"flywheel": {"grants_flywheel": true},
	"geological_survey": {"unlocks": ["Geological Survey"]},
	"l_juice_box": {"special_effect": PulpBundleData.SpecialEffect.JUICE_PER_GARDEN, "juice_per_garden_mult": 5},
	"lingering_rush": {"x_all_per_max_combo_garden": 0.35},
	"pension": {"gps_per_active_fruit": 1.0, "upgrade_deltas": {"More Mice": 1}},
	"precipitation": {"special_effect": PulpBundleData.SpecialEffect.DOUBLE_JUICE_CAPPED, "flat_rock_bonus": 2},
	"principal_pulp": {"doubles_stipend": true, "flat_rock_bonus": 6},
	"scales_favor": {"upgrade_deltas": {"Scale's Favor": 1}},
	"supply_influx": {"x_all_per_golden_eaten": 0.20},
	"whoops": {"special_effect": PulpBundleData.SpecialEffect.GO_BACK_GARDEN},

	# --- ROTATING LEGENDARIES (15) ---
	"auto_feed": {"required_upgrades": {"Elephant Sized Portions": 1}, "per_garden_upgrade_key": "Elephant Sized Portions", "exclude_larry": true},
	"idle_hands": {"required_upgrades": {"Snake Clicker": 1}, "per_garden_upgrade_key": "Snake Clicker", "exclude_larry": true},
	"auto_pilot": {"x_all_per_snake_clicker": 0.20},
	"bribery": {"max_out_upgrades": ["Four Leaf Clover"]},
	"butter_spread": {"max_claims_per_run": 1, "unique_per_run": true, "x_all_per_upgrade_bought": 0.10},
	"edge_master": {"max_out_upgrades": ["Edge Lord"]},
	"high_voltage": {"x_gps_mult": 2.0, "speed_multiplier_bonus": 0.80},
	"larry_special": {"max_claims_per_run": 1, "unique_per_run": true, "x_all_growth_mult": 1.5, "x_all_per_set_touched": 0.15},
	"mercy": {"grants_free_next_roll": true, "special_effect": PulpBundleData.SpecialEffect.ADD_ALL_CORE_SCALARS, "all_scalars_delta": 1},
	"no_brainer": {"percent_all_growth_bonus": 0.50, "all_growth_per_rock_destroyed": 0.10},
	"rock_out": {"rock_removal_percent": 1.0, "grants_rock_out_payout": true},
	"shatter_reality": {"unlocks": ["Shatter Reality"]},
	"snowballin": {"percent_all_growth_bonus": 1.0, "all_growth_per_juice_spent": 0.01},
	"turbocharged": {"grants_turbocharged": true},
	"xxl_juice_box": {"special_effect": PulpBundleData.SpecialEffect.FLAT_JUICE, "flat_juice_grant": 50},

	# --- 12 SETS (36) ---
	# 1. WRANGLER
	"dinner_bell": {"upgrade_deltas": {"Lasso Larry": 1, "More Mice": 1}},
	"door_knob": {"free_rerolls_bonus": 1, "flat_rock_bonus": 1},
	# 2. INSURANCE
	"insurance_fraud": {"requires_life_bought_or_owned": true, "juice_per_death": 5},
	"auto_renew": {"grants_auto_renew": true},
	"death_defied": {"requires_life_bought_or_owned": true, "unlocks": ["Death Defied"]},
	# 3. TEMPO
	"reservation": {"grants_reservation": true},
	"double_notes": {"combo_gain_per_fruit_bonus": 1},
	"zenith": {"upgrade_deltas": {"Zenith": 1}},
	# 4. HIGH_ROLLER
	"house_money": {"fruit_reward_per_bet_won": 2.0, "extra_bets_per_visit": 1},
	"coin_flip_curious": {"unlocks": ["Coin Flip Curious"], "gps_percent_per_bet_won": 0.50},
	"loaded_die": {"grants_loaded_die": true},
	# 5. GEODE
	"earthbender": {"gps_per_rock_bonus": 0.5, "fruit_reward_per_rock": 0.5, "flat_rock_bonus": 4},
	"eat_rocks": {"unlocks": ["Rockmuncher"]},
	"stone_blood": {"grants_stone_blood": true},
	# 6. BANKROLL
	"roi": {"interest_threshold_reduction": 2},
	"liquid_assets": {"interest_cap_bonus": 10},
	"annuity": {"gps_x_per_juice_held": 0.05, "flat_juice_grant": 5},
	# 7. VACUUM
	"fruit_magnet": {"upgrade_deltas": {"Extended Reach": 1, "Elephant Sized Portions": 1}},
	"gravity": {"upgrade_deltas": {"Extended Reach": 1, "More Mice": 2}},
	"interesting": {"x_all_per_active_fruit": 0.15},
	# 8. MIDAS
	"eye_beholder": {"golden_chance_bonus": 0.05, "upgrade_deltas": {"Eye Beholder": 1}},
	"alchemy_101": {"golden_fruit_reward_mult_bonus": 1.0, "golden_chance_bonus": 0.08},
	"golden_extract": {"grants_golden_extract": true},
	# 9. RED_SHAPE
	"red_square": {"percent_fruit_reward_bonus": 0.40},
	"red_cube": {"x_fruit_reward_mult": 1.75},
	"red_hole": {"x_fruit_reward_mult": 3.0, "fruit_x_per_eaten_garden": 0.15},
	# 10. WINDOW_SHOPPER
	"window_shopper": {"fruit_reward_per_reroll": 5.0},
	"clearance": {"gps_per_reroll": 2.5},
	"impulsivity": {"x_all_per_reroll": 0.12},
	# 11. DIAMOND_DAVE
	"fasting": {"grants_fasting": true},
	"patience": {"upgrade_deltas": {"Patient Gardener": 1}},
	"diamond_dave": {"grants_diamond_dave": true},
	# 12. DAREDEVIL
	"close_shave": {"grants_close_shave": true},
	"juke_n_jive": {"unlocks": ["Juke N Jive"]},
	"plan_b": {"x_all_growth_mult": 2.5, "x_all_per_tile_per_sec": 0.15, "speed_multiplier_bonus": 0.71, "unlocks": ["Fold Space"]},
}

var _paren_regex := RegEx.new()
var _non_alnum_regex := RegEx.new()
var _space_regex := RegEx.new()

func _run() -> void:
	_paren_regex.compile("\\s*\\([^)]*\\)")
	_non_alnum_regex.compile("[^a-zA-Z0-9\\s]")
	_space_regex.compile("\\s+")

	var file := FileAccess.open(CSV_PATH, FileAccess.READ)
	if file == null:
		push_error("BundleGenerator: Could not open CSV at %s" % CSV_PATH)
		return

	# Auto-detect Name column offsets from Row 1 (works with or without EST JP column)
	var header: PackedStringArray = file.get_csv_line()
	var name_offsets: Array[int] = []
	for i in range(header.size()):
		if header[i].strip_edges() == "Name":
			name_offsets.append(i)
	if name_offsets.size() < 3:
		name_offsets = [0, 6, 11]

	var tier_columns := [
		{"offset": name_offsets[0], "tier": PulpBundleData.Tier.COMMON, "folder": "Common"},
		{"offset": name_offsets[1], "tier": PulpBundleData.Tier.RARE, "folder": "Rare"},
		{"offset": name_offsets[2], "tier": PulpBundleData.Tier.LEGENDARY, "folder": "Legendary"},
	]

	var created := 0
	var skipped := 0
	var row_num := 1

	while not file.eof_reached():
		var cols: PackedStringArray = file.get_csv_line()
		row_num += 1
		if row_num > 41:
			break # Stop before summary/footer rows

		var branch: int = SET_BRANCH_BY_ROW.get(row_num, PulpBundleData.BundleBranch.NONE)

		for cfg in tier_columns:
			var col_idx: int = cfg.offset
			if cols.size() <= col_idx + 3:
				continue

			var raw_name := cols[col_idx].strip_edges()
			if raw_name.is_empty() or raw_name.is_valid_int():
				continue


			var raw_effect := cols[col_idx + 3].strip_edges().trim_suffix("\"").replace("'+", "+")
			var aliased: String = NAME_ALIASES.get(raw_name, raw_name)
			var clean_name := _paren_regex.sub(aliased, "", true).strip_edges()
			var bundle_id := _to_id(clean_name)

			var out_dir: String
			var file_name: String
			if branch != PulpBundleData.BundleBranch.NONE:
				var branch_folder := str(PulpBundleData.BundleBranch.keys()[branch]).to_lower()
				out_dir = OUTPUT_ROOT.path_join("Sets").path_join(branch_folder)
				file_name = "%s.tres" % bundle_id
			else:
				out_dir = OUTPUT_ROOT.path_join(cfg.folder)
				file_name = "%s.tres" % bundle_id

			var out_path := out_dir.path_join(file_name)
			if SKIP_EXISTING_FILES and FileAccess.file_exists(out_path):
				skipped += 1
				continue

			var bundle := PulpBundleData.new()
			bundle.id = StringName(bundle_id)
			bundle.display_name = clean_name
			bundle.description = raw_effect
			bundle.tier = cfg.tier
			bundle.branch = branch

			var is_repeatable := bundle_id in REPEATABLE_ALLOWLIST
			bundle.max_claims_per_run = 0 if is_repeatable else 1
			bundle.unique_per_run = not is_repeatable
			bundle.max_claims_per_run = 0 if is_repeatable else 1
			bundle.unique_per_run = not is_repeatable

			if EFFECT_PRESETS.has(bundle_id):
				_apply_preset(bundle, EFFECT_PRESETS[bundle_id])
			else:
				print("BundleGenerator: No preset for '%s' (created skeleton)." % bundle_id)

			if PRESERVE_EXISTING_ICONS and FileAccess.file_exists(out_path):
				var existing := ResourceLoader.load(out_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PulpBundleData
				if existing and existing.icon != null:
					bundle.icon = existing.icon

			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
			var err := ResourceSaver.save(bundle, out_path)
			if err == OK:
				created += 1
			else:
				push_error("BundleGenerator: Failed saving %s (err %d)" % [out_path, err])

	file.close()
	EditorInterface.get_resource_filesystem().scan()
	print("BundleGenerator: Done! Generated %d bundles (%d skipped) in %s" % [created, skipped, OUTPUT_ROOT])

func _apply_preset(bundle: PulpBundleData, preset: Dictionary) -> void:
	for prop_key in preset:
		var val = preset[prop_key]
		if prop_key in ["unlocks", "max_out_upgrades"]:
			var typed_arr: Array[String] = []
			for item in val:
				typed_arr.append(str(item))
			bundle.set(prop_key, typed_arr)
		elif prop_key == "required_bundle_ids":
			var typed_sn: Array[StringName] = []
			for item in val:
				typed_sn.append(StringName(item))
			bundle.set(prop_key, typed_sn)
		else:
			bundle.set(prop_key, val)

func _to_id(clean_name: String) -> String:
	var s := clean_name.replace("'", "").replace("-", " ").replace(".", "")
	s = _non_alnum_regex.sub(s, "", true)
	s = _space_regex.sub(s.strip_edges(), "_", true)
	return s.to_lower()
