extends Node

signal auth_changed

const Config = preload("res://scripts/community_config.gd")
const CHART_BUCKET := "community-charts"
const MAX_CHART_BYTES := 2 * 1024 * 1024
const MAX_NOTE_COUNT := 10000

var base_url := ""
var publishable_key := ""
var access_token := ""
var refresh_token := ""
var user_id := ""
var user_email := ""


func _ready() -> void:
	base_url = Config.SUPABASE_URL.strip_edges().trim_suffix("/")
	publishable_key = Config.SUPABASE_PUBLISHABLE_KEY.strip_edges()


func is_configured() -> bool:
	return base_url.begins_with("https://") and publishable_key.begins_with("sb_publishable_")


func is_signed_in() -> bool:
	return not access_token.is_empty() and not user_id.is_empty()


func sign_up(email: String, password: String) -> Dictionary:
	var clean_email := email.strip_edges()
	if not is_configured():
		return _failure("Community service is not configured.")
	if not clean_email.contains("@") or clean_email.contains(" "):
		return _failure("Enter a valid email address.")
	if password.length() < 8:
		return _failure("Password must be at least 8 characters.")

	var result: Dictionary = await _request(
		HTTPClient.METHOD_POST,
		"/auth/v1/signup",
		{"email": clean_email, "password": password},
		"application/json",
		false
	)
	if not result.ok:
		return result
	_apply_session(result.data)
	result["needs_confirmation"] = not is_signed_in()
	return result


func sign_in(email: String, password: String) -> Dictionary:
	var clean_email := email.strip_edges()
	if not is_configured():
		return _failure("Community service is not configured.")
	if not clean_email.contains("@") or password.is_empty():
		return _failure("Enter your email and password.")

	var result: Dictionary = await _request(
		HTTPClient.METHOD_POST,
		"/auth/v1/token?grant_type=password",
		{"email": clean_email, "password": password},
		"application/json",
		false
	)
	if not result.ok:
		return result
	_apply_session(result.data)
	if not is_signed_in():
		return _failure("Sign-in succeeded without a session. Check your email confirmation settings.")
	return result


func sign_out() -> Dictionary:
	if not access_token.is_empty():
		await _request(HTTPClient.METHOD_POST, "/auth/v1/logout", null, "application/json")
	_clear_session()
	return {"ok": true}


func list_levels() -> Dictionary:
	if not is_configured():
		return _failure("Community service is not configured.")
	var endpoint := (
		"/rest/v1/community_levels?select=id,title,artist,creator_name,chart_path,note_count,bpm,created_at"
		+ "&status=eq.published&order=created_at.desc&limit=50"
	)
	return await _request(HTTPClient.METHOD_GET, endpoint)


func upload_chart(title: String, creator_name: String, chart_json: String) -> Dictionary:
	if not is_configured():
		return _failure("Community service is not configured.")
	if not is_signed_in():
		return _failure("Sign in before publishing a chart.")

	var clean_title := title.strip_edges()
	var clean_creator := creator_name.strip_edges()
	if clean_title.is_empty() or clean_title.length() > 80:
		return _failure("Level title must be between 1 and 80 characters.")
	if clean_creator.is_empty() or clean_creator.length() > 40:
		return _failure("Creator name must be between 1 and 40 characters.")

	var validation := validate_chart_json(chart_json)
	if not validation.ok:
		return validation
	var chart: Dictionary = validation.data
	var chart_path := user_id + "/" + _random_hex_id() + ".json"
	var encoded_path := user_id.uri_encode() + "/" + chart_path.get_file().uri_encode()
	var upload_result: Dictionary = await _request(
		HTTPClient.METHOD_POST,
		"/storage/v1/object/" + CHART_BUCKET + "/" + encoded_path,
		chart_json.to_utf8_buffer(),
		"application/json",
		true,
		PackedStringArray(["x-upsert: false"])
	)
	if not upload_result.ok:
		return upload_result

	var artist := str(chart.get("artist", "")).strip_edges().substr(0, 100)
	var bpm_value: Variant = chart.get("bpm", null)
	var bpm: Variant = null
	if (
		(typeof(bpm_value) == TYPE_FLOAT or typeof(bpm_value) == TYPE_INT)
		and is_finite(float(bpm_value))
		and float(bpm_value) >= 1.0
		and float(bpm_value) <= 400.0
	):
		bpm = float(bpm_value)
	var row := {
		"title": clean_title,
		"artist": artist,
		"creator_name": clean_creator,
		"chart_path": chart_path,
		"note_count": validation.note_count
	}
	if bpm != null:
		row["bpm"] = bpm
	var insert_result: Dictionary = await _request(
		HTTPClient.METHOD_POST,
		"/rest/v1/community_levels",
		row,
		"application/json",
		true,
		PackedStringArray(["Prefer: return=minimal"])
	)
	if not insert_result.ok:
		var cleanup_result: Dictionary = await _request(
			HTTPClient.METHOD_DELETE,
			"/storage/v1/object/" + CHART_BUCKET,
			{"prefixes": [chart_path]}
		)
		if not cleanup_result.ok:
			insert_result["error"] = str(insert_result.get("error", "Chart metadata could not be saved.")) + " The private uploaded file may need moderator cleanup."
		return insert_result
	return {"ok": true, "data": {"title": clean_title, "note_count": validation.note_count}}


func download_chart(level: Dictionary) -> Dictionary:
	if not is_configured():
		return _failure("Community service is not configured.")
	var chart_path := str(level.get("chart_path", ""))
	var encoded_path := _encode_chart_path(chart_path)
	if encoded_path.is_empty():
		return _failure("This level has an invalid chart path.")
	var result: Dictionary = await _request(
		HTTPClient.METHOD_GET,
		"/storage/v1/object/" + CHART_BUCKET + "/" + encoded_path
	)
	if not result.ok:
		return result
	if result.body.size() > MAX_CHART_BYTES:
		return _failure("Downloaded chart exceeds the 2 MB limit.")
	var response_bytes: PackedByteArray = result.body
	var text: String = response_bytes.get_string_from_utf8()
	var validation := validate_chart_json(text)
	if not validation.ok:
		return _failure("The server returned an invalid chart: " + validation.error)
	result["chart_json"] = text
	return result


func validate_chart_json(chart_json: String) -> Dictionary:
	var bytes := chart_json.to_utf8_buffer()
	if bytes.is_empty() or bytes.size() > MAX_CHART_BYTES:
		return _failure("Chart must be between 1 byte and 2 MB.")
	var parsed: Variant = JSON.parse_string(chart_json)
	if typeof(parsed) != TYPE_DICTIONARY:
		return _failure("Chart must be a JSON object.")
	var chart: Dictionary = parsed
	var notes: Variant = chart.get("notes", null)
	if typeof(notes) != TYPE_ARRAY or notes.is_empty():
		return _failure("Chart must contain at least one note.")
	if notes.size() > MAX_NOTE_COUNT:
		return _failure("Charts are limited to 10,000 notes.")
	for note_variant in notes:
		if typeof(note_variant) != TYPE_DICTIONARY:
			return _failure("Each note must be a JSON object.")
		var note: Dictionary = note_variant
		var time_value: Variant = note.get("time", null)
		var lane_value: Variant = note.get("lane", null)
		if (typeof(time_value) != TYPE_INT and typeof(time_value) != TYPE_FLOAT):
			return _failure("Each note needs a numeric time.")
		if (typeof(lane_value) != TYPE_INT and typeof(lane_value) != TYPE_FLOAT):
			return _failure("Each note needs a lane from 0 to 3.")
		var note_time := float(time_value)
		var lane_number := float(lane_value)
		if not is_finite(note_time) or note_time < 0.0:
			return _failure("Note times must be finite and non-negative.")
		if not is_finite(lane_number) or lane_number != floorf(lane_number) or lane_number < 0.0 or lane_number > 3.0:
			return _failure("Each note needs a whole-number lane from 0 to 3.")
		var note_type := str(note.get("type", "tap"))
		if note_type != "tap" and note_type != "hold":
			return _failure("Note type must be tap or hold.")
		if note_type == "hold":
			var duration_value: Variant = note.get("duration", null)
			if typeof(duration_value) != TYPE_INT and typeof(duration_value) != TYPE_FLOAT:
				return _failure("Hold notes need a numeric duration.")
			var duration := float(duration_value)
			if not is_finite(duration) or duration <= 0.0 or duration > 120.0:
				return _failure("Hold durations must be greater than 0 and no more than 120 seconds.")
	return {"ok": true, "data": chart, "note_count": notes.size()}


func _request(
	method: HTTPClient.Method,
	endpoint: String,
	body: Variant = null,
	content_type: String = "application/json",
	include_auth: bool = true,
	extra_headers: PackedStringArray = PackedStringArray()
) -> Dictionary:
	var result: Dictionary = await _request_raw(method, endpoint, body, content_type, include_auth, extra_headers)
	if int(result.get("status", 0)) == 401 and include_auth and not refresh_token.is_empty() and not endpoint.begins_with("/auth/v1/"):
		var refreshed: Dictionary = await _refresh_session()
		if refreshed.ok:
			return await _request_raw(method, endpoint, body, content_type, include_auth, extra_headers)
	return result


func _request_raw(
	method: HTTPClient.Method,
	endpoint: String,
	body: Variant,
	content_type: String,
	include_auth: bool,
	extra_headers: PackedStringArray
) -> Dictionary:
	if not is_configured():
		return _failure("Community service is not configured.")
	var request_headers := PackedStringArray(["apikey: " + publishable_key, "Accept: application/json"])
	if include_auth and not access_token.is_empty():
		request_headers.append("Authorization: Bearer " + access_token)
	if body != null:
		request_headers.append("Content-Type: " + content_type)
	for header in extra_headers:
		request_headers.append(header)

	var request_body := ""
	match typeof(body):
		TYPE_DICTIONARY, TYPE_ARRAY:
			request_body = JSON.stringify(body)
		TYPE_STRING:
			request_body = str(body)
		TYPE_PACKED_BYTE_ARRAY:
			request_body = body.get_string_from_utf8()

	var http := HTTPRequest.new()
	http.timeout = 30.0
	http.body_size_limit = MAX_CHART_BYTES
	add_child(http)
	var request_error := http.request(base_url + endpoint, request_headers, method, request_body)
	if request_error != OK:
		http.queue_free()
		return _failure("Could not start request: " + error_string(request_error))

	var response: Array = await http.request_completed
	http.queue_free()
	var request_result := int(response[0])
	var status := int(response[1])
	var response_body: PackedByteArray = response[3]
	var response_text := response_body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(response_text) if not response_text.is_empty() else null
	if request_result != HTTPRequest.RESULT_SUCCESS:
		return _failure("Network request failed: " + str(request_result), status)
	if status < 200 or status >= 300:
		return _failure(_response_error(parsed, response_text), status)
	return {"ok": true, "status": status, "data": parsed, "body": response_body}


func _refresh_session() -> Dictionary:
	var result: Dictionary = await _request_raw(
		HTTPClient.METHOD_POST,
		"/auth/v1/token?grant_type=refresh_token",
		{"refresh_token": refresh_token},
		"application/json",
		false,
		PackedStringArray()
	)
	if result.ok:
		_apply_session(result.data)
	else:
		_clear_session()
	return result


func _apply_session(data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var session: Dictionary = data
	var token_data: Dictionary = session
	if typeof(session.get("session", null)) == TYPE_DICTIONARY:
		token_data = session.session
	access_token = str(token_data.get("access_token", ""))
	refresh_token = str(token_data.get("refresh_token", ""))
	var user: Variant = session.get("user", session)
	if typeof(user) == TYPE_DICTIONARY:
		user_id = str(user.get("id", ""))
		user_email = str(user.get("email", ""))
	auth_changed.emit()


func _clear_session() -> void:
	access_token = ""
	refresh_token = ""
	user_id = ""
	user_email = ""
	auth_changed.emit()


func _encode_chart_path(path: String) -> String:
	var segments := path.split("/", false)
	if segments.size() != 2 or segments[0].length() != 36:
		return ""
	if not _contains_only(segments[0], "0123456789abcdefABCDEF-"):
		return ""
	var file_name := segments[1]
	if file_name.length() != 37 or not file_name.ends_with(".json"):
		return ""
	if not _contains_only(file_name.trim_suffix(".json"), "0123456789abcdef"):
		return ""
	return segments[0].uri_encode() + "/" + file_name.uri_encode()


func _contains_only(value: String, allowed: String) -> bool:
	if value.is_empty():
		return false
	for character in value:
		if allowed.find(character) == -1:
			return false
	return true


func _random_hex_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


func _response_error(data: Variant, fallback: String) -> String:
	if typeof(data) == TYPE_DICTIONARY:
		var message := str(data.get("msg", data.get("message", data.get("error_description", data.get("error", "")))))
		if not message.is_empty():
			return message
	if not fallback.is_empty():
		return fallback.substr(0, 240)
	return "The community service returned an error."


func _failure(message: String, status: int = 0) -> Dictionary:
	return {"ok": false, "status": status, "error": message}
