extends Node3D
## Metres, Y up. Both camera lenses use the fixed 1280 × 720 composition viewport.

const VIEWS := {&"room": ^"Cameras/Room", &"balcony": ^"Cameras/Balcony"}
@onready var tube: Node3D = %Tube
@onready var obstacles: Array[MeshInstance3D] = []
var rest := {}


func _ready() -> void:
	for fixture: Node in find_children("*", "MeshInstance3D"):
		if fixture.is_in_group(&"walk_obstacle"):
			obstacles.append(fixture)
	for view in VIEWS:
		rest[view] = camera(view).global_transform


func camera(view: StringName) -> Camera3D:
	return get_node(VIEWS[view])


func anchor(id: StringName) -> Vector3:
	return (get_node("%" + String(id)) as Node3D).global_position


func project_anchor(id: StringName, view: StringName = &"balcony") -> Vector2:
	return project_point(anchor(id), view)


func project_point(point: Vector3, view: StringName) -> Vector2:
	return camera(view).unproject_position(point)


func visible_site(id: StringName, view: StringName) -> bool:
	var lens := camera(view)
	var point := anchor(id)
	if not lens.is_position_in_frustum(point):
		return false
	for wall: MeshInstance3D in $Structure.get_children():
		var hit = wall.get_aabb().intersects_segment(wall.to_local(lens.global_position), wall.to_local(point))
		if hit != null:
			return false
	return true


func depth_of(id: StringName, view: StringName = &"balcony") -> float:
	var neutral: Transform3D = rest[view]
	return -(neutral.affine_inverse() * anchor(id)).z


func on_depth(pixel: Vector2, distance: float, view: StringName) -> Vector3:
	var lens := camera(view)
	var neutral: Transform3D = rest[view]
	return neutral * lens.to_local(lens.project_position(pixel, distance))


func set_gaze(view: StringName, gaze: Vector2) -> void:
	var neutral: Transform3D = rest[view]
	camera(view).global_transform = neutral.translated_local(Vector3(gaze.x * 0.045, -gaze.y * 0.017, 0))


func set_elevation(value: float) -> void:
	tube.rotation.z = deg_to_rad(-22.0 * clampf(value, -1.0, 1.0))


func floor_hit(pixel: Vector2, view: StringName) -> Variant:
	var lens := camera(view)
	return Plane(Vector3.UP, 0).intersects_ray(lens.project_ray_origin(pixel), lens.project_ray_normal(pixel))


func _footprint(surface: MeshInstance3D) -> Rect2:
	var bounds := surface.global_transform * surface.get_aabb()
	return Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)


func walkable(point: Vector3) -> bool:
	var xz := Vector2(point.x, point.z)
	for fixture in obstacles:
		if _footprint(fixture).grow(0.13).has_point(xz):
			return false
	for surface in $Floor.get_children():
		if _footprint(surface).has_point(xz):
			return true
	return false


func zone(point: Vector3) -> StringName:
	var local := ($Floor/Threshold as MeshInstance3D).to_local(point)
	return &"balcony" if local.z < 0 else &"room"


func path_between(origin: Vector3, destination: Vector3) -> PackedVector3Array:
	# The two convex floors meet only at the door. Corners give the walker
	# a way around furniture when a straight segment would cut through it.
	var points := PackedVector3Array([origin, destination, anchor(&"threshold"), anchor(&"room_entry"), anchor(&"balcony_entry")])
	for fixture in obstacles:
		var bounds := _footprint(fixture).grow(0.18)
		for x: float in [bounds.position.x, bounds.end.x]:
			for z: float in [bounds.position.y, bounds.end.y]:
				var corner := Vector3(x, 0, z)
				if walkable(corner):
					points.append(corner)
	var graph := AStar3D.new()
	for i in points.size():
		graph.add_point(i, points[i])
	for i in points.size():
		for j in range(i):
			if can_step(points[i], points[j]):
				graph.connect_points(i, j)
	if not graph.are_points_connected(0, 1) and graph.get_point_connections(0).is_empty():
		return PackedVector3Array()
	return graph.get_point_path(0, 1).slice(1)


func can_step(start: Vector3, end: Vector3) -> bool:
	# The exact wall intersection also protects the jambs on diagonal approaches.
	if zone(start) != zone(end):
		var crossing := start.lerp(end, (anchor(&"threshold").z - start.z) / (end.z - start.z))
		if not _footprint($Floor/Threshold).has_point(Vector2(crossing.x, crossing.z)):
			return false
	var steps := maxi(1, ceili(start.distance_to(end) / 0.065))
	for i in range(steps + 1):
		if not walkable(start.lerp(end, float(i) / steps)):
			return false
	return true
