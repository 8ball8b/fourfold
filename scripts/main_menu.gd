extends Control

const Palette = preload("res://scripts/palette.gd")
const UIBackdrop = preload("res://scripts/ui_backdrop.gd")

var song_name_label: Label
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
	UIBackdrop.add_to(self)
	_build_ui()


func _build_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var center := CenterContainer.new()
	center.custom_minimum_size.x = minf(get_viewport_rect().size.x - 32.0, 600.0)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = minf(get_viewport_rect().size.x - 36.0, 600.0)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var eyebrow := _make_label("FOUR-LANE RHYTHM / CUSTOM CHARTS", 13, Palette.PURPLE_BRIGHT)
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(eyebrow)
	var title := _make_label("FOURFOLD", 48, Palette.LAVENDER)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var subtitle := _make_label("SYNC. FLOW. REPEAT.", 16, Palette.TEXT_MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)

	var song_card := _make_card(Palette.SURFACE_RAISED, Palette.BORDER)
	column.add_child(song_card)
	var song_row := HBoxContainer.new()
	song_row.add_theme_constant_override("separation", 16)
	song_card.add_child(song_row)
	var track_number := _make_label("01", 30, Palette.PURPLE_BRIGHT)
	track_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	song_row.add_child(track_number)
	var song_details := VBoxContainer.new()
	song_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	song_details.add_theme_constant_override("separation", 3)
	song_row.add_child(song_details)
	song_details.add_child(_make_label("NOW PLAYING", 12, Palette.TEXT_MUTED))
	song_name_label = _make_label(Session.selected_song_name, 19, Palette.TEXT)
	song_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	song_details.add_child(song_name_label)

	var settings_card := _make_card(Palette.SURFACE, Palette.BORDER)
	column.add_child(settings_card)
	var settings := VBoxContainer.new()
	settings.add_theme_constant_override("separation", 6)
	settings_card.add_child(settings)
	settings.add_child(_make_label("PLAY SETTINGS", 13, Palette.PURPLE_BRIGHT))
	_add_slider_row(settings, 300.0, 1200.0, Session.scroll_speed, _on_speed_changed, true)
	_add_slider_row(settings, -250.0, 250.0, Session.audio_offset_ms, _on_offset_changed, false)

	var import_row := HBoxContainer.new()
	import_row.add_theme_constant_override("separation", 10)
	column.add_child(import_row)
	var import_button := _make_button("IMPORT SONG")
	import_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	import_button.pressed.connect(_open_audio_picker)
	import_row.add_child(import_button)
	var chart_button := _make_button("IMPORT CHART")
	chart_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart_button.pressed.connect(_open_chart_picker)
	import_row.add_child(chart_button)
	var import_hint := _make_label("Audio: MP3 / OGG / WAV     Charts: JSON", 13, Palette.TEXT_MUTED)
	import_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(import_hint)

	var create_row := HBoxContainer.new()
	create_row.add_theme_constant_override("separation", 10)
	column.add_child(create_row)
	var auto_button := _make_button("GENERATE CHART")
	auto_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	auto_button.pressed.connect(_generate_chart)
	create_row.add_child(auto_button)
	var editor_button := _make_button("LEVEL MAKER")
	editor_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor_button.pressed.connect(_open_level_maker)
	create_row.add_child(editor_button)

	var play_button := _make_button("PLAY", true)
	play_button.custom_minimum_size.y = 64
	play_button.add_theme_font_size_override("font_size", 23)
	play_button.pressed.connect(_start_game)
	column.add_child(play_button)

	var community_button := _make_button("COMMUNITY  /  CUSTOM CHARTS")
	community_button.pressed.connect(_open_community)
	column.add_child(community_button)

	status_label = _make_label("Demo chart ready. Choose a song or jump straight in.", 14, Palette.TEXT_MUTED)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)
	var hint := _make_label("Hold notes: press the head, hold through the body, release at the tail.", 12, Palette.TEXT_MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_card(background: Color, border: Color) -> PanelContainer:
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", style)
	return card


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


func _make_button(text: String, accent: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 52)
	button.add_theme_font_size_override("font_size", 16)
	if accent:
		var normal_style := StyleBoxFlat.new()
		normal_style.bg_color = Palette.PURPLE
		normal_style.border_color = Palette.PURPLE_BRIGHT
		normal_style.set_border_width_all(1)
		normal_style.set_corner_radius_all(12)
		button.add_theme_stylebox_override("normal", normal_style)
		var hover_style := StyleBoxFlat.new()
		hover_style.bg_color = Palette.PURPLE_BRIGHT
		hover_style.border_color = Palette.LAVENDER
		hover_style.set_border_width_all(1)
		hover_style.set_corner_radius_all(12)
		button.add_theme_stylebox_override("hover", hover_style)
		button.add_theme_color_override("font_color", Palette.TEXT)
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
	song_name_label.text = Session.selected_song_name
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


func _open_community() -> void:
	get_tree().change_scene_to_file("res://scenes/community.tscn")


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
