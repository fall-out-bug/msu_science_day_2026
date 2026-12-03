extends Control

signal spoke(line: String)

const START := Vector2(525, 586)
const DESK_X := 693.0
const ATLAS_FOOT := Vector2(80, 250)
const STAR_SCREEN := Rect2(1122, 194, 80, 83)
const ORBIT := "Ещё круг, и я сама выйду на орбиту."
const FOCUS := "У окуляра крути кольцо потихоньку. Увидишь спиральные рукава — остановись."
const BOUNCE := "Хи-хи. В самый угол!"

var feet := START
var target := START
var actor := Sprite2D.new()
var facing := 1
var walking := false
var keyboard_was_down := false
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
	visibility_changed.connect(_pause_walk)
	_pose()


func _pause_walk() -> void:
	if not is_visible_in_tree():
		target = feet
		star_time = -1.0
		walking = false
		keyboard_was_down = false
		reversals = 0
		last_order = 0


func new_shift() -> void:
	feet = START
	target = START
	facing = 1
	gesture = 0.0
	stride = 0.0
	idle_time = 0.0
	read_time = 0.0
	spoken.clear()
	_pose()


func _floor_point(point: Vector2) -> Vector2:
	var y := clampf(point.y, 499, 686)
	var depth := inverse_lerp(499, 686, y)
	return Vector2(clampf(point.x, lerpf(371, 180, depth), lerpf(678, 845, depth)), y)


func _has_point(point: Vector2) -> bool:
	return _floor_point(point).is_equal_approx(point)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_order_at(_floor_point(event.position))
		accept_event()


func _order_at(point: Vector2) -> void:
	var direction := int(signf(point.x - feet.x))
	if direction != 0 and absf(point.x - feet.x) > 40.0:
		if walking and direction != last_order:
			reversals += 1
			if reversals >= 2:
				_say(ORBIT)
		last_order = direction
	target = point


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
	if not keys.is_zero_approx():
		_order_at(_floor_point(feet + keys.normalized() * 48.0))
	elif keyboard_was_down:
		target = feet
	keyboard_was_down = not keys.is_zero_approx()
	var previous := feet
	var speed := lerpf(135, 215, inverse_lerp(499, 686, feet.y))
	feet = feet.move_toward(target, speed * delta)
	var distance := feet.distance_to(previous)
	var was_walking := walking
	walking = distance > 0.01
	if walking:
		star_time = -1.0
		if absf(feet.x - previous.x) > 0.02:
			facing = 1 if feet.x > previous.x else -1
		stride += distance / (speed * 0.72)
		idle_time = 0.0
		gesture = 0.0
	else:
		idle_time += delta
		if was_walking:
			reversals = 0
			last_order = 0
		if feet.x > DESK_X and read_time <= 0.0:
			_at_desk()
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


func _pose() -> void:
	var depth := inverse_lerp(499, 686, feet.y)
	var height := lerpf(1.32, 1.90, depth)
	var lift := 0.0
	var tilt := 0.0
	var breath := 0.0
	if walking:
		var cycle := fposmod(stride, 1.0)
		actor.frame = [1, 2, 3, 2][int(cycle * 4.0)]
		lift = 3.3 * pow(sin(TAU * cycle), 2)
		tilt = 0.012 * cos(TAU * cycle)
	else:
		actor.frame = 4 if gesture > 0.0 else 0
		breath = sin(idle_time * 1.75) * 0.003
	actor.scale = Vector2(facing * height, height * (1.0 + breath))
	actor.position = feet - Vector2(0, lift)
	actor.rotation = facing * tilt


func _draw() -> void:
	var shadow_size := lerpf(0.9, 1.4, inverse_lerp(499, 686, feet.y))
	draw_set_transform(feet, 0, Vector2(1.0, 0.20) * shadow_size)
	for radius: int in [31, 26, 21, 15]:
		draw_circle(Vector2.ZERO, radius, Color(0.04, 0.025, 0.018, 0.15), true, -1, true)
	draw_set_transform(Vector2.ZERO)
	if walking and not keyboard_was_down and feet.distance_to(target) > 25.0:
		draw_set_transform(target, 0, Vector2(1.0, 0.37))
		draw_arc(Vector2.ZERO, 9.5, 0, TAU, 28, Color("#efcb85c0"), 1.5, true)
		draw_set_transform(Vector2.ZERO)
	if star_time >= 0.0:
		# A screensaver bounces off the corner one second into its short loop.
		var phase := pingpong(star_time, 1.0)
		var star := STAR_SCREEN.position + STAR_SCREEN.size * phase
		var points := PackedVector2Array()
		for i in 8:
			var radius := 6.5 if i % 2 == 0 else 2.1
			points.append(star + Vector2.UP.rotated(i * TAU / 8) * radius)
		draw_colored_polygon(points, Color("#fff3a7"))
