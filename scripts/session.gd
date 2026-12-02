extends Node

const SETTINGS_PATH := "user://settings.cfg"
const DEMO_CHART_PATH := "res://charts/demo.json"
const MIN_HOLD_BEATS := 0.75
const MAX_HOLD_BEATS := 2.0
const HOLD_LENGTH_DIVISIONS_PER_BEAT := 4

var scroll_speed := 720.0
var audio_offset_ms := 0.0
var randomize_chart_on_play := false
var chart_bpm := 120.0
var selected_stream: AudioStream
var selected_chart: Array[Dictionary] = []
var selected_chart_path := ""
var selected_song_name := "Neon Steps (Demo)"
var custom_song_selected := false
var chart_seed := 0
var result_data: Dictionary = {}


func _ready() -> void:
	_load_settings()
	selected_stream = load("res://assets/demo.wav") as AudioStream
	selected_chart = _read_chart(DEMO_CHART_PATH)


func set_song(stream: AudioStream, name: String) -> void:
	selected_stream = stream
	selected_song_name = name
	custom_song_selected = true
	chart_seed = 0
	randomize_chart_on_play = false
	if not selected_chart_path.begins_with("user://community_downloads/"):
		selected_chart.clear()
		selected_chart_path = ""


func set_chart_json(path: String) -> bool:
	var parsed := _read_chart(path)
	if parsed.is_empty():
		return false
	selected_chart = parsed
	selected_chart_path = path
	chart_seed = _read_chart_seed(path)
	randomize_chart_on_play = false
	return true


func _read_chart_seed(path: String) -> int:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		var seed_value: Variant = parsed.get("seed", 0)
		var seed_type := typeof(seed_value)
		if seed_type == TYPE_INT or seed_type == TYPE_FLOAT:
			var numeric_seed := float(seed_value)
			if numeric_seed > 0.0 and numeric_seed <= 2147483647.0 and numeric_seed == floorf(numeric_seed):
				return int(numeric_seed)
	return 0


func generate_beat_grid(duration: float, bpm: float = 120.0, requested_seed: int = 0) -> int:
	var safe_bpm := clampf(bpm, 60.0, 240.0)
	randomize_chart_on_play = requested_seed <= 0
	chart_bpm = safe_bpm
	var beat := 60.0 / safe_bpm
	var rng := RandomNumberGenerator.new()
	if requested_seed <= 0:
		rng.randomize()
		requested_seed = rng.randi_range(1, 2147483647)
	rng.seed = requested_seed
	chart_seed = requested_seed
	selected_chart_path = ""
	var generated: Array[Dictionary] = []
	var time := 1.0
	var lane_available := [0.0, 0.0, 0.0, 0.0]
	var previous_lane := -1
	while time < duration - 0.5:
		if rng.randf() >= 0.12:
			var lane := _random_available_lane(rng, time, lane_available, previous_lane)
			if lane >= 0:
				var note_type := "hold" if rng.randf() < 0.10 and time + beat * 2.0 < duration - 0.5 else "tap"
				var hold_divisions := rng.randi_range(
					int(MIN_HOLD_BEATS * HOLD_LENGTH_DIVISIONS_PER_BEAT),
					int(MAX_HOLD_BEATS * HOLD_LENGTH_DIVISIONS_PER_BEAT)
				)
				var note_duration := beat * float(hold_divisions) / HOLD_LENGTH_DIVISIONS_PER_BEAT if note_type == "hold" else 0.0
				generated.append({"time": time, "lane": lane, "type": note_type, "duration": note_duration})
				lane_available[lane] = time + note_duration
				previous_lane = lane
			if rng.randf() < 0.24 and time + beat * 0.5 < duration - 0.5:
				var offbeat_time := time + beat * 0.5
				var offbeat_lane := _random_available_lane(rng, offbeat_time, lane_available, previous_lane)
				if offbeat_lane >= 0:
					generated.append({"time": offbeat_time, "lane": offbeat_lane, "type": "tap", "duration": 0.0})
					previous_lane = offbeat_lane
		time += beat
	generated.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] < b["time"])
	selected_chart = generated
	return chart_seed


func _random_available_lane(rng: RandomNumberGenerator, time: float, available: Array, previous_lane: int) -> int:
	var candidates: Array[int] = []
	for lane in range(4):
		if float(available[lane]) <= time and lane != previous_lane:
			candidates.append(lane)
	if candidates.is_empty():
		for lane in range(4):
			if float(available[lane]) <= time:
				candidates.append(lane)
	if candidates.is_empty():
		return -1
	return candidates[rng.randi_range(0, candidates.size() - 1)]


func _read_chart(path: String) -> Array[Dictionary]:
	if not FileAccess.file_exists(path):
		push_error("Chart file not found: " + path)
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.has("notes") or not parsed["notes"] is Array:
		push_error("Chart must be a JSON object containing a notes array.")
		return []
	var output: Array[Dictionary] = []
	for item in parsed["notes"]:
		if not item is Dictionary:
			continue
		var note: Dictionary = item
		var time_value: Variant = note.get("time", null)
		var lane_value: Variant = note.get("lane", null)
		var time_type := typeof(time_value)
		var lane_type := typeof(lane_value)
		if (time_type != TYPE_FLOAT and time_type != TYPE_INT) or (lane_type != TYPE_FLOAT and lane_type != TYPE_INT):
			continue
		var lane_number := float(lane_value)
		if float(time_value) < 0.0 or lane_number != floorf(lane_number) or int(lane_number) < 0 or int(lane_number) > 3:
			continue
		var note_type := str(note.get("type", "tap"))
		if note_type != "tap" and note_type != "hold":
			continue
		var duration := float(note.get("duration", 0.0))
		if note_type == "hold" and duration <= 0.0:
			continue
		output.append({
			"time": float(time_value),
			"lane": int(lane_value),
			"type": note_type,
			"duration": duration
		})
	output.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] < b["time"])
	if output.is_empty():
		push_error("Chart contains no valid tap or hold notes.")
	return output


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("game", "scroll_speed", scroll_speed)
	config.set_value("game", "audio_offset_ms", audio_offset_ms)
	var error := config.save(SETTINGS_PATH)
	if error != OK:
		push_error("Could not save settings: " + error_string(error))


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	scroll_speed = clampf(float(config.get_value("game", "scroll_speed", 720.0)), 300.0, 1200.0)
	audio_offset_ms = clampf(float(config.get_value("game", "audio_offset_ms", 0.0)), -250.0, 250.0)
