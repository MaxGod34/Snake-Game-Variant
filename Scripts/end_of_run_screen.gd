extends Control

signal restart_pressed
signal quit_pressed

@onready var card_panel: PanelContainer = $CenterContainer/CardPanel
@onready var stamp_label: Label = $CenterContainer/CardPanel/VBoxMain/PanelContainerTop/VBoxTop/StampLabel
@onready var subtitle_label: Label = $CenterContainer/CardPanel/VBoxMain/PanelContainerTop/VBoxTop/SubtitleLabel
@onready var top_panel: PanelContainer = $CenterContainer/CardPanel/VBoxMain/PanelContainerTop
@onready var class_pact_label: Label = $CenterContainer/CardPanel/VBoxMain/PanelContainerGarden/HBoxGarden/ClassPactLabel
@onready var garden_label: Label = $CenterContainer/CardPanel/VBoxMain/PanelContainerGarden/HBoxGarden/GardenLabel
@onready var square_panel: PanelContainer = $CenterContainer/CardPanel/VBoxMain/PanelContainerGarden
@onready var score_label: Label = $CenterContainer/CardPanel/VBoxMain/StatsGrid/ScoreLabel
@onready var time_label: Label = $CenterContainer/CardPanel/VBoxMain/StatsGrid/TimeLabel
@onready var fang_amount_label: Label = $CenterContainer/CardPanel/VBoxMain/StatsGrid/FangAmountLabel
@onready var reroll_label: Label = $CenterContainer/CardPanel/VBoxMain/StatsGrid/RerollLabel

@onready var restart_button: Button = $CenterContainer/CardPanel/VBoxMain/ButtonRow/RestartButton
@onready var quit_button: Button = $CenterContainer/CardPanel/VBoxMain/ButtonRow/QuitButton

const LOSS_QUIPS = [
	"Definition of insanity...", "Played you like a violin...",
	"Uninstall! Lmao", "Go watch a YouTube guide!",
	"Turned into pulp.", "WE'VE BEEN JUICED LARRY!", "A for effort...NEXT!",
	"Insufficient juice.", "Mishandled your economy, again",
	"Nice try. Run it back.", "Dial back the difficulty!",
	"The garden wins this round.", "Sorry it's so hard!",
	"Ouroboros cosplay gone wrong.", "BE THE SNAKE, you fools."
]

const WIN_QUIPS = [
	"Slithered off into the sunset.", "How did you?! NO!", "Stars in his eyes!",
	"100% pure concentrate.", "COME ALIVE TONIGHT!", 
	"Certified menace.", "Mama...there goes that man.",
	"What luck! Impossible!", "Have a great summer! -Larry",
	"I love this flavor too."
]

func _ready() -> void:
	visible = false
	restart_button.pressed.connect(func(): restart_pressed.emit())
	quit_button.pressed.connect(func(): quit_pressed.emit())

func show_results(summary: Dictionary) -> void:
	var did_win: bool = summary.get("did_win", false)
	print(did_win)
	# 1. Header Stamp & Tone
	var top_style = top_panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	if did_win:
		var win_color = Color.GOLD
		stamp_label.text = "ESCAPED"
		stamp_label.add_theme_color_override("font_color", win_color)
		top_style.border_color = win_color
		top_panel.add_theme_stylebox_override("panel", top_style)
		square_panel.add_theme_stylebox_override("panel", top_style)
		subtitle_label.text = WIN_QUIPS.pick_random()
		subtitle_label.add_theme_color_override("font_color", win_color)
		class_pact_label.add_theme_color_override("font_color", win_color)
		garden_label.add_theme_color_override("font_color", win_color)
		card_panel.rotation_degrees = 0.0
	else:
		var loss_color = Color.DIM_GRAY
		stamp_label.text = "BATCH SPOILED"
		stamp_label.add_theme_color_override("font_color", loss_color)
		top_style.border_color = loss_color
		top_panel.add_theme_stylebox_override("panel", top_style)
		square_panel.add_theme_stylebox_override("panel", top_style)
		subtitle_label.add_theme_color_override("font_color", loss_color)
		class_pact_label.add_theme_color_override("font_color", loss_color)
		garden_label.add_theme_color_override("font_color", loss_color)
		subtitle_label.text = LOSS_QUIPS.pick_random()
		card_panel.rotation_degrees = -22.0

	# 2. Snapshot Stats
	class_pact_label.text = "%s  •  %s" % [summary.class_key, summary.difficulty_key]
	garden_label.text = "Garden %d: %s" % [summary.garden_reached, summary.garden_name]

	var best_tag = "  (NEW BEST!)" if summary.is_new_high_score else ""
	score_label.text = "High Score: %d%s" % [summary.final_score, best_tag]

	var t: float = summary.run_time
	var mins := int(t / 60.0)
	var secs := int(t) % 60
	var tenths := int(fmod(t, 1.0) * 10.0)
	time_label.text = "Time: %d:%02d.%d" % [mins, secs, tenths] if mins > 0 else "Time: %02d.%d" % [secs, tenths]

	# 3. Fangs (Only shown on a first-time class/difficulty win)
	var fangs: int = summary.get("fangs_earned", 0)
	if did_win and fangs > 0:
		fang_amount_label.text = "+%d Fangs  (First Clear!)" % fangs
	else:
		fang_amount_label.text = "+/- 0 Fangs"
	
	# 4. Reroll Lbl Text
	reroll_label.text = "# of rerolls: %s" % GameManager.total_rerolls_this_run
	
	visible = true
