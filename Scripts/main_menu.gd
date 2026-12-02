extends CanvasLayer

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

func _on_play_button_pressed() -> void:
	SceneTransition.transition_to("res://Scenes/Menus/selection_screen.tscn")


func _on_options_button_pressed() -> void:
	SceneTransition.transition_to("res://Scenes/Menus/options_menu.tscn")


func _on_quit_button_pressed() -> void:
	get_tree().quit()




func _on_the_shed_button_pressed() -> void:
	SceneTransition.transition_to("res://Scenes/Menus/the_shed.tscn")


func _on_fang_fund_button_pressed() -> void:
	SceneTransition.transition_to("res://Scenes/Menus/fang_fund_menu.tscn")
