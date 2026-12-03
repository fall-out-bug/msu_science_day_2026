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
	var tube := world.tube
	var texture_coordinates := PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO, Vector2(CROP.size.x, 0), CROP.size, Vector2(0, CROP.size.y)]:
		var pixel := CROP.position + corner
		# The far eyepiece and near objective set the depth along the inclined tube.
		var fraction := clampf(inverse_lerp(431, 505, pixel.x), 0, 1)
		var depth := lerpf(world.depth_of(&"eyepiece", &"room"), world.depth_of(&"objective", &"room"), fraction)
		vertices.append(tube.to_local(world.on_depth(pixel, depth, &"room")))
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
