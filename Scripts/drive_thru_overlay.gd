extends CanvasLayer

signal drive_thru_closed

const CURRENCY_SYMBOL: String = "$" # Swap to " L" anytime if you stick with Litres

const TIER_COLORS: Dictionary = {
	PulpBundleData.Tier.COMMON: Color("#b8c0cc"),
	PulpBundleData.Tier.RARE: Color("#4da6ff"),
}

var main_game: Node2D
var shelf_bundles: Array[PulpBundleData] = []
var slot_bought: Array[bool] = [false, false, false]
var refreshes_used: int = 0

# --- Dynamic UI References ---
var cash_label: Label
var header_meta_label: Label
var card_slots: Array[Dictionary] = []

var voucher_title_label: Label
var voucher_desc_label: Label
var voucher_stamp_label: Label
var voucher_buy_btn: Button

var refresh_btn: Button
var pull_out_btn: Button
var awakening_banner: Label


func _ready() -> void:
	visible = false
	_build_ui()
	if not GameManager.set_awakened.is_connected(_on_set_awakened):
		GameManager.set_awakened.connect(_on_set_awakened)


func open_drive_thru(p_main_game: Node2D, _is_post_boss: bool = false) -> void:
	main_game = p_main_game
	refreshes_used = 0
	GameManager.register_drive_thru_visit()
	_roll_new_shelf()
	visible = true
	_refresh_ui()


func _close_drive_thru() -> void:
	visible = false
	drive_thru_closed.emit()


func _roll_new_shelf() -> void:
	shelf_bundles = GameManager.stand_pool.roll_drive_thru_shelf(GameManager)
	while shelf_bundles.size() < 3:
		shelf_bundles.append(null)
	slot_bought = [false, false, false]


# --- ACTIONS ---
func _on_buy_card_pressed(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= shelf_bundles.size() or slot_bought[slot_idx]:
		return
	var bundle: PulpBundleData = shelf_bundles[slot_idx]
	if bundle == null:
		return
	var cost: int = GameManager.get_stand_card_cost(bundle.tier)
	if not GameManager.spend_juice(cost):
		return

	slot_bought[slot_idx] = true
	GameManager.apply_bundle_immediately(bundle)
	if is_instance_valid(main_game):
		main_game.apply_persistent_upgrades()
		main_game.update_hud()
	_refresh_ui()


func _on_buy_voucher_pressed() -> void:
	if GameManager.buy_active_voucher():
		if is_instance_valid(main_game):
			main_game.update_hud()
		_refresh_ui()


func _on_refresh_pressed() -> void:
	var cost: int = GameManager.get_refresh_cost(refreshes_used)
	if cost > 0 and not GameManager.spend_juice(cost):
		return
	refreshes_used += 1
	GameManager.total_rerolls_this_run += 1
	_roll_new_shelf()
	if is_instance_valid(main_game):
		main_game.update_hud()
	_refresh_ui()


# --- UI REFRESH ---
func _refresh_ui() -> void:
	cash_label.text = "%s%d" % [CURRENCY_SYMBOL, GameManager.juice]
	var next_garden: int = GameManager.current_garden + 1
	var next_goal: int = GameManager.get_effective_garden_goal(next_garden)
	header_meta_label.text = "NEXT: GARDEN %d  |  GOAL %d" % [next_garden, next_goal]

	# 1. Update 3-Card Menu Shelf (2 Common + 1 Rare)
	for i in range(3):
		var ui: Dictionary = card_slots[i]
		var bundle: PulpBundleData = shelf_bundles[i] if i < shelf_bundles.size() else null

		if bundle == null:
			ui.panel_style.border_color = Color("#444444")
			ui.tier_lbl.text = "EMPTY"
			ui.tier_lbl.modulate = Color("#666666")
			ui.icon_rect.texture = null
			ui.name_lbl.text = "OUT OF STOCK"
			ui.set_lbl.text = ""
			ui.desc_lbl.text = "No remaining items in this pool."
			ui.buy_btn.text = "---"
			ui.buy_btn.disabled = true
			continue

		var tier_col: Color = TIER_COLORS.get(bundle.tier, Color.WHITE)
		ui.panel_style.border_color = Color("#3a3a3a") if slot_bought[i] else tier_col
		ui.tier_lbl.text = "RARE" if bundle.tier == PulpBundleData.Tier.RARE else "COMMON"
		ui.tier_lbl.modulate = tier_col
		ui.icon_rect.texture = bundle.icon
		ui.name_lbl.text = bundle.display_name if bundle.display_name != "" else String(bundle.id).capitalize()
		ui.desc_lbl.text = bundle.description

		# Set progress readout
		if bundle.set_id != PulpBundleData.BundleSet.NONE:
			var info: Dictionary = GameManager.SET_AWAKENING_INFO.get(bundle.set_id, {})
			var req: int = int(info.get("required", 3))
			var owned: int = GameManager.get_owned_piece_count_for_set(bundle.set_id)
			var bundle_set_name: String = str(info.get("title", "SET")).replace(" AWAKENED", "")
			if not slot_bought[i] and not GameManager.is_set_awakened(bundle.set_id) and (owned + 1) >= req:
				ui.set_lbl.text = "★ COMPLETES %s (%d/%d)" % [bundle_set_name, owned, req]
				ui.set_lbl.modulate = Color.GOLD
			else:
				ui.set_lbl.text = "%s (%d/%d)" % [bundle_set_name, owned, req]
				ui.set_lbl.modulate = Color("#a8d5ff")
		else:
			ui.set_lbl.text = "STANDALONE"
			ui.set_lbl.modulate = Color("#777777")

		var cost: int = GameManager.get_stand_card_cost(bundle.tier)
		if slot_bought[i]:
			ui.buy_btn.text = "SOLD"
			ui.buy_btn.disabled = true
		else:
			ui.buy_btn.text = "BUY  %s%d" % [CURRENCY_SYMBOL, cost]
			ui.buy_btn.disabled = GameManager.juice < cost

	# 2. Update Punch Card (3-Visit Rotating Voucher)
	var stamp_in_cycle: int = ((GameManager.drive_thru_visits - 1) % 3) + 1
	var v_id: String = GameManager.active_voucher_id
	if v_id == "" or not GameManager.VOUCHERS.has(v_id):
		voucher_title_label.text = "PUNCH CARD: ALL CLAIMED"
		voucher_desc_label.text = "No vouchers left in rotation."
		voucher_stamp_label.text = ""
		voucher_buy_btn.text = "DONE"
		voucher_buy_btn.disabled = true
	else:
		var v: Dictionary = GameManager.VOUCHERS[v_id]
		var v_owned: bool = GameManager.has_voucher(v_id)
		var v_cost: int = int(v["cost"])
		voucher_title_label.text = "PUNCH CARD: %s" % str(v["name"]).to_upper()
		voucher_desc_label.text = str(v["desc"])
		voucher_stamp_label.text = "Visit %d / 3 before swap" % stamp_in_cycle
		if v_owned:
			voucher_buy_btn.text = "OWNED"
			voucher_buy_btn.disabled = true
		else:
			voucher_buy_btn.text = "STAMP  %s%d" % [CURRENCY_SYMBOL, v_cost]
			voucher_buy_btn.disabled = GameManager.juice < v_cost

	# 3. Update Refresh Button
	var r_cost: int = GameManager.get_refresh_cost(refreshes_used)
	refresh_btn.text = "REFRESH MENU  (FREE)" if r_cost == 0 else "REFRESH MENU  (%s%d)" % [CURRENCY_SYMBOL, r_cost]
	refresh_btn.disabled = GameManager.juice < r_cost


func _on_set_awakened(_set_id: int, title: String, desc: String) -> void:
	if not visible:
		return
	awakening_banner.text = "★ %s ★\n%s" % [title, desc]
	awakening_banner.visible = true
	awakening_banner.modulate = Color.WHITE
	var t := create_tween()
	t.tween_property(awakening_banner, "modulate:a", 0.0, 0.5).set_delay(2.0)
	t.tween_callback(awakening_banner.hide)


# --- PROCEDURAL LAYOUT BUILDER (ZERO SCENE-PATH FRAGILITY) ---
func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.05, 0.06, 0.09, 0.78)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var root_panel := PanelContainer.new()
	root_panel.custom_minimum_size = Vector2(820, 520)
	root_panel.add_theme_stylebox_override("panel", _make_box(Color("#151821"), Color("#ff9472"), 3, 18))
	center.add_child(root_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	root_panel.add_child(vbox)

	# --- HEADER ---
	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var title := Label.new()
	title.text = "SMOOTHIE DRIVE-THRU"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#ff9472"))
	title_box.add_child(title)

	header_meta_label = Label.new()
	header_meta_label.add_theme_font_size_override("font_size", 14)
	header_meta_label.add_theme_color_override("font_color", Color("#9aa3b2"))
	title_box.add_child(header_meta_label)

	cash_label = Label.new()
	cash_label.add_theme_font_size_override("font_size", 32)
	cash_label.add_theme_color_override("font_color", Color.GOLD)
	cash_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(cash_label)

	# --- 3-CARD SHELF ---
	var shelf_row := HBoxContainer.new()
	shelf_row.add_theme_constant_override("separation", 14)
	shelf_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(shelf_row)

	for i in range(3):
		var card_panel := PanelContainer.new()
		card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var style := _make_box(Color("#1e2330"), Color("#b8c0cc"), 2, 12)
		card_panel.add_theme_stylebox_override("panel", style)
		shelf_row.add_child(card_panel)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		card_panel.add_child(cv)

		var tier_lbl := Label.new()
		tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tier_lbl.add_theme_font_size_override("font_size", 12)
		cv.add_child(tier_lbl)

		var icon_rect := TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(64, 64)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cv.add_child(icon_rect)

		var name_lbl := Label.new()
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.add_theme_font_size_override("font_size", 18)
		cv.add_child(name_lbl)

		var set_lbl := Label.new()
		set_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		set_lbl.add_theme_font_size_override("font_size", 12)
		cv.add_child(set_lbl)

		var desc_lbl := Label.new()
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 14)
		desc_lbl.add_theme_color_override("font_color", Color("#d3dae6"))
		cv.add_child(desc_lbl)

		var buy_btn := Button.new()
		buy_btn.custom_minimum_size = Vector2(0, 40)
		buy_btn.pressed.connect(_on_buy_card_pressed.bind(i))
		cv.add_child(buy_btn)

		card_slots.append({
			"panel_style": style,
			"tier_lbl": tier_lbl,
			"icon_rect": icon_rect,
			"name_lbl": name_lbl,
			"set_lbl": set_lbl,
			"desc_lbl": desc_lbl,
			"buy_btn": buy_btn,
		})

	# --- PUNCH CARD STRIP ---
	var voucher_panel := PanelContainer.new()
	voucher_panel.add_theme_stylebox_override("panel", _make_box(Color("#211d16"), Color.GOLD, 2, 10))
	vbox.add_child(voucher_panel)

	var vh := HBoxContainer.new()
	vh.add_theme_constant_override("separation", 12)
	voucher_panel.add_child(vh)

	var v_text := VBoxContainer.new()
	v_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vh.add_child(v_text)

	voucher_title_label = Label.new()
	voucher_title_label.add_theme_font_size_override("font_size", 16)
	voucher_title_label.add_theme_color_override("font_color", Color.GOLD)
	v_text.add_child(voucher_title_label)

	voucher_desc_label = Label.new()
	voucher_desc_label.add_theme_font_size_override("font_size", 13)
	voucher_desc_label.add_theme_color_override("font_color", Color("#e6dcc8"))
	v_text.add_child(voucher_desc_label)

	voucher_stamp_label = Label.new()
	voucher_stamp_label.add_theme_font_size_override("font_size", 12)
	voucher_stamp_label.add_theme_color_override("font_color", Color("#b89f6d"))
	v_text.add_child(voucher_stamp_label)

	voucher_buy_btn = Button.new()
	voucher_buy_btn.custom_minimum_size = Vector2(140, 44)
	voucher_buy_btn.pressed.connect(_on_buy_voucher_pressed)
	vh.add_child(voucher_buy_btn)

	# --- FOOTER ACTIONS ---
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	vbox.add_child(footer)

	refresh_btn = Button.new()
	refresh_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_btn.custom_minimum_size = Vector2(0, 46)
	refresh_btn.pressed.connect(_on_refresh_pressed)
	footer.add_child(refresh_btn)

	pull_out_btn = Button.new()
	pull_out_btn.text = "PULL OUT  ->"
	pull_out_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pull_out_btn.custom_minimum_size = Vector2(0, 46)
	pull_out_btn.pressed.connect(_close_drive_thru)
	footer.add_child(pull_out_btn)

	# --- AWAKENING TOAST ---
	awakening_banner = Label.new()
	awakening_banner.visible = false
	awakening_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	awakening_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	awakening_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	awakening_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	awakening_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	awakening_banner.offset_top = 24
	awakening_banner.add_theme_font_size_override("font_size", 24)
	awakening_banner.add_theme_color_override("font_color", Color.GOLD)
	awakening_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	awakening_banner.add_theme_constant_override("outline_size", 8)
	add_child(awakening_banner)


func _make_box(bg: Color, border: Color, border_w: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(8)
	s.set_content_margin_all(pad)
	return s
