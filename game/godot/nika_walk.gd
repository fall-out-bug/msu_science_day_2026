extends Control

signal spoke(line: String)

signal crossed_door(view: StringName)
signal stepped

const Space = preload("res://observatory_space.gd")
const PACE := 1.65
const HEIGHT := 1.65 # Standing height in metres.
# Atlas edges at 60% opacity: sole y=249 in every pose, standing crown y=19.
# Keep one ruler for all frames so bent knees and the laughing pose lower the head.
const ATLAS_FOOT := Vector2(80, 249)
const STANDING_PIXELS := 230.0
const ATLAS_EYE := Vector2(89, 42)
const ORBIT := "Ещё круг, и я сама выйду на орбиту."
const FOCUS := "У окуляра крути кольцо потихоньку. Увидишь спиральные рукава — остановись."
const BOUNCE := "Хи-хи. В самый угол!"

var world: Space
var view: StringName = &"room"
var world_feet := Vector3.ZERO
var route := PackedVector3Array()
var on_arrival := Callable()
var feet: Vector2:
	get:
		return world.project_point(world_feet, view)
var actor := Sprite2D.new()
var facing := 1
var walking := false
var held_keys := Vector2.ZERO
var held_heading := Vector3.ZERO
var stride := 0.0
var idle_time := 0.0
var gesture := 0.0
var reversals := 0
var last_order := 0
var read_time := 0.0
var spoken := {}
var star_time := -1.0
var star_reacted := false


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	actor.texture = load("res://assets/lab/nika.webp")
	actor.hframes = 5
	actor.centered = false
	actor.offset = -ATLAS_FOOT
	add_child(actor)
	world_feet = world.anchor(&"start")
	_pose()


func new_shift() -> void:
	world_feet = world.anchor(&"start")
	route.clear()
	on_arrival = Callable()
	view = &"room"
	walking = false
	held_keys = Vector2.ZERO
	reversals = 0
	last_order = 0
	star_time = -1.0
	facing = 1
	gesture = 0.0
	stride = 0.0
	idle_time = 0.0
	read_time = 0.0
	spoken.clear()
	_pose()


func _has_point(pixel: Vector2) -> bool:
	return world.pick_floor(pixel, view) != null


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var point = world.pick_floor(event.position, view)
		if point != null:
			walk_to(point)
			accept_event()


func walk_to(point: Vector3, arrival := Callable()) -> void:
	var direction := int(signf(world.project_point(point, view).x - feet.x))
	if direction != 0 and world_feet.distance_to(point) > 0.35:
		if walking and direction != last_order:
			reversals += 1
			if reversals >= 2:
				_say(ORBIT)
		last_order = direction
	held_keys = Vector2.ZERO
	route = world.path_between(world_feet, point)
	on_arrival = arrival if not route.is_empty() else Callable()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if read_time > 0.0:
		read_time = maxf(0, read_time - delta)
		if read_time == 0.0:
			spoke.emit("")
	gesture = maxf(0, gesture - delta)
	var keys := Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	)
	steer(keys, delta)
	advance_walk(delta)


func steer(keys: Vector2, delta: float) -> void:
	if keys.is_zero_approx():
		if not held_keys.is_zero_approx():
			route.clear()
		held_keys = Vector2.ZERO
		return
	if held_keys != keys:
		var basis := world.camera(view).global_basis
		var forward := Vector3(basis.z.x, 0, basis.z.z).normalized()
		var right := Vector3(basis.x.x, 0, basis.x.z).normalized()
		held_heading = (forward * keys.y + right * keys.x).normalized()
		held_keys = keys
	on_arrival = Callable()
	route.clear()
	var point := world.keyboard_step(world_feet, held_heading * PACE * delta)
	if not point.is_equal_approx(world_feet):
		route.append(point)


func advance_walk(delta: float) -> void:
	var previous := world_feet
	var old_feet := feet
	var distance_left := PACE * delta
	while not route.is_empty() and distance_left > 0:
		var leg := world_feet.distance_to(route[0])
		world_feet = world_feet.move_toward(route[0], distance_left)
		distance_left -= leg
		if world_feet.is_equal_approx(route[0]):
			route.remove_at(0)
	var new_view := world.zone(world_feet)
	if new_view != view:
		view = new_view
		crossed_door.emit(view)
		old_feet = feet
	var distance := world_feet.distance_to(previous)
	var was_walking := walking
	walking = distance > 0.00001
	if walking:
		stepped.emit()
		star_time = -1.0
		if absf(feet.x - old_feet.x) > 0.02:
			facing = 1 if feet.x > old_feet.x else -1
		stride += distance / (PACE * 0.72)
		idle_time = 0.0
		gesture = 0.0
	else:
		idle_time += delta
		if was_walking:
			reversals = 0
			last_order = 0
		if (
			view == &"room"
			and world_feet.distance_to(world.anchor(&"desk_stand")) < 0.95
			and read_time <= 0.0
		):
			_at_desk()
	if route.is_empty() and on_arrival.is_valid():
		var callback := on_arrival
		on_arrival = Callable()
		callback.call()
	_tick_star(delta)
	_pose()
	queue_redraw()


func _at_desk() -> void:
	facing = 1
	if not spoken.has(FOCUS):
		_say(FOCUS)
	elif not spoken.has(BOUNCE) and star_time < 0.0 and idle_time > 0.8:
		star_time = 0.0
		star_reacted = false


func _say(line: String) -> void:
	if spoken.has(line) or read_time > 0.0:
		return
	spoken[line] = true
	read_time = 4.5
	spoke.emit(line)


func _tick_star(delta: float) -> void:
	if star_time < 0.0:
		return
	star_time += delta
	if star_time >= 1.32 and not star_reacted:
		star_reacted = true
		gesture = 1.8
		_say(BOUNCE)
	if star_time > 3.2:
		star_time = -1.0


func at_eyepiece() -> bool:
	return view == &"balcony" and world_feet.distance_to(world.anchor(&"scope_stand")) < 0.04


func _pose() -> void:
	var crown := world.project_point(world_feet + Vector3.UP * HEIGHT, view)
	var up := (crown - feet) / STANDING_PIXELS
	var pixel_size := -up.y
	if walking:
		var cycle := fposmod(stride, 1.0)
		actor.frame = [1, 2, 3, 2][int(cycle * 4.0)]
	else:
		actor.frame = 4 if gesture > 0.0 else 0
		up *= 1.0 + sin(idle_time * 1.75) * 0.002
	# Lean into the diagonal eyepiece from the accessible side of the tripod.
	# Both soles stay planted while the upper body follows the actual tilted tube.
	if not walking and at_eyepiece():
		facing = -1
		var eye_offset := ATLAS_EYE - ATLAS_FOOT
		var ocular := world.project_anchor(&"eyepiece", view)
		up = (ocular - feet - Vector2.RIGHT * facing * pixel_size * eye_offset.x) / -eye_offset.y
	actor.transform = Transform2D(Vector2.RIGHT * facing * pixel_size, -up, feet)


func _draw() -> void:
	var shadow_size := absf(actor.scale.y) * 0.77
	draw_set_transform(feet, 0, Vector2(1.0, 0.20) * shadow_size)
	for radius: int in [31, 26, 21, 15]:
		draw_circle(Vector2.ZERO, radius, Color(0.04, 0.025, 0.018, 0.15), true, -1, true)
	draw_set_transform(Vector2.ZERO)
	if (
		walking
		and held_keys.is_zero_approx()
		and not route.is_empty()
		and world.zone(route[-1]) == view
	):
		draw_set_transform(world.project_point(route[-1], view), 0, Vector2(1.0, 0.37))
		draw_arc(Vector2.ZERO, 9.5, 0, TAU, 28, Color("#efcb85c0"), 1.5, true)
		draw_set_transform(Vector2.ZERO)
	if star_time >= 0.0:
		# A screensaver bounces off the corner one second into its short loop.
		var phase := pingpong(star_time, 1.0)
		var star := (
			world.project_anchor(&"monitor", view)
			+ (Vector2.ONE * phase - Vector2(0.5, 0.5)) * Vector2(80, 83)
		)
		var points := PackedVector2Array()
		for i in 8:
			var radius := 6.5 if i % 2 == 0 else 2.1
			points.append(star + Vector2.UP.rotated(i * TAU / 8) * radius)
		draw_colored_polygon(points, Color("#fff3a7"))
