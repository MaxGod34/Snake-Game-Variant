extends Button

#signal node_pressed(upgrade_key)
#signal node_mouse_entered(upgrade_key)
#signal node_mouse_exited(upgrade_key)

var upgrade_key: String = ""


func _ready():
	pass




# This is the master function that the tab controller will call.
func update_display(p_upgrade_key: String, current_level: int, max_level: int, is_unlocked: bool, theme_color: Color, accent_color: Color, theme_name: String = "Default"):
	self.upgrade_key = p_upgrade_key
	$IndicatorContainer.visible = true
	

	# We now create a unique StyleBox for each of the button's states.

	# -- The "Normal" Style (when the button is active and clickable) --
	var style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0, 0, 0, 0.4)
	style_normal.border_width_top = 8
	style_normal.border_width_bottom = 8
	style_normal.border_width_left = 8
	style_normal.border_width_right = 8
	
	
	if theme_name == "Frosty":
		# Create the cool "frosty" look for the Pulp-sicle Stand.
		style_normal.bg_color = Color(0.9, 0.9, 1.0, 0.1) # A faint, icy blue
		style_normal.border_color = theme_color # The rarity color (Gray, Blue, or Gold)
		style_normal.corner_radius_top_left = 4
		style_normal.corner_radius_top_right = 4
		style_normal.corner_radius_bottom_left = 4
		style_normal.corner_radius_bottom_right = 4
		style_normal.bg_color = Color(0, 0, 0, 0.4)
		style_normal.border_width_top = 8
		style_normal.border_width_bottom = 8
		style_normal.border_width_left = 8
		style_normal.border_width_right = 8
	else:
		if current_level >= max_level:
			style_normal.border_color = theme_color # A solid gold/accent border when maxed
		else:
			style_normal.border_color = accent_color # The default border color
	
	
	# -- The "Disabled" Style --
	var style_disabled = style_normal.duplicate() # Start with the same settings
	style_disabled.border_color = Color(0.3, 0.3, 0.3, 0.5) # A dull gray for the border
	#----Hovered
	var style_hovered = style_normal.duplicate()
	style_hovered.border_color = Color(theme_color.r, theme_color.g, theme_color.b, max(theme_color.a - 0.3, 0.0))
	#----Pressed
	var style_pressed = style_normal.duplicate()
	var pressed_color = theme_color.lightened(0.3)
	pressed_color.a = min(theme_color.a + 0.2, 1.0)
	style_pressed.border_color = pressed_color
	# Now, apply these new styles to the button's theme.
	self.add_theme_stylebox_override("normal", style_normal)
	self.add_theme_stylebox_override("disabled", style_disabled)
	self.add_theme_stylebox_override("hover", style_hovered)
	self.add_theme_stylebox_override("focus", style_hovered)
	self.add_theme_stylebox_override("pressed", style_pressed)

	
	# --- Update Level Indicators ---
	var indicator_container := get_node_or_null("IndicatorContainer")
	var level_label := _get_or_create_level_label()
	var is_infinite: bool = (max_level >= 999)

	if is_instance_valid(indicator_container):
		indicator_container.visible = not is_infinite
		for child in indicator_container.get_children():
			indicator_container.remove_child(child)
			child.queue_free()

	if is_infinite:
		level_label.visible = true
		level_label.text = "Lv.%d" % current_level
		level_label.add_theme_color_override(
			"font_color",
			accent_color if current_level > 0 else Color(0.75, 0.75, 0.75, 0.85)
		)
	else:
		level_label.visible = false
		if is_instance_valid(indicator_container):
			for i in range(max_level):
				var block = ColorRect.new()
				block.custom_minimum_size = Vector2(4, 4)
				# We now use the theme color for the "empty" blocks.
				block.color = Color.GOLD if i <= current_level else accent_color.darkened(0.5)
				block.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				block.anchor_left = 0.0
				block.anchor_top = 1.0
				block.anchor_right = 1.0
				block.anchor_bottom = 1.0
				indicator_container.add_child(block)
				
		# Dim the entire node if the prerequisites aren't met
		if not is_unlocked:
			modulate = Color(0.5, 0.5, 0.5)
			disabled = true
		else:
			modulate = Color.WHITE
			disabled = (current_level >= max_level)

func display_pulp_item(icon_tex: Texture2D, main_color: Color, _accent_color: Color, _style_name: String = "Frosty"):
	icon = icon_tex
	$IndicatorContainer.visible = false

	var style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0, 0, 0, 0.4)
	style_normal.border_color = main_color
	style_normal.set_border_width_all(16)
	style_normal.set_corner_radius_all(16)

	var style_hovered = style_normal.duplicate()
	style_hovered.border_color = Color(main_color.r, main_color.g, main_color.b, max(main_color.a - 0.3, 0.0))

	var style_pressed = style_normal.duplicate()
	var pressed_color = main_color.lightened(0.3)
	pressed_color.a = min(main_color.a + 0.2, 1.0)
	style_pressed.border_color = pressed_color

	# Keep a muted version of main_color on disabled so Curses stay visibly red
	# while Claimed items still dim via node.modulate = Color.GRAY
	var style_disabled = style_normal.duplicate()
	style_disabled.border_color = main_color.darkened(0.25)
	var level_label := get_node_or_null("LevelLabel") as Label
	if is_instance_valid(level_label):
		level_label.visible = false
	add_theme_stylebox_override("normal", style_normal)
	add_theme_stylebox_override("hover", style_hovered)
	add_theme_stylebox_override("focus", style_hovered)
	add_theme_stylebox_override("pressed", style_pressed)
	add_theme_stylebox_override("disabled", style_disabled)


func display_class_node(icon_tex: Texture2D, is_unlocked: bool, is_selected: bool, highest_tier: int) -> void:
	icon = icon_tex
	$IndicatorContainer.visible = false

	var hover_color := Color("a3d5ff") # Uniform base hover color across all classes
	var has_clear := highest_tier >= 0
	var tier_color: Color = DifficultyDial.TIER_COLORS.get(highest_tier, Color.WHITE) if has_clear else Color(0.3, 0.3, 0.3, 0.5)

	# Unhovered border: highest tier color if beaten; deep sky blue if selected unbeaten; subtle gray if unbeaten & unselected
	var normal_border: Color = tier_color
	if not has_clear and is_selected:
		normal_border = Color.DEEP_SKY_BLUE

	var style_normal := StyleBoxFlat.new()
	style_normal.set_corner_radius_all(8)
	style_normal.set_border_width_all(6 if is_selected else 4)
	style_normal.border_color = normal_border
	style_normal.bg_color = Color(normal_border.r, normal_border.g, normal_border.b, 0.18) if is_selected else Color(0, 0, 0, 0.4)

	var style_hovered := style_normal.duplicate()
	style_hovered.border_color = hover_color

	var style_pressed := style_normal.duplicate()
	style_pressed.border_color = hover_color.lightened(0.25)

	var style_disabled := style_normal.duplicate()
	style_disabled.border_color = Color(0.2, 0.2, 0.2, 0.4)
	style_disabled.bg_color = Color(0, 0, 0, 0.4)

	add_theme_stylebox_override("normal", style_normal)
	add_theme_stylebox_override("hover", style_hovered)
	add_theme_stylebox_override("focus", style_normal)
	add_theme_stylebox_override("pressed", style_pressed)
	add_theme_stylebox_override("disabled", style_disabled)

	disabled = not is_unlocked
	modulate = Color.WHITE if is_unlocked else Color.DARK_GRAY


func _get_or_create_level_label() -> Label:
	var lbl := get_node_or_null("LevelLabel") as Label
	if lbl != null:
		return lbl

	lbl = Label.new()
	lbl.name = "LevelLabel"
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 4)
	lbl.add_theme_font_override("font", preload("res://Assets/Fonts/easvhs.ttf"))
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.custom_minimum_size = Vector2(0, 48)
	add_child(lbl)
	return lbl
