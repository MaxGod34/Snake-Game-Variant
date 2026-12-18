extends PanelContainer

signal info_pressed
signal settings_pressed

const POP_FONT: Font = preload("res://Assets/Fonts/easvhs.ttf")
const _DIGIT_CHARS := "0123456789"

var _armor_pop_tween: Tween = null
var _combo_char_row: HBoxContainer = null
var _combo_char_cells: Array[Label] = []
var _combo_digit_w: float = 0.0
var _last_combo_text: String = ""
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
		var special_str: String = "x%d / x%d (%s)" % [combo, goal, "SKIM" if is_skimming else "FROZEN"]
		_set_combo_fixed_text(combo_label,special_str)
	elif timer_running and combo > 0:
		var urgent: bool = combo >= 2 and time_left <= 1.0
		combo_label.modulate = Color.ORANGE_RED if urgent else Color.YELLOW
		var std_str: String = "x%d / x%d (%.1fs)" % [combo, goal, time_left]
		_set_combo_fixed_text(combo_label, std_str)
	else:
		combo_label.modulate = Color(1.0, 1.0, 1.0, 0.28)
		_set_combo_fixed_text(combo_label, "x0 (--)")


func play_clear_pop(final_combo: int) -> void:
	if is_instance_valid(combo_label):
		var clear_str: String = "CLEAR!" if GameManager.is_garden_zero() else "x%d CLEAR!" % final_combo
		_set_combo_fixed_text(combo_label, clear_str)
		combo_label.modulate = Color.LIME_GREEN
		combo_label.pivot_offset = combo_label.size * 0.5
		var t := create_tween()
		t.tween_property(combo_label, "scale", Vector2(1.22, 1.22), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(combo_label, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_SINE)
		await t.finished

func _get_label_style(target: Control) -> Dictionary:
	var is_rtl: bool = target is RichTextLabel
	return {
		"font": target.get_theme_font("normal_font" if is_rtl else "font"),
		"font_size": target.get_theme_font_size("normal_font_size" if is_rtl else "font_size"),
		"color": target.get_theme_color("default_color" if is_rtl else "font_color"),
		"outline_size": target.get_theme_constant("outline_size"),
		"outline_color": target.get_theme_color("font_outline_color"),
	}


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


func _ensure_combo_char_row(target_label: Control) -> void:
	if is_instance_valid(_combo_char_row):
		return

	var style := _get_label_style(target_label)
	var font: Font = style.font
	var font_size: int = style.font_size

	# Measure the widest digit once so every 0-9 shares the exact same box width
	_combo_digit_w = 0.0
	for i in range(_DIGIT_CHARS.length()):
		var w: float = font.get_string_size(_DIGIT_CHARS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_combo_digit_w = maxf(_combo_digit_w, w)
	_combo_digit_w = ceilf(_combo_digit_w)

	# Keep height from collapsing once raw text is cleared
	target_label.custom_minimum_size.y = maxf(target_label.custom_minimum_size.y, ceilf(font.get_height(font_size)))
	if target_label is RichTextLabel:
		target_label.clear()
		target_label.scroll_active = false
	else:
		target_label.text = ""

	_combo_char_row = HBoxContainer.new()
	_combo_char_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combo_char_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_combo_char_row.add_theme_constant_override("separation", 0)
	_combo_char_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_label.add_child(_combo_char_row)


func _set_combo_fixed_text(target_label: Control, new_text: String) -> void:
	_ensure_combo_char_row(target_label)

	if new_text == _last_combo_text:
		return
	_last_combo_text = new_text

	var style := _get_label_style(target_label)
	var font: Font = style.font
	var font_size: int = style.font_size

	# Grow the pooled Label array only when needed (zero per-frame allocations)
	while _combo_char_cells.size() < new_text.length():
		var cell := Label.new()
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_theme_font_override("font", font)
		cell.add_theme_font_size_override("font_size", font_size)
		cell.add_theme_color_override("font_color", style.color)
		if style.outline_size > 0:
			cell.add_theme_constant_override("outline_size", style.outline_size)
			cell.add_theme_color_override("font_outline_color", style.outline_color)
		_combo_char_row.add_child(cell)
		_combo_char_cells.append(cell)

	for i in range(_combo_char_cells.size()):
		var cell: Label = _combo_char_cells[i]
		if i < new_text.length():
			var ch: String = new_text[i]
			cell.visible = true
			cell.text = ch
			if ch in _DIGIT_CHARS:
				cell.custom_minimum_size.x = _combo_digit_w
			else:
				cell.custom_minimum_size.x = ceilf(font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		else:
			cell.visible = false
