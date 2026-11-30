class_name DifficultyDial
extends Control

signal tier_changed(new_tier: int, diff_data: DifficultyData)

const TIER_COLORS: Dictionary = {
	-3: Color("#69D2A3"), # Mint (Funmaxxing)
	-2: Color("#50E3C2"), # Aqua (Sweet Dreams)
	-1: Color("#42AEE0"), # Sky Blue (Deep Breath)
	0:  Color("#FFFFFF"), # White (Cake Walk)
	1:  Color("#F8E71C"), # Yellow (Starter Sauce)
	2:  Color("#F5A623"), # Amber (Boa's Boulder)
	3:  Color("#FF6A00"), # Orange (Constrictive Conc.)
	4:  Color("#FF4D4D"), # Coral Red (Fermented Fruit)
	5:  Color("#D0021B"), # Crimson (Kidney Stone)
	6:  Color("#BD10E2"), # Violet (Wake-Up Call)
	7:  Color("#FFD700"), # Gold (Juice Box Hero)
}

@onready var prev_button: Button = $VBoxMain/HBoxButtons/PrevTierButton
@onready var next_button: Button = $VBoxMain/HBoxButtons/NextTierButton
@onready var tier_icon: TextureRect = $VBoxMain/TierIcon
@onready var tier_title_label: RichTextLabel = $VBoxMain/HBoxButtons/TierTitleLabel
@onready var tier_modifier_label: RichTextLabel = $VBoxMain/TierModifierLabel
@onready var tier_status_label: RichTextLabel = $VBoxMain/TierStatusLabel


var active_class_key: String = ""
var selected_tier: int = 0
var highest_beaten: int = -1
var max_unlocked_tier: int = 0

func _ready() -> void:
	prev_button.pressed.connect(_step_tier.bind(-1))
	next_button.pressed.connect(_step_tier.bind(1))
	tier_modifier_label.bbcode_enabled = true

## Support mouse-wheel scrolling while hovering anywhere over the dial
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_step_tier(1)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_step_tier(-1)
			accept_event()

## Call this whenever the player picks a class (and once on screen open)
func sync_to_class(class_key: String) -> void:
	active_class_key = class_key
	highest_beaten = GameManager.get_highest_tier_beaten(class_key)
	max_unlocked_tier = GameManager.get_max_unlocked_tier(class_key)

	# Auto-selects 0 for unplayed classes, or highest uncompleted tier (up to 7)
	selected_tier = max_unlocked_tier
	_apply_selection()

func _step_tier(delta: int) -> void:
	var target := clampi(selected_tier + delta, GameManager.MIN_DIFFICULTY_TIER, max_unlocked_tier)
	if target == selected_tier:
		return
	selected_tier = target
	_apply_selection()

func _apply_selection() -> void:
	GameManager.set_selected_difficulty_tier(selected_tier)
	var diff_data := GameManager.get_difficulty_for_tier(selected_tier)
	_refresh_display(diff_data)
	tier_changed.emit(selected_tier, diff_data)

func _refresh_display(diff_data: DifficultyData) -> void:
	prev_button.disabled = (selected_tier <= GameManager.MIN_DIFFICULTY_TIER)
	next_button.disabled = (selected_tier >= max_unlocked_tier)

	var accent: Color = TIER_COLORS.get(selected_tier, Color.WHITE)
	var tier_prefix := _format_tier_tag(selected_tier)

	if diff_data:
		var title_name: String = diff_data.display_name if "display_name" in diff_data and diff_data.display_name != "" else diff_data.resource_name
		tier_title_label.text = "%s\n%s" % [tier_prefix, title_name]
		tier_title_label.modulate = accent

		if is_instance_valid(tier_icon):
			var icon_path: String = diff_data.icon_path if "icon_path" in diff_data else ""
			if icon_path != "" and ResourceLoader.exists(icon_path):
				tier_icon.visible = true
				tier_icon.texture = load(icon_path)
				tier_icon.modulate = accent
			else:
				tier_icon.visible = false
	else:
		tier_title_label.text = tier_prefix

	tier_modifier_label.text = _format_stacked_modifiers(selected_tier)

	if selected_tier < 0:
		tier_status_label.text = "CHILLED • No Rewards"
		tier_status_label.modulate = accent
	else:
		var fangs: int = diff_data.fang_reward if (diff_data and "fang_reward" in diff_data) else SaveManager.get_first_clear_fang_reward(selected_tier)
		var fang_text := " • %d Fangs" % fangs
		if selected_tier <= highest_beaten:
			tier_status_label.text = "✓ " + fang_text
			tier_status_label.modulate = Color("#69D2A3")
		else:
			tier_status_label.text = "x " + fang_text
			tier_status_label.modulate = Color.GOLD

func _format_stacked_modifiers(tier: int) -> String:
	if tier == 0:
		var t0 := GameManager.get_difficulty_for_tier(0)
		return t0.description if (t0 and t0.description != "") else "[b]Base Difficulty.[/b]"

	var lines: Array[String] = []
	var tier_range := range(1, tier + 1) if tier > 0 else range(-1, tier - 1, -1)

	for t in tier_range:
		var d := GameManager.get_difficulty_for_tier(t)
		if d and d.description != "":
			var hex: String = "#" + TIER_COLORS.get(t, Color.WHITE).to_html(false)
			lines.append("[color=%s][b][%s]	%s[/b][/color]" % [hex, _format_tier_tag(t), d.description])

	return "\n".join(lines)


func _format_tier_tag(tier: int) -> String:
	if tier < 0:
		return "C%d" % absi(tier)
	return "T%d" % tier
