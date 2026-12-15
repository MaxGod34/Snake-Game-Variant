extends CanvasLayer

signal drive_thru_closed

var main_game: Node2D
var current_offer: DrinkData = null
var seen_ids: Array[StringName] = []
var box_opened: bool = false
var box_resolved: bool = false
var valve_offered: bool = false
var refreshes_used: int = 0
var is_rolling: bool = false

var cash_label: Label
var header_meta_label: Label
var tray_row: HBoxContainer
var roll_box_btn: Button
var offer_panel: PanelContainer
var offer_icon_rect: TextureRect
var offer_name_lbl: Label
var offer_desc_lbl: Label
var offer_action_row: HBoxContainer
var claim_btn: Button
var pass_btn: Button
var valve_btn: Button
var refresh_btn: Button
var pull_out_btn: Button


func _ready() -> void:
	visible = false
	_build_ui()


func open_drive_thru(p_main_game: Node2D, _p_is_post_boss: bool = false) -> void:
	main_game = p_main_game
	refreshes_used = 0
	box_opened = false
	box_resolved = false
	is_rolling = false
	current_offer = null
	seen_ids.clear()
	GameManager.register_drive_thru_visit()
	valve_offered = GameManager.drink_pool.roll_valve_appearance(GameManager)
	visible = true
	_refresh_ui()


func _close_drive_thru() -> void:
	if is_rolling or (box_opened and not box_resolved and current_offer != null):
		return
	visible = false
	drive_thru_closed.emit()


func _roll_one_toy() -> void:
	current_offer = GameManager.drink_pool.roll_drive_thru_single(GameManager, seen_ids)
	if current_offer != null:
		seen_ids.append(current_offer.id)


func _on_roll_box_pressed() -> void:
	if is_rolling or box_opened or box_resolved:
		return
	if not GameManager.spend_juice(GameManager.get_box_cost()):
		return
	_roll_one_toy()
	if current_offer == null:
		return
	if is_instance_valid(main_game):
		main_game.update_hud()
	_play_box_roll_anim(current_offer)


func _on_claim_pressed() -> void:
	if is_rolling or not box_opened or box_resolved or current_offer == null:
		return
	var res: Dictionary = GameManager.claim_drive_thru_drink(current_offer, -1)
	if not res.ok:
		return
	box_resolved = true
	if is_instance_valid(main_game):
		main_game.push_scaling_feed(res.msg, res.color)
		main_game.apply_persistent_upgrades()
		main_game.update_hud()
	_refresh_ui()


func _on_swap_slot_pressed(slot_idx: int) -> void:
	if is_rolling or not box_opened or box_resolved or current_offer == null:
		return
	var res: Dictionary = GameManager.claim_drive_thru_drink(current_offer, slot_idx)
	if not res.ok:
		return
	box_resolved = true
	if is_instance_valid(main_game):
		main_game.push_scaling_feed(res.msg, res.color)
		main_game.apply_persistent_upgrades()
		main_game.update_hud()
	_refresh_ui()


func _on_pass_pressed() -> void:
	if is_rolling or not box_opened or box_resolved or current_offer == null:
		return
	box_resolved = true
	if is_instance_valid(main_game):
		main_game.push_scaling_feed("PASSED ON %s" % current_offer.display_name.to_upper(), Color("#9aa3b2"))
	_refresh_ui()


func _on_refresh_pressed() -> void:
	if is_rolling or not box_opened or box_resolved:
		return
	var cost: int = GameManager.get_refresh_cost(refreshes_used)
	if cost > 0 and not GameManager.spend_juice(cost):
		return
	refreshes_used += 1
	_roll_one_toy()
	if current_offer == null:
		return
	if is_instance_valid(main_game):
		main_game.update_hud()
	_play_box_roll_anim(current_offer)


func _on_buy_valve_pressed() -> void:
	if is_rolling:
		return
	var res: Dictionary = GameManager.buy_missing_valve()
	if not res.ok:
		return
	valve_offered = false
	if is_instance_valid(main_game):
		main_game.push_scaling_feed(res.msg, res.color)
		main_game.update_hud()
	_refresh_ui()


func _refresh_ui() -> void:
	cash_label.text = "$%d" % GameManager.juice
	var next_g: int = GameManager.current_garden + 1
	var tray_full: bool = GameManager.tray.size() >= GameManager.MAX_TRAY_SLOTS
	header_meta_label.text = "NEXT: GARDEN %d (Req: x%d)  |  SLOTS: %d / %d  |  PAP VALVE: %s" % [
		next_g, GameManager.get_effective_garden_goal(next_g),
		GameManager.tray.size(), GameManager.MAX_TRAY_SLOTS,
		"ONLINE" if GameManager.has_valve else "MISSING"
	]

	# 1. Top 3-Slot Tray Compare / Swap Strip
	for child in tray_row.get_children():
		child.queue_free()

	for i in range(GameManager.MAX_TRAY_SLOTS):
		var slot: DrinkSlot = GameManager.tray[i] if i < GameManager.tray.size() else null
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var can_swap: bool = (slot != null and box_opened and not box_resolved and not is_rolling and current_offer != null and tray_full)
		var border_col: Color = Color.GOLD if can_swap else (Color("#4da6ff") if slot != null else Color("#333845"))
		card.add_theme_stylebox_override("panel", _make_box(Color("#1a1f2b"), border_col, 2, 10))
		tray_row.add_child(card)

		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		if slot == null:
			var empty_lbl := Label.new()
			empty_lbl.text = "SLOT %d\n(EMPTY)" % (i + 1)
			empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty_lbl.modulate = Color(1.0, 1.0, 1.0, 0.35)
			cv.add_child(empty_lbl)
		else:
			var icon := TextureRect.new()
			icon.custom_minimum_size = Vector2(36, 36)
			icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture = _load_toy_icon(slot.data)
			cv.add_child(icon)

			var t_lbl := Label.new()
			t_lbl.text = "%s  [%s]" % [slot.data.display_name, GameManager.get_slot_badge_text(slot)]
			t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			t_lbl.add_theme_font_size_override("font_size", 14)
			cv.add_child(t_lbl)

			var d_lbl := Label.new()
			d_lbl.text = slot.data.base_desc
			d_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			d_lbl.add_theme_font_size_override("font_size", 11)
			d_lbl.modulate = Color("#b8c2d4")
			cv.add_child(d_lbl)

			if can_swap:
				var sb := Button.new()
				sb.text = "SWAP THIS  (+$%d)" % GameManager.get_sell_refund(slot)
				sb.pressed.connect(_on_swap_slot_pressed.bind(i))
				cv.add_child(sb)

	# 2. Mystery Box Center Area
	roll_box_btn.visible = not box_opened
	offer_panel.visible = box_opened

	var b_cost: int = GameManager.get_box_cost()
	var sale_tag: String = "  (G0 GRAND OPENING SALE!)" if GameManager.is_garden_zero() else ""
	roll_box_btn.text = "ROLL MYSTERY BOX  ($%d)%s\n1 SUPED-UP TOY" % [b_cost, sale_tag]
	roll_box_btn.disabled = is_rolling or GameManager.juice < b_cost

	claim_btn.visible = not tray_full
	pass_btn.visible = tray_full

	if is_rolling:
		claim_btn.text = "ROLLING..."
		claim_btn.disabled = true
		pass_btn.text = "ROLLING..."
		pass_btn.disabled = true
	elif current_offer != null:
		offer_icon_rect.texture = _load_toy_icon(current_offer)
		offer_name_lbl.text = current_offer.display_name
		offer_name_lbl.modulate = Color.GOLD
		offer_desc_lbl.text = current_offer.base_desc
		offer_desc_lbl.modulate = Color.WHITE
		claim_btn.text = "CLAIMED" if box_resolved else "CLAIM SAUCE"
		claim_btn.disabled = box_resolved
		pass_btn.text = "RESOLVED" if box_resolved else "PASS (KEEP CURRENT 3)"
		pass_btn.disabled = box_resolved

	# 3. Missing Valve ($5 pop-up)
	valve_btn.visible = valve_offered and not GameManager.has_valve
	if valve_btn.visible:
		valve_btn.text = "★ MISSING VALVE FOUND!  BUY FOR $%d  (FIXES LARRY'S PAP MACHINE)" % GameManager.VALVE_COST
		valve_btn.disabled = is_rolling or GameManager.juice < GameManager.VALVE_COST

	# 4. Footer
	var r_cost: int = GameManager.get_refresh_cost(refreshes_used)
	refresh_btn.visible = box_opened and not box_resolved
	refresh_btn.text = "REROLL BOX (FREE)" if r_cost == 0 else "REROLL BOX ($%d)" % r_cost
	refresh_btn.disabled = is_rolling or (not box_opened) or box_resolved or GameManager.juice < r_cost

	pull_out_btn.disabled = is_rolling or (box_opened and not box_resolved and current_offer != null)
	if is_rolling:
		pull_out_btn.text = "ROLLING..."
	elif pull_out_btn.disabled:
		pull_out_btn.text = "SWAP OR PASS TO LEAVE" if tray_full else "CLAIM TO PULL OUT"
	else:
		pull_out_btn.text = "PULL OUT  ->"


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.05, 0.06, 0.09, 0.82)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var root_panel := PanelContainer.new()
	root_panel.custom_minimum_size = Vector2(860, 560)
	root_panel.add_theme_stylebox_override("panel", _make_box(Color("#151821"), Color("#ff9472"), 3, 18))
	center.add_child(root_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	root_panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var title := Label.new()
	title.text = "SMOOTHIE DRIVE-THRU  —  MYSTERY BOX"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#ff9472"))
	title_box.add_child(title)

	header_meta_label = Label.new()
	header_meta_label.add_theme_font_size_override("font_size", 13)
	header_meta_label.add_theme_color_override("font_color", Color("#9aa3b2"))
	title_box.add_child(header_meta_label)

	cash_label = Label.new()
	cash_label.add_theme_font_size_override("font_size", 32)
	cash_label.add_theme_color_override("font_color", Color.GOLD)
	header.add_child(cash_label)

	tray_row = HBoxContainer.new()
	tray_row.add_theme_constant_override("separation", 10)
	tray_row.custom_minimum_size = Vector2(0, 145)
	vbox.add_child(tray_row)

	roll_box_btn = Button.new()
	roll_box_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roll_box_btn.add_theme_font_size_override("font_size", 22)
	roll_box_btn.pressed.connect(_on_roll_box_pressed)
	vbox.add_child(roll_box_btn)

	offer_panel = PanelContainer.new()
	offer_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	offer_panel.add_theme_stylebox_override("panel", _make_box(Color("#1e2330"), Color("#ff9472"), 2, 16))
	vbox.add_child(offer_panel)

	var ov := VBoxContainer.new()
	ov.alignment = BoxContainer.ALIGNMENT_CENTER
	ov.add_theme_constant_override("separation", 10)
	offer_panel.add_child(ov)

	# Icon goes FIRST in `ov` so it sits right above the Toy name
	offer_icon_rect = TextureRect.new()
	offer_icon_rect.custom_minimum_size = Vector2(72, 72)
	offer_icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	offer_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	offer_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	offer_icon_rect.pivot_offset = Vector2(36, 36)
	ov.add_child(offer_icon_rect)

	offer_name_lbl = Label.new()
	offer_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	offer_name_lbl.add_theme_font_size_override("font_size", 26)
	offer_name_lbl.add_theme_color_override("font_color", Color.GOLD)
	ov.add_child(offer_name_lbl)

	offer_desc_lbl = Label.new()
	offer_desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	offer_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	offer_desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	offer_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	offer_desc_lbl.add_theme_font_size_override("font_size", 17)
	ov.add_child(offer_desc_lbl)

	offer_action_row = HBoxContainer.new()
	offer_action_row.add_theme_constant_override("separation", 12)
	ov.add_child(offer_action_row)

	claim_btn = Button.new()
	claim_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	claim_btn.custom_minimum_size = Vector2(0, 42)
	claim_btn.pressed.connect(_on_claim_pressed)
	offer_action_row.add_child(claim_btn)

	pass_btn = Button.new()
	pass_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass_btn.custom_minimum_size = Vector2(0, 42)
	pass_btn.pressed.connect(_on_pass_pressed)
	offer_action_row.add_child(pass_btn)

	valve_btn = Button.new()
	valve_btn.custom_minimum_size = Vector2(0, 42)
	valve_btn.add_theme_color_override("font_color", Color.GOLD)
	valve_btn.pressed.connect(_on_buy_valve_pressed)
	vbox.add_child(valve_btn)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	vbox.add_child(footer)

	refresh_btn = Button.new()
	refresh_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_btn.custom_minimum_size = Vector2(0, 44)
	refresh_btn.pressed.connect(_on_refresh_pressed)
	footer.add_child(refresh_btn)

	pull_out_btn = Button.new()
	pull_out_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pull_out_btn.custom_minimum_size = Vector2(0, 44)
	pull_out_btn.pressed.connect(_close_drive_thru)
	footer.add_child(pull_out_btn)


func _make_box(bg: Color, border: Color, border_w: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(8)
	s.set_content_margin_all(pad)
	return s


func _load_toy_icon(drink: DrinkData) -> Texture2D:
	if drink != null and drink.icon_path != "" and ResourceLoader.exists(drink.icon_path):
		return load(drink.icon_path)
	return null


func _play_box_roll_anim(final_drink: DrinkData) -> void:
	is_rolling = true
	box_opened = true
	_refresh_ui()

	var reel_pool: Array = GameManager.drink_pool.all_drinks.values().filter(
		func(d): return d.rarity == DrinkData.Rarity.COMMON
	)
	offer_desc_lbl.text = "ROLLING BOX..."
	offer_desc_lbl.modulate = Color("#9aa3b2")

	var delays: Array[float] = [0.04, 0.04, 0.05, 0.05, 0.06, 0.07, 0.08, 0.09, 0.11, 0.13, 0.16, 0.20]
	for d: float in delays:
		var fake: DrinkData = reel_pool.pick_random()
		offer_name_lbl.text = fake.display_name
		offer_name_lbl.modulate = Color("#b8c2d4")
		offer_icon_rect.texture = _load_toy_icon(fake)
		offer_icon_rect.scale = Vector2(0.92, 0.92)
		await get_tree().create_timer(d).timeout

	offer_name_lbl.text = final_drink.display_name
	offer_name_lbl.modulate = Color.GOLD
	offer_icon_rect.texture = _load_toy_icon(final_drink)
	offer_desc_lbl.modulate = Color.WHITE
	var pop := create_tween()
	pop.tween_property(offer_icon_rect, "scale", Vector2(1.25, 1.25), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(offer_icon_rect, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE)

	is_rolling = false
	_refresh_ui()
