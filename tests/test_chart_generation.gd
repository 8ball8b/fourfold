extends SceneTree

const SessionScript = preload("res://scripts/session.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var session := SessionScript.new()
	root.add_child(session)
	await process_frame

	session.generate_beat_grid(90.0, 120.0, 123456)
	var first_chart: Array[Dictionary] = session.selected_chart.duplicate(true)
	if session.randomize_chart_on_play:
		push_error("A fixed seed should disable per-play randomization.")
		quit(1)
		return
	session.generate_beat_grid(90.0, 120.0, 123456)
	if first_chart != session.selected_chart:
		push_error("The same seed did not reproduce the same chart.")
		quit(1)
		return
	session.generate_beat_grid(90.0, 120.0, 654321)
	if first_chart == session.selected_chart:
		push_error("Different seeds produced the same chart.")
		quit(1)
		return

	session.generate_beat_grid(90.0, 120.0)
	var random_seed := int(session.chart_seed)
	var random_chart: Array[Dictionary] = session.selected_chart.duplicate(true)
	if random_seed <= 0 or random_chart.is_empty() or not session.randomize_chart_on_play:
		push_error("Random generation did not return a seed and chart.")
		quit(1)
		return
	for note in random_chart:
		if float(note["time"]) < 0.0 or int(note["lane"]) < 0 or int(note["lane"]) > 3:
			push_error("Generated chart contains an invalid note.")
			quit(1)
			return
	var test_chart_path := "user://seed_roundtrip_test_%d.json" % OS.get_process_id()
	var test_file := FileAccess.open(test_chart_path, FileAccess.WRITE)
	if test_file == null:
		push_error("Could not create seed round-trip test chart.")
		quit(1)
		return
	var chart_json := JSON.stringify({"seed": 123456, "notes": first_chart})
	test_file.store_string(chart_json)
	test_file.flush()
	test_file.close()
	if FileAccess.get_file_as_string(test_chart_path) != chart_json:
		push_error("Chart JSON could not be written exactly.")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_chart_path))
		quit(1)
		return
	var import_succeeded: bool = session.set_chart_json(test_chart_path)
	if not import_succeeded or session.chart_seed != 123456:
		push_error("Importing an exported chart did not preserve its seed.")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_chart_path))
		quit(1)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_chart_path))
	print("Chart generation seed tests passed.")
	quit(0)
