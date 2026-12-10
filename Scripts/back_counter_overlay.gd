extends CanvasLayer

signal back_counter_closed

const CURRENCY_SYMBOL: String = "$"
const CHIP_HEADS_PATH := "res://Assets/PNGs/GambleSprites/snake_poker_chip_heads - Copy.png"
const CHIP_TAILS_PATH := "res://Assets/PNGs/GambleSprites/snake_poker_chip_tails.png"

const TIER_COLORS: Dictionary = {
	PulpBundleData.Tier.COMMON: Color("#b8c0cc"),
	PulpBundleData.Tier.RARE: Color("#4da6ff"),
}

var main_game: Node2D
var finisher_bundles: Array[PulpBundleData] = []
var purchased_this_visit: bool = false
var bets_remaining: int = 0
var is_gambling_busy: bool = false
var current_dice_guess: int = 1

var die_textures: Array[Texture2D] = []
var chip_heads_tex: Texture2D = null
var chip_tails_tex: Texture2D = null

# --- UI References ---
var cash_label: Label
var subheader_label: Label
var card_slots: Array[Dictionary] = []

var bets_label: Label
var wager_slider: HSlider
var wager_value_label: Label
var heads_btn: Button
var tails_btn: Button
var dice_guess_label: Label
var dice_roll_btn: Button
var gamble_icon_rect: TextureRect
var gamble_result_label: Label
var slip_out_btn: Button
var awakening_banner: Label


func _ready() -> void:
	visible = false
	_load_gamble_textures()
	_build_ui()
	if not GameManager.set_awakened.is_connected(_on_set_awakened):
		GameManager.set_awakened.connect(_on_set_awakened)


func _load_gamble_textures() -> void:
	if ResourceLoader.exists(CHIP_HEADS_PATH):
		chip_heads_tex = load(CHIP_HEADS_PATH)
	if ResourceLoader.exists(CHIP_TAILS_PATH):
		chip_tails_tex = load(CHIP_TAILS_PATH)
	for i in range(1, 7):
		var path := "res://Assets/PNGs/Dice/snake_dice_128_dice_%d.png" % i
		if ResourceLoader.exists(path):
			die_textures.append(load(path))


func open_back_counter(p_main_game: Node2D) -> void:
	main_game = p_main_game
	purchased_this_visit = false
	is_gambling_busy = false
	bets_remaining = GameManager.get_max_bets_per_visit()
	gamble_result_label.text = "Place a wager to fund your next set."
	gamble_result_label.modulate = Color("#c8b6d9")
	gamble_icon_rect.texture = chip_heads_tex

	_roll_secret_menu()
	visible = true
	_refresh_ui()


func _roll_secret_menu() -> void:
	finisher_bundles = GameManager.stand_pool.get_missing_set_pieces(GameManager, 3)

	# Fallback if the player hasn't started any sets yet: offer 1 random Rare House Special
	if finisher_bundles.is_empty():
		var fallback := GameManager.stand_pool.roll_bundle(GameManager)
		if fallback != null:
			finisher_bundles.append(fallback)

	while finisher_bundles.size() < 3:
		finisher_bundles.append(null)


func _close_back_counter() -> void:
	if is_gambling_busy:
		return
	visible = false
	back_counter_closed.emit()


# --- LUXURY PURCHASE (1 PICK, NO REROLLS) ---
func _on_buy_finisher_pressed(slot_idx: int) -> void:
	if purchased_this_visit or is_gambling_busy:
		return
	if slot_idx < 0 or slot_idx >= finisher_bundles.size():
		return
	var bundle: PulpBundleData = finisher_bundles[slot_idx]
	if bundle == null:
		return

	var cost: int = GameManager.get_back_counter_cost(bundle.tier)
	if not GameManager.spend_juice(cost):
		return

	purchased_this_visit = true
	GameManager.apply_bundle_immediately(bundle)
	if is_instance_valid(main_game):
		main_game.apply_persistent_upgrades()
		main_game.update_hud()
	_refresh_ui()


# --- SNAKE EYES ---
func _set_wager_preset(mode: String) -> void:
	if GameManager.juice <= 0:
		return
	match mode:
		"min": wager_slider.value = 1
		"half": wager_slider.value = maxi(1, floori(float(GameManager.juice) * 0.5))
		"all": wager_slider.value = GameManager.juice
	_update_wager_label()


func _on_dice_arrow_pressed(delta: int) -> void:
	current_dice_guess = wrapi(current_dice_guess + delta, 1, 7)
	dice_guess_label.text = str(current_dice_guess)


func _on_coin_flip_pressed(player_choice: String) -> void:
	var wager: int = floori(wager_slider.value)
	if is_gambling_busy or bets_remaining <= 0 or wager <= 0 or wager > GameManager.juice:
		return

	is_gambling_busy = true
	bets_remaining -= 1
	GameManager.spend_juice(wager)
	GameManager.bets_placed_this_run += 1
	_refresh_ui()

	var outcome := "Heads" if randf() < GameManager.get_heads_chance() else "Tails"
	if chip_heads_tex and chip_tails_tex:
		for i in range(8):
			gamble_icon_rect.texture = chip_heads_tex if (i % 2 == 0) else chip_tails_tex
			await get_tree().create_timer(0.035).timeout
		gamble_icon_rect.texture = chip_heads_tex if outcome == "Heads" else chip_tails_tex
	else:
		await get_tree().create_timer(0.25).timeout

	if player_choice == outcome:
		var mult: float = 2.5 if GameManager.has_voucher("loaded_dice") else 2.0
		var payout: int = roundi(float(wager) * mult)
		GameManager.add_juice(payout)
		GameManager.correct_bets_this_run += 1
		gamble_result_label.text = "%s!  YOU WIN +%s%d" % [outcome.to_upper(), CURRENCY_SYMBOL, payout]
		gamble_result_label.modulate = Color.GOLD
	else:
		gamble_result_label.text = "%s...  HOUSE TAKES -%s%d" % [outcome.to_upper(), CURRENCY_SYMBOL, wager]
		gamble_result_label.modulate = Color("#ff6b6b")

	is_gambling_busy = false
	if is_instance_valid(main_game):
		main_game.update_hud()
	_refresh_ui()


func _on_dice_roll_pressed() -> void:
	var wager: int = floori(wager_slider.value)
	if is_gambling_busy or bets_remaining <= 0 or wager <= 0 or wager > GameManager.juice:
		return

	is_gambling_busy = true
	bets_remaining -= 1
	GameManager.spend_juice(wager)
	GameManager.bets_placed_this_run += 1
	_refresh_ui()

	var outcome: int = randi_range(1, 6)
	if die_textures.size() == 6:
		for i in range(8):
			gamble_icon_rect.texture = die_textures.pick_random()
			await get_tree().create_timer(0.045).timeout
		gamble_icon_rect.texture = die_textures[outcome - 1]
	else:
		await get_tree().create_timer(0.3).timeout

	if current_dice_guess == outcome:
		var mult: float = 9.0 if GameManager.has_voucher("loaded_dice") else 6.0
		var payout: int = roundi(float(wager) * mult)
		GameManager.add_juice(payout)
		GameManager.correct_bets_this_run += 1
		gamble_result_label.text = "ROLLED %d!  JACKPOT +%s%d" % [outcome, CURRENCY_SYMBOL, payout]
		gamble_result_label.modulate = Color.GOLD
	else:
		gamble_result_label.text = "ROLLED %d...  HOUSE TAKES -%s%d" % [outcome, CURRENCY_SYMBOL, wager]
		gamble_result_label.modulate = Color("#ff6b6b")

	is_gambling_busy = false
	if is_instance_valid(main_game):
		main_game.update_hud()
	_refresh_ui()


# --- UI REFRESH ---
func _refresh_ui() -> void:
	cash_label.text = "%s%d" % [CURRENCY_SYMBOL, GameManager.juice]
	subheader_label.text = "SECRET MENU (1 LUXURY PICK)  |  NEXT: GARDEN %d" % (GameManager.current_garden + 1)

	# 1. Secret Menu Finishers
	for i in range(3):
		var ui: Dictionary = card_slots[i]
		var bundle: PulpBundleData = finisher_bundles[i] if i < finisher_bundles.size() else null

		if bundle == null:
			ui.panel_style.border_color = Color("#3a2e45")
			ui.tier_lbl.text = "---"
			ui.tier_lbl.modulate = Color("#665577")
			ui.icon_rect.texture = null
			ui.name_lbl.text = "NO OPEN SET"
			ui.set_lbl.text = ""
			ui.desc_lbl.text = "Start sets at the Drive-Thru to snipe finishers here."
			ui.buy_btn.text = "---"
			ui.buy_btn.disabled = true
			continue

		var tier_col: Color = TIER_COLORS.get(bundle.tier, Color.WHITE)
		ui.panel_style.border_color = Color("#3a2e45") if purchased_this_visit else tier_col
		ui.tier_lbl.text = "RARE FINISHER" if bundle.tier == PulpBundleData.Tier.RARE else "COMMON FINISHER"
		ui.tier_lbl.modulate = tier_col
		ui.icon_rect.texture = bundle.icon
		ui.name_lbl.text = bundle.display_name if bundle.display_name != "" else String(bundle.id).capitalize()
		ui.desc_lbl.text = bundle.description

		if bundle.set_id != PulpBundleData.BundleSet.NONE:
			var info: Dictionary = GameManager.SET_AWAKENING_INFO.get(bundle.set_id, {})
			var req: int = int(info.get("required", 3))
			var owned: int = GameManager.get_owned_piece_count_for_set(bundle.set_id)
			var bundle_set_name: String = str(info.get("title", "SET")).replace(" AWAKENED", "")
			if not purchased_this_visit and (owned + 1) >= req:
				ui.set_lbl.text = "★ AWAKENS %s (%d/%d)" % [bundle_set_name, owned, req]
				ui.set_lbl.modulate = Color.GOLD
			else:
				ui.set_lbl.text = "%s (%d/%d)" % [bundle_set_name, owned, req]
				ui.set_lbl.modulate = Color("#d7b5ff")
		else:
			ui.set_lbl.text = "HOUSE SPECIAL"
			ui.set_lbl.modulate = Color("#c8b6d9")

		var cost: int = GameManager.get_back_counter_cost(bundle.tier)
		if purchased_this_visit:
			ui.buy_btn.text = "LIMIT 1 / VISIT"
			ui.buy_btn.disabled = true
		else:
			ui.buy_btn.text = "SNIPE  %s%d" % [CURRENCY_SYMBOL, cost]
			ui.buy_btn.disabled = is_gambling_busy or GameManager.juice < cost

	# 2. Snake Eyes Controls
	var can_bet: bool = (not is_gambling_busy) and bets_remaining > 0 and GameManager.juice > 0
	var heads_pct: int = roundi(GameManager.get_heads_chance() * 100.0)
	bets_label.text = "SNAKE EYES  |  BETS LEFT: %d  |  HEADS ODDS: %d%%" % [bets_remaining, heads_pct]

	wager_slider.min_value = 1 if GameManager.juice > 0 else 0
	wager_slider.max_value = maxi(1, GameManager.juice)
	wager_slider.value = clampf(wager_slider.value, wager_slider.min_value, float(GameManager.juice))
	wager_slider.editable = can_bet
	_update_wager_label()

	heads_btn.disabled = not can_bet
	tails_btn.disabled = not can_bet
	dice_roll_btn.disabled = not can_bet
	slip_out_btn.disabled = is_gambling_busy


func _update_wager_label() -> void:
	var w: int = floori(wager_slider.value) if GameManager.juice > 0 else 0
	wager_value_label.text = "WAGER: %s%d" % [CURRENCY_SYMBOL, w]
	var coin_mult: float = 2.5 if GameManager.has_voucher("loaded_dice") else 2.0
	var die_mult: float = 9.0 if GameManager.has_voucher("loaded_dice") else 6.0
	heads_btn.text = "HEADS (x%.1f)" % coin_mult
	tails_btn.text = "TAILS (x%.1f)" % coin_mult
	dice_roll_btn.text = "ROLL DIE (x%.0f)" % die_mult


func _on_set_awakened(_set_id: int, title: String, desc: String) -> void:
	if not visible:
		return
	awakening_banner.text = "★ %s ★\n%s" % [title, desc]
	awakening_banner.visible = true
	awakening_banner.modulate = Color.WHITE
	var t := create_tween()
	t.tween_property(awakening_banner, "modulate:a", 0.0, 0.5).set_delay(2.0)
	t.tween_callback(awakening_banner.hide)


# --- PROCEDURAL LAYOUT BUILDER ---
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
	root_panel.custom_minimum_size = Vector2(860, 590)
	root_panel.add_theme_stylebox_override("panel", _make_box(Color("#17111f"), Color("#b86bff"), 3, 18))
	center.add_child(root_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	root_panel.add_child(vbox)

	# --- HEADER ---
	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var title := Label.new()
	title.text = "THE BACK COUNTER"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#d39cff"))
	title_box.add_child(title)

	subheader_label = Label.new()
	subheader_label.add_theme_font_size_override("font_size", 13)
	subheader_label.add_theme_color_override("font_color", Color("#a693b8"))
	title_box.add_child(subheader_label)

	cash_label = Label.new()
	cash_label.add_theme_font_size_override("font_size", 32)
	cash_label.add_theme_color_override("font_color", Color.GOLD)
	cash_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(cash_label)

	# --- SECRET MENU SHELF (3 FINISHER SLOTS) ---
	var shelf_row := HBoxContainer.new()
	shelf_row.add_theme_constant_override("separation", 12)
	shelf_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(shelf_row)

	for i in range(3):
		var card_panel := PanelContainer.new()
		card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var style := _make_box(Color("#22192e"), Color("#b86bff"), 2, 10)
		card_panel.add_theme_stylebox_override("panel", style)
		shelf_row.add_child(card_panel)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card_panel.add_child(cv)

		var tier_lbl := Label.new()
		tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tier_lbl.add_theme_font_size_override("font_size", 11)
		cv.add_child(tier_lbl)

		var icon_rect := TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(52, 52)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cv.add_child(icon_rect)

		var name_lbl := Label.new()
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.add_theme_font_size_override("font_size", 17)
		cv.add_child(name_lbl)

		var set_lbl := Label.new()
		set_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		set_lbl.add_theme_font_size_override("font_size", 12)
		cv.add_child(set_lbl)

		var desc_lbl := Label.new()
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 13)
		desc_lbl.add_theme_color_override("font_color", Color("#d8cde3"))
		cv.add_child(desc_lbl)

		var buy_btn := Button.new()
		buy_btn.custom_minimum_size = Vector2(0, 36)
		buy_btn.pressed.connect(_on_buy_finisher_pressed.bind(i))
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

	# --- SNAKE EYES BACKROOM TABLE ---
	var gamble_panel := PanelContainer.new()
	gamble_panel.add_theme_stylebox_override("panel", _make_box(Color("#1f1612"), Color.GOLD, 2, 12))
	vbox.add_child(gamble_panel)

	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 8)
	gamble_panel.add_child(gv)

	bets_label = Label.new()
	bets_label.add_theme_font_size_override("font_size", 14)
	bets_label.add_theme_color_override("font_color", Color.GOLD)
	gv.add_child(bets_label)

	# Wager slider + quick presets
	var wager_row := HBoxContainer.new()
	wager_row.add_theme_constant_override("separation", 8)
	gv.add_child(wager_row)

	wager_value_label = Label.new()
	wager_value_label.custom_minimum_size = Vector2(110, 0)
	wager_value_label.add_theme_font_size_override("font_size", 15)
	wager_row.add_child(wager_value_label)

	wager_slider = HSlider.new()
	wager_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wager_slider.step = 1
	wager_slider.value_changed.connect(func(_v): _update_wager_label())
	wager_row.add_child(wager_slider)

	for preset in [["$1", "min"], ["HALF", "half"], ["ALL IN", "all"]]:
		var pb := Button.new()
		pb.text = preset[0]
		pb.custom_minimum_size = Vector2(62, 28)
		pb.pressed.connect(_set_wager_preset.bind(preset[1]))
		wager_row.add_child(pb)

	# Action row: Coin Flip | Center Visual | Dice Roll
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	gv.add_child(action_row)

	heads_btn = Button.new()
	heads_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heads_btn.custom_minimum_size = Vector2(0, 42)
	heads_btn.pressed.connect(_on_coin_flip_pressed.bind("Heads"))
	action_row.add_child(heads_btn)

	tails_btn = Button.new()
	tails_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tails_btn.custom_minimum_size = Vector2(0, 42)
	tails_btn.pressed.connect(_on_coin_flip_pressed.bind("Tails"))
	action_row.add_child(tails_btn)

	gamble_icon_rect = TextureRect.new()
	gamble_icon_rect.custom_minimum_size = Vector2(46, 46)
	gamble_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gamble_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	action_row.add_child(gamble_icon_rect)

	var left_arrow := Button.new()
	left_arrow.text = "<"
	left_arrow.custom_minimum_size = Vector2(34, 42)
	left_arrow.pressed.connect(_on_dice_arrow_pressed.bind(-1))
	action_row.add_child(left_arrow)

	dice_guess_label = Label.new()
	dice_guess_label.text = "1"
	dice_guess_label.custom_minimum_size = Vector2(28, 0)
	dice_guess_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dice_guess_label.add_theme_font_size_override("font_size", 22)
	dice_guess_label.add_theme_color_override("font_color", Color.GOLD)
	action_row.add_child(dice_guess_label)

	var right_arrow := Button.new()
	right_arrow.text = ">"
	right_arrow.custom_minimum_size = Vector2(34, 42)
	right_arrow.pressed.connect(_on_dice_arrow_pressed.bind(1))
	action_row.add_child(right_arrow)

	dice_roll_btn = Button.new()
	dice_roll_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dice_roll_btn.custom_minimum_size = Vector2(0, 42)
	dice_roll_btn.pressed.connect(_on_dice_roll_pressed)
	action_row.add_child(dice_roll_btn)

	gamble_result_label = Label.new()
	gamble_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gamble_result_label.add_theme_font_size_override("font_size", 15)
	gv.add_child(gamble_result_label)

	# --- FOOTER ---
	slip_out_btn = Button.new()
	slip_out_btn.text = "<-  SLIP OUT TO NEXT GARDEN"
	slip_out_btn.custom_minimum_size = Vector2(0, 44)
	slip_out_btn.pressed.connect(_close_back_counter)
	vbox.add_child(slip_out_btn)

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
