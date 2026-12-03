extends Control

signal closed
signal focus_turned
signal focus_found
signal sound_requested

const FocusRing = preload("res://focus_ring.gd")
const SHARP := 66.0
const CENTER := Vector2(359, 354)
const HOUSING := Color(0.035, 0.061, 0.080)
const BRASS := Color("#ceab76")
const IVORY := Color("#f0e9d8")
const FAINT := Color("#a5bac3")
const TEAL := Color("#93c9c4")

var ring: HSlider
var speech: Label
var responses: HBoxContainer
var sound: Button
var portraits: Dictionary
var trim := Node2D.new()
var grip := FocusRing.new()
var portrait: TextureRect
var portrait_motion: Tween
var dwell: Timer
var shared := false


func setup(host: Control, photo: Dictionary, muted: bool) -> void:
	$Photo.texture = host._asset(photo.file)
	$Balcony.texture = host._asset(host.investigation.ROOM)
	portrait = $Portrait
	for mood: String in ["curious", "thinking", "warm"]:
		portraits[mood] = host._asset("nika-%s-v1.png" % mood)
	portrait.texture = portraits.curious
	var breath := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	breath.tween_property(portrait, "scale:y", 1.009, 2.8)
	breath.tween_property(portrait, "scale:y", 1.0, 3.2)
	add_child(trim)
	trim.draw.connect(_draw_trim)
	host._fixed(self, host._label("У окуляра", 31, IVORY), Rect2(48, 16, 320, 52))
	sound = host._button("", sound_requested.emit)
	host._fixed(self, sound, Rect2(899, 23, 149, 42))
	set_muted(muted)
	host._fixed(self, host._button("В комнату", closed.emit), Rect2(1060, 23, 168, 42))
	host._fixed(
		self, host._label(photo.name + "   ·   Архив Hubble", 22, IVORY), Rect2(65, 630, 640, 34)
	)
	host._fixed(self, host._label(photo.credit, 15, FAINT), Rect2(65, 668, 610, 34))
	host._fixed(self, host._label("Ника", 20, TEAL), Rect2(705, 371, 480, 28))
	speech = (
		host
		. _label(
			"Я оставила в проекционном окуляре снимок IC 5332. Покрути кольцо. Видишь, как меняется свет?",
			22,
			IVORY
		)
	)
	speech.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	host._fixed(self, speech, Rect2(705, 407, 515, 96))
	host._fixed(self, host._label("Кольцо фокусировки", 17, FAINT), Rect2(705, 518, 305, 30))
	ring = HSlider.new()
	ring.add_theme_stylebox_override("slider", host._style(Color("#607784"), FAINT, 0, 4, 4))
	ring.add_theme_stylebox_override("grabber_area", host._style(BRASS, BRASS, 0, 4, 4))
	ring.add_theme_stylebox_override("grabber_area_highlight", host._style(IVORY, IVORY, 0, 4, 4))
	ring.focus_entered.connect(queue_redraw)
	ring.focus_exited.connect(queue_redraw)
	ring.min_value = 0.0
	ring.max_value = 100.0
	ring.step = 2.0
	ring.value = 12.0
	ring.tooltip_text = "Перетащи ползунок или нажимай стрелки влево и вправо"
	ring.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	host._fixed(self, ring, Rect2(705, 553, 505, 40))
	ring.value_changed.connect(_turn)
	host._fixed(self, grip, Rect2(CENTER - FocusRing.CENTER, FocusRing.CENTER * 2.0))
	grip.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	grip.grabbed.connect(
		func() -> void:
			grip.setting = ring.value
			ring.grab_focus()
	)
	grip.turned.connect(func(value: float) -> void: ring.value = value)
	host._fixed(
		self,
		host._label("Вращай ободок, тяни стекло вбок или нажимай  ←  →", 15, FAINT),
		Rect2(705, 598, 530, 34)
	)
	responses = HBoxContainer.new()
	responses.add_theme_constant_override("separation", 13)
	host._fixed(self, responses, Rect2(705, 638, 520, 47))
	for words: String in ["Сначала вижу центр", "Слежу за рукавом"]:
		var reply: Button = host._button(words, _answer.bind(words))
		responses.add_child(reply)
	responses.hide()
	dwell = Timer.new()
	dwell.one_shot = true
	dwell.wait_time = 1.3
	add_child(dwell)
	dwell.timeout.connect(_share_view)
	_update_glass()


func set_muted(muted: bool) -> void:
	sound.text = "Звук выключен" if muted else "Звук включён"


func enter() -> void:
	show()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.65)
	ring.grab_focus()
	if not shared and absf(ring.value - SHARP) <= 4.0:
		dwell.start()


func leave() -> void:
	dwell.stop()
	hide()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), HOUSING)
	draw_line(Vector2(665, 100), Vector2(665, 676), Color("#32434a"), 1.0)
	if ring and ring.has_focus():
		draw_rect(ring.get_rect().grow(5.0), BRASS, false, 1.5)
	draw_line(Vector2(705, 361), Vector2(1210, 361), Color("#50615f"), 1.0)


func _draw_trim() -> void:
	trim.draw_arc(CENTER, 258, 0, TAU, 256, Color("#45545b"), 5.0, true)
	trim.draw_arc(CENTER, 263, 0, TAU, 256, Color("#82745a"), 1.5, true)
	trim.draw_arc(CENTER, 278, 0, TAU, 256, Color("#414a47"), 1.0, true)
	var angle := (ring.value / 100.0 - 0.5) * FocusRing.TRAVEL
	for i in range(96):
		var direction := Vector2.UP.rotated(angle + i * TAU / 96.0)
		var length := 9 if i % 4 == 0 else 4
		var metal := BRASS if i % 4 == 0 else Color("#768891")
		trim.draw_line(
			CENTER + direction * 269, CENTER + direction * (269 + length), metal, 1.4, true
		)
	var zero := Vector2.UP.rotated(angle)
	trim.draw_circle(CENTER + zero * 273, 3.5, BRASS, true, -1.0, true)
	var top := CENTER + Vector2.UP * 281
	trim.draw_colored_polygon(
		PackedVector2Array([top, top + Vector2(-4, -7), top + Vector2(4, -7)]), IVORY
	)


func _update_glass() -> void:
	trim.queue_redraw()
	var distance := absf(ring.value - SHARP)
	($Glass.material as ShaderMaterial).set_shader_parameter(
		"defocus", clampf(distance / 61.0, 0, 1)
	)


func _turn(value: float) -> void:
	if not grip.dragging:
		grip.setting = value
	focus_turned.emit()
	_update_glass()
	var distance := absf(ring.value - SHARP)
	if shared:
		if distance <= 4.0:
			return
		shared = false
		responses.hide()
	if distance <= 4.0:
		speech.text = "Вот… оставь кольцо так на секунду."
		if dwell.is_stopped():
			dwell.start()
		return
	dwell.stop()
	if distance < 20.0:
		_pose("curious")
		speech.text = "У центра проступила тонкая дуга. Ещё чуть-чуть."
	else:
		_pose("thinking")
		speech.text = "Пока вижу только пятно. Попробуй поймать момент, когда у него появятся края."


func _pose(mood: String) -> void:
	if portrait.texture == portraits[mood]:
		return
	portrait.texture = portraits[mood]
	if portrait_motion:
		portrait_motion.kill()
	portrait.rotation = -0.012 if mood == "curious" else 0.009
	portrait_motion = create_tween().set_trans(Tween.TRANS_SINE)
	portrait_motion.tween_property(portrait, "rotation", 0.0, 0.95)


func _share_view() -> void:
	shared = true
	focus_found.emit()
	_pose("warm")
	speech.text = "Я начинаю с середины и веду взгляд по рукаву до самого края. А ты?"
	responses.show()


func _answer(words: String) -> void:
	if words == "Сначала вижу центр":
		_pose("thinking")
		speech.text = "Мне он тоже сразу бросился в глаза. А чуть в стороне — целая россыпь огней."
	else:
		_pose("curious")
		speech.text = "Вот тут он почти теряется… а чуть дальше снова виден. Посидим ещё немного?"
	ring.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
