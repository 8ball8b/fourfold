extends RefCounted

const BACKGROUND = preload("res://assets/menu_background.svg")
const AMBIENT_GLOW = preload("res://assets/ambient_glow.svg")


static func add_to(parent: Control) -> void:
	var backdrop := TextureRect.new()
	backdrop.texture = BACKGROUND
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(backdrop)

	var glow := TextureRect.new()
	glow.texture = AMBIENT_GLOW
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.custom_minimum_size = Vector2(520, 520)
	glow.size = Vector2(520, 520)
	glow.position = Vector2(-190, -130)
	glow.modulate = Color(1, 1, 1, 0.55)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(glow)

	var start := glow.position
	var finish := Vector2(parent.get_viewport_rect().size.x - 330, 260)
	var tween := parent.create_tween().set_loops()
	tween.tween_property(glow, "position", finish, 13.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(glow, "position", start, 13.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
