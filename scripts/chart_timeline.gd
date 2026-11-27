extends Control

signal note_requested(lane: int, time: float)

var notes: Array[Dictionary] = []
var current_time := 0.0
var song_duration := 0.0
var bpm := 120.0


func _draw() -> void:
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var lane_width := size.x / 4.0
	var pixels_per_second := size.y / 12.0
	var center_y := size.y * 0.5
	for lane in range(4):
		var lane_rect := Rect2(lane * lane_width, 0, lane_width, size.y)
		draw_rect(lane_rect, Color(0.10, 0.16, 0.25) if lane % 2 == 0 else Color(0.12, 0.19, 0.29))
		if lane > 0:
			draw_line(Vector2(lane * lane_width, 0), Vector2(lane * lane_width, size.y), Color(0.52, 0.65, 0.8, 0.65), 2)

	var first_second := maxi(0, int(floor(current_time - 6.0)))
	var last_second := mini(int(ceil(song_duration)), int(ceil(current_time + 6.0)))
	for second in range(first_second, last_second + 1):
		var y := center_y - (float(second) - current_time) * pixels_per_second
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.72, 0.81, 0.92, 0.20), 1)
		draw_string(ThemeDB.fallback_font, Vector2(5, y - 3), str(second) + "s", HORIZONTAL_ALIGNMENT_LEFT, 42, 12, Color(0.8, 0.87, 0.97, 0.8))

	for note in notes:
		var note_time := float(note["time"])
		var note_end := note_time + float(note.get("duration", 0.0))
		if note_end < current_time - 6.0 or note_time > current_time + 6.0:
			continue
		var lane := int(note["lane"])
		var x := lane * lane_width + 9.0
		var width := lane_width - 18.0
		var head_y := center_y - (note_time - current_time) * pixels_per_second
		if str(note["type"]) == "hold":
			var tail_y := center_y - (note_end - current_time) * pixels_per_second
			var body_top := minf(head_y, tail_y)
			draw_rect(Rect2(x + width * 0.28, body_top, width * 0.44, maxf(4.0, absf(tail_y - head_y))), Color(0.27, 0.65, 0.95, 0.72))
			draw_rect(Rect2(x, head_y - 8.0, width, 16.0), Color(0.48, 0.88, 1.0))
			draw_rect(Rect2(x, tail_y - 5.0, width, 10.0), Color(0.87, 0.96, 1.0))
		else:
			draw_rect(Rect2(x, head_y - 8.0, width, 16.0), Color(0.48, 0.88, 1.0))

	draw_line(Vector2(0, center_y), Vector2(size.x, center_y), Color(1.0, 0.84, 0.3), 3)


func _gui_input(event: InputEvent) -> void:
	var position := Vector2.ZERO
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		position = event.position
	elif event is InputEventScreenTouch and event.pressed:
		position = event.position
	else:
		return

	var size := get_rect().size
	var lane := clampi(int(floor(position.x / maxf(1.0, size.x / 4.0))), 0, 3)
	var pixels_per_second := size.y / 12.0
	var requested_time := current_time + (size.y * 0.5 - position.y) / maxf(1.0, pixels_per_second)
	var snap_interval := 30.0 / clampf(bpm, 60.0, 240.0)
	requested_time = roundf(requested_time / snap_interval) * snap_interval
	if requested_time < 0.0 or requested_time >= song_duration:
		return
	note_requested.emit(lane, requested_time)
	accept_event()
