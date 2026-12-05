extends Control
## Free aim over the atlas. Unknown sources leave only a bearing on the dial.

signal aimed(strengths: PackedFloat32Array, pans: PackedFloat32Array, found_mask: int)
signal discovered(index: int, is_new: bool)
signal reception_changed(can_receive: bool)

const TOLERANCE := 21.0
const BRASS := Color("#ffd594")
const PALE := Color("#c7eee2")
const COOL := Color("#88b6c4")

var aim := Vector2.ZERO
var points := PackedVector2Array()
var titles := PackedStringArray()
var strengths := PackedFloat32Array()
var pans := PackedFloat32Array()
var nearest := -1
var candidate := -1
var found_mask := 0
var phase := 0.0


func setup(targets: PackedVector2Array, names: PackedStringArray) -> void:
	points = targets
	titles = names
	strengths.resize(points.size())
	pans.resize(points.size())
	aim = size * 0.5
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_CROSS
	refresh()


func refresh() -> void:
	var nearest_distance := INF
	var capture_distance := TOLERANCE
	var previous := candidate
	nearest = -1
	candidate = -1
	for i in points.size():
		var bearing := points[i] - aim
		var distance := bearing.length()
		strengths[i] = 0.018 + 0.982 * exp(-pow(distance / 175.0, 1.65))
		pans[i] = clampf(bearing.x / 135.0, -1.0, 1.0)
		if (found_mask & (1 << i)) == 0 and distance < nearest_distance:
			nearest_distance = distance
			nearest = i
		if distance <= capture_distance:
			capture_distance = distance
			candidate = i
	# Keep one unfound part audible even across the field under the collected voices.
	if nearest >= 0:
		strengths[nearest] = 0.30 + 0.70 * strengths[nearest]
	aimed.emit(strengths, pans, found_mask)
	if previous != candidate:
		reception_changed.emit(candidate >= 0)
	queue_redraw()


func _aim_at(point: Vector2) -> void:
	var next := point.clamp(Vector2(14, 14), size - Vector2(14, 14))
	if next != aim:
		aim = next
		refresh()


func _receive() -> void:
	if candidate < 0:
		return
	var index := candidate
	var bit := 1 << index
	var is_new := (found_mask & bit) == 0
	found_mask |= bit
	refresh()
	discovered.emit(index, is_new)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_aim_at(event.position)
	elif (
		event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	):
		grab_focus()
		_aim_at(event.position)
		_receive()
		accept_event()
	elif event is InputEventKey and event.pressed:
		var step := Vector2.ZERO
		match event.keycode:
			KEY_LEFT:
				step = Vector2.LEFT
			KEY_RIGHT:
				step = Vector2.RIGHT
			KEY_UP:
				step = Vector2.UP
			KEY_DOWN:
				step = Vector2.DOWN
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if not event.echo:
					_receive()
			_:
				return
		if not event.echo:
			_aim_at(aim + step * 7.0)
		accept_event()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	phase = fmod(phase + delta * 1.9, TAU)
	if has_focus():
		var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		if direction != Vector2.ZERO:
			_aim_at(aim + direction * 225.0 * delta)
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	for i in points.size():
		if (found_mask & (1 << i)) == 0:
			continue
		var point := points[i]
		draw_circle(point, 13, Color("#09212cd9"))
		draw_arc(point, 10.5, 0, TAU, 40, COOL, 1.3, true)
		draw_circle(point, 3.8, PALE, true, -1, true)
		var offset := Vector2(17, 7) if point.y < size.y - 36 else Vector2(17, -4)
		var text_at := point + offset
		draw_string_outline(
			font, text_at, titles[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color("#081a24")
		)
		draw_string(font, text_at, titles[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, PALE)
	var live_color := BRASS if candidate >= 0 else COOL
	draw_circle(aim, 23, Color("#0a1a2580"))
	draw_arc(aim, 21, 0, TAU, 72, live_color, 1.5, true)
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(aim + 14 * direction, aim + 26 * direction, live_color, 1.35, true)
	draw_circle(aim, 2.4, PALE, true, -1.0, true)
	if nearest >= 0:
		var bearing := points[nearest] - aim
		var heading := bearing.angle()
		var strength := strengths[nearest]
		var width := lerpf(0.16, 1.2, strength)
		var light := Color(BRASS, 0.58 + strength * 0.25 + 0.14 * sin(phase))
		draw_arc(aim, 33 + 1.2 * sin(phase), heading - width, heading + width, 36, light, 2.6, true)
		if candidate == nearest:
			draw_arc(aim, 38, 0, TAU, 80, Color(BRASS, 0.7), 1.2, true)
