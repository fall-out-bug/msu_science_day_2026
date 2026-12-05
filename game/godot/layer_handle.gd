extends Label
## Pointer handle and drop target for one row of the layer editor.

const Investigation = preload("res://investigation.gd")

var _investigation: Investigation
var _index: int
var _move_layer: Callable


func _init(investigation: Investigation, index: int, move_layer: Callable, ink: Color) -> void:
	_investigation = investigation
	_index = index
	_move_layer = move_layer
	custom_minimum_size.x = 120
	add_theme_font_size_override("font_size", 16)
	add_theme_color_override("font_color", ink)
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	set_drag_forwarding(_start_drag, _can_receive_layer, _receive_layer)


func set_reorderable(editable: bool) -> void:
	mouse_filter = MOUSE_FILTER_STOP if editable else MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = CURSOR_DRAG if editable else CURSOR_ARROW


func _start_drag(_at_position: Vector2) -> Variant:
	var architecture: String = _investigation.campaign.state.architecture
	var tail := architecture.split("-").slice(1)
	if mouse_filter != MOUSE_FILTER_STOP or _index >= tail.size():
		return null
	var layer := tail[_index]
	var preview := Label.new()
	preview.text = Investigation.LAYER_NAMES[layer]
	preview.mouse_filter = MOUSE_FILTER_IGNORE
	preview.add_theme_color_override("font_color", get_theme_color("font_color"))
	preview.add_theme_color_override("font_outline_color", Color.BLACK)
	preview.add_theme_constant_override("outline_size", 6)
	set_drag_preview(preview)
	return {
		"editor": _editor_id(),
		"architecture": architecture,
		"layer": layer,
		"index": _index,
	}


func _can_receive_layer(_at_position: Vector2, data: Variant) -> bool:
	var architecture: String = _investigation.campaign.state.architecture
	if (
		mouse_filter != MOUSE_FILTER_STOP
		or data is not Dictionary
		or data.get("editor") != _editor_id()
		or data.get("architecture") != architecture
		or data.get("index") is not int
	):
		return false
	var source: int = data.index
	var tail := architecture.split("-").slice(1)
	return (
		source >= 0
		and source < tail.size()
		and _index < tail.size()
		and source != _index
		and tail[source] == data.get("layer")
	)


func _receive_layer(_at_position: Vector2, data: Variant) -> void:
	var source: int = data.index
	_move_layer.call("move", source, _index - source)


func _editor_id() -> int:
	return get_parent().get_parent().get_instance_id()
