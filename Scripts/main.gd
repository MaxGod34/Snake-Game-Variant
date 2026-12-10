extends Node2D
# Init properties
@export var initial_snake_length: int = 1
@export var tile_size: int = 32
var tile_offset: Vector2
var grid_width: int
var grid_height: int


#-------SIGNALS--------#
signal game_is_over(score)

# --- Scaling Feed/Draw Overflow ---
@onready var scaling_feed: VBoxContainer = $UI/ScalingPanel/ScalingFeed
const MAX_FEED_LINES: int = 4
const FEED_FONT: Font = preload("res://Assets/Fonts/easvhs.ttf")
const MAX_PHYSICAL_SEGMENTS: int = 1500
var _feed_panel_tween: Tween = null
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
var virtual_bonus_length: int = 0
var displayed_score: float = 1.0
# ---Fruit and Obstacle Spawn
var spawned_obstacles: Array = []
var next_fruit_position: Vector2
var fruit_spawn_is_pending: bool = false
var ghost_fruit_instance = null
var time_since_last_fruit: float = 0.0
var fruit_eaten_in_first_minute: bool = false
var spawned_rock_this_frame: bool = false
# ---UI References---
var hud_refresh_timer: float = 0.0
@onready var banner_hud = $UI/BannerHUD
@onready var ability_hotbar = banner_hud.get_node("HBox/VBox/AbilityHotbar")
@onready var information_panel = banner_hud.get_node("HBox/VBox/InformationPanel")
@onready var last_fruit_label = information_panel.get_node("HBoxMAIN/VBoxMain/TopRow/ComboLabel")
@onready var gps_line = information_panel.get_node("HBoxMAIN/VBoxMain/BottomRow/GPSTracker")
# Non-HUD
@onready var drive_thru_overlay = $UI/DriveThruOverlay
@onready var back_counter_overlay = $UI/BackCounterOverlay
@onready var credits_canvas = $UI/CreditsCanvas
@onready var end_of_run_screen = $UI/EndOfRunScreen


# --- Preload Scenes ---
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
# --- Custom BGs ---
@onready var lighthouse_pivot = $LighthousePivot
# ---Timers and Effects---
@onready var combo_timer = $ComboTimer
# ---Camera and Visuals---
@onready var boundary_indicator = $BoundaryIndicator
@onready var background_rect = $"Background-Color-Rect" 
@onready var dividing_wall_tilemap = $DividingWallTileMap

@onready var camera = $Camera2D
var current_camera_quadrant: int = 0
## box: PLAYING, SEVERING, EXIT_SELECT
## 
## DRIVE_THRU: _IN/SHOP/OUT
## 
## BACK_COUNTER: _IN/SHOP/OUT
## 
## STRAW_BLAST
enum RoomPhase {
	
	PLAYING, SEVERING, EXIT_SELECT,
	DRIVE_THRU_IN, DRIVE_THRU_SHOP, DRIVE_THRU_OUT,
	BACK_COUNTER_IN, BACK_COUNTER_SHOP, BACK_COUNTER_OUT,
	STRAW_BLAST,
}
var room_phase: RoomPhase = RoomPhase.PLAYING

const CRUISE_TICK_SPEED: float = 0.15
const BACKROOM_TICK_SPEED: float = 0.19
const STRAW_BLAST_TICK_SPEED: float = 0.055
const HALLWAY_STOP_OFFSET: int = 4
const HALLWAY_EXIT_OFFSET: int = 9

var _transition_visuals: Node2D = null
var _toll_bar_rect: ColorRect = null
var _back_bar_rect: ColorRect = null
var _straw_fruits: Dictionary = {} # Vector2i grid_pos -> Node2D
var _straw_exit_y: int = -9

@export var hud_bottom_margin: float = 110.0   # Adjust to match BannerHUD height in pixels
@export var arena_padding: float = 96.0    # Breathing room around the walls for exit doors
@export var min_camera_zoom: float = 0.4
@export var max_camera_zoom: float = 1.45

# --- Misc Trackers/Flags ---
var multiball_clones_this_garden: int = 0
var garden_elapsed_time: float = 0.0
var burrowed_this_garden: bool = false
var fold_space_bites_this_garden: int = 0
var severed_segments_this_garden: int = 0
var rocks_erased_this_garden: int = 0
var wrangler_lasso_counter: int = 0
var vacuum_pulse_timer: float = 0.0
var midas_spawn_counter: int = 0
var midas_buff_time_left: float = 0.0
var jukes_this_garden: int = 0

var _clear_beat_active: bool = false



func _ready():
	 # ---Initialize World and Systems---
	_configure_camera()
	rebuild_world_layout()
	# ---Reset Run Stats---
	GameManager.has_died_this_garden = false
	GameManager.fruits_eaten_this_garden = 0
	initial_snake_length = 1

	var start_speed = GameManager.get_base_tick_speed()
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
		# RunInfoOverylay
	information_panel.get_node("HBoxMAIN/VBoxMain/TopRow/VBoxContainer/ButtonHbox/InformationButton").pressed.connect(func(): $UI/RunInfoOverlay.open_overlay(self))
	information_panel.score_label.modulate = Color.WHITE
	information_panel.score_label.scale = Vector2.ONE
	
	scaling_feed.alignment = BoxContainer.ALIGNMENT_END
	scaling_feed.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if is_instance_valid($UI/ScalingPanel):
		$UI/ScalingPanel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		$UI/ScalingPanel.visible = false
		$UI/ScalingPanel.modulate.a = 0.0
		# ---GAME OVER SCREEN---
	end_of_run_screen.restart_pressed.connect(_on_restart_pressed)
	end_of_run_screen.quit_pressed.connect(_on_quit_to_menu_pressed)
		# ---PAUSE MENU---
	$PauseMenu.resume_game.connect(toggle_pause)
		# ---SCENE TRANSITION---
	SceneTransition.transition_finished.connect(_on_transition_finished)
	# ---FINAL UI INITIALIZATION---
	$UI/UpgradeMenu.initialize(self)
	drive_thru_overlay.drive_thru_closed.connect(_on_drive_thru_closed)
	back_counter_overlay.back_counter_closed.connect(_on_back_counter_closed)
	# ---OBSTACLE SETUP---
	setup_initial_obstacles()
	# ---SPAWN INITIAL FRUITS---
	multiball_clones_this_garden = 0
	garden_elapsed_time = 0.0
	var pending_positions: Array = []
	for i in range(get_effective_max_fruits()):
		var pos := calculate_safe_spawn_position(pending_positions)
		spawn_fruit(pos)
		pending_positions.append(pos)
	update_fruit_prediction(pending_positions)
	time_since_last_fruit = 0.0
	# ---Timer Signals---
	combo_timer.timeout.connect(_on_combo_timer_timeout)
	# --- post-Init ---
	update_hud()
	apply_persistent_upgrades() # Removed head_timer.start() here
	apply_cosmetic_upgrades()

	
func _process(delta):
	spawned_rock_this_frame = false
	# ---Hard Pause Check---
	if get_tree().paused or is_game_over:
		return

	# ---------------Passive Growth Check-----------
	if room_phase == RoomPhase.PLAYING and not head.move_timer.is_stopped():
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

func apply_persistent_upgrades() -> void:
	head.move_timer.wait_time = GameManager.get_base_tick_speed()

func setup_initial_obstacles() -> void:
	spawned_obstacles.clear()
	var rock_count: int = GameManager.get_garden_rock_count(GameManager.current_garden)
	for i in range(rock_count):
		spawn_rock()

func update_combo_meter(_is_golden: bool = false) -> void:
	GameManager.current_combo += GameManager.get_combo_step()
	if GameManager.current_combo > GameManager.highest_combo_this_garden:
		GameManager.highest_combo_this_garden = GameManager.current_combo
	combo_timer.start(GameManager.get_combo_window())

func check_for_garden_completion():
	if room_phase != RoomPhase.PLAYING or is_game_over: 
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
		
		room_phase = RoomPhase.SEVERING
		call_deferred("_start_end_of_garden_sequence")

func _calculate_garden_bonuses() -> Dictionary:
	var bonuses := {"bonus_list": [], "total_juice": 0}


		
	# 2. Bankroll Interest (skipped on Doubles or Tycoon tax)
	var threshold: int = maxi(1, 5 - GameManager.bundle_interest_threshold_reduction)
	var cap: int = 5
	if not GameManager.no_interest and GameManager.juice >= threshold and GameManager.juice_tax_rate <= 0.0:
		var interest: int = mini(cap, floori(float(GameManager.juice) / float(threshold)))
		bonuses.total_juice += interest
		bonuses.bonus_list.append("Bankroll Interest: +%d L" % interest)
	#--------------------------------------------------------------------------#
	# 3. Harvest Haul
	if GameManager.bundle_harvest_juice_per_fruit > 0.0 and GameManager.fruits_eaten_this_garden > 0:
		var harvest_mult: float = GameManager.bundle_harvest_juice_mult
		var harvest_juice: int = floori(GameManager.fruits_eaten_this_garden * GameManager.bundle_harvest_juice_per_fruit * harvest_mult)
		if harvest_juice > 0:
			bonuses.total_juice += harvest_juice
			bonuses.bonus_list.append("Harvest Haul (%d Fruits): +%d L" % [GameManager.fruits_eaten_this_garden, harvest_juice])
	
	
	# 4. The Needle (stackable +3 L for winning in < 5 fruits)
	if GameManager.bundle_clean_clear_bonus > 0 and GameManager.fruits_eaten_this_garden < 5:
		bonuses.total_juice += GameManager.bundle_clean_clear_bonus
		bonuses.bonus_list.append("The Needle (%d Fruits): +%d L" % [GameManager.fruits_eaten_this_garden, GameManager.bundle_clean_clear_bonus])
	

	
	return bonuses

func show_ghost_fruit():
	pass







func update_boundary_visuals():
	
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
	
	# Player Stats
	data["juice"] = GameManager.juice
	data["extra_lives"] = GameManager.extra_lives
	data["is_last_stand"] = GameManager.extra_lives == 0
	# Timers & Performance --- Run Time String
	var minutes = int(GameManager.run_time / 60)
	var seconds = int(GameManager.run_time) % 60
	var tenths = int(fmod(GameManager.run_time, 1.0) * 10)
	data["run_time_string"] = "%d:%02d.%d" % [minutes, seconds, tenths] if minutes > 0 else "%02d.%d" % [seconds, tenths]
	# Frenzy Stats --- Sugar Rush, Combo is active, Combo Window Time, Combo Count, Active Recipe, Recipe Progress
	data["sugar_rush_unlocked"] = true
	data["combo_is_active"] = not combo_timer.is_stopped()
	data["combo_window_time"] = $ComboTimer.time_left
	data["combo_count"] = GameManager.current_combo
	# Garden Info --- Garden Name, Garden Number, Current Score, Garden Goal
	data["garden_name"] = "Garden %d" % GameManager.current_garden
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
	var target_position = head_previous_position
	for segment in snake_body_segments:
		var old_position = segment.global_position
		segment.global_position = target_position
		target_position = old_position


	_update_snake_visuals()


	if fruit_spawn_is_pending:
		_respawn_missing_fruits()

func spawn_fruit(spawn_position: Vector2):
	var fruit_key = "" # This will be the final decision

	if randf() < GameManager.get_golden_fruit_chance():
		fruit_key = "GoldenFruit"

	# 3. Instantiate the correct fruit.
	var fruit = instantiate_fruit_from_key(fruit_key)
	
	fruit.add_to_group("fruits")
	fruit.position = spawn_position
	apply_fruit_pickup_area(fruit)
	fruit.set_meta("spawn_time", GameManager.run_time)
	call_deferred("add_child", fruit)

func instantiate_fruit_from_key(key: String) -> Node2D:
	match key:
		"GoldenFruit": return preload("res://Scenes/Fruits/golden_fruit.tscn").instantiate()
		_: return fruit_scene.instantiate()

func destroy_obstacle(obstacle_node):
	if not is_instance_valid(obstacle_node) or not (obstacle_node in spawned_obstacles):
		return

	var queue: Array = [obstacle_node]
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


		GameManager.rocks_destroyed_this_run += 1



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


	if quarry_blast_count > 0:
		GameManager.current_combo = mini(maxi(2, GameManager.current_combo * 2), get_max_combo())
		GameManager.geode_rocks_eaten_this_run += quarry_blast_count
		push_scaling_feed("QUARRY x%d  +%.2fx ALL" % [quarry_blast_count, quarry_blast_count * 0.20], Color.ORANGE)

func update_grid_dimensions() -> void:
	var dims: Vector2i = GameManager.get_grid_dimensions()
	grid_width = dims.x
	grid_height = dims.y




func rebuild_world_layout():
	update_grid_dimensions()
	update_boundary_visuals()
	center_camera_on_arena(true)



			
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



func is_position_on_dividing_wall(_grid_pos: Vector2i) -> bool:

	return false


func _update_snake_after_teleport(new_position: Vector2):
	# Set the head's new position
	head.global_position = new_position
	# Now that the head has moved, we can safely update the body's position to follow it.
	on_snake_head_moved(new_position)


func update_progression():
	check_for_garden_completion()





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

	update_ability_hotbar()
	call_deferred("update_hud")



func _on_combo_timer_timeout():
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


func on_snake_ate_food(fruit, is_lasso_grab: bool = false):
	if not is_instance_valid(fruit) or fruit.is_queued_for_deletion():
		return
	
	var is_golden: bool = fruit is GoldenFruit
	update_combo_meter(is_golden)

	var rewards = calculate_fruit_rewards(fruit, is_lasso_grab)
	
	if is_golden:
		GameManager.golden_fruits_eaten_this_garden += 1
		GameManager.golden_fruits_eaten_this_run += 1
		push_scaling_feed("GOLD FRUIT  +%d L" % rewards.juice_reward, Color.GOLD)

		
	# 3. Apply rewards
	GameManager.juice += rewards.juice_reward
	GameManager.total_juice_earned_this_run += rewards.juice_reward
	call_deferred("grow_snake", rewards.segments_to_add)

	
	# 4. Handle run-specific stats.
	GameManager.fruits_eaten_this_run += 1
	GameManager.fruits_eaten_this_garden += 1
	
	if rewards.was_bounty_target:
		GameManager.bounties_collected_this_run += 1
		if GameManager.bundle_x_all_per_bounty > 0.0:
			push_scaling_feed("BOUNTY  +%.2fx ALL" % GameManager.bundle_x_all_per_bounty, Color.ORANGE)

	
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
	var is_golden: bool = fruit is GoldenFruit
	var juice_reward: int = 1
	if is_golden:
		var gold_base: float = 4.0 + (2.0 if GameManager.has_voucher("eye_beholder") else 0.0)
		if GameManager.has_voucher("midas_touch"):
			gold_base *= 2.0
		juice_reward = roundi(gold_base)

	var growth_mult: float = 2.0 if (is_lasso_grab and GameManager.has_tag(&"lasso_double")) else 1.0
	if is_lasso_grab and GameManager.has_tag(&"lasso_double"):
		juice_reward *= 2

	if burrowed_this_garden and GameManager.is_set_awakened(PulpBundleData.BundleSet.FOLD_SPACE):
		fold_space_bites_this_garden += 1

	var segments: int = roundi(float(get_effective_fruit_reward()) * growth_mult * float(maxi(1, GameManager.current_combo)))
	return {"segments_to_add": segments, "juice_reward": juice_reward, "was_bounty_target": false}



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
		candidate_grid_pos = Vector2i(randi() % grid_width, randi() % grid_height)
		
		# Instead of the old, buggy safety check, we now use our new HashSet.
		if not occupied_coords.has(candidate_grid_pos):
			# We also need to check the trail repulsion logic for Sovereign Trail Lvl 1
			var is_on_trail = false
			
			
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

	# --- Apply Body Colors & Pattern  ---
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
			
	# --- Apply Background ---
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
	var mult: float = GameManager.get_awakening_base_multiplier(fold_space_bites_this_garden, severed_segments_this_garden)
	return maxi(1, roundi(base * mult))



func get_effective_max_fruits() -> int:
	return GameManager.get_effective_max_fruits()

func use_extra_life():
	if _is_respawning:
		return
	_is_respawning = true
	GameManager.extra_lives -= 1
	GameManager.times_died_this_run += 1

	GameManager.has_died_this_garden = true
	print("Used an extra life!")

	# 1. Stop the snake and cover the screen
	head.move_timer.stop()
	await SceneTransition.cover_screen("diagonal")

	head.clear_input_queue()
	head.current_direction = Vector2.RIGHT
	var start_grid_pos := Vector2i(floori(grid_width / 4.0), floori(grid_height / 4.0))
	head.position = (Vector2(start_grid_pos) * tile_size) + tile_offset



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
	# --- 2. If no override, apply the default Chroma Scales visuals ---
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
		#if GameManager.fractured_self_unlocked and (i % 6) >= 3:
			#if segment.visible: segment.visible = false
			#if not collision_shape.disabled: collision_shape.disabled = true
			#continue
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




func activate_banana_bounty():
	var all_fruits = get_tree().get_nodes_in_group("fruits")
	if all_fruits.is_empty(): return

	print("BANANA BOUNTY ACTIVATED!")
	GameManager.is_bounty_active = true
	
	update_hud()

	var target_fruit = all_fruits.pick_random()
	
	if not target_fruit is GoldenFruit:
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




func on_burrow_or_phase_used(ability_name: String) -> void:
	if GameManager.burrow_phase_scaler_unlocked:
		GameManager.burrow_phase_uses_this_run += 1
		push_scaling_feed("%s  +0.15x ALL" % ability_name.to_upper(), Color.DEEP_SKY_BLUE)



func perform_lasso_larry(is_free_pulse: bool = false):
	var all_fruits = get_tree().get_nodes_in_group("fruits").filter(
		func(f): return is_instance_valid(f) and not f.is_queued_for_deletion()
	)
	if all_fruits.is_empty():
		if not is_free_pulse and "Lasso Larry" in GameManager.ability_charges:
			GameManager.ability_charges["Lasso Larry"].current += 1
		return


	all_fruits.sort_custom(func(a, b):
		return a.global_position.distance_to(head.global_position) < b.global_position.distance_to(head.global_position)
	)
	on_snake_ate_food(all_fruits[0], true)
	play_screen_flash(Color.CYAN if is_free_pulse else Color.SANDY_BROWN)


func _calculate_passive_gps():
	GameManager.passive_gps = 0.0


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

	# Pop the dimmed panel in cleanly
	if is_instance_valid($UI/ScalingPanel):
		if is_instance_valid(_feed_panel_tween):
			_feed_panel_tween.kill()
		$UI/ScalingPanel.visible = true
		_feed_panel_tween = create_tween()
		_feed_panel_tween.tween_property($UI/ScalingPanel, "modulate:a", 1.0, 0.12)

	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", FEED_FONT)
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", tint)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var line_h: float = maxf(26.0, ceili(lbl.get_minimum_size().y) + 4.0)

	var holder := Control.new()
	holder.custom_minimum_size = Vector2(384.0, line_h)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# PRESET_FULL_RECT fills holder automatically with zero manual .size warning
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(lbl)
	scaling_feed.add_child(holder)

	lbl.position.y = 8.0
	lbl.modulate.a = 0.0
	var tween := holder.create_tween()
	const WAIT_TIME: float = 3.5	## Adjust or consider adding more lines
	
	tween.tween_property(lbl, "position:y", 0.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(lbl, "modulate:a", 1.0, 0.12)
	tween.tween_property(lbl, "position:y", -8.0, 0.35).set_delay(WAIT_TIME).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, 0.35).set_delay(WAIT_TIME)
	tween.tween_callback(_on_feed_line_finished.bind(holder))


func _on_feed_line_finished(holder: Control) -> void:
	if is_instance_valid(holder):
		if holder.get_parent() == scaling_feed:
			scaling_feed.remove_child(holder)
		holder.queue_free()

	if scaling_feed.get_child_count() == 0 and is_instance_valid($UI/ScalingPanel):
		if is_instance_valid(_feed_panel_tween):
			_feed_panel_tween.kill()
		_feed_panel_tween = create_tween()
		_feed_panel_tween.tween_property($UI/ScalingPanel, "modulate:a", 0.0, 0.2)
		_feed_panel_tween.tween_callback($UI/ScalingPanel.hide)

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
	if $ComboTimer.paused:
		last_fruit_label.modulate = Color.MAGENTA
		last_fruit_label.text = "x%d  FROZEN" % GameManager.current_combo
	elif not combo_timer.is_stopped() and GameManager.current_combo > 0:
		var urgent: bool = GameManager.current_combo >= 2 and combo_timer.time_left <= 1.0
		last_fruit_label.modulate = Color.ORANGE_RED if urgent else Color.YELLOW
		last_fruit_label.text = "x%d  (%.1fs)" % [GameManager.current_combo, combo_timer.time_left]
	else:
		last_fruit_label.modulate = Color(1.0, 1.0, 1.0, 0.25)
		last_fruit_label.text = "x0  (--)"





func _spawn_ripening_fruit():
	# use the robust safe spawn function to find a spot.
	var spawn_pos = calculate_safe_spawn_position()
	if spawn_pos == Vector2(-100, -100): return # No safe space found
	
	var ripening_fruit = preload("res://Scenes/Fruits/ripening_fruit.tscn").instantiate()
	ripening_fruit.position = spawn_pos
	add_child(ripening_fruit)

func report_juke_and_jive_success():
	jukes_this_garden += 1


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
	var extra_tiles = GameManager.get_effective_pickup_reach()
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






func get_current_score() -> int:
	return snake_body_segments.size() + virtual_bonus_length + 1
	
func get_ghost_segment_count() -> int:
	return GameManager.get_ghost_tail_length()


func _is_gameplay_active() -> bool:
	if get_tree().paused or is_game_over:
		return false
	if room_phase in [RoomPhase.SEVERING, RoomPhase.DRIVE_THRU_SHOP, RoomPhase.BACK_COUNTER_SHOP, RoomPhase.STRAW_BLAST]:
		return false
	if drive_thru_overlay.visible or back_counter_overlay.visible:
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




func _start_end_of_garden_sequence() -> void:
	head.move_timer.stop()
	combo_timer.stop()
	head.head_area.set_deferred("monitoring", false)

	var score: int = get_current_score()
	await _play_garden_clear_beat(score)

	# 1. Clear remaining fruits & rocks
	for fruit in get_tree().get_nodes_in_group("fruits"):
		fruit.queue_free()
	for rock in spawned_obstacles:
		if is_instance_valid(rock):
			rock.queue_free()
	spawned_obstacles.clear()

	# 2. Quick back-to-front tail sever (~0.35s total regardless of snake length)
	await _sever_tail_to_head()

	# 3. Build the exits
	_build_exit_hallway_visuals()

	# 4. Hand control back to player as a 1-block head at chill speed
	head.clear_input_queue()
	head.move_timer.wait_time = CRUISE_TICK_SPEED
	room_phase = RoomPhase.EXIT_SELECT
	push_scaling_feed("UP: STRAW\nRIGHT: DRIVE-THRU\nLEFT: BACK COUNTER", Color.CYAN)
	head.current_direction = Vector2.DOWN
	head.move_timer.start()


func _sever_tail_to_head() -> void:
	virtual_bonus_length = 0
	var total: int = snake_body_segments.size()
	if total == 0:
		return
	var pop_per_tick: int = maxi(1, ceili(float(total) / 14.0))
	while not snake_body_segments.is_empty():
		for i in range(mini(pop_per_tick, snake_body_segments.size())):
			var seg: Node2D = snake_body_segments.pop_back()
			if is_instance_valid(seg):
				var t := create_tween()
				t.tween_property(seg, "scale", Vector2.ZERO, 0.08)
				t.tween_callback(seg.queue_free)
		await get_tree().create_timer(0.025).timeout


func _build_exit_hallway_visuals() -> void:
	if is_instance_valid(_transition_visuals):
		_transition_visuals.queue_free()
	_straw_fruits.clear()

	_transition_visuals = Node2D.new()
	_transition_visuals.z_index = -1
	add_child(_transition_visuals)

	var mid_x: int = floori(grid_width / 2.0)
	var mid_y: int = floori(grid_height / 2.0)
	var lane_top_px: float = float(mid_y - 1) * tile_size
	var lane_h_px: float = 3.0 * tile_size

	# === RIGHT: SMOOTHIE DRIVE-THRU (Orange/Green) ===
	var right_lane := ColorRect.new()
	right_lane.color = Color("#1b1f2a")
	right_lane.position = Vector2(grid_width * tile_size, lane_top_px)
	right_lane.size = Vector2((HALLWAY_EXIT_OFFSET + 1) * tile_size, lane_h_px)
	_transition_visuals.add_child(right_lane)

	var right_door := ColorRect.new()
	right_door.color = Color(0.2, 1.0, 0.6, 0.45)
	right_door.position = Vector2((grid_width - 1) * tile_size, lane_top_px)
	right_door.size = Vector2(tile_size, lane_h_px)
	_transition_visuals.add_child(right_door)

	var booth := ColorRect.new()
	booth.color = Color("#ff9472")
	booth.position = Vector2((grid_width + HALLWAY_STOP_OFFSET - 1) * tile_size, lane_top_px - tile_size)
	booth.size = Vector2(3 * tile_size, tile_size)
	_transition_visuals.add_child(booth)

	_toll_bar_rect = ColorRect.new()
	_toll_bar_rect.color = Color.GOLD
	_toll_bar_rect.position = Vector2((grid_width + HALLWAY_STOP_OFFSET) * tile_size, lane_top_px)
	_toll_bar_rect.size = Vector2(8, lane_h_px)
	_transition_visuals.add_child(_toll_bar_rect)

	# === LEFT: THE BACK COUNTER (Purple/Crimson Speakeasy) ===
	var left_lane := ColorRect.new()
	left_lane.color = Color("#1f1429")
	left_lane.position = Vector2(-(HALLWAY_EXIT_OFFSET + 1) * tile_size, lane_top_px)
	left_lane.size = Vector2((HALLWAY_EXIT_OFFSET + 1) * tile_size, lane_h_px)
	_transition_visuals.add_child(left_lane)

	var left_door := ColorRect.new()
	left_door.color = Color(0.72, 0.42, 1.0, 0.45)
	left_door.position = Vector2(0, lane_top_px)
	left_door.size = Vector2(tile_size, lane_h_px)
	_transition_visuals.add_child(left_door)

	var counter := ColorRect.new()
	counter.color = Color("#b86bff")
	counter.position = Vector2((-HALLWAY_STOP_OFFSET - 2) * tile_size, lane_top_px - tile_size)
	counter.size = Vector2(3 * tile_size, tile_size)
	_transition_visuals.add_child(counter)

	_back_bar_rect = ColorRect.new()
	_back_bar_rect.color = Color("#ff5ca3") # Velvet rope stop bar
	_back_bar_rect.position = Vector2((-HALLWAY_STOP_OFFSET) * tile_size - 8, lane_top_px)
	_back_bar_rect.size = Vector2(8, lane_h_px)
	_transition_visuals.add_child(_back_bar_rect)

	# === UP: THE STRAW (Gold Slingshot Tube) ===
	# Formula: floor(garden / 5) min 1 (swap to 1 + floori(...) if you want G5 to jump to 2)
	var gold_count: int = maxi(1, floori(float(GameManager.current_garden) / 5.0))
	_straw_exit_y = -maxi(8, (gold_count * 2) + 3)

	var straw_door := ColorRect.new()
	straw_door.color = Color(1.0, 0.85, 0.2, 0.45)
	straw_door.position = Vector2((mid_x - 1) * tile_size, 0)
	straw_door.size = Vector2(3 * tile_size, tile_size)
	_transition_visuals.add_child(straw_door)

	var straw_tube := ColorRect.new()
	straw_tube.color = Color("#2b2618")
	straw_tube.position = Vector2(mid_x * tile_size, _straw_exit_y * tile_size)
	straw_tube.size = Vector2(tile_size, abs(_straw_exit_y) * tile_size)
	_transition_visuals.add_child(straw_tube)

	# Space Golden Fruits evenly down the Straw shaft (visuals only; collected on grid step)
	for i in range(gold_count):
		var fy: int = -2 - (i * 2)
		var gpos := Vector2i(mid_x, fy)
		var gfruit := instantiate_fruit_from_key("GoldenFruit")
		gfruit.position = (Vector2(gpos) * tile_size) + tile_offset
		if gfruit is Area2D:
			gfruit.monitoring = false
			gfruit.monitorable = false
		_transition_visuals.add_child(gfruit)
		_straw_fruits[gpos] = gfruit

func step_transition_head(dir: Vector2) -> void:
	var cur_grid := Vector2i((head.position - tile_offset) / tile_size)
	var next_grid := cur_grid + Vector2i(dir)
	var mid_x: int = floori(grid_width / 2.0)
	var mid_y: int = floori(grid_height / 2.0)
	var in_lane_y: bool = absi(next_grid.y - mid_y) <= 1
	var in_straw_x: bool = absi(next_grid.x - mid_x) <= 1

	match room_phase:
		RoomPhase.EXIT_SELECT:
			# 1. Right -> Drive-Thru
			if next_grid.x == grid_width and in_lane_y:
				room_phase = RoomPhase.DRIVE_THRU_IN
				head.move_timer.wait_time = CRUISE_TICK_SPEED
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				_pan_camera(Vector2(grid_width + 4.5, grid_height / 2.0) * tile_size)
				return
			# 2. Left -> Back Counter
			if next_grid.x == -1 and in_lane_y:
				room_phase = RoomPhase.BACK_COUNTER_IN
				head.move_timer.wait_time = BACKROOM_TICK_SPEED
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				_pan_camera(Vector2(-4.5, grid_height / 2.0) * tile_size)
				return
			# 3. Up -> The Straw (Instant Slingshot!)
			if next_grid.y == -1 and in_straw_x:
				room_phase = RoomPhase.STRAW_BLAST
				head.clear_input_queue()
				head.current_direction = Vector2.UP
				head.move_timer.wait_time = STRAW_BLAST_TICK_SPEED
				head.position = (Vector2(mid_x, -1) * tile_size) + tile_offset
				_pan_camera(Vector2(mid_x + 0.5, float(_straw_exit_y) * 0.5) * tile_size)
				return
			# Free movement inside cleared arena; safe bonk on closed walls
			if next_grid.x >= 0 and next_grid.x < grid_width and next_grid.y >= 0 and next_grid.y < grid_height:
				head.position = (Vector2(next_grid) * tile_size) + tile_offset

		RoomPhase.DRIVE_THRU_IN:
			if next_grid.x == grid_width - 1 and in_lane_y:
				room_phase = RoomPhase.EXIT_SELECT
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				_pan_camera(Vector2(grid_width / 2.0, grid_height / 2.0) * tile_size)
				return
			if not in_lane_y or next_grid.x < grid_width:
				return
			if next_grid.x >= grid_width + HALLWAY_STOP_OFFSET:
				head.position = (Vector2(grid_width + HALLWAY_STOP_OFFSET, next_grid.y) * tile_size) + tile_offset
				_open_drive_thru_stop()
			else:
				head.position = (Vector2(next_grid) * tile_size) + tile_offset

		RoomPhase.DRIVE_THRU_OUT:
			if not in_lane_y or next_grid.x < grid_width + HALLWAY_STOP_OFFSET:
				return
			head.position = (Vector2(next_grid) * tile_size) + tile_offset
			if next_grid.x >= grid_width + HALLWAY_EXIT_OFFSET:
				head.move_timer.stop()
				_finish_hallway_to_garden(1)

		RoomPhase.BACK_COUNTER_IN:
			if next_grid.x == 0 and in_lane_y:
				room_phase = RoomPhase.EXIT_SELECT
				head.move_timer.wait_time = CRUISE_TICK_SPEED
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				_pan_camera(Vector2(grid_width / 2.0, grid_height / 2.0) * tile_size)
				return
			if not in_lane_y or next_grid.x > -1:
				return
			if next_grid.x <= -HALLWAY_STOP_OFFSET:
				head.position = (Vector2(-HALLWAY_STOP_OFFSET, next_grid.y) * tile_size) + tile_offset
				_open_back_counter_stop()
			else:
				head.position = (Vector2(next_grid) * tile_size) + tile_offset

		RoomPhase.BACK_COUNTER_OUT:
			if not in_lane_y or next_grid.x > -HALLWAY_STOP_OFFSET:
				return
			head.position = (Vector2(next_grid) * tile_size) + tile_offset
			if next_grid.x <= -HALLWAY_EXIT_OFFSET:
				head.move_timer.stop()
				_finish_hallway_to_garden(1)

		RoomPhase.STRAW_BLAST:
			# On-rails high-speed blast straight up the Straw
			var blast_grid := Vector2i(mid_x, cur_grid.y - 1)
			head.position = (Vector2(blast_grid) * tile_size) + tile_offset
			if _straw_fruits.has(blast_grid):
				var gf: Node2D = _straw_fruits[blast_grid]
				_straw_fruits.erase(blast_grid)
				if is_instance_valid(gf):
					gf.queue_free()
				var payout: int = _get_golden_fruit_payout()
				GameManager.add_juice(payout)
				push_scaling_feed("STRAW GOLD  +$%d" % payout, Color.GOLD)
				update_hud()
			if blast_grid.y <= _straw_exit_y:
				head.move_timer.stop()
				_finish_hallway_to_garden(1)


func _pan_camera(target_world_pos: Vector2) -> void:
	var adjusted := target_world_pos + Vector2(0.0, _get_hud_vertical_shift(camera.zoom.x))
	var t := create_tween()
	t.tween_property(camera, "global_position", adjusted, 0.25).set_trans(Tween.TRANS_SINE)


func _configure_camera() -> void:
	camera.enabled = true
	camera.anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	camera.offset = Vector2.ZERO
	camera.limit_left = -10000000
	camera.limit_top = -10000000
	camera.limit_right = 10000000
	camera.limit_bottom = 10000000

func _get_hud_vertical_shift(target_zoom: float) -> float:
	# Shifts the camera slightly up so the arena centers in the space BELOW the top HUD
	return (hud_bottom_margin * 0.5) / maxf(0.1, target_zoom)

func center_camera_on_arena(instant: bool = true) -> void:
	var arena_px := Vector2(grid_width, grid_height) * float(tile_size)
	var vp := get_viewport_rect().size
	var usable_w := maxf(200.0, vp.x - (arena_padding * 2.0))
	var usable_h := maxf(200.0, vp.y - hud_bottom_margin - (arena_padding * 1.5))

	var fit_zoom := clampf(minf(usable_w / arena_px.x, usable_h / arena_px.y), min_camera_zoom, max_camera_zoom)
	var target_zoom := Vector2(fit_zoom, fit_zoom)
	var target_pos := (arena_px * 0.5) + Vector2(0.0, _get_hud_vertical_shift(fit_zoom))

	if instant:
		camera.zoom = target_zoom
		camera.global_position = target_pos
		camera.reset_smoothing()
	else:
		var t := create_tween()
		t.tween_property(camera, "zoom", target_zoom, 0.25).set_trans(Tween.TRANS_SINE)
		t.parallel().tween_property(camera, "global_position", target_pos, 0.25).set_trans(Tween.TRANS_SINE)


func _get_golden_fruit_payout() -> int:
	var gold_base: float = 4.0 + (2.0 if GameManager.has_voucher("eye_beholder") else 0.0)
	if GameManager.has_voucher("midas_touch"):
		gold_base *= 2.0
	return roundi(gold_base)


func _open_back_counter_stop() -> void:
	room_phase = RoomPhase.BACK_COUNTER_SHOP
	head.move_timer.stop()
	back_counter_overlay.open_back_counter(self)


func _on_back_counter_closed() -> void:
	if is_instance_valid(_back_bar_rect):
		_back_bar_rect.visible = false
	head.clear_input_queue()
	head.current_direction = Vector2.LEFT
	head.move_timer.wait_time = CRUISE_TICK_SPEED
	room_phase = RoomPhase.BACK_COUNTER_OUT
	head.move_timer.start()


func _open_drive_thru_stop() -> void:
	room_phase = RoomPhase.DRIVE_THRU_SHOP
	head.move_timer.stop()
	drive_thru_overlay.open_drive_thru(self)


func _on_drive_thru_closed() -> void:
	if is_instance_valid(_toll_bar_rect):
		_toll_bar_rect.visible = false
	head.clear_input_queue()
	head.current_direction = Vector2.RIGHT
	room_phase = RoomPhase.DRIVE_THRU_OUT
	head.move_timer.start()


func _finish_hallway_to_garden(garden_delta: int) -> void:
	var interest: int = GameManager.collect_interest()
	if interest > 0:
		push_scaling_feed("INTEREST  +%d L" % interest, Color.GOLD)
		await get_tree().create_timer(0.45).timeout
	GameManager.reset_for_new_garden()
	_recharge_all_abilities()
	GameManager.current_garden = maxi(1, GameManager.current_garden + garden_delta)
	SceneTransition.transition_to("res://Scenes/main.tscn", "random", true)
