extends SceneTree

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _click(pixel: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pixel
		event.global_position = pixel
		event.pressed = down
		root.push_input(event, true)


func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _run() -> void:
	if not ResourceLoader.exists("res://observatory_space.tscn"):
		push_error("Missing shared observatory space")
		quit(1)
		return
	var scene = load("res://observatory.tscn").instantiate()
	var checkpoint := OS.get_cache_dir().path_join(
		"science-day-space-%d.json" % OS.get_process_id()
	)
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
	_expect(
		not world.visible_site(&"desk", &"balcony"), "The interior desk is outside the balcony view"
	)
	_expect(not world.walkable(Vector3(0, 0, 0)), "Wall beside doorway blocks walking")
	_expect(world.walkable(world.anchor(&"threshold")), "Shared doorway is walkable")
	# These pixels are measured on the neutral 1280 × 720 painted plates.
	for pixel in [Vector2(700, 490), Vector2(886, 655), Vector2(1100, 658)]:
		_expect(
			not world.walkable(world.floor_hit(pixel, &"balcony")),
			"Stone or tripod foot accepts a walker at %s" % pixel
		)
	var sill: Vector2 = world.project_anchor(&"threshold", &"balcony")
	_expect(
		Rect2(15, 662, 65, 50).has_point(sill),
		"Outdoor threshold must land on the illuminated floor"
	)
	# The console bag is opaque. A normal floor click can redirect a pending action.
	var nika = scene.nika
	_click(Vector2(245, 500))
	_expect(nika.route.is_empty(), "A click on the console bag must not start a walk")
	_click(scene.eyepiece_button.get_global_rect().get_center())
	for frame in 8:
		nika.advance_walk(1.0 / 60.0)
	_click(Vector2(630, 603))
	for frame in 150:
		nika.advance_walk(1.0 / 60.0)
	_expect(
		nika.feet.distance_to(Vector2(630, 603)) < 1.0 and scene.room.visible,
		"Floor click cancels the eyepiece action"
	)
	_click(scene.eyepiece_button.get_global_rect().get_center())
	var previous: Vector3 = scene.nika.world_feet
	var crossed := false
	for frame in 450:
		scene.nika.advance_walk(1.0 / 60.0)
		var current: Vector3 = scene.nika.world_feet
		_expect(current.distance_to(previous) < 0.12, "Actor moved discontinuously")
		if nika.view == &"balcony":
			_expect(nika.feet.y <= 715, "Feet must stay on the visible paving")
		if world.zone(previous) != world.zone(current):
			crossed = true
			_expect(
				Rect2(15, 662, 80, 52).has_point(nika.feet),
				"First outdoor step must clear the leaf"
			)
			_expect(
				Rect2(460, 459, 80, 20).has_point(world.project_point(previous, &"room")),
				"Last indoor step must clear the jamb"
			)
		previous = current
		if is_instance_valid(scene.eyepiece) and scene.eyepiece.visible:
			break
	_expect(crossed and scene.nika.view == &"balcony", "Room shortcut crosses the shared threshold")
	_expect(
		is_instance_valid(scene.eyepiece) and scene.eyepiece.visible, "Arrive at actual eyepiece"
	)
	_expect(scene.nika.world_feet.distance_to(world.anchor(&"scope_stand")) < 0.03, "Reach mount")
	scene._close_eyepiece()
	_click(Vector2(700, 490))
	_expect(nika.route.is_empty(), "Click on parapet masonry cannot move the walker")
	_click(scene.terrace.door_button.get_global_rect().get_center())
	for frame in 360:
		scene.nika.advance_walk(1.0 / 60.0)
		if scene.nika.route.is_empty():
			break
	_expect(scene.nika.view == &"room" and scene.room.visible, "Return on foot through the door")
	# Hold the same physical key while the camera turns nearly 90 degrees.
	_key(KEY_W, true)
	for frame in 60:
		nika._process(1.0 / 60.0)
	_key(KEY_W, false)
	nika._process(1.0 / 60.0)
	_expect(
		nika.view == &"balcony" and nika.world_feet.z < -0.5,
		"Held W continues outside without reversing"
	)
	_expect(
		absf(nika.world_feet.x - world.anchor(&"room_entry").x) < 0.06,
		"Camera change must preserve the direction of a held step"
	)
	var released_at: Vector3 = nika.world_feet
	nika._process(0.2)
	_expect(nika.world_feet.is_equal_approx(released_at), "Release stops walking")
	# Reversing immediately outside must go back through the same painted sill.
	_click(scene.terrace.door_button.get_global_rect().get_center())
	for frame in 180:
		nika.advance_walk(1.0 / 60.0)
		if nika.view == &"room":
			break
	_click(Vector2(505, 419))
	_expect(not nika.route.is_empty(), "Visible paving through the open door accepts a floor click")
	for frame in 180:
		nika.advance_walk(1.0 / 60.0)
	_expect(nika.view == &"balcony", "Changing destination by the sill keeps the shared passage")
	var moved = load("res://observatory_space.tscn").instantiate()
	moved.get_node("Cameras/Balcony").position += Vector3(1, 0.4, -0.5)
	root.add_child(moved)
	await physics_frame
	await process_frame
	var baseline: PackedVector3Array = world.path_between(
		world.anchor(&"start"), world.anchor(&"scope_stand")
	)
	var shifted: PackedVector3Array = moved.path_between(
		moved.anchor(&"start"), moved.anchor(&"scope_stand")
	)
	_expect(
		not shifted.is_empty() and shifted == baseline,
		"Moving the camera leaves the physical route in place"
	)
	moved.queue_free()
	scene.queue_free()
	# Let the audio mixer release the ambience and eyepiece transition streams.
	await create_timer(0.25).timeout
	for file in [checkpoint, checkpoint + ".journal"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	if failures == 0:
		print("Shared cameras, walkable threshold and telescope approach passed")
	quit(int(failures > 0))
