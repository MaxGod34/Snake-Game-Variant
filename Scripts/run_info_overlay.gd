class_name RunInfoOverlay
extends CanvasLayer

const FONT_VHS: Font = preload("res://Assets/Fonts/easvhs.ttf")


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
	var quads: int = 1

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
	_hover_rtl.text = "[color=#888888]Hover any bundle pill (owned or ?) to inspect what to dig for.[/color]"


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
