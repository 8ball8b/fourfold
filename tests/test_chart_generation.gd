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

	session.generate_beat_grid(240.0, 120.0, 789456)
	var hold_lengths: Array[float] = []
	for note in session.selected_chart:
		if str(note["type"]) != "hold":
			continue
		var hold_length := float(note["duration"])
		if hold_length < 0.375 or hold_length > 1.0:
			push_error("Generated hold length is outside the intended range.")
			quit(1)
			return
		if not hold_lengths.has(hold_length):
			hold_lengths.append(hold_length)
	if hold_lengths.size() < 3:
		push_error("Generated hold notes do not have enough length variation.")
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

	var community_directory := "user://community_downloads"
	var directory_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(community_directory))
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		push_error("Could not create the community chart test folder.")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_chart_path))
		quit(1)
		return
	var community_chart_path := community_directory + "/session_test_%d.json" % OS.get_process_id()
	var community_file := FileAccess.open(community_chart_path, FileAccess.WRITE)
	if community_file == null:
		push_error("Could not create the downloaded-chart test file.")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_chart_path))
		quit(1)
		return
	community_file.store_string(chart_json)
	community_file.close()
	if not session.set_chart_json(community_chart_path):
		push_error("Downloaded community chart could not be selected.")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_chart_path))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(community_chart_path))
		quit(1)
		return
	session.set_song(session.selected_stream, "Test community song")
	if session.selected_chart.is_empty() or session.selected_chart_path != community_chart_path:
		push_error("Selecting a song cleared the downloaded community chart.")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_chart_path))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(community_chart_path))
		quit(1)
		return
	if not session.set_chart_json(test_chart_path):
		push_error("Local chart could not be selected after the community-chart check.")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_chart_path))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(community_chart_path))
		quit(1)
		return
	session.set_song(session.selected_stream, "Test local chart song")
	if not session.selected_chart.is_empty():
		push_error("Selecting a song should still clear a normal imported chart.")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_chart_path))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(community_chart_path))
		quit(1)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_chart_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(community_chart_path))
	print("Chart generation and chart-source tests passed.")
	quit(0)
