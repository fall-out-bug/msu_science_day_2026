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


func _hover(pixel: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pixel
	motion.global_position = pixel
	root.push_input(motion, true)


func _check_place_names(scene: Control) -> void:
	var marker: Button = scene.receiver_button
	var other: Button = scene.eyepiece_button
	_hover(Vector2(650, 540))
	_expect(is_zero_approx(marker.self_modulate.a), "Idle place keeps only its pin")
	_hover(marker.global_position + Vector2(marker.get("pin")))
	_expect(marker.self_modulate.a > 0.99, "Hovering the receiver reveals its name")
	_hover(Vector2(650, 540))
	_expect(is_zero_approx(marker.self_modulate.a), "Leaving a place folds away its card")
	marker.grab_focus()
	_expect(marker.self_modulate.a > 0.99, "Keyboard focus reveals the name")
	scene.sound_button.grab_focus()
	_key(KEY_H, true)
	_key(KEY_H, false)
	await process_frame
	_expect(marker.self_modulate.a > 0.99 and other.self_modulate.a > 0.99, "H reveals both names")
	# Let the production timer expire on the next tick.
	scene.place_hint_timer.start(0.01)
	await create_timer(0.05).timeout
	_expect(is_zero_approx(marker.self_modulate.a), "Temporary place names expire")


func _check_scale(nika, world) -> void:
	var image: Image = nika.actor.texture.get_image()
	var crown := PackedInt32Array()
	var sole := PackedInt32Array()
	for frame in 5:
		var top := 256
		var bottom := 0
		for y in 256:
			for x in 160:
				if image.get_pixel(x + frame * 160, y).a > 0.6:
					top = mini(top, y)
					bottom = maxi(bottom, y + 1)
		crown.append(top)
		sole.append(bottom)
	# Survey points on the neutral 1280 × 720 paintings, next to the walker.
	var bench: MeshInstance3D = world.get_node("Fixtures/Bench")
	var edge := bench.to_local(world.anchor(&"desk_stand"))
	edge.x = bench.get_aabb().position.x
	edge.y = bench.get_aabb().end.y
	var tabletop: Vector2 = world.project_point(bench.to_global(edge), &"room")
	_expect(tabletop.distance_to(Vector2(1031, 350)) < 8, "Worktop matches the painted edge")
	var rail: MeshInstance3D = world.get_node("Structure/Parapet")
	var railing: Vector3 = rail.to_global(Vector3.UP * rail.get_aabb().end.y)
	var handrail: Vector2 = world.project_point(railing, &"balcony")
	_expect(handrail.distance_to(Vector2(921, 420)) < 8, "Rail matches the painted handrail")
	for site in [&"start", &"threshold", &"desk_stand", &"balcony_entry", &"remote_stand"]:
		nika.world_feet = world.anchor(site)
		nika.view = world.zone(nika.world_feet)
		for frame in 5:
			nika.walking = frame in [1, 2, 3]
			nika.gesture = 1.0 if frame == 4 else 0.0
			nika.stride = maxf(0, frame - 1) * 0.25
			nika._pose()
			var actor: Sprite2D = nika.actor
			_expect(actor.frame == frame, "Measured the intended atlas frame")
			var top := actor.transform * (actor.offset + Vector2(80, crown[frame]))
			var floor_point := actor.transform * (actor.offset + Vector2(80, sole[frame]))
			var expected: Vector2 = world.project_point(
				nika.world_feet + Vector3.UP * 1.65, nika.view
			)
			var pose_drop: float = (crown[frame] - crown[0]) * absf(actor.scale.y)
			_expect(
				absf(top.y - expected.y - pose_drop) < 3 and absf(top.x - expected.x) < 3,
				"Visible crown at 165 cm, adjusted for pose: %s/%d" % [site, frame]
			)
			_expect(absf(floor_point.y - nika.feet.y) < 2, "Soles touch the projected floor")
	nika.world_feet = world.anchor(&"scope_stand")
	nika.view = &"balcony"
	nika.walking = false
	nika.gesture = 0.0
	for elevation in [-1, 0, 1]:
		world.set_elevation(elevation)
		nika._pose()
		var ocular: Vector3 = world.anchor(&"eyepiece")
		var ground := Vector3(ocular.x, 0, ocular.z)
		_expect(
			ground.distance_to(nika.world_feet) <= 0.25,
			"Eyepiece within leaning distance of planted feet"
		)
		_expect(ocular.y >= 1.35 and ocular.y <= 1.54, "Eyepiece near standing eye level")
		var eye: Vector2 = nika.actor.transform * (nika.actor.offset + Vector2(89, 42))
		_expect(
			eye.distance_to(world.project_anchor(&"eyepiece", &"balcony")) < 4,
			"Painted eye meets the ocular"
		)
	world.set_elevation(0)
	nika.new_shift()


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
	await _check_place_names(scene)
	_check_scale(scene.nika, world)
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
	_click(scene.eyepiece_button.global_position + scene.eyepiece_button.pin)
	for frame in 8:
		nika.advance_walk(1.0 / 60.0)
	_click(Vector2(630, 603))
	for frame in 150:
		nika.advance_walk(1.0 / 60.0)
	_expect(
		nika.feet.distance_to(Vector2(630, 603)) < 1.0 and scene.room.visible,
		"Floor click cancels the eyepiece action"
	)
	_click(scene.eyepiece_button.global_position + scene.eyepiece_button.pin)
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
	_click(scene.terrace.door_button.global_position + scene.terrace.door_button.pin)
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
	_click(scene.terrace.door_button.global_position + scene.terrace.door_button.pin)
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
