extends Control

const Palette = preload("res://scripts/palette.gd")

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
		draw_rect(lane_rect, Palette.SURFACE if lane % 2 == 0 else Palette.SURFACE_RAISED)
		if lane > 0:
			draw_line(Vector2(lane * lane_width, 0), Vector2(lane * lane_width, size.y), Color(Palette.BORDER, 0.85), 2)

	var first_second := maxi(0, int(floor(current_time - 6.0)))
	var last_second := mini(int(ceil(song_duration)), int(ceil(current_time + 6.0)))
	for second in range(first_second, last_second + 1):
		var y := center_y - (float(second) - current_time) * pixels_per_second
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(Palette.LAVENDER, 0.16), 1)
		draw_string(ThemeDB.fallback_font, Vector2(5, y - 3), str(second) + "s", HORIZONTAL_ALIGNMENT_LEFT, 42, 12, Color(Palette.TEXT_MUTED, 0.9))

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
			draw_rect(Rect2(x + width * 0.28, body_top, width * 0.44, maxf(4.0, absf(tail_y - head_y))), Color(Palette.NOTE_BODY, 0.84))
			draw_rect(Rect2(x, head_y - 8.0, width, 16.0), Palette.NOTE)
			draw_rect(Rect2(x, tail_y - 5.0, width, 10.0), Palette.LAVENDER)
		else:
			draw_rect(Rect2(x, head_y - 8.0, width, 16.0), Palette.NOTE)

	draw_line(Vector2(0, center_y), Vector2(size.x, center_y), Palette.PURPLE_BRIGHT, 3)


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
