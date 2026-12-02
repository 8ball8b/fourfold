extends Control

const Palette = preload("res://scripts/palette.gd")

var retry_rect := Rect2()
var menu_rect := Rect2()


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND)
	draw_rect(Rect2(size.x * 0.08, size.y * 0.09, size.x * 0.84, size.y * 0.68), Palette.SURFACE)
	draw_rect(Rect2(size.x * 0.08, size.y * 0.09, size.x * 0.84, 3), Palette.PURPLE)
	var font := ThemeDB.fallback_font
	var result: Dictionary = Session.result_data
	draw_string(font, Vector2(0, size.y * 0.13), "RESULTS", HORIZONTAL_ALIGNMENT_CENTER, size.x, 42, Palette.LAVENDER)
	draw_string(font, Vector2(0, size.y * 0.19), str(result.get("song", "")), HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, Palette.TEXT)
	if int(result.get("seed", 0)) > 0:
		draw_string(font, Vector2(0, size.y * 0.235), "CHART SEED  %d" % int(result["seed"]), HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, Palette.TEXT_MUTED)
	draw_string(font, Vector2(0, size.y * 0.29), "%07d" % int(result.get("score", 0)), HORIZONTAL_ALIGNMENT_CENTER, size.x, 38, Palette.TEXT)
	draw_string(font, Vector2(0, size.y * 0.34), "ACCURACY  %.2f%%" % float(result.get("accuracy", 0.0)), HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Palette.TEXT_MUTED)
	draw_string(font, Vector2(0, size.y * 0.42), "GRADE  %s     MAX COMBO  %d" % [str(result.get("grade", "D")), int(result.get("max_combo", 0))], HORIZONTAL_ALIGNMENT_CENTER, size.x, 23, Palette.MAX)
	var counts: Dictionary = result.get("judgments", {})
	var labels := ["MAX", "300", "200", "100", "50", "MISS"]
	for index in range(labels.size()):
		var y := size.y * 0.50 + index * 36.0
		var color := Palette.MAX if labels[index] == "MAX" else Palette.DANGER if labels[index] == "MISS" else Palette.TEXT
		draw_string(font, Vector2(size.x * 0.27, y), labels[index], HORIZONTAL_ALIGNMENT_LEFT, 160, 20, color)
		draw_string(font, Vector2(size.x * 0.63, y), str(counts.get(labels[index], 0)), HORIZONTAL_ALIGNMENT_RIGHT, 80, 20, Palette.TEXT_MUTED)
	retry_rect = Rect2(size.x * 0.13, size.y * 0.80, size.x * 0.34, 64)
	menu_rect = Rect2(size.x * 0.53, size.y * 0.80, size.x * 0.34, 64)
	draw_rect(retry_rect, Palette.PURPLE)
	draw_rect(menu_rect, Palette.SURFACE_HIGHLIGHT)
	draw_string(font, Vector2(retry_rect.position.x, retry_rect.position.y + 40), "RETRY", HORIZONTAL_ALIGNMENT_CENTER, retry_rect.size.x, 21, Palette.TEXT)
	draw_string(font, Vector2(menu_rect.position.x, menu_rect.position.y + 40), "MENU", HORIZONTAL_ALIGNMENT_CENTER, menu_rect.size.x, 21, Palette.TEXT)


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
