extends SceneTree

const CommunityScene = preload("res://scenes/community.tscn")
const CommunityApiScript = preload("res://scripts/community_api.gd")
const SessionScript = preload("res://scripts/session.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var api := root.get_node_or_null("CommunityApi")
	var session := root.get_node_or_null("Session")
	var created_api := false
	var created_session := false
	if session == null:
		session = SessionScript.new()
		session.name = "Session"
		root.add_child(session)
		created_session = true
	if api == null:
		api = CommunityApiScript.new()
		api.name = "CommunityApi"
		root.add_child(api)
		created_api = true
	var page := CommunityScene.instantiate()
	root.add_child(page)
	await process_frame
	if not page.is_inside_tree():
		push_error("Community page did not enter the scene tree.")
		quit(1)
		return
	page.queue_free()
	if created_api:
		api.queue_free()
	if created_session:
		session.queue_free()
	print("Community scene smoke test passed.")
	quit(0)
