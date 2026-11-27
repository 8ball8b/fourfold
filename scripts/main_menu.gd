extends Control

var status_label: Label
var speed_value: Label
var offset_value: Label
var audio_picker: FileDialog
var chart_picker: FileDialog
var bpm_picker: AcceptDialog
var bpm_spin: SpinBox
var seed_input: LineEdit
var android_picker: Variant


func _ready() -> void:
	if OS.has_feature("android"):
		if Engine.has_singleton("FourfoldFilePicker"):
			android_picker = Engine.get_singleton("FourfoldFilePicker")
			android_picker.file_selected.connect(_on_android_file_selected)
			android_picker.file_picker_error.connect(_on_android_picker_error)
	_build_ui()


func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(560, 0)
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)

	var title := Label.new()
	title.text = "FOURFOLD"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", Color(0.38, 0.9, 1.0))
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Four-lane rhythm"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 20)
	column.add_child(subtitle)

	status_label = Label.new()
	status_label.text = Session.selected_song_name
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)

	_add_slider_row(column, 300.0, 1200.0, Session.scroll_speed, _on_speed_changed, true)
	_add_slider_row(column, -250.0, 250.0, Session.audio_offset_ms, _on_offset_changed, false)

	var import_button := _make_button("Import Song (.mp3 / .ogg / .wav)")
	import_button.pressed.connect(_open_audio_picker)
	column.add_child(import_button)

	var chart_button := _make_button("Import JSON Chart")
	chart_button.pressed.connect(_open_chart_picker)
	column.add_child(chart_button)

	var auto_button := _make_button("Generate Seeded Random Chart")
	auto_button.pressed.connect(_generate_chart)
	column.add_child(auto_button)

	var editor_button := _make_button("LEVEL MAKER / EDIT CHART")
	editor_button.pressed.connect(_open_level_maker)
	column.add_child(editor_button)

	var play_button := _make_button("PLAY DEMO / SELECTED SONG")
	play_button.add_theme_color_override("font_color", Color(0.38, 0.9, 1.0))
	play_button.pressed.connect(_start_game)
	column.add_child(play_button)

	var hint := Label.new()
	hint.text = "Hold notes: press the head, hold through the body, release at the tail."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 15)
	column.add_child(hint)

	audio_picker = FileDialog.new()
	audio_picker.access = FileDialog.ACCESS_FILESYSTEM
	audio_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	audio_picker.add_filter("*.mp3, *.ogg, *.wav", "Audio files")
	audio_picker.file_selected.connect(_on_audio_selected)
	add_child(audio_picker)

	chart_picker = FileDialog.new()
	chart_picker.access = FileDialog.ACCESS_FILESYSTEM
	chart_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chart_picker.add_filter("*.json", "JSON beatmaps")
	chart_picker.file_selected.connect(_on_chart_selected)
	add_child(chart_picker)

	bpm_picker = AcceptDialog.new()
	bpm_picker.title = "Generate seeded random chart"
	var bpm_column := VBoxContainer.new()
	bpm_picker.add_child(bpm_column)
	var bpm_label := Label.new()
	bpm_label.text = "Tempo (BPM)"
	bpm_column.add_child(bpm_label)
	bpm_spin = SpinBox.new()
	bpm_spin.min_value = 60
	bpm_spin.max_value = 240
	bpm_spin.value = 120
	bpm_column.add_child(bpm_spin)
	var seed_label := Label.new()
	seed_label.text = "Seed (0 = random, enter the same seed to replay)"
	bpm_column.add_child(seed_label)
	seed_input = LineEdit.new()
	seed_input.text = "0"
	seed_input.placeholder_text = "0"
	seed_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	bpm_column.add_child(seed_input)
	bpm_picker.confirmed.connect(_confirm_generate)
	add_child(bpm_picker)


func _add_slider_row(parent: VBoxContainer, minimum: float, maximum: float, initial: float, callback: Callable, is_speed: bool) -> void:
	var label := Label.new()
	if is_speed:
		speed_value = label
		_update_speed_label(initial)
	else:
		offset_value = label
		_update_offset_label(initial)
	parent.add_child(label)

	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 1.0
	slider.value = initial
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(callback)
	parent.add_child(slider)


func _make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 54)
	button.add_theme_font_size_override("font_size", 19)
	return button


func _on_speed_changed(value: float) -> void:
	Session.scroll_speed = value
	_update_speed_label(value)
	Session.save_settings()


func _on_offset_changed(value: float) -> void:
	Session.audio_offset_ms = value
	_update_offset_label(value)
	Session.save_settings()


func _update_speed_label(value: float) -> void:
	speed_value.text = "Scroll speed: %d px/s" % int(value)


func _update_offset_label(value: float) -> void:
	offset_value.text = "Audio offset: %+d ms" % int(value)


func _open_audio_picker() -> void:
	if OS.has_feature("android"):
		if android_picker == null:
			status_label.text = "Android file picker is unavailable. Reinstall the current APK."
			return
		android_picker.pickAudioFile()
		return
	audio_picker.popup_centered_ratio(0.9)


func _open_chart_picker() -> void:
	if OS.has_feature("android"):
		if android_picker == null:
			status_label.text = "Android file picker is unavailable. Reinstall the current APK."
			return
		android_picker.pickChartFile()
		return
	chart_picker.popup_centered_ratio(0.9)


func _on_audio_selected(path: String) -> void:
	_load_audio_file(path, path.get_file())


func _load_audio_file(path: String, display_name: String) -> void:
	var extension := display_name.get_extension().to_lower()
	var stream: AudioStream
	if extension == "mp3":
		stream = AudioStreamMP3.load_from_file(path)
	elif extension == "ogg":
		stream = AudioStreamOggVorbis.load_from_file(path)
	elif extension == "wav":
		stream = AudioStreamWAV.load_from_file(path)
	if stream == null:
		status_label.text = "Could not load audio file: " + display_name
		return
	Session.set_song(stream, display_name.get_basename())
	status_label.text = "%s — choose a JSON chart or generate a beat grid." % Session.selected_song_name


func _on_chart_selected(path: String) -> void:
	_load_chart_file(path)


func _load_chart_file(path: String) -> void:
	if Session.set_chart_json(path):
		status_label.text = "%s — custom chart loaded (%d notes)." % [Session.selected_song_name, Session.selected_chart.size()]
	else:
		status_label.text = "Chart could not be loaded. Check its JSON format."


func _on_android_file_selected(kind: String, path: String, display_name: String) -> void:
	if kind == "audio":
		_load_audio_file(path, display_name)
	elif kind == "chart":
		_load_chart_file(path)


func _on_android_picker_error(kind: String, message: String) -> void:
	status_label.text = "Could not import %s: %s" % [kind, message]


func _generate_chart() -> void:
	if Session.selected_stream == null:
		status_label.text = "Import an audio file first."
		return
	bpm_picker.popup_centered()


func _confirm_generate() -> void:
	var duration := Session.selected_stream.get_length()
	if duration <= 0.0:
		status_label.text = "This audio format did not report a duration."
		return
	var requested_seed := 0
	var seed_text := seed_input.text.strip_edges()
	if not seed_text.is_empty():
		if not seed_text.is_valid_int():
			status_label.text = "Seed must be a whole number, or 0 for a random seed."
			return
		requested_seed = seed_text.to_int()
		if requested_seed < 0:
			status_label.text = "Seed must be 0 or a positive integer."
			return
	Session.generate_beat_grid(duration, bpm_spin.value, requested_seed)
	if Session.randomize_chart_on_play:
		status_label.text = "A fresh chart will generate on each play. Current seed: %d." % Session.chart_seed
	else:
		status_label.text = "Chart: %d notes — seed %d. This seed replays the same chart." % [Session.selected_chart.size(), Session.chart_seed]


func _open_level_maker() -> void:
	if Session.selected_stream == null:
		status_label.text = "Choose or import a song before opening the level maker."
		return
	Session.randomize_chart_on_play = false
	get_tree().change_scene_to_file("res://scenes/chart_editor.tscn")


func _start_game() -> void:
	if Session.selected_stream == null:
		status_label.text = "No playable song or chart is loaded."
		return
	if Session.randomize_chart_on_play:
		var duration := Session.selected_stream.get_length()
		if duration <= 0.0:
			status_label.text = "Song duration is unavailable; chart could not be randomized."
			return
		Session.generate_beat_grid(duration, Session.chart_bpm, 0)
	if Session.selected_chart.is_empty():
		status_label.text = "No playable song or chart is loaded."
		return
	get_tree().change_scene_to_file("res://scenes/gameplay.tscn")
