extends PanelContainer

signal info_pressed
signal settings_pressed

# Assign these in the Inspector (Control accepts both Label and RichTextLabel)
@export var garden_label: Control
@export var cash_label: Control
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
	var goal: int = int(data.get("garden_goal", GameManager.get_effective_garden_goal(g_num)))

	# 1. Garden # + Req
	if is_instance_valid(garden_label):
		if GameManager.is_boss_garden():
			garden_label.text = "Req: x%d\n☠ G-%d" % [goal, g_num]
			garden_label.modulate = Color("#ff5c5c")
		else:
			garden_label.text = "Req: x%d\nG-%d" % [goal, g_num]
			garden_label.modulate = Color.GOLD if g_num > 0 else Color.WHITE


	# 2. Cash (tints brighter gold once hitting the $25+ interest cliff)
	if is_instance_valid(cash_label):
		var cash_val: int = int(data.get("juice", GameManager.juice))
		cash_label.text = "$%d" % cash_val
		cash_label.modulate = Color.GOLD if GameManager.get_interest_gold_count(cash_val) > 0 else Color("#78c878")

	# 3. Rock Shield Armor Count
	var arm: int = int(data.get("armor", GameManager.current_armor))
	var max_arm: int = int(data.get("max_armor", GameManager.get_max_armor()))
	if is_instance_valid(armor_label):
		armor_label.text = str(arm)
		if max_arm <= 0:
			armor_label.modulate = Color("#ff5c5c")
		elif arm > 0:
			armor_label.modulate = Color.WHITE
		else:
			armor_label.modulate = Color(1.0, 1.0, 1.0, 0.4)

	if is_instance_valid(armor_icon):
		if max_arm <= 0:
			armor_icon.modulate = Color(1.0, 0.35, 0.35, 0.65)
		elif arm > 0:
			armor_icon.modulate = Color.WHITE
		else:
			armor_icon.modulate = Color(0.65, 0.65, 0.65, 0.6)


func update_combo_live(combo: int, time_left: float, timer_running: bool, is_paused: bool, is_skimming: bool, clear_beat: bool) -> void:
	if not is_instance_valid(combo_label) or clear_beat:
		return

	if GameManager.is_garden_zero():
		var goal: int = GameManager.get_effective_garden_goal(0)
		combo_label.text = "x%d / %d" % [GameManager.garden_score, goal]
		combo_label.modulate = Color.GOLD
		return

	if is_paused and combo > 0:
		combo_label.modulate = Color.CYAN if is_skimming else Color.MAGENTA
		combo_label.text = "x%d (%s)" % [combo, "SKIM" if is_skimming else "FROZEN"]
	elif timer_running and combo > 0:
		var urgent: bool = combo >= 2 and time_left <= 1.0
		combo_label.modulate = Color.ORANGE_RED if urgent else Color.YELLOW
		combo_label.text = "x%d (%.1fs)" % [combo, time_left]
	else:
		combo_label.modulate = Color(1.0, 1.0, 1.0, 0.28)
		combo_label.text = "x0 (--)"


func play_clear_pop(final_combo: int) -> void:
	if is_instance_valid(garden_label):
		garden_label.modulate = Color.LIME_GREEN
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
