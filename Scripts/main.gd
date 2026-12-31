extends Node2D
#=================================== SIGNALS ===================================
signal game_is_over(score)
#=============================== Init Grid Props ===============================
@export var tile_size: int = 32
var tile_offset: Vector2
var grid_width: int
var grid_height: int
#============================== Game State Flags ===============================
var is_game_over: bool = false
var garden_complete_is_pending: bool = false
var upgrade_menu_is_pending: bool = false
var _is_respawning: bool = false
#============================== Snake Properties ===============================
@export var initial_snake_length: int = 1
var head: CharacterBody2D
var snake_body_segments: Array[Node2D] = []
var trail_pieces: Array = []
var growth_progress: float = 0.0
#=========================== Fruit and Obstacle Spawn ==========================
var spawned_obstacles: Array = []
var next_fruit_position: Vector2
var fruit_spawn_is_pending: bool = false
var ghost_fruit_instance = null
var time_since_last_fruit: float = 0.0
var fruit_eaten_in_first_minute: bool = false
var spawned_rock_this_frame: bool = false
#================================ UI References ================================
var hud_refresh_timer: float = 0.0
@onready var banner_hud = $UI/BannerHUD
@onready var ability_hotbar: VBoxContainer = $UI/AbilityHotbar
@onready var information_panel = banner_hud.get_node("HBox/VBox/InformationPanel")
@onready var _toy_hud_slots: Array[Dictionary] = []
@onready var _toy_icon_cache: Dictionary = {} # String path -> Texture2D
@onready var _tray_slot_styles: Dictionary = {} # String key -> StyleBoxFlat
#========================== Scaling Feed/Draw Overflow =========================
@onready var scaling_feed: VBoxContainer = $UI/ScalingPanel/ScalingFeed
const MAX_FEED_LINES: int = 6
const FEED_FONT: Font = preload("res://Assets/Fonts/easvhs.ttf")
const MAX_PHYSICAL_SEGMENTS: int = 1500
const FLIP_COMBO_ICON_PATH := "res://Assets/PNGs/GambleSprites/snake_poker_chip_heads - Copy.png"
const FLIP_FRUIT_ICON_PATH := "res://Assets/PNGs/GambleSprites/snake_poker_chip_tails.png"
const FLIP_COMBO_FALLBACK_PATH := "res://Assets/PNGs/snake_poker_chip_white.png"
const FLIP_FRUIT_FALLBACK_PATH := "res://Assets/PNGs/snake_fruit_red.png"
var _feed_panel_tween: Tween = null
#=================================== Non-HUD ===================================
@onready var drive_thru_overlay = $UI/DriveThruOverlay
@onready var back_counter_overlay = $UI/BackCounterOverlay
@onready var credits_canvas = $UI/CreditsCanvas
@onready var end_of_run_screen = $UI/EndOfRunScreen
#=============================== Preload Scenes ================================
var head_scene = preload("res://Scenes/Snake/snake_head.tscn")
var body_scene = preload("res://Scenes/Snake/snake_body.tscn")
var fruit_scene = preload("res://Scenes/Fruits/fruit.tscn")
var golden_fruit_scene = preload("res://Scenes/Fruits/golden_fruit.tscn")
var rock_scene = preload("res://Scenes/rock.tscn")
var pause_scene = preload("res://Scenes/Menus/pause_menu.tscn")
var exclamation_scene = preload("res://Scenes/Snake/exclamation.tscn")
var ability_slot_scene = preload("res://Scenes/UI/ability_slot.tscn")
var ghost_fruit_scene = preload("res://Scenes/Fruits/ghost_fruit.tscn")
#=================================== Shaders ===================================
var trippy_grid_shader = preload("res://Shaders/trippy_grid.gdshader")
#================================= Custom BGs ==================================
@onready var lighthouse_pivot = $LighthousePivot
#============================== Timers and Effects =============================
@onready var combo_timer = $ComboTimer
# ========================== Camera/Zoom and Visuals ===========================
@onready var boundary_indicator = $BoundaryIndicator
@onready var background_rect = $"Background-Color-Rect" 
@onready var dividing_wall_tilemap = $DividingWallTileMap
# ----------- CAMERA SHIT -----------
@onready var camera = $Camera2D
var current_camera_quadrant: int = 0
var _cam_tween: Tween = null
var _boss_pan_started: bool = false
# ------------- ARENA PADDING --------------
@export var hud_bottom_margin: float = 128.0
@export var arena_padding: float = 96.0   
@export var min_camera_zoom: float = 0.4
@export var max_camera_zoom: float = 1.45
# ============================== Hallways ==============================
enum RoomPhase {
	PLAYING, SEVERING, EXIT_SELECT,
	DRIVE_THRU_IN, DRIVE_THRU_SHOP, DRIVE_THRU_OUT,
	BACK_COUNTER_IN, BACK_COUNTER_SHOP, BACK_COUNTER_OUT,
	BOSS_DOWN_IN, BOSS_OC_SHOP, BOSS_DOWN_OUT,
	STRAW_BLAST,
	BACKROOM_IN, BACKROOM_STOP, BACKROOM_OUT,
}
var room_phase: RoomPhase = RoomPhase.PLAYING
# -------------------- Straw --------------------
var _straw_fruits: Dictionary = {} # Vector2i grid_pos -> Node2D
var _straw_len: int = 32             # Dynamic tile length of Up Straw
var _straw_exit_y: int = -9
var _straw_target_count: int = 3
var _g0_kick_hatch: ColorRect = null
# ------- Old victory apples in case DE-ICE -------
var _victory_apples: Dictionary = {} # Vector2i grid_pos -> Node2D
var _victory_apple_grid: Vector2i = Vector2i(-1, -1)
# -------- Transition Visuals --------
var _preview_shells: Dictionary = {} # Vector2 dir -> {"bg", "border", "gate", "origin_grid"}
var _hallway_roots: Dictionary = {} # Vector2 dir -> Node2D
var _transition_visuals: Node2D = null
var _toll_bar_rect: ColorRect = null
var _back_bar_rect: ColorRect = null
var _boss_pick_overlay: CanvasLayer = null
# ------------ DOWN OC MACHINE & QUEST PICKUPS ------------
var _boss_oc_machine: ColorRect = null
var _boss_oc_label: Label = null
var _boss_oc_bar_rect: ColorRect = null
var _boss_oc_slots: Array[DrinkSlot] = []
var _quest_pickups: Dictionary = {} # Vector2i grid_pos -> {"node", "data"}
const VALVE_ICON_PATH := "res://Assets/PNGs/ValveIcon.png"
const VALVE_FALLBACK_PATH := "res://Assets/PNGs/UpgradeIcons/JuicePressIcon.png"
# ------------ QUEST POCKET & MANAGER BACKROOMS ------------
const BACKROOM_STOP_TILES: int = 10
const BACKROOM_TOTAL_TILES: int = 22
const BACKROOM_TICK_IN: float = 0.055
const BACKROOM_TICK_OUT: float = 0.035

var _quest_pocket: VBoxContainer = null
var _branch_configs: Dictionary = {} # Vector2 parent_dir -> branch geometry & visual refs
var _branch_tap_dir: Vector2 = Vector2.ZERO
var _branch_tap_timer: float = 0.0
var _branch_bonked: bool = false
var _active_backroom: Dictionary = {}
var _backroom_actions: Array[Callable] = []
# ------------- COIN FLIP --------------
var _drive_thru_coin: Sprite2D = null
var _drive_thru_coin_label: Label = null
var _drive_thru_booth: ColorRect = null
# ------------ BACK COUNTER -------------
var _back_counter_booth: ColorRect = null
var _back_counter_icon: Sprite2D = null
var _back_counter_label: Label = null
const TOY_SLOT_PX: float = 64.0
const TOY_SLOT_GAP: float = 8.0
const MYSTERY_BOX_ICON_PATH := "res://Assets/questionicon.png"
@export_group("Hallway Tuning")
@export var exit_select_tick_speed: float = 0.11
@export var right_hallway_len: int = 48
@export var left_hallway_len: int = 72
@export var straw_hallway_len: int = 24
@export var hallway_stop_divisor: float = 12.0
@export var right_tick_speed: float = 0.135
@export var left_tick_speed: float = 0.225
@export var straw_tick_speed: float = 0.035
@export var boss_hallway_len: int = 12
@export var boss_tick_speed: float = 0.16
@export var boss_elevator_pan: bool = true   # Uncheck to hold camera on old room until handoff
@export var boss_pan_start_tile: int = 2     # Tiles into the shaft before the elevator pan engages
@export var straw_gold_count: int = 3
@export var straw_gold_spacing: int = 4
# ============================= Misc Trackers/Flags ============================
var combo_freeze_time_left: float = 0.0
var garden_elapsed_time: float = 0.0
var growth_remainder: float = 0.0
var jukes_this_garden: int = 0
var manual_bites_this_garden: int = 0
var mini_streak_this_garden: int = 0
var rocks_erased_this_garden: int = 0
var severed_segments_this_garden: int = 0
# -------------- LASSO ---------------
var _auto_lasso_cooldown: float = 0.0
var wrangler_lasso_counter: int = 0
var _lasso_recharge_bites: int = 0
# --------- EAR OF CORN ----------
var is_skimming_tail: bool = false
var skim_steps_counter: int = 0
var vacuum_pulse_timer: float = 0.0
# --------- WALL WRAP/BURROW ---------
var is_submerged: bool = false
var burrowed_this_garden: bool = false
var subspace_dive_cd: int = 0
var moves_since_wall_wrap: int = 999
var moves_since_self_pass: int = 999
# -------------- CATDOG ---------------
var time_since_flip: float = 999.0
var flips_this_garden: int = 0
var catdog_flip_cooldown_bites: int = 0
var catdog_phase_steps_left: int = 0
# -------------- MIDAS --------------
var midas_buff_time_left: float = 0.0
var midas_spawn_counter: int = 0
# ================================= GARDEN END =================================
var _clear_beat_active: bool = false
var _clear_exclamation = null
var _active_exit_dirs: Array[Vector2] = []
var _spoil_input_locked: bool = false
var _locked_door_bonked: bool = false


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
	# ---Hotbar Setup (4-Slot Toy Tray)---
	_build_toy_tray_hotbar()
	if not GameManager.tray_changed.is_connected(update_ability_hotbar):
		GameManager.tray_changed.connect(update_ability_hotbar)
	_build_quest_pocket_hud()
	
	# --- CREATE SNAKE HEAD ---
	head = head_scene.instantiate()
	head.move_speed = start_speed #  Apply the calculated speed to the real head instance.
	head.main = self
	add_child(head)
	# ---POSITION SNAKE---
	if GameManager.is_garden_zero():
		var mid_x: int = floori(grid_width / 2.0)
		head.position = (Vector2(mid_x, grid_height + 2) * tile_size) + tile_offset
		head.current_direction = Vector2.UP
		head.head_area.monitoring = false
		room_phase = RoomPhase.SEVERING
		# Little bottom entry chute that slams shut once you're kicked in
		_g0_kick_hatch = ColorRect.new()
		_g0_kick_hatch.color = Color(1.0, 0.45, 0.25, 0.65)
		_g0_kick_hatch.position = Vector2(float(mid_x - 1) * tile_size, float(grid_height - 1) * tile_size)
		_g0_kick_hatch.size = Vector2(3.0 * tile_size, float(tile_size))
		_g0_kick_hatch.z_index = -1
		add_child(_g0_kick_hatch)
	else:
		var start_quadrant_center = Vector2(4, 2)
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
		# RunInfoOverylay
	information_panel.info_pressed.connect(func(): $UI/RunInfoOverlay.open_overlay(self))
	information_panel.settings_pressed.connect(toggle_pause)
	information_panel.reset_clear_visuals()
	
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
	drive_thru_overlay.drive_thru_closed.connect(_on_drive_thru_closed)
	back_counter_overlay.back_counter_closed.connect(_on_back_counter_closed)
	# ---OBSTACLE SETUP---
	setup_initial_obstacles()
	# ---SPAWN INITIAL FRUITS---
	garden_elapsed_time = 0.0
	if not GameManager.is_garden_zero():
		var pending_positions: Array = []
		for i in range(get_effective_max_fruits()):
			var pos := calculate_safe_spawn_position(pending_positions)
			spawn_fruit(pos)
			pending_positions.append(pos)
		update_fruit_prediction(pending_positions)
	time_since_last_fruit = 0.0
	# ---Timer Signals---
	combo_timer.timeout.connect(_on_combo_timer_timeout)
	if not GameManager.toy_evolved.is_connected(_on_toy_evolved):
		GameManager.toy_evolved.connect(_on_toy_evolved)
	# --- post-Init ---
	update_hud()
	apply_persistent_upgrades() # Removed head_timer.start() here
	apply_cosmetic_upgrades()

	
func _process(delta):
	spawned_rock_this_frame = false
	# ---Hard Pause Check---
	if get_tree().paused or is_game_over:
		return
	
	if _branch_tap_timer > 0.0:
		_branch_tap_timer = maxf(0.0, _branch_tap_timer - delta)
		if _branch_tap_timer <= 0.0:
			_branch_tap_dir = Vector2.ZERO
	
	# ---------------Passive Growth Check-----------
	if room_phase == RoomPhase.PLAYING and not head.move_timer.is_stopped():
		time_since_flip += delta
		if is_skimming_tail and not combo_timer.is_stopped():
			GameManager.add_badge_progress(&"ear_of_corn", delta, 1)
		if _auto_lasso_cooldown > 0.0:
			_auto_lasso_cooldown = maxf(0.0, _auto_lasso_cooldown - delta)

		var sauce_oc: int = GameManager.get_drink_oc_level(&"spaghetti_sauce")
		var lasso_data = GameManager.ability_charges.get("Lasso Larry")
		if sauce_oc >= 1 \
				and _auto_lasso_cooldown <= 0.0 \
				and lasso_data != null \
				and not combo_timer.is_stopped() and not combo_timer.paused \
				and GameManager.current_combo > 0 and combo_timer.time_left <= 0.12 \
				and not garden_complete_is_pending \
				and get_live_fruit_count() > 0:
			if lasso_data.current > 0:
				lasso_data.current -= 1
				_lasso_recharge_bites = 0
				_auto_lasso_cooldown = 0.25
				push_scaling_feed("AUTO-LASSO!", Color.CYAN)
				perform_lasso_larry(true)
			elif sauce_oc >= 2 and GameManager.consume_armor():
				_auto_lasso_cooldown = 0.25
				push_scaling_feed("ARMOR LASSO SAVE! (%d LEFT)" % GameManager.current_armor, Color.SKY_BLUE)
				perform_lasso_larry(true)

		# THE RUSH: 60s Boss Clock
		if GameManager.active_boss_rule == "rush":
			GameManager.boss_time_remaining = maxf(0.0, GameManager.boss_time_remaining - delta)
			if GameManager.boss_time_remaining <= 0.0:
				push_scaling_feed("TIME UP — THE RUSH!", Color.CRIMSON)
				game_over()
		growth_progress += GameManager.passive_gps * delta
		if growth_progress >= 1.0:
			var segments_to_grow = floori(growth_progress)
			growth_progress -= segments_to_grow
			grow_snake(segments_to_grow)
			check_for_garden_completion()
		
		if midas_buff_time_left > 0.0:
			midas_buff_time_left = maxf(0.0, midas_buff_time_left - delta)

		if combo_freeze_time_left > 0.0:
			combo_freeze_time_left = maxf(0.0, combo_freeze_time_left - delta)
			if combo_freeze_time_left <= 0.0:
				combo_timer.paused = false
		
		GameManager.run_time += delta
		garden_elapsed_time += delta
		time_since_last_fruit += delta

		hud_refresh_timer += delta
		if hud_refresh_timer >= 0.066:
			hud_refresh_timer = 0.0
			update_hud()

	_update_smooth_hud_widgets(delta)
	_update_hallway_camera(delta)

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
		tween.parallel().tween_property(ability_hotbar, "modulate:a", 1.0, 0.2)
		if is_instance_valid(_quest_pocket):
			tween.parallel().tween_property(_quest_pocket, "modulate:a", 1.0, 0.2)
	elif event.is_action_released("show_hud"):
		var tween = create_tween()
		tween.tween_property($UI/BannerHUD, "modulate:a", 0.1, 1.0)
		tween.parallel().tween_property($UI/ScalingPanel, "modulate:a", 0.1, 1.0)
		tween.parallel().tween_property(ability_hotbar, "modulate:a", 0.1, 1.0)
		if is_instance_valid(_quest_pocket):
			tween.parallel().tween_property(_quest_pocket, "modulate:a", 0.1, 1.0)
	
	if room_phase in [RoomPhase.DRIVE_THRU_OUT, RoomPhase.BACK_COUNTER_OUT, RoomPhase.STRAW_BLAST]:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_W or event.keycode == KEY_UP:
				_branch_tap_dir = Vector2.UP
				_branch_tap_timer = 0.28
			elif event.keycode == KEY_S or event.keycode == KEY_DOWN:
				_branch_tap_dir = Vector2.DOWN
				_branch_tap_timer = 0.28
			elif event.keycode == KEY_A or event.keycode == KEY_LEFT:
				_branch_tap_dir = Vector2.LEFT
				_branch_tap_timer = 0.28
			elif event.keycode == KEY_D or event.keycode == KEY_RIGHT:
				_branch_tap_dir = Vector2.RIGHT
				_branch_tap_timer = 0.28

	if room_phase == RoomPhase.BACKROOM_STOP and not _spoil_input_locked:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_1 and _backroom_actions.size() >= 1:
				get_viewport().set_input_as_handled()
				_backroom_actions[0].call()
				return
			elif event.keycode == KEY_2 and _backroom_actions.size() >= 2:
				get_viewport().set_input_as_handled()
				_backroom_actions[1].call()
				return
			elif (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER) and _backroom_actions.size() == 1:
				get_viewport().set_input_as_handled()
				_backroom_actions[0].call()
				return
	
	if room_phase == RoomPhase.BOSS_OC_SHOP and not _spoil_input_locked:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode >= KEY_1 and event.keycode <= KEY_9:
				var pick_idx: int = event.keycode - KEY_1
				if pick_idx < _boss_oc_slots.size():
					get_viewport().set_input_as_handled()
					_on_boss_oc_slot_chosen(_boss_oc_slots[pick_idx])
					return
			elif (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER) and _boss_oc_slots.size() == 1:
				get_viewport().set_input_as_handled()
				_on_boss_oc_slot_chosen(_boss_oc_slots[0])
				return
	
	if not _is_gameplay_active():
		return

	for i in range(10):
		if event.is_action_pressed("activate_slot_" + str(i + 1)):
			_on_ability_slot_activated(i)
	
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		var idx: int = GameManager.equipped_abilities.find("Lasso Larry")
		if idx != -1:
			_on_ability_slot_activated(idx)
	
	if event is InputEventKey and event.pressed and event.keycode == KEY_TAB and not is_game_over:
		#$UI/RunInfoOverlay.open_overlay(self)
		pass
	
	
##Tenderizer, Burrow, Phase Shift Auto-Activate (move down list for active)
func _on_ability_slot_activated(slot_index: int):
	if not _is_gameplay_active() or room_phase != RoomPhase.PLAYING:
		return
	if slot_index >= GameManager.equipped_abilities.size():
		return
	var ability_key: String = GameManager.equipped_abilities[slot_index]
	var ability_data = GameManager.ability_charges.get(ability_key)
	if ability_data and ability_data.current > 0:
		if ability_key == "Lasso Larry":
			ability_data.current -= 1
			_lasso_recharge_bites = 0
			perform_lasso_larry(false)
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

func setup_initial_obstacles(extra_unsafe: Array = []) -> void:
	spawned_obstacles.clear()
	var rock_count: int = GameManager.get_garden_rock_count(GameManager.current_garden)
	for i in range(rock_count):
		spawn_rock(extra_unsafe)

func spawn_rock(extra_unsafe: Array = []) -> void:
	var safe_position = _calculate_safe_rock_position(extra_unsafe)
	if safe_position == Vector2(-100, -100):
		return
	var rock = rock_scene.instantiate()
	var gray_value = randf_range(0.4, 0.7)
	rock.get_node("FillSprite").modulate = Color(gray_value, gray_value, gray_value)
	rock.position = safe_position
	spawned_obstacles.append(rock)
	add_child(rock)

func _count_open_neighbors(gp: Vector2i, rock_coords: Dictionary) -> int:
	var open := 0
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var n := gp + dir
		if n.x >= 0 and n.x < grid_width and n.y >= 0 and n.y < grid_height and not rock_coords.has(n):
			open += 1
	return open

func _calculate_safe_rock_position(extra_unsafe: Array = []) -> Vector2:
	var blocked: Dictionary = {}
	var rock_coords: Dictionary = {}

	# Keep a 1-tile safety cushion around the head + body, fruits, and extra_unsafe
	var head_grid := Vector2i((head.global_position - tile_offset) / tile_size)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			blocked[head_grid + Vector2i(dx, dy)] = true
	for segment in snake_body_segments:
		blocked[Vector2i((segment.global_position - tile_offset) / tile_size)] = true
	for fruit in get_tree().get_nodes_in_group("fruits"):
		blocked[Vector2i((fruit.position - tile_offset) / tile_size)] = true
	for pos in extra_unsafe:
		blocked[Vector2i((pos - tile_offset) / tile_size)] = true
	for obstacle in spawned_obstacles:
		if is_instance_valid(obstacle):
			var rp := Vector2i((obstacle.position - tile_offset) / tile_size)
			blocked[rp] = true
			rock_coords[rp] = true

	# Pass 1 (Strict): Interior only + no 8-way adjacent rocks -> zero pockets or dead ends
	var strict_candidates: Array[Vector2i] = []
	for x in range(1, grid_width - 1):
		for y in range(1, grid_height - 1):
			var gp := Vector2i(x, y)
			if blocked.has(gp):
				continue
			var touches_rock := false
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					if rock_coords.has(gp + Vector2i(dx, dy)):
						touches_rock = true
						break
				if touches_rock:
					break
			if not touches_rock:
				strict_candidates.append(gp)

	if not strict_candidates.is_empty():
		return (Vector2(strict_candidates.pick_random()) * tile_size) + tile_offset

	# Pass 2 (Fallback for extreme late-game Rockslide): allow closer rocks only if no neighbor drops below 2 exits
	var relaxed_candidates: Array[Vector2i] = []
	for x in range(1, grid_width - 1):
		for y in range(1, grid_height - 1):
			var gp := Vector2i(x, y)
			if blocked.has(gp):
				continue
			var creates_dead_end := false
			rock_coords[gp] = true
			for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := gp + dir
				if not rock_coords.has(n) and _count_open_neighbors(n, rock_coords) < 2:
					creates_dead_end = true
					break
			rock_coords.erase(gp)
			if not creates_dead_end:
				relaxed_candidates.append(gp)

	if not relaxed_candidates.is_empty():
		return (Vector2(relaxed_candidates.pick_random()) * tile_size) + tile_offset

	return Vector2(-100, -100)


func update_combo_meter(_is_golden: bool = false) -> void:
	GameManager.current_combo = mini(GameManager.get_combo_cap(), GameManager.current_combo + GameManager.get_combo_step())
	if GameManager.current_combo > GameManager.highest_combo_this_garden:
		GameManager.highest_combo_this_garden = GameManager.current_combo
	combo_timer.start(GameManager.get_combo_window())



func freeze_combo_timer(duration: float) -> void:
	if duration <= 0.0:
		return
	combo_freeze_time_left = maxf(combo_freeze_time_left, duration)
	if not combo_timer.is_stopped():
		combo_timer.paused = true


func _build_toy_tray_hotbar() -> void:
	for child in ability_hotbar.get_children():
		child.queue_free()
	_toy_hud_slots.clear()

	ability_hotbar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ability_hotbar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ability_hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_hotbar.offset_left = 64.0
	ability_hotbar.offset_right = 64.0 + TOY_SLOT_PX

	if ability_hotbar is BoxContainer:
		ability_hotbar.alignment = BoxContainer.ALIGNMENT_END
		ability_hotbar.add_theme_constant_override("separation", int(TOY_SLOT_GAP))

	_tray_slot_styles = {
		"empty": _make_spoil_box(Color(0.08, 0.08, 0.12, 0.55), Color(0.28, 0.31, 0.40, 0.55), 2, 4, 4),
		"oc0":   _make_spoil_box(Color("#1b1d26"), Color("#8e98ad"), 2, 4, 4),
		"oc1":   _make_spoil_box(Color("#2d2415"), Color.GOLD, 2, 4, 4),
	}

	_sync_toy_hud_slots(GameManager.tray.size())

func _sync_toy_hud_slots(needed: int) -> void:
	while _toy_hud_slots.size() < needed:
		var slot_panel := PanelContainer.new()
		slot_panel.custom_minimum_size = Vector2(TOY_SLOT_PX, TOY_SLOT_PX)
		slot_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		slot_panel.add_theme_stylebox_override("panel", _tray_slot_styles["empty"])
		ability_hotbar.add_child(slot_panel)
		# Move to top of VBox so slot 0 stays pinned at the bottom above G-# and new Toys climb upward
		ability_hotbar.move_child(slot_panel, 0)

		var holder := Control.new()
		holder.custom_minimum_size = Vector2(46, 46)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_panel.add_child(holder)

		var icon := TextureRect.new()
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(icon)

		var tier_lbl := Label.new()
		tier_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		tier_lbl.offset_left = -36.0
		tier_lbl.offset_top = -15.0
		tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tier_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		tier_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tier_lbl.add_theme_font_override("font", FEED_FONT)
		tier_lbl.add_theme_font_size_override("font_size", 11)
		tier_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		tier_lbl.add_theme_constant_override("outline_size", 3)
		holder.add_child(tier_lbl)

		var cd_lbl := Label.new()
		cd_lbl.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		cd_lbl.offset_right = 44.0
		cd_lbl.offset_bottom = 15.0
		cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd_lbl.add_theme_font_override("font", FEED_FONT)
		cd_lbl.add_theme_font_size_override("font_size", 11)
		cd_lbl.add_theme_color_override("font_color", Color.CYAN)
		cd_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		cd_lbl.add_theme_constant_override("outline_size", 3)
		holder.add_child(cd_lbl)

		_toy_hud_slots.append({
			"panel": slot_panel,
			"icon": icon,
			"tier": tier_lbl,
			"cd": cd_lbl,
			"last_style": "empty",
			"last_icon": "",
		})

	var bottom_pad: float = hud_bottom_margin + 48.0
	var visible_count: int = maxi(0, needed)
	var total_h: float = 0.0 if visible_count == 0 else (TOY_SLOT_PX * visible_count) + (TOY_SLOT_GAP * (visible_count - 1))
	ability_hotbar.offset_bottom = -bottom_pad
	ability_hotbar.offset_top = -(bottom_pad + total_h)


func update_ability_hotbar() -> void:
	_sync_toy_hud_slots(GameManager.tray.size())

	for i in range(_toy_hud_slots.size()):
		var ui: Dictionary = _toy_hud_slots[i]
		var panel: PanelContainer = ui.panel
		var icon: TextureRect = ui.icon
		var tier_lbl: Label = ui.tier
		var cd_lbl: Label = ui.cd

		if i >= GameManager.tray.size() or GameManager.tray[i] == null or GameManager.tray[i].data == null:
			panel.visible = false
			continue

		panel.visible = true
		var slot: DrinkSlot = GameManager.tray[i]
		var data: DrinkData = slot.data

		var is_oc: bool = slot.oc_level >= 1
		var style_key: String = "oc1" if is_oc else "oc0"
		if ui.last_style != style_key:
			panel.add_theme_stylebox_override("panel", _tray_slot_styles[style_key])
			ui.last_style = style_key

		if ui.last_icon != data.icon_path:
			ui.last_icon = data.icon_path
			if data.icon_path != "" and ResourceLoader.exists(data.icon_path):
				if not _toy_icon_cache.has(data.icon_path):
					_toy_icon_cache[data.icon_path] = load(data.icon_path)
				icon.texture = _toy_icon_cache[data.icon_path]
			else:
				icon.texture = null

		if is_oc:
			tier_lbl.text = "OC"
			tier_lbl.add_theme_color_override("font_color", Color.GOLD)
		else:
			tier_lbl.text = ""

		var icon_alpha: float = 1.0
		var cd_text: String = ""
		if data.id == &"spaghetti_sauce":
			var ld = GameManager.ability_charges.get("Lasso Larry")
			if ld == null or ld.current <= 0:
				icon_alpha = 0.30
				var req: int = 5 if is_oc else 10
				cd_text = "%d/%d" % [_lasso_recharge_bites, req]
			elif ld.total > 1:
				cd_text = "x%d" % ld.current
		elif data.id == &"waffle" and GameManager.has_subspace_dive() and subspace_dive_cd > 0:
			icon_alpha = 0.45
			cd_text = "%d" % subspace_dive_cd

		icon.modulate = Color(1.0, 1.0, 1.0, icon_alpha)
		cd_lbl.text = cd_text
		var active_desc: String = data.oc_descs[0] if (is_oc and not data.oc_descs.is_empty()) else data.base_desc
		panel.tooltip_text = "%s (%s)\n%s" % [data.display_name, GameManager.get_slot_badge_text(slot), active_desc]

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

		if is_instance_valid(_clear_exclamation):
			_clear_exclamation.queue_free()
		var exclamation = exclamation_scene.instantiate()
		exclamation.global_position = head.global_position
		add_child(exclamation)
		_clear_exclamation = exclamation
		
		room_phase = RoomPhase.SEVERING
		call_deferred("_start_end_of_garden_sequence")



func show_ghost_fruit():
	pass







func update_boundary_visuals(immediate: bool = false) -> void:
	$BoundaryIndicator.visible = true
	var world_size_pixels := Vector2(grid_width * tile_size, grid_height * tile_size)
	if immediate:
		boundary_indicator.size = world_size_pixels
		background_rect.size = world_size_pixels
	else:
		boundary_indicator.set_deferred("size", world_size_pixels)
		background_rect.set_deferred("size", world_size_pixels)
	boundary_indicator.position = Vector2.ZERO
	background_rect.position = Vector2.ZERO
	

	

func get_equipped_abilities() -> Array:
	var equipped = []
	for ability_key in GameManager.equipped_abilities:
		var charge_data = GameManager.ability_charges.get(ability_key, {"current": 0})
		equipped.append({ability_key: charge_data.current})
	return equipped


func update_fruit_prediction(additional_unsafe_positions: Array = []):
	next_fruit_position = calculate_safe_spawn_position(additional_unsafe_positions)
	show_ghost_fruit()

func _on_quit_to_menu_pressed():
	get_tree().paused = false
	GameManager.reset_run_state()
	SceneTransition.transition_to("res://Scenes/Menus/main_menu.tscn", "drip")

func on_snake_head_moved(head_previous_position: Vector2):
	var target_position = head_previous_position
	for segment in snake_body_segments:
		var old_position = segment.global_position
		segment.global_position = target_position
		target_position = old_position

	moves_since_wall_wrap += 1
	moves_since_self_pass += 1

	_update_snake_visuals()
	_check_head_fruit_pickup()
	if garden_complete_is_pending or room_phase != RoomPhase.PLAYING:
		return
	if fruit_spawn_is_pending:
		_respawn_missing_fruits()
	check_forked_tongue()
	_update_tail_skim()


func _check_head_fruit_pickup() -> bool:
	if room_phase != RoomPhase.PLAYING or is_game_over or garden_complete_is_pending or not is_instance_valid(head):
		return false
	var head_grid := Vector2i((head.global_position - tile_offset) / tile_size)
	var reach: int = GameManager.get_effective_pickup_reach()
	var ate_any := false
	for f in get_tree().get_nodes_in_group("fruits"):
		if is_instance_valid(f) and not f.is_queued_for_deletion():
			var fg := Vector2i((f.position - tile_offset) / tile_size)
			if maxi(absi(fg.x - head_grid.x), absi(fg.y - head_grid.y)) <= reach:
				on_snake_ate_food(f, false, false)
				ate_any = true
				if garden_complete_is_pending or is_game_over:
					break
	return ate_any



func _update_tail_skim() -> void:
	var corn_oc: int = GameManager.get_drink_oc_level(&"ear_of_corn")
	if room_phase != RoomPhase.PLAYING or corn_oc < 1 or snake_body_segments.size() < 3:
		if is_skimming_tail:
			is_skimming_tail = false
			if combo_freeze_time_left <= 0.0:
				combo_timer.paused = false
		return

	var hg := Vector2i((head.global_position - tile_offset) / tile_size)
	var touching := false
	# Start at index 2 so your own neck behind your head never false-triggers
	for i in range(2, snake_body_segments.size()):
		if not is_segment_solid(i):
			continue
		var sg := Vector2i((snake_body_segments[i].global_position - tile_offset) / tile_size)
		if absi(hg.x - sg.x) + absi(hg.y - sg.y) == 1:
			touching = true
			break

	is_skimming_tail = touching
	if not combo_timer.is_stopped():
		combo_timer.paused = is_skimming_tail or (combo_freeze_time_left > 0.0)

	if not is_skimming_tail:
		return

	# OC2: Shed 1 tail segment every 3 skimmed tiles + 3x3 reach
	if corn_oc >= 2:
		skim_steps_counter += 1
		if skim_steps_counter % 3 == 0 and not snake_body_segments.is_empty():
			destroy_body_segment(snake_body_segments.back())
			GameManager.raw_tail_length = int(round(float(snake_body_segments.size()) * GameManager.get_oj_divisor()))
			GameManager.add_badge_progress(&"ear_of_corn", 1.0, 2)
		for f in get_tree().get_nodes_in_group("fruits"):
			if is_instance_valid(f) and not f.is_queued_for_deletion():
				var fg := Vector2i((f.position - tile_offset) / tile_size)
				if maxi(absi(fg.x - hg.x), absi(fg.y - hg.y)) <= 1:
					on_snake_ate_food(f, false, false)

	# OC3: Skim sparks magnetically pull fruits within 8 tiles 1 step closer
		for f in get_tree().get_nodes_in_group("fruits"):
			if is_instance_valid(f) and not f.is_queued_for_deletion():
				var fg := Vector2i((f.position - tile_offset) / tile_size)
				if maxi(absi(fg.x - hg.x), absi(fg.y - hg.y)) <= 8:
					var step := Vector2i(signi(hg.x - fg.x), signi(hg.y - fg.y))
					var target_g := fg + (Vector2i(step.x, 0) if absi(hg.x - fg.x) >= absi(hg.y - fg.y) else Vector2i(0, step.y))
					f.position = (Vector2(target_g) * tile_size) + tile_offset
					if target_g == hg:
						on_snake_ate_food(f, false, false)



func spawn_fruit(spawn_position: Vector2, force_golden: bool = false, gold_chance_mult: float = 1.0) -> void:
	var is_gold: bool = force_golden or (randf() < GameManager.get_golden_fruit_chance() * gold_chance_mult)
	var fruit: Node2D = golden_fruit_scene.instantiate() if is_gold else fruit_scene.instantiate()
	fruit.set_meta("is_golden_fruit", is_gold)
	fruit.add_to_group("fruits")
	fruit.position = spawn_position
	apply_fruit_pickup_area(fruit)
	fruit.set_meta("spawn_time", GameManager.run_time)
	add_child(fruit)

func instantiate_fruit_from_key(key: String) -> Node2D:
	match key:
		"GoldenFruit": return preload("res://Scenes/Fruits/golden_fruit.tscn").instantiate()
		_: return fruit_scene.instantiate()

func destroy_obstacle(obstacle_node, from_armor_smash: bool = false):
	if not is_instance_valid(obstacle_node) or not (obstacle_node in spawned_obstacles):
		return

	var queue: Array = [obstacle_node]
	var destroyed_count: int = 0
	spawned_obstacles.erase(obstacle_node)

	while not queue.is_empty():
		var rock = queue.pop_front()
		if not is_instance_valid(rock):
			continue
		destroyed_count += 1
		GameManager.rocks_destroyed_this_run += 1

		if rock is Area2D:
			rock.set_deferred("monitoring", false)
			rock.set_deferred("monitorable", false)

		var tween := create_tween()
		tween.tween_property(rock, "scale", Vector2.ZERO, 0.2)
		tween.tween_callback(rock.queue_free)
	
	if destroyed_count > 0 and room_phase == RoomPhase.PLAYING:
		if GameManager.check_barry_key_progress():
			push_scaling_feed("A HEAVY KEY CLANGED LOOSE IN THE RUBBLE...", Color("#d39cff"))


	if from_armor_smash and destroyed_count > 0 and room_phase == RoomPhase.PLAYING:
		GameManager.add_badge_progress(&"frozen_oj", float(destroyed_count), 1)
		var oj_oc: int = GameManager.get_drink_oc_level(&"frozen_oj")
		if oj_oc >= 2:
			var steps: int = 2
			award_combo_steps(steps, false, true)
			GameManager.add_badge_progress(&"frozen_oj", float(destroyed_count), 2)
			push_scaling_feed("CONCENTRATE SMASH! +%d COMBO" % steps, Color.GOLD)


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


	var compressed_physical: int = segments_to_add



	var physical_cap := mini(grid_width * grid_height, GameManager.get_max_physical_segments())
	var physical_room := maxi(0, physical_cap - snake_body_segments.size())
	var physical_to_add := mini(compressed_physical, physical_room)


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


func _transition_to_shop():
	var garden_id = GameManager.current_garden
	if garden_id >= GameManager.CAMPAIGN_LENGTH:
		SceneTransition.transition_to("res://Scenes/Menus/main_menu.tscn")
		return

	await SceneTransition.play_cover_animation("drip")
	await get_tree().process_frame
	$UI/GardenCompleteScreen.visible = false

	await SceneTransition.uncover_screen("drip")




func _on_garden_complete_continue_pressed():
	# This is called by the results screen button.
	pass # The master sequence is already waiting for the signal.

func _on_toy_evolved(slot: DrinkSlot) -> void:
	play_screen_flash(Color.GOLD)
	push_scaling_feed("★ %s OVERCLOCKED! ★" % slot.data.display_name.to_upper(), Color.GOLD)
	update_hud()


func _on_badge_progressed(slot: DrinkSlot, current: float, target: float) -> void:
	push_scaling_feed("%s BADGE: %d / %d" % [slot.data.display_name.to_upper(), floori(current), roundi(target)], Color("#d39cff"))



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

func _on_combo_timer_timeout() -> void:
	if room_phase != RoomPhase.PLAYING or is_game_over or garden_complete_is_pending:
		return
	call_deferred("_resolve_combo_timeout")



func _resolve_combo_timeout() -> void:
	if room_phase != RoomPhase.PLAYING or is_game_over or garden_complete_is_pending:
		return
	# If head.move_timer ticked on this same frame and ate a fruit, combo_timer is already running again
	if not combo_timer.is_stopped():
		return
	# Final safety check if head is already sitting on a fruit tile
	if _check_head_fruit_pickup():
		return
	play_screen_flash(Color.CRIMSON)
	push_scaling_feed("CRANKED OUT! COMBO DROPPED!", Color.CRIMSON)
	game_over()



func award_combo_steps(steps: int, add_tail: bool, refresh_timer: bool = true) -> void:
	if room_phase != RoomPhase.PLAYING or is_game_over:
		return

	if GameManager.is_garden_zero():
		GameManager.garden_score += 1
		update_progression()
		return

	GameManager.current_combo += steps
	if GameManager.current_combo > GameManager.highest_combo_this_garden:
		GameManager.highest_combo_this_garden = GameManager.current_combo

	if add_tail:
		var raw: int = GameManager.get_raw_growth_per_bite(GameManager.current_garden)
		GameManager.raw_tail_length += raw
		var compressed: float = (float(raw) / GameManager.get_oj_divisor()) + growth_remainder
		var phys_add: int = floori(compressed)
		growth_remainder = compressed - float(phys_add)
		if phys_add > 0:
			call_deferred("grow_snake", phys_add)

	if refresh_timer:
		combo_timer.start(GameManager.get_combo_window())

	update_progression()

func on_snake_ate_food(fruit, is_lasso_grab: bool = false, from_bonus_effect: bool = false, force_no_tail: bool = false) -> void:
	if not is_instance_valid(fruit) or fruit.is_queued_for_deletion() or fruit.get_meta("_eaten", false):
		return
	fruit.set_meta("_eaten", true)

	if combo_timer.paused and combo_freeze_time_left <= 0.0:
		combo_timer.paused = false

	var fruit_pos: Vector2 = fruit.position
	var is_mini: bool = fruit.has_meta("is_mini_fruit")
	var add_tail: bool = (not force_no_tail) and (not from_bonus_effect) and (not is_mini)

	# Hot Sauce (check timer BEFORE award_combo_steps resets the timer!)
	var hs_oc: int = GameManager.get_drink_oc_level(&"hot_sauce")
	var triggered_speed_bite: bool = (
		hs_oc >= 1 and not from_bonus_effect
		and not combo_timer.is_stopped()
		and combo_timer.time_left >= GameManager.get_combo_window() * 0.70
	)
	
	var is_golden: bool = (fruit is GoldenFruit) or bool(fruit.get_meta("is_golden_fruit", false))
	if is_golden:
		GameManager.golden_fruits_eaten_this_run += 1
		GameManager.golden_fruits_eaten_this_garden += 1
		GameManager.add_armor(1)
		information_panel.play_armor_gain_pop(1)
	
	# Award the bite itself
	award_combo_steps(1, add_tail, true)
	GameManager.fruits_eaten_this_run += 1
	GameManager.fruits_eaten_this_garden += 1

	# Hot Sauce payoff + badge ticks
	if triggered_speed_bite:
		award_combo_steps(1, false, false)
		GameManager.add_badge_progress(&"hot_sauce", 1.0, 1)
		if hs_oc >= 2:
			for _s in range(mini(2, snake_body_segments.size())):
				destroy_body_segment(snake_body_segments.back())
			GameManager.raw_tail_length = int(round(float(snake_body_segments.size()) * GameManager.get_oj_divisor()))
			GameManager.add_badge_progress(&"hot_sauce", 1.0, 2)
			
			GameManager.speed_bites_for_armor += 1
			if GameManager.speed_bites_for_armor % 4 == 0:
				GameManager.add_armor(1)
				push_scaling_feed("AFTERBURNER! +1 ARMOR", Color.ORANGE)
				information_panel.play_armor_gain_pop(1)
		else:
			push_scaling_feed("SPEED-BITE! +1 COMBO", Color.ORANGE)


	# Waffle & Tail Feather bite badge tracking
	if moves_since_wall_wrap <= 2:
		GameManager.add_badge_progress(&"waffle", 1.0, 1)
	if time_since_flip <= 1.5:
		GameManager.add_badge_progress(&"hot_dog", 1.0, 1)
	
	if not from_bonus_effect and moves_since_wall_wrap <= 3:
		moves_since_wall_wrap = 999
		if GameManager.record_wall_wrap_bite():
			push_scaling_feed("SOMETHING CLATTERED BY THE DRIVE-THRU...", Color("#6ce5ff"))

	if not from_bonus_effect and moves_since_self_pass <= 3:
		moves_since_self_pass = 999
		if GameManager.record_self_pass_bite():
			push_scaling_feed("A SHIMMERING KEY FELL FROM THE STRAW...", Color("#ffd166"))

	# Manual / non-bonus bite triggers
	if not from_bonus_effect:
		if is_submerged:
			is_submerged = false
			subspace_dive_cd = 2
			clear_rock_at_pos(head.global_position)
			catdog_phase_steps_left = maxi(catdog_phase_steps_left, 2)
			GameManager.add_badge_progress(&"waffle", 1.0, 2)
			play_screen_flash(Color.CYAN)
			push_scaling_feed("SUBSPACE BREACH!", Color.CYAN)
			_update_snake_visuals()
		elif subspace_dive_cd > 0:
			subspace_dive_cd -= 1
			if subspace_dive_cd == 0 and GameManager.has_subspace_dive():
				push_scaling_feed("SUBSPACE DIVE READY!", Color.DEEP_SKY_BLUE)

		if not is_mini:
			manual_bites_this_garden += 1
			# Popcorn Multiball (Base: 5th, OC1: 3rd, OC2: 2nd + Double Max Fruits)
			var pop_oc: int = GameManager.get_drink_oc_level(&"popcorn")
			if pop_oc >= 1:
				var cadence: int = 3 if pop_oc >= 2 else 5
				if manual_bites_this_garden % cadence == 0:
					_spawn_multiball_minis(fruit_pos, 2)

		GameManager.unbroken_bites_this_garden += 1

		# Spaghetti Sauce Lasso recharge (Base: 1 chg / 10 bites; OC: 3 chg / 5 bites)
		var sauce_oc: int = GameManager.get_drink_oc_level(&"spaghetti_sauce")
		if sauce_oc >= 1 and not is_lasso_grab and GameManager.ability_charges.has("Lasso Larry"):
			var ld = GameManager.ability_charges["Lasso Larry"]
			if ld.current < ld.total:
				_lasso_recharge_bites += 1
				var req: int = 5 if sauce_oc >= 2 else 10
				if _lasso_recharge_bites >= req:
					ld.current = mini(ld.total, ld.current + 1)
					_lasso_recharge_bites = 0
					push_scaling_feed("LASSO CHARGED (%d/%d)!" % [ld.current, ld.total], Color.CYAN)


		# Cherry Pie Cross/Rook/Queen
		if GameManager.get_drink_oc_level(&"cherry_pie") >= 1:
			_trigger_rook_cross(fruit_pos)

	time_since_last_fruit = 0.0
	cleanup_and_respawn_fruit(fruit, false)
	update_hud()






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
		
		_queue_fruit_respawn()
	else:
		# Otherwise, just delete the one fruit that was eaten.
		if is_instance_valid(eaten_fruit.active_tween): 
			eaten_fruit.active_tween.kill()
		eaten_fruit.remove_from_group("fruits")
		eaten_fruit.queue_free()
		# Set the flag to respawn just one fruit.
		if not GameManager.is_garden_zero():
			_queue_fruit_respawn()
		if eaten_fruit is Area2D:
			eaten_fruit.set_deferred("monitoring", false)
			eaten_fruit.set_deferred("monitorable", false)



func calculate_safe_spawn_position(additional_unsafe_world_positions: Array = []) -> Vector2:
	# --- Step 1: Build a set of ALL occupied grid coordinates ---
	var occupied_coords = {}
	
	# Add the snake's head and body
	var head_grid_pos = Vector2i((head.global_position - tile_offset) / tile_size)
	var pickup_buffer = GameManager.get_effective_pickup_reach()
	for dx in range(-pickup_buffer, pickup_buffer + 1):
		for dy in range(-pickup_buffer, pickup_buffer + 1):
			occupied_coords[head_grid_pos + Vector2i(dx, dy)] = true
	
	occupied_coords[head_grid_pos] = true
	for segment in snake_body_segments:
		var seg_grid_pos = Vector2i((segment.global_position - tile_offset) / tile_size)
		occupied_coords[seg_grid_pos] = true

	# Add all obstacles and existing fruits
	var rock_coords := {}
	for obstacle in spawned_obstacles:
		if is_instance_valid(obstacle):
			var rp := Vector2i((obstacle.position - tile_offset) / tile_size)
			occupied_coords[rp] = true
			rock_coords[rp] = true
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
			if attempts < 1500 and _count_open_neighbors(candidate_grid_pos, rock_coords) < 2:
				continue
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
	play_screen_flash(Color.CRIMSON)
	var summary: Dictionary = SaveManager.record_end_of_run(
		false,
		final_score,
		0,
		GameManager.upgrades_purchased_this_run
	)
	game_is_over.emit(final_score)

	# Quick hit-stop beat so you catch the crimson flash before the spiral swallows the board
	await get_tree().create_timer(0.12, false).timeout
	if not is_instance_valid(self):
		return

	await SceneTransition.play_cover_animation("spiral")
	if not is_instance_valid(self):
		return

	end_of_run_screen.show_results(summary)
	await get_tree().process_frame
	await get_tree().process_frame
	await SceneTransition.uncover_screen("curtains")


func game_over():
	if garden_complete_is_pending or is_game_over or _is_respawning:
		return
	is_game_over = true
	head.move_timer.stop()
	combo_timer.stop()
	head.head_area.set_deferred("monitoring", false)
	call_deferred("_start_game_over_sequence")

func get_live_fruit_count() -> int:
	return get_tree().get_nodes_in_group("fruits").filter(
		func(f): return is_instance_valid(f) and not f.is_queued_for_deletion()
	).size()




func get_effective_max_fruits() -> int:
	return GameManager.get_effective_max_fruits()



func create_colored_segment(next_pos: Vector2) -> Node2D:
	var segment = body_scene.instantiate()
	segment.position = next_pos
	# It no longer sets the color itself.
	return segment

func is_segment_solid(index: int) -> bool:
	var total_segments := snake_body_segments.size()
	if index < 0 or index >= total_segments:
		return false
	var ghost_cape: int = GameManager.get_ghost_cape_length()
	if ghost_cape > 0 and index < ghost_cape:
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
	await get_tree().create_timer(0.3).timeout
	countdown.text = "2"
	await get_tree().create_timer(0.3).timeout
	countdown.text = "1"
	await get_tree().create_timer(0.3).timeout
	# GIVE THE GAME SOME PERSONALITY AND RANDOMNESS
	var go_messages = ["SNAKE OFF!", "GET GROWIN'", "FEED THE BEAST!", 
	"FEEL THE BURN", "I CAN'T HEAR YOU", "NO PRESSURE!", "GET A LIFE!", 
	"ROCKS ARE MY MUSE", "GET THE LEAD OUT!", "CAN I ASK YOU A QUESTION?", "I'M SEEING RED, DOC!",
	"NOW IN COLOR!", "OUTTA MILK, BRB", "DLC COMING...NEVER!", "YOU AGAIN?!", "WHO LET YOU BACK HERE?!",
	"DON'T LET THEM ESCAPE!", "LOOK! A SKILLED PLAYER!\njk imagine"]
	countdown.text = go_messages.pick_random()
	await get_tree().create_timer(0.75).timeout
	# HIDE THE LABEL AND START THE GAME!
	countdown.visible = false
	if is_instance_valid(head) and head.move_timer:
		head.move_timer.start()
func _on_restart_pressed():
	get_tree().paused = false
	GameManager.start_game()

func _on_transition_finished():
	if is_game_over:
		return
	if GameManager.is_garden_zero():
		_play_g0_kick_in()
	elif is_instance_valid(head) and head.move_timer:
		start_countdown()


func _play_g0_kick_in() -> void:
	var mid_x: int = floori(grid_width / 2.0)
	var mid_y: int = floori(grid_height / 2.0)
	var center_pos := (Vector2(mid_x, mid_y) * tile_size) + tile_offset

	# Toss the snake up from the bottom into the middle of G0
	var kick := create_tween()
	kick.tween_property(head, "position", center_pos, 0.53).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await kick.finished
	if not is_instance_valid(self) or is_game_over:
		return

	# Slam the bottom kitchen hatch shut behind you
	if is_instance_valid(_g0_kick_hatch):
		var hatch := _g0_kick_hatch
		_g0_kick_hatch = null
		var ht := hatch.create_tween()
		ht.tween_property(hatch, "scale:y", 0.0, 0.14).set_trans(Tween.TRANS_SINE)
		ht.tween_callback(hatch.queue_free)

	_open_exit_select_phase(true)


func _update_snake_visuals():
	# --- 2. If no override, apply the default Chroma Scales visuals ---
	apply_chroma_scales_visuals()




func apply_chroma_scales_visuals():
	# --- 1. Get Data for Normal Rendering ---
	var total_segments = snake_body_segments.size()
	var ghost_segment_count = get_ghost_segment_count()
	var ghost_cape: int = GameManager.get_ghost_cape_length()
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

		var is_ghost: bool = (ghost_cape > 0 and i < ghost_cape) or (i >= total_segments - ghost_segment_count)
		var stacked_on_head: bool = is_instance_valid(head) and positions_are_equal(segment.global_position, head.global_position)
		var should_disable_col: bool = is_ghost or stacked_on_head or catdog_phase_steps_left > 0 or is_submerged
		if collision_shape.disabled != should_disable_col:
			collision_shape.disabled = should_disable_col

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
		
		if is_submerged:
			fill_sprite.modulate.a = 0.45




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

func sever_tail_at_position(hit_pos: Vector2) -> void:
	var cut_idx: int = -1
	for i in range(snake_body_segments.size()):
		if not is_segment_solid(i + 1):
			continue
		if positions_are_equal(snake_body_segments[i].global_position, hit_pos):
			cut_idx = i
			break
	if cut_idx == -1:
		return

	var severed_grids: Array[Vector2i] = []
	while snake_body_segments.size() > cut_idx:
		var seg: Node2D = snake_body_segments.pop_back()
		if is_instance_valid(seg):
			severed_grids.append(Vector2i((seg.global_position - tile_offset) / tile_size))
			var col := seg.get_node_or_null("CollisionShape2D")
			if col:
				col.set_deferred("disabled", true)
			var t := create_tween()
			t.tween_property(seg, "scale", Vector2.ZERO, 0.14)
			t.tween_callback(seg.queue_free)

	var severed_count: int = severed_grids.size()
	if severed_count <= 0:
		return
	
	moves_since_self_pass = 0
	
	GameManager.raw_tail_length = int(round(float(snake_body_segments.size()) * GameManager.get_oj_divisor()))
	GameManager.severed_segments_this_garden += severed_count
	GameManager.add_badge_progress(&"broken_bottle", float(severed_count), 1)

	var bb_oc: int = GameManager.get_drink_oc_level(&"broken_bottle")
	if bb_oc >= 2:
		var sweep_radius: int = 3
		var live_fruits := get_tree().get_nodes_in_group("fruits").filter(
			func(f): return is_instance_valid(f) and not f.is_queued_for_deletion()
		)
		for f in live_fruits:
			if not is_instance_valid(f) or f.is_queued_for_deletion():
				continue
			var fg := Vector2i((f.position - tile_offset) / tile_size)
			for sg: Vector2i in severed_grids:
				if maxi(absi(fg.x - sg.x), absi(fg.y - sg.y)) <= sweep_radius:
					on_snake_ate_food(f, false, true)
					break
		if severed_count >= 15 and GameManager.restore_armor(1):
			push_scaling_feed("HARVEST COMB (-%d)  +1 ARMOR REFUND!" % severed_count, Color.GOLD)
			information_panel.play_armor_gain_pop(1)
		else:
			push_scaling_feed("HARVEST COMB  -%d TAIL!" % severed_count, Color.MEDIUM_VIOLET_RED)

	else:
		push_scaling_feed("BROKEN BOTTLE  -%d TAIL" % severed_count, Color.MEDIUM_VIOLET_RED)
		

	_update_snake_visuals()
	update_hud()



func try_catdog_flip() -> bool:
	var tf_oc: int = GameManager.get_drink_oc_level(&"hot_dog")
	if room_phase != RoomPhase.PLAYING or tf_oc < 1 or snake_body_segments.is_empty():
		return false
	if not GameManager.consume_armor():
		return false

	# Reverse head + body positions in place
	var all_pos: Array[Vector2] = [head.global_position]
	for seg in snake_body_segments:
		all_pos.append(seg.global_position)
	all_pos.reverse()

	head.global_position = all_pos[0]
	for i in range(snake_body_segments.size()):
		snake_body_segments[i].global_position = all_pos[i + 1]

	# Find the FIRST segment not stacked on the new head tile to compute true travel direction
	var head_g := Vector2i((all_pos[0] - tile_offset) / tile_size)
	var new_dir: Vector2 = -head.current_direction
	for i in range(1, all_pos.size()):
		var seg_g := Vector2i((all_pos[i] - tile_offset) / tile_size)
		if seg_g != head_g:
			var diff := head_g - seg_g
			if absi(diff.x) > 1: diff.x = -signi(diff.x)
			if absi(diff.y) > 1: diff.y = -signi(diff.y)
			var candidate := Vector2(clampi(diff.x, -1, 1), clampi(diff.y, -1, 1))
			if candidate != Vector2.ZERO:
				new_dir = candidate
			break
	head.current_direction = new_dir

	# Grant phase protection at ALL tiers so unfurling stacked tail tiles cannot trigger hit_self
	head.catdog_step_protected = true
	catdog_phase_steps_left = maxi(catdog_phase_steps_left, 3 if tf_oc >= 2 else 2)

	flips_this_garden += 1
	time_since_flip = 0.0

	# OC2 (Molting Flip): Cut physical body in half
	if tf_oc >= 2 and snake_body_segments.size() >= 2:
		var cut_count: int = floori(float(snake_body_segments.size()) * 0.5)
		for _i in range(cut_count):
			var seg: Node2D = snake_body_segments.pop_back()
			if is_instance_valid(seg):
				var col := seg.get_node_or_null("CollisionShape2D")
				if col: col.set_deferred("disabled", true)
				var t := create_tween()
				t.tween_property(seg, "scale", Vector2.ZERO, 0.14)
				t.tween_callback(seg.queue_free)
		GameManager.raw_tail_length = int(round(float(snake_body_segments.size()) * GameManager.get_oj_divisor()))

	# OC1 (Snap Flip): Pull fruits 2 tiles toward new head
	if tf_oc >= 2:
		for f in get_tree().get_nodes_in_group("fruits"):
			if is_instance_valid(f) and not f.is_queued_for_deletion():
				var fg := Vector2i((f.position - tile_offset) / tile_size)
				for _step in range(2):
					var dx: int = head_g.x - fg.x
					var dy: int = head_g.y - fg.y
					if dx == 0 and dy == 0:
						break
					if absi(dx) >= absi(dy): fg.x += signi(dx)
					else: fg.y += signi(dy)
				f.position = (Vector2(fg) * tile_size) + tile_offset
				if fg == head_g:
					on_snake_ate_food(f, false, false)

	head.clear_input_queue()
	play_screen_flash(Color.CYAN if tf_oc >= 2 else Color.ORANGE)
	push_scaling_feed("MOLTING SNAP FLIP!" if tf_oc >= 2 else "HOT DOG FLIP!", Color.CYAN)

	_update_snake_visuals()
	update_hud()
	return true


func on_burrow_or_phase_used(ability_name: String) -> void:
	if ability_name == "Burrow":
		burrowed_this_garden = true
	update_hud()


func on_wall_wrapped(is_free: bool, wrapped_x: bool = false, wrapped_y: bool = false, landing_grid: Vector2i = Vector2i.ZERO, landing_world: Vector2 = Vector2.ZERO) -> void:
	burrowed_this_garden = true
	moves_since_wall_wrap = 0

	if GameManager.has_subspace_dive():
		if wrapped_y and not is_submerged:
			if subspace_dive_cd <= 0:
				is_submerged = true
				play_screen_flash(Color.DEEP_SKY_BLUE)
				push_scaling_feed("SUBSPACE DIVE!", Color.DEEP_SKY_BLUE)
			else:
				play_screen_flash(Color.DEEP_SKY_BLUE)
				push_scaling_feed("DIVE RECHARGING (%d BITES)" % subspace_dive_cd, Color("#9aa3b2"))
		elif wrapped_x and is_submerged:
			is_submerged = false
			subspace_dive_cd = 2 # Must eat 2 surface fruits before diving again
			is_skimming_tail = false
			skim_steps_counter = 0
			clear_rock_at_pos(landing_world)
			head.catdog_step_protected = true
			catdog_phase_steps_left = maxi(catdog_phase_steps_left, 2)
			if GameManager.has_subspace_erupt():
				sweep_row_fruits(landing_grid.y)
				play_screen_flash(Color.CYAN)
				push_scaling_feed("SUBSPACE ERUPT! ROW SWEPT", Color.CYAN)
			else:
				play_screen_flash(Color.DEEP_SKY_BLUE)
				push_scaling_feed("SUBSPACE SURFACE!", Color.DEEP_SKY_BLUE)
		else:
			play_screen_flash(Color.DEEP_SKY_BLUE)
		_update_snake_visuals()
		update_hud()
		return
	if is_free:
		play_screen_flash(Color.DEEP_SKY_BLUE)
		push_scaling_feed("WAFFLE WRAP!", Color.DEEP_SKY_BLUE)
		update_hud()
	else:
		on_armor_spent("WALL WRAP", head.position)



func on_armor_spent(source: String, _hit_pos: Vector2) -> void:
	var src_up := source.to_upper()
	if not ("WALL" in src_up or "ROCK" in src_up):
		moves_since_self_pass = 0
	play_screen_flash(Color.SKY_BLUE)
	push_scaling_feed("ARMOR: %s (%d LEFT)" % [source, GameManager.current_armor], Color.SKY_BLUE)
	update_hud()


func perform_lasso_larry(is_free_pulse: bool = false):
	var all_fruits = get_tree().get_nodes_in_group("fruits").filter(
		func(f): return is_instance_valid(f) and not f.is_queued_for_deletion()
	)
	if all_fruits.is_empty():
		if not is_free_pulse and "Lasso Larry" in GameManager.ability_charges:
			GameManager.ability_charges["Lasso Larry"].current = mini(
				GameManager.ability_charges["Lasso Larry"].total,
				GameManager.ability_charges["Lasso Larry"].current + 1
			)
		return

	all_fruits.sort_custom(func(a, b):
		return a.global_position.distance_to(head.global_position) < b.global_position.distance_to(head.global_position)
	)

	# OC1+: Lasso pulls smash the nearest rock to your head
	if GameManager.get_drink_oc_level(&"spaghetti_sauce") >= 2:
		var live_rocks := spawned_obstacles.filter(func(r): return is_instance_valid(r))
		if not live_rocks.is_empty():
			live_rocks.sort_custom(func(a, b):
				return a.global_position.distance_to(head.global_position) < b.global_position.distance_to(head.global_position)
			)
			destroy_obstacle(live_rocks[0], false)

	on_snake_ate_food(all_fruits[0], true)
	play_screen_flash(Color.CYAN if is_free_pulse else Color.SANDY_BROWN)





# 2. Dedicated side-rail scaling feed (zero clutter over the snake)
func push_scaling_feed(text: String, tint: Color = Color.GOLD, letter_size: int = 24) -> void:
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
	lbl.add_theme_font_size_override("font_size", letter_size)
	lbl.add_theme_color_override("font_color", tint)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 2)
	lbl.add_theme_constant_override("line_separation", 8)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var line_h: float = maxf(36.0, ceili(lbl.get_minimum_size().y) + 4.0)

	var holder := Control.new()
	holder.custom_minimum_size = Vector2(880.0, line_h)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# PRESET_FULL_RECT fills holder automatically with zero manual .size warning
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(lbl)
	scaling_feed.add_child(holder)

	lbl.position.y = -2.0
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
func update_hud() -> void:
	var data := {
		"juice": GameManager.juice,
		"armor": GameManager.current_armor,
		"max_armor": GameManager.get_max_armor(),
		"garden_number": GameManager.current_garden,
		"garden_goal": GameManager.get_effective_garden_goal(GameManager.current_garden),
	}



	information_panel.update_display(data)
	update_ability_hotbar()
	_update_quest_pocket_hud()


func _update_smooth_hud_widgets(_delta: float) -> void:
	if is_instance_valid(information_panel):
		information_panel.update_combo_live(
			GameManager.current_combo,
			combo_timer.time_left,
			not combo_timer.is_stopped(),
			combo_timer.paused,
			is_skimming_tail,
			_clear_beat_active
		)






func _play_garden_clear_beat(final_score: int) -> void:
	_clear_beat_active = true
	if is_instance_valid(boundary_indicator):
		boundary_indicator.modulate = Color.LIME_GREEN
	push_scaling_feed("GARDEN %d CLEARED!" % GameManager.current_garden, Color.LIME_GREEN)
	await information_panel.play_clear_pop(final_score)
	await get_tree().create_timer(0.15).timeout
	_clear_beat_active = false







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
	return GameManager.garden_score if GameManager.is_garden_zero() else GameManager.current_combo
	
func get_ghost_segment_count() -> int:
	return GameManager.get_ghost_tail_length()


func _is_gameplay_active() -> bool:
	if get_tree().paused or is_game_over:
		return false
	if room_phase in [
		RoomPhase.SEVERING, RoomPhase.DRIVE_THRU_SHOP, RoomPhase.BACK_COUNTER_SHOP,
		RoomPhase.STRAW_BLAST, RoomPhase.BOSS_OC_SHOP,
		RoomPhase.BACKROOM_IN, RoomPhase.BACKROOM_STOP, RoomPhase.BACKROOM_OUT,
	]:
		return false
	if drive_thru_overlay.visible or back_counter_overlay.visible:
		return false
	if SceneTransition.input_blocker.visible or $UI/InputBlocker.visible:
		return false
	return true

func _queue_fruit_respawn() -> void:
	if fruit_spawn_is_pending or GameManager.is_garden_zero():
		return
	fruit_spawn_is_pending = true
	call_deferred("_respawn_missing_fruits")


func _respawn_missing_fruits() -> void:
	fruit_spawn_is_pending = false
	if room_phase != RoomPhase.PLAYING or is_game_over or garden_complete_is_pending:
		return
	var live_fruits := get_tree().get_nodes_in_group("fruits").filter(
		func(f): return is_instance_valid(f) and not f.is_queued_for_deletion() and not f.has_meta("is_mini_fruit")
	)
	var fruits_to_spawn := get_effective_max_fruits() - live_fruits.size()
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
	var safe_pos = _calculate_safe_rock_position(danger_zone)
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
	GameManager.last_garden_ending_combo = GameManager.current_combo
	combo_timer.stop()
	head.head_area.set_deferred("monitoring", false)

	var score: int = get_current_score()
	await _play_garden_clear_beat(score)

	var boss_res: Dictionary = GameManager.finalize_boss_victory()
	if boss_res.get("was_boss", false):
		play_screen_flash(Color.GOLD)
		push_scaling_feed("☠ BOSS SLAIN!  +1 MAX FRUIT (%d)" % GameManager.get_effective_max_fruits(), Color.GOLD, 28)
		update_hud()
	else:
		update_hud()

	# 1. Clear remaining fruits & rocks
	for fruit in get_tree().get_nodes_in_group("fruits"):
		fruit.queue_free()
	for rock in spawned_obstacles:
		if is_instance_valid(rock):
			rock.queue_free()
	spawned_obstacles.clear()

	# 2. Quick back-to-front tail sever
	await _sever_tail_to_head()
	_clear_exclamation_mark()

	_open_exit_select_phase(false)


func _open_exit_select_phase(is_g0_opener: bool = false) -> void:
	_active_exit_dirs.clear()
	for d: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		if GameManager.is_exit_available(d):
			_active_exit_dirs.append(d)

	_build_exit_hallway_visuals()

	var is_super: bool = GameManager.post_boss_super_doors
	var is_boss_lock: bool = GameManager.is_boss_door_locked_garden()
	var finish_color: Color = Color("#ff5c5c") if is_boss_lock else (Color.GOLD if is_super else Color.LIME)
	var lr_str: String = ""

	if is_g0_opener:
		push_scaling_feed("GARDEN 0 — PICK YOUR OPENER", Color.GOLD, 26)

	if Vector2.UP in _active_exit_dirs:
		var armor_amt: int = GameManager.get_straw_armor_payout(is_super)
		var up_str: String = "★ UP: +%d ARMOR" % armor_amt if is_super else "UP: +%d ARMOR" % armor_amt
		push_scaling_feed(up_str, finish_color)

	if Vector2.LEFT in _active_exit_dirs:
		var rock_amt: int = GameManager.get_left_rock_payout(is_super)
		var can_expand: bool = GameManager.is_manager_freed(&"barry") and GameManager.bonus_grid_expansions < GameManager.MAX_GRID_EXPANSIONS
		var exp_tag: String = " (+ROOM)" if can_expand else ""
		lr_str += ("★ LEFT: -%d ROCKS%s" if is_super else "LEFT: -%d ROCKS%s") % [rock_amt, exp_tag]
		if Vector2.RIGHT not in _active_exit_dirs:
			push_scaling_feed(lr_str, finish_color)

	if Vector2.LEFT in _active_exit_dirs and Vector2.RIGHT in _active_exit_dirs:
		lr_str += "  |  "

	if Vector2.RIGHT in _active_exit_dirs:
		var upg: bool = GameManager.is_manager_freed(&"terry_harry")
		if is_super:
			lr_str += "★ RIGHT: +2s & OC TOY" if upg else "★ RIGHT: +1s & +1 TOY"
		else:
			lr_str += "RIGHT: +2s OR OC TOY" if upg else "RIGHT: +1s OR +1 TOY"
		push_scaling_feed(lr_str, finish_color)

	if Vector2.DOWN in _active_exit_dirs:
		var b_info: Dictionary = GameManager.get_boss_info(GameManager.upcoming_boss_rule)
		var oc_tag: String = ""
		if GameManager.has_valve and not GameManager.oc_machine_unlocked:
			oc_tag = "  |  ★ INSTALL VALVE"
		elif GameManager.oc_machine_unlocked:
			oc_tag = "  |  ★ OC MACHINE READY"
		if GameManager.larry_ready:
			oc_tag += "  |  ★ ALL 3 FREED (LARRY ARMED!)"
		push_scaling_feed("☠ BOSS LOCKED: DOWN -> %s (%s)%s" % [b_info.name, b_info.desc, oc_tag], Color("#ff5c5c"))

	if not is_g0_opener and not is_boss_lock:
		push_random_funny()

	# Spawn any physical quest drops (Valve / Keys / Scales) in the center of the room
	var spawned_drops: bool = _spawn_pending_quest_pickups()
	if spawned_drops:
		await get_tree().create_timer(0.25, false).timeout
		if not is_instance_valid(self) or is_game_over:
			return

	# Hand control to player as a 1-block head
	head.clear_input_queue()
	head.move_timer.wait_time = exit_select_tick_speed
	room_phase = RoomPhase.EXIT_SELECT
	_locked_door_bonked = false
	if is_g0_opener or spawned_drops:
		head.current_direction = Vector2.ZERO
	else:
		var closed_dirs: Array = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT].filter(_is_exit_closed)
		head.current_direction = Vector2.ZERO if closed_dirs.is_empty() else closed_dirs.pick_random()
	head.move_timer.start()


func _is_exit_closed(exit: Vector2):
	return not GameManager.is_exit_available(exit)

func _sever_tail_to_head() -> void:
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
	_drive_thru_coin = null
	_drive_thru_coin_label = null
	_back_counter_booth = null
	_back_counter_icon = null
	_back_counter_label = null
	_boss_oc_machine = null
	_boss_oc_label = null
	_boss_oc_bar_rect = null
	var is_super: bool = GameManager.post_boss_super_doors
	_straw_fruits.clear()
	_victory_apples.clear()
	_preview_shells.clear()
	_hallway_roots.clear()
	_branch_configs.clear()
	_branch_bonked = false

	_transition_visuals = Node2D.new()
	_transition_visuals.z_index = -1
	add_child(_transition_visuals)

	var mid_x: int = floori(grid_width / 2.0)
	var mid_y: int = floori(grid_height / 2.0)
	var lane_top_px: float = float(mid_y - 1) * tile_size
	var lane_h_px: float = 3.0 * tile_size
	
	if Vector2.RIGHT in _active_exit_dirs:
		# === RIGHT: SMOOTHIE DRIVE-THRU ===
		var r_stop: int = _get_hallway_stop(right_hallway_len)
		var right_root := Node2D.new()
		_transition_visuals.add_child(right_root)
		_hallway_roots[Vector2.RIGHT] = right_root

		var right_lane := ColorRect.new()
		right_lane.color = Color("#1b1f2a")
		right_lane.position = Vector2(grid_width * tile_size, lane_top_px)
		right_lane.size = Vector2(right_hallway_len * tile_size, lane_h_px)
		right_root.add_child(right_lane)

		var right_door := ColorRect.new()
		right_door.color = Color(1.0, 0.85, 0.2, 0.65) if is_super else Color(0.2, 1.0, 0.6, 0.45)
		right_door.position = Vector2((grid_width - 1) * tile_size, lane_top_px)
		right_door.size = Vector2(tile_size, lane_h_px)
		right_root.add_child(right_door)
		
		_decorate_upgraded_door(right_root, right_door, &"terry_harry")

		var booth := ColorRect.new()
		booth.color = Color("#ff9472")
		booth.position = Vector2((grid_width + r_stop - 1) * tile_size, lane_top_px - tile_size)
		booth.size = Vector2(3 * tile_size, tile_size)
		right_root.add_child(booth)
		_drive_thru_booth = booth

		var coin_pos := booth.position + Vector2(booth.size.x * 0.5, -64.0)
		var start_tex := _load_flip_texture(FLIP_COMBO_ICON_PATH, FLIP_COMBO_FALLBACK_PATH)

		_drive_thru_coin = Sprite2D.new()
		_drive_thru_coin.texture = start_tex
		_drive_thru_coin.scale = _fit_sprite_scale(start_tex, 60.0)
		_drive_thru_coin.position = coin_pos
		_drive_thru_coin.z_index = 5
		right_root.add_child(_drive_thru_coin)

		_drive_thru_coin_label = Label.new()
		_drive_thru_coin_label.visible = false
		_drive_thru_coin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_drive_thru_coin_label.size = Vector2(360.0, 36.0)
		_drive_thru_coin_label.position = coin_pos + Vector2(-180.0, -80.0)
		_drive_thru_coin_label.z_index = 6
		_drive_thru_coin_label.add_theme_font_override("font", FEED_FONT)
		_drive_thru_coin_label.add_theme_font_size_override("font_size", 42)
		_drive_thru_coin_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_drive_thru_coin_label.add_theme_constant_override("outline_size", 4)
		right_root.add_child(_drive_thru_coin_label)

		_toll_bar_rect = ColorRect.new()
		_toll_bar_rect.color = Color.GOLD
		_toll_bar_rect.position = Vector2((grid_width + r_stop + 1) * tile_size - 8, lane_top_px)
		_toll_bar_rect.size = Vector2(8, lane_h_px)
		right_root.add_child(_toll_bar_rect)

		var right_gate := ColorRect.new()
		right_gate.color = Color("#6b7280")
		right_gate.position = Vector2((grid_width + right_hallway_len) * tile_size - 6, lane_top_px)
		right_gate.size = Vector2(10, lane_h_px)
		right_root.add_child(right_gate)
		
		var r_junc_x: int = grid_width + floori(float(right_hallway_len) * 0.55)
		_build_backroom_branch(right_root, Vector2.RIGHT, &"terry_harry", Vector2i(r_junc_x, mid_y - 1))
		
		_create_preview_shell(right_root, Vector2.RIGHT, right_gate)
		_animate_hallway_deploy(right_root, Vector2(-28.0, 0.0))
		
	if Vector2.UP in _active_exit_dirs:
		# === UP: THE BENDY STRAW + STRAW FAIRY BRANCH ===
		_straw_fruits.clear()
		var up_root := Node2D.new()
		_transition_visuals.add_child(up_root)
		_hallway_roots[Vector2.UP] = up_root

		_straw_target_count = GameManager.get_straw_armor_payout(is_super)
		var gold_zone: int = maxi(18, _straw_target_count * 3 + 4)
		_straw_len = gold_zone + 16
		_straw_exit_y = -_straw_len

		var straw_door := ColorRect.new()
		straw_door.color = Color(1.0, 0.85, 0.2, 0.72) if is_super else Color(1.0, 0.85, 0.2, 0.45)
		straw_door.position = Vector2((mid_x - 1) * tile_size, 0)
		straw_door.size = Vector2(3 * tile_size, tile_size)
		up_root.add_child(straw_door)
		
		_decorate_upgraded_door(up_root, straw_door, &"straw_fairy")

		var straw_tube := ColorRect.new()
		straw_tube.color = Color("#2b2618")
		straw_tube.position = Vector2(mid_x * tile_size, -_straw_len * tile_size)
		straw_tube.size = Vector2(tile_size, _straw_len * tile_size)
		up_root.add_child(straw_tube)

		# Ribbed bendy-straw flex collar right above the gold zone
		for rib in range(3):
			var collar := ColorRect.new()
			collar.color = Color("#594d2f")
			collar.position = Vector2((mid_x - 0.15) * tile_size, float(-(gold_zone + 2) * tile_size) - (rib * 7.0))
			collar.size = Vector2(tile_size * 1.3, 4.0)
			up_root.add_child(collar)

		for i in range(_straw_target_count):
			var ry: int = -roundi(float(i + 1) * float(gold_zone) / float(_straw_target_count + 1))
			var g_grid := Vector2i(mid_x, ry)
			var gf: Node2D = golden_fruit_scene.instantiate()
			gf.position = (Vector2(g_grid) * tile_size) + tile_offset
			if gf is Area2D:
				gf.monitoring = false
				gf.monitorable = false
			up_root.add_child(gf)
			_straw_fruits[g_grid] = gf

		var u_junc_y: int = -(gold_zone + 8)
		_build_backroom_branch(up_root, Vector2.UP, &"straw_fairy", Vector2i(mid_x, u_junc_y))

		_create_preview_shell(up_root, Vector2.UP, null)
		_animate_hallway_deploy(up_root, Vector2(0.0, 28.0))
		
	if Vector2.LEFT in _active_exit_dirs:
			# === LEFT: THE BACK COUNTER ===
		var l_stop: int = _get_hallway_stop(left_hallway_len)
		var left_root := Node2D.new()
		_transition_visuals.add_child(left_root)
		_hallway_roots[Vector2.LEFT] = left_root

		var left_lane := ColorRect.new()
		left_lane.color = Color("#1f1429")
		left_lane.position = Vector2(-left_hallway_len * tile_size, lane_top_px)
		left_lane.size = Vector2(left_hallway_len * tile_size, lane_h_px)
		left_root.add_child(left_lane)

		var left_door := ColorRect.new()
		left_door.color = Color(0.72, 0.42, 1.0, 0.45)
		left_door.position = Vector2(0, lane_top_px)
		left_door.size = Vector2(tile_size, lane_h_px)
		left_root.add_child(left_door)
		
		_decorate_upgraded_door(left_root, left_door, &"barry")

		var counter := ColorRect.new()
		counter.color = Color("#b86bff")
		counter.position = Vector2((-l_stop - 2) * tile_size, lane_top_px - tile_size)
		counter.size = Vector2(3 * tile_size, tile_size)
		left_root.add_child(counter)

		_back_bar_rect = ColorRect.new()
		_back_bar_rect.color = Color("#ff5ca3")
		_back_bar_rect.position = Vector2((-l_stop) * tile_size - 8, lane_top_px)
		_back_bar_rect.size = Vector2(8, lane_h_px)
		left_root.add_child(_back_bar_rect)

		var left_gate := ColorRect.new()
		left_gate.color = Color("#6b7280")
		left_gate.position = Vector2(-left_hallway_len * tile_size - 4, lane_top_px)
		left_gate.size = Vector2(10, lane_h_px)
		left_root.add_child(left_gate)
		
		_back_counter_booth = counter
		_back_bar_rect.color = Color.GOLD if is_super else Color("#ff5ca3")
		if is_super:
			left_door.color = Color(1.0, 0.85, 0.2, 0.65)
		
		var l_junc_x: int = -floori(float(left_hallway_len) * 0.50)
		_build_backroom_branch(left_root, Vector2.LEFT, &"barry", Vector2i(l_junc_x, mid_y - 1))
		
		_create_preview_shell(left_root, Vector2.LEFT, left_gate)
		_animate_hallway_deploy(left_root, Vector2(28.0, 0.0))


	# === DOWN: BOSS SHAFT + OC MACHINE ===
	if Vector2.DOWN in _active_exit_dirs:
		var b_stop: int = _get_boss_oc_stop()
		var boss_down_root := Node2D.new()
		_transition_visuals.add_child(boss_down_root)
		_hallway_roots[Vector2.DOWN] = boss_down_root
		var lane_left_px: float = float(mid_x - 1) * tile_size
		var lane_w_px: float = 3.0 * tile_size

		var b_lane := ColorRect.new()
		b_lane.color = Color("#2a0e14")
		b_lane.position = Vector2(lane_left_px, grid_height * tile_size)
		b_lane.size = Vector2(lane_w_px, boss_hallway_len * tile_size)
		boss_down_root.add_child(b_lane)

		var b_door := ColorRect.new()
		b_door.color = Color(1.0, 0.2, 0.25, 0.65)
		b_door.position = Vector2(lane_left_px, (grid_height - 1) * tile_size)
		b_door.size = Vector2(lane_w_px, tile_size)
		boss_down_root.add_child(b_door)

		# Side-mounted OC Machine (dark/broken until Valve is installed)
		var machine_online: bool = GameManager.oc_machine_unlocked
		var ready_to_install: bool = GameManager.has_valve and not machine_online

		_boss_oc_machine = ColorRect.new()
		_boss_oc_machine.color = Color("#b86bff") if machine_online else (Color("#d4a024") if ready_to_install else Color("#3a353c"))
		_boss_oc_machine.position = Vector2(float(mid_x + 2) * tile_size, float(grid_height + b_stop - 1) * tile_size)
		_boss_oc_machine.size = Vector2(2.0 * tile_size, 3.0 * tile_size)
		boss_down_root.add_child(_boss_oc_machine)

		_boss_oc_label = Label.new()
		_boss_oc_label.text = "OC MACHINE" if machine_online else ("INSTALL VALVE!" if ready_to_install else "NO VALVE")
		_boss_oc_label.position = _boss_oc_machine.position + Vector2(_boss_oc_machine.size.x + 12.0, 26.0)
		_boss_oc_label.add_theme_font_override("font", FEED_FONT)
		_boss_oc_label.add_theme_font_size_override("font_size", 22)
		_boss_oc_label.add_theme_color_override("font_color", Color("#e4c2ff") if machine_online else (Color.GOLD if ready_to_install else Color("#807882")))
		_boss_oc_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_boss_oc_label.add_theme_constant_override("outline_size", 3)
		boss_down_root.add_child(_boss_oc_label)

		# Horizontal stop bar across shaft (only active once Valve is carried or installed)
		if machine_online or ready_to_install:
			_boss_oc_bar_rect = ColorRect.new()
			_boss_oc_bar_rect.color = Color.GOLD if ready_to_install else Color("#c996ff")
			_boss_oc_bar_rect.position = Vector2(lane_left_px, float(grid_height + b_stop + 1) * tile_size - 8.0)
			_boss_oc_bar_rect.size = Vector2(lane_w_px, 8.0)
			boss_down_root.add_child(_boss_oc_bar_rect)

		_create_preview_shell(boss_down_root, Vector2.DOWN, null)
		_animate_hallway_deploy(boss_down_root, Vector2(0.0, -28.0))

func _isolate_hallway_visuals(active_dir: Vector2) -> void:
	for d: Vector2 in _hallway_roots.keys():
		if d != active_dir and is_instance_valid(_hallway_roots[d]):
			_hallway_roots[d].visible = false


func _decorate_upgraded_door(parent: Node2D, door_rect: ColorRect, manager_id: StringName) -> void:
	if not GameManager.is_manager_freed(manager_id):
		return
	var trim := ReferenceRect.new()
	trim.position = door_rect.position
	trim.size = door_rect.size
	trim.border_color = Color.GOLD
	trim.border_width = 3.0
	trim.editor_only = false
	parent.add_child(trim)

	var badge := Label.new()
	badge.text = "UPG"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.position = door_rect.position
	badge.size = door_rect.size
	badge.add_theme_font_override("font", FEED_FONT)
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", Color.GOLD)
	badge.add_theme_color_override("font_outline_color", Color.BLACK)
	badge.add_theme_constant_override("outline_size", 3)
	parent.add_child(badge)

func _animate_hallway_deploy(root: Node2D, start_offset: Vector2) -> void:
	root.position = start_offset
	root.modulate.a = 0.0
	var t := root.create_tween()
	t.tween_property(root, "position", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(root, "modulate:a", 1.0, 0.16)

func _calc_preview_origin_grid(exit_dir: Vector2, next_dims: Vector2i) -> Vector2i:
	var mid_x: int = floori(grid_width / 2.0)
	var mid_y: int = floori(grid_height / 2.0)
	var n_mid_x: int = floori(next_dims.x / 2.0)
	var n_mid_y: int = floori(next_dims.y / 2.0)

	if exit_dir == Vector2.RIGHT:
		return Vector2i(grid_width + right_hallway_len, mid_y - n_mid_y)
	elif exit_dir == Vector2.LEFT:
		return Vector2i(-left_hallway_len - next_dims.x, mid_y - n_mid_y)
	elif exit_dir == Vector2.UP:
		return Vector2i(mid_x - n_mid_x, -_straw_len - next_dims.y)
	return Vector2i(mid_x - n_mid_x, grid_height + boss_hallway_len)


func _create_preview_shell(parent: Node2D, exit_dir: Vector2, gate: ColorRect) -> void:
	var next_dims = GameManager.get_preview_grid_dimensions(exit_dir)
	var origin_grid := _calc_preview_origin_grid(exit_dir, next_dims)
	var origin_px := Vector2(origin_grid) * float(tile_size)
	var size_px := Vector2(next_dims) * float(tile_size)

	var bg := ColorRect.new()
	bg.color = background_rect.color
	bg.position = origin_px
	bg.size = size_px
	parent.add_child(bg)

	var border := ReferenceRect.new()
	# Match your real boundary color so rebase is invisible
	border.border_color = boundary_indicator.border_color if ("border_color" in boundary_indicator) else Color(1.0, 1.0, 1.0, 0.35)
	border.border_width = boundary_indicator.border_width if ("border_width" in boundary_indicator) else 2.0
	border.editor_only = false
	border.position = origin_px
	border.size = size_px
	parent.add_child(border)

	_preview_shells[exit_dir] = {
		"bg": bg,
		"border": border,
		"gate": gate,
		"origin_grid": origin_grid,
	}
	

func _refresh_preview_shell(exit_dir: Vector2) -> void:
	if not _preview_shells.has(exit_dir):
		return
	var shell: Dictionary = _preview_shells[exit_dir]
	var next_dims := GameManager.get_preview_grid_dimensions(exit_dir)
	var origin_grid := _calc_preview_origin_grid(exit_dir, next_dims)
	var origin_px := Vector2(origin_grid) * float(tile_size)
	var size_px := Vector2(next_dims) * float(tile_size)

	shell.origin_grid = origin_grid
	if is_instance_valid(shell.bg):
		shell.bg.position = origin_px
		shell.bg.size = size_px
	if is_instance_valid(shell.border):
		shell.border.position = origin_px
		shell.border.size = size_px


func _open_hallway_gate(exit_dir: Variant) -> void:
	if not _preview_shells.has(exit_dir):
		return
	var gate: ColorRect = _preview_shells[exit_dir].get("gate")
	if is_instance_valid(gate):
		var t := gate.create_tween()
		t.tween_property(gate, "scale:y", 0.0, 0.18).set_trans(Tween.TRANS_SINE)
		t.tween_callback(gate.hide)




func step_transition_head(dir: Vector2) -> void:
	var cur_grid := Vector2i((head.position - tile_offset) / tile_size)
	var next_grid := cur_grid + Vector2i(dir)
	var mid_x: int = floori(grid_width / 2.0)
	var mid_y: int = floori(grid_height / 2.0)
	var in_lane_y: bool = absi(next_grid.y - mid_y) <= 1
	var in_straw_x: bool = absi(next_grid.x - mid_x) <= 1
	var r_stop: int = _get_hallway_stop(right_hallway_len)
	var l_stop: int = _get_hallway_stop(left_hallway_len)

	match room_phase:
		RoomPhase.EXIT_SELECT:
			if next_grid.x == grid_width and in_lane_y and (Vector2.RIGHT in _active_exit_dirs):
				room_phase = RoomPhase.DRIVE_THRU_IN
				head.move_timer.wait_time = right_tick_speed
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				_pan_camera(Vector2((float(grid_width + r_stop) + 0.5) * tile_size, (float(mid_y) - 0.75) * tile_size), 0.40)
				return
			if next_grid.x == -1 and in_lane_y and (Vector2.LEFT in _active_exit_dirs):
				room_phase = RoomPhase.BACK_COUNTER_IN
				head.move_timer.wait_time = left_tick_speed
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				var left_y_off: float = 0.5
				_pan_camera(Vector2((float(-l_stop) - 0.5) * tile_size, (float(mid_y) + left_y_off) * tile_size), 0.38)
				return
			if next_grid.y == -1 and in_straw_x and (Vector2.UP in _active_exit_dirs):
				room_phase = RoomPhase.STRAW_BLAST
				_isolate_hallway_visuals(Vector2.UP)
				head.clear_input_queue()
				head.current_direction = Vector2.UP
				head.move_timer.wait_time = straw_tick_speed
				head.position = (Vector2(mid_x, -1) * tile_size) + tile_offset
				if is_instance_valid(_cam_tween):
					_cam_tween.kill()
				return
			if next_grid.y == grid_height and in_straw_x and (Vector2.DOWN in _active_exit_dirs):
				room_phase = RoomPhase.BOSS_DOWN_IN
				_boss_pan_started = false
				head.move_timer.wait_time = boss_tick_speed
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				if GameManager.has_valve or GameManager.oc_machine_unlocked:
					var b_stop: int = _get_boss_oc_stop()
					_pan_camera(Vector2((float(mid_x) + 1.0) * tile_size, (float(grid_height + b_stop) + 0.5) * tile_size), 0.38)
				else:
					_try_start_boss_elevator_pan(0, mid_x)
				return

			if next_grid.x >= 0 and next_grid.x < grid_width and next_grid.y >= 0 and next_grid.y < grid_height:
				_locked_door_bonked = false
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				_check_quest_pickup_at(next_grid)


		RoomPhase.DRIVE_THRU_IN:
			if next_grid.x == grid_width - 1 and in_lane_y:
				room_phase = RoomPhase.EXIT_SELECT
				head.move_timer.wait_time = exit_select_tick_speed
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				center_camera_on_arena(false)
				return
			if not in_lane_y or next_grid.x < grid_width:
				return
			if next_grid.x >= grid_width + r_stop:
				head.position = (Vector2(grid_width + r_stop, next_grid.y) * tile_size) + tile_offset
				_open_drive_thru_stop()
			else:
				head.position = (Vector2(next_grid) * tile_size) + tile_offset


		RoomPhase.BACK_COUNTER_IN:
			if next_grid.x == 0 and in_lane_y:
				room_phase = RoomPhase.EXIT_SELECT
				head.move_timer.wait_time = exit_select_tick_speed
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				center_camera_on_arena(false)
				return
			if not in_lane_y or next_grid.x > -1:
				return
			if next_grid.x <= -l_stop:
				head.position = (Vector2(-l_stop, next_grid.y) * tile_size) + tile_offset
				_open_back_counter_stop()
			else:
				head.position = (Vector2(next_grid) * tile_size) + tile_offset


		RoomPhase.BOSS_DOWN_IN:
			if next_grid.y == grid_height - 1 and in_straw_x:
				room_phase = RoomPhase.EXIT_SELECT
				_boss_pan_started = false
				head.move_timer.wait_time = exit_select_tick_speed
				head.position = (Vector2(next_grid) * tile_size) + tile_offset
				center_camera_on_arena(false)
				return
			if not in_straw_x or next_grid.y < grid_height:
				return
			var b_stop: int = _get_boss_oc_stop()
			var has_oc_stop: bool = GameManager.has_valve or GameManager.oc_machine_unlocked
			if has_oc_stop and next_grid.y >= grid_height + b_stop:
				head.position = (Vector2(next_grid.x, grid_height + b_stop) * tile_size) + tile_offset
				_open_boss_oc_stop()
				return
			head.position = (Vector2(next_grid) * tile_size) + tile_offset
			if not has_oc_stop:
				_try_start_boss_elevator_pan(next_grid.y - grid_height, mid_x)
			if next_grid.y >= grid_height + boss_hallway_len:
				head.move_timer.stop()
				_handoff_to_next_garden(Vector2.DOWN, 1)

		RoomPhase.BOSS_DOWN_OUT:
			var b_stop: int = _get_boss_oc_stop()
			if not in_straw_x or next_grid.y < grid_height + b_stop:
				return
			head.position = (Vector2(next_grid) * tile_size) + tile_offset
			if next_grid.y >= grid_height + boss_hallway_len:
				head.move_timer.stop()
				_handoff_to_next_garden(Vector2.DOWN, 1)
		
		RoomPhase.DRIVE_THRU_OUT:
			var step_grid := cur_grid + Vector2i.RIGHT
			head.position = (Vector2(step_grid) * tile_size) + tile_offset
			if _try_divert_to_backroom(Vector2.RIGHT, step_grid):
				return
			if step_grid.x >= grid_width + right_hallway_len:
				head.move_timer.stop()
				_handoff_to_next_garden(Vector2.RIGHT, 1)

		RoomPhase.BACK_COUNTER_OUT:
			var step_grid := cur_grid + Vector2i.LEFT
			head.position = (Vector2(step_grid) * tile_size) + tile_offset
			if _try_divert_to_backroom(Vector2.LEFT, step_grid):
				return
			if step_grid.x <= -left_hallway_len - 1:
				head.move_timer.stop()
				_handoff_to_next_garden(Vector2.LEFT, 1)

		RoomPhase.STRAW_BLAST:
			var blast_grid := Vector2i(mid_x, cur_grid.y - 1)
			head.position = (Vector2(blast_grid) * tile_size) + tile_offset
			if _straw_fruits.has(blast_grid):
				var gf: Node2D = _straw_fruits[blast_grid]
				_straw_fruits.erase(blast_grid)
				if is_instance_valid(gf):
					if "active_tween" in gf and is_instance_valid(gf.active_tween):
						gf.active_tween.kill()
					var t := create_tween()
					t.tween_property(gf, "scale", Vector2.ZERO, 0.14)
					t.tween_callback(gf.queue_free)
				GameManager.add_armor(1)
				GameManager.golden_fruits_eaten_this_run += 1
				information_panel.play_armor_gain_pop(1)
				if _straw_fruits.is_empty():
					var tag: String = "★ DOUBLE STRAW!" if GameManager.post_boss_super_doors else "STRAW GOLD!"
					var extra_gold: float = GameManager.on_upgraded_straw_visited()
					if extra_gold > 0.0:
						push_scaling_feed("%s +%d ARMOR  |  GOLD ODDS %d%%" % [tag, _straw_target_count, roundi(extra_gold * 100.0)], Color.GOLD)
					else:
						push_scaling_feed("%s +%d ARMOR (%d)" % [tag, _straw_target_count, GameManager.current_armor], Color.GOLD)
				update_hud()
			if _try_divert_to_backroom(Vector2.UP, blast_grid):
				return
			if blast_grid.y <= -_straw_len - 1:
				head.move_timer.stop()
				_handoff_to_next_garden(Vector2.UP, 1)

		RoomPhase.BACKROOM_IN:
			var b_dir: Vector2 = _active_backroom.branch_dir
			var step_grid := cur_grid + Vector2i(b_dir)
			head.position = (Vector2(step_grid) * tile_size) + tile_offset
			var stop_g: Vector2i = _active_backroom.stop_grid
			var reached: bool = (step_grid.y <= stop_g.y) if b_dir == Vector2.UP else (step_grid.x >= stop_g.x)
			if reached:
				head.position = (Vector2(stop_g) * tile_size) + tile_offset
				_open_backroom_stop()

		RoomPhase.BACKROOM_OUT:
			var b_dir: Vector2 = _active_backroom.branch_dir
			var step_grid := cur_grid + Vector2i(b_dir)
			head.position = (Vector2(step_grid) * tile_size) + tile_offset
			var exit_g: Vector2i = _active_backroom.exit_grid
			var exited: bool = (step_grid.y <= exit_g.y - 1) if b_dir == Vector2.UP else (step_grid.x >= exit_g.x)
			if exited:
				head.move_timer.stop()
				_handoff_to_next_garden(b_dir, 1, _active_backroom.shell_key, _active_backroom.parent_dir)


func _pan_camera(
	target_world_pos: Vector2,
	duration: float = 0.36,
	trans: Tween.TransitionType = Tween.TRANS_CUBIC,
	ease_type: Tween.EaseType = Tween.EASE_OUT
) -> void:
	if is_instance_valid(_cam_tween):
		_cam_tween.kill()
	var adjusted := target_world_pos + Vector2(0.0, _get_hud_vertical_shift(camera.zoom.x))
	_cam_tween = create_tween()
	_cam_tween.tween_property(camera, "global_position", adjusted, duration).set_trans(trans).set_ease(ease_type)

func _update_hallway_camera(delta: float) -> void:
	var target: Vector2
	var follow_rate: float = 9.0
	var mid_x: int = floori(grid_width / 2.0)
	var mid_y: int = floori(grid_height / 2.0)
	var lead_px: float = 4.5 * float(tile_size)

	match room_phase:
		RoomPhase.DRIVE_THRU_OUT:
			target = Vector2(head.position.x + lead_px, (float(mid_y) + 0.5) * tile_size)
		RoomPhase.BACK_COUNTER_OUT:
			target = Vector2(head.position.x - lead_px, (float(mid_y) + 0.5) * tile_size)
		RoomPhase.STRAW_BLAST:
			target = Vector2((float(mid_x) + 0.5) * tile_size, head.position.y - lead_px)
		RoomPhase.BACKROOM_OUT:
			if _active_backroom.is_empty():
				return
			var b_dir: Vector2 = _active_backroom.branch_dir
			target = head.position + (b_dir * (3.0 * float(tile_size)))
		_:
			return

	var desired := target + Vector2(0.0, _get_hud_vertical_shift(camera.zoom.x))
	var alpha: float = 1.0 - exp(-follow_rate * delta)
	camera.global_position = camera.global_position.lerp(desired, alpha)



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

func _get_arena_camera_frame(dims: Vector2i, origin_px: Vector2 = Vector2.ZERO) -> Dictionary:
	var arena_px := Vector2(dims) * float(tile_size)
	var vp := get_viewport_rect().size
	var usable_w := maxf(200.0, vp.x - (arena_padding * 2.0))
	var usable_h := maxf(200.0, vp.y - hud_bottom_margin - (arena_padding * 1.5))
	var fit_zoom := clampf(minf(usable_w / arena_px.x, usable_h / arena_px.y), min_camera_zoom, max_camera_zoom)
	var target_pos := origin_px + (arena_px * 0.5) + Vector2(0.0, _get_hud_vertical_shift(fit_zoom))
	return {"pos": target_pos, "zoom": Vector2(fit_zoom, fit_zoom)}


func center_camera_on_arena(instant: bool = true) -> void:
	if is_instance_valid(_cam_tween):
		_cam_tween.kill()
	var frame := _get_arena_camera_frame(Vector2i(grid_width, grid_height), Vector2.ZERO)
	if instant:
		camera.zoom = frame.zoom
		camera.global_position = frame.pos
		camera.reset_smoothing()
	else:
		_cam_tween = create_tween()
		_cam_tween.tween_property(camera, "zoom", frame.zoom, 0.25).set_trans(Tween.TRANS_SINE)
		_cam_tween.parallel().tween_property(camera, "global_position", frame.pos, 0.25).set_trans(Tween.TRANS_SINE)

func _try_start_boss_elevator_pan(depth: int, mid_x: int) -> void:
	if not boss_elevator_pan or _boss_pan_started or depth < boss_pan_start_tile:
		return
	_boss_pan_started = true
	var playable_half_h: float = ((get_viewport_rect().size.y - hud_bottom_margin) * 0.5) / maxf(0.1, camera.zoom.y)
	var arena_center_y: float = float(grid_height) * 0.5 * tile_size
	var boss_edge_y: float = float(grid_height + boss_hallway_len) * tile_size
	var target_y: float = maxf(arena_center_y, boss_edge_y - (playable_half_h * 0.65))
	var rem_tiles: int = maxi(1, boss_hallway_len - depth)
	var duration: float = maxf(0.35, float(rem_tiles) * boss_tick_speed)
	_pan_camera(
		Vector2((float(mid_x) + 0.5) * tile_size, target_y),
		duration,
		Tween.TRANS_SINE,
		Tween.EASE_IN_OUT
	)





func _open_back_counter_stop() -> void:
	var is_super: bool = GameManager.post_boss_super_doors
	var res: Dictionary = GameManager.apply_left_rock_removal(is_super)
	var dims := GameManager.get_standard_grid_dimensions()
	var prefix: String = "★ DOUBLE LEFT" if is_super else "LEFT"
	if bool(res.expanded):
		push_scaling_feed("%s: -%d ROCKS  |  ROOM %dx%d" % [prefix, int(res.removed), dims.x, dims.y], Color.GOLD if is_super else Color("#d39cff"))
	else:
		push_scaling_feed("%s: -%d ROCKS" % [prefix, int(res.removed)], Color.GOLD if is_super else Color("#d39cff"))
	play_screen_flash(Color.GOLD if is_super else Color("#b86bff"))
	update_hud()
	_on_back_counter_closed()


func _play_back_counter_toy_roll(won_toy: DrinkData) -> void:
	var result: Dictionary = {}
	if not is_instance_valid(_back_counter_icon):
		result = GameManager.claim_boss_toy(won_toy)
		push_scaling_feed(result.msg, result.color)
		return

	var icon := _back_counter_icon
	var reel_pool: Array[DrinkData] = []
	var tex_cache: Dictionary = {}
	for d: DrinkData in GameManager.drink_pool.all_drinks.values():
		if d.enabled and d.rarity == DrinkData.Rarity.COMMON:
			reel_pool.append(d)
			if d.icon_path != "" and ResourceLoader.exists(d.icon_path):
				tex_cache[d.id] = load(d.icon_path)

	var delays: Array[float] = [0.055, 0.06, 0.07, 0.08, 0.095, 0.11, 0.135, 0.165, 0.20]
	var last_id: StringName = &""
	for tick in range(delays.size()):
		if not is_instance_valid(icon) or is_game_over:
			return
		var candidates := reel_pool.filter(func(d: DrinkData):
			if d.id == last_id: return false
			if tick == delays.size() - 1 and d.id == won_toy.id: return false
			return true
		)
		var fake: DrinkData = candidates.pick_random() if not candidates.is_empty() else won_toy
		last_id = fake.id
		var tex: Texture2D = tex_cache.get(fake.id, null)
		icon.texture = tex
		icon.scale = _fit_sprite_scale(tex, 60.0)
		await get_tree().create_timer(delays[tick], false).timeout

	if not is_instance_valid(icon) or is_game_over:
		return

	# Touchdown reveal + claim
	var win_tex: Texture2D = tex_cache.get(won_toy.id, null)
	var win_scale := _fit_sprite_scale(win_tex, 72.0)
	icon.texture = win_tex

	result = GameManager.claim_boss_toy(won_toy)
	play_screen_flash(Color.GOLD)
	push_scaling_feed("★ MYSTERY TOY: %s! ★" % won_toy.display_name.to_upper(), Color.GOLD)
	update_hud()

	if is_instance_valid(_back_counter_booth):
		var booth := _back_counter_booth
		var orig_col := booth.color
		var bt := booth.create_tween()
		bt.tween_property(booth, "color", Color.GOLD, 0.08)
		bt.tween_property(booth, "color", orig_col, 0.35).set_delay(0.15)

	if is_instance_valid(_back_counter_label):
		_back_counter_label.text = won_toy.display_name.to_upper() + "!"
		_back_counter_label.add_theme_color_override("font_color", Color.GOLD)
		_back_counter_label.visible = true
		var lt := _back_counter_label.create_tween()
		lt.tween_property(_back_counter_label, "position:y", _back_counter_label.position.y - 12.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var pop := icon.create_tween()
	pop.tween_property(icon, "scale", win_scale * 1.38, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(icon, "scale", win_scale, 0.15).set_trans(Tween.TRANS_SINE)
	await pop.finished



func _on_back_counter_closed() -> void:
	_refresh_preview_shell(Vector2.LEFT)
	_open_hallway_gate(Vector2.LEFT)
	if is_instance_valid(_back_bar_rect):
		var bar := _back_bar_rect
		var bt := bar.create_tween()
		bt.tween_property(bar, "scale:y", 0.0, 0.16).set_trans(Tween.TRANS_SINE)
		bt.tween_callback(bar.hide)

	var out_speed: float = left_tick_speed * 0.15

	if is_instance_valid(_cam_tween):
		_cam_tween.kill()

	head.clear_input_queue()
	head.current_direction = Vector2.LEFT
	head.move_timer.wait_time = out_speed
	room_phase = RoomPhase.BACK_COUNTER_OUT
	_isolate_hallway_visuals(Vector2.LEFT)
	head.move_timer.start()


func _load_flip_texture(primary_path: String, fallback_path: String) -> Texture2D:
	if ResourceLoader.exists(primary_path):
		return load(primary_path)
	if ResourceLoader.exists(fallback_path):
		return load(fallback_path)
	return null


func _fit_sprite_scale(tex: Texture2D, target_px: float = 48.0) -> Vector2:
	if tex == null:
		return Vector2.ONE
	var max_dim: float = maxf(tex.get_size().x, tex.get_size().y)
	if max_dim <= 0.0:
		return Vector2.ONE
	var s: float = target_px / max_dim
	return Vector2(s, s)


func _open_drive_thru_stop() -> void:
	room_phase = RoomPhase.DRIVE_THRU_SHOP
	head.move_timer.stop()
	head.clear_input_queue()

	var is_super: bool = GameManager.post_boss_super_doors
	var res: Dictionary = GameManager.roll_drive_by_flip(is_super)

	if is_instance_valid(_cam_tween) and _cam_tween.is_running():
		await _cam_tween.finished
	else:
		await get_tree().create_timer(0.10, false).timeout
	if not is_instance_valid(self) or is_game_over:
		return

	await _play_drive_thru_coin_flip(res)
	if not is_instance_valid(self) or is_game_over:
		return

	await get_tree().create_timer(0.70, false).timeout
	if not is_instance_valid(self) or is_game_over:
		return

	_on_drive_thru_closed()


func _on_drive_thru_closed() -> void:
	_refresh_preview_shell(Vector2.RIGHT)
	_open_hallway_gate(Vector2.RIGHT)
	if is_instance_valid(_toll_bar_rect):
		var bar := _toll_bar_rect
		var bt := bar.create_tween()
		bt.tween_property(bar, "scale:y", 0.0, 0.16).set_trans(Tween.TRANS_SINE)
		bt.tween_callback(bar.hide)

	var out_speed: float = right_tick_speed * 0.25

	if is_instance_valid(_cam_tween):
		_cam_tween.kill()

	head.clear_input_queue()
	head.current_direction = Vector2.RIGHT
	head.move_timer.wait_time = out_speed
	room_phase = RoomPhase.DRIVE_THRU_OUT
	_isolate_hallway_visuals(Vector2.RIGHT)
	head.move_timer.start()


func _play_drive_thru_coin_flip(res: Dictionary) -> void:
	if not is_instance_valid(_drive_thru_coin):
		GameManager.commit_drive_by_flip(res)
		update_hud()
		return

	var won_toy: DrinkData = res.get("won_toy", null)
	var landed_toy: bool = won_toy != null
	var tint: Color = res.get("color", Color.GOLD)
	var readout: String = str(res.get("label", ""))

	var combo_tex := _load_flip_texture(FLIP_COMBO_ICON_PATH, FLIP_COMBO_FALLBACK_PATH)
	var toy_spin_tex := _load_flip_texture(MYSTERY_BOX_ICON_PATH, FLIP_FRUIT_FALLBACK_PATH)
	var win_tex: Texture2D = combo_tex
	if landed_toy and won_toy.icon_path != "" and ResourceLoader.exists(won_toy.icon_path):
		win_tex = load(won_toy.icon_path)
	elif landed_toy:
		win_tex = toy_spin_tex

	var combo_scale := _fit_sprite_scale(combo_tex, 60.0)
	var toy_spin_scale := _fit_sprite_scale(toy_spin_tex, 60.0)
	var win_scale := _fit_sprite_scale(win_tex, 72.0 if landed_toy else 60.0)

	var coin := _drive_thru_coin
	var base_y: float = coin.position.y
	var air_time: float = 0.69

	# 1. Anticipation crouch
	var prep := coin.create_tween()
	prep.tween_property(coin, "scale:y", combo_scale.y * 0.72, 0.09).set_trans(Tween.TRANS_SINE)
	await prep.finished
	if not is_instance_valid(coin):
		return

	# 2. High parabolic toss arc
	var arc := coin.create_tween()
	arc.tween_property(coin, "position:y", base_y - 68.0, air_time * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	arc.tween_property(coin, "position:y", base_y, air_time * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# 3. Decelerating flips (5 = Toy/Both, 6 = Combo Time)
	var total_flips: int = 5 if landed_toy else 6
	var weights: Array[float] = []
	var w_sum: float = 0.0
	for i in range(total_flips):
		var w: float = 0.65 + (float(i) * 0.28)
		weights.append(w)
		w_sum += w

	var spin := coin.create_tween()
	for i in range(1, total_flips + 1):
		var flip_dur: float = air_time * (weights[i - 1] / w_sum)
		var half_step: float = flip_dur * 0.5
		var show_toy_face: bool = (i % 2 == 1)
		var is_final: bool = (i == total_flips)
		var next_tex: Texture2D = win_tex if is_final else (toy_spin_tex if show_toy_face else combo_tex)
		var next_scale: Vector2 = win_scale if is_final else (toy_spin_scale if show_toy_face else combo_scale)

		spin.tween_property(coin, "scale:y", next_scale.y * 0.06, half_step)
		spin.tween_callback(func():
			if is_instance_valid(coin):
				coin.texture = next_tex
				coin.scale.x = next_scale.x
		)
		spin.tween_property(coin, "scale:y", next_scale.y, half_step)

	# 4. Touchdown commit, booth glow & readout
	spin.tween_callback(func():
		GameManager.commit_drive_by_flip(res)
		play_screen_flash(tint)
		push_scaling_feed("DRIVE-THRU: %s" % readout, tint)
		update_hud()
		if is_instance_valid(_drive_thru_booth):
			var booth := _drive_thru_booth
			var orig_col := booth.color
			var b_tween := booth.create_tween()
			b_tween.tween_property(booth, "color", tint, 0.08)
			b_tween.tween_property(booth, "color", orig_col, 0.35).set_delay(0.15)
		if is_instance_valid(_drive_thru_coin_label):
			_drive_thru_coin_label.text = readout
			_drive_thru_coin_label.add_theme_color_override("font_color", tint)
			_drive_thru_coin_label.visible = true
			var lt := _drive_thru_coin_label.create_tween()
			lt.tween_property(_drive_thru_coin_label, "position:y", _drive_thru_coin_label.position.y - 12.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
	spin.tween_property(coin, "scale", win_scale * 1.42, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	spin.tween_property(coin, "scale", win_scale, 0.14).set_trans(Tween.TRANS_SINE)

	await spin.finished






func _handoff_to_next_garden(
	entry_dir: Vector2,
	garden_delta: int,
	shell_key: Variant = null,
	cooldown_dir: Vector2 = Vector2.ZERO
) -> void:
	
	# Lock steering briefly while sliding through the doorway
	room_phase = RoomPhase.SEVERING
	combo_freeze_time_left = 0.0
	combo_timer.paused = false
	
	_clear_quest_pickups()
	_victory_apples.clear()
	_victory_apple_grid = Vector2i(-1, -1)
	_clear_exclamation_mark()
	if is_instance_valid(_cam_tween):
		_cam_tween.kill()

	var actual_shell_key: Variant = entry_dir if shell_key == null else shell_key
	var actual_cd_dir: Vector2 = entry_dir if cooldown_dir == Vector2.ZERO else cooldown_dir
	var next_dims := GameManager.get_preview_grid_dimensions(actual_cd_dir)
	var origin_grid: Vector2i = _preview_shells[actual_shell_key].origin_grid if _preview_shells.has(actual_shell_key) else _calc_preview_origin_grid(entry_dir, next_dims)
	var origin_px := Vector2(origin_grid) * float(tile_size)
	var frame := _get_arena_camera_frame(next_dims, origin_px)

	# 2. Slide 1 extra tile into the new room with velocity-matched deceleration
	var cam_dist: float = camera.global_position.distance_to(frame.pos)
	var cruise_px_s: float = float(tile_size) / 0.035 # ~915 px/s matches blast speed
	var down_slide: float = 0.38 if boss_elevator_pan else 0.52
	var slide_time: float = down_slide if entry_dir == Vector2.DOWN else clampf((2.0 * cam_dist) / cruise_px_s, 0.24, 0.55)
	var target_head_world := head.position + (entry_dir * float(tile_size))
	var t := create_tween()
	t.tween_property(camera, "global_position", frame.pos, slide_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(camera, "zoom", frame.zoom, slide_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(head, "position", target_head_world, slide_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if entry_dir == Vector2.DOWN and _preview_shells.has(Vector2.DOWN):
		var shell: Dictionary = _preview_shells[Vector2.DOWN]
		if is_instance_valid(shell.bg):
			t.parallel().tween_property(shell.bg, "modulate:a", 1.0, slide_time).set_trans(Tween.TRANS_SINE)
		if is_instance_valid(shell.border):
			t.parallel().tween_property(shell.border, "modulate:a", 1.0, slide_time).set_trans(Tween.TRANS_SINE)
	await t.finished

	# 3. INVISIBLE 1-FRAME ORIGIN REBASE BACK TO (0, 0)
	if is_instance_valid(_transition_visuals):
		_transition_visuals.queue_free()
		_transition_visuals = null
	_preview_shells.clear()
	_branch_configs.clear()
	_hallway_roots.clear()
	_active_backroom.clear()
	
	GameManager.current_garden = maxi(1, GameManager.current_garden + garden_delta)
	var entered_boss: bool = (actual_cd_dir == Vector2.DOWN)
	GameManager.record_exit_taken(actual_cd_dir)
	GameManager.post_boss_super_doors = false
	if entered_boss:
		GameManager.enter_boss_room()
	else:
		GameManager.clear_boss_room_state()
	GameManager.reset_for_new_garden()
	_recharge_all_abilities()

	# Reset per-garden state & visuals (since we no longer reload main.tscn)
	garden_complete_is_pending = false
	growth_progress = 0.0
	garden_elapsed_time = 0.0
	time_since_last_fruit = 0.0
	burrowed_this_garden = false
	moves_since_wall_wrap = 999
	moves_since_self_pass = 999
	severed_segments_this_garden = 0
	subspace_dive_cd = 0
	is_submerged = false
	is_skimming_tail = false
	skim_steps_counter = 0
	_locked_door_bonked = false
	manual_bites_this_garden = 0
	_lasso_recharge_bites = 0
	catdog_flip_cooldown_bites = 0
	catdog_phase_steps_left = 0
	growth_remainder = 0.0
	mini_streak_this_garden = 0
	flips_this_garden = 0
	time_since_flip = 999.0

	for piece in trail_pieces:
		if is_instance_valid(piece.node):
			piece.node.queue_free()
	trail_pieces.clear()

	update_grid_dimensions()
	update_boundary_visuals(true)
	boundary_indicator.modulate = Color("#ff4444") if entered_boss else Color.WHITE
	information_panel.reset_clear_visuals()

	# Shift head & camera by -origin_px on the exact same frame -> zero pop!
	head.position = target_head_world - origin_px
	head.current_direction = entry_dir
	head.clear_input_queue()
	camera.global_position = frame.pos - origin_px
	camera.zoom = frame.zoom
	camera.reset_smoothing()

	# 4. Protect a 4-tile runway directly in front of the snake's nose
	var entry_safe_zone: Array = []
	for step in range(1, 5):
		entry_safe_zone.append(head.position + (entry_dir * float(tile_size) * step))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			entry_safe_zone.append(head.position + (Vector2(dx, dy) * float(tile_size)))

	setup_initial_obstacles(entry_safe_zone)

	var pending_fruits: Array = entry_safe_zone.duplicate()
	for i in range(get_effective_max_fruits()):
		var pos := calculate_safe_spawn_position(pending_fruits)
		spawn_fruit(pos)
		pending_fruits.append(pos)
	update_fruit_prediction(pending_fruits)

	apply_persistent_upgrades()
	update_hud()

	# 5. Route-specific launch cadence (announce BEFORE settle_delay so you can read the Boss rule!)
	var settle_delay: float = 0.12 if entry_dir == Vector2.UP else (0.70 if entry_dir == Vector2.DOWN else 0.35)
	if entered_boss:
		var b_info: Dictionary = GameManager.get_boss_info(GameManager.active_boss_rule)
		push_scaling_feed("☠ BOSS: %s — %s" % [b_info.name, b_info.desc], Color("#ff5c5c"))
	elif GameManager.is_boss_door_locked_garden():
		var s_info: Dictionary = GameManager.get_boss_info(GameManager.upcoming_boss_rule)
		push_scaling_feed("⚠ BOSS NEXT! %s (%s)" % [s_info.name, s_info.desc], Color.ORANGE_RED)
	elif entry_dir != Vector2.UP:
		push_scaling_feed("GARDEN %d" % GameManager.current_garden, Color.WHITE)


	await get_tree().create_timer(settle_delay).timeout

	head.head_area.set_deferred("monitoring", true)
	room_phase = RoomPhase.PLAYING
	head.move_timer.start()








func _clear_exclamation_mark() -> void:
	if not is_instance_valid(_clear_exclamation):
		return
	var ex = _clear_exclamation
	_clear_exclamation = null
	var t = ex.create_tween()
	t.tween_property(ex, "scale", Vector2.ZERO, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(ex, "modulate:a", 0.0, 0.15)
	t.tween_callback(ex.queue_free)
	
	




func _make_spoil_box(bg: Color, border: Color, border_w: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(8)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


func _style_spoil_button(btn: Button, accent: Color, bg: Color) -> void:
	var normal := _make_spoil_box(bg, accent, 2, 12, 6)
	var hover := _make_spoil_box(bg.lightened(0.14), accent.lightened(0.2), 2, 12, 6)
	var pressed := _make_spoil_box(bg.darkened(0.15), accent, 2, 12, 6)
	var disabled_box := _make_spoil_box(bg.darkened(0.25), accent.darkened(0.45), 2, 12, 6)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled_box)
	btn.add_theme_color_override("font_disabled_color", Color(1.0, 1.0, 1.0, 0.45))


func _open_boss_oc_stop() -> void:
	room_phase = RoomPhase.BOSS_OC_SHOP
	head.move_timer.stop()
	head.clear_input_queue()

	if is_instance_valid(_cam_tween) and _cam_tween.is_running():
		await _cam_tween.finished
	else:
		await get_tree().create_timer(0.10, false).timeout
	if not is_instance_valid(self) or is_game_over:
		return

	# First time arriving with the Valve: install it & power on the OC Machine
	if GameManager.has_valve and not GameManager.oc_machine_unlocked:
		GameManager.install_valve()
		play_screen_flash(Color.GOLD)
		push_scaling_feed("★ VALVE INSTALLED — OC MACHINE ONLINE!", Color.GOLD, 26)
		if is_instance_valid(_boss_oc_machine):
			var mt := _boss_oc_machine.create_tween()
			mt.tween_property(_boss_oc_machine, "color", Color.GOLD, 0.14)
			mt.tween_property(_boss_oc_machine, "color", Color("#b86bff"), 0.30)
		if is_instance_valid(_boss_oc_label):
			_boss_oc_label.text = "OC ONLINE!"
			_boss_oc_label.add_theme_color_override("font_color", Color.GOLD)
		await get_tree().create_timer(0.55, false).timeout
		if not is_instance_valid(self) or is_game_over:
			return

	var upgradable: Array[DrinkSlot] = GameManager.get_upgradable_drinks()
	if upgradable.is_empty():
		GameManager.add_armor(1)
		information_panel.play_armor_gain_pop(1)
		play_screen_flash(Color.SKY_BLUE)
		var msg: String = "OC MACHINE: ALL TOYS OC'D (+1 ARMOR)" if not GameManager.tray.is_empty() else "OC MACHINE: NO TOYS YET (+1 ARMOR)"
		push_scaling_feed(msg, Color.SKY_BLUE)
		update_hud()
		await get_tree().create_timer(0.45, false).timeout
		if not is_instance_valid(self) or is_game_over:
			return
		_on_boss_oc_closed()
		return

	_open_boss_oc_overlay(upgradable)


func _open_boss_oc_overlay(upgradable: Array[DrinkSlot]) -> void:
	_boss_oc_slots = upgradable
	_spoil_input_locked = true

	if is_instance_valid(_boss_pick_overlay):
		_boss_pick_overlay.queue_free()

	_boss_pick_overlay = CanvasLayer.new()
	_boss_pick_overlay.layer = 20
	add_child(_boss_pick_overlay)

	var root_fade := Control.new()
	root_fade.name = "RootFade"
	root_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_fade.modulate.a = 0.0
	_boss_pick_overlay.add_child(root_fade)

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.03, 0.08, 0.84)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_fade.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 12.0
	center.offset_bottom = -hud_bottom_margin
	root_fade.add_child(center)

	var compact_oc: bool = upgradable.size() > 3
	var dense_oc: bool = upgradable.size() > 6

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(960, 0)
	panel.add_theme_stylebox_override("panel", _make_spoil_box(Color("#151320"), Color("#b86bff"), 2, 24, 18 if dense_oc else 22))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14 if dense_oc else 18)
	panel.add_child(vb)

	var title := Label.new()
	title.text = "OVERCLOCK MACHINE — PICK 1 TOY TO JUICE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FEED_FONT)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color.GOLD)
	vb.add_child(title)

	var hint := Label.new()
	hint.text = "CLICK OR PRESS [SPACE / 1]" if upgradable.size() == 1 else "CLICK OR PRESS [1-%d]" % mini(9, upgradable.size())
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_override("font", FEED_FONT)
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color("#a9b3c9"))
	vb.add_child(hint)

	var per_row: int = 3
	var card_w: float = 460.0 if upgradable.size() == 1 else (420.0 if upgradable.size() == 2 else 292.0)
	var u_icon_px: float = 38.0 if dense_oc else (44.0 if compact_oc else 56.0)
	var u_name_sz: int = 15 if compact_oc else 18
	var u_desc_sz: int = 12 if dense_oc else (13 if compact_oc else 14)
	var u_btn_h: float = 30.0 if dense_oc else (34.0 if compact_oc else 38.0)
	var pad_x: int = 12 if dense_oc else (14 if compact_oc else 18)
	var pad_y: int = 10 if dense_oc else (12 if compact_oc else 14)

	var row_count: int = ceili(float(upgradable.size()) / float(per_row))
	for r in range(row_count):
		var up_row := HBoxContainer.new()
		up_row.alignment = BoxContainer.ALIGNMENT_CENTER
		up_row.add_theme_constant_override("separation", 12)
		vb.add_child(up_row)

		var start_idx: int = r * per_row
		var end_idx: int = mini(start_idx + per_row, upgradable.size())
		for idx in range(start_idx, end_idx):
			var slot: DrinkSlot = upgradable[idx]

			var u_card := PanelContainer.new()
			u_card.custom_minimum_size = Vector2(card_w, 0)
			u_card.add_theme_stylebox_override("panel", _make_spoil_box(Color("#1f182b"), Color("#8e54e9"), 2, pad_x, pad_y))
			up_row.add_child(u_card)

			var uv := VBoxContainer.new()
			uv.alignment = BoxContainer.ALIGNMENT_CENTER
			uv.add_theme_constant_override("separation", 6 if dense_oc else 8)
			u_card.add_child(uv)

			var top_bar := HBoxContainer.new()
			top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
			top_bar.add_theme_constant_override("separation", 10)
			uv.add_child(top_bar)

			if slot.data.icon_path != "" and ResourceLoader.exists(slot.data.icon_path):
				var u_ic := TextureRect.new()
				u_ic.custom_minimum_size = Vector2(u_icon_px, u_icon_px)
				u_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				u_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				u_ic.texture = load(slot.data.icon_path)
				top_bar.add_child(u_ic)

			var u_name := Label.new()
			u_name.text = "%s -> OC" % slot.data.display_name.to_upper()
			u_name.add_theme_font_size_override("font_size", u_name_sz)
			u_name.add_theme_color_override("font_color", Color.GOLD)
			top_bar.add_child(u_name)

			var u_desc := Label.new()
			u_desc.text = GameManager.get_next_oc_desc(slot)
			u_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			u_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			u_desc.add_theme_font_size_override("font_size", u_desc_sz)
			u_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
			uv.add_child(u_desc)

			var ub := Button.new()
			ub.focus_mode = Control.FOCUS_NONE
			ub.text = "[%d] OVERCLOCK" % (idx + 1) if idx < 9 else "OVERCLOCK"
			ub.custom_minimum_size = Vector2(0, u_btn_h)
			ub.add_theme_font_size_override("font_size", 12 if dense_oc else 14)
			_style_spoil_button(ub, Color.GOLD, Color("#2d2415"))
			ub.pressed.connect(_on_boss_oc_slot_chosen.bind(slot))
			uv.add_child(ub)

	var ft := root_fade.create_tween()
	ft.tween_property(root_fade, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_SINE)
	await get_tree().create_timer(0.18, false).timeout
	if is_instance_valid(self):
		_spoil_input_locked = false


func _on_boss_oc_slot_chosen(slot: DrinkSlot) -> void:
	if room_phase != RoomPhase.BOSS_OC_SHOP or _spoil_input_locked:
		return
	_spoil_input_locked = true
	_boss_oc_slots.clear()
	GameManager.upgrade_held_toy(slot)
	await _close_boss_oc_overlay()
	if not is_instance_valid(self) or is_game_over:
		return
	_on_boss_oc_closed()


func _close_boss_oc_overlay() -> void:
	if is_instance_valid(_boss_pick_overlay):
		var ov := _boss_pick_overlay
		var rf := ov.get_node_or_null("RootFade")
		if is_instance_valid(rf):
			var ft := rf.create_tween()
			ft.tween_property(rf, "modulate:a", 0.0, 0.16).set_trans(Tween.TRANS_SINE)
			await ft.finished
		if is_instance_valid(ov):
			ov.queue_free()
		_boss_pick_overlay = null
	update_hud()


func _on_boss_oc_closed() -> void:
	if is_instance_valid(_boss_oc_bar_rect):
		var bar := _boss_oc_bar_rect
		var bt := bar.create_tween()
		bt.tween_property(bar, "scale:x", 0.0, 0.16).set_trans(Tween.TRANS_SINE)
		bt.tween_callback(bar.hide)

	var out_speed: float = boss_tick_speed * 0.45
	var b_stop: int = _get_boss_oc_stop()
	var rem_tiles: int = maxi(1, boss_hallway_len - b_stop)
	var mid_x: int = floori(grid_width / 2.0)
	var playable_half_h: float = ((get_viewport_rect().size.y - hud_bottom_margin) * 0.5) / maxf(0.1, camera.zoom.y)
	var boss_edge_y: float = float(grid_height + boss_hallway_len) * tile_size
	_pan_camera(
		Vector2((float(mid_x) + 0.5) * tile_size, boss_edge_y - (playable_half_h * 0.55)),
		maxf(0.24, float(rem_tiles) * out_speed),
		Tween.TRANS_SINE,
		Tween.EASE_IN
	)

	head.clear_input_queue()
	head.current_direction = Vector2.DOWN
	head.move_timer.wait_time = out_speed
	room_phase = RoomPhase.BOSS_DOWN_OUT
	_isolate_hallway_visuals(Vector2.DOWN)
	head.move_timer.start()





func _spawn_multiball_minis(origin_pos: Vector2, count: int) -> void:
	var origin_grid := Vector2i((origin_pos - tile_offset) / tile_size)
	var spawned := 0
	for r in range(1, 5):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if spawned >= count:
					return
				var gp := origin_grid + Vector2i(dx, dy)
				if gp.x < 0 or gp.x >= grid_width or gp.y < 0 or gp.y >= grid_height:
					continue
				var wp := (Vector2(gp) * tile_size) + tile_offset
				if is_any_body_part_at(wp) or positions_are_equal(head.global_position, wp):
					continue
				var blocked := false
				for rk in spawned_obstacles:
					if is_instance_valid(rk) and positions_are_equal(rk.position, wp):
						blocked = true
						break
				for fr in get_tree().get_nodes_in_group("fruits"):
					if is_instance_valid(fr) and positions_are_equal(fr.position, wp):
						blocked = true
						break
				if not blocked:
					var mf := fruit_scene.instantiate()
					mf.set_meta("is_mini_fruit", true)
					mf.scale = Vector2(0.75, 0.75)
					mf.add_to_group("fruits")
					mf.position = wp
					apply_fruit_pickup_area(mf)
					call_deferred("add_child", mf)
					spawned += 1


func _trigger_rook_cross(origin_pos: Vector2) -> void:
	var cp_oc: int = GameManager.get_drink_oc_level(&"cherry_pie")
	if cp_oc < 1:
		return
	var origin_grid := Vector2i((origin_pos - tile_offset) / tile_size)
	var max_dist: int = maxi(grid_width, grid_height)
	var dirs: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	if cp_oc >= 2:
		dirs.append_array([Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)])

	var live_fruits := get_tree().get_nodes_in_group("fruits").filter(
	func(f): return is_instance_valid(f) and not f.is_queued_for_deletion()
	)
	for d: Vector2i in dirs:
		for step in range(1, max_dist + 1):
			var gp := origin_grid + (d * step)
			if gp.x < 0 or gp.x >= grid_width or gp.y < 0 or gp.y >= grid_height:
				break
			var wp := (Vector2(gp) * tile_size) + tile_offset
			for f in live_fruits:
				if is_instance_valid(f) and not f.is_queued_for_deletion() and positions_are_equal(f.position, wp):
					on_snake_ate_food(f, false, true)

func check_forked_tongue() -> void:
	var fp_oc: int = GameManager.get_drink_oc_level(&"fruit_punch")
	if room_phase != RoomPhase.PLAYING or fp_oc < 1:
		return
	var pierce: bool = fp_oc >= 2
	var reach: int = maxi(grid_width, grid_height) if fp_oc >= 2 else 4
	var head_grid := Vector2i((head.global_position - tile_offset) / tile_size)
	var dir := Vector2i(head.current_direction)
	var live_fruits := get_tree().get_nodes_in_group("fruits").filter(
		func(f): return is_instance_valid(f) and not f.is_queued_for_deletion()
	)
	var passed_rock := false
	for step in range(1, reach + 1):
		var gp := head_grid + (dir * step)
		if gp.x < 0 or gp.x >= grid_width or gp.y < 0 or gp.y >= grid_height:
			break
		var wp := (Vector2(gp) * tile_size) + tile_offset
		for rk in spawned_obstacles:
			if is_instance_valid(rk) and positions_are_equal(rk.position, wp):
				if not pierce:
					return
				passed_rock = true
				break
		for f in live_fruits:
			if is_instance_valid(f) and not f.is_queued_for_deletion() and positions_are_equal(f.position, wp):
				var free_tail: bool = (fp_oc >= 2 and step > 4)
				GameManager.add_badge_progress(&"fruit_punch", 1.0, 1)
				if passed_rock:
					GameManager.add_badge_progress(&"fruit_punch", 1.0, 2)
				on_snake_ate_food(f, true, false, free_tail)
				return


func sweep_row_fruits(row_y: int) -> void:
	var live_fruits := get_tree().get_nodes_in_group("fruits").filter(
		func(f): return is_instance_valid(f) and not f.is_queued_for_deletion()
	)
	for f in live_fruits:
		var fg := Vector2i((f.position - tile_offset) / tile_size)
		if fg.y == row_y:
			on_snake_ate_food(f, false, true)


func clear_rock_at_pos(world_pos: Vector2) -> void:
	for rk in spawned_obstacles:
		if is_instance_valid(rk) and positions_are_equal(rk.position, world_pos):
			destroy_obstacle(rk)
			return
		





func _clear_quest_pickups() -> void:
	for entry in _quest_pickups.values():
		var n = entry.get("node")
		if is_instance_valid(n):
			n.queue_free()
	_quest_pickups.clear()


func _find_free_center_pickup_grid() -> Vector2i:
	var mid_x: int = floori(grid_width / 2.0)
	var mid_y: int = floori(grid_height / 2.0)
	var head_grid := Vector2i((head.position - tile_offset) / tile_size)
	for r in range(0, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var gp := Vector2i(mid_x + dx, mid_y + dy)
				if gp.x <= 1 or gp.x >= grid_width - 2 or gp.y <= 1 or gp.y >= grid_height - 2:
					continue
				if gp == head_grid or _quest_pickups.has(gp):
					continue
				return gp
	return Vector2i(mid_x, mid_y)

func _spawn_pending_quest_pickups() -> bool:
	_clear_quest_pickups()
	var drops: Array[Dictionary] = GameManager.collect_pending_arena_drops()
	if drops.is_empty():
		return false

	for drop: Dictionary in drops:
		var gp := _find_free_center_pickup_grid()
		var holder := Node2D.new()
		holder.position = (Vector2(gp) * tile_size) + tile_offset
		holder.z_index = 6

		var tint: Color = drop.get("color", Color.GOLD)
		var glow := ColorRect.new()
		glow.color = Color(tint.r, tint.g, tint.b, 0.28)
		glow.size = Vector2(tile_size * 1.4, tile_size * 1.4)
		glow.position = -glow.size * 0.5
		holder.add_child(glow)

		var tex := _load_flip_texture(str(drop.get("icon_path", VALVE_ICON_PATH)), VALVE_FALLBACK_PATH)
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.scale = _fit_sprite_scale(tex, 38.0)
		holder.add_child(spr)

		var lbl := Label.new()
		lbl.text = str(drop.get("name", "ITEM"))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.size = Vector2(200.0, 20.0)
		lbl.position = Vector2(-100.0, -40.0)
		lbl.add_theme_font_override("font", FEED_FONT)
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", tint)
		lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		lbl.add_theme_constant_override("outline_size", 3)
		holder.add_child(lbl)

		add_child(holder)

		holder.scale = Vector2.ZERO
		var pop := holder.create_tween()
		pop.tween_property(holder, "scale", Vector2(1.18, 1.18), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pop.tween_property(holder, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_SINE)

		var bob := spr.create_tween().set_loops()
		bob.tween_property(spr, "position:y", -5.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		bob.tween_property(spr, "position:y", 2.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

		_quest_pickups[gp] = {"node": holder, "data": drop}

	return true


func _check_quest_pickup_at(grid_pos: Vector2i) -> void:
	if not _quest_pickups.has(grid_pos):
		return
	var entry: Dictionary = _quest_pickups[grid_pos]
	_quest_pickups.erase(grid_pos)

	var node: Node2D = entry.get("node")
	var data: Dictionary = entry.get("data", {})
	if is_instance_valid(node):
		var t := node.create_tween()
		t.tween_property(node, "scale", Vector2(1.4, 1.4), 0.10).set_trans(Tween.TRANS_BACK)
		t.parallel().tween_property(node, "modulate:a", 0.0, 0.14)
		t.tween_callback(node.queue_free)

	var kind: String = str(data.get("kind", ""))
	var item_id: StringName = data.get("id", &"")
	var tint: Color = data.get("color", Color.GOLD)
	GameManager.pickup_quest_item(kind, item_id)
	play_screen_flash(tint)

	if kind == "valve":
		push_scaling_feed("★ MISSING VALVE ACQUIRED! BRING DOWN TO OC MACHINE", Color.GOLD, 26)
	elif kind == "key":
		push_scaling_feed("★ %s! TIME THE TURN IN THE HALLWAY" % str(data.get("name", "KEY")), tint, 24)
		_refresh_branch_padlock_visuals()
	elif kind == "scale":
		push_scaling_feed("★ %s! RETURN TO ITS MANAGER" % str(data.get("name", "SCALE")), Color.GOLD, 24)
		_refresh_branch_padlock_visuals()
	update_hud()

func _build_quest_pocket_hud() -> void:
	if is_instance_valid(_quest_pocket):
		_quest_pocket.queue_free()
	_quest_pocket = VBoxContainer.new()
	_quest_pocket.name = "QuestPocket"
	_quest_pocket.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_quest_pocket.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_quest_pocket.alignment = BoxContainer.ALIGNMENT_END
	_quest_pocket.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_pocket.add_theme_constant_override("separation", 8)
	_quest_pocket.offset_right = -64.0
	_quest_pocket.offset_left = -(64.0 + 58.0)
	_quest_pocket.offset_bottom = -(hud_bottom_margin + 48.0)
	_quest_pocket.offset_top = -(hud_bottom_margin + 48.0)
	$UI.add_child(_quest_pocket)
	# Keep at the exact same UI layer as AbilityHotbar so EndOfRunScreen always draws on top
	$UI.move_child(_quest_pocket, ability_hotbar.get_index() + 1)


func _update_quest_pocket_hud() -> void:
	if not is_instance_valid(_quest_pocket):
		return
	for c in _quest_pocket.get_children():
		c.queue_free()

	var items: Array[Dictionary] = GameManager.get_held_quest_items()
	_quest_pocket.visible = not items.is_empty()
	if items.is_empty():
		return

	var slot_px: float = 58.0
	var gap_px: float = 8.0
	var bottom_pad: float = hud_bottom_margin + 48.0
	var total_h: float = (slot_px * items.size()) + (gap_px * (items.size() - 1))
	_quest_pocket.offset_bottom = -bottom_pad
	_quest_pocket.offset_top = -(bottom_pad + total_h)

	for item: Dictionary in items:
		var col: Color = item.get("color", Color.GOLD)
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(slot_px, slot_px)
		panel.tooltip_text = str(item.get("name", ""))
		panel.add_theme_stylebox_override("panel", _make_spoil_box(Color("#1d1724"), col, 2, 4, 4))
		_quest_pocket.add_child(panel)

		var holder := Control.new()
		holder.custom_minimum_size = Vector2(46, 46)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(holder)

		var icon := TextureRect.new()
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = _load_flip_texture(str(item.get("icon_path", VALVE_ICON_PATH)), VALVE_FALLBACK_PATH)
		holder.add_child(icon)

		var tag_lbl := Label.new()
		tag_lbl.text = str(item.get("tag", ""))
		tag_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		tag_lbl.offset_top = -14.0
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_lbl.add_theme_font_override("font", FEED_FONT)
		tag_lbl.add_theme_font_size_override("font_size", 10)
		tag_lbl.add_theme_color_override("font_color", col)
		tag_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		tag_lbl.add_theme_constant_override("outline_size", 3)
		holder.add_child(tag_lbl)

func _build_backroom_branch(parent: Node2D, parent_dir: Vector2, manager_id: StringName, anchor_grid: Vector2i) -> void:
	var def: Dictionary = GameManager.MANAGER_DEFS[manager_id]
	var b_dir: Vector2 = def.branch_dir
	var tint: Color = def.color
	var shell_key: StringName = StringName(str(manager_id) + "_backroom")
	var next_dims: Vector2i = GameManager.get_standard_grid_dimensions()
	var n_mid_x: int = floori(next_dims.x / 2.0)
	var n_mid_y: int = floori(next_dims.y / 2.0)

	var lane_rect := ColorRect.new()
	lane_rect.color = Color("#181322")
	var padlock_rect := ColorRect.new()
	var booth_rect := ColorRect.new()
	booth_rect.color = tint
	var gate_rect := ColorRect.new()
	gate_rect.color = Color("#6b7280")
	var tag_lbl := Label.new()

	var start_grid: Vector2i
	var stop_grid: Vector2i
	var exit_grid: Vector2i
	var origin_grid: Vector2i
	var junc_min: int
	var junc_max: int

	if b_dir == Vector2.UP:
		# Branches UP from Left or Right hallway (anchor_grid = (junc_x, mid_y - 1))
		junc_min = anchor_grid.x - 3
		junc_max = anchor_grid.x + 2
		start_grid = Vector2i(anchor_grid.x, anchor_grid.y - 1)
		stop_grid = Vector2i(anchor_grid.x, anchor_grid.y - BACKROOM_STOP_TILES)
		exit_grid = Vector2i(anchor_grid.x, anchor_grid.y - BACKROOM_TOTAL_TILES)
		origin_grid = Vector2i(anchor_grid.x - n_mid_x, anchor_grid.y - BACKROOM_TOTAL_TILES - next_dims.y)

		lane_rect.position = Vector2(float(anchor_grid.x - 1) * tile_size, float(anchor_grid.y - BACKROOM_TOTAL_TILES) * tile_size)
		lane_rect.size = Vector2(3.0 * tile_size, float(BACKROOM_TOTAL_TILES) * tile_size)

		padlock_rect.position = Vector2(float(anchor_grid.x - 1) * tile_size, float(anchor_grid.y) * tile_size - 8.0)
		padlock_rect.size = Vector2(3.0 * tile_size, 10.0)

		booth_rect.position = Vector2(float(anchor_grid.x + 2) * tile_size, float(stop_grid.y - 1) * tile_size)
		booth_rect.size = Vector2(2.0 * tile_size, 3.0 * tile_size)

		gate_rect.position = Vector2(float(anchor_grid.x - 1) * tile_size, float(anchor_grid.y - BACKROOM_TOTAL_TILES) * tile_size)
		gate_rect.size = Vector2(3.0 * tile_size, 10.0)

		tag_lbl.position = padlock_rect.position + Vector2(-42.0, -34.0)
	else:
		# Branches RIGHT from Up Straw (anchor_grid = (mid_x, junc_y))
		junc_min = anchor_grid.y - 3
		junc_max = anchor_grid.y + 2
		start_grid = Vector2i(anchor_grid.x + 1, anchor_grid.y)
		stop_grid = Vector2i(anchor_grid.x + BACKROOM_STOP_TILES, anchor_grid.y)
		exit_grid = Vector2i(anchor_grid.x + BACKROOM_TOTAL_TILES + 1, anchor_grid.y)
		origin_grid = Vector2i(anchor_grid.x + 1 + BACKROOM_TOTAL_TILES, anchor_grid.y - n_mid_y)

		lane_rect.position = Vector2(float(anchor_grid.x + 1) * tile_size, float(anchor_grid.y - 1) * tile_size)
		lane_rect.size = Vector2(float(BACKROOM_TOTAL_TILES) * tile_size, 3.0 * tile_size)

		padlock_rect.position = Vector2(float(anchor_grid.x + 1) * tile_size - 2.0, float(anchor_grid.y - 1) * tile_size)
		padlock_rect.size = Vector2(10.0, 3.0 * tile_size)

		booth_rect.position = Vector2(float(stop_grid.x - 1) * tile_size, float(anchor_grid.y - 2) * tile_size)
		booth_rect.size = Vector2(3.0 * tile_size, 2.0 * tile_size)

		gate_rect.position = Vector2(float(anchor_grid.x + 1 + BACKROOM_TOTAL_TILES) * tile_size - 6.0, float(anchor_grid.y - 1) * tile_size)
		gate_rect.size = Vector2(10.0, 3.0 * tile_size)

		tag_lbl.position = padlock_rect.position + Vector2(16.0, 34.0)

	parent.add_child(lane_rect)
	parent.add_child(booth_rect)
	parent.add_child(padlock_rect)
	parent.add_child(gate_rect)

	tag_lbl.add_theme_font_override("font", FEED_FONT)
	tag_lbl.add_theme_font_size_override("font_size", 18)
	tag_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	tag_lbl.add_theme_constant_override("outline_size", 3)
	parent.add_child(tag_lbl)

	# Manager nameplate inside the backroom
	var mgr_lbl := Label.new()
	mgr_lbl.text = str(def.name)
	mgr_lbl.position = booth_rect.position + Vector2(0.0, -28.0)
	mgr_lbl.add_theme_font_override("font", FEED_FONT)
	mgr_lbl.add_theme_font_size_override("font_size", 22)
	mgr_lbl.add_theme_color_override("font_color", tint)
	mgr_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	mgr_lbl.add_theme_constant_override("outline_size", 3)
	parent.add_child(mgr_lbl)

	# Direct back-exit preview shell into the next garden (zero backtracking!)
	var origin_px := Vector2(origin_grid) * float(tile_size)
	var size_px := Vector2(next_dims) * float(tile_size)
	var bg := ColorRect.new()
	bg.color = background_rect.color
	bg.position = origin_px
	bg.size = size_px
	parent.add_child(bg)

	var border := ReferenceRect.new()
	border.border_color = boundary_indicator.border_color if ("border_color" in boundary_indicator) else Color(1.0, 1.0, 1.0, 0.35)
	border.border_width = boundary_indicator.border_width if ("border_width" in boundary_indicator) else 2.0
	border.editor_only = false
	border.position = origin_px
	border.size = size_px
	parent.add_child(border)

	_preview_shells[shell_key] = {
		"bg": bg,
		"border": border,
		"gate": gate_rect,
		"origin_grid": origin_grid,
	}

	_branch_configs[parent_dir] = {
		"manager_id": manager_id,
		"parent_dir": parent_dir,
		"branch_dir": b_dir,
		"shell_key": shell_key,
		"junc_min": junc_min,
		"junc_max": junc_max,
		"start_grid": start_grid,
		"stop_grid": stop_grid,
		"exit_grid": exit_grid,
		"padlock_rect": padlock_rect,
		"tag_lbl": tag_lbl,
		"booth_rect": booth_rect,
	}
	_refresh_branch_padlock_visuals()


func _refresh_branch_padlock_visuals() -> void:
	for cfg: Dictionary in _branch_configs.values():
		var mid: StringName = cfg.manager_id
		var pad: ColorRect = cfg.padlock_rect
		var lbl: Label = cfg.tag_lbl
		if not is_instance_valid(pad) or not is_instance_valid(lbl):
			continue
		var dir_word: String = "HOLD UP!" if cfg.branch_dir == Vector2.UP else "HOLD RIGHT!"
		if GameManager.has_actionable_backroom_item(mid):
			pad.color = Color.GOLD
			lbl.text = "★ %s" % dir_word
			lbl.add_theme_color_override("font_color", Color.GOLD)
		elif GameManager.is_manager_freed(mid):
			pad.color = Color(1.0, 0.85, 0.2, 0.45)
			lbl.text = "FREED (%s)" % dir_word
			lbl.add_theme_color_override("font_color", Color("#ffd166"))
		elif GameManager.is_backroom_accessible(mid):
			pad.color = Color(0.45, 0.9, 0.65, 0.55)
			lbl.text = "OPEN (%s)" % dir_word
			lbl.add_theme_color_override("font_color", Color("#98ff98"))
		else:
			pad.color = Color("#ff4444")
			lbl.text = "LOCKED"
			lbl.add_theme_color_override("font_color", Color("#ff7b7b"))


func _is_dir_held(d: Vector2) -> bool:
	if d == Vector2.UP:
		return Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	if d == Vector2.DOWN:
		return Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	if d == Vector2.LEFT:
		return Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	if d == Vector2.RIGHT:
		return Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	return false


func _wants_branch(branch_dir: Vector2) -> bool:
	return _is_dir_held(branch_dir) or (_branch_tap_timer > 0.0 and _branch_tap_dir == branch_dir)


func _try_divert_to_backroom(parent_dir: Vector2, cur_grid: Vector2i) -> bool:
	if not _branch_configs.has(parent_dir):
		return false
	var cfg: Dictionary = _branch_configs[parent_dir]
	var axis_val: int = cur_grid.y if parent_dir == Vector2.UP else cur_grid.x
	if axis_val < int(cfg.junc_min) or axis_val > int(cfg.junc_max):
		return false
	if not _wants_branch(cfg.branch_dir):
		return false

	var mid: StringName = cfg.manager_id
	if not GameManager.is_backroom_accessible(mid):
		if not _branch_bonked:
			_branch_bonked = true
			var def: Dictionary = GameManager.MANAGER_DEFS[mid]
			push_scaling_feed(str(def.locked_whisper), Color("#ff8a8a"), 20)
			if is_instance_valid(cfg.padlock_rect):
				var p: ColorRect = cfg.padlock_rect
				var pt := p.create_tween()
				pt.tween_property(p, "color", Color.WHITE, 0.07)
				pt.tween_property(p, "color", Color("#ff4444"), 0.18)
		return false

	# Clean ZNS-style diversion!
	_branch_tap_timer = 0.0
	_branch_tap_dir = Vector2.ZERO
	_active_backroom = cfg
	room_phase = RoomPhase.BACKROOM_IN
	if _preview_shells.has(parent_dir):
		var p_shell: Dictionary = _preview_shells[parent_dir]
		if is_instance_valid(p_shell.bg):
			p_shell.bg.visible = false
		if is_instance_valid(p_shell.border):
			p_shell.border.visible = false
	head.clear_input_queue()
	head.current_direction = cfg.branch_dir
	head.move_timer.wait_time = BACKROOM_TICK_IN
	head.position = (Vector2(cfg.start_grid) * tile_size) + tile_offset

	if is_instance_valid(cfg.padlock_rect):
		var bar: ColorRect = cfg.padlock_rect
		var bt := bar.create_tween()
		bt.tween_property(bar, "modulate:a", 0.0, 0.14)
		bt.tween_callback(bar.hide)

	var stop_px := (Vector2(cfg.stop_grid) * tile_size) + tile_offset
	_pan_camera(stop_px, 0.36)
	return true


func _open_backroom_stop() -> void:
	room_phase = RoomPhase.BACKROOM_STOP
	head.move_timer.stop()
	head.clear_input_queue()

	if is_instance_valid(_cam_tween) and _cam_tween.is_running():
		await _cam_tween.finished
	else:
		await get_tree().create_timer(0.10, false).timeout
	if not is_instance_valid(self) or is_game_over:
		return

	var mid: StringName = _active_backroom.manager_id
	var m: Dictionary = GameManager.managers[mid]
	var def: Dictionary = GameManager.MANAGER_DEFS[mid]
	var tint: Color = def.color

	# Case 1: First-time Key turn-in -> Lore + Choice (+1 Max Fruit OR Favorite Toy)
	if not bool(m.backroom_unlocked) and bool(m.has_key):
		GameManager.unlock_manager_backroom(mid)
		play_screen_flash(tint)
		update_hud()
		_open_manager_key_overlay(mid)
		return

	# Case 2: Scale turn-in -> Free Manager + Permanent Hallway Upgrade!
	if bool(m.has_scale) and not bool(m.freed):
		var all_free: bool = GameManager.free_manager(mid)
		play_screen_flash(Color.GOLD)
		update_hud()
		_open_manager_freed_overlay(mid, all_free)
		return

	# Case 3: Casual drop-in (already unlocked, waiting on Scale or already freed)
	var line: String = str(def.freed_line) if bool(m.freed) else str(def.waiting_line)
	push_scaling_feed(line, tint, 22)
	play_screen_flash(tint)
	await get_tree().create_timer(0.55, false).timeout
	if not is_instance_valid(self) or is_game_over:
		return
	_exit_backroom()


func _open_manager_key_overlay(mid: StringName) -> void:
	var def: Dictionary = GameManager.MANAGER_DEFS[mid]
	var fav_id: StringName = def.fav_toy
	var fav_data: DrinkData = GameManager.drink_pool.get_drink(fav_id)
	var existing_slot: DrinkSlot = GameManager.get_drink_slot(fav_id)

	var opt2_title: String
	var opt2_desc: String
	var opt2_fn: Callable
	if fav_data != null and existing_slot == null:
		opt2_title = "[2] CLAIM %s" % fav_data.display_name.to_upper()
		opt2_desc = fav_data.base_desc
		opt2_fn = func():
			GameManager.claim_boss_toy(fav_data, -1)
			push_scaling_feed("%s GIFTED %s!" % [def.name, fav_data.display_name.to_upper()], Color.GOLD)
			_finish_backroom_choice()
	elif fav_data != null and existing_slot.oc_level < GameManager.MAX_TOY_OC_LEVEL:
		opt2_title = "[2] OVERCLOCK %s" % fav_data.display_name.to_upper()
		opt2_desc = GameManager.get_next_oc_desc(existing_slot)
		opt2_fn = func():
			GameManager.upgrade_held_toy(existing_slot)
			_finish_backroom_choice()
	else:
		opt2_title = "[2] +2 ARMOR & +1.0s COMBO"
		opt2_desc = "Already maxed %s's favorite — take the house stash!" % def.name
		opt2_fn = func():
			GameManager.add_armor(2)
			GameManager.bonus_combo_timer += 1.0
			information_panel.play_armor_gain_pop(2)
			push_scaling_feed("%s STASH: +2 ARMOR & +1.0s!" % def.name, Color.GOLD)
			_finish_backroom_choice()

	var opt1_fn := func():
		GameManager.bonus_max_fruits += 1
		push_scaling_feed("%s GIFT: +1 MAX FRUIT (%d)!" % [def.name, GameManager.get_effective_max_fruits()], Color.GOLD)
		_finish_backroom_choice()

	_show_backroom_dialog(
		"%s'S BACKROOM — UNLOCKED!" % def.name,
		str(def.intro_line),
		def.color,
		[
			{"title": "[1] +1 MAX FRUIT", "desc": "+1 permanent fruit on the board every garden.", "accent": Color.GOLD, "fn": opt1_fn},
			{"title": opt2_title, "desc": opt2_desc, "accent": def.color, "fn": opt2_fn},
		]
	)


func _open_manager_freed_overlay(mid: StringName, all_free: bool) -> void:
	var def: Dictionary = GameManager.MANAGER_DEFS[mid]
	var body: String = str(def.free_line)
	if all_free:
		body += "\n\n★ ALL 3 MANAGERS FREED — LARRY IS OUT OF EXCUSES. HEAD DOWN ON YOUR NEXT BOSS! ★"

	var cont_fn := func():
		push_scaling_feed("★ %s FREED! HALLWAY UPGRADED FOREVER!" % def.name, Color.GOLD, 26)
		if all_free:
			push_scaling_feed("☠ ALL MANAGERS FREED — LARRY AWAITS DOWNSTAIRS!", Color("#ff5c5c"), 26)
		_finish_backroom_choice()

	_show_backroom_dialog(
		"★ %s FREED! ★" % def.name,
		body,
		Color.GOLD,
		[
			{"title": "[SPACE / 1] ONWARD!", "desc": "Take the back exit straight into the next garden.", "accent": Color.GOLD, "fn": cont_fn},
		]
	)


func _show_backroom_dialog(heading: String, body_text: String, accent: Color, choices: Array[Dictionary]) -> void:
	_spoil_input_locked = true
	_backroom_actions.clear()
	if is_instance_valid(_boss_pick_overlay):
		_boss_pick_overlay.queue_free()

	_boss_pick_overlay = CanvasLayer.new()
	_boss_pick_overlay.layer = 20
	add_child(_boss_pick_overlay)

	var root_fade := Control.new()
	root_fade.name = "RootFade"
	root_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_fade.modulate.a = 0.0
	_boss_pick_overlay.add_child(root_fade)

	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.03, 0.07, 0.84)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_fade.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 12.0
	center.offset_bottom = -hud_bottom_margin
	root_fade.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 0)
	panel.add_theme_stylebox_override("panel", _make_spoil_box(Color("#151320"), accent, 2, 28, 22))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	panel.add_child(vb)

	var title := Label.new()
	title.text = heading
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FEED_FONT)
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", accent)
	vb.add_child(title)

	var lore := Label.new()
	lore.text = body_text
	lore.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lore.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lore.add_theme_font_size_override("font_size", 16)
	lore.add_theme_color_override("font_color", Color("#eef1f8"))
	vb.add_child(lore)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vb.add_child(btn_row)

	for ch: Dictionary in choices:
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(340, 0)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_spoil_box(Color("#1d1b29"), ch.accent, 2, 16, 14))
		btn_row.add_child(card)

		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 10)
		card.add_child(cv)

		var desc := Label.new()
		desc.text = str(ch.desc)
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 14)
		desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cv.add_child(desc)

		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.text = str(ch.title)
		b.custom_minimum_size = Vector2(0, 40)
		_style_spoil_button(b, ch.accent, Color("#2a241a"))
		var fn: Callable = ch.fn
		b.pressed.connect(fn)
		_backroom_actions.append(fn)
		cv.add_child(b)

	var ft := root_fade.create_tween()
	ft.tween_property(root_fade, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_SINE)
	await get_tree().create_timer(0.22, false).timeout
	if is_instance_valid(self):
		_spoil_input_locked = false


func _finish_backroom_choice() -> void:
	if _spoil_input_locked:
		return
	_spoil_input_locked = true
	_backroom_actions.clear()
	await _close_boss_oc_overlay()
	if not is_instance_valid(self) or is_game_over:
		return
	_exit_backroom()


func _exit_backroom() -> void:
	var shell_key: StringName = _active_backroom.shell_key
	var b_dir: Vector2 = _active_backroom.branch_dir
	_open_hallway_gate(shell_key)


	if is_instance_valid(_cam_tween):
		_cam_tween.kill()

	head.clear_input_queue()
	head.current_direction = b_dir
	head.move_timer.wait_time = BACKROOM_TICK_OUT
	room_phase = RoomPhase.BACKROOM_OUT
	head.move_timer.start()





func _get_hallway_stop(hall_len: int) -> int:
	return maxi(2, floori(float(hall_len) / hallway_stop_divisor))
func _get_boss_oc_stop() -> int:
	return clampi(floori(float(boss_hallway_len) * 0.45), 3, maxi(3, boss_hallway_len - 3))

## 15% chance of a funny quote pushed after garden
func push_random_funny():
	var _is_time_for_funny: bool = true if randf() < 0.15 else false
	var rand_quips: Array[String] = [
		"Don't sleep on the straw!", "Hi Mom!", "How did you do that?", "What a SNOOZE-fest!", "What could go wrong?",
		"I'm freakin' out man! We're doomed onc-", "Ignore the dev standing over your shoulder",
		"Woah, not fair!", "You're not ready for boss lmao",
		"Are you still here? MORE ROCKS!", "Back that way, SCALE HEAD!",
		"For Heaven's Snake, just quit already!", "Ordering more rocks for ya, Twinkle Taps.",
		"Surprise, Surprise", "Take your free shit. Harumph!", 
		"Merry Christmas!", "You totally almost got this!",
		"One day you'll thank me for this!", "I scream, you scream,\nWE ALL SCREAM...",
		"Oh I've got just the boss for you...", "One day you'll actually win AND UNINSTALL!",
		"Was that you?", "Reported."
	]
	var rand_pick: String = rand_quips.pick_random()
	if _is_time_for_funny:	
		push_scaling_feed(rand_pick, Color.LIGHT_SKY_BLUE, 28)
	else:
		pass
