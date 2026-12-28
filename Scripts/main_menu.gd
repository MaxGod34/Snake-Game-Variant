extends CanvasLayer

@onready var debug_panel = $DEBUGpanel
@onready var reset_save_btn: Button = $DEBUGpanel/ResetSaveBtn

func _ready() -> void:
	var fangs_label = $PlayerProfilePanel/XPDisplayRow/FangsLabel
	var avatar_rect = $PlayerProfilePanel/XPDisplayRow/ProfilePicture
	
	
	var player_fangs = int(SaveManager.save_data.serpent_fangs)
	var avatar_key = SaveManager.save_data.equipped_cosmetics.avatar
	
	fangs_label.text = "%s" % player_fangs
	if player_fangs < 0:
		fangs_label.text = "Fangless"
	
	var avatar_rules = GameManager.cosmetic_data.Avatars.get(avatar_key)
	if avatar_rules and ResourceLoader.exists(avatar_rules.icon_path):
		avatar_rect.texture = load(avatar_rules.icon_path)
	else:
		avatar_rect.texture = preload("res://Assets/questionicon.png")
	reset_save_btn.pressed.connect(_on_reset_fangs_pressed)
	debug_panel.visible = false
	# Disabled Dec 18, 2026 for gameplay feedback and crash prevention
	$CenterContainer/VBoxContainer/FangFundButton.disabled = true
	$CenterContainer/VBoxContainer/TheShedButton.disabled = true
	$CenterContainer/VBoxContainer/OptionsButton.disabled = true

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_F1"):
		debug_panel.visible = true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.keycode == KEY_R:
			_on_play_button_pressed()

func _on_play_button_pressed() -> void:
	SceneTransition.transition_to("res://Scenes/main.tscn")


func _on_options_button_pressed() -> void:
	SceneTransition.transition_to("res://Scenes/Menus/options_menu.tscn")


func _on_quit_button_pressed() -> void:
	get_tree().quit()

func _on_reset_fangs_pressed() -> void:
	SaveManager.reset_save_data()
	SceneTransition.transition_to("res://Scenes/Menus/main_menu.tscn")


func _on_the_shed_button_pressed() -> void:
	SceneTransition.transition_to("res://Scenes/Menus/the_shed.tscn")


func _on_fang_fund_button_pressed() -> void:
	SceneTransition.transition_to("res://Scenes/Menus/fang_fund_menu.tscn")
