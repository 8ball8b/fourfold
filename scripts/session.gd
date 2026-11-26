extends Node

const SETTINGS_PATH := "user://settings.cfg"
const DEMO_CHART_PATH := "res://charts/demo.json"

var scroll_speed := 720.0
var audio_offset_ms := 0.0
var selected_stream: AudioStream
var selected_chart: Array[Dictionary] = []
var selected_song_name := "Neon Steps (Demo)"
var result_data: Dictionary = {}


func _ready() -> void:
	_load_settings()
	selected_stream = load("res://assets/demo.wav") as AudioStream
	selected_chart = _read_chart(DEMO_CHART_PATH)


func set_song(stream: AudioStream, name: String) -> void:
	selected_stream = stream
	selected_song_name = name
	selected_chart.clear()


func set_chart_json(path: String) -> bool:
	var parsed := _read_chart(path)
	if parsed.is_empty():
		return false
	selected_chart = parsed
	return true


func generate_beat_grid(duration: float, bpm: float = 120.0) -> void:
	var safe_bpm := clampf(bpm, 60.0, 240.0)
	var beat := 60.0 / safe_bpm
	var generated: Array[Dictionary] = []
	var lanes := [0, 1, 2, 3, 1, 2, 0, 3]
	var index := 0
	var time := 1.0
	while time < duration - 0.5:
		var note := {"time": time, "lane": lanes[index % lanes.size()], "type": "tap", "duration": 0.0}
		if index % 16 == 6 and time + beat * 2.0 < duration - 0.5:
			note["type"] = "hold"
			note["duration"] = beat * 1.5
		generated.append(note)
		index += 1
		time += beat
	selected_chart = generated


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
