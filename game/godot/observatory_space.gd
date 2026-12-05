extends Node3D
## Metres, Y up. Both camera lenses use the fixed 1280 × 720 composition viewport.

const VIEWS := {&"room": ^"Cameras/Room", &"balcony": ^"Cameras/Balcony"}
# Navigation uses the X/Z floor plan in metres. Bake body clearance into the
# shared surface once so click routes and individual keyboard steps agree.
const BODY_RADIUS := 0.21
var rest := {}
var obstacles: Array[MeshInstance3D] = []
var floor_map: RID
var floor_region: RID
@onready var tube: Node3D = %Tube


func _ready() -> void:
	for fixture: Node in find_children("*", "MeshInstance3D"):
		if fixture.is_in_group(&"walk_obstacle"):
			obstacles.append(fixture)
	for view in VIEWS:
		rest[view] = camera(view).global_transform
	_build_walk_surface()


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
	if _in_sight(anchor(id), lens):
		return true
	# A narrow stile can cover the optical centre while the adjoining rear
	# housing remains visible and identifies the eyepiece action.
	return id == &"eyepiece" and _in_sight(anchor(&"rear_cell"), lens)


func _in_sight(point: Vector3, lens: Camera3D) -> bool:
	if not lens.is_position_in_frustum(point):
		return false
	for wall: MeshInstance3D in $Structure.get_children():
		var hit = wall.get_aabb().intersects_segment(
			wall.to_local(lens.global_position), wall.to_local(point)
		)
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
	camera(view).global_transform = neutral.translated_local(
		Vector3(gaze.x * 0.045, -gaze.y * 0.017, 0)
	)


func set_elevation(value: float) -> void:
	tube.rotation.z = deg_to_rad(-22.0 * clampf(value, -1.0, 1.0))


func floor_hit(pixel: Vector2, view: StringName) -> Variant:
	var lens := camera(view)
	return Plane(Vector3.UP, 0).intersects_ray(
		lens.project_ray_origin(pixel), lens.project_ray_normal(pixel)
	)


# An opaque desk or console above the clicked ground intercepts the eye ray.
# Floor navigation alone cannot distinguish the object from a path behind it.
func pick_floor(pixel: Vector2, view: StringName) -> Variant:
	var point = floor_hit(pixel, view)
	if point == null or not walkable(point):
		return null
	var eye := camera(view).global_position
	if zone(point) != view:
		var sill := anchor(&"threshold")
		var at_door: Variant = Plane(Vector3.BACK, sill.z).intersects_segment(eye, point)
		if (
			at_door == null
			or not Geometry2D.is_point_in_polygon(_xz(at_door), _outline($Floor/Threshold))
		):
			return null
	for fixture in obstacles:
		if (
			fixture.get_aabb().intersects_segment(fixture.to_local(eye), fixture.to_local(point))
			!= null
		):
			return null
	return point


func _outline(mesh: MeshInstance3D) -> PackedVector2Array:
	var box := mesh.get_aabb()
	var outline := PackedVector2Array()
	# Corners around the bottom face, in winding order, including door rotation.
	for corner: int in [0, 4, 5, 1]:
		outline.append(_xz(mesh.to_global(box.get_endpoint(corner))))
	return outline


func _build_walk_surface() -> void:
	var source := NavigationMeshSourceGeometryData2D.new()
	source.add_traversable_outline(_outline($Floor/Room))
	var terrace: CSGPolygon3D = $Floor/Balcony
	var deck := PackedVector2Array()
	for vertex in terrace.polygon:
		deck.append(_xz(terrace.to_global(Vector3(vertex.x, vertex.y, 0))))
	source.add_traversable_outline(deck)
	source.add_traversable_outline(_outline($Floor/Threshold))
	for fixture in obstacles:
		source.add_obstruction_outline(_outline(fixture))
	for jamb: MeshInstance3D in [$Structure/WestDoorpost, $Structure/EastDoorpost]:
		source.add_obstruction_outline(_outline(jamb))
	var nav_surface := NavigationPolygon.new()
	nav_surface.cell_size = 0.01
	nav_surface.agent_radius = BODY_RADIUS
	NavigationServer2D.bake_from_source_geometry_data(nav_surface, source)
	floor_map = NavigationServer2D.map_create()
	NavigationServer2D.map_set_use_async_iterations(floor_map, false)
	NavigationServer2D.map_set_cell_size(floor_map, nav_surface.cell_size)
	NavigationServer2D.map_set_use_edge_connections(floor_map, false)
	floor_region = NavigationServer2D.region_create()
	NavigationServer2D.region_set_navigation_polygon(floor_region, nav_surface)
	NavigationServer2D.region_set_map(floor_region, floor_map)
	NavigationServer2D.map_set_active(floor_map, true)
	NavigationServer2D.map_force_update(floor_map)


func _exit_tree() -> void:
	if floor_region.is_valid():
		NavigationServer2D.free_rid(floor_region)
	if floor_map.is_valid():
		NavigationServer2D.free_rid(floor_map)


func _xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


func walkable(point: Vector3) -> bool:
	var xz := _xz(point)
	return NavigationServer2D.map_get_closest_point(floor_map, xz).distance_to(xz) < 0.001


func zone(point: Vector3) -> StringName:
	return &"balcony" if point.z < anchor(&"threshold").z else &"room"


func path_between(origin: Vector3, destination: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	if not walkable(origin) or not walkable(destination):
		return result
	if origin.distance_to(destination) < 0.001:
		return PackedVector3Array([destination])
	var goals := PackedVector3Array()
	if zone(origin) != zone(destination):
		# Follow the open leaf to its landing before turning across the terrace.
		var landing := anchor(&"balcony_entry")
		if origin.z < landing.z:
			goals.append(landing)
		goals.append(anchor(&"threshold"))
		if destination.z < landing.z:
			goals.append(landing)
	goals.append(destination)
	var start := _xz(origin)
	for goal in goals:
		var end := _xz(goal)
		if start.is_equal_approx(end):
			continue
		var path := NavigationServer2D.map_get_path(floor_map, start, end, true)
		if path.is_empty() or path[-1].distance_to(end) > 0.001:
			return PackedVector3Array()
		for corner in path.slice(1):
			result.append(Vector3(corner.x, 0, corner.y))
		start = end
	return result


func keyboard_step(start: Vector3, motion: Vector3) -> Vector3:
	# Slide along a jamb or bench when a diagonal step meets its side.
	var nearest := NavigationServer2D.map_get_closest_point(floor_map, _xz(start + motion))
	var end := Vector3(nearest.x, 0, nearest.y)
	if start.is_equal_approx(end) or not can_step(start, end):
		return start
	return end


func can_step(start: Vector3, end: Vector3) -> bool:
	if not walkable(start) or not walkable(end):
		return false
	if start.is_equal_approx(end):
		return true
	# Check the whole segment, including a long frame or a diagonal at a jamb.
	var route := NavigationServer2D.map_get_path(floor_map, _xz(start), _xz(end), true)
	if route.is_empty() or route[-1].distance_to(_xz(end)) > 0.001:
		return false
	for corner in route:
		if (
			Geometry2D.get_closest_point_to_segment(corner, _xz(start), _xz(end)).distance_to(
				corner
			)
			> 0.001
		):
			return false
	return true
