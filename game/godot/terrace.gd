extends Control

signal closed
signal eyepiece_requested
signal receiver_requested
signal sound_requested

const LIGHT := preload("res://terrace.gdshader")
const VIEW := "res://assets/balcony/terrace-night.webp"
const COOL := Color("#acd6e0")
const WARM := Color("#f4c283")

const HINT_HOLD := 4.8
const HINT_FADE := 0.75

var hints := Control.new()
var idle_time := 0.0
var light := ShaderMaterial.new()
var panorama := TextureRect.new()
var radio := Node2D.new()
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
		words.text = "Вон ещё одна звезда, чуть выше купола. Давай поглядим."
		speech.modulate.a = 1.0
		speech.show()
		quiet = create_tween()
		quiet.tween_interval(4.0)
		quiet.tween_property(speech, "modulate:a", 0.0, 0.8)
		quiet.tween_callback(speech.hide)
	elif speech.visible:
		quiet.kill()
		speech.hide()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseMotion or event.is_pressed():
		_reveal_hints()
	if event is InputEventMouseMotion:
		aim = ((get_local_mouse_position() / size - Vector2(0.5, 0.5)) * 2.0).clamp(
			Vector2(-1, -1), Vector2.ONE
		)
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
	elif event is InputEventKey and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		if event.pressed:
			aim.x = clampf(aim.x + (0.25 if event.keycode == KEY_RIGHT else -0.25), -1.0, 1.0)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if faded:
		idle_time = minf(idle_time + delta, HINT_HOLD + HINT_FADE)
		hints.modulate.a = 1.0 - smoothstep(HINT_HOLD, HINT_HOLD + HINT_FADE, idle_time)
	gaze = gaze.lerp(aim, 1.0 - exp(-4.2 * delta))
	adaptation = move_toward(adaptation, float(faded), delta * (0.6 if faded else 1.8))
	light.set_shader_parameter("gaze", gaze)
	light.set_shader_parameter("night_sight", smoothstep(0.0, 1.0, adaptation))
	for i in range(markers.size()):
		var origin := home_positions[i]
		markers[i].position = origin + _offset_at(origin + markers[i].get("pin"))
	radio.position = Vector2(947, 432) + _offset_at(Vector2(947, 432))
