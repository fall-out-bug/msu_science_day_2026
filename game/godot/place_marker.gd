extends Button

# The label stays clear of the object. Its fine leader ends on the object itself.
var show_leader := true
var pin := Vector2.ZERO
var accent := Color("#ebc48a")


func _ready() -> void:
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point) or pin.distance_to(point) <= 29.0


func _draw() -> void:
	if not show_leader:
		return
	var active := is_hovered() or has_focus()
	var edge := Vector2(clampf(pin.x, 6, size.x - 6), clampf(pin.y, 3, size.y - 3))
	var ink := Color(accent, 0.96 if active else 0.72)
	draw_line(edge, pin, Color("#10181ec2"), 3.0, true)
	draw_line(edge, pin, ink, 1.15, true)
	draw_circle(pin, 3.0, ink, true, -1, true)
	draw_arc(pin, 7.0 if active else 5.0, 0, TAU, 28, ink, 1.2, true)
	if active:
		draw_circle(pin, 14.0, Color(accent, 0.10), true, -1, true)
