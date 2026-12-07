class_name RunInfoOverlay
extends CanvasLayer

const FONT_VHS: Font = preload("res://Assets/Fonts/easvhs.ttf")
const TIER_COLORS: Dictionary = {
	PulpBundleData.Tier.COMMON: Color("#b0b0b0"),
	PulpBundleData.Tier.RARE: Color("#4da6ff"),
	PulpBundleData.Tier.LEGENDARY: Color("#ffd700"),
	PulpBundleData.Tier.CURSE: Color("#ff4d4d"),
}
const TIER_SHORT: Dictionary = {
	PulpBundleData.Tier.COMMON: "C",
	PulpBundleData.Tier.RARE: "R",
	PulpBundleData.Tier.LEGENDARY: "L",
}

var main_game: Node2D
var _was_paused_before_open: bool = false

var _big_numbers_rtl: RichTextLabel
var _math_rtl: RichTextLabel
var _sets_vbox: VBoxContainer
var _hover_rtl: RichTextLabel

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	visible = false
	_build_ui()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_TAB):
		close_overlay()
		get_viewport().set_input_as_handled()

func open_overlay(p_main_game: Node2D = null) -> void:
	if p_main_game != null:
		main_game = p_main_game
	if visible:
		close_overlay()
		return
	_was_paused_before_open = get_tree().paused
	get_tree().paused = true
	refresh()
	visible = true

func close_overlay() -> void:
	visible = false
	get_tree().paused = _was_paused_before_open

func refresh() -> void:
	var active_fruits: int = get_tree().get_nodes_in_group("fruits").size() if is_instance_valid(main_game) else GameManager.get_base_max_fruits()
	var rock_count: int = main_game.spawned_obstacles.size() if is_instance_valid(main_game) else 0
	var tiles_per_sec: float = (1.0 / maxf(0.05, main_game.head.move_timer.wait_time)) if (is_instance_valid(main_game) and is_instance_valid(main_game.head)) else 4.0
	var elapsed: float = main_game.garden_elapsed_time if is_instance_valid(main_game) else 0.0
	var quads: int = main_game.visited_quadrants_this_garden.size() if is_instance_valid(main_game) else 1

	var bd: Dictionary = GameManager.get_score_breakdown(active_fruits, rock_count, tiles_per_sec, elapsed, quads)

	# --- TOP BIG NUMBERS ---
	_big_numbers_rtl.text = (
		"[color=#ffd700]ACTIVE BITE:[/color]  %d Base × %d MaxCombo × [color=#4da6ff]%.2fx ALL[/color]  =  [color=#7ed321]%d Max Bite[/color]\n"
		+ "[color=#ffd700]PASSIVE GPS:[/color]  %.1f Base × %.2fx GPS × [color=#4da6ff]%.2fx ALL[/color]  =  [color=#7ed321]%.1f / sec[/color]\n"
		+ "[color=#cccccc]ECON & BOARD:[/color]  Stipend %d L  |  Interest +%d L (per %d L)  |  Gold %.0f%%  |  Max Fruits %d  |  Speed %.1f t/s"
	) % [
		bd.eff_fruit, bd.max_combo, bd.total_all_mult, bd.max_bite,
		bd.raw_gps, bd.gps_mult, bd.total_all_mult, bd.eff_gps,
		bd.stipend, bd.interest_cap, bd.interest_threshold, bd.gold_chance,
		GameManager.get_base_max_fruits(), tiles_per_sec
	]

	# --- LEFT COLUMN: ITEMIZED MATH & DEBUG COUNTERS ---
	var lines: PackedStringArray = []
	lines.append("[color=#ffd700]── FRUIT BASE (%d) ──[/color]" % bd.eff_fruit)
	for s in bd.fruit_lines: lines.append("  • " + s)

	lines.append("\n[color=#7ed321]── PASSIVE GPS (%.1f/s) ──[/color]" % bd.eff_gps)
	for s in bd.gps_lines: lines.append("  • " + s)

	lines.append("\n[color=#ff9472]── BUCKET 1: ADDITIVE %% ALL (x%.2f) ──[/color]" % bd.bucket1)
	if bd.add_lines.is_empty(): lines.append("  [color=#777777](None)[/color]")
	else:
		for s in bd.add_lines: lines.append("  • " + s)

	lines.append("\n[color=#4da6ff]── BUCKET 2: LIVE SCALERS (x%.2f) ──[/color]" % bd.scaling_x)
	if bd.scaler_lines.is_empty(): lines.append("  [color=#777777](None)[/color]")
	else:
		for s in bd.scaler_lines: lines.append("  • " + s)

	lines.append("\n[color=#ff5ca3]── BUCKET 3: CAPSTONES (x%.2f) ──[/color]" % bd.cap_mult)
	if bd.cap_lines.is_empty(): lines.append("  [color=#777777](None)[/color]")
	else:
		for s in bd.cap_lines: lines.append("  • " + s)

	lines.append("\n[color=#888888]── RAW RUN COUNTERS (DEBUG) ──[/color]")
	lines.append("  Rolls: %d | Bets W/P: %d/%d | Golds: %d | MaxComboG: %d" % [
		GameManager.total_rerolls_this_run, GameManager.correct_bets_this_run,
		GameManager.bets_placed_this_run, GameManager.golden_fruits_eaten_this_run,
		GameManager.max_combo_gardens_hit
	])
	lines.append("  Rocks Smashed: %d | Bounties: %d | Deaths: %d | Spent: %d L" % [
		GameManager.rocks_destroyed_this_run, GameManager.bounties_collected_this_run,
		GameManager.times_died_this_run, GameManager.total_juice_spent_this_run
	])
	_math_rtl.text = "\n".join(lines)

	# --- RIGHT COLUMN: SORTED SETS + HOVERABLE UNKNOWNS ---
	_rebuild_sets_list()
	_hover_rtl.text = "[color=#888888]Hover any bundle pill (owned or ?) to inspect what to dig for.[/color]"

func _rebuild_sets_list() -> void:
	for child in _sets_vbox.get_children():
		child.queue_free()

	var rows: Array[Dictionary] = []
	for branch in GameManager.SET_AWAKENING_INFO.keys():
		var pieces: Array[PulpBundleData] = GameManager.stand_pool.get_bundles_for_branch(branch)
		var info: Dictionary = GameManager.SET_AWAKENING_INFO[branch]
		var req: int = int(info.get("required", maxi(1, pieces.size())))
		var owned_cnt: int = GameManager.get_owned_piece_count_for_branch(branch)
		var awakened: bool = GameManager.is_set_awakened(branch)
		var sort_key: float = (100.0 if awakened else 0.0) + (float(owned_cnt) / float(req)) * 10.0 + (owned_cnt * 0.1)
		rows.append({
			"branch": branch, "info": info, "pieces": pieces,
			"owned": owned_cnt, "req": req, "awakened": awakened, "sort_key": sort_key
		})

	rows.sort_custom(func(a, b): return a.sort_key > b.sort_key)

	for r in rows:
		var card := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color("#161616") if not r.awakened else Color("#241f0a")
		st.border_color = Color.GOLD if r.awakened else (Color("#4da6ff") if r.owned > 0 else Color("#333333"))
		st.set_border_width_all(2 if r.awakened else 1)
		st.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", st)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)

		var header := Label.new()
		var status: String = "★ AWAKENED" if r.awakened else "%d / %d" % [r.owned, r.req]
		header.text = "%s   [%s]" % [r.info.get("title", "SET").replace(" AWAKENED", ""), status]
		header.add_theme_font_override("font", FONT_VHS)
		header.add_theme_font_size_override("font_size", 16)
		header.add_theme_color_override("font_color", Color.GOLD if r.awakened else Color.WHITE)
		vb.add_child(header)

		var trait_lbl := Label.new()
		trait_lbl.text = r.info.get("desc", "")
		trait_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		trait_lbl.add_theme_font_size_override("font_size", 13)
		trait_lbl.add_theme_color_override("font_color", Color("#ffe082") if r.awakened else Color("#888888"))
		vb.add_child(trait_lbl)

		var pill_row := HBoxContainer.new()
		pill_row.add_theme_constant_override("separation", 6)
		vb.add_child(pill_row)

		for b: PulpBundleData in r.pieces:
			var is_owned: bool = GameManager.claimed_pulp_bundles.has(b.id)
			var tier_col: Color = TIER_COLORS.get(b.tier, Color.WHITE)
			var pill := Button.new()
			pill.focus_mode = Control.FOCUS_NONE
			pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pill.text = ("✓ " + b.display_name) if is_owned else ("?  [%s]" % TIER_SHORT.get(b.tier, "?"))
			pill.add_theme_font_size_override("font_size", 13)
			pill.add_theme_color_override("font_color", tier_col if is_owned else tier_col.darkened(0.25))

			var pst := StyleBoxFlat.new()
			pst.bg_color = Color("#202020") if is_owned else Color("#101010")
			pst.border_color = tier_col if is_owned else tier_col.darkened(0.45)
			pst.set_border_width_all(2 if is_owned else 1)
			pst.set_corner_radius_all(3)
			pst.set_content_margin_all(4)
			pill.add_theme_stylebox_override("normal", pst)
			pill.add_theme_stylebox_override("hover", pst)

			pill.mouse_entered.connect(_on_bundle_pill_hovered.bind(b, is_owned))
			pill_row.add_child(pill)

		_sets_vbox.add_child(card)

func _on_bundle_pill_hovered(bundle: PulpBundleData, is_owned: bool) -> void:
	var tier_name: String = str(PulpBundleData.Tier.keys()[bundle.tier])
	var tier_hex: String = TIER_COLORS.get(bundle.tier, Color.WHITE).to_html(false)
	var state_tag: String = "[color=#7ed321]OWNED[/color]" if is_owned else "[color=#ff9472]MISSING — DIG IN %s TIER[/color]" % tier_name
	_hover_rtl.text = "[color=#%s]%s (%s)[/color]  —  %s\n%s" % [
		tier_hex, bundle.display_name, tier_name, state_tag, bundle.description
	]

func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 36)
	add_child(margin)

	var frame := PanelContainer.new()
	var fst := StyleBoxFlat.new()
	fst.bg_color = Color("#0b0b0b")
	fst.border_color = Color("#e08b5a") # Matches your 192px retro HUD border
	fst.set_border_width_all(2)
	fst.set_content_margin_all(16)
	frame.add_theme_stylebox_override("panel", fst)
	margin.add_child(frame)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	frame.add_child(root_vb)

	# Header Row
	var top_hb := HBoxContainer.new()
	root_vb.add_child(top_hb)
	var title := Label.new()
	title.text = "RUN INTEL  &  SET CODEX"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", FONT_VHS)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color.YELLOW)
	top_hb.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "CLOSE [ESC / TAB]"
	close_btn.add_theme_font_override("font", FONT_VHS)
	close_btn.pressed.connect(close_overlay)
	top_hb.add_child(close_btn)

	# Top Big Numbers Strip
	_big_numbers_rtl = RichTextLabel.new()
	_big_numbers_rtl.bbcode_enabled = true
	_big_numbers_rtl.fit_content = true
	_big_numbers_rtl.scroll_active = false
	_big_numbers_rtl.add_theme_font_override("normal_font", FONT_VHS)
	_big_numbers_rtl.add_theme_font_size_override("normal_font_size", 16)
	root_vb.add_child(_big_numbers_rtl)

	root_vb.add_child(HSeparator.new())

	# Main 2-Column Body
	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 16)
	root_vb.add_child(body_hb)

	# Left: Math Breakdown
	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_stretch_ratio = 0.9
	body_hb.add_child(left_scroll)

	_math_rtl = RichTextLabel.new()
	_math_rtl.bbcode_enabled = true
	_math_rtl.fit_content = true
	_math_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_math_rtl.add_theme_font_size_override("normal_font_size", 15)
	left_scroll.add_child(_math_rtl)

	# Right: Sets Codex
	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_stretch_ratio = 1.1
	body_hb.add_child(right_scroll)

	_sets_vbox = VBoxContainer.new()
	_sets_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sets_vbox.add_theme_constant_override("separation", 8)
	right_scroll.add_child(_sets_vbox)

	# Bottom Hover Inspector Bar
	var hover_panel := PanelContainer.new()
	var hst := StyleBoxFlat.new()
	hst.bg_color = Color("#141414")
	hst.border_color = Color("#444444")
	hst.set_border_width_all(1)
	hst.set_content_margin_all(10)
	hover_panel.add_theme_stylebox_override("panel", hst)
	hover_panel.custom_minimum_size = Vector2(0, 62)
	root_vb.add_child(hover_panel)

	_hover_rtl = RichTextLabel.new()
	_hover_rtl.bbcode_enabled = true
	_hover_rtl.fit_content = true
	_hover_rtl.scroll_active = false
	_hover_rtl.add_theme_font_size_override("normal_font_size", 15)
	hover_panel.add_child(_hover_rtl)
