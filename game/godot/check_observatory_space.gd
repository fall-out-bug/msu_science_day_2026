extends SceneTree

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	if not ResourceLoader.exists("res://observatory_space.tscn"):
		push_error("Missing shared observatory space")
		quit(1)
		return
	var scene = load("res://observatory.tscn").instantiate()
	var checkpoint := OS.get_cache_dir().path_join("science-day-space-%d.json" % OS.get_process_id())
	scene.investigation.checkpoint_path = checkpoint
	scene.journal.path = checkpoint + ".journal"
	root.add_child(scene)
	await process_frame
	var world = scene.world
	var scope: Vector3 = world.anchor(&"telescope")
	for view in [&"room", &"balcony"]:
		_expect(world.visible_site(&"telescope", view), "Both cameras can see the same instrument")
		var pin: Vector2 = world.project_anchor(&"telescope", view)
		var depth: float = world.depth_of(&"telescope", view)
		_expect(world.on_depth(pin, depth, view).distance_to(scope) < 0.002, "Camera round trip")
	_expect(not world.visible_site(&"desk", &"balcony"), "The interior desk is outside the balcony view")
	_expect(not world.walkable(Vector3(0, 0, 0)), "Wall beside doorway blocks walking")
	_expect(world.walkable(world.anchor(&"threshold")), "Shared doorway is walkable")
	scene.eyepiece_button.pressed.emit()
	var previous: Vector3 = scene.nika.world_feet
	var crossed := false
	for frame in 450:
		scene.nika.advance_walk(1.0 / 60.0)
		var current: Vector3 = scene.nika.world_feet
		_expect(current.distance_to(previous) < 0.12, "Actor moved discontinuously")
		if previous.z >= 0.0 and current.z < 0.0:
			crossed = true
			_expect(absf(current.x - world.anchor(&"threshold").x) < 0.6, "Cross at door")
		previous = current
		if is_instance_valid(scene.eyepiece) and scene.eyepiece.visible:
			break
	_expect(crossed and scene.nika.view == &"balcony", "Room shortcut crosses the shared threshold")
	_expect(is_instance_valid(scene.eyepiece) and scene.eyepiece.visible, "Arrive at actual eyepiece")
	_expect(scene.nika.world_feet.distance_to(world.anchor(&"scope_stand")) < 0.03, "Reach mount")
	scene._close_eyepiece()
	scene.terrace.door_button.pressed.emit()
	for frame in 360:
		scene.nika.advance_walk(1.0 / 60.0)
		if scene.nika.route.is_empty():
			break
	_expect(scene.nika.view == &"room" and scene.room.visible, "Return on foot through the door")
	scene.queue_free()
	# Let the audio mixer release the ambience and eyepiece transition streams.
	await create_timer(0.25).timeout
	for file in [checkpoint, checkpoint + ".journal"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	if failures == 0:
		print("Shared cameras, walkable threshold and telescope approach passed")
	quit(int(failures > 0))
