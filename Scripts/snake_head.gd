extends CharacterBody2D

signal moved(previous_position: Vector2)
signal ate_fruit(fruit)
signal hit_self

# --- Properties ---
var head_color: Color

var normal_move_speed: float = 0.0

var move_speed: float = 0.25 # This will be set by main.gd
var current_direction: Vector2 = Vector2.RIGHT
var input_queue: Array[Vector2] = []
const MAX_INPUT_QUEUE: int = 2
var main: Node2D # A reference to the main game script
var tile_size = 32

# --- Juke & Jive Properties ---
var juke_inputs: int = 0
var juke_and_jive_is_active: bool = false

# --- NODE REFERENCES ---
@onready var fill_sprite = $FillSprite
@onready var move_timer: Timer = $MoveTimer
@onready var head_area: Area2D = $HeadArea
@onready var juke_timer: Timer = $JukeTimer
@onready var juke_duration_timer: Timer = $JukeDurationTimer
@onready var phase_timer: Timer = $PhaseTimer
@onready var afterburner_timer: Timer = $AfterburnerTimer

#------Overdrive--------
@onready var overdrive_particles = $OverdriveParticles
var is_overdrive_active = false

@onready var temp_speed_boost_timer: Timer = $TempSpeedBoostTimer

var turn_lockout_time: float = 0.0
var catdog_step_protected: bool = false

func _ready():
	head_color = Color.LIME
	get_node("FillSprite").modulate = head_color
	move_timer.wait_time = move_speed
	# Connect all timers to their respective functions
	move_timer.timeout.connect(on_move_timer_timeout)
	afterburner_timer.timeout.connect(_on_afterburner_timer_timeout)
	juke_timer.timeout.connect(_on_juke_timer_timeout)
	juke_duration_timer.timeout.connect(_on_juke_duration_timer_timeout)
	phase_timer.timeout.connect(_on_phase_timer_timeout)
	temp_speed_boost_timer.timeout.connect(_on_temp_speed_boost_timer_timeout)

func _process(delta):
	if turn_lockout_time > 0.0:
		turn_lockout_time = maxf(0.0, turn_lockout_time - delta)
	reset_head_color()


	# Check if the player is holding the key for their current direction of travel.
	if current_direction != Vector2.ZERO:
		var _is_holding_key = Input.is_action_pressed(get_direction_action(current_direction))


	


# new helper function to get the action name ("ui_up", etc.) from a Vector2
func get_direction_action(direction: Vector2) -> String:
	if direction == Vector2.UP: return "up"
	if direction == Vector2.DOWN: return "down"
	if direction == Vector2.LEFT: return "left"
	if direction == Vector2.RIGHT: return "right"
	return ""

func _unhandled_input(event: InputEvent):
	if not main._is_gameplay_active():
		return

	var requested_dir := Vector2.ZERO
	if event.is_action_pressed("up"): requested_dir = Vector2.UP
	elif event.is_action_pressed("down"): requested_dir = Vector2.DOWN
	elif event.is_action_pressed("left"): requested_dir = Vector2.LEFT
	elif event.is_action_pressed("right"): requested_dir = Vector2.RIGHT

	if requested_dir == Vector2.ZERO:
		return

	var allow_reverse: bool = main.snake_body_segments.is_empty()

	# While frozen (countdown / Meditate), let the player cleanly pick one exit direction
	if move_timer.is_stopped():
		if allow_reverse or requested_dir != -current_direction:
			input_queue.clear()
			if requested_dir != current_direction:
				input_queue.append(requested_dir)
		return

	if input_queue.size() >= MAX_INPUT_QUEUE:
		return

	var reference_dir: Vector2 = current_direction if input_queue.is_empty() else input_queue.back()
	if requested_dir == reference_dir:
		return
	if not allow_reverse and requested_dir == -reference_dir:
		if GameManager.get_drink_oc_level(&"tail_feather") >= 1 and turn_lockout_time <= 0.0:
			if main.try_catdog_flip():
				turn_lockout_time = 0.18 # Prevents accidental double-flip
		return

	input_queue.append(requested_dir)
	turn_lockout_time = 0.18 # Locks out CatDog for 0.18s after every normal 90° turn
	handle_juke_and_jive()


# --- GAME LOGIC & MOVEMENT ---
func on_move_timer_timeout():
	if main.is_game_over:
		return

	if main.room_phase != main.RoomPhase.PLAYING:
		if not input_queue.is_empty():
			current_direction = input_queue.pop_front()
		main.step_transition_head(current_direction)
		return

	# Consume 1 CatDog phase step for this tick (stays true through this tick's Area2D overlap)
	catdog_step_protected = main.catdog_phase_steps_left > 0
	if main.catdog_phase_steps_left > 0:
		main.catdog_phase_steps_left -= 1

	if not input_queue.is_empty():
		var next_dir: Vector2 = input_queue.pop_front()
		if main.snake_body_segments.is_empty() or next_dir != -current_direction:
			current_direction = next_dir

	var next_position = global_position + (current_direction * tile_size)

	# --- 1. Wall Check (Warp Soda = 0 Armor; Subspace Fold tracks axis) ---
	if main.is_position_out_of_bounds(next_position):
		var free_wrap: bool = GameManager.has_free_wall_wrap()
		if free_wrap or GameManager.consume_armor():
			var grid_pos = (next_position - main.tile_offset) / main.tile_size
			var wrapped_x: bool = (grid_pos.x < 0 or grid_pos.x >= main.grid_width)
			var wrapped_y: bool = (grid_pos.y < 0 or grid_pos.y >= main.grid_height)
			if grid_pos.x < 0: grid_pos.x = main.grid_width - 1
			if grid_pos.x >= main.grid_width: grid_pos.x = 0
			if grid_pos.y < 0: grid_pos.y = main.grid_height - 1
			if grid_pos.y >= main.grid_height: grid_pos.y = 0
			next_position = (grid_pos * tile_size) + main.tile_offset
			main.on_wall_wrapped(free_wrap, wrapped_x, wrapped_y, Vector2i(grid_pos), next_position)
			reset_head_color()
		else:
			emit_signal("hit_self")
			return

	# --- 2. Self-Collision Check ---
	var hits_body: bool = main.is_position_occupied(next_position)
	var intangible: bool = main.is_submerged or catdog_step_protected or GameManager.is_phasing or juke_and_jive_is_active
	if not intangible and hits_body:
		if GameManager.consume_armor():
			activate_phase_shift(1.5)
			main.on_armor_spent("TAIL", next_position)
		else:
			emit_signal("hit_self")
			return

	# Broken Bottle severs on Armor phase, NOT while submerged underneath the board
	if GameManager.is_phasing and not main.is_submerged and hits_body and GameManager.get_drink_oc_level(&"broken_bottle") >= 1:
		main.sever_tail_at_position(next_position)

	var previous_position = global_position
	global_position = next_position
	moved.emit(previous_position)





# --- SIGNAL HANDLERS ---
func _on_head_area_area_entered(area):
	if main.is_game_over or main.room_phase != main.RoomPhase.PLAYING:
		return
	if area is Fruit or area.is_in_group("fruits"):
		emit_signal("ate_fruit", area)
		return
	var intangible: bool = main.is_submerged or catdog_step_protected or GameManager.is_phasing or juke_and_jive_is_active
	if area is SnakeBody:
		if not intangible:
			emit_signal("hit_self")
		return
	if area is Rock:
		if intangible or not (area in main.spawned_obstacles):
			return
		if GameManager.consume_armor():
			main.destroy_obstacle(area, true)
			main.on_armor_spent("ROCK", area.position)
		else:
			emit_signal("hit_self")
		return

func reset_head_color():
	var col: Color = head_color
	if juke_and_jive_is_active:
		col = Color.DEEP_SKY_BLUE
	elif GameManager.is_phasing or catdog_step_protected:
		col = Color.MEDIUM_VIOLET_RED
	elif GameManager.burrow_is_active:
		col = Color.WHITE
	if is_instance_valid(main) and main.is_submerged:
		col.a = 0.45
	fill_sprite.modulate = col




func activate_phase_shift(duration: float):
	# This function can now be called from anywhere to start a phase shift.
	# Don't do anything if we are already phasing, to prevent bugs.
	if GameManager.is_phasing: return
	
	print("PHASE SHIFTING for ", duration, " seconds!")
	GameManager.is_phasing = true
	# We set the timer's duration directly here before starting it.
	phase_timer.wait_time = duration
	phase_timer.start()



#------AFTERBURNER-----#
func check_for_afterburner():
	pass

# This function applies the speed boost.
func activate_afterburner():
	print("AFTERBURNER ACTIVATED!")
	normal_move_speed = move_timer.wait_time
	
	# Get the rules for our current level
	var current_level = GameManager.afterburner_level
	var ab_rules = GameManager.get_upgrade_rules("Afterburner") as DualStatUpgrade
	
	# Apply the correct boost and duration
	var boost_mult = ab_rules.get_stat_a(current_level, 0.75) if ab_rules else 0.75
	var duration = ab_rules.get_stat_b(current_level, 2.0) if ab_rules else 2.0
	move_timer.wait_time = normal_move_speed * boost_mult
	afterburner_timer.start(duration)

# This function runs when the AfterburnerTimer finishes.
func _on_afterburner_timer_timeout():
	print("Afterburner finished.")
	# Restore the snake's speed to what it was before the boost.
	main.apply_persistent_upgrades()
# --- JUKE & JIVE ---
func handle_juke_and_jive():
	if GameManager.current_garden < 50: ##placeholder-fix
		return
	juke_timer.wait_time = move_speed * 3
	if juke_timer.is_stopped():
		juke_timer.start()
		juke_inputs = 1
	else:
		juke_inputs += 1
	if juke_inputs >= 4:
		juke_and_jive_is_active = true
		juke_duration_timer.start(move_speed * 5)
		main.report_juke_and_jive_success()
		if not main.combo_timer.is_stopped():
			main.combo_timer.start(main.combo_timer.time_left + 1.5)
		get_node("FillSprite").modulate = Color.DEEP_SKY_BLUE
		juke_timer.stop()
		juke_inputs = 0

func _on_juke_timer_timeout():
	juke_inputs = 0

func _on_juke_duration_timer_timeout():
	juke_and_jive_is_active = false
	reset_head_color()

# --- OTHER ABILITY TIMEOUTS ---
func _on_phase_timer_timeout():
	GameManager.is_phasing = false



func activate_temporary_speed_boost(speed_multiplier: float, duration: float):
	print("SPEED BOOST for %s seconds!" % duration)
	move_timer.wait_time *= speed_multiplier
	temp_speed_boost_timer.start(duration)

func _on_temp_speed_boost_timer_timeout():
	print("Speed boost has ended.")
	# Restore the snake's speed to its normal, upgraded value
	main.apply_persistent_upgrades()

func on_first_segment_spawned() -> void:
	# Strip any queued reverse buffered during the 1-frame window before segment 0 existed
	while not input_queue.is_empty() and input_queue[0] == -current_direction:
		input_queue.pop_front()

func clear_input_queue() -> void:
	input_queue.clear()
