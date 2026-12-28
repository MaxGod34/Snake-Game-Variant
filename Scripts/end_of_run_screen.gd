extends Control

signal restart_pressed
signal quit_pressed

const UI_FONT: Font = preload("res://Assets/Fonts/easvhs.ttf")

# Match your Main Menu background (drag your menu ShaderMaterial into the Inspector anytime)
@export var menu_backdrop_color: Color = Color("#160b20")
@export var menu_backdrop_material: Material = null
@export var boss_icon_texture: Texture2D = null
@export var fang_wave_amp: float = 10.0  # ~2.8px rise/drop (Godot divides amp by 10)
@export var fang_wave_freq: float = 1.0  # Slow, smooth breathing roll

# Cohesive palette
const COL_TEXT_MAIN  := Color("#eef1f8")
const COL_TEXT_MUTED := Color("#8e98ad")
const COL_DIVIDER    := Color(0.55, 0.45, 0.72, 0.32)
const COL_DANGER     := Color("#ff5c5c")
const COL_GOLD       := Color("#ffd166")
const COL_PURPLE     := Color("#c996ff")
const COL_CYAN       := Color("#6ce5ff")
const COL_BTN_BORDER := Color("#4b5268")
const COL_BTN_BG     := Color("#1d1f2b")

@onready var center_container: CenterContainer = $CenterContainer
@onready var card_panel: PanelContainer = $CenterContainer/CardPanel
@onready var vbox_main: VBoxContainer = $CenterContainer/CardPanel/VBoxMain
@onready var top_panel: PanelContainer = $CenterContainer/CardPanel/VBoxMain/PanelContainerTop
@onready var stamp_label: Label = $CenterContainer/CardPanel/VBoxMain/PanelContainerTop/VBoxTop/StampLabel
@onready var subtitle_label: Label = $CenterContainer/CardPanel/VBoxMain/PanelContainerTop/VBoxTop/SubtitleLabel
@onready var square_panel: PanelContainer = $CenterContainer/CardPanel/VBoxMain/PanelContainerGarden
@onready var stats_grid: Control = $CenterContainer/CardPanel/VBoxMain/StatsGrid
@onready var button_row: Control = $CenterContainer/CardPanel/VBoxMain/ButtonRow
@onready var restart_button: Button = $CenterContainer/CardPanel/VBoxMain/ButtonRow/RestartButton
@onready var quit_button: Button = $CenterContainer/CardPanel/VBoxMain/ButtonRow/QuitButton

var _input_locked: bool = true
var _action_taken: bool = false


# Dynamic clean layout refs
var _hero_garden_lbl: Label = null
var _meta_boss_lbl: Label = null
var _meta_dot_lbl: Label = null
var _meta_best_lbl: Label = null
var _bosses_val_lbl: Label = null
var _time_val_lbl: Label = null
var _pace_val_lbl: Label = null
var _toy_row: HBoxContainer = null
var _fang_pill: PanelContainer = null
var _meta_boss_icon: TextureRect = null
var _fang_rtl: RichTextLabel = null

const QUICK_LOSS_QUIPS = [
	"Didn't even warm up the blender.", "Speedrunning the death screen?",
	"Go watch a YouTube guide!", "Turned into pulp.",
	"A for effort... NEXT!", "Nice try. Run it back.",
	"Insufficient juice.", "Uninstall! Lmao",
	"The garden wins this round.", "BE THE SNAKE, you fools."
]

const DEEP_LOSS_QUIPS = [
	"WE'VE BEEN JUICED, LARRY!", "Okay, you can stop showing off now.",
	"Played you like a violin... eventually.", "Definition of insanity...",
	"Ouroboros cosplay gone wrong.", "Almost broke the cabinet.",
	"Respectable pulp. Run it back.", "Sorry it's so hard!"
]

const WIN_QUIPS = [
	"Slithered off into the sunset.", "How did you?! NO!", "Stars in his eyes!",
	"100% pure concentrate.", "COME ALIVE TONIGHT!",
	"Certified menace.", "Mama... there goes that man.",
	"What luck! Impossible!", "Have a great summer! -Larry",
	"I love this flavor too."
]


func _ready() -> void:
	visible = false
	restart_button.focus_mode = Control.FOCUS_NONE
	quit_button.focus_mode = Control.FOCUS_NONE
	restart_button.text = "PLAY AGAIN\n[SPACE / R]"
	quit_button.text = "MAIN MENU\n[ESC]"
	restart_button.pressed.connect(_trigger_restart)
	quit_button.pressed.connect(_trigger_quit)
	_build_arcade_layout()


func _build_arcade_layout() -> void:
	# 1. Full-screen opaque menu backdrop (completely hides live HUD & any old grid behind CenterContainer)
	var backdrop := ColorRect.new()
	backdrop.name = "MenuBackdrop"
	backdrop.color = menu_backdrop_color
	if menu_backdrop_material != null:
		backdrop.material = menu_backdrop_material
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	move_child(backdrop, center_container.get_index())

	# 2. Strip outer/inner boxes so content floats cleanly over the menu backdrop
	card_panel.custom_minimum_size = Vector2(680, 0)
	card_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	top_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	square_panel.visible = false
	stats_grid.visible = false
	vbox_main.add_theme_constant_override("separation", 18)

	stamp_label.add_theme_font_override("font", UI_FONT)
	stamp_label.add_theme_font_size_override("font_size", 46)
	stamp_label.add_theme_color_override("font_outline_color", Color.BLACK)
	stamp_label.add_theme_constant_override("outline_size", 5)

	subtitle_label.add_theme_font_override("font", UI_FONT)
	subtitle_label.add_theme_font_size_override("font_size", 18)
	subtitle_label.add_theme_color_override("font_outline_color", Color.BLACK)
	subtitle_label.add_theme_constant_override("outline_size", 3)

	# 3. Hero Garden Number + Clean Context Line (Zero OS Emoji Fallback)
	var hero_box := VBoxContainer.new()
	hero_box.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_box.add_theme_constant_override("separation", 6)
	vbox_main.add_child(hero_box)
	vbox_main.move_child(hero_box, button_row.get_index())

	_hero_garden_lbl = _make_label("G-1", 80, COL_TEXT_MAIN, 6)
	hero_box.add_child(_hero_garden_lbl)

	var meta_row := HBoxContainer.new()
	meta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	meta_row.add_theme_constant_override("separation", 10)
	hero_box.add_child(meta_row)

	_meta_boss_icon = TextureRect.new()
	_meta_boss_icon.custom_minimum_size = Vector2(20, 20)
	_meta_boss_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_meta_boss_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_meta_boss_icon.modulate = COL_DANGER
	_meta_boss_icon.texture = boss_icon_texture
	_meta_boss_icon.visible = false
	meta_row.add_child(_meta_boss_icon)

	_meta_boss_lbl = _make_label("", 18, COL_DANGER, 3)
	_meta_dot_lbl = _make_label("/", 18, COL_TEXT_MUTED, 2)
	_meta_best_lbl = _make_label("", 18, COL_TEXT_MUTED, 3)
	meta_row.add_child(_meta_boss_lbl)
	meta_row.add_child(_meta_dot_lbl)
	meta_row.add_child(_meta_best_lbl)

	# 4. Hairline Divider 1
	_insert_divider()

	# 5. Three-Column Scoreboard Locked Inside the 540px Dividers
	var stats_row := HBoxContainer.new()
	stats_row.custom_minimum_size = Vector2(540, 0)
	stats_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stats_row.add_theme_constant_override("separation", 24)
	vbox_main.add_child(stats_row)
	vbox_main.move_child(stats_row, button_row.get_index())

	_bosses_val_lbl = _add_stat_column(stats_row, "BOSSES")
	_time_val_lbl = _add_stat_column(stats_row, "TIME")
	_pace_val_lbl = _add_stat_column(stats_row, "PACE")

	# 6. Hairline Divider 2
	_insert_divider()

	# 7. Toy Trophy Strip (hidden automatically when 0 toys)
	_toy_row = HBoxContainer.new()
	_toy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_toy_row.add_theme_constant_override("separation", 8)
	_toy_row.visible = false
	vbox_main.add_child(_toy_row)
	vbox_main.move_child(_toy_row, button_row.get_index())
	
	var fang_spacer := Control.new()
	fang_spacer.custom_minimum_size = Vector2(0, 8)
	vbox_main.add_child(fang_spacer)
	vbox_main.move_child(fang_spacer, button_row.get_index())

	# 8. Dedicated Fang Cash-Out Block (Own Vertical Breathing Room + Shimmer)
	var fang_margin := MarginContainer.new()
	fang_margin.add_theme_constant_override("margin_top", 12)
	fang_margin.add_theme_constant_override("margin_bottom", 4)
	vbox_main.add_child(fang_margin)
	vbox_main.move_child(fang_margin, button_row.get_index())

	var fang_wrap := HBoxContainer.new()
	fang_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	fang_margin.add_child(fang_wrap)

	_fang_pill = PanelContainer.new()
	_fang_pill.custom_minimum_size = Vector2(300, 0)
	_fang_pill.add_theme_stylebox_override("panel", _make_box(Color("#261f13"), COL_GOLD.darkened(0.20), 2, 12, 28, 12))
	fang_wrap.add_child(_fang_pill)

	_fang_rtl = RichTextLabel.new()
	_fang_rtl.bbcode_enabled = true
	_fang_rtl.fit_content = true
	_fang_rtl.scroll_active = false
	_fang_rtl.clip_contents = false
	_fang_rtl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_fang_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fang_rtl.add_theme_font_override("normal_font", UI_FONT)
	_fang_rtl.add_theme_font_size_override("normal_font_size", 42)
	_fang_rtl.add_theme_color_override("default_color", COL_GOLD)
	_fang_rtl.add_theme_color_override("font_outline_color", Color.BLACK)
	_fang_rtl.add_theme_constant_override("outline_size", 6)
	_fang_pill.add_child(_fang_rtl)

	# 8px spacer above the buttons
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	vbox_main.add_child(spacer)
	vbox_main.move_child(spacer, button_row.get_index())

	# 9. Clean Button Hierarchy (Primary Gold vs Secondary Slate)
	_style_button(restart_button, COL_GOLD, Color("#2c2516"), COL_GOLD)
	_style_button(quit_button, COL_BTN_BORDER, COL_BTN_BG, COL_TEXT_MUTED)


func _make_label(txt: String, sz: int, col: Color, outline: int = 3) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UI_FONT)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", outline)
	return lbl


func _insert_divider() -> void:
	var line := ColorRect.new()
	line.color = COL_DIVIDER
	line.custom_minimum_size = Vector2(540, 2)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox_main.add_child(line)
	vbox_main.move_child(line, button_row.get_index())


func _add_stat_column(parent: HBoxContainer, caption: String) -> Label:
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	parent.add_child(col)

	var val_lbl := _make_label("0", 36, COL_TEXT_MAIN, 4)
	var cap_lbl := _make_label(caption, 13, COL_TEXT_MUTED, 2)
	col.add_child(val_lbl)
	col.add_child(cap_lbl)
	return val_lbl


func _make_box(bg: Color, border: Color, bw: int, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


func _style_button(btn: Button, border_col: Color, bg_col: Color, text_col: Color) -> void:
	var normal := _make_box(bg_col, border_col, 2, 8, 22, 10)
	var hover := _make_box(bg_col.lightened(0.14), border_col.lightened(0.18), 2, 8, 22, 10)
	var pressed := _make_box(bg_col.darkened(0.15), border_col, 2, 8, 22, 10)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col.lightened(0.15))
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_outline_color", Color.BLACK)
	btn.add_theme_constant_override("outline_size", 3)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _input_locked or _action_taken or SceneTransition.input_blocker.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.keycode == KEY_R:
			get_viewport().set_input_as_handled()
			_trigger_restart()
		elif event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_trigger_quit()


func _trigger_restart() -> void:
	if _action_taken:
		return
	_action_taken = true
	restart_pressed.emit()


func _trigger_quit() -> void:
	if _action_taken:
		return
	_action_taken = true
	quit_pressed.emit()


func show_results(summary: Dictionary) -> void:
	_action_taken = false
	_input_locked = true


	var did_win: bool = bool(summary.get("did_win", false))
	var garden_reached: int = int(summary.get("garden_reached", 1))
	var highest_garden: int = int(summary.get("highest_garden", garden_reached))
	var is_new_best_garden: bool = bool(summary.get("is_new_best_garden", false))
	var fruits_eaten: int = int(summary.get("fruits_eaten", 0))
	var bosses_slain: int = int(summary.get("bosses_slain", 0))
	var is_new_best_bosses: bool = bool(summary.get("is_new_best_bosses", false))
	var died_to_boss: String = str(summary.get("died_to_boss", ""))
	var fangs_earned: int = int(summary.get("fangs_earned", 0))
	var total_fangs: int = int(summary.get("total_fangs", 0))
	var run_time: float = float(summary.get("run_time", 0.0))
	var toys: Array = summary.get("toys", [])
	var oc_count: int = int(summary.get("oc_count", 0))

	var is_deep_run: bool = did_win or bosses_slain > 0 or garden_reached >= 5 or is_new_best_garden

	# 1. Top Stamp & Context-Aware Quip
	if did_win:
		stamp_label.text = "ESCAPED"
		stamp_label.add_theme_color_override("font_color", COL_GOLD)
		subtitle_label.text = WIN_QUIPS.pick_random()
	elif is_new_best_garden or oc_count > 0:
		stamp_label.text = "DEEP RUN ENDED"
		stamp_label.add_theme_color_override("font_color", COL_GOLD)
		subtitle_label.text = DEEP_LOSS_QUIPS.pick_random()
	elif is_deep_run:
		stamp_label.text = "BATCH SPOILED"
		stamp_label.add_theme_color_override("font_color", COL_PURPLE)
		subtitle_label.text = DEEP_LOSS_QUIPS.pick_random()
	else:
		stamp_label.text = "BATCH SPOILED"
		stamp_label.add_theme_color_override("font_color", COL_DANGER)
		subtitle_label.text = QUICK_LOSS_QUIPS.pick_random()
	subtitle_label.add_theme_color_override("font_color", COL_TEXT_MUTED)

	# 2. Hero Garden Number & Clean Sub-Line
	_hero_garden_lbl.text = "G-%d" % garden_reached
	var hero_col: Color = COL_GOLD if (did_win or is_new_best_garden) else (COL_TEXT_MUTED if (bosses_slain > 0 or not toys.is_empty()) else COL_TEXT_MAIN)
	_hero_garden_lbl.add_theme_color_override("font_color", hero_col)

	var has_boss_cause: bool = died_to_boss != ""
	_meta_boss_icon.visible = has_boss_cause and boss_icon_texture != null
	_meta_boss_lbl.visible = has_boss_cause
	_meta_dot_lbl.visible = has_boss_cause
	if has_boss_cause:
		_meta_boss_lbl.text = died_to_boss if boss_icon_texture != null else "BOSS: %s" % died_to_boss

	if is_new_best_garden:
		_meta_best_lbl.text = "NEW BEST!"
		_meta_best_lbl.add_theme_color_override("font_color", COL_GOLD)
	else:
		_meta_best_lbl.text = "BEST G-%d" % highest_garden
		_meta_best_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)

	# 3. 3-Column Scoreboard (BOSSES | TIME | PACE)
	_bosses_val_lbl.text = str(bosses_slain)
	if is_new_best_bosses and bosses_slain > 0:
		_bosses_val_lbl.add_theme_color_override("font_color", COL_GOLD)
	else:
		_bosses_val_lbl.add_theme_color_override("font_color", COL_TEXT_MAIN if bosses_slain > 0 else COL_TEXT_MUTED)

	var mins := int(run_time / 60.0)
	var secs := int(run_time) % 60
	var tenths := int(fmod(run_time, 1.0) * 10.0)
	_time_val_lbl.text = "%d:%02d.%d" % [mins, secs, tenths] if mins > 0 else "%02d.%ds" % [secs, tenths]

	var pace_fpm: int = 0 if fruits_eaten <= 0 else roundi((float(fruits_eaten) / maxf(1.0, run_time)) * 60.0)
	_pace_val_lbl.text = "%d/m" % pace_fpm
	if pace_fpm >= 60:
		_pace_val_lbl.add_theme_color_override("font_color", COL_GOLD)
	elif pace_fpm >= 35:
		_pace_val_lbl.add_theme_color_override("font_color", COL_CYAN)
	else:
		_pace_val_lbl.add_theme_color_override("font_color", COL_TEXT_MAIN if pace_fpm > 0 else COL_TEXT_MUTED)

	# 4. Toy Trophy Strip (omitted on naked wipes)
	_rebuild_toy_strip(toys)

	# 5. Arcade Fang Cash-Out Pill (final value + gentle wave set before curtains part)
	_fang_pill.scale = Vector2.ONE
	if fangs_earned > 0:
		_fang_pill.add_theme_stylebox_override("panel", _make_box(Color("#261f13"), COL_GOLD.darkened(0.18), 2, 12, 28, 12))
		_set_fang_bbcode(fangs_earned, total_fangs, true, true)
	else:
		_fang_pill.add_theme_stylebox_override("panel", _make_box(Color("#1d1626"), COL_DIVIDER, 2, 12, 28, 12))
		_set_fang_bbcode(0, total_fangs, false, false)

	# 6. Show immediately underneath the parting curtains
	card_panel.rotation_degrees = 0.0
	card_panel.scale = Vector2.ONE
	modulate.a = 1.0
	visible = true

	await get_tree().create_timer(0.35, false).timeout
	if is_instance_valid(self):
		_input_locked = false


func _rebuild_toy_strip(toys: Array) -> void:
	for child in _toy_row.get_children():
		child.queue_free()

	if toys.is_empty():
		_toy_row.visible = false
		return

	_toy_row.visible = true
	for item in toys:
		var is_oc: bool = bool(item.get("is_oc", false))
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2(80, 80)
		tile.tooltip_text = "%s (%s)" % [str(item.get("name", "")), "OC" if is_oc else "BASE"]
		tile.add_theme_stylebox_override(
			"panel",
			_make_box(Color("#2d2415") if is_oc else Color("#1f172b"), COL_GOLD if is_oc else COL_TEXT_MUTED, 2, 6, 4, 4)
		)
		_toy_row.add_child(tile)

		var holder := Control.new()
		holder.custom_minimum_size = Vector2(40, 40)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(holder)

		var icon := TextureRect.new()
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon_path: String = str(item.get("icon_path", ""))
		if icon_path != "" and ResourceLoader.exists(icon_path):
			icon.texture = load(icon_path)
		holder.add_child(icon)

		if is_oc:
			var oc_lbl := _make_label("OC", 10, COL_GOLD, 3)
			oc_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			oc_lbl.offset_left = -28.0
			oc_lbl.offset_top = -14.0
			oc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			oc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			oc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(oc_lbl)





func _set_fang_bbcode(earned: int, bank: int, has_gain: bool, animate_wave: bool = false) -> void:
	if not is_instance_valid(_fang_rtl):
		return
	var top_col: String = "#ffd166" if has_gain else "#8e98ad"
	var top_txt: String = "+%d FANGS" % earned if has_gain else "0 FANGS"
	if has_gain and animate_wave:
		top_txt = "[wave amp=%.1f freq=%.2f connected=1]%s[/wave]" % [fang_wave_amp, fang_wave_freq, top_txt]
	_fang_rtl.text = "[center][font_size=42][color=%s]%s[/color][/font_size]\n[font_size=14][color=#8e98ad]BANK: %d[/color][/font_size][/center]" % [
		top_col, top_txt, bank
	]
