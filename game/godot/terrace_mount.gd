extends Node2D
## The bearing and the optical tube share their rigid transform with the room view.
## Build a relief of the illustrated tube from measured depths along its optical axis.
const TRIPOD := preload("res://assets/balcony/tripod.webp")
const TUBE := preload("res://assets/balcony/optical-tube.png")
const CROP := Vector2(1090, 245)
const BEARING := Vector2(1258, 413)
const PRINT_SIZE := Vector2(1672, 941)
# Lens and bearing distance used when registering the original painted plate.
const FOCAL_PIXELS := 750.0
const BEARING_DISTANCE := 3.63577
const ART_SCALE := Vector2(1280.0 / 1672.0, 720.0 / 941.0) / 0.965
const STATIONS := {1120: &"objective", 1258: &"telescope", 1370: &"rear_cell", 1411: &"eyepiece"}
const TRAVEL := 22.0

var world: Node3D
var tube := MeshInstance3D.new()
var tripod := MeshInstance3D.new()
var tripod_center: Vector3
var joint: Node3D
var objective: Vector3
var rear_cell: Vector3


func build(stage: Node3D) -> void:
	joint = world.tube
	objective = joint.to_local(world.anchor(&"objective"))
	rear_cell = joint.to_local(world.anchor(&"rear_cell"))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := CROP.x
	var finish := start + TUBE.get_width()
	var stations: Array = [start] + STATIONS.keys() + [finish]
	for i in range(stations.size() - 1):
		var left: float = stations[i]
		var right: float = stations[i + 1]
		var left_depth := _plate_depth(STATIONS.get(int(left), &"objective"))
		var right_depth := _plate_depth(STATIONS.get(int(right), &"eyepiece"))
		# Small strips keep linear UV interpolation subpixel over the sloping surface.
		var strips := ceili((right - left) / 16.0)
		for j in strips:
			for corner: Vector2 in [
				Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN
			]:
				var fraction := (j + corner.x) / strips
				var x := lerpf(left, right, fraction)
				var depth := lerpf(left_depth, right_depth, fraction)
				var art := Vector2(x, CROP.y + TUBE.get_height() * corner.y)
				surface.set_uv((art - CROP) / TUBE.get_size())
				surface.add_vertex(_plate_vertex(art, depth))
	tube.mesh = surface.commit()
	_illustrate(stage, tube, "OpticalTube", TUBE, 1)
	var bearing_card := QuadMesh.new()
	bearing_card.size = PRINT_SIZE * ART_SCALE * BEARING_DISTANCE / FOCAL_PIXELS
	tripod.mesh = bearing_card
	tripod_center = _plate_vertex(PRINT_SIZE * 0.5, BEARING_DISTANCE)
	_illustrate(stage, tripod, "BearingAndTripod", TRIPOD, 0)
	project_tube()
	var leg_depths := Vector3.ZERO
	var tips := [Vector2(1140, 842), Vector2(1283, 806), Vector2(1418, 854)]
	var lens: Camera3D = world.camera(&"balcony")
	for i in tips.size():
		var toe := tripod.to_global(Vector3(
			(tips[i].x - PRINT_SIZE.x * 0.5) * ART_SCALE.x,
			(PRINT_SIZE.y * 0.5 - tips[i].y) * ART_SCALE.y, 0
		) * BEARING_DISTANCE / FOCAL_PIXELS)
		var floor_point: Vector3 = world.floor_hit(world.project_point(toe, &"balcony"), &"balcony")
		leg_depths[i] = lens.to_local(floor_point).z - lens.to_local(toe).z
	tripod.material_override.set_shader_parameter("leg_depths", leg_depths)


func _plate_depth(site: StringName) -> float:
	return BEARING_DISTANCE - joint.to_local(world.anchor(site)).z


func _plate_vertex(texel: Vector2, distance: float) -> Vector3:
	# Unproject the source painting into the bearing's local coordinate frame once.
	# Moving the station afterwards carries its whole illustration with it.
	var texel_ray := (texel - PRINT_SIZE * 0.5) * ART_SCALE / FOCAL_PIXELS
	var bearing_ray := (BEARING - PRINT_SIZE * 0.5) * ART_SCALE / FOCAL_PIXELS
	var xy := texel_ray * distance - bearing_ray * BEARING_DISTANCE
	return Vector3(xy.x, -xy.y, BEARING_DISTANCE - distance)


func _illustrate(
	stage: Node3D, model: MeshInstance3D, label: String, image: Texture2D, priority: int
) -> void:
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://terrace.gdshader")
	ink.set_shader_parameter("painting", image)
	ink.set_shader_parameter("is_tripod", image == TRIPOD)
	ink.render_priority = priority
	model.material_override = ink
	model.layers = 3
	model.name = label
	stage.add_child(model)


func project_tube() -> void:
	tube.global_transform = joint.global_transform
	tripod.global_transform = joint.get_parent_node_3d().global_transform.translated_local(
		tripod_center
	)


func pivot_point() -> Vector2:
	return world.project_anchor(&"telescope")


func eyepiece_point() -> Vector2:
	return world.project_anchor(&"eyepiece")


func objective_point() -> Vector2:
	return world.project_anchor(&"objective")


func elevation_for_point(point: Vector2) -> float:
	# Fit the actual projected axis of this inclined tube to the selected patch of sky.
	var lower := -1.0
	var upper := 1.0
	for i in 12:
		var a := lerpf(lower, upper, 1.0 / 3.0)
		var b := lerpf(lower, upper, 2.0 / 3.0)
		if _aim_error(a, point) < _aim_error(b, point):
			upper = b
		else:
			lower = a
	return (lower + upper) * 0.5


func _aim_error(elevation: float, point: Vector2) -> float:
	var base: Transform3D = joint.get_parent_node_3d().global_transform
	var pose := base.rotated_local(Vector3.BACK, deg_to_rad(-TRAVEL * elevation))
	var front: Vector2 = world.project_point(pose * objective, &"balcony")
	var back: Vector2 = world.project_point(pose * rear_cell, &"balcony")
	return absf((front - back).angle_to(point - back))
