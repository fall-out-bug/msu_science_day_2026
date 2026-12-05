extends Node2D
## Paper recorder and optical shutter at the two ends of the cable. Both
## receive the same shaft position from the drive, even while one is out of sight.

const Pass := preload("res://night_pass.gd")
const BELL := preload("res://assets/audio/shutter-bell.wav")
const CATCH := preload("res://assets/audio/shutter-catch.wav")
const BRASS := Color("#b69b6b")
const DARK := Color("#272a29")
const LIGHT := Color("#acede0")
const LENS := Vector2(-1, -3)

var outdoors := false
var phase := ""
var _pass := 0.0
var _open := false
var _ink_length := 0.0
var _muted := false
var _strike := 0.0
var _objective := Vector2.ZERO
var _bearing := Vector2.ZERO
var _sound := AudioStreamPlayer.new()
var _bloom := GradientTexture2D.new()
var _shadow := StyleBoxFlat.new()


func _ready() -> void:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.18, 0.46, 1.0])
	ramp.colors = PackedColorArray([
		Color(1, 1, 1, 0.52), Color(1, 1, 1, 0.30),
		Color(1, 1, 1, 0.10), Color(1, 1, 1, 0)
	])
	_bloom.gradient = ramp
	_bloom.fill = GradientTexture2D.FILL_RADIAL
	_bloom.fill_from = Vector2(0.5, 0.5)
	_bloom.fill_to = Vector2(1.0, 0.5)
	_shadow.bg_color = Color.TRANSPARENT
	_shadow.shadow_color = Color(0.03, 0.035, 0.04, 0.48)
	_shadow.shadow_size = 3
	_shadow.set_corner_radius_all(14)
	add_child(_sound)
	visibility_changed.connect(_silence_hidden)
	set_process(false)


func set_pass(fraction: float) -> void:
	var next := clampf(fraction, 0.0, 1.0)
	if next == _pass:
		return
	if phase == "armed" or phase == "indexed":
		_ink_length = minf(1.0, _ink_length + fposmod(next - _pass, 1.0))
	_pass = next
	queue_redraw()


func set_optics(objective: Vector2, bearing: Vector2) -> void:
	_objective = objective
	_bearing = bearing
	queue_redraw()


func set_muted(value: bool) -> void:
	_muted = value
	if _muted:
		_sound.stop()


func _silence_hidden() -> void:
	if not is_visible_in_tree():
		_sound.stop()


func set_phase(value: String, _field: int, light := false) -> void:
	if phase == value:
		if value == "exposed" and _open != light:
			_open = light
			queue_redraw()
		return
	var initial := phase.is_empty() or (phase == "idle" and value == "exposed")
	if phase not in ["armed", "indexed"]:
		_ink_length = 0.0
	phase = value
	if phase == "idle" or phase == "armed":
		_open = false
	elif phase == "indexed":
		_open = true
	elif phase == "exposed":
		_open = light
	_strike = 1.0 if phase != "idle" and not initial else 0.0
	set_process(_strike > 0.0)
	if _strike > 0.0 and is_visible_in_tree() and not _muted:
		_sound.stream = BELL if phase == "indexed" else CATCH
		_sound.pitch_scale = 1.0 if outdoors else 0.91
		_sound.volume_db = -6.5 if outdoors else -8.0
		_sound.play()
	queue_redraw()


func _process(delta: float) -> void:
	_strike = maxf(0.0, _strike - delta * 2.5)
	queue_redraw()
	set_process(_strike > 0.0)


func _draw() -> void:
	if not outdoors:
		_draw_recorder()
		return
	var running := phase == "armed" or phase == "indexed"
	var lit := _open and phase != "idle"
	if not _objective.is_equal_approx(_bearing):
		_draw_objective()
	draw_set_transform(Vector2.ZERO, 0.054)
	# The cord actually reaches the adjacent receiver rather than ending at the case.
	var cable := PackedVector2Array([
		Vector2(9, 12), Vector2(17, 18), Vector2(27, 21), Vector2(34, 18),
		Vector2(36, 12)
	])
	draw_polyline(cable, Color("#1c1b1b"), 3.2, true)
	draw_polyline(cable, Color("#77664e"), 0.95, true)
	draw_style_box(_shadow, Rect2(-20, -17, 44, 44))
	# Oil-blackened housing with a cast sidewall and two brass mounting ears.
	draw_rect(Rect2(-24, 10, 46, 6), Color("#302f2b"))
	draw_rect(Rect2(-23, 10, 44, 1.5), BRASS.darkened(0.28))
	draw_circle(Vector2(1, 1), 18.5, Color("#332e29"), true, -1, true)
	draw_circle(LENS, 18.0, Color("#574c40"), true, -1, true)
	draw_arc(LENS, 17.4, -2.95, -0.40, 30, Color("#c2a983"), 1.6, true)
	# Stamped tick marks follow the rim of the escapement.
	for i in range(10):
		var tick := Vector2.from_angle(-2.95 + 0.36 * i)
		draw_line(LENS + tick * 15.8, LENS + tick * 17, BRASS.darkened(0.15), 0.75, true)
	draw_circle(LENS, 15.4, Color("#25292a"), true, -1, true)
	draw_arc(LENS, 14.6, -2.9, 0.70, 32, BRASS.darkened(0.26), 1.25, true)
	var shutter := (1.0 - _strike * _strike) if lit and phase == "indexed" else float(lit)
	if phase == "armed":
		shutter = _strike * _strike * 0.45
	var glass := Color("#1d3c41").lerp(Color("#426c6a"), shutter)
	draw_circle(LENS, 11.6, glass, true, -1, true)
	if lit:
		# The opal face is ground in rings; the lower edge retains the cooler blue.
		draw_texture_rect(_bloom, Rect2(LENS - Vector2(10, 11), Vector2(20, 19)),
			false, Color("#bbf9d5"))
		for radius in [4.6, 8.6]:
			draw_arc(LENS + Vector2(0, -0.5), radius, 0.1, 4.7, 24,
				Color(0.67, 0.90, 0.81, 0.6), 0.72, true)
	# Two metal leaves expose the ground glass. Their silhouettes carry the
	# same information as the bell, including on a muted device.
	for side in [-1, 1]:
		var edge: float = side * (0.6 + shutter * 9.0)
		var leaf := PackedVector2Array()
		for i in range(13):
			var a := lerpf(-PI * 0.5, PI * 0.5, i / 12.0)
			leaf.append(LENS + Vector2(side * cos(a) * 11.3, sin(a) * 11.3))
		leaf.append(LENS + Vector2(edge, 5))
		leaf.append(LENS + Vector2(edge, -5))
		draw_colored_polygon(leaf, Color("#514b3d") if side > 0 else Color("#675a45"))
		draw_line(LENS + Vector2(edge, -5), LENS + Vector2(edge, 5), BRASS, 0.9, true)
	if lit:
		draw_texture_rect(_bloom, Rect2(LENS - Vector2(54, 45), Vector2(108, 90)), false,
			Color(LIGHT, 0.48 + 0.4 * _strike))
		var throw_distance := 19.0
		draw_texture_rect(_bloom, Rect2(Vector2(throw_distance - 48, -22), Vector2(96, 46)),
			false, Color(0.65, 0.95, 0.81, 0.32))
		draw_arc(LENS + Vector2(0, -0.6), 7.3, -2.6, -1.6, 12, Color("#daffe8"), 1.35, true)
	# A bent spring and its striker sit outside the dial. At the index a tap
	# makes the spring rebound against the foot of the bell.
	var hammer := Vector2(-14 - sin(_strike * 2.4 * PI) * _strike * 3, -15)
	draw_line(Vector2(-21, 11), Vector2(-23, -5), DARK, 2.8, true)
	draw_line(Vector2(-23, -5), hammer, BRASS.darkened(0.2), 1.4, true)
	draw_circle(hammer, 2.0, BRASS, true, -1, true)
	# The external winding pointer sweeps even through the dark part of a pass.
	var angle := -2.7 + TAU * _pass if running or phase == "exposed" else -2.7
	var direction := Vector2.from_angle(angle)
	draw_line(LENS + direction * 12.5, LENS + direction * 16.8, Color("#efd092"), 2, true)
	for x in [-20.0, 18.0]:
		draw_circle(Vector2(x, 12), 1.6, BRASS, true, -1, true)
		draw_line(Vector2(x - 0.8, 12.5), Vector2(x + 0.8, 11.5), DARK, 0.8, true)

func _draw_recorder() -> void:
	draw_set_transform(Vector2.ZERO, -0.14)
	var lead := PackedVector2Array([Vector2(-11, 6), Vector2(-20, 15), Vector2(-28, 10)])
	draw_polyline(lead, Color("#242421"), 3, true)
	draw_polyline(lead, Color("#8c7856"), 0.8, true)
	draw_style_box(_shadow, Rect2(-20, -19, 42, 42))
	# Oak side cheeks hold an ivory paper strip under the spring-loaded pen.
	draw_rect(Rect2(-21, -19, 45, 37), Color("#302c29"))
	draw_rect(Rect2(-20, -19, 42, 33), Color("#72533a"))
	draw_rect(Rect2(-19, -18, 39, 2), Color("#ad8d65"))
	draw_rect(Rect2(-16, -16, 33, 30), DARK)
	var paper := PackedVector2Array([Vector2(-12, -16), Vector2(12, -16),
		Vector2(12, 12), Vector2(15, 21), Vector2(12, 23), Vector2(8, 22),
		Vector2(4, 24), Vector2(-9, 23), Vector2(-12, 13)])
	draw_colored_polygon(paper, Color("#ceb899"))
	draw_rect(Rect2(-12, -16, 24, 5), Color("#ac987a"))
	draw_rect(Rect2(-12, -12, 24, 1), Color("#f0d7b1"))
	var active := phase != "" and phase != "idle"
	var feed := _pass if active else 0.0
	for i in range(6):
		var y := 18.0 - fposmod(i * 5.0 + feed * 25.0, 30.0)
		draw_line(Vector2(-11, y), Vector2(11, y), Color(0.52, 0.39, 0.29, 0.4), 0.8)
	for x in [-7, 0, 7]:
		draw_line(Vector2(x, -10), Vector2(x, 20), Color(0.52, 0.39, 0.29, 0.28), 0.65)
	var pen_x := 6.0 if _open else -5.0
	if active:
		# The paper carries motor contacts; the reason for the trace is visible
		# from the telescope. Ink stops where the operator released the camera.
		var trace := PackedVector2Array([Vector2(pen_x, -4)])
		for i in range(1, mini(23, 1 + floori(_ink_length * 30.0))):
			var ago := i / 30.0
			var stamp := fposmod(feed - ago, 1.0)
			var x := 6.0 if stamp >= Pass.OPEN_AT else -5.0
			trace.append(Vector2(x + 0.35 * sin(i * 2.4), -4 + i))
		if trace.size() >= 2:
			draw_polyline(trace, Color("#494637"), 1.45, true)
	draw_line(Vector2(17, -10), Vector2(pen_x, -4), Color("#383b35"), 3.2, true)
	draw_line(Vector2(17, -11), Vector2(pen_x, -5), Color("#c0ab82"), 1.55, true)
	draw_circle(Vector2(17, -10), 2.5, BRASS, true, -1, true)
	if phase == "exposed":
		draw_rect(Rect2(-5, 6, 11, 8), Color("#55513f"))
		if _open:
			draw_rect(Rect2(-4, 7, 9, 6), Color("#f5d492"))
			draw_line(Vector2(-3, 12), Vector2(3, 8), Color("#575340"), 1, true)


func _draw_objective() -> void:
	# The blade swings out around a pin on the lip of the moving optical tube.
	# Its narrow side silhouette is visible against the sky beyond the hood.
	var axis := (_bearing - _objective).angle()
	draw_set_transform(_objective, axis)
	var openness := float(_open)
	if phase == "indexed":
		openness = 1.0 - _strike * _strike
	elif phase == "armed":
		openness = _strike * _strike * 0.45
	# Foreshortening leaves an oblique disk, not a head-on round badge.
	var hinge := Vector2(-1, 13)
	var tip := Vector2(-23 * openness, -17 - 8 * openness)
	var half_axis := (tip - hinge) * 0.5
	var cross_axis := half_axis.normalized().orthogonal() * lerpf(5.2, 8.5, openness)
	var center := (tip + hinge) * 0.5
	var blade := PackedVector2Array()
	for i in range(33):
		var angle := TAU * i / 32.0
		blade.append(center + half_axis * cos(angle) + cross_axis * sin(angle))
	if openness > 0.0:
		draw_line(Vector2(-2, 9), Vector2(-1, -12), Color(0.39, 0.63, 0.70, openness), 2, true)
	draw_colored_polygon(blade, Color("#525448"))
	draw_polyline(blade, Color("#342e29"), 1.45, true)
	draw_polyline(blade.slice(15, 30), Color("#bcac85"), 1.3, true)
	draw_line(tip.lerp(hinge, 0.20), tip.lerp(hinge, 0.78), Color("#665f4e"), 1.0, true)
	draw_circle(hinge, 2.5, BRASS, true, -1, true)
	draw_circle(hinge, 1.1, DARK, true, -1, true)
