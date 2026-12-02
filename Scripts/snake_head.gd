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
@onready var meditate_timer: Timer = $MeditateTimer
@onready var afterburner_timer: Timer = $AfterburnerTimer
@onready var autotomy_timer: Timer = $AutotomyTimer 
#------Overdrive--------
@onready var overdrive_particles = $OverdriveParticles
var is_overdrive_active = false


@onready var temp_speed_boost_timer: Timer = $TempSpeedBoostTimer

func _ready():
	head_color = GameManager.equipped_head_color
	get_node("FillSprite").modulate = head_color
	move_timer.wait_time = move_speed
	# Connect all timers to their respective functions
	move_timer.timeout.connect(on_move_timer_timeout)
	afterburner_timer.timeout.connect(_on_afterburner_timer_timeout)
	juke_timer.timeout.connect(_on_juke_timer_timeout)
	juke_duration_timer.timeout.connect(_on_juke_duration_timer_timeout)
	phase_timer.timeout.connect(_on_phase_timer_timeout)
	meditate_timer.timeout.connect(_on_meditate_timer_timeout)
	autotomy_timer.timeout.connect(_on_autotomy_timer_timeout)
	temp_speed_boost_timer.timeout.connect(_on_temp_speed_boost_timer_timeout)

func _process(_delta):
	# This ability only works if the player has unlocked it and has an active combo.
	# --- Unstable Metabolism Glitch Effect ---
	if GameManager.unstable_metabolism_unlocked:
		fill_sprite.position = Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
	else:
		fill_sprite.position = Vector2.ZERO
	
	
	reset_head_color()
	
	if GameManager.overdrive_level == 0 or GameManager.current_combo == 0:
		# If the conditions aren't met, make sure Overdrive is turned off.
		if is_overdrive_active:
			deactivate_overdrive()
		return

	# Check if the player is holding the key for their current direction of travel.
	var is_holding_key = Input.is_action_pressed(get_direction_action(current_direction))

	if is_holding_key and not is_overdrive_active:
		# If they are holding the key and the boost isn't active yet, turn it on.
		activate_overdrive()
	elif not is_holding_key and is_overdrive_active:
		# If they release the key and the boost is active, turn it off.
		deactivate_overdrive()

	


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
		return

	input_queue.append(requested_dir)
	handle_juke_and_jive()


# --- GAME LOGIC & MOVEMENT ---
func on_move_timer_timeout():
	if not input_queue.is_empty():
		var next_dir: Vector2 = input_queue.pop_front()
		if main.snake_body_segments.is_empty() or next_dir != -current_direction:
			current_direction = next_dir

	var next_position = global_position + (current_direction * tile_size)

	# --- Collision Checks ---
	if not GameManager.is_phasing and not juke_and_jive_is_active and main.is_position_occupied(next_position):
		emit_signal("hit_self")
		return
	
	if main.is_position_out_of_bounds(next_position):
		if GameManager.fold_space_unlocked:
			var grid_pos = (next_position - main.tile_offset) / main.tile_size
			if grid_pos.x < 0: grid_pos.x = main.grid_width - 1
			if grid_pos.x >= main.grid_width: grid_pos.x = 0
			if grid_pos.y < 0: grid_pos.y = main.grid_height - 1
			if grid_pos.y >= main.grid_height: grid_pos.y = 0
			next_position = (grid_pos * tile_size) + main.tile_offset
		
		elif GameManager.burrow_is_active:
			var grid_pos = (next_position - main.tile_offset) / main.tile_size
			if grid_pos.x < 0: grid_pos.x = main.grid_width - 1
			if grid_pos.x >= main.grid_width: grid_pos.x = 0
			if grid_pos.y < 0: grid_pos.y = main.grid_height - 1
			if grid_pos.y >= main.grid_height: grid_pos.y = 0
			next_position = (grid_pos * tile_size) + main.tile_offset
			GameManager.burrow_is_active = false
			main.update_hud()
			reset_head_color()
		else:
			emit_signal("hit_self")
			return
			
	# If all checks pass, it's safe to move.
	var previous_position = global_position
	global_position = next_position
	moved.emit(previous_position)


# --- SIGNAL HANDLERS ---
func _on_head_area_area_entered(area):
	if main.is_game_over:
		return
	if GameManager.is_ouroboros_fight_active and area.is_in_group("boss_head"):
		main._on_boss_head_collided()
		return	
	if GameManager.is_ouroboros_fight_active and area.is_in_group("phantom_walls"):
		main._on_trial_failed("Precision")
		return
	if area is Fruit or area.is_in_group("fruits"):
		emit_signal("ate_fruit", area)
		return
	if area is SnakeBody:
		
		if GameManager.is_ouroboros_fight_active and GameManager.current_trial_key == "Illusion":
			# 2. If yes, instead of dying, we tell main.gd that a phase happened.
			main.report_illusion_phase()
			return
		
		
		# Check all invulnerability states
		if not GameManager.is_phasing and not juke_and_jive_is_active:
			if GameManager.autotomy_is_active:
				main.perform_autotomy(area)
				GameManager.autotomy_is_active = false
				GameManager.autotomy_used_this_garden = true
				$AutotomyTimer.stop()
				reset_head_color()
			else:
				emit_signal("hit_self")
				return
	if area.is_in_group("dividing_walls"):
		emit_signal("hit_self")
		return
	if area is Rock:
		if GameManager.rockmuncher_unlocked or GameManager.geode_cracker_unlocked:
			main.destroy_obstacle(area)
			if GameManager.rockmuncher_unlocked:
				main.grow_snake(2)
			if GameManager.geode_cracker_unlocked:
				GameManager.juice += 1
				GameManager.total_juice_earned_this_run += 1
				main.update_hud()
			return
		

		var tenderizer_data = GameManager.ability_charges.get("Tenderizer")
		if tenderizer_data and tenderizer_data.current > 0:
			tenderizer_data.current -= 1
			main.update_hud()
			main.destroy_obstacle(area)
		else:
			emit_signal("hit_self")
		return


func activate_meditate():
	move_timer.stop()
	var duration = 3.0
	$MeditateTimer.wait_time = duration
	$MeditateTimer.start()


func activate_autotomy():
	GameManager.autotomy_is_active = true
	$AutotomyTimer.start(2.0)


func activate_phase_shift(duration: float):
	# This function can now be called from anywhere to start a phase shift.
	# Don't do anything if we are already phasing, to prevent bugs.
	if GameManager.is_phasing: return
	
	print("PHASE SHIFTING for ", duration, " seconds!")
	GameManager.is_phasing = true
	# We set the timer's duration directly here before starting it.
	phase_timer.wait_time = duration
	phase_timer.start()

func activate_overdrive():
	print("OVERDRIVE ENGAGED!")
	is_overdrive_active = true
	# We temporarily make the move timer faster.
	move_timer.wait_time *= 0.5 # 50% faster

	# If we have level 2, turn on the cool particle effect!
	if GameManager.overdrive_level >= 2:
		overdrive_particles.emitting = true
func deactivate_overdrive():
	print("Overdrive disengaged.")
	is_overdrive_active = false
	# We restore the move timer to its normal speed.
	main.apply_persistent_upgrades()
	
	# Always turn off the particles when the boost ends.
	overdrive_particles.emitting = false

#------AFTERBURNER-----#
func check_for_afterburner():
	# Do nothing if the player doesn't have the upgrade.
	if GameManager.afterburner_level == 0:
		return
		
	# If the ability isn't already active, start it.
	if afterburner_timer.is_stopped():
		activate_afterburner()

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
	if not GameManager.juke_and_jive_unlocked or juke_and_jive_is_active:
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


func _on_meditate_timer_timeout():
	move_timer.start()


func _on_autotomy_timer_timeout():
	GameManager.autotomy_is_active = false

# helper function to safely reset the head color
func reset_head_color():
	
	if GameManager.masters_blueprint_unlocked:
		fill_sprite.modulate = Color("AFEEEE") # The blueprint glow color
		return
	
	
	if GameManager.autotomy_is_active:
		fill_sprite.modulate = Color.ORANGE_RED
	elif juke_and_jive_is_active:
		fill_sprite.modulate = Color.DEEP_SKY_BLUE
	elif GameManager.is_phasing:
		fill_sprite.modulate = Color.MEDIUM_VIOLET_RED
	elif GameManager.burrow_is_active:
		fill_sprite.modulate = Color.WHITE
	elif GameManager.is_zenith_active:
		fill_sprite.modulate = Color.MAGENTA
	else:
		# If no other state is active, use the default color.
		fill_sprite.modulate = head_color

	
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
