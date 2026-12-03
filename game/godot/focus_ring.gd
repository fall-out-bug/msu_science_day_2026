extends Control

signal turned(value: float)
signal grabbed

const TRAVEL := TAU * 2.0 / 3.0
const CENTER := Vector2(289, 289)
const RADIUS := 289.0

var setting := 12.0
var dragging := false
var on_rim := false
var previous := Vector2.ZERO


func _has_point(point: Vector2) -> bool:
	return point.distance_to(CENTER) <= RADIUS


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = event.pressed
		if dragging:
			previous = event.position - CENTER
			on_rim = previous.length() >= 222.0
			grabbed.emit()
		mouse_default_cursor_shape = CURSOR_DRAG if dragging else CURSOR_POINTING_HAND
		accept_event()
	elif dragging and event is InputEventMouseMotion:
		var point: Vector2 = event.position - CENTER
		var amount := (point.x - previous.x) / 3.0
		if on_rim:
			amount = 100.0 * previous.angle_to(point) / TRAVEL
		setting = clampf(setting + amount, 0, 100)
		previous = point
		turned.emit(setting)
		accept_event()
