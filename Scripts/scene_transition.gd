extends CanvasLayer

signal transition_finished

## Adjust once in the Inspector to tune the speed of every cover/uncover animation
@export var transition_duration: float = 0.55
@export var tile_size: int = 32

@onready var tile_layer: TileMapLayer = $TileMapLayer
@onready var input_blocker: Control = $InputBlocker

const RANDOM_STYLES: Array[String] = [
	"checkerboard", "curtains", "diagonal", "drip", "explode_in", "ice_melt", "spiral", "flakes"
]

var _is_transitioning: bool = false
var _anim_token: int = 0

func transition_to(scene_path: String, animation_type: String = "random", skip_cover: bool = false) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	input_blocker.show()

	# Start loading the target scene on a background thread while the cover plays
	var threaded_ok := (ResourceLoader.load_threaded_request(scene_path) == OK)

	var chosen := _resolve_style(animation_type)
	if not skip_cover:
		await cover_screen(chosen)

	if threaded_ok:
		while ResourceLoader.load_threaded_get_status(scene_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		var packed := ResourceLoader.load_threaded_get(scene_path) as PackedScene
		if packed:
			get_tree().change_scene_to_packed(packed)
		else:
			get_tree().change_scene_to_file(scene_path)
	else:
		get_tree().change_scene_to_file(scene_path)

	# Let the new scene's _ready() and first render settle behind the cover tiles
	#await get_tree().process_frame
	#await get_tree().process_frame

	await uncover_screen(chosen if animation_type == "random" else animation_type)

	input_blocker.hide()
	_is_transitioning = false
	transition_finished.emit()

func play_cover_animation(animation_type: String) -> void:
	input_blocker.show()
	await cover_screen(animation_type)

func cover_screen(animation_type: String) -> void:
	var choice := _resolve_style(animation_type)
	await _run_transition(choice, true)

func uncover_screen(animation_type: String) -> void:
	var choice := _resolve_style(animation_type)
	await _run_transition(choice, false)
	input_blocker.hide()

func _resolve_style(animation_type: String) -> String:
	return RANDOM_STYLES.pick_random() if animation_type == "random" else animation_type

func _get_grid_size() -> Vector2i:
	# Uses logical canvas size + ceil so non-multiples of 32 (720p/1080p) never leave gaps
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	return Vector2i(ceili(vp_size.x / float(tile_size)), ceili(vp_size.y / float(tile_size)))

func _run_transition(style: String, is_cover: bool) -> void:
	var size := _get_grid_size()
	var schedule := _build_schedule(style, size)
	await _play_schedule(schedule, is_cover, transition_duration)

func _build_schedule(style: String, size: Vector2i) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []

	match style:
		"spiral":
			var positions := _spiral_positions(size.x, size.y)
			for i in range(positions.size()):
				entries.append({"pos": positions[i], "t": float(i)})

		"diagonal":
			for y in range(size.y):
				for x in range(size.x):
					entries.append({"pos": Vector2i(x, y), "t": float(x + y)})

		"flakes":
			var all_tiles: Array[Vector2i] = []
			for y in range(size.y):
				for x in range(size.x):
					all_tiles.append(Vector2i(x, y))
			all_tiles.shuffle()
			for i in range(all_tiles.size()):
				entries.append({"pos": all_tiles[i], "t": float(i)})

		"checkerboard":
			var phases: Array = [[], []]
			for y in range(size.y):
				for x in range(size.x):
					phases[(x + y) % 2].append(Vector2i(x, y))
			_sort_phases_by_direction(phases, randi() % 8)
			var idx := 0
			for group in phases:
				for pos in group:
					entries.append({"pos": pos, "t": float(idx)})
					idx += 1

		"drip":
			for x in range(size.x):
				var col_start := float(size.x - 1 - x) * 0.02
				for y in range(size.y):
					entries.append({"pos": Vector2i(x, y), "t": col_start + float(y) * 0.01})

		"curtains":
			var center_x := float(size.x) * 0.5
			for x in range(size.x):
				var dist := absf(float(x) - center_x)
				var col_start := maxf(0.0, dist * 0.02 + sin(dist * 0.5) * 0.05)
				for y in range(size.y):
					entries.append({"pos": Vector2i(x, y), "t": col_start + float(y) * 0.01})

		"explode_in":
			var center := Vector2(size) * 0.5
			for y in range(size.y):
				for x in range(size.x):
					var pos := Vector2i(x, y)
					var dist := Vector2(pos).distance_to(center) + randf() * 4.0
					entries.append({"pos": pos, "t": dist})

		"ice_melt":
			var cols: Array[int] = []
			for x in range(size.x):
				cols.append(x)
			cols.shuffle()
			for order_idx in range(cols.size()):
				var x: int = cols[order_idx]
				for y in range(size.y):
					entries.append({"pos": Vector2i(x, y), "t": float(order_idx) + float(y)})

		_:
			for y in range(size.y):
				for x in range(size.x):
					entries.append({"pos": Vector2i(x, y), "t": float(x + y)})

	return entries

func _play_schedule(entries: Array[Dictionary], is_cover: bool, duration: float) -> void:
	_anim_token += 1
	var my_token := _anim_token

	if entries.is_empty():
		return

	entries.sort_custom(func(a, b): return a.t < b.t)

	var min_t: float = entries[0].t
	var max_t: float = entries[entries.size() - 1].t
	var span: float = maxf(0.0001, max_t - min_t)
	var safe_duration: float = maxf(0.05, duration)

	for entry in entries:
		entry.t = ((entry.t - min_t) / span) * safe_duration

	var elapsed := 0.0
	var cursor := 0
	var total := entries.size()

	while cursor < total:
		if my_token != _anim_token:
			return

		while cursor < total and entries[cursor].t <= elapsed:
			var pos: Vector2i = entries[cursor].pos
			if is_cover:
				tile_layer.set_cell(pos, 0, Vector2i(0, 0))
			else:
				tile_layer.erase_cell(pos)
			cursor += 1

		if cursor < total:
			await get_tree().process_frame
			# Clamp delta so a single shader/GC spike never makes the animation jump
			elapsed += minf(get_process_delta_time(), 0.05)

	if my_token == _anim_token and not is_cover:
		tile_layer.clear()

func _spiral_positions(width: int, height: int) -> Array[Vector2i]:
	var positions: Array[Vector2i] = []
	var x_min := 0
	var x_max := width - 1
	var y_min := 0
	var y_max := height - 1

	while x_min <= x_max and y_min <= y_max:
		for x in range(x_min, x_max + 1):
			positions.append(Vector2i(x, y_min))
		for y in range(y_min + 1, y_max + 1):
			positions.append(Vector2i(x_max, y))
		if y_min < y_max:
			for x in range(x_max - 1, x_min - 1, -1):
				positions.append(Vector2i(x, y_max))
		if x_min < x_max:
			for y in range(y_max - 1, y_min, -1):
				positions.append(Vector2i(x_min, y))
		x_min += 1
		x_max -= 1
		y_min += 1
		y_max -= 1

	return positions

func _sort_phases_by_direction(phases: Array, direction: int) -> void:
	for phase in phases:
		match direction:
			0: phase.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
			1: phase.sort_custom(func(a, b): return a.x > b.x or (a.x == b.x and a.y < b.y))
			2: phase.sort_custom(func(a, b): return a.y > b.y or (a.y == b.y and a.x > b.x))
			3: phase.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
			4: phase.sort_custom(func(a, b): return (a.x + a.y) < (b.x + b.y) or ((a.x + a.y) == (b.x + b.y) and a.x < b.x))
			5: phase.sort_custom(func(a, b): return (a.x - a.y) > (b.x - b.y) or ((a.x - a.y) == (b.x - b.y) and a.x > b.x))
			6: phase.sort_custom(func(a, b): return (a.x - a.y) < (b.x - b.y) or ((a.x - a.y) == (b.x - b.y) and a.x < b.x))
			7: phase.sort_custom(func(a, b): return (a.x + a.y) > (b.x + b.y) or ((a.x + a.y) == (b.x + b.y) and a.x > b.x))
