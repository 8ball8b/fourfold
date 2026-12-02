extends Control

const Palette = preload("res://scripts/palette.gd")
const UIBackdrop = preload("res://scripts/ui_backdrop.gd")
const MAX_CHART_BYTES := 2 * 1024 * 1024
const DOWNLOAD_DIRECTORY := "user://community_downloads"

var backend_status: Label
var auth_status: Label
var upload_status: Label
var email_input: LineEdit
var password_input: LineEdit
var sign_in_button: Button
var sign_up_button: Button
var sign_out_button: Button
var search_input: LineEdit
var level_list: VBoxContainer
var upload_dialog: ConfirmationDialog
var chart_picker: FileDialog
var chart_path_label: Label
var title_input: LineEdit
var creator_input: LineEdit
var selected_chart_path := ""
var android_picker: Variant
var community_api: Variant
var session: Variant
var _levels: Array[Dictionary] = []
var _auth_busy := false
var _refreshing := false


func _ready() -> void:
	if OS.has_feature("android") and Engine.has_singleton("FourfoldFilePicker"):
		android_picker = Engine.get_singleton("FourfoldFilePicker")
		android_picker.file_selected.connect(_on_android_file_selected)
		android_picker.file_picker_error.connect(_on_android_picker_error)
	community_api = get_node_or_null("/root/CommunityApi")
	session = get_node_or_null("/root/Session")
	if community_api == null or session == null:
		push_error("Community or session autoload is missing.")
		return
	community_api.auth_changed.connect(_refresh_auth_state)
	UIBackdrop.add_to(self)
	_build_ui()
	_refresh_auth_state()
	call_deferred("_refresh_levels")


func _build_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var center := CenterContainer.new()
	center.custom_minimum_size.x = minf(get_viewport_rect().size.x - 32.0, 620.0)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	column.add_child(header)
	var back_button := _make_button("BACK")
	back_button.custom_minimum_size.x = 94
	back_button.pressed.connect(_go_back)
	header.add_child(back_button)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	heading.add_child(_make_label("COMMUNITY", 30, Palette.LAVENDER))
	heading.add_child(_make_label("CUSTOM CHART HUB", 12, Palette.TEXT_MUTED))

	var status_card := _make_card(Palette.SURFACE_RAISED, Palette.PURPLE)
	column.add_child(status_card)
	backend_status = _make_label("", 13, Palette.PURPLE_BRIGHT)
	backend_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_card.add_child(backend_status)

	var account_card := _make_card(Palette.SURFACE, Palette.BORDER)
	column.add_child(account_card)
	var account_content := VBoxContainer.new()
	account_content.add_theme_constant_override("separation", 8)
	account_card.add_child(account_content)
	account_content.add_child(_make_label("PLAYER ACCOUNT", 13, Palette.PURPLE_BRIGHT))
	email_input = LineEdit.new()
	email_input.placeholder_text = "Email"
	email_input.clear_button_enabled = true
	account_content.add_child(email_input)
	password_input = LineEdit.new()
	password_input.placeholder_text = "Password (8+ characters)"
	password_input.secret = true
	password_input.clear_button_enabled = true
	account_content.add_child(password_input)
	var auth_buttons := HBoxContainer.new()
	auth_buttons.add_theme_constant_override("separation", 8)
	account_content.add_child(auth_buttons)
	sign_in_button = _make_button("SIGN IN", true)
	sign_in_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sign_in_button.pressed.connect(_sign_in)
	auth_buttons.add_child(sign_in_button)
	sign_up_button = _make_button("CREATE ACCOUNT")
	sign_up_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sign_up_button.pressed.connect(_sign_up)
	auth_buttons.add_child(sign_up_button)
	sign_out_button = _make_button("SIGN OUT")
	sign_out_button.pressed.connect(_sign_out)
	account_content.add_child(sign_out_button)
	auth_status = _make_label("Sign in to submit a chart. Published charts can be browsed without an account.", 12, Palette.TEXT_MUTED)
	auth_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	account_content.add_child(auth_status)

	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override("separation", 8)
	column.add_child(search_row)
	search_input = LineEdit.new()
	search_input.placeholder_text = "Filter the latest community charts"
	search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_input.text_changed.connect(_on_search_changed)
	search_row.add_child(search_input)
	var refresh_button := _make_button("REFRESH")
	refresh_button.custom_minimum_size.x = 104
	refresh_button.pressed.connect(_refresh_levels)
	search_row.add_child(refresh_button)

	level_list = VBoxContainer.new()
	level_list.add_theme_constant_override("separation", 10)
	column.add_child(level_list)

	var upload_button := _make_button("PUBLISH A LEVEL", true)
	upload_button.custom_minimum_size.y = 56
	upload_button.pressed.connect(_open_upload_dialog)
	column.add_child(upload_button)
	upload_status = _make_label("Uploads are reviewed before appearing in the public list. Audio is not uploaded.", 12, Palette.TEXT_MUTED)
	upload_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	upload_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(upload_status)

	_create_upload_dialog()


func _create_upload_dialog() -> void:
	upload_dialog = ConfirmationDialog.new()
	upload_dialog.title = "SUBMIT A COMMUNITY LEVEL"
	upload_dialog.get_ok_button().text = "SUBMIT FOR REVIEW"
	upload_dialog.confirmed.connect(_publish_chart)
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation", 9)
	upload_dialog.add_child(form)
	var notice := _make_label("Chart JSON only, max 2 MB. Audio stays on each player's device.", 13, Palette.PURPLE_BRIGHT)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(notice)
	title_input = LineEdit.new()
	title_input.placeholder_text = "Level title"
	form.add_child(title_input)
	creator_input = LineEdit.new()
	creator_input.placeholder_text = "Creator name"
	form.add_child(creator_input)
	var file_row := HBoxContainer.new()
	file_row.add_theme_constant_override("separation", 8)
	form.add_child(file_row)
	var choose_file_button := _make_button("CHOOSE JSON")
	choose_file_button.custom_minimum_size.x = 140
	choose_file_button.pressed.connect(_open_chart_picker)
	file_row.add_child(choose_file_button)
	chart_path_label = _make_label("No chart selected", 12, Palette.TEXT_MUTED)
	chart_path_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart_path_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chart_path_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	file_row.add_child(chart_path_label)
	add_child(upload_dialog)

	chart_picker = FileDialog.new()
	chart_picker.access = FileDialog.ACCESS_FILESYSTEM
	chart_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chart_picker.add_filter("*.json", "JSON beatmaps")
	chart_picker.file_selected.connect(_on_chart_selected)
	add_child(chart_picker)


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
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", style)
	return card


func _make_button(text: String, accent: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	button.add_theme_font_size_override("font_size", 14)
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


func _refresh_auth_state() -> void:
	var configured: bool = community_api.is_configured()
	email_input.editable = configured and not _auth_busy and not community_api.is_signed_in()
	password_input.editable = configured and not _auth_busy and not community_api.is_signed_in()
	sign_in_button.disabled = not configured or _auth_busy or community_api.is_signed_in()
	sign_up_button.disabled = not configured or _auth_busy or community_api.is_signed_in()
	sign_out_button.visible = community_api.is_signed_in()
	sign_out_button.disabled = _auth_busy
	if not configured:
		backend_status.text = "Not connected. Configure the Supabase URL and publishable key in scripts/community_config.gd."
		auth_status.text = "Community browsing and uploads need a configured online service."
	elif community_api.is_signed_in():
		backend_status.text = "Community service configured. Published charts are visible below."
		auth_status.text = "Signed in as " + community_api.user_email
	else:
		backend_status.text = "Community service configured. Sign in to publish; browse published charts without an account."
		auth_status.text = "Sign in to submit a chart. Published charts can be browsed without an account."


func _sign_in() -> void:
	if _auth_busy:
		return
	_auth_busy = true
	_refresh_auth_state()
	var result: Dictionary = await community_api.sign_in(email_input.text, password_input.text)
	_auth_busy = false
	_refresh_auth_state()
	if not result.ok:
		auth_status.text = str(result.get("error", "Could not sign in."))
		return
	password_input.clear()
	auth_status.text = "Signed in as " + community_api.user_email
	_refresh_levels()


func _sign_up() -> void:
	if _auth_busy:
		return
	_auth_busy = true
	_refresh_auth_state()
	var result: Dictionary = await community_api.sign_up(email_input.text, password_input.text)
	_auth_busy = false
	_refresh_auth_state()
	if not result.ok:
		auth_status.text = str(result.get("error", "Could not create account."))
	elif bool(result.get("needs_confirmation", false)):
		auth_status.text = "Account created. Verify your email, then sign in."
	else:
		password_input.clear()
		auth_status.text = "Account created and signed in."
		_refresh_levels()


func _sign_out() -> void:
	if _auth_busy:
		return
	_auth_busy = true
	_refresh_auth_state()
	await community_api.sign_out()
	_auth_busy = false
	_refresh_auth_state()


func _refresh_levels() -> void:
	if _refreshing:
		return
	_refreshing = true
	if not community_api.is_configured():
		_show_empty_state("Configure the Supabase project to load community charts.")
		_refreshing = false
		return
	var result: Dictionary = await community_api.list_levels()
	_refreshing = false
	if not is_inside_tree():
		return
	if not result.ok:
		backend_status.text = "Could not load charts: " + str(result.get("error", "network error"))
		_show_empty_state("Check your connection and Supabase project settings, then refresh.")
		return
	if typeof(result.get("data", null)) != TYPE_ARRAY:
		backend_status.text = "The service returned an unexpected chart list."
		_show_empty_state("No chart list could be displayed.")
		return
	_levels.clear()
	for item in result.data:
		if typeof(item) == TYPE_DICTIONARY:
			_levels.append(item)
	backend_status.text = "Loaded %d published chart(s)." % _levels.size()
	_render_levels()


func _render_levels() -> void:
	for child in level_list.get_children():
		child.queue_free()
	var query := search_input.text.strip_edges().to_lower()
	var visible_count := 0
	for level in _levels:
		var searchable := "%s %s %s" % [
			str(level.get("title", "")),
			str(level.get("artist", "")),
			str(level.get("creator_name", ""))
		]
		if not query.is_empty() and not searchable.to_lower().contains(query):
			continue
		visible_count += 1
		var card := _make_card(Palette.SURFACE, Palette.BORDER)
		level_list.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		var title := _make_label(str(level.get("title", "Untitled")), 16, Palette.TEXT)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		details.add_child(title)
		var artist := str(level.get("artist", ""))
		var creator := str(level.get("creator_name", "Unknown"))
		var note_count := int(level.get("note_count", 0))
		var metadata := "%s • %s • %d notes" % [artist if not artist.is_empty() else "Unknown song", creator, note_count]
		var metadata_label := _make_label(metadata, 11, Palette.TEXT_MUTED)
		metadata_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		details.add_child(metadata_label)
		var download_button := _make_button("DOWNLOAD")
		download_button.custom_minimum_size.x = 112
		download_button.pressed.connect(_download_level.bind(level))
		row.add_child(download_button)
	if visible_count == 0:
		if _levels.is_empty():
			_show_empty_state("No published charts yet. New submissions appear after moderator approval.")
		else:
			_show_empty_state("No published charts match that search.")


func _show_empty_state(message: String) -> void:
	for child in level_list.get_children():
		child.queue_free()
	var card := _make_card(Palette.SURFACE, Palette.BORDER)
	level_list.add_child(card)
	var label := _make_label(message, 13, Palette.TEXT_MUTED)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(label)


func _on_search_changed(_text: String) -> void:
	_render_levels()


func _download_level(level: Dictionary) -> void:
	upload_status.text = "Downloading and validating chart..."
	var result: Dictionary = await community_api.download_chart(level)
	if not result.ok:
		upload_status.text = "Download failed: " + str(result.get("error", "unknown error"))
		return
	var level_id := str(level.get("id", ""))
	if not _is_safe_level_id(level_id):
		upload_status.text = "Download failed: invalid level ID."
		return
	var directory_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOWNLOAD_DIRECTORY))
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		upload_status.text = "Could not create the local chart folder."
		return
	var local_path := DOWNLOAD_DIRECTORY + "/" + level_id + ".json"
	var file := FileAccess.open(local_path, FileAccess.WRITE)
	if file == null:
		upload_status.text = "Could not save chart: " + error_string(FileAccess.get_open_error())
		return
	file.store_buffer(result.body)
	file.close()
	if not session.set_chart_json(local_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(local_path))
		upload_status.text = "Downloaded chart could not be loaded."
		return
	if not session.custom_song_selected:
		upload_status.text = "Chart downloaded and selected. Import its matching song on the main menu, then press Play."
	else:
		upload_status.text = "Chart downloaded and selected. Go back to the main menu and press Play with its matching song."


func _is_safe_level_id(value: String) -> bool:
	if value.length() != 36:
		return false
	for character in value:
		if "0123456789abcdefABCDEF-".find(character) == -1:
			return false
	return true


func _open_upload_dialog() -> void:
	if not community_api.is_configured():
		upload_status.text = "Configure Supabase before publishing."
		return
	if not community_api.is_signed_in():
		upload_status.text = "Sign in before publishing a chart."
		return
	upload_dialog.popup_centered(Vector2i(540, 380))


func _open_chart_picker() -> void:
	if OS.has_feature("android"):
		if android_picker != null:
			android_picker.pickChartFile()
		else:
			upload_status.text = "Android file picker is unavailable in this build."
		return
	chart_picker.popup_centered_ratio(0.9)


func _on_chart_selected(path: String) -> void:
	_set_selected_chart(path, path.get_file())


func _on_android_file_selected(kind: String, path: String, display_name: String) -> void:
	if kind == "chart":
		_set_selected_chart(path, display_name)


func _set_selected_chart(path: String, display_name: String) -> void:
	selected_chart_path = path
	chart_path_label.text = display_name
	chart_path_label.tooltip_text = display_name


func _on_android_picker_error(kind: String, message: String) -> void:
	upload_status.text = "Could not select %s: %s" % [kind, message]


func _publish_chart() -> void:
	if selected_chart_path.is_empty():
		upload_status.text = "Choose a JSON chart first."
		return
	var file := FileAccess.open(selected_chart_path, FileAccess.READ)
	if file == null:
		upload_status.text = "Could not read the selected chart: " + error_string(FileAccess.get_open_error())
		return
	if file.get_length() > MAX_CHART_BYTES:
		file.close()
		upload_status.text = "Charts are limited to 2 MB."
		return
	var chart_json := file.get_as_text()
	file.close()
	upload_status.text = "Validating and submitting chart for review..."
	var result: Dictionary = await community_api.upload_chart(title_input.text, creator_input.text, chart_json)
	if not result.ok:
		upload_status.text = "Upload failed: " + str(result.get("error", "unknown error"))
		return
	upload_status.text = "Submitted for moderator review. It will appear publicly after approval."
	upload_dialog.hide()
	title_input.clear()
	creator_input.clear()
	selected_chart_path = ""
	chart_path_label.text = "No chart selected"


func _go_back() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
