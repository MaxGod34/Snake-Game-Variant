@tool
extends EditorScript

const ROOT_DIR := "res://Convenience/Bundles/"
const PRESERVE_EXISTING_ICONS := true

func _run() -> void:
	var C := PulpBundleData.Tier.COMMON
	var R := PulpBundleData.Tier.RARE
	var L := PulpBundleData.Tier.LEGENDARY
	var B := PulpBundleData.BundleBranch

	var defs: Array[Dictionary] = [
		# ================= 7 CORE TRIOS (21 cards: 7C / 7R / 7L) =================
		# 1. INSURANCE (Mulligan)
		{"id": "insurance_fraud", "name": "Insurance Fraud", "tier": C, "branch": B.INSURANCE,
		 "desc": "+1 Extra Life. Gain +5 L whenever you die.",
		 "upgrade_deltas": {"Mulligan Munchie": 1}, "juice_per_death": 5},
		{"id": "auto_renew", "name": "Auto-Renew", "tier": R, "branch": B.INSURANCE,
		 "desc": "Gain +1 Extra Life at the start of every garden.",
		 "grants_auto_renew": true},
		{"id": "death_defied", "name": "Death Defied", "tier": L, "branch": B.INSURANCE,
		 "desc": "+50% ALL growth (multiplicative) per death this run.",
		 "unlocks": ["Death Defied"]},

		# 2. WRANGLER (Larry)
		{"id": "natural_talent", "name": "Natural Talent", "tier": C, "branch": B.WRANGLER,
		 "desc": "Winning a Snake Eyes bet upgrades a random Scalar by +1.",
		 "grants_natural_talent": true},
		{"id": "lasso_license", "name": "Lasso License", "tier": R, "branch": B.WRANGLER,
		 "desc": "+3 Lasso Larry charges. Lasso grabs pay x2 growth & Juice.",
		 "upgrade_deltas": {"Lasso Larry": 3}, "grants_double_lasso": true},
		{"id": "options", "name": "Options", "tier": L, "branch": B.WRANGLER,
		 "desc": "+1 Stand item claim per Pit Stop.",
		 "extra_claims_per_visit": 1},

		# 3. SNIPER (Deadeye)
		{"id": "fruit_foresight", "name": "Fruit Foresight", "tier": C, "branch": B.SNIPER,
		 "desc": "Preview the next fruit tile. Eating within 2s of spawn pays x2.",
		 "unlocks": ["Fruit Foresight"]},
		{"id": "banana_bounty", "name": "Banana Bounty", "tier": R, "branch": B.SNIPER,
		 "desc": "+2 Banana Bounty charges. Each Bounty hit adds +0.35x ALL growth.",
		 "upgrade_deltas": {"Banana Bounty": 2}, "x_all_per_bounty": 0.35},
		{"id": "deadeye", "name": "Deadeye", "tier": L, "branch": B.SNIPER,
		 "desc": "+2 Banana Bounty charges. Bounties pay x3 growth and pause the Combo timer while active.",
		 "upgrade_deltas": {"Banana Bounty": 2}, "grants_deadeye": true},

		# 4. QUARRY (Miner)
		{"id": "pop_rocks", "name": "Pop Rocks", "tier": C, "branch": B.QUARRY,
		 "desc": "+2 Tenderizer charges. Smashing a rock chain-blasts adjacent rocks.",
		 "upgrade_deltas": {"Tenderizer": 2}, "unlocks": ["Pop Rocks"]},
		{"id": "eat_rocks", "name": "Eat Rocks", "tier": R, "branch": B.QUARRY,
		 "desc": "Eat rocks to keep your Combo chain alive (no growth).",
		 "unlocks": ["Rockmuncher"]},
		{"id": "stone_blood", "name": "Stone Blood", "tier": L, "branch": B.QUARRY,
		 "desc": "+2 L per rock destroyed. Rocks pack neatly along the bottom wall.",
		 "grants_stone_blood": true},

		# 5. TEMPO (Maestro)
		{"id": "double_notes", "name": "Double Notes", "tier": C, "branch": B.TEMPO,
		 "desc": "Every fruit eaten adds +1 extra Combo stack (2, 4, 6...).",
		 "combo_gain_per_fruit_bonus": 1},
		{"id": "lingering_rush", "name": "Lingering Rush", "tier": R, "branch": B.TEMPO,
		 "desc": "+1 Chain Reaction. Hitting Max Combo in a garden adds +0.35x ALL growth.",
		 "upgrade_deltas": {"Chain Reaction": 1}, "x_all_per_max_combo_garden": 0.35},
		{"id": "zenith", "name": "Zenith", "tier": L, "branch": B.TEMPO,
		 "desc": "+1 Zenith charge. Sets Combo to Max, freezes timer, x2 growth while paused.",
		 "upgrade_deltas": {"Zenith": 1}},

		# 6. MIDAS (Alchemist)
		{"id": "eye_beholder", "name": "Eye Beholder", "tier": C, "branch": B.MIDAS,
		 "desc": "+5% Golden Fruit chance; +1 L per Golden Fruit eaten.",
		 "golden_chance_bonus": 0.05, "upgrade_deltas": {"Eye Beholder": 1}},
		{"id": "alchemy_101", "name": "Alchemy 101", "tier": R, "branch": B.MIDAS,
		 "desc": "+8% Golden Fruit chance; +100% Golden Fruit Juice payout.",
		 "golden_chance_bonus": 0.08, "golden_fruit_reward_mult_bonus": 1.0},
		{"id": "golden_extract", "name": "Golden Extract", "tier": L, "branch": B.MIDAS,
		 "desc": "Eating a Golden Fruit recharges +1 charge on all active abilities.",
		 "grants_golden_extract": true},

		# 7. DAREDEVIL (Phantom)
		{"id": "close_shave", "name": "Close Shave", "tier": C, "branch": B.DAREDEVIL,
		 "desc": "Fruits adjacent to a wall or rock pay x2 growth and +1 L.",
		 "grants_close_shave": true},
		{"id": "phantom_coil", "name": "Phantom Coil", "tier": R, "branch": B.DAREDEVIL,
		 "desc": "+2 Burrow & +2 Phase Shift charges. Using either adds +0.15x ALL growth.",
		 "upgrade_deltas": {"Burrow": 2, "Phase Shift": 2}, "grants_burrow_phase_scaler": true},
		{"id": "plan_b", "name": "Plan B", "tier": L, "branch": B.DAREDEVIL,
		 "desc": "Unlock Fold Space. +40% speed; +0.15x ALL growth per tile/sec.",
		 "unlocks": ["Fold Space"], "speed_multiplier_bonus": 0.71, "x_all_per_tile_per_sec": 0.15},

		# ================= 7 GLUE DUOS (14 cards: 7C / 4R / 3L) =================
		# 1. POWER PLANT (C + R)
		{"id": "slow_burn", "name": "Slow Burn", "tier": C, "branch": B.POWER_PLANT,
		 "desc": "+1 Snake Clicker. x1.5 Passive GPS.",
		 "upgrade_deltas": {"Snake Clicker": 1}, "x_gps_mult": 1.5},
		{"id": "flywheel", "name": "Flywheel", "tier": R, "branch": B.POWER_PLANT,
		 "desc": "Passive GPS ramps +3% every second you survive in the garden.",
		 "grants_flywheel": true},

		# 2. HIGH ROLLER (C + R)
		{"id": "house_money", "name": "House Money", "tier": C, "branch": B.HIGH_ROLLER,
		 "desc": "+1 Snake Eyes bet per visit. +2 Base Fruit per bet won.",
		 "extra_bets_per_visit": 1, "fruit_reward_per_bet_won": 2.0},
		{"id": "loaded_die", "name": "Loaded Die", "tier": R, "branch": B.HIGH_ROLLER,
		 "desc": "Snake Eyes die only rolls evens (2, 4, 6).",
		 "grants_loaded_die": true},

		# 3. BANKROLL (C + L)
		{"id": "roi", "name": "ROI", "tier": C, "branch": B.BANKROLL,
		 "desc": "Earn Interest every 3 L held instead of 5 L.",
		 "interest_threshold_reduction": 2},
		{"id": "annuity", "name": "Annuity", "tier": L, "branch": B.BANKROLL,
		 "desc": "+5 L now. Passive GPS gains +0.05x per L held.",
		 "flat_juice_grant": 5, "gps_x_per_juice_held": 0.05},

		# 4. WINDOW SHOPPER (C + L)
		{"id": "window_shopper", "name": "Window Shopper", "tier": C, "branch": B.WINDOW_SHOPPER,
		 "desc": "+3 Base Fruit Reward per Stand reroll this run.",
		 "fruit_reward_per_reroll": 3.0},
		{"id": "impulsivity", "name": "Impulsivity", "tier": L, "branch": B.WINDOW_SHOPPER,
		 "desc": "+0.12x ALL growth per Stand reroll this run.",
		 "x_all_per_reroll": 0.12},

		# 5. HODL (C + R)
		{"id": "fasting", "name": "Fasting", "tier": C, "branch": B.HODL,
		 "desc": "Spend 0 L at a Pit Stop for x2 ALL growth in the next garden.",
		 "grants_fasting": true},
		{"id": "patience", "name": "Patience", "tier": R, "branch": B.HODL,
		 "desc": "Fruits ripen over 5s for x2.5 growth & +1 L.",
		 "upgrade_deltas": {"Patient Gardener": 1}},

		# 6. RED SHIFT (R + L)
		{"id": "red_cube", "name": "Red Cube", "tier": R, "branch": B.RED_SHIFT,
		 "desc": "x1.75 Fruit Reward.",
		 "x_fruit_reward_mult": 1.75},
		{"id": "red_hole", "name": "Red Hole", "tier": L, "branch": B.RED_SHIFT,
		 "desc": "x3.0 Fruit Reward; +0.15x per fruit eaten this garden.",
		 "x_fruit_reward_mult": 3.0, "fruit_x_per_eaten_garden": 0.15},

		# 7. HAZARD PAY (C + C)
		{"id": "rock_n_roll", "name": "Rock n Roll", "tier": C, "branch": B.HAZARD_PAY,
		 "desc": "+20% ALL growth; +5 rocks per garden.",
		 "percent_all_growth_bonus": 0.20, "flat_rock_bonus": 5},
		{"id": "last_stand", "name": "Last Stand", "tier": C, "branch": B.HAZARD_PAY,
		 "desc": "+1 Snake Clicker. Double Passive GPS on 0 Extra Lives.",
		 "upgrade_deltas": {"Snake Clicker": 1}, "grants_last_stand_gps": true},

		# ================= 5 FREEPLAY OVERFLOW CARDS (only roll if tier empties) =================
		{"id": "overflow_mercy", "name": "Mercy", "tier": C, "branch": B.NONE, "overflow": true,
		 "desc": "Next roll is FREE; +1 to all 4 Scalars.",
		 "grants_free_next_roll": true, "special_effect": PulpBundleData.SpecialEffect.ADD_ALL_CORE_SCALARS, "all_scalars_delta": 1},
		{"id": "overflow_whoops", "name": "Whoops", "tier": R, "branch": B.NONE, "overflow": true,
		 "desc": "Immediately travel back 1 garden.",
		 "special_effect": PulpBundleData.SpecialEffect.GO_BACK_GARDEN},
		{"id": "overflow_xxl_juice", "name": "XXL Juice Box", "tier": L, "branch": B.NONE, "overflow": true,
		 "desc": "Gain +50 L immediately.",
		 "flat_juice_grant": 50},
		{"id": "overflow_overclock", "name": "Overclock", "tier": L, "branch": B.NONE, "overflow": true,
		 "desc": "+50% ALL growth.",
		 "percent_all_growth_bonus": 0.50},
		{"id": "overflow_shatter_reality", "name": "Shatter Reality", "tier": L, "branch": B.NONE, "overflow": true,
		 "desc": "Unlock 4 quadrants. Each new quadrant visited adds +0.5x for the garden.",
		 "unlocks": ["Shatter Reality"]},
	]

	var tier_folders := {C: "Common", R: "Rare", L: "Legendary"}
	for folder in tier_folders.values():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT_DIR + folder))

	for d in defs:
		var folder: String = tier_folders[d.tier]
		var path := "%s%s/%s.tres" % [ROOT_DIR, folder, d.id]
		var existing_icon: Texture2D = null
		if PRESERVE_EXISTING_ICONS and ResourceLoader.exists(path):
			var old_res := ResourceLoader.load(path) as PulpBundleData
			if old_res:
				existing_icon = old_res.icon

		var b := PulpBundleData.new()
		b.id = StringName(d.id)
		b.display_name = d.name
		b.description = d.desc
		b.tier = d.tier
		b.branch = d.branch
		b.icon = existing_icon
		var is_ov: bool = d.get("overflow", false)
		b.is_freeplay_overflow = is_ov
		b.max_claims_per_run = 0 if is_ov else 1
		b.unique_per_run = not is_ov

		for k in d.keys():
			if k in ["id", "name", "desc", "tier", "branch", "overflow"]:
				continue
			if k == "unlocks":
				var typed_unlocks: Array[String] = []
				for u in d[k]:
					typed_unlocks.append(str(u))
				b.unlocks = typed_unlocks
			else:
				b.set(k, d[k])

		var err := ResourceSaver.save(b, path)
		if err != OK:
			push_error("Failed to save %s (%d)" % [path, err])

	print("Generated %d bundles (35 All-Sets + 4 Freeplay Overflow)." % defs.size())
