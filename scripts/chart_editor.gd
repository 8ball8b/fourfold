extends Control

const Palette = preload("res://scripts/palette.gd")
const TIMELINE_SCRIPT := preload("res://scripts/chart_timeline.gd")
const UIBackdrop = preload("res://scripts/ui_backdrop.gd")

var edited_chart: Array[Dictionary] = []
var undo_stack: Array = []
var mode := "tap"
var duration := 0.0
var current_time := 0.0
var preview: AudioStreamPlayer
var timeline: Control
var seek_slider: HSlider
var time_label: Label
var status_label: Label
var preview_button: Button
var hold_duration: SpinBox
var bpm_spin: SpinBox
var mode_buttons: Dictionary = {}
var save_dialog: FileDialog
var android_picker: Variant


func _ready() -> void:
	if Session.selected_stream == null:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		return
	duration = maxf(Session.selected_stream.get_length(), 1.0)
	edited_chart = Session.selected_chart.duplicate(true)
	_build_ui()
	preview = AudioStreamPlayer.new()
	preview.stream = Session.selected_stream
	preview.finished.connect(_on_preview_finished)
	add_child(preview)
	if OS.has_feature("android") and Engine.has_singleton("FourfoldFilePicker"):
		android_picker = Engine.get_singleton("FourfoldFilePicker")
		android_picker.chart_saved.connect(_on_android_chart_saved)
		android_picker.file_picker_error.connect(_on_android_picker_error)
	set_process(true)
	_refresh_timeline()


func _build_ui() -> void:
	UIBackdrop.add_to(self)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var back_button := _make_button("MENU")
	back_button.custom_minimum_size.x = 100
	back_button.pressed.connect(_go_back)
	header.add_child(back_button)
	var title := Label.new()
	title.text = "LEVEL MAKER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 25)
	title.add_theme_color_override("font_color", Palette.LAVENDER)
	header.add_child(title)

	var song_label := Label.new()
	song_label.text = Session.selected_song_name
	song_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	song_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(song_label)

	var transport := HBoxContainer.new()
	column.add_child(transport)
	preview_button = _make_button("PREVIEW")
	preview_button.custom_minimum_size.x = 130
	preview_button.pressed.connect(_toggle_preview)
	transport.add_child(preview_button)
	time_label = Label.new()
	time_label.custom_minimum_size.x = 120
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	transport.add_child(time_label)
	seek_slider = HSlider.new()
	seek_slider.min_value = 0.0
	seek_slider.max_value = duration
	seek_slider.step = 0.01
	seek_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seek_slider.value_changed.connect(_on_seek_changed)
	transport.add_child(seek_slider)

	timeline = TIMELINE_SCRIPT.new()
	timeline.size_flags_vertical = Control.SIZE_EXPAND_FILL
	timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timeline.custom_minimum_size = Vector2(0, 360)
	timeline.mouse_filter = Control.MOUSE_FILTER_STOP
	timeline.note_requested.connect(_on_timeline_note_requested)
	column.add_child(timeline)

	status_label = Label.new()
	status_label.text = "Tap a lane/time to place notes. Timeline snaps to half-beats."
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	column.add_child(mode_row)
	for option in ["tap", "hold", "erase"]:
		var button := _make_button(option.to_upper())
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_set_mode.bind(option))
		mode_buttons[option] = button
		mode_row.add_child(button)
	_set_mode("tap")

	var options_row := HBoxContainer.new()
	options_row.add_theme_constant_override("separation", 8)
	column.add_child(options_row)
	var hold_label := Label.new()
	hold_label.text = "Hold length (s)"
	options_row.add_child(hold_label)
	hold_duration = SpinBox.new()
	hold_duration.min_value = 0.125
	hold_duration.max_value = 8.0
	hold_duration.step = 0.125
	hold_duration.value = 1.0
	hold_duration.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options_row.add_child(hold_duration)
	var bpm_label := Label.new()
	bpm_label.text = "Snap BPM"
	options_row.add_child(bpm_label)
	bpm_spin = SpinBox.new()
	bpm_spin.min_value = 60
	bpm_spin.max_value = 240
	bpm_spin.value = 120
	bpm_spin.value_changed.connect(_refresh_timeline)
	bpm_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options_row.add_child(bpm_spin)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	var undo_button := _make_button("UNDO")
	undo_button.pressed.connect(_undo)
	actions.add_child(undo_button)
	var test_button := _make_button("TEST PLAY")
	test_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test_button.pressed.connect(_test_play)
	actions.add_child(test_button)
	var save_button := _make_button("SAVE JSON")
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_save_chart)
	actions.add_child(save_button)

	save_dialog = FileDialog.new()
	save_dialog.access = FileDialog.ACCESS_FILESYSTEM
	save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	save_dialog.add_filter("*.json", "JSON beatmaps")
	save_dialog.file_selected.connect(_save_chart_to_path)
	add_child(save_dialog)


func _make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 17)
	return button


func _process(_delta: float) -> void:
	if preview == null or not preview.playing:
		return
	current_time = clampf(preview.get_playback_position(), 0.0, duration)
	seek_slider.set_value_no_signal(current_time)
	_update_time_label()
	_refresh_timeline()


func _on_seek_changed(value: float) -> void:
	current_time = value
	if preview != null and preview.playing:
		preview.seek(current_time)
	_update_time_label()
	_refresh_timeline()


func _update_time_label() -> void:
	time_label.text = "%0.2f / %0.2f s" % [current_time, duration]


func _toggle_preview() -> void:
	if preview.playing:
		current_time = preview.get_playback_position()
		preview.stop()
		preview_button.text = "PREVIEW"
	else:
		preview.play(current_time)
		preview_button.text = "PAUSE"
	_update_time_label()
	_refresh_timeline()


func _on_preview_finished() -> void:
	current_time = 0.0
	seek_slider.set_value_no_signal(current_time)
	preview_button.text = "PREVIEW"
	_update_time_label()
	_refresh_timeline()


func _set_mode(value: String) -> void:
	mode = value
	for option in mode_buttons:
		mode_buttons[option].toggle_mode = true
		mode_buttons[option].button_pressed = option == mode
	status_label.text = "Tap a lane/time to place %s notes." % ("hold" if mode == "hold" else "tap" if mode == "tap" else "erase the nearest note")


func _on_timeline_note_requested(lane: int, note_time: float) -> void:
	if mode == "erase":
		var nearest_index := -1
		var nearest_distance := 999.0
		for index in range(edited_chart.size()):
			var note: Dictionary = edited_chart[index]
			var distance := absf(float(note["time"]) - note_time)
			if int(note["lane"]) == lane and distance < nearest_distance:
				nearest_index = index
				nearest_distance = distance
		if nearest_index < 0 or nearest_distance > 60.0 / bpm_spin.value:
			status_label.text = "No note close to the selected lane/time."
			return
		_push_undo()
		edited_chart.remove_at(nearest_index)
		status_label.text = "Note removed. Undo is available."
	else:
		var note_type := "hold" if mode == "hold" else "tap"
		var note_duration := hold_duration.value if note_type == "hold" else 0.0
		if note_type == "hold" and duration - note_time < 0.125:
			status_label.text = "There is not enough song time for a hold at this position."
			return
		var new_end := note_time + note_duration
		for existing in edited_chart:
			if int(existing["lane"]) != lane:
				continue
			var existing_time := float(existing["time"])
			var existing_end := existing_time + float(existing.get("duration", 0.0))
			if note_time < existing_end + 0.127 and existing_time < new_end + 0.127:
				status_label.text = "That lane is occupied too close to another note."
				return
		_push_undo()
		edited_chart.append({"time": note_time, "lane": lane, "type": note_type, "duration": note_duration})
		edited_chart.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] < b["time"])
		status_label.text = "%s added at %.2f s in lane %d." % [note_type.capitalize(), note_time, lane + 1]
	Session.selected_chart = edited_chart.duplicate(true)
	_refresh_timeline()


func _push_undo() -> void:
	undo_stack.append(edited_chart.duplicate(true))
	if undo_stack.size() > 32:
		undo_stack.pop_front()


func _undo() -> void:
	if undo_stack.is_empty():
		status_label.text = "Nothing to undo."
		return
	edited_chart = undo_stack.pop_back()
	Session.selected_chart = edited_chart.duplicate(true)
	status_label.text = "Last chart edit undone."
	_refresh_timeline()


func _refresh_timeline(_value: float = 0.0) -> void:
	if timeline == null:
		return
	timeline.notes = edited_chart
	timeline.current_time = current_time
	timeline.song_duration = duration
	timeline.bpm = bpm_spin.value if bpm_spin != null else 120.0
	timeline.queue_redraw()


func _go_back() -> void:
	if preview != null:
		preview.stop()
	Session.selected_chart = edited_chart.duplicate(true)
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _test_play() -> void:
	if edited_chart.is_empty():
		status_label.text = "Add at least one note before test play."
		return
	Session.selected_chart = edited_chart.duplicate(true)
	if preview != null:
		preview.stop()
	get_tree().change_scene_to_file("res://scenes/gameplay.tscn")


func _save_chart() -> void:
	if edited_chart.is_empty():
		status_label.text = "Add at least one note before saving."
		return
	var json_text := JSON.stringify({"seed": Session.chart_seed, "notes": edited_chart}, "\t")
	var file_name := Session.selected_song_name.validate_filename()
	if file_name.is_empty():
		file_name = "fourfold_chart"
	if OS.has_feature("android"):
		if android_picker == null:
			status_label.text = "Android save picker is unavailable. Reinstall the updated APK."
			return
		android_picker.saveChartFile(json_text, file_name + ".json")
		status_label.text = "Choose where to save the chart JSON."
	else:
		save_dialog.current_file = file_name + ".json"
		save_dialog.popup_centered_ratio(0.85)


func _save_chart_to_path(path: String) -> void:
	var output_path := path if path.get_extension().to_lower() == "json" else path + ".json"
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	if file == null:
		status_label.text = "Could not save chart: " + error_string(FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify({"seed": Session.chart_seed, "notes": edited_chart}, "\t"))
	file.flush()
	if file.get_error() != OK:
		status_label.text = "Chart write failed: " + error_string(file.get_error())
		file.close()
		return
	file.close()
	status_label.text = "Chart saved: " + output_path


func _on_android_chart_saved(display_name: String) -> void:
	status_label.text = "Chart exported: " + display_name


func _on_android_picker_error(kind: String, message: String) -> void:
	status_label.text = "Could not save %s: %s" % [kind, message]
