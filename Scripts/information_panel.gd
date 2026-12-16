extends PanelContainer

signal info_pressed
signal settings_pressed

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
			garden_label.text = "☠\nG-%d" % g_num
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
	if is_instance_valid(armor_label):
		armor_label.text = "X" if breaker else str(arm)
		armor_label.modulate = Color("#ff5c5c") if breaker else (Color.WHITE if arm > 0 else Color(1.0, 1.0, 1.0, 0.35))
	if is_instance_valid(armor_icon):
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
