extends CanvasLayer

signal back_counter_closed

var main_game: Node2D
var favor_offers: Array[Dictionary] = []
var favor_claimed_this_visit: bool = false

var cash_label: Label
var favor_header_lbl: Label
var favor_row: HBoxContainer
var pap_header_lbl: Label
var pap_row: HBoxContainer
var slip_out_btn: Button
var overclock_banner: Label


func _ready() -> void:
	visible = false
	_build_ui()
	if not GameManager.drink_overclocked.is_connected(_on_drink_overclocked):
		GameManager.drink_overclocked.connect(_on_drink_overclocked)


func open_back_counter(p_main_game: Node2D) -> void:
	main_game = p_main_game
	favor_claimed_this_visit = false
	favor_offers = GameManager.roll_larry_favors(3)
	visible = true
	_refresh_ui()


func _close_back_counter() -> void:
	visible = false
	back_counter_closed.emit()


func _on_favor_pressed(favor_id: String) -> void:
	if favor_claimed_this_visit:
		return
	var res: Dictionary = GameManager.buy_larry_favor(favor_id)
	if not res.ok:
		return
	favor_claimed_this_visit = true
	if is_instance_valid(main_game):
		main_game.push_scaling_feed(res.msg, res.color)
		main_game.apply_persistent_upgrades()
		main_game.update_hud()
	_refresh_ui()


func _on_fangshot_pressed(slot: DrinkSlot) -> void:
	if not GameManager.fangshi_shot_drink(slot):
		return
	if is_instance_valid(main_game):
		main_game.push_scaling_feed("★ %s -> OC%d! ★" % [slot.data.display_name.to_upper(), slot.oc_level], Color.GOLD)
		main_game.apply_persistent_upgrades()
		main_game.update_hud()
	_refresh_ui()


func _refresh_ui() -> void:
	cash_label.text = "$%d" % GameManager.juice
	var fav_cost: int = GameManager.get_larry_favor_cost()
	favor_header_lbl.text = "LARRY'S FAVORS  —  PICK 1 THIS VISIT  ($%d | NEXT +$5)" % fav_cost

	# 1. Top Row: 3 Rotating Vital Favors
	for child in favor_row.get_children():
		child.queue_free()

	for fav: Dictionary in favor_offers:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_box(Color("#1f172b"), Color("#3a3245") if favor_claimed_this_visit else Color("#d39cff"), 2, 12))
		favor_row.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var n_lbl := Label.new()
		n_lbl.text = fav.name
		n_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n_lbl.add_theme_font_size_override("font_size", 18)
		n_lbl.add_theme_color_override("font_color", Color.LIME_GREEN)
		cv.add_child(n_lbl)

		var d_lbl := Label.new()
		d_lbl.text = fav.desc
		d_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		d_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.add_theme_font_size_override("font_size", 12)
		cv.add_child(d_lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 36)
		btn.text = "CLAIMED" if favor_claimed_this_visit else "TAKE FAVOR  ($%d)" % fav_cost
		btn.disabled = favor_claimed_this_visit or GameManager.juice < fav_cost
		btn.pressed.connect(_on_favor_pressed.bind(fav.id))
		cv.add_child(btn)

	# 2. Bottom Row: Pack-a-Punch Machine (Broken until Valve, else all 3 held Toys)
	for child in pap_row.get_children():
		child.queue_free()

	if not GameManager.has_valve:
		pap_header_lbl.text = "FANGSHOT MACHINE  —  OUT OF ORDER"
		var lock_p := PanelContainer.new()
		lock_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lock_p.add_theme_stylebox_override("panel", _make_box(Color("#24121b"), Color("#ff5ca3"), 2, 16))
		pap_row.add_child(lock_p)

		var ll := Label.new()
		ll.text = "BROKEN VALVE  —  MACHINE OFFLINE\nFind the Missing Valve ($5) at the Drive-Thru (or Boss 1) to unlock OC1 ($50) & OC2 ($100)."
		ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ll.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ll.add_theme_font_size_override("font_size", 15)
		ll.add_theme_color_override("font_color", Color("#ff8cb8"))
		lock_p.add_child(ll)
	else:
		pap_header_lbl.text = "FANG-SHOT  —  OC1 ($50)  ->  OC2 ($100)"
		if GameManager.tray.is_empty():
			var empty_lbl := Label.new()
			empty_lbl.text = "NO TOYS OWNED YET — Roll the $15 Box at the Drive-Thru!"
			empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			pap_row.add_child(empty_lbl)
		else:
			for slot: DrinkSlot in GameManager.tray:
				var maxed: bool = slot.oc_level >= 2
				var next_tier: int = slot.oc_level + 1
				var cost: int = GameManager.get_next_fangshot_cost(slot)
				var border_col: Color = Color.GOLD if maxed else (Color("#ff5ca3") if next_tier == 2 else Color("#4da6ff"))

				var card := PanelContainer.new()
				card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				card.add_theme_stylebox_override("panel", _make_box(Color("#1f172b"), border_col, 2, 12))
				pap_row.add_child(card)

				var cv := VBoxContainer.new()
				cv.add_theme_constant_override("separation", 6)
				card.add_child(cv)

				var t_lbl := Label.new()
				t_lbl.text = "★ MAXED (OC2)" if maxed else ("BASE -> OC1" if next_tier == 1 else "OC1 -> OC2")
				t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				t_lbl.add_theme_font_size_override("font_size", 11)
				t_lbl.modulate = border_col
				cv.add_child(t_lbl)

				var name_lbl := Label.new()
				name_lbl.text = slot.data.display_name
				name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				name_lbl.add_theme_font_size_override("font_size", 19)
				cv.add_child(name_lbl)

				var desc_lbl := Label.new()
				desc_lbl.text = slot.data.oc_descs[1] if maxed else GameManager.get_next_oc_desc(slot)
				desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
				desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				desc_lbl.add_theme_font_size_override("font_size", 13)
				cv.add_child(desc_lbl)

				var btn := Button.new()
				btn.custom_minimum_size = Vector2(0, 38)
				if maxed:
					btn.text = "★ MAXED"
					btn.disabled = true
				else:
					btn.text = "FANG-SHOT OC%d  ($%d)" % [next_tier, cost]
					btn.disabled = GameManager.juice < cost
					btn.pressed.connect(_on_fangshot_pressed.bind(slot))
				cv.add_child(btn)


func _on_drink_overclocked(slot: DrinkSlot) -> void:
	if not visible or slot == null or slot.data == null:
		return
	overclock_banner.text = "★ %s -> OC%d ★" % [slot.data.display_name.to_upper(), slot.oc_level]
	overclock_banner.visible = true
	overclock_banner.modulate = Color.WHITE
	var t := create_tween()
	t.tween_property(overclock_banner, "modulate:a", 0.0, 0.45).set_delay(1.4)
	t.tween_callback(overclock_banner.hide)


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.06, 0.03, 0.09, 0.82)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var root_panel := PanelContainer.new()
	root_panel.custom_minimum_size = Vector2(900, 580)
	root_panel.add_theme_stylebox_override("panel", _make_box(Color("#17111f"), Color("#b86bff"), 3, 18))
	center.add_child(root_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	root_panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "LARRY'S BACK COUNTER"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("#d39cff"))
	header.add_child(title)

	cash_label = Label.new()
	cash_label.add_theme_font_size_override("font_size", 32)
	cash_label.add_theme_color_override("font_color", Color.GOLD)
	header.add_child(cash_label)

	favor_header_lbl = Label.new()
	favor_header_lbl.add_theme_font_size_override("font_size", 14)
	favor_header_lbl.add_theme_color_override("font_color", Color("#d39cff"))
	vbox.add_child(favor_header_lbl)

	favor_row = HBoxContainer.new()
	favor_row.add_theme_constant_override("separation", 12)
	favor_row.custom_minimum_size = Vector2(0, 150)
	vbox.add_child(favor_row)

	pap_header_lbl = Label.new()
	pap_header_lbl.add_theme_font_size_override("font_size", 14)
	pap_header_lbl.add_theme_color_override("font_color", Color.GOLD)
	vbox.add_child(pap_header_lbl)

	pap_row = HBoxContainer.new()
	pap_row.add_theme_constant_override("separation", 12)
	pap_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(pap_row)

	slip_out_btn = Button.new()
	slip_out_btn.text = "<-  SLIP OUT TO NEXT GARDEN"
	slip_out_btn.custom_minimum_size = Vector2(0, 44)
	slip_out_btn.pressed.connect(_close_back_counter)
	vbox.add_child(slip_out_btn)

	overclock_banner = Label.new()
	overclock_banner.visible = false
	overclock_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overclock_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overclock_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	overclock_banner.offset_top = 24
	overclock_banner.add_theme_font_size_override("font_size", 24)
	overclock_banner.add_theme_color_override("font_color", Color.GOLD)
	add_child(overclock_banner)


func _make_box(bg: Color, border: Color, border_w: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(8)
	s.set_content_margin_all(pad)
	return s
