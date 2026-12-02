extends SceneTree

const CommunityApiScript = preload("res://scripts/community_api.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var api := CommunityApiScript.new()
	root.add_child(api)
	await process_frame
	api.base_url = "https://example.supabase.co"
	api.publishable_key = "sb_publishable_test"
	if not api.is_configured():
		push_error("A publishable Supabase key was not accepted.")
		quit(1)
		return
	api.publishable_key = "sb_secret_test"
	if api.is_configured():
		push_error("A Supabase secret key was accepted by the client config.")
		quit(1)
		return

	var valid_chart := JSON.stringify({
		"title": "Test chart",
		"artist": "Test artist",
		"notes": [
			{"time": 0.5, "lane": 0, "type": "tap"},
			{"time": 1.0, "lane": 3, "type": "hold", "duration": 1.25}
		]
	})
	var valid_result: Dictionary = api.validate_chart_json(valid_chart)
	if not valid_result.ok or int(valid_result.note_count) != 2:
		push_error("A valid tap-and-hold chart was rejected.")
		quit(1)
		return

	var invalid_lane := api.validate_chart_json(JSON.stringify({
		"notes": [{"time": 0.5, "lane": 4, "type": "tap"}]
	}))
	if invalid_lane.ok:
		push_error("A chart with an out-of-range lane was accepted.")
		quit(1)
		return

	var invalid_hold := api.validate_chart_json(JSON.stringify({
		"notes": [{"time": 0.5, "lane": 1, "type": "hold", "duration": 121.0}]
	}))
	if invalid_hold.ok:
		push_error("A chart with an excessive hold duration was accepted.")
		quit(1)
		return

	var safe_path := api._encode_chart_path("11111111-2222-3333-4444-555555555555/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.json")
	if safe_path.is_empty():
		push_error("A valid chart object path was rejected.")
		quit(1)
		return
	if not api._encode_chart_path("../private.json").is_empty():
		push_error("A malformed object path was accepted.")
		quit(1)
		return
	api.queue_free()
	print("Community chart validation tests passed.")
	quit(0)
