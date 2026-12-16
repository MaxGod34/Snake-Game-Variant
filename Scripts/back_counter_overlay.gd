extends CanvasLayer

signal back_counter_closed

var main_game: Node2D
var _trade: Dictionary = {}

var give_icon: TextureRect
var give_name_lbl: Label
var give_badge_lbl: Label
var give_desc_lbl: Label

var get_icon: TextureRect
var get_name_lbl: Label
var get_badge_lbl: Label
var get_desc_lbl: Label

var accept_btn: Button
var decline_btn: Button


func _ready() -> void:
	visible = false
	_build_ui()


func open_back_counter(p_main_game: Node2D) -> void:
	main_game = p_main_game
	_trade = GameManager.roll_larry_trade()
	if _trade.is_empty():
		back_counter_closed.emit()
		return

	var give_slot: DrinkSlot = _trade.give_slot
	var get_toy: DrinkData = _trade.get_toy

	give_icon.texture = _load_icon(give_slot.data)
	give_name_lbl.text = give_slot.data.display_name
	give_badge_lbl.text = GameManager.get_slot_badge_text(give_slot)
	give_desc_lbl.text = give_slot.data.base_desc

	get_icon.texture = _load_icon(get_toy)
	get_name_lbl.text = get_toy.display_name
	get_badge_lbl.text = "BASE"
	get_desc_lbl.text = "OC1: %s" % get_toy.oc_descs[0]

	accept_btn.text = "TRADE FOR %s" % get_toy.display_name.to_upper()
	decline_btn.text = "NO DEAL (KEEP %s)" % give_slot.data.display_name.to_upper()
	visible = true


func _on_accept_pressed() -> void:
	var res: Dictionary = GameManager.execute_larry_trade(_trade.give_idx, _trade.get_toy)
	if is_instance_valid(main_game):
		main_game.push_scaling_feed(res.msg, res.color)
		main_game.apply_persistent_upgrades()
		main_game.update_hud()
	visible = false
	back_counter_closed.emit()


func _on_decline_pressed() -> void:
	if is_instance_valid(main_game):
		main_game.push_scaling_feed("NO DEAL — KEPT %s" % _trade.give_slot.data.display_name.to_upper(), Color("#9aa3b2"))
	visible = false
	back_counter_closed.emit()


func _load_icon(drink: DrinkData) -> Texture2D:
	if drink != null and drink.icon_path != "" and ResourceLoader.exists(drink.icon_path):
		return load(drink.icon_path)
	return null


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.06, 0.03, 0.09, 0.84)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var root_panel := PanelContainer.new()
	root_panel.custom_minimum_size = Vector2(780, 420)
	root_panel.add_theme_stylebox_override("panel", _make_box(Color("#17111f"), Color("#b86bff"), 3, 20))
	center.add_child(root_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	root_panel.add_child(vbox)

	var title := Label.new()
	title.text = "LARRY'S BACK-ALLEY TRADE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("#d39cff"))
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "\"I've been eyeing that one... wanna swap?\""
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.modulate = Color("#b8a8cc")
	vbox.add_child(sub)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(row)

	# Left Card: Larry Wants
	var give_refs := _make_toy_card(row, "LARRY WANTS", Color("#ff8c8c"))
	give_icon = give_refs.icon
	give_name_lbl = give_refs.name
	give_badge_lbl = give_refs.badge
	give_desc_lbl = give_refs.desc

	var arrow := Label.new()
	arrow.text = "⇄"
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.add_theme_font_size_override("font_size", 36)
	arrow.modulate = Color.GOLD
	row.add_child(arrow)

	# Right Card: Larry Offers
	var get_refs := _make_toy_card(row, "LARRY OFFERS", Color.LIME_GREEN)
	get_icon = get_refs.icon
	get_name_lbl = get_refs.name
	get_badge_lbl = get_refs.badge
	get_desc_lbl = get_refs.desc

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	accept_btn = Button.new()
	accept_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	accept_btn.custom_minimum_size = Vector2(0, 46)
	accept_btn.pressed.connect(_on_accept_pressed)
	btn_row.add_child(accept_btn)

	decline_btn = Button.new()
	decline_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	decline_btn.custom_minimum_size = Vector2(0, 46)
	decline_btn.pressed.connect(_on_decline_pressed)
	btn_row.add_child(decline_btn)


func _make_toy_card(parent: HBoxContainer, header_text: String, border_col: Color) -> Dictionary:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_box(Color("#20182d"), border_col, 2, 14))
	parent.add_child(card)

	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 6)
	card.add_child(cv)

	var h := Label.new()
	h.text = header_text
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 12)
	h.modulate = border_col
	cv.add_child(h)

	var ic := TextureRect.new()
	ic.custom_minimum_size = Vector2(56, 56)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cv.add_child(ic)

	var n := Label.new()
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.add_theme_font_size_override("font_size", 20)
	n.add_theme_color_override("font_color", Color.GOLD)
	cv.add_child(n)

	var b := Label.new()
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", 12)
	b.modulate = Color("#9aa3b2")
	cv.add_child(b)

	var d := Label.new()
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 13)
	cv.add_child(d)

	return {"icon": ic, "name": n, "badge": b, "desc": d}


func _make_box(bg: Color, border: Color, border_w: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(8)
	s.set_content_margin_all(pad)
	return s
