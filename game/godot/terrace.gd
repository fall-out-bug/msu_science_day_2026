extends Control

signal closed
signal eyepiece_requested
signal receiver_requested
signal sound_requested
signal drive_changed(speed: float)

const LIGHT := preload("res://terrace.gdshader")
const Mount := preload("res://terrace_mount.gd")
const VIEW := "res://assets/balcony/terrace-mount.webp"
const MAX_SPEED := 0.48
const ACCELERATION := 0.8
const COOL := Color("#acd6e0")
const WARM := Color("#f4c283")

const MOTH_PERCH := Vector2(650, 400)
const DOME := Vector2(465, 255)
const FLIGHT_LENGTH := 3.0
const WINDOW_LENGTH := 2.8

const HINT_HOLD := 4.8
const HINT_FADE := 0.75

var hints := Control.new()
var idle_time := 0.0
var light := ShaderMaterial.new()
var panorama := TextureRect.new()
var radio := Node2D.new()
var mount := Mount.new()
var moth := Button.new()
var dome := Button.new()
var flight_time := FLIGHT_LENGTH
var window_time := WINDOW_LENGTH
var weather_time := 0.0
var elevation := -0.78
var target_elevation := -0.78
var speed := 0.0
var auto_delay := -1.0
var arrived := false
var dragging := false
var drag_start := Vector2.ZERO
var drag_elevation := 0.0
var drag_side := 1.0
var markers: Array[Button] = []
var home_positions: Array[Vector2] = []
var lamp_button: Button
var door_button: Button
var eyepiece_button: Button
var receiver_button: Button
var sound_button: Button
var speech: PanelContainer
var words: Label
var faded := false
var adaptation := 0.0
var gaze := Vector2.ZERO
var aim := Vector2.ZERO
var quiet: Tween
var dimmed_once := false
var fade_in: Tween


func setup(host: Control) -> void:
	host._fixed(host, self, Rect2(0, 0, 1280, 720))
	panorama.texture = load(VIEW)
	panorama.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panorama.mouse_filter = Control.MOUSE_FILTER_IGNORE
	light.shader = LIGHT
	panorama.material = light
	host._fixed(self, panorama, Rect2(0, 0, 1280, 720))
	add_child(mount)
	mount.set_elevation(elevation)
	visibility_changed.connect(_visibility_changed)
	# A compact receiver is strapped to the telescope tray, with its tuning scale facing us.
	add_child(radio)
	radio.draw.connect(_draw_radio)
	radio.position = Vector2(947, 432)
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host._fixed(self, hints, Rect2(0, 0, 1280, 720))
	door_button = host._place_marker(
		hints, "В комнату", closed.emit, Vector2(193, 401), Rect2(49, 449, 125, 40), WARM
	)
	lamp_button = host._place_marker(
		hints, "Приглушить лампу", _toggle_lamp, Vector2(675, 474), Rect2(432, 507, 202, 40), WARM
	)
	eyepiece_button = host._place_marker(
		hints,
		"К окуляру",
		eyepiece_requested.emit,
		Vector2(1088, 329),
		Rect2(1101, 366, 135, 40),
		COOL
	)
	receiver_button = host._place_marker(
		hints,
		"Поиск по звуку",
		receiver_requested.emit,
		Vector2(947, 430),
		Rect2(969, 503, 173, 40),
		COOL
	)
	markers.assign([door_button, lamp_button, eyepiece_button, receiver_button])
	for marker in markers:
		home_positions.append(marker.position)
	sound_button = host._button("", sound_requested.emit)
	host._fixed(hints, sound_button, Rect2(1096, 20, 157, 41))
	_detail(moth, "Moth", "Мотылёк на перилах", Vector2(44, 38), _disturb_moth)
	moth.draw.connect(_draw_moth)
	_detail(dome, "DomeWindow", "Окна дальней обсерватории", Vector2(86, 62), _look_at_dome)
	speech = PanelContainer.new()
	speech.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speech.add_theme_stylebox_override(
		"panel", host._style(Color("#0b1824e8"), Color("#627883"), 1, 6, 12)
	)
	host._fixed(self, speech, Rect2(42, 627, 590, 60))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 13)
	speech.add_child(line)
	var speaker: Label = host._label("Ника", 18, WARM)
	speaker.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.add_child(speaker)
	words = host._label("", 18)
	words.custom_minimum_size.x = 484
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	speech.hide()
	hide()


func _detail(
	button: Button, node_name: String, description: String, area: Vector2, react: Callable
) -> void:
	button.name = node_name
	button.accessibility_name = description
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, empty)
	button.size = area
	button.pressed.connect(react)
	add_child(button)


func _disturb_moth() -> void:
	if flight_time >= FLIGHT_LENGTH:
		flight_time = 0.0


func _look_at_dome() -> void:
	if window_time >= WINDOW_LENGTH:
		window_time = 0.0


func _draw_moth() -> void:
	var airborne := flight_time < FLIGHT_LENGTH
	var flutter := absf(sin(flight_time * 27.0)) if airborne else 0.18 * sin(weather_time * 2.2)
	var spread := 0.82 + flutter * 0.45
	moth.draw_set_transform(moth.size * 0.5, -0.22, Vector2(spread, 1))
	var wing := Color("#d0bfa1").lerp(Color("#918879"), adaptation)
	for side in [-1, 1]:
		var points := PackedVector2Array(
			[
				Vector2(0, -3),
				Vector2(side * 13, -8),
				Vector2(side * 10, 0),
				Vector2(side * 4, 5),
				Vector2(0, 3)
			]
		)
		moth.draw_colored_polygon(points, wing)
		moth.draw_line(Vector2(side * 9, -5), Vector2(side * 4, 0), Color("#746959"), 1.4, true)
		moth.draw_line(Vector2(0, -3), Vector2(side * 3, -8), wing, 1.0, true)
	moth.draw_line(Vector2(0, -4), Vector2(0, 5), Color("#61524b"), 2.1, true)


func _advance_details(delta: float) -> void:
	flight_time = minf(FLIGHT_LENGTH, flight_time + delta)
	var phase := flight_time / FLIGHT_LENGTH
	var lift := sin(PI * phase)
	var flight := Vector2(sin(TAU * phase) * 80.0, -lift * (70.0 + 14.0 * sin(TAU * phase * 2)))
	moth.position = MOTH_PERCH + _offset_at(MOTH_PERCH) + flight - moth.size * 0.5
	moth.queue_redraw()
	dome.position = DOME + _offset_at(DOME) - dome.size * 0.5
	window_time = minf(WINDOW_LENGTH, window_time + delta)
	var glow := (
		smoothstep(0.10, 0.58, window_time) * (1.0 - smoothstep(1.35, WINDOW_LENGTH, window_time))
	)
	light.set_shader_parameter("window_answer", glow)


func copy_mount_to(backdrop: TextureRect) -> void:
	var still := Mount.new()
	backdrop.add_child(still)
	still.position = mount.position
	still.set_elevation(elevation)


func _draw_radio() -> void:
	radio.draw_set_transform(Vector2.ZERO, 0.055)
	radio.draw_line(Vector2(-28, -6), Vector2(-32, -40), Color("#918372"), 1.5, true)
	radio.draw_rect(Rect2(-36, -16, 73, 36), Color("#141a1d"))
	radio.draw_rect(Rect2(-35, -15, 70, 32), Color("#575042"))
	radio.draw_rect(Rect2(-33, -13, 66, 27), Color("#2d302f"))
	radio.draw_rect(Rect2(-29, -9, 40, 11), Color("#a38956"))
	for i in range(10):
		var x := -26.0 + 3.6 * i
		radio.draw_line(Vector2(x, -8), Vector2(x, -3 if i % 3 == 0 else -5), Color("#3d3b31"), 1)
	radio.draw_line(Vector2(-9, -9), Vector2(-9, 1), Color("#be6744"), 1.5)
	radio.draw_circle(Vector2(22, -2), 7.0, Color("#746954"), true, -1, true)
	radio.draw_circle(Vector2(22, -2), 5.0, Color("#25292a"), true, -1, true)
	for y in [6, 9]:
		radio.draw_line(Vector2(-29, y), Vector2(7, y), Color("#191e20"), 1)


func _offset_at(point: Vector2) -> Vector2:
	var near_plane := smoothstep(0.22, 0.9, point.y / 720.0)
	return -gaze * Vector2(19.2, 6.48) * lerpf(0.44, 1.0, near_plane) / 0.965


func _reveal_hints() -> void:
	idle_time = 0.0
	hints.modulate.a = 1.0


func enter(focus: Button = null) -> void:
	_reveal_hints()
	show()
	if fade_in:
		fade_in.kill()
	modulate.a = 0.0
	fade_in = create_tween().set_trans(Tween.TRANS_SINE)
	fade_in.tween_property(self, "modulate:a", 1.0, 0.48)
	if not arrived:
		arrived = true
		auto_delay = 0.85
	if focus:
		focus.grab_focus()
	else:
		lamp_button.grab_focus()


func _toggle_lamp() -> void:
	_reveal_hints()
	faded = not faded
	lamp_button.text = "Зажечь лампу" if faded else "Приглушить лампу"
	if faded and not dimmed_once:
		dimmed_once = true
		_say("Вон ещё одна звезда, чуть выше купола. Давай поглядим.")
	elif speech.visible:
		quiet.kill()
		speech.hide()


func _say(message: String) -> void:
	if quiet:
		quiet.kill()
	words.text = message
	speech.modulate.a = 1.0
	speech.show()
	quiet = create_tween()
	quiet.tween_interval(4.0)
	quiet.tween_property(speech, "modulate:a", 0.0, 0.8)
	quiet.tween_callback(speech.hide)


func _visibility_changed() -> void:
	if not is_visible_in_tree():
		dragging = false
		speed = 0.0
		drive_changed.emit(0.0)


func _set_target(value: float) -> void:
	auto_delay = -1.0
	target_elevation = clampf(value, -1.0, 1.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			dragging = false
			return
		var point: Vector2 = event.position - mount.position
		var ocular := mount.eyepiece_point()
		var objective := mount.objective_point()
		var pivot := mount.pivot_point()
		var nearest := Geometry2D.get_closest_point_to_segment(point, objective, ocular)
		if nearest.distance_to(point) < 23.0:
			dragging = true
			drag_elevation = elevation
			drag_start = event.position
			drag_side = 1.0 if point.x < pivot.x else -1.0
			_set_target(elevation)
		elif point.x > 300.0 and point.x < pivot.x - 25.0 and point.y < 240.0:
			_set_target(mount.elevation_for_point(point))
		else:
			return
		accept_event()
	elif event is InputEventMouseMotion and dragging:
		_set_target(drag_elevation + (drag_start.y - event.position.y) * drag_side / 82.0)
		accept_event()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseMotion or event.is_pressed():
		_reveal_hints()
	if event is InputEventMouseMotion:
		var motion := make_input_local(event) as InputEventMouseMotion
		aim = ((motion.position / size - Vector2(0.5, 0.5)) * 2.0).clamp(
			Vector2(-1, -1), Vector2.ONE
		)
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
	elif event is InputEventKey and event.keycode in [KEY_UP, KEY_DOWN]:
		if event.pressed:
			_set_target(target_elevation + (0.25 if event.keycode == KEY_UP else -0.25))
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		if event.pressed:
			aim.x = clampf(aim.x + (0.25 if event.keycode == KEY_RIGHT else -0.25), -1.0, 1.0)
		get_viewport().set_input_as_handled()


func _advance_mount(delta: float) -> void:
	if auto_delay >= 0.0:
		auto_delay -= delta
		if auto_delay <= 0.0:
			_set_target(0.76)
			if not dimmed_once:
				_say("Смотри, я поднимаю трубу. Дальше можешь навести сам.")
	var remaining := target_elevation - elevation
	var braking_speed := sqrt(2.0 * ACCELERATION * absf(remaining))
	var wanted := signf(remaining) * minf(MAX_SPEED, braking_speed)
	var previous_speed := speed
	speed = move_toward(speed, wanted, ACCELERATION * delta)
	if absf(speed * delta) >= absf(remaining) and speed * remaining >= 0.0:
		elevation = target_elevation
		speed = 0.0
	else:
		elevation += speed * delta
	mount.set_elevation(elevation)
	if speed != previous_speed:
		drive_changed.emit(absf(speed) / MAX_SPEED)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	weather_time += delta
	light.set_shader_parameter("weather_time", weather_time)
	_advance_mount(delta)
	if faded:
		idle_time = minf(idle_time + delta, HINT_HOLD + HINT_FADE)
		hints.modulate.a = 1.0 - smoothstep(HINT_HOLD, HINT_HOLD + HINT_FADE, idle_time)
	gaze = gaze.lerp(aim, 1.0 - exp(-4.2 * delta))
	adaptation = move_toward(adaptation, float(faded), delta * (0.6 if faded else 1.8))
	light.set_shader_parameter("gaze", gaze)
	light.set_shader_parameter("night_sight", smoothstep(0.0, 1.0, adaptation))
	_advance_details(delta)
	mount.position = _offset_at(mount.pivot_point())
	for i in range(markers.size()):
		if markers[i] == eyepiece_button:
			eyepiece_button.position = home_positions[i] + mount.position
			eyepiece_button.set(
				"pin", mount.eyepiece_point() + mount.position - eyepiece_button.position
			)
			eyepiece_button.queue_redraw()
			continue
		var origin := home_positions[i]
		markers[i].position = origin + _offset_at(origin + markers[i].get("pin"))
	radio.position = Vector2(947, 432) + _offset_at(Vector2(947, 432))
