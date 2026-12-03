extends Node2D

## The painted bearing and tripod stay in the panorama. The optical tube,
## saddle, retaining rings and diagonal eyepiece move together around the bearing.
const TUBE := preload("res://assets/balcony/optical-tube.png")
const ART_SIZE := Vector2(1672, 941)
const VIEW_SIZE := Vector2(1280, 720)
const PANORAMA_ZOOM := 0.965
const ART_SCALE := VIEW_SIZE / ART_SIZE / PANORAMA_ZOOM
const TUBE_CROP := Vector2(1090, 245)
const BEARING := Vector2(1258, 413)
const OBJECTIVE := Vector2(1120, 280)
const EYEPIECE := Vector2(1411, 416)
const REAR_CELL := Vector2(1370, 441)
const TRAVEL := 22.0

var elevation := 0.0
var saddle := Node2D.new()


func _ready() -> void:
	saddle.position = pivot_point()
	add_child(saddle)
	var tube := Sprite2D.new()
	tube.texture = TUBE
	tube.centered = false
	tube.position = (TUBE_CROP - BEARING) * ART_SCALE
	tube.scale = ART_SCALE
	saddle.add_child(tube)
	set_elevation(elevation)


func set_elevation(value: float) -> void:
	elevation = clampf(value, -1.0, 1.0)
	saddle.rotation = deg_to_rad(TRAVEL * elevation)


func pivot_point() -> Vector2:
	return (BEARING - ART_SIZE * 0.5) * ART_SCALE + VIEW_SIZE * 0.5


func eyepiece_point() -> Vector2:
	return pivot_point() + ((EYEPIECE - BEARING) * ART_SCALE).rotated(saddle.rotation)


func objective_point() -> Vector2:
	return pivot_point() + ((OBJECTIVE - BEARING) * ART_SCALE).rotated(saddle.rotation)


## The diagonal eyepiece tilts away from the tube's optical axis.
func elevation_for_point(point: Vector2) -> float:
	var to_target := point - pivot_point()
	if to_target.length_squared() < 1.0:
		return elevation
	var direction := ((OBJECTIVE - REAR_CELL) * ART_SCALE).normalized()
	var objective_arm := (OBJECTIVE - BEARING) * ART_SCALE
	# Rotating around the bearing also moves the optical axis sideways.
	var offset := direction.cross(objective_arm)
	var wanted := to_target.angle() - asin(clampf(offset / to_target.length(), -1.0, 1.0))
	return clampf(rad_to_deg(angle_difference(direction.angle(), wanted)) / TRAVEL, -1.0, 1.0)
