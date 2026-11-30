extends Control

@export var placeholder_icon: Texture2D
#--- DEBUGGING ---
@onready var debug_panel = $DebugPanel


@onready var loadout_display_panel = $MarginContainer/MainLayout/LoadoutDisplayPanel
@onready var begin_run_button: Button = $MarginContainer/MainLayout/LoadoutDisplayPanel/VBoxContainer/BeginRunButton
@onready var exit_button: Button = $MarginContainer/MainLayout/LoadoutDisplayPanel/VBoxContainer/ExitButton
@onready var class_artwork: TextureRect = $MarginContainer/MainLayout/DifficultyPactPanel/VBoxContainer/ClassTopRow/ClassInfoCol/ClassArtworkFrame/ClassArtwork
@onready var class_artwork_frame: PanelContainer = $MarginContainer/MainLayout/DifficultyPactPanel/VBoxContainer/ClassTopRow/ClassInfoCol/ClassArtworkFrame
@onready var class_name_label = $MarginContainer/MainLayout/DifficultyPactPanel/VBoxContainer/ClassTopRow/ClassInfoCol/ClassNameLabel
@onready var class_description_label = $MarginContainer/MainLayout/DifficultyPactPanel/VBoxContainer/ClassTopRow/ClassInfoCol2/ClassDescriptionLabel
@onready var class_tier_indicators = $MarginContainer/MainLayout/DifficultyPactPanel/VBoxContainer/ClassTopRow/ClassInfoCol2/IndicatorContainer
@onready var difficulty_dial = $MarginContainer/MainLayout/LoadoutDisplayPanel/VBoxContainer/DifficultyDial

@onready var tooltip_panel = $DescriptionPanel
@onready var tooltip_timer: Timer = $TooltipTimer

var hovered_type: String = ""
var hovered_key: String = ""

var class_nodes: Dictionary = {}
var difficulty_nodes: Dictionary = {}

var selected_class_key: String = ""
var selected_difficulty_key: String = ""

func _ready():
	_build_class_node_dictionary()
	_connect_all_class_nodes()
	difficulty_dial.tier_changed.connect(_on_difficulty_tier_changed)
	begin_run_button.pressed.connect(_on_begin_run_button_pressed)
	exit_button.pressed.connect(_on_exit_button_pressed)

	# --- Debug Panel ---
	debug_panel.get_node("VBoxContainer/UnlockNextTierButton").pressed.connect(_on_debug_unlock_next_pact)
	debug_panel.get_node("VBoxContainer/ResetSaveButton").pressed.connect(_on_debug_reset_save)

	tooltip_panel.visible = false
	tooltip_timer.timeout.connect(_on_tooltip_timer_timeout)

	# Default to Mulligan and sync both the dial and the loadout display
	_on_class_node_pressed("Mulligan")

func _unhandled_input(event: InputEvent):
	if event.is_action_pressed("ui_F1"):
		debug_panel.visible = not debug_panel.visible




func _build_class_node_dictionary():
	# It assumes nodes are named like "MulliganNode", "GlutsNode", etc.
	var grid = $MarginContainer/MainLayout/DifficultyPactPanel/VBoxContainer/ClassGrid
	for class_key in GameManager.class_data.keys():
		var node_name = class_key.to_pascal_case() + "Node"
		var node = grid.find_child(node_name, false) # Set recursive to false for performance
		
		if is_instance_valid(node):
			class_nodes[class_key] = node
		else:
			# This warning is very helpful for debugging
			print_debug("Warning: Could not find class node named: ", node_name)

func _connect_all_class_nodes():
	for class_key in class_nodes:
		var node = class_nodes[class_key]
		if is_instance_valid(node):
			node.pressed.connect(_on_class_node_pressed.bind(class_key))
			node.mouse_entered.connect(_on_node_mouse_entered.bind("class", class_key))
			node.mouse_exited.connect(_on_node_mouse_exited)

func update_all_displays():
	update_class_roster()
	update_loadout_display()
	begin_run_button.disabled = (selected_class_key == "" or selected_difficulty_key == "")


func update_class_roster():
	for class_key in class_nodes:
		var node = class_nodes[class_key]
		var class_data = GameManager.class_data[class_key]
		var is_unlocked = class_key in SaveManager.save_data.unlocked_classes
		var icon_tex: Texture2D = load(class_data.icon_path) if ResourceLoader.exists(class_data.icon_path) else placeholder_icon
		var highest_tier: int = GameManager.get_highest_tier_beaten(class_key)

		node.display_class_node(icon_tex, is_unlocked, class_key == selected_class_key, highest_tier)


func _on_class_node_pressed(class_key: String):
	selected_class_key = class_key
	GameManager.chosen_class = class_key
	difficulty_dial.sync_to_class(class_key)
	selected_difficulty_key = GameManager.chosen_difficulty
	update_all_displays()

func update_loadout_display():
	if selected_class_key == "":
		class_name_label.text = "Select a Class"
		class_description_label.text = "Choose your path for this run."
		class_artwork.texture = placeholder_icon
		_update_class_artwork_frame(-1)
		_update_class_tier_badges(-1)
		return

	var class_data = GameManager.class_data.get(selected_class_key)
	if class_data:
		class_name_label.text = class_data.display_name
		class_description_label.text = _format_class_loadout(class_data)

		if class_data.artwork_path != "" and ResourceLoader.exists(class_data.artwork_path):
			class_artwork.texture = load(class_data.artwork_path)
		elif class_data.icon_path != "" and ResourceLoader.exists(class_data.icon_path):
			class_artwork.texture = load(class_data.icon_path)
		else:
			class_artwork.texture = placeholder_icon

	var highest_beaten: int = GameManager.get_highest_tier_beaten(selected_class_key)
	_update_class_artwork_frame(highest_beaten)
	_update_class_tier_badges(highest_beaten)

func _update_class_artwork_frame(highest_beaten: int) -> void:
	if not is_instance_valid(class_artwork_frame):
		return

	var style := StyleBoxTexture.new()
	style = preload("res://Scenes/Menus/block_frame_panel.tres")
	#style.set_corner_radius_all(0)
	#style.set_content_margin_all(0)
	#style.set_expand_margin_all(64)
	#style.border_color = Color.BLACK
	#style.set_border_width_all(32)
	#style.border_blend = true

	if highest_beaten < 0:
		var zero_color := DifficultyDial.TIER_COLORS[0]
		# Unbeaten: muted starter frame
		#style.border_color = zero_color
		style.modulate_color = zero_color
		#style.set_border_width_all(4)
	elif highest_beaten >= GameManager.MAX_DIFFICULTY_TIER:
		# T7 (Juice Box Hero): thick gold champion frame with warm inner glow
		var gold: Color = DifficultyDial.TIER_COLORS[7]
		#style.border_color = gold
		style.modulate_color = gold
		#style.set_border_width_all(8)
	else:
		# T0 (White Belt) through T6: tier-matched border + subtle tint
		var tier_color: Color = DifficultyDial.TIER_COLORS.get(highest_beaten, Color.WHITE)
		#style.border_color = tier_color
		style.modulate_color = tier_color
		#style.set_border_width_all(6)

	class_artwork_frame.add_theme_stylebox_override("panel", style)

func _update_class_tier_badges(highest_beaten: int) -> void:
	if not is_instance_valid(class_tier_indicators):
		return

	# Auto-populate the 8 TextureRects if the container is empty; otherwise reuse your placed children
	if class_tier_indicators.get_child_count() == 0:
		for t in range(8):
			var badge := TextureRect.new()
			badge.custom_minimum_size = Vector2(24, 24)
			badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var diff_data := GameManager.get_difficulty_for_tier(t)
			if diff_data and diff_data.icon_path != "" and ResourceLoader.exists(diff_data.icon_path):
				badge.texture = load(diff_data.icon_path)
			class_tier_indicators.add_child(badge)

	var count := mini(8, class_tier_indicators.get_child_count())
	for t in range(count):
		var badge := class_tier_indicators.get_child(t) as Control
		if not is_instance_valid(badge):
			continue
		if t <= highest_beaten:
			badge.modulate = DifficultyDial.TIER_COLORS.get(t, Color.WHITE)
		else:
			badge.modulate = Color(0.25, 0.25, 0.25, 0.55)

			

func _format_stacked_modifiers(max_tier: int) -> String:
	if max_tier == 0:
		var t0 = GameManager.difficulty_data.get("Tier 0")
		return t0.description if (t0 and t0.description != "") else "Base Difficulty. Have fun!"

	var lines: Array[String] = []
	for i in range(1, max_tier + 1):
		var tier_data = GameManager.difficulty_data.get("Tier %d" % i)
		if tier_data and tier_data.description != "":
			lines.append("| [T%d] %s |" % [i, tier_data.description])
	return "\n".join(lines)

func _format_class_loadout(class_data) -> String:
	var lines: Array[String] = []

	# 1. Starting Upgrades
	if not class_data.start_upgrades.is_empty():
		lines.append("Starting Upgrades:")
		for upgrade_key in class_data.start_upgrades:
			var lvl: int = int(class_data.start_upgrades[upgrade_key])
			lines.append("| %s (Lvl %d) |" % [upgrade_key, lvl] if lvl > 1 else "| %s |" % upgrade_key)

	# 2. Special Class Rules / Stats (mirrors GameManager.start_game)
	var rule_lines: Array[String] = []
	for stat_key in class_data.start_stats:
		var val = class_data.start_stats[stat_key]
		match stat_key:
			"extra_lives": rule_lines.append("| +%d Extra Lives |" % int(val))
			"max_fruits": rule_lines.append("| Starts with %d Max Fruits |" % int(val))
			"max_fruits_cap": rule_lines.append("| Max Fruits capped at %d |" % int(val))
			"fruit_reward_multiplier": rule_lines.append("| x%s Fruit Growth" % str(val))
			"juice_tax_rate": rule_lines.append("| -%d%% Juice Tax between gardens |" % int(round(val * 100)))
			"max_esp_level": rule_lines.append("| ESP capped at Lvl %d |" % int(val))
			"global_juice_cost_multiplier": rule_lines.append("| Upgrade Costs x%s |" % str(val))
			"speed_multiplier": rule_lines.append("| Move Speed x%s |" % str(val))
			"obstacle_modifier": rule_lines.append("| Rocks x%s |" % str(val))
			"disabled_paths": rule_lines.append("| Locked: %s |" % ", ".join(val))
			"juice_on_level_up_disabled": rule_lines.append("| No Juice from leveling up |")
			"juice_chance_on_eat": rule_lines.append("| %d%% chance for +1 Juice per fruit |" % int(round(val * 100)))
			"geological_survey_multiplies": rule_lines.append("| Geological Survey scales exponentially |")
			"all_fruits_special": rule_lines.append("| All fruits spawn Golden |")
			"speed_on_loss": rule_lines.append("| Speed increases on lost bets |")
			"speed_increase_on_eat": rule_lines.append("| Speed ramps up per fruit eaten |")
			"dynamic_max_fruits": rule_lines.append("| Max Fruits scales with Pulp |")
			"dynamic_fruit_reward": rule_lines.append("| Fruit Growth scales with Juice |")
			"gambling_disabled": rule_lines.append("| Snake Eyes disabled |")
			"juice_menu_disabled": rule_lines.append("| Upgrade Menu disabled (Rotating Items only) |")
			"pulp_gain_disabled": rule_lines.append("| Pulp gain disabled |")

	if not rule_lines.is_empty():
		if not lines.is_empty():
			lines.append("")
		lines.append("Class Rules:")
		lines.append_array(rule_lines)

	return "\n".join(lines) if not lines.is_empty() else "Standard Run"



func update_difficulty_pacts():
	var progress = { "cleared_tiers": [] }
	if selected_class_key != "":
		progress = SaveManager.get_progress_for_class(selected_class_key)

	var cleared_tiers: Array = progress.get("cleared_tiers", [])

	for tier_key in difficulty_nodes:
		var node = difficulty_nodes[tier_key]
		var rules = GameManager.difficulty_data.get(tier_key)
		if not rules:
			continue

		var tier_num: int = rules.tier
		var is_completed: bool = (tier_num in cleared_tiers)
		# Tier 0 is always unlocked once a class is picked; Tier N unlocks after clearing Tier N-1
		var is_locked: bool = (selected_class_key == "") or\
			 					(tier_num > 0 and not ((tier_num - 1) in cleared_tiers))

		if ResourceLoader.exists(rules.icon_path):
			node.icon = load(rules.icon_path)

		var stylebox = StyleBoxFlat.new()
		stylebox.set_border_width_all(4)
		stylebox.bg_color = Color(0, 0, 0, 0)
		if tier_key == selected_difficulty_key:
			stylebox.border_color = Color.DEEP_SKY_BLUE
		elif is_completed:
			stylebox.border_color = Color.GOLD
		else:
			stylebox.border_color = Color.TRANSPARENT

		node.add_theme_stylebox_override("normal", stylebox)
		node.disabled = is_locked
		node.modulate = Color.WHITE if not is_locked else Color.DARK_GRAY
	
func _on_difficulty_node_pressed(pact_key: String):
	print("Player selected difficulty: ", pact_key)
	selected_difficulty_key = pact_key
	update_all_displays()

func _on_exit_button_pressed():
	SceneTransition.transition_to("res://Scenes/Menus/main_menu.tscn")


func _on_debug_reset_save():
	SaveManager.reset_save_data()
	get_tree().reload_current_scene()

func _on_node_mouse_entered(item_type: String, key: String) -> void:
	hovered_type = item_type
	hovered_key = key
	tooltip_timer.start()

func _on_node_mouse_exited() -> void:
	tooltip_timer.stop()
	tooltip_panel.visible = false
	hovered_type = ""
	hovered_key = ""

func _on_tooltip_timer_timeout() -> void:
	if hovered_key == "":
		return

	if hovered_type == "class":
		var data = GameManager.class_data.get(hovered_key)
		if not data:
			return
		var unlocked = hovered_key in SaveManager.save_data.unlocked_classes
		var footer = "Click to Select" if unlocked else "Locked"
		tooltip_panel.show_simple_info(data.display_name, data.description, footer, data.icon_path, "Class Bio")
	
	

	var viewport_size = get_viewport().get_visible_rect().size
	var mouse_position = get_viewport().get_mouse_position()
	if mouse_position.x < viewport_size.x / 2.5:
		tooltip_panel.position.x = mouse_position.x + 32
	else:
		tooltip_panel.position.x = mouse_position.x - tooltip_panel.size.x - 32
	if mouse_position.y < viewport_size.y / 2.0:
		tooltip_panel.position.y = mouse_position.y - 64
	else:
		tooltip_panel.position.y = mouse_position.y - tooltip_panel.size.y
	#description_panel.position.y = clamp(
		#mouse_position.y - (description_panel.size.y/2.0),
		#20,
		#viewport_size.y - description_panel.size.y - 20
	#)description_panel.visible = true
	tooltip_panel.visible = false ##CHANGE BACK IF YOU WANT TOOLTIP LOADOUT


func _on_difficulty_tier_changed(_new_tier: int, _diff_data: DifficultyData) -> void:
	selected_difficulty_key = GameManager.chosen_difficulty
	begin_run_button.disabled = (selected_class_key == "" or selected_difficulty_key == "")

func _on_begin_run_button_pressed():
	if selected_class_key == "" or selected_difficulty_key == "":
		return

	GameManager.chosen_class = selected_class_key
	GameManager.chosen_difficulty = selected_difficulty_key
	GameManager.start_game()

func _on_debug_unlock_next_pact():
	if selected_class_key == "":
		return
	var current_best := GameManager.get_highest_tier_beaten(selected_class_key)
	if current_best < GameManager.MAX_DIFFICULTY_TIER:
		if not SaveManager.save_data.has("class_highest_tier_beaten"):
			SaveManager.save_data["class_highest_tier_beaten"] = {}
		SaveManager.save_data["class_highest_tier_beaten"][selected_class_key] = current_best + 1
		SaveManager.save_game()
		difficulty_dial.sync_to_class(selected_class_key)
		update_all_displays()
