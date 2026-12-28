extends Node

const SAVE_PATH: String = "user://savegame.json"

var save_data: Dictionary = {}


func _ready() -> void:
	save_data = _get_default_save_data()
	load_game()


func _get_default_save_data() -> Dictionary:
	return {
		# --- Currencies & Unlocks ---
		"serpent_fangs": 0,
		"unlocked_classes": [
			"Mulligan", "Larry", "Comboisseur", "Doubles",
			"Ghost", "Tycoon", "Mineral", "Sniper",
		],
		"unlocked_cosmetics": {
			"colors": ["Default White", "Default Purple", "Default Lime"],
			"patterns": ["Default"],
			"backgrounds": ["Default"],
			"avatars": ["Default"],
			"frames": ["Default"],
			"banners": ["Default"],
		},
		"equipped_cosmetics": {
			"head_color": "Default Lime",
			"body_colors": ["Default Purple", null, null, null, null],
			"pattern": "Default",
			"background": "Default",
			"avatar": "Default",
			"frame": "Default",
			"banner": "Default",
		},
		# --- Legacy Class Keys (Kept so menus don't null-ref) ---
		"class_progression": {},
		"class_highest_tier_beaten": {},
		# --- Run Stats ---
		"high_score": 0,
		"highest_garden_reached": 0,
		"best_fruits_in_run": 0,
		"best_bosses_in_run": 0,
		"total_bosses_defeated": 0,
		"total_runs": 0,
		"total_fruits_eaten": 0,
		"total_juice_earned": 0,
		"milestone_progress": {
			"total_deaths": 0,
			"upgrades_purchased": 0,
			"highest_garden_reached": 0,
			"prestiges_completed": 0,
			"rocks_destroyed": 0,
			"combos_achieved": 0,
		},
		"unlocked_milestones": [],
	}


func save_game() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: Could not open save file for writing.")
		return
	file.store_string(JSON.stringify(save_data, "\t"))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return

	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return

	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		push_warning("SaveManager: Save file corrupted or unreadable; using defaults.")
		return

	var loaded: Dictionary = json.data
	for key in save_data.keys():
		if not loaded.has(key):
			continue
		# Merge nested dicts so adding new keys later won't wipe defaults
		if typeof(save_data[key]) == TYPE_DICTIONARY and typeof(loaded[key]) == TYPE_DICTIONARY:
			for sub_key in loaded[key].keys():
				save_data[key][sub_key] = loaded[key][sub_key]
		else:
			save_data[key] = loaded[key]

	# JSON parses numbers as floats in Godot; coerce core counters back to int
	save_data["serpent_fangs"] = int(save_data.get("serpent_fangs", 0))
	save_data["high_score"] = int(save_data.get("high_score", 0))
	save_data["highest_garden_reached"] = int(save_data.get("highest_garden_reached", 0))
	save_data["total_fruits_eaten"] = int(save_data.get("total_fruits_eaten", 0))
	save_data["total_juice_earned"] = int(save_data.get("total_juice_earned", 0))
	save_data["best_fruits_in_run"] = int(save_data.get("best_fruits_in_run", 0))
	save_data["best_bosses_in_run"] = int(save_data.get("best_bosses_in_run", 0))
	save_data["total_bosses_defeated"] = int(save_data.get("total_bosses_defeated", 0))
	save_data["total_runs"] = int(save_data.get("total_runs", 0))


func reset_save_data() -> void:
	save_data = _get_default_save_data()
	save_game()


func get_fangs() -> int:
	return int(save_data.get("serpent_fangs", 0))


func add_fangs(amount: int) -> void:
	if amount <= 0:
		return
	save_data["serpent_fangs"] = get_fangs() + amount
	save_game()


func get_progress_for_class(class_key: String) -> Dictionary:
	if not save_data.class_progression.has(class_key):
		save_data.class_progression[class_key] = { "cleared_tiers": [] }
	elif not save_data.class_progression[class_key].has("cleared_tiers"):
		save_data.class_progression[class_key]["cleared_tiers"] = []
	return save_data.class_progression[class_key]


func record_end_of_run(did_win: bool = false, final_score: int = 0, _total_pulp: int = 0, upgrades_bought: int = 0) -> Dictionary:
	var fruits_eaten: int = maxi(0, GameManager.fruits_eaten_this_run)
	var fangs_earned: int = fruits_eaten
	var bosses_slain: int = GameManager.bosses_defeated
	var garden_reached: int = GameManager.current_garden

	save_data["serpent_fangs"] = get_fangs() + fangs_earned
	save_data["total_runs"] = int(save_data.get("total_runs", 0)) + 1

	var is_new_high_score: bool = final_score > int(save_data["high_score"])
	if is_new_high_score:
		save_data["high_score"] = final_score

	var is_new_best_garden: bool = garden_reached > int(save_data["highest_garden_reached"])
	if is_new_best_garden:
		save_data["highest_garden_reached"] = garden_reached
	if garden_reached > int(save_data["milestone_progress"].get("highest_garden_reached", 0)):
		save_data["milestone_progress"]["highest_garden_reached"] = garden_reached

	var is_new_best_fruits: bool = fruits_eaten > int(save_data.get("best_fruits_in_run", 0))
	if is_new_best_fruits:
		save_data["best_fruits_in_run"] = fruits_eaten

	var is_new_best_bosses: bool = bosses_slain > int(save_data.get("best_bosses_in_run", 0))
	if is_new_best_bosses:
		save_data["best_bosses_in_run"] = bosses_slain

	if not did_win:
		save_data["milestone_progress"]["total_deaths"] = int(save_data["milestone_progress"].get("total_deaths", 0)) + 1

	save_data["total_fruits_eaten"] = int(save_data["total_fruits_eaten"]) + fruits_eaten
	save_data["total_bosses_defeated"] = int(save_data.get("total_bosses_defeated", 0)) + bosses_slain
	save_data["total_juice_earned"] = int(save_data["total_juice_earned"]) + GameManager.total_juice_earned_this_run
	save_data["milestone_progress"]["upgrades_purchased"] = int(save_data["milestone_progress"].get("upgrades_purchased", 0)) + upgrades_bought
	save_data["milestone_progress"]["rocks_destroyed"] = int(save_data["milestone_progress"].get("rocks_destroyed", 0)) + GameManager.rocks_destroyed_this_run

	var toys_snapshot: Array[Dictionary] = []
	var oc_count: int = 0
	for slot: DrinkSlot in GameManager.tray:
		if slot != null and slot.data != null:
			var is_oc: bool = slot.oc_level >= GameManager.MAX_TOY_OC_LEVEL
			if is_oc:
				oc_count += 1
			toys_snapshot.append({
				"name": slot.data.display_name,
				"icon_path": slot.data.icon_path,
				"is_oc": is_oc,
			})

	var died_to_boss: String = ""
	if not did_win and GameManager.is_boss_garden():
		died_to_boss = str(GameManager.get_boss_info(GameManager.active_boss_rule).name)

	save_game()

	return {
		"did_win": did_win,
		"garden_reached": garden_reached,
		"highest_garden": int(save_data["highest_garden_reached"]),
		"is_new_best_garden": is_new_best_garden,
		"fruits_eaten": fruits_eaten,
		"best_fruits": int(save_data["best_fruits_in_run"]),
		"is_new_best_fruits": is_new_best_fruits,
		"bosses_slain": bosses_slain,
		"is_new_best_bosses": is_new_best_bosses,
		"died_to_boss": died_to_boss,
		"rocks_destroyed": GameManager.rocks_destroyed_this_run,
		"final_score": final_score,
		"run_time": GameManager.run_time,
		"fangs_earned": fangs_earned,
		"total_fangs": get_fangs(),
		"toys": toys_snapshot,
		"oc_count": oc_count,
	}
