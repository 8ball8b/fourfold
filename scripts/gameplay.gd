extends Node2D

const JUDGE_WINDOWS := [
	{"limit": 0.016, "name": "MAX", "points": 320, "accuracy": 1.0, "health": 1.8},
	{"limit": 0.040, "name": "300", "points": 300, "accuracy": 1.0, "health": 1.5},
	{"limit": 0.073, "name": "200", "points": 200, "accuracy": 2.0 / 3.0, "health": 1.0},
	{"limit": 0.103, "name": "100", "points": 100, "accuracy": 1.0 / 3.0, "health": 0.6},
	{"limit": 0.127, "name": "50", "points": 50, "accuracy": 1.0 / 6.0, "health": 0.3}
]
const JUDGMENT_NAMES := ["MAX", "300", "200", "100", "50", "MISS"]
const JUDGMENT_COLORS := [
	Color(1.0, 0.83, 0.25), Color(0.35, 0.92, 1.0), Color(0.5, 1.0, 0.65),
	Color(0.75, 0.8, 1.0), Color(1.0, 0.7, 0.45), Color(1.0, 0.32, 0.4)
]

var player: AudioStreamPlayer
var notes: Array[Dictionary] = []
var finger_lanes: Dictionary = {}
var lane_touch_counts := [0, 0, 0, 0]
var total_units := 0
var judged_units := 0
var raw_score := 0
var accuracy_sum := 0.0
var combo := 0
var max_combo := 0
var health := 100.0
var judgments := {"MAX": 0, "300": 0, "200": 0, "100": 0, "50": 0, "MISS": 0}
var last_judgment := ""
var last_error_ms := 0.0
var judgment_time := -10.0
var failed := false
var finished := false
var receptor_y := 0.0
var lane_left := 0.0
var lane_width := 0.0
var highway_width := 0.0
var health_rect := Rect2()
var retry_rect := Rect2()
var quit_rect := Rect2()


func _ready() -> void:
	if Session.selected_stream == null or Session.selected_chart.is_empty():
		set_process(false)
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		return
	for source in Session.selected_chart:
		var note: Dictionary = source.duplicate(true)
		note["head_judged"] = false
		note["tail_judged"] = note["type"] != "hold"
		note["hold_finger"] = -1
		notes.append(note)
		total_units += 1
		if note["type"] == "hold":
			total_units += 1
	player = AudioStreamPlayer.new()
	player.stream = Session.selected_stream
	player.bus = "Master"
	add_child(player)
	player.play()
	set_process(true)


func _process(_delta: float) -> void:
	if finished or player == null:
		return
	var clock := _song_time()
	for note in notes:
		if not note["head_judged"] and clock - float(note["time"]) > 0.127:
			_judge_note(note, -1, true)
			if note["type"] == "hold":
				_judge_tail(note, -1, true)
		elif note["type"] == "hold" and note["head_judged"] and not note["tail_judged"]:
			if clock - (float(note["time"]) + float(note["duration"])) > 0.127:
				_judge_tail(note, -1, true)
	if health <= 0.0:
		failed = true
		player.stop()
	if not failed and judged_units >= total_units and total_units > 0:
		_finish()
	elif not player.playing and clock > 0.0 and not failed:
		_finish()
	queue_redraw()


func _song_time() -> float:
	var raw := player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	return maxf(0.0, raw + Session.audio_offset_ms / 1000.0)


func _input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if failed:
				_handle_overlay_touch(event.position)
				return
			_press_lane(_lane_at(event.position.x), event.index)
		elif finger_lanes.has(event.index):
			_release_finger(event.index)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if failed:
				_handle_overlay_touch(event.position)
			else:
				_press_lane(_lane_at(event.position.x), -100)
		elif finger_lanes.has(-100):
			_release_finger(-100)


func _press_lane(lane: int, finger: int) -> void:
	if lane < 0 or finger_lanes.has(finger):
		return
	finger_lanes[finger] = lane
	lane_touch_counts[lane] += 1
	var clock := _song_time()
	var candidate: Dictionary = {}
	var best_error := 999.0
	for note in notes:
		if int(note["lane"]) != lane or note["head_judged"]:
			continue
		var error := clock - float(note["time"])
		if absf(error) <= 0.127 and absf(error) < best_error:
			candidate = note
			best_error = absf(error)
	if not candidate.is_empty():
		_judge_note(candidate, clock - float(candidate["time"]), false)
		if candidate["type"] == "hold" and not candidate["tail_judged"]:
			candidate["hold_finger"] = finger
	queue_redraw()


func _release_finger(finger: int) -> void:
	var lane: int = finger_lanes[finger]
	finger_lanes.erase(finger)
	lane_touch_counts[lane] = maxi(0, lane_touch_counts[lane] - 1)
	var clock := _song_time()
	for note in notes:
		if int(note["hold_finger"]) == finger and not note["tail_judged"]:
			note["hold_finger"] = -1
			_judge_tail(note, clock - (float(note["time"]) + float(note["duration"])), false)
	queue_redraw()


func _judge_note(note: Dictionary, error: float, missed: bool) -> void:
	if note["head_judged"]:
		return
	note["head_judged"] = true
	if missed:
		_apply_judgment("MISS", error * 1000.0)
	else:
		_apply_judgment(_tier_for_error(error), error * 1000.0)


func _judge_tail(note: Dictionary, error: float, missed: bool) -> void:
	if note["tail_judged"]:
		return
	note["tail_judged"] = true
	note["hold_finger"] = -1
	if missed:
		_apply_judgment("MISS", error * 1000.0)
	else:
		_apply_judgment(_tier_for_error(error), error * 1000.0)


func _tier_for_error(error: float) -> String:
	var absolute_error := absf(error)
	for tier in JUDGE_WINDOWS:
		if absolute_error <= float(tier["limit"]):
			return str(tier["name"])
	return "MISS"


func _apply_judgment(name: String, error_ms: float) -> void:
	last_judgment = name
	last_error_ms = error_ms
	judgment_time = _song_time()
	judgments[name] += 1
	judged_units += 1
	if name == "MISS":
		combo = 0
		health -= 12.0
		return
	for tier in JUDGE_WINDOWS:
		if tier["name"] == name:
			raw_score += int(tier["points"])
			accuracy_sum += float(tier["accuracy"])
			health = minf(100.0, health + float(tier["health"]))
			break
	combo += 1
	max_combo = maxi(max_combo, combo)


func _finish() -> void:
	if finished:
		return
	finished = true
	if player != null:
		player.stop()
	var accuracy := 100.0 * accuracy_sum / maxf(1.0, float(total_units))
	var score := int(round(1000000.0 * raw_score / maxf(1.0, float(total_units) * 320.0)))
	Session.result_data = {
		"song": Session.selected_song_name,
		"score": mini(score, 1000000),
		"accuracy": accuracy,
		"max_combo": max_combo,
		"seed": Session.chart_seed,
		"judgments": judgments.duplicate(true),
		"grade": _grade_for_accuracy(accuracy)
	}
	get_tree().change_scene_to_file("res://scenes/results.tscn")


func _grade_for_accuracy(accuracy: float) -> String:
	if accuracy >= 95.0:
		return "S"
	if accuracy >= 90.0:
		return "A"
	if accuracy >= 80.0:
		return "B"
	if accuracy >= 70.0:
		return "C"
	if accuracy >= 60.0:
		return "D"
	return "D"


func _layout() -> void:
	var size := get_viewport_rect().size
	receptor_y = size.y * 0.78
	lane_width = minf(size.x * 0.18, 132.0)
	highway_width = lane_width * 4.0
	var health_gap := minf(34.0, size.x * 0.045)
	lane_left = (size.x - highway_width + health_gap) * 0.5
	health_rect = Rect2(lane_left - health_gap - 12.0, size.y * 0.20, 12.0, size.y * 0.50)


func _draw() -> void:
	if player == null:
		return
	_layout()
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.045, 0.075))
	var font := ThemeDB.fallback_font
	var hud_color := Color(0.88, 0.92, 1.0)
	draw_string(font, Vector2(24, 72), Session.selected_song_name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 48, 18, hud_color)
	var accuracy := 100.0 * accuracy_sum / maxf(1.0, float(total_units))
	draw_string(font, Vector2(24, 102), "SCORE %07d   ACC %.2f%%" % [int(round(1000000.0 * raw_score / maxf(1.0, float(total_units) * 320.0))), accuracy], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, hud_color)
	if Session.chart_seed > 0:
		draw_string(font, Vector2(24, 130), "SEED %d" % Session.chart_seed, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, hud_color)
	draw_string(font, Vector2(24, 160), "COMBO %d" % combo, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.38, 0.9, 1.0))

	for lane in range(4):
		var x := lane_left + lane * lane_width
		var lane_color: Color = [Color(0.10, 0.17, 0.27), Color(0.12, 0.19, 0.30), Color(0.10, 0.17, 0.27), Color(0.12, 0.19, 0.30)][lane]
		draw_rect(Rect2(x, 0, lane_width, size.y), lane_color)
		draw_rect(Rect2(x, 0, 2, size.y), Color(0.35, 0.46, 0.59, 0.55))
		if lane_touch_counts[lane] > 0:
			draw_rect(Rect2(x + 2, 0, lane_width - 4, size.y), Color(0.24, 0.76, 0.96, 0.13))
		var receptor := Rect2(x + 5, receptor_y - 10, lane_width - 10, 20)
		draw_rect(receptor, Color(0.25, 0.85, 1.0) if lane_touch_counts[lane] > 0 else Color(0.52, 0.64, 0.78))
		draw_rect(Rect2(x + 5, receptor_y - 34, lane_width - 10, 3), Color(0.86, 0.93, 1.0, 0.65))

	var clock := _song_time()
	for note in notes:
		var x := lane_left + int(note["lane"]) * lane_width + 7.0
		var width := lane_width - 14.0
		if note["type"] == "hold" and not note["tail_judged"]:
			var tail_y := receptor_y - ((float(note["time"]) + float(note["duration"])) - clock) * Session.scroll_speed
			var head_y := receptor_y - (float(note["time"]) - clock) * Session.scroll_speed
			if head_y >= -60 and tail_y <= size.y + 60:
				var body_top := minf(head_y, tail_y)
				var body_height := maxf(3.0, absf(tail_y - head_y))
				draw_rect(Rect2(x + width * 0.25, body_top, width * 0.5, body_height), Color(0.32, 0.74, 1.0, 0.72))
				if not note["head_judged"]:
					draw_rect(Rect2(x, head_y - 13, width, 26), Color(0.42, 0.88, 1.0))
				draw_rect(Rect2(x, tail_y - 7, width, 14), Color(0.82, 0.95, 1.0))
		elif not note["head_judged"]:
			var y := receptor_y - (float(note["time"]) - clock) * Session.scroll_speed
			if y >= -40 and y <= size.y + 40:
				draw_rect(Rect2(x, y - 14, width, 28), Color(0.42, 0.88, 1.0))

	draw_rect(health_rect, Color(0.1, 0.12, 0.18))
	var health_height := health_rect.size.y * clampf(health / 100.0, 0.0, 1.0)
	draw_rect(Rect2(health_rect.position.x, health_rect.end.y - health_height, health_rect.size.x, health_height), Color(0.3, 0.95, 0.55) if health > 30.0 else Color(1.0, 0.28, 0.33))
	draw_string(font, health_rect.position + Vector2(-4, -10), "HP", HORIZONTAL_ALIGNMENT_LEFT, 35, 16, hud_color)

	if clock - judgment_time < 0.65 and not last_judgment.is_empty():
		var color_index := JUDGMENT_NAMES.find(last_judgment)
		draw_string(font, Vector2(size.x * 0.5 - 60, receptor_y - 68), last_judgment, HORIZONTAL_ALIGNMENT_CENTER, 120, 32, JUDGMENT_COLORS[maxi(0, color_index)])
		var bar_center := Vector2(size.x * 0.5, receptor_y + 52)
		draw_line(bar_center + Vector2(-80, 0), bar_center + Vector2(80, 0), Color(0.52, 0.62, 0.76), 3)
		draw_line(bar_center + Vector2(-80, -8), bar_center + Vector2(-80, 8), Color(0.52, 0.62, 0.76), 2)
		draw_line(bar_center + Vector2(80, -8), bar_center + Vector2(80, 8), Color(0.52, 0.62, 0.76), 2)
		var marker_x := clampf(last_error_ms / 127.0, -1.0, 1.0) * 80.0
		draw_circle(bar_center + Vector2(marker_x, 0), 7, Color(0.4, 0.9, 1.0))
		draw_string(font, bar_center + Vector2(-100, 26), "EARLY", HORIZONTAL_ALIGNMENT_LEFT, 60, 12, hud_color)
		draw_string(font, bar_center + Vector2(40, 26), "LATE", HORIZONTAL_ALIGNMENT_LEFT, 60, 12, hud_color)

	if failed:
		_draw_end_overlay("FAILED", size)


func _draw_end_overlay(title: String, size: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.02, 0.04, 0.82))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(0, size.y * 0.42), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 48, Color(1.0, 0.35, 0.42))
	retry_rect = Rect2(size.x * 0.2, size.y * 0.51, size.x * 0.6, 62)
	quit_rect = Rect2(size.x * 0.2, size.y * 0.60, size.x * 0.6, 62)
	draw_rect(retry_rect, Color(0.12, 0.4, 0.58))
	draw_rect(quit_rect, Color(0.22, 0.25, 0.34))
	draw_string(font, Vector2(0, retry_rect.position.y + 40), "RETRY", HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Color.WHITE)
	draw_string(font, Vector2(0, quit_rect.position.y + 40), "QUIT", HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Color.WHITE)


func _lane_at(x: float) -> int:
	_layout()
	var lane := int(floor((x - lane_left) / lane_width))
	if x < lane_left or x >= lane_left + highway_width:
		return -1
	return lane


func _handle_overlay_touch(position: Vector2) -> void:
	if retry_rect.has_point(position):
		get_tree().reload_current_scene()
	elif quit_rect.has_point(position):
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
