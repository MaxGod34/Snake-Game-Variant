extends PanelContainer

# --- NODE REFERENCES ---
# Get references to all the labels and containers we need to update.
# Make sure these paths match THIS scene tree exactly!
@onready var score_label = $HBoxMAIN/VBoxMain/TopRow/ScoreLabel
@onready var combo_label = $HBoxMAIN/VBoxMain/TopRow/ComboLabel
@onready var base_label = $HBoxMAIN/VBoxMain/TopRow/BaseLabel
@onready var garden_name_label = $HBoxMAIN/VBoxMain/TopRow/VBoxContainer/GardenLabel
@onready var gps_graph = $HBoxMAIN/VBoxMain/BottomRow/GPSTracker/GraphLine
@onready var gps_label = $HBoxMAIN/VBoxMain/BottomRow/GPSTracker/GPS
@onready var juice_label = $HBoxMAIN/VBoxMain/TopRow/JuiceLabel
@onready var heart_icon: TextureRect = $HBoxMAIN/VBoxMain/BottomRow/EndCol/LivesHbox/LivesIcon
@onready var lives_label: RichTextLabel = $HBoxMAIN/VBoxMain/BottomRow/EndCol/LivesHbox/LivesLabel

var _last_stand_active: bool = false
var _heart_pulse_time: float = 0.0

var gps_history: Array[float] = []
var graph_points: PackedVector2Array = PackedVector2Array()
var smoothed_gps: float = 0.0
var wave_phase: float = 0.0

const MAX_POINTS: int = 50
const MAX_GRAPH_HEIGHT: float = 50.0
var previous_gps: float = 0.0
var gps_trend: float = 0.0

func _ready():
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://Shaders/gps_line.gdshader")
	gps_graph.material = mat

func _process(delta: float) -> void:
	if is_instance_valid(heart_icon):
		if _last_stand_active:
			_heart_pulse_time += delta * 6.0
			var pulse := 1.0 + sin(_heart_pulse_time) * 0.14
			heart_icon.pivot_offset = heart_icon.size / 2.0
			heart_icon.scale = Vector2(pulse, pulse)
			heart_icon.modulate = Color.GOLD.lerp(Color.ORANGE_RED, 0.5 + 0.5 * sin(_heart_pulse_time))
		else:
			heart_icon.scale = Vector2.ONE
	
	if gps_history.is_empty():
		return
	
	var slither_speed: float = clampf(3.0 + smoothed_gps * 0.2, 3.0, 14.0)
	wave_phase = fmod(wave_phase + delta * slither_speed, TAU)
	
	var count := gps_history.size()
	if graph_points.size() != count:
		graph_points.resize(count)
	
	for i in range(count):
		var g: float = gps_history[i]
		var normalized_h: float = clampf(log(1.0 + g) / log(101.0), 0.0, 1.0)
		var base_y: float = -normalized_h * MAX_GRAPH_HEIGHT
	
		var wiggle_amp: float = clampf(log(1.0 + g) * 2.2, 0.0, 8.0)
		var wiggle: float = sin(i * 0.35 - wave_phase) * wiggle_amp
		graph_points[i] = Vector2(i * 6.0, base_y + wiggle)
	
	gps_graph.points = graph_points

# This is the master function that main.gd will call every frame.
# It takes all the current game data in one single dictionary.
func update_display(data: Dictionary):
	# --- Update Frenzy Meter ---
	score_label.text = "%s / %s" % [data["current_score"], data["garden_goal"]]
	garden_name_label.text = "(Garden %d)" % GameManager.current_garden
	if is_instance_valid(juice_label):
		juice_label.text = "$%d" % data.get("juice", GameManager.juice)
	base_label.text = "%d" % GameManager.get_base_fruit_reward()
	# --- Update GPS Data & Shader ---
	var raw_gps: float = data["current_gps"]
	smoothed_gps = lerpf(smoothed_gps, raw_gps, 0.25)
	gps_label.text = "%.1f / sec <- GPS" % smoothed_gps
	
	var goal: float = maxf(1.0, float(data.get("garden_goal", 100)))
	var pace_color: Color = data.get("gps_color", Color.GREEN)
	var intensity: float = clampf((smoothed_gps / goal) / 0.25, 0.0, 1.0)
	gps_graph.material.set_shader_parameter("intensity", intensity)
	gps_graph.material.set_shader_parameter("base_color", pace_color)
	gps_label.modulate = pace_color

	gps_history.append(smoothed_gps)
	if gps_history.size() > MAX_POINTS:
		gps_history.pop_front()
	
	var extra_lives: int = int(data.get("extra_lives", GameManager.extra_lives))
	_last_stand_active = bool(data.get("is_last_stand", false))
	var total_lives: int = 1 + extra_lives

	if is_instance_valid(lives_label) and is_instance_valid(heart_icon):
		if _last_stand_active:
			lives_label.text = "1 (x2)"
			lives_label.modulate = Color.GOLD
		elif extra_lives > 0:
			lives_label.text = str(total_lives)
			lives_label.modulate = Color.WHITE
			heart_icon.modulate = Color("#ff3b5c")
		else:
			lives_label.text = "1"
			lives_label.modulate = Color(1.0, 1.0, 1.0, 0.45)
			heart_icon.modulate = Color(0.75, 0.2, 0.25, 0.5)
	
