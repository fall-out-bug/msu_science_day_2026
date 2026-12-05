extends Node
## The artwork is mounted in metres in the coordinate system of the survey cameras.
## The second camera renders alpha coverage of surfaces between the first camera and the walker.

const ART_VIEW := Vector2(1280, 720)
const FRAME_FRACTION := 0.965
const VALLEY := preload("res://assets/balcony/valley.webp")
const PAVING := preload("res://assets/balcony/paving.webp")
const STONE := preload("res://assets/balcony/parapet.webp")
const DOOR := preload("res://assets/balcony/doorway.webp")
const ART_MATERIAL := preload("res://terrace.gdshader")
const LIGHTS := preload("res://terrace_sky_lights.gdshader")
const WEATHER := preload("res://terrace_weather.gdshader")

var occluders: Array[ShaderMaterial] = []
var world: Node3D
var background := SubViewport.new()
var foreground := SubViewport.new()
var stage := Node3D.new()
var lenses: Array[Camera3D] = []
var lamp_material: ShaderMaterial
var paving_material: ShaderMaterial
var weather_material: ShaderMaterial
var sky_lights: ShaderMaterial


func setup(space: Node3D, panorama: TextureRect) -> void:
	world = space
	background.world_3d = World3D.new()
	foreground.world_3d = background.world_3d
	for viewport: SubViewport in [background, foreground]:
		viewport.size = Vector2i(ART_VIEW)
		viewport.transparent_bg = viewport == foreground
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(viewport)
		var lens := Camera3D.new()
		lens.cull_mask = 2 if viewport == foreground else 1
		viewport.add_child(lens)
		lens.current = true
		lenses.append(lens)
	background.add_child(stage)
	panorama.texture = background.get_texture()
	var valley_depth: float = space.depth_of(&"dome")
	_art("Mountains", VALLEY, valley_depth).render_priority = -6
	weather_material = ShaderMaterial.new()
	weather_material.shader = WEATHER
	weather_material.render_priority = -5
	_panel("ValleyMist", valley_depth, weather_material, 1)
	sky_lights = ShaderMaterial.new()
	sky_lights.shader = LIGHTS
	sky_lights.render_priority = -4
	_panel("DomeWindowsAndStars", valley_depth, sky_lights, 1)
	_build_masonry()
	var doorway := _art("Doorway", DOOR, space.depth_of(&"door"), 3)
	doorway.set_shader_parameter("is_doorway", true)
	# At each jamb the painted wall ends at a different distance from the camera.
	for site: StringName in [&"door_hinge", &"door_tip", &"inner_jamb", &"outer_jamb"]:
		doorway.set_shader_parameter(site, space.anchor(site))
	occluders.append(doorway)
	occluders.append(lamp_material)
	sync_camera()


func _art(label: String, image: Texture2D, distance: float, mask: int = 1) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = ART_MATERIAL
	material.set_shader_parameter("painting", image)
	_panel(label, distance, material, mask)
	return material


func _panel(label: String, distance: float, material: ShaderMaterial, mask: int) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.layers = mask
	var card := QuadMesh.new()
	var center := ART_VIEW * 0.5
	var top_left: Vector3 = world.on_depth(center - center / FRAME_FRACTION, distance, &"balcony")
	var bottom_right: Vector3 = world.on_depth(
		center + center / FRAME_FRACTION, distance, &"balcony"
	)
	var basis: Basis = world.camera(&"balcony").global_basis
	var diagonal := basis.inverse() * (bottom_right - top_left)
	card.size = Vector2(absf(diagonal.x), absf(diagonal.y))
	instance.mesh = card
	instance.material_override = material
	stage.add_child(instance)
	instance.global_transform = Transform3D(basis, (bottom_right + top_left) * 0.5)


func sync_camera() -> void:
	var survey: Camera3D = world.camera(&"balcony")
	for lens in lenses:
		lens.fov = survey.fov
		lens.near = survey.near
		lens.far = survey.far
		lens.global_transform = survey.global_transform


func _image_ground(uv: Vector2) -> Vector3:
	var pixel := ((uv - Vector2(0.5, 0.5)) / FRAME_FRACTION + Vector2(0.5, 0.5)) * ART_VIEW
	return world.floor_hit(pixel, &"balcony")


func _build_masonry() -> void:
	var floor_corners := PackedVector3Array()
	for uv: Vector2 in [
		Vector2(-0.02, 0.51), Vector2(1.02, 0.51), Vector2(1.02, 1.02), Vector2(-0.02, 1.02)
	]:
		floor_corners.append(_image_ground(uv))
	paving_material = _architecture("Paving", PAVING, floor_corners, -3)
	# The painted base of the parapet recedes towards the open doorway.
	var left := _image_ground(Vector2(-0.02, 0.496))
	var right := _image_ground(Vector2(1.02, 0.936))
	lamp_material = _architecture(
		"Parapet",
		STONE,
		PackedVector3Array(
			[
				left + Vector3.UP * 1.8,
				right + Vector3.UP * 1.8,
				right - Vector3.UP * 0.35,
				left - Vector3.UP * 0.35
			]
		),
		-2
	)


func _architecture(
	label: String, image: Texture2D, corners: PackedVector3Array, priority: int
) -> ShaderMaterial:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in [0, 1, 2, 0, 2, 3]:
		surface.add_vertex(corners[i])
	var material := ShaderMaterial.new()
	material.shader = ART_MATERIAL
	material.render_priority = priority
	material.set_shader_parameter("painting", image)
	var survey: Camera3D = world.camera(&"balcony")
	material.set_shader_parameter("project_painting", true)
	var projector := (
		survey.get_camera_projection() * Projection(survey.global_transform.affine_inverse())
	)
	material.set_shader_parameter("projector", projector)
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.layers = 3 if image == STONE else 1
	instance.mesh = surface.commit()
	instance.material_override = material
	stage.add_child(instance)
	return material


func set_walker(feet: Vector3) -> void:
	for material in occluders:
		material.set_shader_parameter("walker_feet", feet)
