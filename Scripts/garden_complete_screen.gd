extends CanvasLayer

signal continue_pressed

const BONUS_FONT = preload("res://Assets/Fonts/easvhs.ttf")
# --- Node References ---
@onready var title_label = $CenterContainer/PanelContainer/VBoxContainer/TitleLabel
@onready var stats_label = $CenterContainer/PanelContainer/VBoxContainer/StatsLabel
@onready var bonus_list_container = $CenterContainer/PanelContainer/VBoxContainer/BonusListContainer
@onready var total_juice_label = $CenterContainer/PanelContainer/VBoxContainer/TotalPulpLabel
@onready var continue_button = $CenterContainer/PanelContainer/VBoxContainer/ContinueButton

func _ready() -> void:
	stats_label.visible = false
	bonus_list_container.visible = false
	total_juice_label.visible = false
	continue_button.visible = false

func display_results(garden_name: String, bonus_list: Array, juice_this_garden: int, is_final_garden: bool, is_final_win: bool):
	stats_label.visible = false
	bonus_list_container.visible = false
	total_juice_label.visible = false
	continue_button.visible = false
	continue_button.disabled = false

	if is_final_win:
		title_label.text = "YOU ARE A SNAKE GOD!"
		continue_button.text = "Return to Menu"
	elif is_final_garden:
		title_label.text = "Final Garden Complete!"
		continue_button.text = "Finish"
	else:
		title_label.text = "Garden Complete!"
		continue_button.text = "+ %s L" % juice_this_garden

	# Animate "You cleared <garden>!" in smoothly before the bonus cascade
	stats_label.text = "You cleared %s!" % garden_name
	await _pop_control(stats_label, 0.35, Tween.TRANS_BACK)
	await get_tree().create_timer(0.75).timeout

	# Clear old bonus labels safely before adding new ones
	for child in bonus_list_container.get_children():
		bonus_list_container.remove_child(child)
		child.queue_free()

	bonus_list_container.visible = true

	for bonus_text in bonus_list:
		var new_label := Label.new()
		new_label.text = bonus_text
		new_label.add_theme_font_override("font", BONUS_FONT)
		new_label.add_theme_font_size_override("font_size", 28)
		new_label.add_theme_color_override("font_color", Color("ffff00"))
		new_label.add_theme_color_override("font_outline_color", Color.BLACK)
		new_label.add_theme_constant_override("outline_size", 16)
		new_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		new_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

		bonus_list_container.add_child(new_label)
		await _pop_control(new_label, 0.3, Tween.TRANS_BACK)
		await get_tree().create_timer(0.1).timeout

	await get_tree().create_timer(0.4).timeout

	total_juice_label.text = "Total This Garden: +%d L of Juice" % juice_this_garden
	await _pop_control(total_juice_label, 0.4, Tween.TRANS_ELASTIC)
	await get_tree().create_timer(0.35).timeout

	await _pop_control(continue_button, 0.4, Tween.TRANS_ELASTIC)
	continue_button.disabled = false


func _pop_control(ctrl: Control, duration: float, trans_type: Tween.TransitionType = Tween.TRANS_ELASTIC) -> void:
	ctrl.modulate.a = 0.0
	ctrl.visible = true
	await get_tree().process_frame
	ctrl.pivot_offset = ctrl.size / 2.0
	ctrl.scale = Vector2.ZERO

	var tween := create_tween()
	tween.tween_property(ctrl, "scale", Vector2.ONE, duration).set_trans(trans_type).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ctrl, "modulate:a", 1.0, 0.1)
	await tween.finished

func _on_continue_button_pressed():
	emit_signal("continue_pressed")
