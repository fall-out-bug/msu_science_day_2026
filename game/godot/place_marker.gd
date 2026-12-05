extends Button
## The object is always clickable. The name card unfolds beside it on hover,
## keyboard focus, or a request to show all places in the current room.

var show_leader := true:
	set(value):
		show_leader = value
		_ink.queue_redraw()
var pin := Vector2.ZERO:
	set(value):
		if not pin.is_equal_approx(value):
			pin = value
			_ink.queue_redraw()
var accent := Color("#ebc48a")
var _ink := Node2D.new()
var _show_all := false
var _expanded := false


func _ready() -> void:
	add_to_group(&"place_markers")
	add_child(_ink)
	_ink.draw.connect(_draw_marker)
	mouse_entered.connect(_update_card)
	mouse_exited.connect(_update_card)
	focus_entered.connect(_update_card)
	focus_exited.connect(_update_card)
	_update_card()


func reveal(value: bool) -> void:
	_show_all = value
	_update_card()


func _update_card() -> void:
	_expanded = _show_all or is_hovered() or has_focus()
	# self_modulate leaves the child which draws the pin fully legible.
	self_modulate.a = 1.0 if _expanded else 0.0
	_ink.queue_redraw()


func _has_point(point: Vector2) -> bool:
	if point.distance_to(pin) <= 23.0:
		return true
	if not _expanded:
		return false
	if Rect2(Vector2.ZERO, size).has_point(point):
		return true
	# Keep the card open as the mouse travels from the object to its name.
	var edge := pin.clamp(Vector2.ZERO, size)
	return Geometry2D.get_closest_point_to_segment(point, pin, edge).distance_to(point) <= 8.0


func _draw_marker() -> void:
	if not show_leader:
		return
	var dot := pin + Vector2(11, -11)
	var edge := Vector2(clampf(dot.x, 6, size.x - 6), clampf(dot.y, 3, size.y - 3))
	if _expanded:
		_ink.draw_line(edge, dot, Color("#10181ec2"), 3.0, true)
		_ink.draw_line(edge, dot, Color(accent, 0.87), 1.15, true)
	_ink.draw_circle(dot, 5.2 if _expanded else 4.0, Color("#18252acc"), true, -1, true)
	_ink.draw_circle(dot, 2.0 if _expanded else 1.5, Color(accent, 0.9), true, -1, true)
	_ink.draw_arc(dot, 6.6 if _expanded else 4.7, 0, TAU, 22,
		Color(accent, 0.92 if _expanded else 0.78), 1.0, true)
