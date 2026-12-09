extends Node2D

@export var initial_snake_length: int = 1
@export var tile_size: int = 32
# Grid properties, including offset due to centering
var tile_offset: Vector2
var grid_width: int
var grid_height: int


var displayed_score: float = 1.0
@onready var scaling_feed: VBoxContainer = $UI/ScalingPanel/ScalingFeed
const MAX_FEED_LINES: int = 4
const FEED_FONT: Font = preload("res://Assets/Fonts/easvhs.ttf")

var virtual_bonus_length: int = 0
const MAX_PHYSICAL_SEGMENTS: int = 1500
# ---Game State Flags---
var is_game_over: bool = false
var garden_complete_is_pending: bool = false
var upgrade_menu_is_pending: bool = false
var _is_respawning: bool = false
# ---Snake Properties---
var head: CharacterBody2D
var snake_body_segments: Array[Node2D] = []
var trail_pieces: Array = []
var growth_history: Array = []
var growth_progress: float = 0.0

# ---Fruit and Obstacle Spawn
var spawned_obstacles: Array = []
var next_fruit_position: Vector2
var fruit_spawn_is_pending: bool = false
var ghost_fruit_instance = null
var time_since_last_fruit: float = 0.0
var fruit_eaten_in_first_minute: bool = false
var spawned_rock_this_frame: bool = false
# ---UI References---
@onready var banner_hud = $UI/BannerHUD
@onready var ability_hotbar = banner_hud.get_node("HBox/VBox/AbilityHotbar")
@onready var information_panel = banner_hud.get_node("HBox/VBox/InformationPanel")
@onready var last_fruit_label = information_panel.get_node("HBoxMAIN/VBoxMain/TopRow/ComboLabel")
@onready var gps_line = information_panel.get_node("HBoxMAIN/GPSTracker")

@onready var ee_debug_panel = $UI/EasterEggDebugPanel
@onready var credits_canvas = $UI/CreditsCanvas
@onready var end_of_run_screen = $UI/EndOfRunScreen
var hud_refresh_timer: float = 0.0


# ---Preload Scenes
var head_scene = preload("res://Scenes/Snake/snake_head.tscn")
var body_scene = preload("res://Scenes/Snake/snake_body.tscn")
var fruit_scene = preload("res://Scenes/Fruits/fruit.tscn")
var rock_scene = preload("res://Scenes/rock.tscn")
var pause_scene = preload("res://Scenes/Menus/pause_menu.tscn")
var exclamation_scene = preload("res://Scenes/Snake/exclamation.tscn")
var ability_slot_scene = preload("res://Scenes/UI/ability_slot.tscn")
var ghost_fruit_scene = preload("res://Scenes/Fruits/ghost_fruit.tscn")
# ---Shaders---
var trippy_grid_shader = preload("res://Shaders/trippy_grid.gdshader")

# ---Timers and Effects---
@onready var combo_timer = $ComboTimer
@onready var fruit_flood_tick_timer = $FruitFloodTickTimer
@onready var fruit_flood_duration_timer = $FruitFloodDurationTimer
@onready var zenith_timer = $ZenithTimer
@onready var cursed_fruit_timer = $CursedFruitSpawnTimer
# ---Camera and Visuals---
@onready var boundary_indicator = $BoundaryIndicator
@onready var background_rect = $"Background-Color-Rect" 
@onready var dividing_wall_tilemap = $DividingWallTileMap
@onready var camera = $Camera2D
var current_camera_quadrant: int = 0
@onready var lighthouse_pivot = $LighthousePivot

var multiball_clones_this_garden: int = 0
var garden_elapsed_time: float = 0.0
var hit_max_combo_this_garden: bool = false
var visited_quadrants_this_garden: Dictionary = {0: true}
var rocks_erased_this_garden: int = 0
var wrangler_lasso_counter: int = 0
var vacuum_pulse_timer: float = 0.0
var midas_spawn_counter: int = 0
var midas_buff_time_left: float = 0.0
var jukes_this_garden: int = 0

var _clear_beat_active: bool = false

#-------SIGNALS--------#
signal game_is_over(score)

func _ready():
	 # ---Initialize World and Systems---
	rebuild_world_layout()
	# ---Load Config--- 
	var class_data = GameManager.class_data[GameManager.chosen_class]
	# ---Reset Run Stats---
	GameManager.has_died_this_garden = false
	GameManager.fruits_eaten_this_garden = 0
	initial_snake_length = 1
	# ---Speed Setup---
	var start_speed = class_data.start_speed
	#var speed_mod = GameManager.difficulty_data[GameManager.chosen_difficulty].get("speed_multiplier", 1.0)
	# ---Grid Setup---
	tile_offset = Vector2(tile_size / 2.0, tile_size / 2.0)
	# ---Hotbar Setup---
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(64, 0)
	#ability_hotbar.add_child(spacer)
	# This loop will create our 10 ability slots dynamically.
	for i in range(10):
		var slot = ability_slot_scene.instantiate()
		slot.slot_index = i
		slot.activated.connect(_on_ability_slot_activated)
		ability_hotbar.add_child(slot)
		# Set the hotkey label text (1, 2, ..., 9, 0)
		slot.get_node("HotkeyLabel").text = str((i + 1) % 10)
	
	# --- CREATE SNAKE HEAD ---
	head = head_scene.instantiate()
	head.move_speed = start_speed #  Apply the calculated speed to the real head instance.
	head.main = self
	add_child(head)
	# ---POSITION SNAKE---
	var start_quadrant_center = Vector2(4,2)
	head.position = (start_quadrant_center * tile_size) + tile_offset
	current_camera_quadrant = 0
	move_camera_to_quadrant(0)
	
	var behind_direction = -head.current_direction
	for i in range(initial_snake_length - 1):
		var grid_pos = (start_quadrant_center + (behind_direction * (i + 1)))
		var segment_pos = (grid_pos * tile_size) + tile_offset
		add_body_segment_at(segment_pos)
	# --- RESET OBSTACLES & TRAIL
	spawned_obstacles.clear()
	trail_pieces.clear()
	# --- CONNECT CORE SIGNALS ---
	head.moved.connect(on_snake_head_moved)
	head.ate_fruit.connect(on_snake_ate_food)
	head.hit_self.connect(game_over)
	#-------MENUS AND TRANSITION SIGNALS------#
		# ---MAIN REFERENCES---
	$UI/UpgradeMenu.main_game = self
		# ---PULP STAND---
	$UI/UpgradeMenu.skip_garden_pressed.connect(_on_skip_garden_pressed)
	$UI/UpgradeMenu.continue_to_next_garden.connect(_go_to_next_garden)
	GameManager.go_back_garden_requested.connect(_on_go_back_garden_requested)
		# RunInfoOverylay
	information_panel.get_node("HBoxMAIN/BtnPanel/VBoxContainer/ButtonHbox/InformationButton").pressed.connect(func(): $UI/RunInfoOverlay.open_overlay(self))
	information_panel.score_label.modulate = Color.WHITE
	information_panel.score_label.scale = Vector2.ONE
		# ---GAME OVER SCREEN---
	end_of_run_screen.restart_pressed.connect(_on_restart_pressed)
	end_of_run_screen.quit_pressed.connect(_on_quit_to_menu_pressed)
		# ---PAUSE MENU---
	$PauseMenu.resume_game.connect(toggle_pause)
		# ---SCENE TRANSITION---
	SceneTransition.transition_finished.connect(_on_transition_finished)
		# ---FLOATING TEXT FOR SCORE ANIMATION
	#---------EE Debuggin--------#
	ee_debug_panel.get_node("VBoxContainer/CompleteCurrentStepButton").pressed.connect(_on_debug_complete_current_step)
	ee_debug_panel.get_node("VBoxContainer/CompleteAllStepsButton").pressed.connect(_on_debug_complete_all_steps)
	ee_debug_panel.get_node("VBoxContainer/ResetEEProgressButton").pressed.connect(_on_debug_reset_ee_progress)
	ee_debug_panel.get_node("VBoxContainer/JumpToGarden8Button").pressed.connect(_on_debug_jump_to_garden_8)
	ee_debug_panel.get_node("VBoxContainer/CompleteSuperStep10Button").pressed.connect(_on_debug_complete_super_step_10)
	ee_debug_panel.get_node("VBoxContainer/CompleteSuperStep11Button").pressed.connect(_on_debug_complete_super_step_11)
	# ---FINAL UI INITIALIZATION---
	$UI/UpgradeMenu.initialize(self)

	# ---OBSTACLE SETUP---
	setup_initial_obstacles()
	# ---SPAWN INITIAL FRUITS---
	multiball_clones_this_garden = 0
	garden_elapsed_time = 0.0
	hit_max_combo_this_garden = false
	visited_quadrants_this_garden = {0: true}
	for upg_key in GameManager.per_garden_upgrade_keys:
		GameManager.add_upgrade_level(upg_key, 1)
	if GameManager.auto_renew_unlocked and not GameManager.extra_lives_are_capped:
		GameManager.extra_lives += 1
	var pending_positions: Array = []
	for i in range(get_effective_max_fruits()):
		var pos := calculate_safe_spawn_position(pending_positions)
		spawn_fruit(pos)
		pending_positions.append(pos)
	update_fruit_prediction(pending_positions)
	time_since_last_fruit = 0.0
	# ---Timer Signals---
	combo_timer.timeout.connect(_on_combo_timer_timeout)
	zenith_timer.timeout.connect(_on_zenith_timer_timeout)
	fruit_flood_tick_timer.timeout.connect(_on_fruit_flood_tick_timer_timeout)
	fruit_flood_duration_timer.timeout.connect(_on_fruit_flood_duration_timer_timeout)
	$ArenaShrinkTimer.timeout.connect(_on_arena_shrink_timer_timeout)
	cursed_fruit_timer.timeout.connect(_on_cursed_fruit_spawn_timer_timeout)
	# --- post-Init ---
	update_hud()
	apply_persistent_upgrades() # Removed head_timer.start() here
	apply_cosmetic_upgrades()
	#-----Garden 8 Easter Egg Step-----#
	if GameManager.new_game_s_plus_active and GameManager.current_garden == 8:
		fruit_eaten_in_first_minute = false
		$Garden8EggTimer.start()
	
func _process(delta):
	spawned_rock_this_frame = false
	# ---Hard Pause Check---
	if get_tree().paused or is_game_over:
		return

	# ---------------Passive Growth Check-----------
	if not head.move_timer.is_stopped() and not garden_complete_is_pending:
		_calculate_passive_gps()
		growth_progress += GameManager.passive_gps * delta
		if growth_progress >= 1.0:
			var segments_to_grow = floori(growth_progress)
			growth_progress -= segments_to_grow
			grow_snake(segments_to_grow)
			check_for_garden_completion()
		
		if midas_buff_time_left > 0.0:
			midas_buff_time_left = maxf(0.0, midas_buff_time_left - delta)

		
		
		GameManager.run_time += delta
		garden_elapsed_time += delta
		time_since_last_fruit += delta

		hud_refresh_timer += delta
		if hud_refresh_timer >= 0.066:
			hud_refresh_timer = 0.0
			update_hud()

	_update_smooth_hud_widgets(delta)

	# ---Trail Fade Logic---
	if not head.move_timer.is_stopped():
		# Handle the trail fading logic
		for i in range(trail_pieces.size() - 1, -1, -1):
			var piece = trail_pieces[i]
			piece.time_left -= delta
			piece.node.color.a = piece.time_left / 5.0 
			if piece.time_left <= 0:
				piece.node.queue_free()
				trail_pieces.remove_at(i)
	# ---Fruit Foresight: Ghost Fruit Occupied?
	if GameManager.fruit_foresight_unlocked and is_instance_valid(ghost_fruit_instance) and ghost_fruit_instance.visible:
		if positions_are_equal(head.global_position, ghost_fruit_instance.position):
			print("Snake occupied ghost spot! Finding new spot!")
			update_fruit_prediction()
	# ---Patient Gardener: Ripening Check---
	if not head.move_timer.is_stopped() and GameManager.patient_gardener_level > 0:
		for fruit in get_tree().get_nodes_in_group("fruits"):
			# We now check if the fruit has a "ripen" method. Both Fruit and GoldenFruit do.
			if fruit.has_method("ripen") and not fruit.is_ripe and fruit.time_left_to_ripen > 0:
				fruit.time_left_to_ripen -= delta
				if fruit.time_left_to_ripen <= 0:
					fruit.ripen()

func _unhandled_input(event: InputEvent) -> void:
	# ---ESC---
	if event.is_action_pressed("ui_cancel") and not is_game_over:
		toggle_pause()
	# ---CTRL---
	if event.is_action_pressed("show_hud"):
		var tween = create_tween()
		tween.tween_property($UI/BannerHUD, "modulate:a", 1.0, 0.2)
		tween.parallel().tween_property($UI/ScalingPanel, "modulate:a", 1.0, 0.2)
		tween.parallel().tween_property(gps_line, "modulate:a", 1.0, 0.2)
	elif event.is_action_released("show_hud"):
		var tween = create_tween()
		tween.tween_property($UI/BannerHUD, "modulate:a", 0.1, 1.0)
		tween.parallel().tween_property($UI/ScalingPanel, "modulate:a", 0.1, 1.0)
		tween.parallel().tween_property(gps_line, "modulate:a", 0.1, 1.0)
	if event.is_action_pressed("ui_F1"):
		ee_debug_panel.visible = not ee_debug_panel.visible
	if not _is_gameplay_active():
		return

	for i in range(10):
		if event.is_action_pressed("activate_slot_" + str(i + 1)):
			_on_ability_slot_activated(i)
	
	if event is InputEventKey and event.pressed and event.keycode == KEY_TAB and not is_game_over:
		$UI/RunInfoOverlay.open_overlay(self)
	
	
##Tenderizer, Burrow, Phase Shift Auto-Activate (move down list for active)
func _on_ability_slot_activated(slot_index: int):
	if not _is_gameplay_active():
		return
	# Check if there's actually an ability in this slot
	if slot_index >= GameManager.equipped_abilities.size(): return # Slot is empty, do nothing

	var ability_key = GameManager.equipped_abilities[slot_index]
	var ability_data = GameManager.ability_charges.get(ability_key)
	
	# Ability charge check
	if ability_data and ability_data.current > 0:
		if ability_data.current > 0:
			if ability_key in ["Tenderizer", "Burrow", "Phase Shift"]: return
			else:
				GameManager.abilities_used_this_garden += 1
				ability_data.current -= 1

		match ability_key:
			"Banana Bounty": activate_banana_bounty()
			"Zenith": activate_zenith()
			"Lasso Larry": perform_lasso_larry()
			"Mulligan Munchie": ability_data.current += 1

		if GameManager.bundle_juice_per_ability > 0:
			GameManager.add_juice(GameManager.bundle_juice_per_ability)
			
		print("Ability used: ", ability_key)
		update_hud()
			

func toggle_pause():
	if get_tree().paused:
		get_tree().paused = false
		$PauseMenu.visible = false
	else:
		#update score when pause is pressed
		var current_score = get_current_score()
		$PauseMenu.display_score(current_score)
		#actually pause the game
		get_tree().paused = true
		$PauseMenu.visible = true

## Class Mod. * Bundle Spd Mod. * is_tier_1?
func apply_persistent_upgrades():
	var class_data = GameManager.class_data[GameManager.chosen_class]
	var final_speed: float = class_data.start_speed * GameManager.speed_multiplier_class_mod * GameManager.bundle_speed_mult
	if GameManager.is_tier_active(1):
		final_speed *= 0.85
	if GameManager.speed_increase_on_eat:
		final_speed *= pow(0.99, GameManager.fruits_eaten_this_run)
	head.move_timer.wait_time = clampf(final_speed, 0.05, 1.0)


func check_for_garden_completion():
	if garden_complete_is_pending or is_game_over:
		return

	var current_score = get_current_score()
	var current_garden_id = GameManager.current_garden
	var current_goal = GameManager.get_effective_garden_goal(current_garden_id)
	if current_score >= current_goal:
		print("Garden ", current_garden_id, " complete! Stopping snake immediately.")
		garden_complete_is_pending = true
		head.move_timer.stop()
		head.head_area.set_deferred("monitoring", false)
		$ComboTimer.stop()

		var exclamation = exclamation_scene.instantiate()
		exclamation.global_position = head.global_position
		add_child(exclamation)

		call_deferred("_start_end_of_garden_sequence")

func _calculate_garden_bonuses() -> Dictionary:
	var bonuses := {"bonus_list": [], "total_juice": 0}
	var garden_id: int = GameManager.current_garden

	# 1. Flat Garden Stipend (0 on Doubles; T4 cuts by 50%)
	var stipend: int = GameManager.get_garden_stipend(garden_id)
	if stipend > 0:
		bonuses.total_juice += stipend
		bonuses.bonus_list.append("Garden Stipend: +%d L" % stipend)
		
	# 2. Bankroll Interest (skipped on Doubles or Tycoon tax)
	var threshold: int = maxi(1, 5 - GameManager.bundle_interest_threshold_reduction)
	var cap: int = (5 + GameManager.bundle_interest_cap_bonus) * (2 if GameManager.is_set_awakened(PulpBundleData.BundleBranch.BANKROLL) else 1)
	if not GameManager.no_interest and GameManager.juice >= threshold and GameManager.juice_tax_rate <= 0.0:
		var interest: int = mini(cap, floori(float(GameManager.juice) / float(threshold)))
		bonuses.total_juice += interest
		bonuses.bonus_list.append("Bankroll Interest: +%d L" % interest)
	#--------------------------------------------------------------------------#
	# 3. Harvest Haul
	if GameManager.bundle_harvest_juice_per_fruit > 0.0 and GameManager.fruits_eaten_this_garden > 0:
		var harvest_mult: float = GameManager.bundle_harvest_juice_mult
		if GameManager.golden_handshake_level > 0:
			harvest_mult += 0.25 * GameManager.golden_handshake_level
		var harvest_juice: int = floori(GameManager.fruits_eaten_this_garden * GameManager.bundle_harvest_juice_per_fruit * harvest_mult)
		if harvest_juice > 0:
			bonuses.total_juice += harvest_juice
			bonuses.bonus_list.append("Harvest Haul (%d Fruits): +%d L" % [GameManager.fruits_eaten_this_garden, harvest_juice])
	
	
	# 4. The Needle (stackable +3 L for winning in < 5 fruits)
	if GameManager.bundle_clean_clear_bonus > 0 and GameManager.fruits_eaten_this_garden < 5:
		bonuses.total_juice += GameManager.bundle_clean_clear_bonus
		bonuses.bonus_list.append("The Needle (%d Fruits): +%d L" % [GameManager.fruits_eaten_this_garden, GameManager.bundle_clean_clear_bonus])
	
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.HAZARD_PAY) and GameManager.fruits_eaten_this_garden < 5:
		bonuses.total_juice += 5
		bonuses.bonus_list.append("Hazard Pay (<5 Fruits): +5 L")
	
	
	# 5. Geological Survey (remaining rocks -> Juice)
	if GameManager.geological_survey_unlocked and not spawned_obstacles.is_empty():
		var remaining_rocks: int = spawned_obstacles.size()
		var bonus_per_rock: float = 0.2
		if GameManager.geological_survey_multiplies:
			bonus_per_rock *= remaining_rocks
		if GameManager.calculated_risk_unlocked:
			bonus_per_rock *= 2.0
		var survey_juice: int = floori(remaining_rocks * bonus_per_rock)
		if survey_juice > 0:
			bonuses.total_juice += survey_juice
			bonuses.bonus_list.append("Geological Survey (%d Rocks): +%d L" % [remaining_rocks, survey_juice])
	
	# 6. Rock Out (+1 L per planned rock erased)
	if rocks_erased_this_garden > 0:
		bonuses.total_juice += rocks_erased_this_garden
		bonuses.bonus_list.append("Rock Out (%d Rocks Cleared): +%d L" % [rocks_erased_this_garden, rocks_erased_this_garden])
	
	return bonuses

func show_ghost_fruit():
	if not GameManager.fruit_foresight_unlocked or next_fruit_position == Vector2(-100, -100):
		if is_instance_valid(ghost_fruit_instance):
			ghost_fruit_instance.visible = false
		return

	if not is_instance_valid(ghost_fruit_instance):
		ghost_fruit_instance = ghost_fruit_scene.instantiate()
		ghost_fruit_instance.position = next_fruit_position
		call_deferred("add_child", ghost_fruit_instance)
	else:
		ghost_fruit_instance.position = next_fruit_position
		ghost_fruit_instance.visible = true

func move_camera_to_quadrant(quadrant_index: int):
	var final_camera_pos: Vector2
	
	if not GameManager.shatter_reality_unlocked:
		# In single-garden mode, center the camera on the current (expanding) garden
		print("current grid width and height: ", grid_width, " x ", grid_height)
		var center_pos = Vector2(grid_width / 2.0, grid_height / 2.0)
		final_camera_pos = (center_pos * tile_size)
	else:
		# In shattered mode, jump between the fixed centers of the 40x30 quadrants
		var target_pos = Vector2.ZERO
		match quadrant_index:
			0: target_pos = Vector2(20, 15) # Center of top-left
			1: target_pos = Vector2(60, 15) # Center of top-right
			2: target_pos = Vector2(20, 45) # Center of bottom-left
			3: target_pos = Vector2(60, 45) # Center of bottom-right
		final_camera_pos = (target_pos * tile_size)
	
	# Use a tween to smoothly pan the camera to its new fixed point.
	var tween = create_tween()
	tween.tween_property(camera, "global_position", final_camera_pos, 0.2).set_trans(Tween.TRANS_SINE)

func update_camera_quadrant():
	# This function only does something if the world is shattered
	if not GameManager.shatter_reality_unlocked:
		return

	var head_grid_pos = Vector2i((head.position - tile_offset) / tile_size)
	var new_quadrant = -1

	# Determine which quadrant the head is currently in
	var in_right_half = head_grid_pos.x >= 40
	var in_bottom_half = head_grid_pos.y >= 30

	if not in_right_half and not in_bottom_half: new_quadrant = 0 # Top-Left
	elif in_right_half and not in_bottom_half: new_quadrant = 1  # Top-Right
	elif not in_right_half and in_bottom_half: new_quadrant = 2  # Bottom-Left
	else: new_quadrant = 3                                      # Bottom-Right

	# If the snake has moved to a new quadrant, move the camera
	if new_quadrant != current_camera_quadrant:
		visited_quadrants_this_garden[new_quadrant] = true
		print("Changing camera to quadrant: ", new_quadrant)
		current_camera_quadrant = new_quadrant
		move_camera_to_quadrant(current_camera_quadrant)

func handle_meta_upgrade_purchase(upgrade_key: String):
	print("Handling meta upgrade purchase: ", upgrade_key)

	# We use a match statement to apply the correct effect.
	match upgrade_key:
		"Synapse Slot":
			GameManager.max_ability_slots += 1
		"Chroma Scales":
			GameManager.chroma_scales_level += 1
			apply_cosmetic_upgrades()
		"Themed Tickers":
			GameManager.themed_tickers_level += 1
		"The Gambit":
			GameManager.the_gambit_level += 1
		"Four Leaf Clover":
			GameManager.four_leaf_clover_level += 1
		"Compound Interest":
			GameManager.compound_interest_level += 1
			update_progression()
			update_hud()

func update_boundary_visuals():
	
	if GameManager.fold_space_unlocked:
		$BoundaryIndicator.visible = false
		return
	
	$BoundaryIndicator.visible = true
	
	# This function now resizes BOTH the boundary and the background.
	var world_size_pixels = Vector2(grid_width * tile_size, grid_height * tile_size)
	boundary_indicator.set_deferred("size", world_size_pixels)
	background_rect.set_deferred("size", world_size_pixels)
	
	# Ensure they are positioned at the top-left corner.
	boundary_indicator.position = Vector2.ZERO
	background_rect.position = Vector2.ZERO
	
func update_hud():
	# --- 1. GATHER ALL DATA ---
	var data = {} # Create an empty dictionary to hold all our info
	
	# Player Stats - Player_Name, Level, Score, XP_max, XP_min, Juice, Pulp
	data["player_name"] = GameManager.chosen_class.capitalize()
	data["xp_value"] = roundi(displayed_score)
	data["juice"] = GameManager.juice
	data["extra_lives"] = GameManager.extra_lives
	data["is_last_stand"] = (GameManager.extra_lives == 0) and (GameManager.last_stand_gps_unlocked or GameManager.last_stand_unlocked)
	# Timers & Performance --- Run Time String
	var minutes = int(GameManager.run_time / 60)
	var seconds = int(GameManager.run_time) % 60
	var tenths = int(fmod(GameManager.run_time, 1.0) * 10)
	data["run_time_string"] = "%d:%02d.%d" % [minutes, seconds, tenths] if minutes > 0 else "%02d.%d" % [seconds, tenths]
	# Frenzy Stats --- Sugar Rush, Combo is active, Combo Window Time, Combo Count, Active Recipe, Recipe Progress
	data["sugar_rush_unlocked"] = true
	data["combo_is_active"] = GameManager.is_zenith_active or not $ComboTimer.is_stopped()
	data["combo_window_time"] = $ComboTimer.time_left
	data["combo_count"] = GameManager.current_combo
	# Garden Info --- Garden Name, Garden Number, Current Score, Garden Goal
	data["garden_name"] = GameManager.garden_data[GameManager.current_garden]["name"]
	data["garden_number"] = GameManager.current_garden
	data["current_score"] = roundi(displayed_score)
	data["garden_goal"] = GameManager.get_effective_garden_goal(GameManager.current_garden)
	# --- Calculate GPS ---
	var five_seconds_ago = GameManager.run_time - 5.0
	var growth_in_last_5s = 0.0
	# Prune old data from our history array
	for i in range(growth_history.size() - 1, -1, -1):
		if growth_history[i].time < five_seconds_ago:
			growth_history.remove_at(i)
		else:
			growth_in_last_5s += growth_history[i].growth
	# Add the final calculated GPS to our data dictionary
	data["current_gps"] = growth_in_last_5s / 5.0
	var gps_color: Color = get_gps_pace_color(data["current_gps"])
	data["gps_color"] = gps_color
	# --- 2. SEND DATA TO UI ---
	# Now, we pass this big dictionary to our UI scenes.
	information_panel.update_display(data)
	update_ability_hotbar()

func get_equipped_abilities() -> Array:
	var equipped = []
	for ability_key in GameManager.equipped_abilities:
		var charge_data = GameManager.ability_charges.get(ability_key, {"current": 0})
		equipped.append({ability_key: charge_data.current})
	return equipped

func update_ability_hotbar():
	var equipped_abilities_with_charges = get_equipped_abilities()
	for i in range(ability_hotbar.get_child_count()):
		var slot = ability_hotbar.get_child(i)
		if i < equipped_abilities_with_charges.size():
			slot.visible = true
			var ability_data = equipped_abilities_with_charges[i]
			slot.update_display(ability_data.keys()[0], ability_data.values()[0])
		else:
			slot.visible = false

func update_fruit_prediction(additional_unsafe_positions: Array = []):
	next_fruit_position = calculate_safe_spawn_position(additional_unsafe_positions)
	show_ghost_fruit()

func _on_quit_to_menu_pressed():
	get_tree().paused = false
	SceneTransition.transition_to("res://Scenes/Menus/main_menu.tscn")

func on_snake_head_moved(head_previous_position: Vector2):
	if snake_body_segments.is_empty():
		if GameManager.sovereign_trail_level > 0:
			spawn_trail_piece(head_previous_position)
	else:
		var tail_previous_position = snake_body_segments.back().global_position
		var target_position = head_previous_position
		for segment in snake_body_segments:
			var old_position = segment.global_position
			segment.global_position = target_position
			target_position = old_position
		if GameManager.sovereign_trail_level > 0:
			spawn_trail_piece(tail_previous_position)

	_update_snake_visuals()
	update_camera_quadrant()

	if fruit_spawn_is_pending:
		_respawn_missing_fruits()

func spawn_fruit(spawn_position: Vector2):
	var fruit_key = "" # This will be the final decision
	
	# PRIORITY 1: Check for "Last Stand" override.
	if GameManager.last_stand_unlocked and GameManager.extra_lives == 0 and randf() < 0.4:
		print("LAST STAND! A glimmer of hope appears...")
		fruit_key = "GoldenFruit"
	elif randf() < GameManager.get_golden_fruit_chance(spawned_obstacles.size()):
		fruit_key = "GoldenFruit"
	elif GameManager.border_czar_unlocked and is_on_border(spawn_position) and randf() < 0.5:
		fruit_key = "GoldenFruit"
	
	
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.MIDAS):
		midas_spawn_counter += 1
		if midas_spawn_counter % 4 == 0:
			fruit_key = "GoldenFruit"
	
	# 3. Instantiate the correct fruit.
	var fruit = instantiate_fruit_from_key(fruit_key)
	
	# 4. Apply visuals and place the fruit at the position it was given.
	if GameManager.masters_blueprint_unlocked:
		fruit.get_node("FillSprite").modulate = Color("AFEEEE")
			
	fruit.add_to_group("fruits")
	fruit.position = spawn_position
	apply_fruit_pickup_area(fruit)
	fruit.set_meta("spawn_time", GameManager.run_time)
	call_deferred("add_child", fruit)

func instantiate_fruit_from_key(key: String) -> Node2D:
	match key:
		"GoldenFruit": return preload("res://Scenes/Fruits/golden_fruit.tscn").instantiate()
		_: return fruit_scene.instantiate()

func destroy_obstacle(obstacle_node, from_eat: bool = false):
	if not is_instance_valid(obstacle_node) or not (obstacle_node in spawned_obstacles):
		return

	var queue: Array = [obstacle_node]
	var destroyed_count: int = 0
	var quarry_blast_count: int = 0
	var neighbor_offsets: Array[Vector2] = [
		Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
		Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)
	]

	# Claim the starting rock immediately so nothing can re-queue it
	spawned_obstacles.erase(obstacle_node)

	while not queue.is_empty():
		var rock = queue.pop_front()
		if not is_instance_valid(rock):
			continue

		var rock_pos: Vector2 = rock.position
		var is_first_eaten: bool = from_eat and destroyed_count == 0
		destroyed_count += 1
		GameManager.rocks_destroyed_this_run += 1

		if not is_first_eaten and GameManager.is_set_awakened(PulpBundleData.BundleBranch.QUARRY):
			quarry_blast_count += 1

		# Disable collisions right away so the shrinking rock can't re-trigger
		if rock is Area2D:
			rock.set_deferred("monitoring", false)
			rock.set_deferred("monitorable", false)

		var tween := create_tween()
		tween.tween_property(rock, "scale", Vector2.ZERO, 0.2)
		tween.tween_callback(rock.queue_free)

		if GameManager.pop_rocks_unlocked:
			for offset in neighbor_offsets:
				var neighbor_pos: Vector2 = rock_pos + (offset * tile_size)
				for i in range(spawned_obstacles.size() - 1, -1, -1):
					var candidate = spawned_obstacles[i]
					if is_instance_valid(candidate) and positions_are_equal(candidate.position, neighbor_pos):
						spawned_obstacles.remove_at(i)
						queue.append(candidate)

	# Batched payouts & ScalingFeed (no 40-line feed spam on brick blasts)
	if GameManager.stone_blood_unlocked and destroyed_count > 0:
		var total_l: int = destroyed_count * 2
		GameManager.add_juice(total_l)
		push_scaling_feed("STONE BLOOD  +%d L" % total_l, Color.CYAN)

	if quarry_blast_count > 0:
		GameManager.current_combo = mini(maxi(2, GameManager.current_combo * 2), get_max_combo())
		GameManager.geode_rocks_eaten_this_run += quarry_blast_count
		push_scaling_feed("QUARRY x%d  +%.2fx ALL" % [quarry_blast_count, quarry_blast_count * 0.20], Color.ORANGE)

func update_grid_dimensions() -> void:
	var dims: Vector2i = GameManager.get_grid_dimensions()
	grid_width = dims.x
	grid_height = dims.y
	if GameManager.shatter_reality_unlocked:
		# If shattered, the world is a fixed super-grid.
		grid_width = 80
		grid_height = 60
	elif GameManager.edge_lord_level == 0 and GameManager.is_tier_active(7):
		grid_width = 8
		grid_height = 6


func rebuild_world_layout():
	# The order of these calls is CRITICAL.
	# 1. First, always calculate the correct grid dimensions.
	update_grid_dimensions()
	
	# 2. Then, draw the boundary to match those new dimensions.
	update_boundary_visuals()
	
	# 3. Finally, draw the dividing walls if necessary, using the new dimensions.
	setup_shattered_reality()
	
	# 4. Position the camera correctly.
	move_camera_to_quadrant(0)

func setup_initial_obstacles():
	spawned_obstacles.clear()

	if GameManager.zoning_ordinance_level >= 4:
		return

	var base_obstacle_count: int = GameManager.garden_data[GameManager.current_garden]["obstacle_count"]
	var geomancer_penalty: int = (GameManager.fertile_ground_level * 5) + \
								 (GameManager.mineral_rich_soil_level * 5)
	var total_rocks: float = float(base_obstacle_count + geomancer_penalty + GameManager.bundle_flat_rocks)

	total_rocks *= GameManager.obstacle_modifier
	if GameManager.bundle_rock_scale_bonus != 0.0:
		total_rocks *= maxf(0.0, 1.0 + GameManager.bundle_rock_scale_bonus)
	if GameManager.is_tier_active(5):
		total_rocks *= 2.0
	
	
	var planned_rocks: int = clampi(roundi(total_rocks), 0, floori(grid_width * grid_height * 0.65))
	total_rocks *= GameManager.bundle_rock_retention_mult
	
	
	if GameManager.bundle_rock_reduction_per_death > 0.0 and GameManager.times_died_this_run > 0:
		var fire_mult := clampf(1.0 - (GameManager.times_died_this_run * GameManager.bundle_rock_reduction_per_death), 0.0, 1.0)
		total_rocks *= fire_mult
	
	
	
	var max_board_rocks := floori(grid_width * grid_height * 0.65)
	var final_obstacle_count := clampi(roundi(total_rocks), 0, max_board_rocks)
	
	print("This garden will have %s rocks." % final_obstacle_count)
	
	rocks_erased_this_garden = maxi(0, planned_rocks - final_obstacle_count) if GameManager.rock_out_payout_unlocked else 0
	
	if GameManager.stone_blood_unlocked:
		_spawn_rocks_bottom_brick(final_obstacle_count)
	else:
		for i in range(final_obstacle_count):
			spawn_rock()
			
func _spawn_rocks_bottom_brick(rock_count: int) -> void:
	var head_grid_pos := Vector2i((head.global_position - tile_offset) / tile_size)
	var placed := 0
	for y in range(grid_height - 1, -1, -1):
		for x in range(grid_width):
			if placed >= rock_count:
				return
			var gp := Vector2i(x, y)
			# Leave a 2-tile safety margin around the snake's starting tile
			if absi(gp.x - head_grid_pos.x) <= 2 and absi(gp.y - head_grid_pos.y) <= 2:
				continue
			var rock := rock_scene.instantiate()
			var gray_value := randf_range(0.4, 0.7)
			rock.get_node("FillSprite").modulate = Color(gray_value, gray_value, gray_value)
			rock.position = (Vector2(gp) * tile_size) + tile_offset
			spawned_obstacles.append(rock)
			add_child(rock)
			placed += 1


func is_in_safe_zone(grid_pos: Vector2i) -> bool:
	var zone_level = GameManager.zoning_ordinance_level
	if zone_level <= 0:
		return false

	var half_width = grid_width / 2.0
	var half_height = grid_height / 2.0
	
	# Level 1 protects Top-Left
	if zone_level >= 1 and grid_pos.x < half_width and grid_pos.y < half_height:
		return true
	# Level 2 also protects Top-Right
	if zone_level >= 2 and grid_pos.x >= half_width and grid_pos.y < half_height:
		return true
	# Level 3 also protects Bottom-Left
	if zone_level >= 3 and grid_pos.x < half_width and grid_pos.y >= half_height:
		return true
	# Level 4 also protects Bottom-Right
	if zone_level >= 4 and grid_pos.x >= half_width and grid_pos.y >= half_height:
		return true
		
	return false

func spawn_rock():
	var safe_position = calculate_safe_spawn_position()
	
	# If no safe spot was found, do nothing.
	if safe_position == Vector2(-100, -100):
		return

	# Once a valid spot is found, spawn the rock there.
	var rock = rock_scene.instantiate()
	var gray_value = randf_range(0.4, 0.7)
	rock.get_node("FillSprite").modulate = Color(gray_value, gray_value, gray_value)
	rock.position = safe_position
	spawned_obstacles.append(rock)
	add_child(rock)

func spawn_trail_piece(pos: Vector2):
	var trail_piece = ColorRect.new()
	trail_piece.color = Color("LIGHT_CYAN", 0.3)
	trail_piece.size = Vector2(tile_size, tile_size)
	# We subtract the offset because a ColorRect's origin is its top-left.
	trail_piece.position = pos - tile_offset
	
	$TrailContainer.add_child(trail_piece)
	trail_pieces.append({"node": trail_piece, "time_left": 5.0})


func grow_snake(segments_to_add: int):
	if segments_to_add <= 0:
		return

	var physical_cap := mini(grid_width * grid_height, MAX_PHYSICAL_SEGMENTS)
	var physical_room := maxi(0, physical_cap - snake_body_segments.size())
	var physical_to_add := mini(segments_to_add, physical_room)
	var virtual_to_add := segments_to_add - physical_to_add

	virtual_bonus_length += virtual_to_add

	if physical_to_add > 0:
		var ghost_segment_count := get_ghost_segment_count()
		var total_segments_after_add := snake_body_segments.size() + physical_to_add
		var ghost_color := Color("AFEEEE60")
		var loadout = SaveManager.save_data.equipped_cosmetics
		var pattern_data = GameManager.cosmetic_data.Patterns.get(loadout.pattern) if GameManager.chroma_scales_enabled else null
		var was_empty := snake_body_segments.is_empty()

		for i in range(physical_to_add):
			var new_segment_position: Vector2
			if snake_body_segments.is_empty():
				new_segment_position = head.global_position - (head.current_direction * tile_size)
			else:
				new_segment_position = snake_body_segments.back().global_position

			var new_segment = body_scene.instantiate()
			new_segment.position = new_segment_position

			var new_segment_index := snake_body_segments.size()
			var fill_sprite = new_segment.get_node_or_null("FillSprite")
			if fill_sprite:
				if new_segment_index >= total_segments_after_add - ghost_segment_count:
					fill_sprite.modulate = ghost_color
				elif pattern_data:
					var pattern_sequence = pattern_data.sequence
					var color_index = pattern_sequence[new_segment_index % pattern_sequence.size()]
					if color_index < loadout.body_colors.size():
						var color_key = loadout.body_colors[color_index]
						if color_key != null:
							var color_data = GameManager.cosmetic_data.Colors.get(color_key)
							if color_data:
								fill_sprite.modulate = Color(color_data.hex_code)
				else:
					fill_sprite.modulate = Color.PURPLE

			add_child(new_segment)
			snake_body_segments.append(new_segment)

		if was_empty:
			head.on_first_segment_spawned()

	growth_history.append({"growth": segments_to_add, "time": GameManager.run_time})
	update_progression()



func is_position_on_dividing_wall(grid_pos: Vector2i) -> bool:
	# If Shatter Reality isn't unlocked, there are no dividing walls.
	if not GameManager.shatter_reality_unlocked:
		return false
		
	# get_cell_source_id returns -1 if the cell is empty.
	# So, if it's NOT -1, it means there's a wall tile there.
	return dividing_wall_tilemap.get_cell_source_id(0, grid_pos) != -1

func setup_shattered_reality():
	dividing_wall_tilemap.clear() # Clear any old walls

	if not GameManager.shatter_reality_unlocked:
		return # Do nothing if the upgrade isn't active

	var dividing_line_x = 40
	var dividing_line_y = 30
	var dash_pattern = 4 # Draw a tile every 4 spaces to create a dashed line
	
	# Draw the vertical dashed line
	for y in range(grid_height):
		if y % dash_pattern < dash_pattern / 2.0: # This creates the on/off pattern
			dividing_wall_tilemap.set_cell(0, Vector2i(dividing_line_x, y), 0, Vector2i(0,0))

	# Draw the horizontal dashed line
	for x in range(grid_width):
		if x % dash_pattern < dash_pattern / 2.0:
			dividing_wall_tilemap.set_cell(0, Vector2i(x, dividing_line_y), 0, Vector2i(0,0))

func _update_snake_after_teleport(new_position: Vector2):
	# Set the head's new position
	head.global_position = new_position
	# Now that the head has moved, we can safely update the body's position to follow it.
	on_snake_head_moved(new_position)


func update_progression():
	check_for_garden_completion()



func _start_end_of_garden_sequence():
	# --- State 0: Easter Egg Check ---
	_check_for_easter_egg_step_completion()
	# --- State 1: Freeze Snake & Play Threshold Clear Beat ---
	head.move_timer.stop()
	$ComboTimer.stop()

	var score = get_current_score()
	await _play_garden_clear_beat(score)
	garden_complete_is_pending = false

	var bonus_data = _calculate_garden_bonuses()
	GameManager.juice += bonus_data.total_juice
	GameManager.total_juice_earned_this_run += bonus_data.total_juice


	
	var results_screen = $UI/GardenCompleteScreen
	var garden_id = GameManager.current_garden
	var diff_data = GameManager.difficulty_data.get(GameManager.chosen_difficulty)
	var campaign_length = diff_data.campaign_length if diff_data else GameManager.CAMPAIGN_LENGTH
	var is_final_garden = (garden_id == campaign_length)
	var is_final_win = (is_final_garden and score >= GameManager.get_effective_garden_goal(GameManager.current_garden))
	
	if is_final_garden:
		print("Campaign Complete! Updating Progression")
		if GameManager.current_difficulty_tier == 7 and not GameManager.should_spawn_corrupted_ouroboros:
			_start_garden_13()
			return
		is_game_over = true
		head.head_area.set_deferred("monitoring", false)
		await _play_victory_snake_ritual()
		await SceneTransition.play_cover_animation("flakes")
		gps_line.visible = false
		
		var summary = SaveManager.record_end_of_run(
			true,
			score,
			GameManager.total_juice_earned_this_run,
			GameManager.upgrades_purchased_this_run
		)
		await end_of_run_screen.show_results(summary)
		await SceneTransition.uncover_screen("curtains")
		return
	
	
	await SceneTransition.play_cover_animation("flakes")
	gps_line.visible = false
	
	
	results_screen.visible = true
	await SceneTransition.uncover_screen("curtains")
	results_screen.display_results(
		GameManager.garden_data[garden_id]["name"],
		bonus_data.bonus_list,
		bonus_data.total_juice,
		is_final_garden,
		is_final_win
	)
	await results_screen.continue_pressed
	_transition_to_shop()



func _play_garden_clear_beat(final_score: int) -> void:
	_clear_beat_active = true
	var lbl: RichTextLabel = information_panel.score_label
	lbl.pivot_offset = lbl.size / 2.0

	# 1. Rapidly roll the remaining score across the goal threshold (0.25s)
	var roll_tween := create_tween()
	roll_tween.tween_property(self, "displayed_score", float(final_score), 0.25).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	await roll_tween.finished
	displayed_score = float(final_score)

	# 2. Pop the score label green + flash border & feed so the clear registers
	lbl.modulate = Color.LIME_GREEN
	if is_instance_valid(boundary_indicator):
		boundary_indicator.modulate = Color.LIME_GREEN
	push_scaling_feed("GARDEN %d CLEARED!" % GameManager.current_garden, Color.LIME_GREEN)

	var pop_tween := create_tween()
	pop_tween.tween_property(lbl, "scale", Vector2(1.25, 1.25), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop_tween.tween_property(lbl, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_SINE)
	await pop_tween.finished

	# 3. Brief beat to read the green passing score before flakes cover the screen
	await get_tree().create_timer(0.15).timeout
	_clear_beat_active = false





func _transition_to_shop():
	var garden_id = GameManager.current_garden
	if garden_id >= GameManager.CAMPAIGN_LENGTH:
		SceneTransition.transition_to("res://Scenes/Menus/main_menu.tscn")
		return

	await SceneTransition.play_cover_animation("drip")
	await get_tree().process_frame
	$UI/GardenCompleteScreen.visible = false
	$UI/UpgradeMenu.open_shop()
	await SceneTransition.uncover_screen("drip")




func _on_garden_complete_continue_pressed():
	# This is called by the results screen button.
	# Note: It no longer needs to be async.
	pass # The master sequence is already waiting for the signal.


func _on_pulpsicle_stand_continue_pressed():
	_go_to_next_garden()

func _recharge_all_abilities():
	print("Recharging all abilities for the new garden!")
	for ability_key in GameManager.ability_charges:
		var ability_data = GameManager.ability_charges[ability_key]
		ability_data.current = ability_data.total

func recharge_random_ability():
	print("CUSTOM CUISINE: Attempting to recharge a random ability...")
	
	# 1. Get the list of all abilities the player currently has equipped.
	var available_abilities = get_equipped_abilities()
	
	# 2. If they don't have any abilities, do nothing.
	if available_abilities.is_empty():
		return
		
	# 3. Pick a random ability from the list.
	var chosen_ability = available_abilities.pick_random()
	
	# 4. Check if this ability actually uses charges.
	if chosen_ability in GameManager.ability_charges:
		# 5. If yes, grant one charge.
		GameManager.ability_charges[chosen_ability] += 1
		print("Recharged 1 charge of " + chosen_ability)
		
		# 6. Update the HUD to show the new charge count.
		update_hud()

func activate_tenderizer():
	# Tenderizer is a passive "on-next-hit" ability, so it doesn't do anything
	# when you press the key. Its logic is handled entirely in the collision check.
	# We could play a small sound effect here to confirm the hotkey press.
	print("Tenderizer is ready to rock! NEOWWWW")

func _on_upgrade_menu_upgrade_selected(upgrade_name: String) -> void:
	print("Player chose upgrade: ", upgrade_name)
	GameManager.add_upgrade_level(upgrade_name, 1)

	match upgrade_name:
		"Gluttons Greed":
			GameManager.fruit_reward += get_effective_max_fruits()
		"Liquidation":
			GameManager.add_juice(GameManager.juice)
		"Lasso Rhythm":
			GameManager.lasso_rhythm_counter = 0
		"Edge Lord", "Shatter Reality":
			# Updates grid_width/grid_height for the Stats tab without redrawing the paused garden
			update_grid_dimensions()
		"Snake Clicker":
			# Keeps Passive GPS live on the Stats tab and scrolling ticker while paused
			_calculate_passive_gps()

	update_ability_hotbar()
	call_deferred("update_hud")



func _on_combo_timer_timeout():
	var half_max := maxi(1, floori(get_max_combo() * 0.5))
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.TEMPO) and GameManager.highest_combo_this_garden >= half_max:
		GameManager.current_combo = half_max
	else:
		print("Combo Dropped!")
		GameManager.current_combo = 0
	update_hud()

func _on_zenith_timer_timeout():
	# When the timer is up, the effect ends.
	print("Zenith has ended.")
	GameManager.is_zenith_active = false
	GameManager.current_combo = 0 # Reset the combo
	head.reset_head_color() # A helper to safely reset the head's color
	update_hud()

func get_max_combo() -> int:
	return GameManager.get_base_max_combo()

func update_combo_meter(is_golden: bool = false):
	var max_combo := get_max_combo()
	if GameManager.is_zenith_active:
		GameManager.is_zenith_active = false
		GameManager.current_combo = max_combo
	else:
		if GameManager.current_combo == 0:
			GameManager.combo_is_pure = true
		var combo_gain: int = 1 + GameManager.bundle_combo_gain_bonus
		if is_golden:
			combo_gain += GameManager.bundle_golden_combo_bonus
		GameManager.current_combo = mini(GameManager.current_combo + combo_gain, max_combo)
	## Hit max combo = scaling	
	if not hit_max_combo_this_garden and GameManager.current_combo >= max_combo and max_combo > 1:
		hit_max_combo_this_garden = true
		GameManager.max_combo_gardens_hit += 1
		if GameManager.bundle_x_all_per_max_combo_garden > 0.0:
			push_scaling_feed("MAX COMBO  +%.2fx ALL" % GameManager.bundle_x_all_per_max_combo_garden, Color.YELLOW)
	
	if GameManager.current_combo > GameManager.highest_combo_this_garden:
		GameManager.highest_combo_this_garden = GameManager.current_combo
		
	var lr_rules = GameManager.get_upgrade_rules("Lingering Rush") as UpgradeData
	var base_duration: float = lr_rules.get_value_at_level(GameManager.lingering_rush_level, 5.0) if lr_rules else 5.0
	$ComboTimer.start(base_duration + GameManager.bundle_combo_timer_bonus)
	if is_golden and GameManager.free_lunch_unlocked:
		$ComboTimer.paused = true

func on_snake_ate_food(fruit, is_lasso_grab: bool = false):
	if not is_instance_valid(fruit) or fruit.is_queued_for_deletion():
		return
	
	if fruit.fruit_type == "Cursed":
		print("ATE A CURSED FRUIT")
		var debuffs = ["speed_up", "shrink", "reverse_controls"]
		match debuffs.pick_random():
			"speed_up": head.move_timer.wait_time *= 0.8
			"shrink": 
				if snake_body_segments.size() > 5:
					for i in range(5): snake_body_segments.pop_back().queue_free()
			"reverse_contols": pass # add reverse controls stuff here
		fruit.queue_free()
		return
	# -1.
	if fruit.fruit_type == "Paradox":
		print("Paradox Fruit eaten! The Ouroboros is vulnerable!")
		fruit.queue_free()
		_start_boss_vulnerable_phase()
		return
	#---Garden 10 Super EE check---#
	if GameManager.current_garden == 10 and GameManager.paradox_engine_active:
		if fruit.fruit_type != "Fruit" and not fruit.fruit_type in GameManager.garden_10_special_fruits_eaten:
			GameManager.garden_10_special_fruits_eaten.append(fruit.fruit_type)
			print("Super Egg: Ate new special fruit type: ", fruit.fruit_type)
	
	if GameManager.is_ouroboros_fight_active and GameManager.current_trial_key == "Haste":
		var goal = 30 if GameManager.should_spawn_corrupted_ouroboros else 15
		GameManager.trial_haste_fruits_eaten += 1
		$UI/BossTrialLabel.text = "Haste: %s / %s" % [GameManager.trial_haste_fruits_eaten, goal]
		if GameManager.trial_haste_fruits_eaten >= 15:
			_on_trial_complete()
	
	if GameManager.is_ouroboros_fight_active and GameManager.current_trial_key == "Patience":
		if fruit is RipeningFruit: # Make sure we're eating the right kind of fruit
			var state = fruit.states[fruit.current_state_index]
			match state:
				"Green":
					head.activate_temporary_speed_boost(2.0, 1.0) # Double speed for 1s
				"Yellow":
					head.activate_temporary_speed_boost(0.5, 2.0) # Half speed for 2s
					# We can add logic here to speed up the ArenaShrinkTimer
				"Red":
					var goal = 5 if GameManager.should_spawn_corrupted_ouroboros else 3
					GameManager.trial_patience_fruits_eaten += 1
					$UI/BossTrialLabel.text = "Patience: %s / %s" % GameManager.trial_patience_fruits_eaten
					if GameManager.trial_patience_fruits_eaten >= goal:
						_on_trial_complete()
					else:
						_spawn_ripening_fruit() # Spawn the next one
				"Rotten":
					head.activate_control_reversal(3.0) # Reversed controls for 3s
			
			fruit.queue_free()
			return
	
	if GameManager.is_ouroboros_fight_active and GameManager.current_trial_key == "Memory":
		var required_fruit = GameManager.trial_memory_sequence[GameManager.trial_memory_progress]
		if fruit.fruit_type == required_fruit:
			# Correct!
			GameManager.trial_memory_progress += 1
			if GameManager.trial_memory_progress >= GameManager.trial_memory_sequence.size():
				_on_trial_complete()
		else:
			# Incorrect!
			_on_trial_failed("Memory")
		
		# We need to clear all fruits and respawn them for the next attempt or phase.
		for f in get_tree().get_nodes_in_group("fruits"): f.queue_free()
		return
	

	# 0. --- Check for Garden 8 Easter Egg Failure ---
	if $Garden8EggTimer.is_stopped() == false:
		print("Garden 8 Easter Egg Failed: Ate fruit too early!")
		fruit_eaten_in_first_minute = true
		$Garden8EggTimer.stop()
	
	var is_golden: bool = fruit is GoldenFruit
		
	
	# 1a. First, update combo meter.
	update_combo_meter(is_golden)
	# 2. Next, calculate all the rewards from the fruit.
	var rewards = calculate_fruit_rewards(fruit, is_lasso_grab)
	
	if is_golden:
		GameManager.golden_fruits_eaten_this_garden += 1
		GameManager.golden_fruits_eaten_this_run += 1
		push_scaling_feed("GOLD FRUIT  +%d L" % rewards.juice_reward, Color.GOLD)
		
		if GameManager.is_set_awakened(PulpBundleData.BundleBranch.MIDAS):
			midas_buff_time_left = 5.0
			push_scaling_feed("MIDAS FEVER  x3 (5s)", Color.GOLD)
		
	# 3. Apply rewards
	GameManager.juice += rewards.juice_reward
	GameManager.total_juice_earned_this_run += rewards.juice_reward
	call_deferred("grow_snake", rewards.segments_to_add)
	if (GameManager.capacitor_unlocked or GameManager.is_set_awakened(PulpBundleData.BundleBranch.POWER_PLANT)) and GameManager.passive_gps > 0.0:
		call_deferred("grow_snake", roundi(GameManager.passive_gps * 2.0))
	
	
	if not is_lasso_grab and (GameManager.lasso_rhythm_unlocked or GameManager.is_set_awakened(PulpBundleData.BundleBranch.WRANGLER)) and "Lasso Larry" in GameManager.ability_charges:
		GameManager.lasso_rhythm_counter += 1
		if GameManager.lasso_rhythm_counter >= 3:
			GameManager.lasso_rhythm_counter = 0
			var charges = GameManager.ability_charges["Lasso Larry"]
			charges.current = mini(charges.current + 1, charges.total)
			push_scaling_feed("WRANGLER  +1 LASSO", Color.SANDY_BROWN)
	
	if GameManager.speed_increase_on_eat:
		# A small, permanent speed increase for the rest of this garden.
		head.move_timer.wait_time *= 0.99
	
	# 4. Handle run-specific stats.
	GameManager.fruits_eaten_this_run += 1
	GameManager.fruits_eaten_this_garden += 1
	
	if rewards.was_bounty_target:
		GameManager.bounties_collected_this_run += 1
		if GameManager.bundle_x_all_per_bounty > 0.0:
			push_scaling_feed("BOUNTY  +%.2fx ALL" % GameManager.bundle_x_all_per_bounty, Color.ORANGE)
	
	if GameManager.multiball_unlocked or GameManager.is_set_awakened(PulpBundleData.BundleBranch.RED_SHIFT):
		multiball_clones_this_garden = mini(multiball_clones_this_garden + 1, floori(grid_width * grid_height * 0.25))
	if GameManager.applesauce_unlocked and not spawned_obstacles.is_empty():
		destroy_obstacle(spawned_obstacles.pick_random())
	if is_golden and GameManager.golden_extract_unlocked:
		for key in GameManager.ability_charges:
			if key != "Zenith": # skip 1-time abilities
				var data = GameManager.ability_charges[key]
				data.current = mini(data.current + 1, data.total)
	
	
	
	if GameManager.is_tier_active(2) and GameManager.fruits_eaten_this_garden % 4 == 0:
		if not spawned_rock_this_frame:
			spawned_rock_this_frame = true
			call_deferred("spawn_fruit_rock")
	
	time_since_last_fruit = 0.0
	head.check_for_afterburner()
	
	# 5. Handle cleanup and respawning.
	cleanup_and_respawn_fruit(fruit, rewards.was_bounty_target)
	if is_lasso_grab:
		_respawn_missing_fruits()
	
	# 6. Final UI updates.
	update_progression()
	update_hud()

	
func calculate_fruit_rewards(fruit, is_lasso_grab: bool = false) -> Dictionary:
	var rewards = {"segments_to_add": 0, "juice_reward": 0, "was_bounty_target": false}
	var active_fruit_count := get_tree().get_nodes_in_group("fruits").size()
	var tiles_per_sec := 1.0 / maxf(0.05, head.move_timer.wait_time)
	var growth_mult_base := GameManager.get_all_growth_multiplier(active_fruit_count, tiles_per_sec)
	var test = growth_mult_base
	if GameManager.shatter_reality_unlocked and visited_quadrants_this_garden.size() > 1:
		growth_mult_base *= 1.0 + (0.5 * (visited_quadrants_this_garden.size() - 1))
	if GameManager.is_zenith_active or $ComboTimer.paused:
		growth_mult_base *= 2.0
	if GameManager.fruit_foresight_unlocked and (GameManager.run_time - float(fruit.get_meta("spawn_time", -999.0))) <= 2.0:
		growth_mult_base *= 2.0
	if midas_buff_time_left > 0.0:
		growth_mult_base *= 3.0
	
	var is_golden: bool = fruit is GoldenFruit
	var is_ripe: bool = fruit.has_method("ripen") and fruit.is_ripe
	var ripe_mult: float = 1.0

	var base_red_juice: int = 0 if is_golden else 1
	var bonus_juice: float = 0.0

	if is_ripe:
		var hodl_awakened := GameManager.is_set_awakened(PulpBundleData.BundleBranch.HODL)
		ripe_mult = 4.0 if hodl_awakened else 2.5
		growth_mult_base *= ripe_mult
		bonus_juice += 3.0 if hodl_awakened else 1.0
		print("testing growth_mult_base %s" % test)

	if is_golden:
		var gold_base: float = 4.0 + (2.0 if GameManager.has_voucher("eye_beholder") else 0.0)
		var gold_mult: float = GameManager.bundle_golden_reward_mult * (2.0 if GameManager.has_voucher("midas_touch") else 1.0)
		var golden_juice: float = gold_base * gold_mult
		if is_ripe:
			golden_juice *= ripe_mult
		if is_lasso_grab:
			golden_juice *= 3.0 if GameManager.is_set_awakened(PulpBundleData.BundleBranch.WRANGLER) else (2.0 if GameManager.double_lasso_unlocked else 1.0)
		bonus_juice += golden_juice

	# (Keep your existing close_shave / lasso growth_multiplier logic)
	rewards.juice_reward = base_red_juice + roundi(bonus_juice)
	var growth_multiplier = 1.0
	if is_lasso_grab:
		if GameManager.is_set_awakened(PulpBundleData.BundleBranch.WRANGLER):
			growth_multiplier *= 3.0
			bonus_juice *= 3.0
		elif GameManager.double_lasso_unlocked:
			growth_multiplier *= 2.0
			bonus_juice *= 2.0

	if GameManager.close_shave_unlocked and is_adjacent_to_wall_or_rock(fruit.global_position):
		var dd_awakened := GameManager.is_set_awakened(PulpBundleData.BundleBranch.DAREDEVIL)
		growth_multiplier *= 4.0 if dd_awakened else 2.0
		bonus_juice += 2.0 if dd_awakened else 1.0

	if fruit.is_bounty_target:
		$ComboTimer.paused = false
		var deadeye_mult: float = 3.0 if GameManager.deadeye_unlocked else 1.0
		rewards.juice_reward = roundi(bonus_juice)
		rewards.segments_to_add = roundi(get_effective_max_fruits() * get_effective_fruit_reward() * growth_multiplier * deadeye_mult * max(1, GameManager.current_combo))
		rewards.was_bounty_target = true
		GameManager.is_bounty_active = false
		if GameManager.is_set_awakened(PulpBundleData.BundleBranch.SNIPER):
			var marked_at: float = float(fruit.get_meta("bounty_marked_time", -999.0))
			if (GameManager.run_time - marked_at) <= 3.0 and "Banana Bounty" in GameManager.ability_charges:
				var bc = GameManager.ability_charges["Banana Bounty"]
				bc.current = mini(bc.current + 1, bc.total)
				push_scaling_feed("SNIPER  +1 BOUNTY", Color.GOLD)
		return rewards

	if GameManager.is_bounty_active:
		GameManager.is_bounty_active = false
		$ComboTimer.paused = false
		for f in get_tree().get_nodes_in_group("fruits"):
			if f.is_bounty_target:
				f.reset_from_bounty()
				break
		

	rewards.juice_reward = roundi(bonus_juice)
	rewards.segments_to_add = roundi(get_effective_fruit_reward() * growth_multiplier * max(1, GameManager.current_combo))
	return rewards



func is_adjacent_to_wall_or_rock(world_pos: Vector2) -> bool:
	var gp := Vector2i((world_pos - tile_offset) / tile_size)
	if gp.x <= 0 or gp.x >= grid_width - 1 or gp.y <= 0 or gp.y >= grid_height - 1:
		return true
	for rock in spawned_obstacles:
		if is_instance_valid(rock):
			var rp := Vector2i((rock.position - tile_offset) / tile_size)
			if absi(rp.x - gp.x) <= 1 and absi(rp.y - gp.y) <= 1:
				return true
	return false





func cleanup_and_respawn_fruit(eaten_fruit, was_bounty: bool):
	# This function now just handles deleting the old fruit(s).
	
	if was_bounty:
		# If it was a bounty, clear the board.
		for f in get_tree().get_nodes_in_group("fruits"):
			if is_instance_valid(f.active_tween): 
				f.active_tween.kill()
			f.remove_from_group("fruits")
			f.queue_free()
		# Set the flag to respawn the correct number of fruits later.
		fruit_spawn_is_pending = true
	else:
		# Otherwise, just delete the one fruit that was eaten.
		if is_instance_valid(eaten_fruit.active_tween): 
			eaten_fruit.active_tween.kill()
		eaten_fruit.remove_from_group("fruits")
		eaten_fruit.queue_free()
		# Set the flag to respawn just one fruit.
		fruit_spawn_is_pending = true



func calculate_safe_spawn_position(additional_unsafe_world_positions: Array = []) -> Vector2:
	# --- Step 1: Build a set of ALL occupied grid coordinates ---
	var occupied_coords = {}
	
	# Add the snake's head and body
	var head_grid_pos = Vector2i((head.global_position - tile_offset) / tile_size)
	var pickup_buffer = GameManager.extended_reach_level
	for dx in range(-pickup_buffer, pickup_buffer + 1):
		for dy in range(-pickup_buffer, pickup_buffer + 1):
			occupied_coords[head_grid_pos + Vector2i(dx, dy)] = true
	
	occupied_coords[head_grid_pos] = true
	for segment in snake_body_segments:
		var seg_grid_pos = Vector2i((segment.global_position - tile_offset) / tile_size)
		occupied_coords[seg_grid_pos] = true

	# Add all obstacles and existing fruits
	for obstacle in spawned_obstacles:
		occupied_coords[Vector2i((obstacle.position - tile_offset) / tile_size)] = true
	for fruit in get_tree().get_nodes_in_group("fruits"):
		occupied_coords[Vector2i((fruit.position - tile_offset) / tile_size)] = true

	# Add any other pending unsafe positions
	for pos in additional_unsafe_world_positions:
		occupied_coords[Vector2i((pos - tile_offset) / tile_size)] = true
		
	# --- Step 2: Find a random, empty grid coordinate ---
	var safe_grid_pos = Vector2i.ZERO
	var is_safe = false
	var attempts = 0
	
	while not is_safe:
		# This is a safety break to prevent an infinite loop if the board is full.
		attempts += 1
		if attempts > 2000: 
			print_debug("ERROR: Could not find safe spawn position! The garden may be full.")
			return Vector2(-100, -100) # Return an off-screen position as a fallback
			
		# --- existing logic for picking a candidate position ---
		# Sovereign Trail.
		var candidate_grid_pos: Vector2i
		if GameManager.sovereign_trail_level == 2 and not trail_pieces.is_empty() and randf() < 0.7:
			var random_trail_piece = trail_pieces.pick_random()
			var trail_grid_pos = ((random_trail_piece.node.position + tile_offset) / tile_size).floori()
			var offset = Vector2i(randi_range(-2, 2), randi_range(-2, 2))
			var calculated_grid_pos = trail_grid_pos + offset
			candidate_grid_pos.x = clamp(calculated_grid_pos.x, 0, grid_width - 1)
			candidate_grid_pos.y = clamp(calculated_grid_pos.y, 0, grid_height - 1)
		else:
			candidate_grid_pos = Vector2i(randi() % grid_width, randi() % grid_height)
		
		# Instead of the old, buggy safety check, we now use our new HashSet.
		if not occupied_coords.has(candidate_grid_pos):
			# We also need to check the trail repulsion logic for Sovereign Trail Lvl 1
			var is_on_trail = false
			if GameManager.sovereign_trail_level == 1:
				for piece in trail_pieces:
					var piece_grid_pos = ((piece.node.position + tile_offset) / tile_size).floor()
					if piece_grid_pos == candidate_grid_pos:
						is_on_trail = true
						break
			
			if not is_on_trail:
				# If it's not in the set AND it's not on a repellent trail, it's safe!
				safe_grid_pos = candidate_grid_pos
				is_safe = true
			
	# --- Step 3: Convert the safe grid coordinate back to a world position ---
	return (Vector2(safe_grid_pos) * tile_size) + tile_offset

func draw_grid(grid_color: Color):
	var grid_tilemap = $BlueprintGridTileMap # We can reuse this TileMap node
	grid_tilemap.clear()
	
	for y in range(grid_height):
		for x in range(grid_width):
			grid_tilemap.set_cell(0, Vector2i(x, y), 0, Vector2i(0,0))
			
	# Modulate the entire tilemap to set the color of the grid lines.
	grid_tilemap.modulate = grid_color

func apply_cosmetic_upgrades():
	
	background_rect.material = null
	$VoidParticles.emitting = false
	$CoveParticles.emitting = false
	lighthouse_pivot.visible = false
	if is_instance_valid(get_node_or_null("LighthouseTween")):
		get_node("LighthouseTween").kill()
	
	# --- Priority Override Checks ---
	if GameManager.masters_blueprint_unlocked:
		apply_blueprint_visuals()
		return
	elif GameManager.dazzle_pie_unlocked:
		$UI/DazzleOverlay.visible = true
		draw_grid(Color("FFFFFF", 0.1)) # A faint white grid

	
	
	
	# --- Default Chroma Scales Logic ---
	var is_custom: bool = GameManager.chroma_scales_enabled
	var loadout = SaveManager.save_data.equipped_cosmetics
	
	if is_instance_valid(head):
		if is_custom:
			var head_color_key = loadout.get("head_color", "Default Lime")
			var head_color_data = GameManager.cosmetic_data.Colors.get(head_color_key)
			if head_color_data:
				head.head_color = Color(head_color_data.hex_code)
		else:
			head.head_color = Color.LIME_GREEN
		head.reset_head_color()

	# --- Apply Body Colors & Pattern (Unlocked at Level 2) ---
	if is_custom:
		var pattern_data = GameManager.cosmetic_data.Patterns.get(loadout.pattern)
		if pattern_data:
			var pattern_sequence = pattern_data.sequence
			for i in range(snake_body_segments.size()):
				var segment = snake_body_segments[i]
				# Use the modulo operator to loop through the pattern sequence
				var color_index = pattern_sequence[i % pattern_sequence.size()]
				
				# Safety check for the color index
				if color_index < loadout.body_colors.size():
					var color_key = loadout.body_colors[color_index]
					if color_key != null:
						var color_data = GameManager.cosmetic_data.Colors.get(color_key)
						if color_data:
							segment.get_node("FillSprite").modulate = Color(color_data.hex_code)
	else:
		# If patterns aren't unlocked, all body segments are the default purple.
		for segment in snake_body_segments:
			segment.get_node("FillSprite").modulate = Color.PURPLE
			
	# --- Apply Background (Unlocked at Level 4) ---
	if is_custom:
		var bg_key = loadout.get("background", "Default")
		var bg_rules = GameManager.cosmetic_data.Backgrounds.get(bg_key)
		
		if bg_rules:
			# We now use a clean match statement on the background's "type".
			match bg_rules.get("type", "solid_color"):
				"solid_color":
					background_rect.color = Color(bg_rules.get("color", "#222222"))
				"particles":
					# For particle effects, we set a base color and then turn on the correct system.
					var effect_name = bg_rules.get("effect_name", "")
					if effect_name == "Void":
						background_rect.color = Color("#0a0f22")
						$VoidParticles.emitting = true
					elif effect_name == "Undergrowth":
						background_rect.color = Color("#2d2c2a")
						# You would have an UndergrowthParticles node for this
					elif effect_name == "Cove":
						background_rect.color = Color("#333a45")
						$CoveParticles.emitting = true
						$LighthousePivot.visible = true
						_animate_lighthouse()
				"shader":
					# For shaders, we load the correct shader resource and apply it.
					var shader_name = bg_rules.get("shader_name", "")
					var shader_path = "res://Shaders/" + shader_name + ".gdshader"
					if ResourceLoader.exists(shader_path):
						var shader_mat = ShaderMaterial.new()
						shader_mat.shader = load(shader_path)
						background_rect.material = shader_mat
					else:
						background_rect.color = Color("#222222") # Fallback
	else:
		# If backgrounds aren't unlocked, use the default.
		background_rect.color = Color("#222222")
		

	

	
	


func _animate_lighthouse():
	# Create a new tween that will loop forever.
	var tween = create_tween().set_loops()
	tween.set_name("LighthouseTween") # Give it a name so we can kill it later
	
	# Animate the pivot rotating from -45 to +45 degrees over 10 seconds.
	tween.tween_property(lighthouse_pivot, "rotation_degrees", 45, 10.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Then, animate it back.
	tween.tween_property(lighthouse_pivot, "rotation_degrees", -45, 10.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func update_gps_graph():
	# --- Calculate GPS ---
	var five_seconds_ago = GameManager.run_time - 5.0
	var growth_in_last_5s = 0
	# Prune old data and calculate growth in the window
	for i in range(growth_history.size() - 1, -1, -1):
		if growth_history[i].time < five_seconds_ago:
			growth_history.remove_at(i)
		else:
			growth_in_last_5s += growth_history[i].growth

	var current_gps = growth_in_last_5s / 5.0

	# --- Update Visuals ---
	var graph = information_panel.gps_graph
	
	# Add a new point to the end of the line graph
	graph.add_point(Vector2(graph.get_point_count() * 2, -current_gps * 10)) # We multiply to make the graph visible
	# If the graph is too long, remove the oldest point
	if graph.get_point_count() > 100:
		graph.remove_point(0)

	# We could add the color-changing shader logic here later!
	if head.move_timer.is_stopped():
		graph.visible = false


func update_all_objects_to_blueprint_color():
	var blueprint_glow_color = Color("AFEEEE")
	head.get_node("FillSprite").modulate = blueprint_glow_color
	for segment in snake_body_segments:
		segment.get_node("FillSprite").modulate = blueprint_glow_color
	for fruit in get_tree().get_nodes_in_group("fruits"):
		fruit.get_node("FillSprite").modulate = blueprint_glow_color
	for rock in spawned_obstacles:
		rock.get_node("FillSprite").modulate = Color.BLACK # The Chosen rock color

func apply_blueprint_visuals():
	# Turn OFF other effects
	$UI/DazzleOverlay.visible = false
	
	# Set the unique background color
	background_rect.color = Color("0d1b2a")
	var mat = ShaderMaterial.new()
	mat.shader = trippy_grid_shader
	background_rect.material = mat

	# Call our helper to draw the blueprint grid
	draw_grid(Color("415a77", 0.2))
	
	# Apply the object colors
	update_all_objects_to_blueprint_color()

func is_any_body_part_at(check_pos: Vector2) -> bool:
	# This function ignores ghost rules and just checks every segment.
	for segment in snake_body_segments:
		if positions_are_equal(segment.global_position, check_pos):
			return true # Found a body part here.
	return false # No parts found.

func add_body_segment_at(spawn_pos: Vector2):
	var new_segment = create_colored_segment(spawn_pos)
	add_child(new_segment)
	snake_body_segments.append(new_segment)

func _start_game_over_sequence():
	var final_score = get_current_score()
	print("Game Over!")
	
	await SceneTransition.play_cover_animation("spiral")
	game_is_over.emit(final_score)

	# --- NEW: Update and Save Persistent Stats ---
	# We now call our master function in the SaveManager.
	var summary = SaveManager.record_end_of_run(
		false,
		final_score,
		GameManager.total_juice_earned_this_run,
		GameManager.upgrades_purchased_this_run,
	)
	
	
	await end_of_run_screen.show_results(summary)
	await SceneTransition.uncover_screen("spiral")

func game_over():
	if garden_complete_is_pending or is_game_over or _is_respawning:
		return
	if GameManager.is_ouroboros_fight_active and GameManager.current_trial_key == "Sacrifice":
		_on_trial_complete()
		return
	if GameManager.extra_lives > 0:
		use_extra_life()
		GameManager.has_died_this_garden = true
		return

	is_game_over = true
	head.move_timer.stop()
	update_gps_graph()
	call_deferred("_start_game_over_sequence")

func get_effective_fruit_reward() -> int:
	var base: float = float(GameManager.get_base_fruit_reward())
	if GameManager.dynamic_fruit_reward:
		base += floorf(GameManager.juice / 5.0)

	base += GameManager.correct_bets_this_run * GameManager.bundle_fruit_per_bet_won
	base += GameManager.total_rerolls_this_run * GameManager.bundle_fruit_per_reroll

	if GameManager.bundle_fruit_per_active_fruit > 0.0:
		base += get_tree().get_nodes_in_group("fruits").size() * GameManager.bundle_fruit_per_active_fruit
	if GameManager.bundle_fruit_per_rock > 0.0:
		base += spawned_obstacles.size() * GameManager.bundle_fruit_per_rock

	var pct_fruit := GameManager.bundle_percent_fruit_reward + (GameManager.fruits_eaten_this_run * GameManager.bundle_fruit_percent_per_eaten)
	if pct_fruit != 0.0:
		base *= (1.0 + pct_fruit)
	
	var fruit_x := GameManager.bundle_x_fruit_mult
	if GameManager.bundle_fruit_x_per_eaten_garden > 0.0:
		fruit_x += GameManager.fruits_eaten_this_garden * GameManager.bundle_fruit_x_per_eaten_garden
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.RED_SHIFT):
		fruit_x *= pow(1.05, GameManager.fruits_eaten_this_garden)
		
	base *= fruit_x

	return maxi(1, roundi(base))



func get_effective_max_fruits() -> int:
	if GameManager.dynamic_max_fruits:
		return maxi(1, 1 + floori(GameManager.juice / 10.0))
	return GameManager.get_base_max_fruits()

func use_extra_life():
	if _is_respawning:
		return
	GameManager.extra_lives -= 1
	GameManager.times_died_this_run += 1
	if GameManager.bundle_juice_per_death > 0:
		GameManager.add_juice(GameManager.bundle_juice_per_death)
	GameManager.has_died_this_garden = true
	print("Used an extra life!")

	# 1. Stop the snake and cover the screen
	head.move_timer.stop()
	await SceneTransition.cover_screen("diagonal")

	head.clear_input_queue()
	head.current_direction = Vector2.RIGHT
	var start_grid_pos := Vector2i(floori(grid_width / 4.0), floori(grid_height / 4.0))
	head.position = (Vector2(start_grid_pos) * tile_size) + tile_offset

	var keep_length := GameManager.is_set_awakened(PulpBundleData.BundleBranch.INSURANCE)
	if keep_length:
		# Stack kept body segments directly behind the head so the snake unfurls cleanly
		var stack_pos = head.position - (head.current_direction * tile_size)
		for seg in snake_body_segments:
			seg.global_position = stack_pos
		for ab_key in GameManager.ability_charges:
			var ab = GameManager.ability_charges[ab_key]
			if ab.current < ab.total:
				ab.current += 1
				push_scaling_feed("MULLIGAN  +1 %s" % ab_key.to_upper(), Color.MAGENTA)
				break
	else:
		while not snake_body_segments.is_empty():
			snake_body_segments.pop_back().queue_free()
		virtual_bonus_length = 0
		displayed_score = float(get_current_score())

	_update_snake_visuals()

	# Respawn any missing fruits cleanly at distinct safe tiles
	var current_fruit_count := get_tree().get_nodes_in_group("fruits").size()
	var fruits_to_spawn := get_effective_max_fruits() - current_fruit_count
	if fruits_to_spawn > 0:
		var pending: Array = []
		for i in range(fruits_to_spawn):
			var pos := calculate_safe_spawn_position(pending)
			spawn_fruit(pos)
			pending.append(pos)
		update_fruit_prediction(pending)

	# 3. Grant invincibility while unfurling, then uncover
	head.activate_phase_shift(3.0)
	await SceneTransition.uncover_screen("diagonal")
	var refilled_ability: String = ""
	if refilled_ability != "": 
		push_scaling_feed("MULLIGAN  +1 %s" % refilled_ability.to_upper(), Color.MAGENTA)
	if GameManager.bundle_juice_per_death > 0:
		push_scaling_feed("INSURANCE FRAUD  +%d L" % GameManager.bundle_juice_per_death, Color.GOLD)
	if GameManager.death_defied_unlocked:
		push_scaling_feed("DEATH DEFIED  x%.1f" % GameManager.get_death_defied_growth_multiplier(), Color.ORANGE_RED)
	if keep_length:
		push_scaling_feed("MULLIGAN AWAKENED  x2 ALL", Color.MAGENTA)
	
	_is_respawning = false
	update_hud()
	start_countdown()

func create_colored_segment(next_pos: Vector2) -> Node2D:
	var segment = body_scene.instantiate()
	segment.position = next_pos
	# It no longer sets the color itself.
	return segment

func is_segment_solid(index: int) -> bool:
	var total_segments := snake_body_segments.size()
	if index < 0 or index >= total_segments:
		return false
	if GameManager.fractured_self_unlocked and (index % 6) >= 3:
		return false
	var ghost_segment_count := get_ghost_segment_count()
	if index >= total_segments - ghost_segment_count:
		return false
	return true

func positions_are_equal(pos1: Vector2, pos2: Vector2) -> bool:
	if pos1.distance_to(pos2) < 0.1:
		return true
	else:
		return false

func is_position_occupied(check_pos: Vector2) -> bool:
	for i in range(snake_body_segments.size()):
		# On this step, segment[i + 1] shifts forward into segment[i]'s tile
		if not is_segment_solid(i + 1):
			continue
		if positions_are_equal(snake_body_segments[i].global_position, check_pos):
			return true
	return false

func is_position_out_of_bounds(check_pos: Vector2) -> bool:
	var grid_pos = (check_pos - tile_offset) / tile_size
	if grid_pos.x < 0 or grid_pos.x >= grid_width or \
	   grid_pos.y < 0 or grid_pos.y >= grid_height:
		return true
	return false

func start_countdown() -> void:
	var countdown = $UI/CountdownLabel
	countdown.visible = true
	# START THE COUNTDOWN
	countdown.text = "3"
	await get_tree().create_timer(0.5).timeout
	countdown.text = "2"
	await get_tree().create_timer(0.5).timeout
	countdown.text = "1"
	await get_tree().create_timer(0.5).timeout
	# GIVE THE GAME SOME PERSONALITY AND RANDOMNESS
	var go_messages = ["SNAKE OFF!", "GET GROWING", "FEED THE BEAST!", "MUNCHA MUNCHA", "FEEL THE BURN", "I CAN'T HEAR YOU", "0, -1, jk"]
	countdown.text = go_messages.pick_random()
	await get_tree().create_timer(0.5).timeout
	# HIDE THE LABEL AND START THE GAME!
	countdown.visible = false
	if is_instance_valid(head) and head.move_timer:
		head.move_timer.start()
func _on_restart_pressed():
	GameManager.start_game()

func _on_transition_finished():
	print("Transition Finished, starting game!")
	if is_instance_valid(head) and head.move_timer:
		start_countdown()


func _update_snake_visuals():
	# --- 1. Handle Keystone Overrides First ---
	# The master painter decides which "sub-painter" to call.
	if GameManager.masters_blueprint_unlocked:
		apply_blueprint_visuals()
		return
	elif GameManager.dazzle_pie_unlocked:
		apply_dazzle_visuals()
		return
		
	# --- 2. If no override, apply the default Chroma Scales visuals ---
	apply_chroma_scales_visuals()

func apply_dazzle_visuals():
	# 1. Turn ON the Dazzle overlay for the chromatic aberration.
	$UI/DazzleOverlay.visible = true
	
	# 2. Ensure the background is in its default state (no shader).
	background_rect.material = null
	background_rect.color = Color("#222222")
	
	# 3. Draw a unique, subtle grid for the Dazzle effect.
	draw_grid(Color("FFFFFF", 0.1)) # A faint white grid
	
	# 4. Crucially, it then calls the NORMAL Chroma Scales function
	#    to draw the snake itself. The Dazzle effect is just an overlay.
	apply_chroma_scales_visuals()



func apply_chroma_scales_visuals():
	# --- 1. Get Data for Normal Rendering ---
	var total_segments = snake_body_segments.size()
	var ghost_segment_count = get_ghost_segment_count()
	var ghost_color = Color("AFEEEE60")
	var loadout = SaveManager.save_data.equipped_cosmetics
	var pattern_data = GameManager.cosmetic_data.Patterns.get(loadout.pattern)
	
	# --- 2. Update the Head ---
	if is_instance_valid(head):
		if GameManager.chroma_scales_enabled:
			var head_color_key = loadout.get("head_color", "Default White")
			var head_color_data = GameManager.cosmetic_data.Colors.get(head_color_key)
			if head_color_data:
				head.head_color = Color(head_color_data.hex_code)
		else:
			head.head_color = Color.LIME_GREEN
		head.reset_head_color()

	# --- 3. Loop Through and Update Each Body Segment ONCE ---
	for i in range(total_segments):
		var segment = snake_body_segments[i]
		var fill_sprite = segment.get_node_or_null("FillSprite")
		var collision_shape = segment.get_node_or_null("CollisionShape2D")
		if not is_instance_valid(fill_sprite) or not is_instance_valid(collision_shape):
			continue

		# Check 1: Fractured Self
		if GameManager.fractured_self_unlocked and (i % 6) >= 3:
			if segment.visible: segment.visible = false
			if not collision_shape.disabled: collision_shape.disabled = true
			continue
		elif not segment.visible:
			segment.visible = true

		# Check 2: Ghost Tail vs Solid
		var is_ghost = i >= total_segments - ghost_segment_count
		if collision_shape.disabled != is_ghost:
			collision_shape.disabled = is_ghost

		if is_ghost:
			fill_sprite.modulate = ghost_color
		else:
			if GameManager.chroma_scales_enabled and pattern_data:
				var pattern_sequence = pattern_data.sequence
				var color_index = pattern_sequence[i % pattern_sequence.size()]
				if color_index < loadout.body_colors.size():
					var color_key = loadout.body_colors[color_index]
					if color_key != null:
						var color_data = GameManager.cosmetic_data.Colors.get(color_key)
						if color_data:
							fill_sprite.modulate = Color(color_data.hex_code)
			else:
				fill_sprite.modulate = Color.PURPLE


func activate_zenith():
	print("ZENITH ACTIVATED! fkn cheeseballs...lmao")

	GameManager.is_zenith_active = true
	GameManager.current_combo = get_max_combo()
	GameManager.max_combo_gardens_hit += 1
	if GameManager.current_combo > GameManager.highest_combo_this_garden:
		GameManager.highest_combo_this_garden = GameManager.current_combo
	
	$ComboTimer.stop()
	$ZenithTimer.stop()
	
	play_screen_flash(Color.MAGENTA)
	update_hud()





func activate_banana_bounty():
	var all_fruits = get_tree().get_nodes_in_group("fruits")
	if all_fruits.is_empty(): return

	print("BANANA BOUNTY ACTIVATED!")
	GameManager.is_bounty_active = true
	
	update_hud()

	var target_fruit = all_fruits.pick_random()
	
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.SNIPER) and not (target_fruit is GoldenFruit):
		var pos: Vector2 = target_fruit.position
		if is_instance_valid(target_fruit.active_tween):
			target_fruit.active_tween.kill()
		target_fruit.remove_from_group("fruits")
		target_fruit.queue_free()
		target_fruit = instantiate_fruit_from_key("GoldenFruit")
		target_fruit.add_to_group("fruits")
		target_fruit.position = pos
		apply_fruit_pickup_area(target_fruit)
		target_fruit.set_meta("spawn_time", GameManager.run_time)
		add_child(target_fruit)
	
	
	target_fruit.is_bounty_target = true
	target_fruit.set_meta("bounty_marked_time", GameManager.run_time)
	
	if GameManager.deadeye_unlocked and not $ComboTimer.is_stopped():
		$ComboTimer.paused = true
		push_scaling_feed("DEADEYE  TIMER PAUSED", Color.GOLD)
	
	# Before creating a new tween, kill any old one (like a ripen tween).
	if is_instance_valid(target_fruit.active_tween):
		target_fruit.active_tween.kill()

	var tween = create_tween().set_loops()
	tween.tween_property(target_fruit, "scale", Vector2(1.5, 1.5), 0.3)
	tween.tween_property(target_fruit, "scale", Vector2(1.0, 1.0), 0.3)
	target_fruit.get_node("FillSprite").modulate = Color.GOLD
	
	# Store a reference to new tween
	target_fruit.active_tween = tween


func activate_burrow():
	# This toggles the burrow state on and off
	GameManager.burrow_is_active = not GameManager.burrow_is_active
	head.reset_head_color()


func is_on_border(world_pos: Vector2) -> bool:
	# First, convert the world position (like 320, 256) back to a grid coordinate (like 10, 8).
	# We subtract the tile_offset to get the top-left corner before dividing.
	var grid_pos = Vector2i((world_pos - tile_offset) / tile_size)
	
	# Now, check if the grid position is within 3 tiles of any edge.
	# The valid grid is from 0 to width-1 and 0 to height-1.
	if grid_pos.x < 3 or grid_pos.x >= grid_width - 3 or \
	   grid_pos.y < 3 or grid_pos.y >= grid_height - 3:
		return true # It's on the border!
		
	# If it's not near any edge, it's in the center.
	return false

func play_screen_flash(flash_color: Color):
	var flash_overlay = $UI/FlashOverlay
	
	# Set the color and make it semi-transparent
	flash_overlay.color = Color(flash_color.r, flash_color.g, flash_color.b, 0.4)
	flash_overlay.visible = true
	
	
	
	# Create an animation to fade it out quickly
	var tween = create_tween()
	tween.tween_property(flash_overlay, "color:a", 0.0, 0.4).set_ease(Tween.EASE_IN)
	# When the animation finishes, hide the overlay again
	tween.tween_callback(flash_overlay.hide)

func destroy_body_segment(segment_node):
	# safely removes a single snake segment.
	
	# 1. Check if the segment is still valid and in our array.
	if is_instance_valid(segment_node) and segment_node in snake_body_segments:
		# 2. Remove it from our tracking array.
		snake_body_segments.erase(segment_node)
		
		# 3. Add a cool effect and delete it for good.
		var tween = create_tween()
		tween.tween_property(segment_node, "scale", Vector2.ZERO, 0.2)
		tween.tween_callback(segment_node.queue_free)
		
		# 4. Update the score to reflect the shorter snake.
		update_hud()


# This function is called from apply_recipe_buff
func start_fruit_flood(duration: float):
	print("FRUIT FLOOD activated for %s seconds!" % duration)
	# Start both timers
	$FruitFloodTickTimer.start()
	$FruitFloodDurationTimer.start(duration)

# This runs every 1 second while the flood is active
func _on_fruit_flood_tick_timer_timeout():
	print("Fruit flood tick!")
	# Spawn one extra fruit
	spawn_fruit(next_fruit_position)
	update_fruit_prediction() # Update the ghost for the next spawn
# This runs when the total duration is over
func _on_fruit_flood_duration_timer_timeout():
	print("Fruit flood has ended.")
	# Stop the ticking timer
	$FruitFloodTickTimer.stop()


func on_burrow_or_phase_used(ability_name: String) -> void:
	if GameManager.burrow_phase_scaler_unlocked:
		GameManager.burrow_phase_uses_this_run += 1
		push_scaling_feed("%s  +0.15x ALL" % ability_name.to_upper(), Color.DEEP_SKY_BLUE)
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.DAREDEVIL) and not combo_timer.is_stopped():
		combo_timer.start(combo_timer.time_left + 2.0)
		push_scaling_feed("DAREDEVIL  +2s COMBO", Color.CYAN)


func perform_lasso_larry(is_free_pulse: bool = false):
	var all_fruits = get_tree().get_nodes_in_group("fruits").filter(
		func(f): return is_instance_valid(f) and not f.is_queued_for_deletion()
	)
	if all_fruits.is_empty():
		if not is_free_pulse and "Lasso Larry" in GameManager.ability_charges:
			GameManager.ability_charges["Lasso Larry"].current += 1
		return

	if not is_free_pulse and GameManager.is_set_awakened(PulpBundleData.BundleBranch.WRANGLER):
		wrangler_lasso_counter += 1
		if wrangler_lasso_counter >= 3:
			wrangler_lasso_counter = 0
			if "Lasso Larry" in GameManager.ability_charges:
				var c = GameManager.ability_charges["Lasso Larry"]
				c.current = mini(c.current + 1, c.total)
				push_scaling_feed("WRANGLER  +1 LASSO", Color.SANDY_BROWN)

	all_fruits.sort_custom(func(a, b):
		return a.global_position.distance_to(head.global_position) < b.global_position.distance_to(head.global_position)
	)
	on_snake_ate_food(all_fruits[0], true)
	play_screen_flash(Color.CYAN if is_free_pulse else Color.SANDY_BROWN)

func _on_skip_garden_pressed():
	GameManager.add_juice(5)
	GameManager.current_garden += 1
	_go_to_next_garden()

func _calculate_passive_gps():
	var active_fruits := get_tree().get_nodes_in_group("fruits").size()
	var tiles_per_sec := (1.0 / maxf(0.05, head.move_timer.wait_time)) if is_instance_valid(head) else 4.0
	var total_gps: float = GameManager.get_base_passive_gps() + GameManager.bundle_flat_gps

	total_gps += spawned_obstacles.size() * GameManager.bundle_gps_per_rock
	total_gps += active_fruits * GameManager.bundle_gps_per_active_fruit
	total_gps += GameManager.total_rerolls_this_run * GameManager.bundle_gps_per_reroll
	
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.WINDOW_SHOPPER):
		total_gps += GameManager.total_rerolls_this_run * 2.5

	var gps_pct: float = GameManager.bundle_percent_gps + (GameManager.correct_bets_this_run * GameManager.bundle_gps_percent_per_bet_won)
	total_gps *= maxf(0.1, 1.0 + gps_pct)
	total_gps *= GameManager.bundle_x_gps_mult

	if GameManager.bundle_gps_x_per_juice > 0.0:
		total_gps *= 1.0 + (GameManager.juice * GameManager.bundle_gps_x_per_juice)
	if GameManager.flywheel_unlocked:
		total_gps *= pow(1.03, garden_elapsed_time + GameManager.flywheel_carry_time)
	if GameManager.turbocharged_unlocked and GameManager.current_combo > 1:
		total_gps *= float(GameManager.current_combo)
	if GameManager.last_stand_gps_unlocked and GameManager.extra_lives == 0:
		total_gps *= 2.0

	var all_mult := GameManager.get_all_growth_multiplier(active_fruits, tiles_per_sec)
	if GameManager.shatter_reality_unlocked and visited_quadrants_this_garden.size() > 1:
		all_mult *= 1.0 + (0.5 * (visited_quadrants_this_garden.size() - 1))
	
	if midas_buff_time_left > 0.0:
		all_mult *= 3.0
	
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.DAREDEVIL) and jukes_this_garden > 0:
		all_mult *= 1.0 + (jukes_this_garden * 0.2)
	
	GameManager.passive_gps = maxf(0.0, total_gps * all_mult)

func get_meta_upgrade_level(upgrade_key: String) -> int:
	match upgrade_key:
		"Synapse Slot": return GameManager.max_ability_slots
		"Chroma Scales": return GameManager.chroma_scales_level
		"Themed Tickers": return GameManager.themed_tickers_level
		"The Gambit": return GameManager.the_gambit_level
		"Four Leaf Clover": return GameManager.four_leaf_clover_level
		"Compound Interest": return GameManager.compound_interest_level
	return 0
func handle_upgrade_purchase(upgrade_key: String):
	if GameManager.is_larry_class() and upgrade_key in GameManager.CORE_SCALARS:
		return

	var current_level := GameManager.get_upgrade_level_from_key(upgrade_key)
	var max_lvl := GameManager.get_upgrade_max_level(upgrade_key)
	var is_core_or_premium: bool = (upgrade_key in GameManager.CORE_SCALARS) or (upgrade_key in GameManager.PREMIUM_SCALARS)

	if GameManager.free_upgrades_unlocked:
		if upgrade_key == "Mulligan Munchie":
			GameManager.mulligan_purchases += 1
		_on_upgrade_menu_upgrade_selected(upgrade_key)
		$UI/UpgradeMenu.update_all_displays()
		return

	if current_level >= max_lvl:
		print("Cannot purchase, already at max level.")
		return

	var cost := GameManager.calculate_upgrade_cost(upgrade_key)
	if GameManager.spend_juice(cost):
		print("Purchase successful: ", upgrade_key)
		GameManager.juice_spent_this_garden += cost
		GameManager.upgrades_purchased_this_run += 1
		if upgrade_key == "Mulligan Munchie":
			GameManager.mulligan_purchases += 1

		_on_upgrade_menu_upgrade_selected(upgrade_key)

		if GameManager.paradox_engine_active:
			var upgrades_to_grant = 2 if GameManager.paradox_engine_is_upgraded else 1
			for i in range(upgrades_to_grant):
				_grant_random_paradox_upgrade()

		if not is_core_or_premium:
			var rules = GameManager.get_upgrade_rules(upgrade_key)
			if rules and rules.sub_path != "":
				var current_spent = GameManager.juice_spent_per_sub_path.get(rules.sub_path, 0)
				GameManager.juice_spent_per_sub_path[rules.sub_path] = current_spent + cost
		
		if not (upgrade_key in GameManager.CORE_SCALARS and GameManager.is_set_awakened(PulpBundleData.BundleBranch.HODL)):
			$UI/UpgradeMenu.juice_spent_this_visit += cost
		$UI/UpgradeMenu.update_all_displays()
		$UI/UpgradeMenu._on_description_delay_timer_timeout()
	else:
		print("Cannot afford upgrade: ", upgrade_key)


func on_rock_eaten() -> void:
	update_combo_meter(false)
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.QUARRY):
		GameManager.current_combo = mini(maxi(2, GameManager.current_combo * 2), get_max_combo())
		GameManager.geode_rocks_eaten_this_run += 1
		push_scaling_feed("Quarry  +0.20x ALL", Color.ORANGE)
	update_hud()



# 1. Goal-relative GPS color helper
func get_gps_pace_color(current_gps: float) -> Color:
	var goal: float = maxf(1.0, float(GameManager.get_effective_garden_goal(GameManager.current_garden)))
	var pct_per_sec: float = current_gps / goal
	if pct_per_sec >= 0.30: return Color.GOLD
	if pct_per_sec >= 0.12: return Color.LIME_GREEN
	if pct_per_sec >= 0.05: return Color.YELLOW
	if pct_per_sec >= 0.02: return Color.WHITE
	return Color(0.65, 0.65, 0.65)

# 2. Dedicated side-rail scaling feed (zero clutter over the snake)
func push_scaling_feed(text: String, tint: Color = Color.GOLD) -> void:
	if not is_instance_valid(scaling_feed):
		return
	while scaling_feed.get_child_count() >= MAX_FEED_LINES:
		var oldest := scaling_feed.get_child(0)
		scaling_feed.remove_child(oldest)
		oldest.queue_free()

	# Wrapper Control lets us smoothly slide the Label vertically inside a VBoxContainer
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(280, 26)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl := Label.new()
	lbl.text = text
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", FEED_FONT)
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", tint)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 8)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(lbl)
	scaling_feed.add_child(holder)

	lbl.position.y = 10.0
	lbl.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(lbl, "position:y", 0.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(lbl, "modulate:a", 1.0, 0.12)
	tween.tween_property(lbl, "position:y", -8.0, 0.35).set_delay(1.8).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, 0.35).set_delay(1.8)
	tween.tween_callback(holder.queue_free)

# 3. Smooth score display & non-popping combo readout (call inside _process)
func _update_smooth_hud_widgets(delta: float) -> void:
	if not _clear_beat_active:
		var actual := float(get_current_score())
		var speed := 22.0 if garden_complete_is_pending else 14.0
		displayed_score = lerpf(displayed_score, actual, clampf(delta * speed, 0.0, 1.0))
		if absf(actual - displayed_score) < 0.6:
			displayed_score = actual

	if is_instance_valid(information_panel) and is_instance_valid(information_panel.score_label):
		var goal: int = GameManager.get_effective_garden_goal(GameManager.current_garden)
		var shown: int = roundi(displayed_score)
		information_panel.score_label.text = "%d / %d" % [shown, goal]
		if shown >= goal:
			information_panel.score_label.modulate = Color.LIME_GREEN

	# Keep ComboWindowLabel permanently visible; just dim when idle
	last_fruit_label.visible = true
	if GameManager.is_zenith_active or $ComboTimer.paused:
		last_fruit_label.modulate = Color.MAGENTA
		last_fruit_label.text = "x%d  FROZEN" % GameManager.current_combo
	elif not combo_timer.is_stopped() and GameManager.current_combo > 0:
		var urgent: bool = GameManager.current_combo >= 2 and combo_timer.time_left <= 1.0
		last_fruit_label.modulate = Color.ORANGE_RED if urgent else Color.YELLOW
		last_fruit_label.text = "x%d  (%.1fs)" % [GameManager.current_combo, combo_timer.time_left]
	else:
		last_fruit_label.modulate = Color(1.0, 1.0, 1.0, 0.25)
		last_fruit_label.text = "x0  (--)"




func _check_for_easter_egg_step_completion():
	# 1. The quest is only active in New Game S+.
	if not GameManager.new_game_s_plus_active: return

	var garden_id = GameManager.current_garden
	
	
	if GameManager.paradox_engine_active:
		if garden_id == 10 and GameManager.garden_10_special_fruits_eaten.size() >= 4:
			GameManager.super_egg_step_10_complete = true
			_apply_easter_egg_boon(10)
		elif garden_id == 11 and GameManager.garden_11_juke_count >= 11 and GameManager.highest_combo_this_garden >= 11:
			GameManager.super_egg_step_11_complete = true
			_apply_easter_egg_boon(11)
		# Check to spawn Super EE boss
		if GameManager.super_egg_step_10_complete and GameManager.super_egg_step_11_complete:
			print("THE FINAL COIL IS COMPLETE! The Corrupted Ouroboros awaits...")
			GameManager.should_spawn_corrupted_ouroboros = true
		
		return #We only enter this block after we already have the base egg done so we want to return from here
	
	# Steps 1-8 still the same
	var step_key = "garden_%s" % garden_id
	
	# 2. If we've already completed this step, do nothing.
	if GameManager.ascension_steps_completed.has(step_key): return
		
	var step_is_complete = false
	#---Double check these are reset and used properly on new game s+
	# 3. Check for special class exceptions first.
	if GameManager.chosen_class == "Larry" and (garden_id == 2 or garden_id == 6):
		print("LARRY EXCEPTION: Auto-completing gambling step.")
		step_is_complete = true
	else:
		# 4. If not an exception, use a match statement for the normal checks.
		match garden_id:
			1: # The Offering of Scarcity
				if GameManager.fruits_eaten_this_run <= 3:
					step_is_complete = true
			3: # The Offering of Discipline
				if GameManager.abilities_used_this_garden == 1:
					step_is_complete = true
			4: # The Offering of Wealth
				if GameManager.juice >= 25:
					step_is_complete = true
			5: # The Offering of Poverty
				if GameManager.juice < 50:
					step_is_complete = true
			7: # The Offering of Patience
				if GameManager.juice_spent_this_garden == 0:
					step_is_complete = true
			8: # The Offering of Defiance
				if not fruit_eaten_in_first_minute:
					step_is_complete = true
				
	# 4. If the step was completed, record it and apply the boon.
	if step_is_complete:
		print("EASTER EGG STEP %s COMPLETE!" % garden_id)
		GameManager.ascension_steps_completed[step_key] = true
		_apply_easter_egg_boon(garden_id)

func _apply_easter_egg_boon(garden_id: int):
	# This function applies the correct reward for each step of the quest.
	
	# We can play a shared "secret found" sound effect here.
	play_screen_flash(Color.GOLD)
	print("Step ", garden_id, " completed")
	match garden_id:
		1: # Boon of Potential
			GameManager.fruit_reward += 1
			print("Fruit Reward +1")
		2: # Boon of Fortune
			GameManager.passive_income_unlocked = true
			print("Passive Income Unlocked!")
		3: # Boon of Focus
			GameManager.max_ability_slots += 1
			print("Free Ability Slot")
		4: # Boon of Abundance
			GameManager.juice *= 2
			print("Juice has been doubled")
		5: # Boon of Opportunity
			GameManager.global_juice_cost_multiplier = 0.8 # 20% discount
			print("20% juice discount applied")
		6: # Boon of Possibility
			GameManager.max_ability_slots = 10 # Unlock all slots
			print("All slots unlocked")
		7: # Boon of Insight
			GameManager.liquid_assets_level += 1 # A free level in Liquid Assets
			print("Liquid Assets + 1")
		8: # The Serpent's Eye
			print("Ouroboros is waiting...")
			# This boon is just a flag that the Garden 9 boss will check for.
			# We can add a cool visual effect here, like making the snake's eyes glow.
			pass
		10: # Boon of Duality
			print("BOON OF DUALITY! Special Fruit Chance Doubled!")
			#---TO-DO: Add double fruit chance flag---
			GameManager.special_fruit_chance_doubled = true
		11: # Boon of Ascension
			print("BOON OF ASCENSION! Paradox Engine upgraded!")
			GameManager.paradox_engine_is_upgraded = true
	# After applying a boon, we should always update the UI.
	update_hud()


func _check_and_start_boss_fight():
	
	if GameManager.current_garden == 12 and GameManager.should_spawn_corrupted_ouroboros:
		print("THE CORRUPTED OUROBOROS APPEARS!")
		GameManager.is_ouroboros_fight_active = true
		_setup_corrupted_arena()
		_start_next_corrupted_boss_phase()
		return
	
	# NOW we check if the first egg just got completed
	var ee_steps_done = GameManager.ascension_steps_completed.size()
	
	if GameManager.current_garden == 9 and ee_steps_done == 8:
		print("The OUROBOROS HAS AWOKEN")
		GameManager.is_ouroboros_fight_active = true
		_setup_ouroboros_arena()
		_start_next_boss_phase()

func _setup_ouroboros_arena():
	# --- Override all cosmetics ---
	# 1. Hide the normal background and all particle effects.
	background_rect.color = Color.BLACK
	$VoidParticles.emitting = false
	$CoveParticles.emitting = false

	
	# 2. Add a new, cooler background (e.g., a swirling nebula TextureRect).
	# For now, we'll just set it to black.
	
	# 3. Make the snake ethereal.
	head.get_node("FillSprite").modulate = Color.WHITE
	for segment in snake_body_segments:
		segment.get_node("FillSprite").modulate = Color.WHITE
		
	# 4. Remove all normal obstacles and fruits.
	for obstacle in spawned_obstacles:
		obstacle.queue_free()
	spawned_obstacles.clear()
	for fruit in get_tree().get_nodes_in_group("fruits"):
		fruit.queue_free()
		
	# 5. Create the Ouroboros boundary.
	var ouroboros_boundary = $OuroborosBoundary
	ouroboros_boundary.clear_points()
	var radius = 400 # The starting size of the arena
	for i in range(101):
		var angle = i / 100.0 * 2.0 * PI
		ouroboros_boundary.add_point(Vector2(cos(angle), sin(angle)) * radius)
	ouroboros_boundary.position = head.position # Center it on the player
	ouroboros_boundary.visible = true
func _start_next_boss_phase():
	print("Starting Ouroboros Phase %s" % GameManager.ouroboros_phase)
	$ArenaShrinkTimer.start(0.5)
	# TRIAL-SPECIFIC TRACKERS ---
	GameManager.trial_haste_fruits_eaten = 0
	GameManager.trial_patience_fruits_eaten = 0
	GameManager.trial_illusion_phases = 0
	GameManager.trial_memory_sequence = []
	GameManager.trial_memory_progress = 0
	
	match GameManager.ouroboros_phase:
		1: _start_trial_of_sacrifice()
		2: _start_random_mastery_trial()
		3: _start_random_mastery_trial()
func _start_trial_of_sacrifice():
	GameManager.current_trial_key = "Sacrifice"
	$UI/BossTrialLabel.text = "The Ouroboros demands a sacrifice.\nProve you've got what it takes..."
	$UI/BossTrialLabel.visible = true
func _on_trial_complete():
	print("TRIAL COMPLETE!")
	# Stop the arena from shrinking.
	$ArenaShrinkTimer.stop()
	$UI/BossTrialLabel.visible = false
	
	# --- Apply the Boon for the Trial of Sacrifice ---
	if GameManager.current_trial_key == "Sacrifice":
		_recharge_all_abilities()
		play_screen_flash(Color.GOLD)
		
	# Spawn the reward fruit.
	var paradox_fruit = preload("res://Scenes/Fruits/fruit_of_paradox.tscn").instantiate()
	paradox_fruit.position = $OuroborosBoundary.position # Spawn in the center
	add_child(paradox_fruit)
func _start_random_mastery_trial():
	var trial_pool = ["Haste", "Patience", "Precision", "Memory", "Illusion"]
	var chosen_trial = trial_pool.pick_random()
	_start_trial(chosen_trial, false) # false means it's NOT corrupted
func _start_trial(trial_key: String, is_corrupted: bool):
	GameManager.current_trial_key = trial_key
	
	# If the trial is corrupted, start spawning Cursed Fruits.
	if is_corrupted:
		$CursedFruitSpawnTimer.start(5.0)
		
	# Use a match statement to call the correct setup function.
	match trial_key:
		"Haste": _start_trial_of_haste(is_corrupted)
		"Patience": _start_trial_of_patience(is_corrupted)
		"Precision": _start_trial_of_precision(is_corrupted)
		#"Memory": _start_trial_of_memory(is_corrupted)
		"Illusion": _start_trial_of_illusion(is_corrupted)


# --- NEW TRIAL HELPER FUNCTIONS ---

func _start_trial_of_haste(is_corrupted: bool):
	var goal = 30 if is_corrupted else 15
	$UI/BossTrialLabel.text = "The Ouroboros grants you impossible speed.\nDo not falter. Collect %s fruits." % goal
	$UI/BossTrialLabel.visible = true
	head.move_timer.wait_time /= 1.5 # 50% speed increase
	# We'll need to add logic to on_snake_ate_food to check if 15 fruits have been collected.
func _start_trial_of_patience(is_corrupted: bool):
	var goal = 5 if is_corrupted else 3
	$UI/BossTrialLabel.text = "Perfection cannot be rushed.\nEat %s perfectly ripe fruits." % goal
	$UI/BossTrialLabel.visible = true
	GameManager.trial_patience_fruits_eaten = 0
	# This will require a new "ripening_fruit.tscn" with its own script to handle the color cycle.
	_spawn_ripening_fruit()
func _start_trial_of_precision(is_corrupted: bool):
	$UI/BossTrialLabel.text = "The path is narrow for those who ascend.\nNavigate the maze."
	$UI/BossTrialLabel.visible = true
	
	var maze_size = Vector2i(24,18) if is_corrupted else Vector2i(20,15)
	var maze_data = _generate_maze_data(maze_size.x, maze_size.y) 
	
	# 2. Use the data to spawn the wall nodes.
	for y in range(maze_data.size()):
		for x in range(maze_data[y].size()):
			if maze_data[y][x] == 1: # 1 represents a wall
				var wall = preload("res://Scenes/phantom_wall.tscn").instantiate()
				# We need to calculate the correct position based on the main grid
				var world_pos = Vector2(x * 2, y * 2) * tile_size + tile_offset
				wall.position = world_pos
				add_child(wall)
				
	# 3. Spawn a single fruit at the end of the maze.
	var end_pos = Vector2(19 * 2, 14 * 2) * tile_size + tile_offset
	spawn_fruit(end_pos)
func _generate_maze_data(width, height) -> Array:
	var maze = []
	for y in range(height):
		maze.append([])
		for x in range(width):
			maze[y].append(1) # Fill with walls

	var stack = [Vector2i(0, 0)]
	maze[0][0] = 0

	while not stack.is_empty():
		var current = stack.back()
		var neighbors = []
		var directions = [Vector2i(0, -2), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(2, 0)]
		directions.shuffle()

		for dir in directions:
			var nx = current.x + dir.x
			var ny = current.y + dir.y
			if nx >= 0 and nx < width and ny >= 0 and ny < height and maze[ny][nx] == 1:
				neighbors.append(Vector2i(nx, ny))

		if not neighbors.is_empty():
			var next = neighbors.pick_random()
			maze[next.y][next.x] = 0
			maze[current.y + (next.y - current.y) / 2][current.x + (next.x - current.x) / 2] = 0
			stack.append(next)
		else:
			stack.pop_back()
			
	return maze
func _start_trial_of_illusion(is_corrupted: bool):
	var goal = 5 if is_corrupted else 3
	$UI/BossTrialLabel.text = "Your form is a lie. Prove it.\nPass through yourself %s times." % goal
	$UI/BossTrialLabel.visible = true
	GameManager.trial_illusion_phases = 0
func report_illusion_phase():
	var goal = 5 if GameManager.should_spawn_corrupted_ouroboros else 3
	# This function is called by the snake head during the trial.
	GameManager.trial_illusion_phases += 1
	play_screen_flash(Color.PURPLE) # Cool feedback!
	$UI/BossTrialLabel.text = "Illusion: %s / %s" % [GameManager.trial_illusion_phases, goal]
	
	if GameManager.trial_illusion_phases >= goal:
		_on_trial_complete()
func _start_boss_vulnerable_phase():
	var ouroboros_boundary = $OuroborosBoundary
	var head_node = $OuroborosHead
	
	# 1. Pick a random point along the circular boundary.
	var random_point_index = randi() % ouroboros_boundary.get_point_count()
	var spawn_position = ouroboros_boundary.get_point_position(random_point_index)
	
	# 2. Position the head at that point.
	head_node.position = spawn_position
	head_node.visible = true
	
	# 3. Add a cool "portal" or "emerge" animation.
	var tween = create_tween()
	head_node.scale = Vector2.ZERO
	tween.tween_property(head_node, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK)
func _on_boss_head_collided():
	# This function is called from snake_head.gd when it hits the boss head.
	print("Direct hit! Phase %s complete!" % GameManager.ouroboros_phase)
	$OuroborosHead.visible = false
	play_screen_flash(Color.WHITE)
	
	# --- Update Progression ---
	GameManager.ouroboros_phase += 1
	if GameManager.ouroboros_phase > 3:
		# YOU WIN!
		_on_boss_defeated()
	else:
		# Start the next phase.
		_start_next_boss_phase()
func _on_boss_defeated():
	print("THE OUROBOROS IS DEFEATED!")
	if GameManager.should_spawn_corrupted_ouroboros:
		# --- Super Egg Rewards --- #
		SaveManager.save_data.serpent_fangs += 5000
		SaveManager.save_data.unlocked_cosmetics.patterns.append("Ouroboros Scales")
		SaveManager.save_data.unlocked_cosmetics.frames.append("Corrupted Frame")
		SaveManager.save_data.pantheon_entries[GameManager.chosen_class] = "Conquered the Final Coil"
		if  GameManager.current_difficulty_tier == 7:
			GameManager.free_upgrades_unlocked = true
			GameManager.roll_credits_unlocked = true
			_start_garden_13()
			return
		
	SceneTransition.transition_to("res://Scenes/Menus/main_menu.tscn")
func _on_arena_shrink_timer_timeout():
	var boundary = $OuroborosBoundary
	# We get the current radius from the first point's length.
	var current_radius = boundary.get_point_position(0).length()

	# If the arena is too small, the player loses.
	if current_radius <= 50:
		game_over()
		return

	# Shrink the radius by a small amount.
	var new_radius = current_radius - 2.0

	# Redraw the circle with the new, smaller radius.
	boundary.clear_points()
	for i in range(101):
		var angle = i / 100.0 * 2.0 * PI
		boundary.add_point(Vector2(cos(angle), sin(angle)) * new_radius)
func _on_trial_failed(failed_trial_key: String):
	print("TRIAL FAILED: ", failed_trial_key)
	GameManager.trial_failed = true
	
	# 1. Give strong visual and audio feedback.
	play_screen_flash(Color.CRIMSON)
	# We can add a "failure" sound effect here later.
	
	# 2. Apply the punishments.
	# Increase snake speed by making the timer wait less time.
	head.move_timer.wait_time *= 0.95 
	# Increase arena shrink speed by making its timer fire more often.
	$ArenaShrinkTimer.wait_time *= 0.9
	
	_start_trial(failed_trial_key, GameManager.should_spawn_corrupted_ouroboros)
func _on_debug_complete_current_step():
	# This function simulates completing the step for the garden you are currently in.
	var garden_id = GameManager.current_garden
	var step_key = "garden_%s" % garden_id
	
	if not GameManager.ascension_steps_completed.has(step_key):
		print("DEBUG: Force completing EE step for Garden %s" % garden_id)
		GameManager.ascension_steps_completed[step_key] = true
		_apply_easter_egg_boon(garden_id)
	else:
		print("DEBUG: Step for Garden %s already complete." % garden_id)
func _on_debug_complete_all_steps():
	# This function is a shortcut to complete all 8 steps at once.
	print("DEBUG: Force completing all 8 Ascension steps.")
	for i in range(1, 9):
		var step_key = "garden_%s" % i
		if not GameManager.ascension_steps_completed.has(step_key):
			GameManager.ascension_steps_completed[step_key] = true
			_apply_easter_egg_boon(i)
	GameManager.paradox_engine_active = true
	print("DEBUG: Paradox Engine is now active!")
func _on_debug_reset_ee_progress():
	print("DEBUG: Resetting all Easter Egg progress for this run.")
	GameManager.ascension_steps_completed.clear()
	GameManager.super_egg_step_10_complete = false
	GameManager.super_egg_step_11_complete = false
	
	# We would also need to remove any boons that were applied.
	# A full reset would require restarting the run.
func _on_debug_jump_to_garden_8():
	print("DEBUG: Jumping to Garden 8...")
	head.move_timer.stop()
	GameManager.current_garden = 7
	GameManager.juice += 200
	_go_to_next_garden()
func _on_debug_complete_super_step_10():
	# This simulates completing the Trial of the Harvest/Step 10
	if not GameManager.paradox_engine_active:
		print("DEBUG ERROR: Cannot complete super egg step before normal egg is done.")
		return
		
	print("DEBUG: Force completing Super EE step 10.")
	GameManager.super_egg_step_10_complete = true
	_apply_easter_egg_boon(10)
func _on_debug_complete_super_step_11():
	# This simulates completing the Trial of the Acrobat/Step 11
	if not GameManager.super_egg_step_10_complete:
		print("DEBUG ERROR: Must complete step 10 first.")
		return
		
	print("DEBUG: Force completing Super EE step 11.")
	GameManager.super_egg_step_11_complete = true
	_apply_easter_egg_boon(11)



func _spawn_ripening_fruit():
	# use the robust safe spawn function to find a spot.
	var spawn_pos = calculate_safe_spawn_position()
	if spawn_pos == Vector2(-100, -100): return # No safe space found
	
	var ripening_fruit = preload("res://Scenes/Fruits/ripening_fruit.tscn").instantiate()
	ripening_fruit.position = spawn_pos
	add_child(ripening_fruit)





func report_juke_and_jive_success():
	jukes_this_garden += 1
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.DAREDEVIL):
		push_scaling_feed("DAREDEVIL JUKE  x%.2f" % (1.0 + jukes_this_garden * 0.20), Color.DEEP_SKY_BLUE)
	
	if GameManager.current_garden == 11 and GameManager.paradox_engine_active:
		GameManager.garden_11_juke_count += 1
		print("Super Egg: Juke count is now: ", GameManager.garden_11_juke_count)

func _grant_random_paradox_upgrade():
	print("PARADOX ENGINE RUNNING HOT: FREE UPGRADE COMING...")
	var valid_upgrade_pool: Array = []
	for upgrade_key in GameManager.upgrades:
		var upgrade = GameManager.upgrades[upgrade_key]
		var current_level = GameManager.get_upgrade_level_from_key(upgrade_key)
		if current_level >= upgrade.max_level:
			continue
		if not GameManager.check_prerequisites(upgrade_key):
			continue
		valid_upgrade_pool.append(upgrade_key)
		
	if not valid_upgrade_pool.is_empty():
		var chosen_upgrade = valid_upgrade_pool.pick_random()
		print("Paradox Engine chose: ", chosen_upgrade)
		_on_upgrade_menu_upgrade_selected(chosen_upgrade)
	else:
		print("PARADOX ENGINE FOUND NO AVAILABLE UPGRADES. GRANTING BONUS JUICE INSTEAD!")
		GameManager.juice += 10

func _setup_corrupted_arena():
	# This function is a more intense version of our normal boss arena setup.
	
	# 1. Override all cosmetics.
	background_rect.color = Color.BLACK
	$VoidParticles.emitting = false
	$CoveParticles.emitting = false
	
	# 2. Add new, more intense effects.
	# We could add a red "vignette" shader or a screen shake timer here.
	
	# 3. Make the snake look corrupted.
	head.get_node("FillSprite").modulate = Color.CRIMSON
	for segment in snake_body_segments:
		segment.get_node("FillSprite").modulate = Color.CRIMSON
		
	# 4. Remove all normal obstacles and fruits.
	for obstacle in spawned_obstacles:
		obstacle.queue_free()
	spawned_obstacles.clear()
	for fruit in get_tree().get_nodes_in_group("fruits"):
		fruit.queue_free()
		
	# 5. Create the Corrupted Ouroboros boundary.
	# 5. Create the Ouroboros boundary.
	var ouroboros_boundary = $OuroborosBoundary
	ouroboros_boundary.default_color = Color.RED
	ouroboros_boundary.clear_points()
	var radius = 400 # The starting size of the arena
	for i in range(101):
		var angle = i / 100.0 * 2.0 * PI
		ouroboros_boundary.add_point(Vector2(cos(angle), sin(angle)) * radius)
	ouroboros_boundary.position = head.position # Center it on the player
	ouroboros_boundary.visible = true

func _start_next_corrupted_boss_phase():
	print("Starting Corrupted Ouroboros Phase %s" % GameManager.ouroboros_phase)
	
	# The corrupted arena shrinks 25% faster.
	$ArenaShrinkTimer.wait_time = 0.075 
	$ArenaShrinkTimer.start()
	
	# The Corrupted Ouroboros does NOT have a sacrifice phase.
	# It immediately starts with a random, harder trial.
	_start_random_corrupted_mastery_trial()

func _start_random_corrupted_mastery_trial():
	var trial_pool = ["Haste", "Patience", "Precision", "Memory", "Illusion"]
	var chosen_trial = trial_pool.pick_random()
	_start_trial(chosen_trial, true) # true means it IS corrupted

func _on_cursed_fruit_spawn_timer_timeout():
	# This function just spawns one cursed fruit at a safe location.
	var cursed_fruit = preload("res://Scenes/Fruits/cursed_fruit.tscn").instantiate()
	cursed_fruit.position = calculate_safe_spawn_position()
	add_child(cursed_fruit)

func _start_garden_13():
	# 1. Set the garden number.
	GameManager.current_garden = 13
	
	# 2. Check if we should roll the credits.
	if GameManager.roll_credits_unlocked:
		_animate_credits()
	
	# 3. Transition to the scene.
	SceneTransition.transition_to("res://Scenes/main.tscn", "random")
func _animate_credits():
	var credits_container = credits_canvas.get_node("CreditsContainer")
	
	credits_canvas.visible = true
	credits_canvas.modulate.a = 0.7
	
	var screen_height = get_viewport_rect().size.y
	var start_pos = screen_height
	var end_pos = -credits_container.get_minimum_size().y
	
	credits_container.position.y = start_pos
	
	var tween = create_tween()
	tween.tween_property(credits_container, "position:y", end_pos, 60.0).set_ease(Tween.EASE_IN_OUT)


func apply_fruit_pickup_area(fruit: Node2D):
	var extra_tiles = GameManager.extended_reach_level
	var box_tiles = 1 + (extra_tiles * 2)
	var col = fruit.get_node_or_null("CollisionShape2D")
	if col and col.shape is RectangleShape2D:
		col.shape = col.shape.duplicate()
		col.shape.size = Vector2.ONE * (box_tiles * tile_size)



func _play_victory_snake_ritual() -> void:
	boundary_indicator.visible = false
	dividing_wall_tilemap.clear()
	if is_instance_valid(ghost_fruit_instance):
		ghost_fruit_instance.queue_free()
		ghost_fruit_instance = null
		
	for fruit in get_tree().get_nodes_in_group("fruits"):
		var t = create_tween()
		t.tween_property(fruit, "scale", Vector2.ZERO, 0.25)
		t.tween_callback(fruit.queue_free)
	# say hi to youtube Leo
	for rock in spawned_obstacles:
		if is_instance_valid(rock):
			var t = create_tween()
			t.tween_property(rock, "scale", Vector2.ZERO, 0.25)
			t.tween_callback(rock.queue_free)
	spawned_obstacles.clear()
	
	var cam_tween = create_tween()
	cam_tween.tween_property(# well isn't that fancy pal
							camera, 
							"zoom", 
							Vector2(0.8, 0.8), 
							2.2
							).set_trans(Tween.TRANS_SINE)
	
	for step in range(20):
		var prev_pos = head.global_position
		head.global_position += head.current_direction * tile_size
		
		var target_pos = prev_pos
		for segment in snake_body_segments:
			var old_pos = segment.global_position
			segment.global_position = target_pos
			target_pos = old_pos
		
		spawn_trail_piece(target_pos)
		await get_tree().create_timer(0.05).timeout



func _on_go_back_garden_requested():
	_transition_garden(-1)
func _go_to_next_garden():
	_transition_garden(1)
func _transition_garden(garden_delta: int):
	await SceneTransition.play_cover_animation("random")
	$UI/UpgradeMenu.visible = false

	GameManager.has_died_this_garden = false
	GameManager.juice_spent_this_garden = 0
	GameManager.abilities_used_this_garden = 0
	GameManager.garden_start_time = GameManager.run_time
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.POWER_PLANT):
		GameManager.flywheel_carry_time = (garden_elapsed_time + GameManager.flywheel_carry_time) * 0.5
	else:
		GameManager.flywheel_carry_time = 0.0
	
	GameManager.reset_for_new_garden()
	_recharge_all_abilities()

	if GameManager.juice_tax_rate > 0.0:
		var tax_amount = floori(GameManager.juice * GameManager.juice_tax_rate)
		GameManager.juice -= tax_amount
		print("TYCOON TAX! Lost %s Juice between gardens." % tax_amount)

	GameManager.current_garden = maxi(1, GameManager.current_garden + garden_delta)
	SceneTransition.transition_to("res://Scenes/main.tscn", "random", true)


func get_current_score() -> int:
	return snake_body_segments.size() + virtual_bonus_length + 1
func get_ghost_segment_count() -> int:
	if GameManager.perma_ghost_tail_unlocked:
		return 999
	if GameManager.ghost_tail_level <= 0:
		return 0
	var ghost_rules = GameManager.get_upgrade_rules("Ghost Tail") as UpgradeData
	if not ghost_rules: return 0
	return int(ghost_rules.get_value_at_level(GameManager.ghost_tail_level, 0.0))


func _is_gameplay_active() -> bool:
	if get_tree().paused or is_game_over or garden_complete_is_pending:
		return false
	if $UI/GardenCompleteScreen.visible or $UI/UpgradeMenu.visible:
		return false
	if SceneTransition.input_blocker.visible or $UI/InputBlocker.visible:
		return false
	return true

func _respawn_missing_fruits() -> void:
	fruit_spawn_is_pending = false
	var live_fruits := get_tree().get_nodes_in_group("fruits").filter(
		func(f): return is_instance_valid(f) and not f.is_queued_for_deletion()
	)
	var fruits_to_spawn := get_effective_max_fruits() - live_fruits.size() + multiball_clones_this_garden
	var pending_positions: Array = []
	if fruits_to_spawn > 0:
		for i in range(fruits_to_spawn):
			var new_pos: Vector2
			if i == 0 and next_fruit_position != Vector2.ZERO and next_fruit_position != Vector2(-100, -100) \
					and not positions_are_equal(head.global_position, next_fruit_position) \
					and not is_any_body_part_at(next_fruit_position):
				new_pos = next_fruit_position
			else:
				new_pos = calculate_safe_spawn_position(pending_positions)
			spawn_fruit(new_pos)
			pending_positions.append(new_pos)
	update_fruit_prediction(pending_positions)

## spawn rock from fruit (DiffTier MOD)
func spawn_fruit_rock():
	if spawned_obstacles.size() >= floori(grid_width * grid_height * 0.40):
		return
	var danger_zone: Array = []
	for step in range(1, 4):
		danger_zone.append(head.global_position + (head.current_direction * tile_size * step))
	var safe_pos = calculate_safe_spawn_position(danger_zone)
	if safe_pos == Vector2(-100, -100):
		return
	var rock = rock_scene.instantiate()
	var gray_value = randf_range(0.4, 0.7)
	rock.get_node("FillSprite").modulate = Color(gray_value, gray_value, gray_value)
	rock.position = safe_pos
	spawned_obstacles.append(rock)
	add_child(rock)
