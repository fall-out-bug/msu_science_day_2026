extends Polygon2D
## A second painted view of the same rotatable tube. Its four corners live
## in the telescope's local frame and follow the actual altitude bearing.
const Space = preload("res://observatory_space.gd")
const CROP := Rect2(423, 129, 101, 88)
var world: Space
var vertices := PackedVector3Array()
var last_rotation := INF


func _ready() -> void:
	texture = preload("res://assets/lab/room-tube.png")
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://walk_occlusion.gdshader")
	ink.set_shader_parameter("occlusion", preload("res://assets/lab/room-occlusion.svg"))
	ink.set_shader_parameter("foot_y", world.project_anchor(&"scope_stand", &"room").y)
	material = ink
	var tube := world.tube
	# Register three identifiable landmarks of the indoor illustration to the
	# same 3D tube and bearing as on the balcony, including its handedness.
	var eyecup := Vector2(431, 212)
	var objective := Vector2(505, 160)
	var bearing := Vector2(478, 210)
	var registration := Transform2D(objective - eyecup, bearing - eyecup, eyecup).affine_inverse()
	var eye := tube.to_local(world.anchor(&"eyepiece"))
	var lens := tube.to_local(world.anchor(&"objective"))
	var texture_coordinates := PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO, Vector2(CROP.size.x, 0), CROP.size, Vector2(0, CROP.size.y)]:
		var weights := registration * (CROP.position + corner)
		vertices.append(eye + (lens - eye) * weights.x - eye * weights.y)
		texture_coordinates.append(corner)
	uv = texture_coordinates
	_refresh()


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_refresh()


func _refresh() -> void:
	var tube := world.tube
	if tube.rotation.z == last_rotation:
		return
	last_rotation = tube.rotation.z
	var screen := PackedVector2Array()
	for vertex in vertices:
		screen.append(world.project_point(tube.to_global(vertex), &"room"))
	polygon = screen
