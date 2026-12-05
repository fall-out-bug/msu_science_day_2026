extends Control

var kind := ""


func _draw() -> void:
	var centre := size / 2.0
	draw_set_transform(centre)
	var ink := Color("#b7e5df")
	match kind:
		"smooth":
			for radius in [10.0, 7.0, 4.0]:
				draw_circle(Vector2.ZERO, radius, Color(ink, 0.3), true, -1.0, true)
		"spiral":
			for direction in [1.0, -1.0]:
				var arm := PackedVector2Array()
				for index in range(22):
					var angle := index * 0.18
					arm.append(Vector2.from_angle(angle) * (2.0 + index * 0.38) * direction)
				draw_polyline(arm, ink, 1.8, true)
		"edge_on":
			draw_set_transform(centre, -0.24, Vector2(1.0, 0.27))
			draw_circle(Vector2.ZERO, 12.0, ink, true, -1.0, true)
