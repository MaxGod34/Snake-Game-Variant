extends PanelContainer

signal info_pressed
signal settings_pressed

const POP_FONT: Font = preload("res://Assets/Fonts/easvhs.ttf")
var _armor_pop_tween: Tween = null
# Assign these in the Inspector (Control accepts both Label and RichTextLabel)
@export var garden_label: Control
@export var boss_label: Control
@export var combo_label: Control
@export var armor_label: Control
@export var armor_icon: Control
@export var settings_button: BaseButton
@export var info_button: BaseButton


func _ready() -> void:
	if is_instance_valid(info_button):
		info_button.pressed.connect(func(): info_pressed.emit())
	if is_instance_valid(settings_button):
		settings_button.pressed.connect(func(): settings_pressed.emit())


func update_display(data: Dictionary) -> void:
	var g_num: int = int(data.get("garden_number", GameManager.current_garden))

	# 1. Garden # + Req
	if is_instance_valid(garden_label):
		if GameManager.is_boss_garden():
			garden_label.text = "☠-%d" % g_num
			garden_label.modulate = Color("#ff5c5c")
		else:
			garden_label.text = "G-%d" % g_num
			garden_label.modulate = Color.WHITE


	# 2. NEW BOSS LABEL WHA
	if is_instance_valid(boss_label):
		if GameManager.is_boss_garden():
			var b_name: String = str(GameManager.get_boss_info(GameManager.active_boss_rule).name).replace("THE ", "")
			if GameManager.active_boss_rule == "rush":
				boss_label.text = "☠ %s %.0fs" % [b_name, GameManager.boss_time_remaining]
			else:
				boss_label.text = "☠\n%s" % b_name
			boss_label.modulate = Color("#ff5c5c")
		elif GameManager.is_boss_door_ready():
			GameManager.ensure_upcoming_boss_rolled()
			var next_name: String = str(GameManager.get_boss_info(GameManager.upcoming_boss_rule).name).replace("THE ", "")
			boss_label.text = "☠\n%s" % next_name
			boss_label.modulate = Color.GOLD
		else:
			boss_label.text = "☠\n%dG" % GameManager.get_exit_cooldown(Vector2.DOWN)
			boss_label.modulate = Color("#9aa3b2")

	# 3. Rock Shield Armor Count
	var arm: int = GameManager.current_armor
	var breaker: bool = GameManager.active_boss_rule == "no_armor"
	var armor_popping: bool = is_instance_valid(_armor_pop_tween) and _armor_pop_tween.is_running()
	if is_instance_valid(armor_label):
		armor_label.text = "X" if breaker else str(arm)
		if breaker or not armor_popping:
			armor_label.modulate = Color("#ff5c5c") if breaker else (Color.WHITE if arm > 0 else Color(1.0, 1.0, 1.0, 0.35))
	if is_instance_valid(armor_icon) and (breaker or not armor_popping):
		armor_icon.modulate = Color(1.0, 0.35, 0.35, 0.65) if breaker else (Color.WHITE if arm > 0 else Color(0.6, 0.6, 0.6, 0.5))



func update_combo_live(combo: int, time_left: float, timer_running: bool, is_paused: bool, is_skimming: bool, clear_beat: bool) -> void:
	if not is_instance_valid(combo_label) or clear_beat:
		return
	var goal: int = GameManager.get_effective_garden_goal(GameManager.current_garden)
	if is_paused and combo > 0:
		combo_label.modulate = Color.CYAN if is_skimming else Color.MAGENTA
		combo_label.text = "x%d / x%d (%s)" % [combo, goal, "SKIM" if is_skimming else "FROZEN"]
	elif timer_running and combo > 0:
		var urgent: bool = combo >= 2 and time_left <= 1.0
		combo_label.modulate = Color.ORANGE_RED if urgent else Color.YELLOW
		combo_label.text = "x%d / x%d (%.1fs)" % [combo, goal, time_left]
	else:
		combo_label.modulate = Color(1.0, 1.0, 1.0, 0.28)
		combo_label.text = "x0 (--)"


func play_clear_pop(final_combo: int) -> void:
	if is_instance_valid(combo_label):
		combo_label.text = "CLEAR!" if GameManager.is_garden_zero() else "x%d CLEAR!" % final_combo
		combo_label.modulate = Color.LIME_GREEN
		combo_label.pivot_offset = combo_label.size * 0.5
		var t := create_tween()
		t.tween_property(combo_label, "scale", Vector2(1.22, 1.22), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(combo_label, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_SINE)
		await t.finished


func reset_clear_visuals() -> void:
	if is_instance_valid(combo_label):
		combo_label.scale = Vector2.ONE
		combo_label.modulate = Color(1.0, 1.0, 1.0, 0.28)
	if is_instance_valid(garden_label):
		garden_label.modulate = Color.GOLD



func play_armor_gain_pop(amount: int = 1) -> void:
	if not is_instance_valid(armor_label):
		return

	# 1. Bounce + brief gold tint on the Armor counter & icon
	if is_instance_valid(_armor_pop_tween):
		_armor_pop_tween.kill()
	armor_label.pivot_offset = armor_label.size * 0.5
	armor_label.scale = Vector2.ONE
	armor_label.modulate = Color.GOLD
	if is_instance_valid(armor_icon):
		armor_icon.modulate = Color.GOLD

	_armor_pop_tween = create_tween()
	_armor_pop_tween.tween_property(armor_label, "scale", Vector2(1.34, 1.34), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_armor_pop_tween.tween_property(armor_label, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_SINE)
	_armor_pop_tween.parallel().tween_property(armor_label, "modulate", Color.WHITE, 0.32).set_delay(0.08)
	if is_instance_valid(armor_icon):
		_armor_pop_tween.parallel().tween_property(armor_icon, "modulate", Color.WHITE, 0.32).set_delay(0.08)

	# 2. Independent floating "+1" gold tick (stacks cleanly on the 3-gold Straw)
	var tick := Label.new()
	tick.text = "+%d" % amount
	tick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tick.size = Vector2(64.0, 28.0)
	tick.pivot_offset = Vector2(32.0, 14.0)
	tick.top_level = true
	tick.z_index = 50
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tick.add_theme_font_override("font", POP_FONT)
	tick.add_theme_font_size_override("font_size", 24)
	tick.add_theme_color_override("font_color", Color.GOLD)
	tick.add_theme_color_override("font_outline_color", Color.BLACK)
	tick.add_theme_constant_override("outline_size", 4)
	add_child(tick)

	var anchor := armor_label.get_global_rect()
	var start_pos := Vector2(anchor.get_center().x - 32.0, anchor.position.y - 16.0)
	tick.global_position = start_pos
	tick.scale = Vector2(0.75, 0.75)

	var ft := tick.create_tween()
	ft.tween_property(tick, "scale", Vector2(1.18, 1.18), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ft.parallel().tween_property(tick, "global_position:y", start_pos.y - 26.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ft.tween_property(tick, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE)
	ft.parallel().tween_property(tick, "modulate:a", 0.0, 0.28).set_delay(0.18)
	ft.tween_callback(tick.queue_free)
