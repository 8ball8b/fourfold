extends Control

var retry_rect := Rect2()
var menu_rect := Rect2()


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.045, 0.075))
	var font := ThemeDB.fallback_font
	var result: Dictionary = Session.result_data
	draw_string(font, Vector2(0, size.y * 0.13), "RESULTS", HORIZONTAL_ALIGNMENT_CENTER, size.x, 42, Color(0.38, 0.9, 1.0))
	draw_string(font, Vector2(0, size.y * 0.19), str(result.get("song", "")), HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, Color(0.88, 0.92, 1.0))
	if int(result.get("seed", 0)) > 0:
		draw_string(font, Vector2(0, size.y * 0.235), "CHART SEED  %d" % int(result["seed"]), HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, Color(0.6, 0.78, 0.94))
	draw_string(font, Vector2(0, size.y * 0.29), "%07d" % int(result.get("score", 0)), HORIZONTAL_ALIGNMENT_CENTER, size.x, 38, Color.WHITE)
	draw_string(font, Vector2(0, size.y * 0.34), "ACCURACY  %.2f%%" % float(result.get("accuracy", 0.0)), HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Color(0.74, 0.83, 0.95))
	draw_string(font, Vector2(0, size.y * 0.42), "GRADE  %s     MAX COMBO  %d" % [str(result.get("grade", "D")), int(result.get("max_combo", 0))], HORIZONTAL_ALIGNMENT_CENTER, size.x, 23, Color(1.0, 0.83, 0.25))
	var counts: Dictionary = result.get("judgments", {})
	var labels := ["MAX", "300", "200", "100", "50", "MISS"]
	for index in range(labels.size()):
		var y := size.y * 0.50 + index * 36.0
		var color := Color(1.0, 0.83, 0.25) if labels[index] == "MAX" else Color(0.85, 0.9, 1.0)
		draw_string(font, Vector2(size.x * 0.27, y), labels[index], HORIZONTAL_ALIGNMENT_LEFT, 160, 20, color)
		draw_string(font, Vector2(size.x * 0.63, y), str(counts.get(labels[index], 0)), HORIZONTAL_ALIGNMENT_RIGHT, 80, 20, color)
	retry_rect = Rect2(size.x * 0.13, size.y * 0.80, size.x * 0.34, 64)
	menu_rect = Rect2(size.x * 0.53, size.y * 0.80, size.x * 0.34, 64)
	draw_rect(retry_rect, Color(0.12, 0.4, 0.58))
	draw_rect(menu_rect, Color(0.22, 0.25, 0.34))
	draw_string(font, Vector2(retry_rect.position.x, retry_rect.position.y + 40), "RETRY", HORIZONTAL_ALIGNMENT_CENTER, retry_rect.size.x, 21, Color.WHITE)
	draw_string(font, Vector2(menu_rect.position.x, menu_rect.position.y + 40), "MENU", HORIZONTAL_ALIGNMENT_CENTER, menu_rect.size.x, 21, Color.WHITE)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_handle_touch(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_handle_touch(event.position)


func _handle_touch(position: Vector2) -> void:
	if retry_rect.has_point(position):
		get_tree().change_scene_to_file("res://scenes/gameplay.tscn")
	elif menu_rect.has_point(position):
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
