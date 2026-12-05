extends Control
## Compare the displayed RGB values at two locations on the archived image.

signal measured(pair: Array)
signal message(text: String)

var picture: Texture2D
var pixels: Image
var points: Array = []
var cursor := Vector2(0.5, 0.5)


func setup(texture: Texture2D, saved: Array) -> void:
	picture = texture
	pixels = texture.get_image()
	points = saved.duplicate(true)
	custom_minimum_size = Vector2(590, 330)
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _area() -> Rect2:
	var scale_factor := minf(size.x / picture.get_width(), size.y / picture.get_height())
	var extent := picture.get_size() * scale_factor
	return Rect2((size - extent) * 0.5, extent)


func _draw() -> void:
	var area := _area()
	draw_texture_rect(picture, area, false)
	for i in points.size():
		var at := area.position + Vector2(points[i][0], points[i][1]) * area.size
		var hue := Color("#ffd487") if i == 0 else Color("#86e2d0")
		draw_arc(at, 8, 0, TAU, 28, Color.BLACK, 4, true)
		draw_arc(at, 8, 0, TAU, 28, hue, 2, true)
		draw_string(
			ThemeDB.fallback_font,
			at + Vector2(11, -7),
			"А" if i == 0 else "Б",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			18,
			hue
		)
	if has_focus() and points.size() < 2:
		var at := area.position + cursor * area.size
		draw_line(at - Vector2(11, 0), at + Vector2(11, 0), Color.WHITE, 2)
		draw_line(at - Vector2(0, 11), at + Vector2(0, 11), Color.WHITE, 2)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var area := _area()
		if area.has_point(event.position):
			cursor = (event.position - area.position) / area.size
			grab_focus()
			_mark()
		accept_event()
	elif event is InputEventKey and event.pressed:
		var movements := {
			KEY_LEFT: Vector2.LEFT,
			KEY_RIGHT: Vector2.RIGHT,
			KEY_UP: Vector2.UP,
			KEY_DOWN: Vector2.DOWN
		}
		if event.keycode in movements:
			cursor = (cursor + movements[event.keycode] * 0.025).clamp(Vector2.ZERO, Vector2.ONE)
			queue_redraw()
		elif event.is_action_pressed("ui_accept"):
			_mark()
		else:
			return
		accept_event()


func _mark() -> void:
	if points.size() == 2 or pixels == null:
		return
	if points.size() == 1 and _pixel_at(cursor) == _pixel_at(Vector2(points[0][0], points[0][1])):
		message.emit("Выбери другую точку для сравнения.")
		return
	points.append([cursor.x, cursor.y])
	if points.size() == 2:
		measured.emit(points.duplicate(true))
	message.emit(readout())
	queue_redraw()


func _pixel_at(point: Vector2) -> Vector2i:
	return Vector2i(point * Vector2(pixels.get_size())).clamp(
		Vector2i.ZERO, pixels.get_size() - Vector2i.ONE
	)


func _brightness(point: Array) -> int:
	var color := pixels.get_pixelv(_pixel_at(Vector2(point[0], point[1])))
	return roundi((color.r8 + color.g8 + color.b8) / 3.0)


func readout() -> String:
	if pixels == null:
		return "Пиксели снимка недоступны."
	if points.is_empty():
		return "Поставь точку А в светлой области галактики."
	var a := _brightness(points[0])
	if points.size() == 1:
		return "А · %d из 255. Теперь поставь точку Б ближе к краю." % a
	var b := _brightness(points[1])
	return "А · %d     Б · %d\nРазница · %d из 255." % [a, b, absi(a - b)]


func retry() -> void:
	points = []
	message.emit(readout())
	queue_redraw()
	grab_focus()
