extends Control
## The offline atlas. Add this scene as an overlay to keep the room underneath.

signal object_selected(id: String)
signal target_collected(id: String)
signal workbench_requested
signal closed

const ASSETS := "res://assets/generated/sky/"
const INK := Color("#eef4fa")
const MUTED := Color("#acc2d6")
const TEAL := Color("#86e2d0")
const GOLD := Color("#ffd487")
const MARKER_SIZE := 30.0

@export var task_ids := PackedStringArray()
@export var found_ids := PackedStringArray()
@export var show_tasks := true
var page_title := "Карта звёздного неба"
var return_title := "В комнату"
var collect_title := "Добавить в выборку"


class Atlas:
	extends Control
	var ra := 180.0
	var dec := 0.0
	var zoom := 2.6
	var texture: Texture2D
	var stars: Array
	var constellations: Array

	func aim() -> Vector2:
		if size.x >= 701.0 and size.y <= 500.0:
			return size * Vector2(0.72, 0.55)
		if size.x < 700.0:
			return size * Vector2(0.55, 0.4)
		return size * 0.5

	func project(right_ascension: float, declination: float) -> Vector2:
		var delta_ra := fposmod(right_ascension - ra + 180.0, 360.0) - 180.0
		return aim() - Vector2(delta_ra, declination - dec) * zoom

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#050d1c"))
		if texture == null:
			return
		# Plate carrée. The NASA texture has increasing RA to the left.
		var world := 360.0 * zoom
		var left := aim().x - fposmod(180.0 - ra, 360.0) * zoom
		var top := aim().y - (90.0 - dec) * zoom
		var tile_x := fposmod(left, world) - world
		while tile_x < size.x:
			draw_texture_rect(
				texture,
				Rect2(tile_x, top, world, world * 0.5),
				false,
				Color(0.76, 0.78, 0.88, 0.68)
			)
			tile_x += world

		var viewport := Rect2(Vector2.ZERO, size).grow(4.0)
		for star: Array in stars:
			var point := project(star[0], star[1])
			if viewport.has_point(point):
				var radius := clampf(2.6 - (float(star[2]) + 1.5) * 0.38, 0.45, 2.7)
				var color := Color("#fff7d4") if float(star[2]) < 1.2 else Color("#dceaff")
				color.a = clampf(0.38 + (5.5 - float(star[2])) * 0.08, 0.0, 1.0)
				draw_circle(point, radius, color, true, -1.0, true)

		var line_color := Color("#7299c386")
		for constellation: Dictionary in constellations:
			for line: Array in constellation["lines"]:
				for index in range(1, line.size()):
					var a := project(line[index - 1][0], line[index - 1][1])
					var b := project(line[index][0], line[index][1])
					if absf(a.x - b.x) < world * 0.5:
						draw_line(a, b, line_color, 1.0, true)
			var label_point := project(constellation["ra"], constellation["dec"])
			if viewport.has_point(label_point):
				draw_string(
					get_theme_default_font(),
					label_point + Vector2(5, -4),
					constellation["name"],
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					13,
					Color("#afc3df")
				)


var _manifest: Dictionary
var _task_records: Dictionary
var _map_cards: Array
var _surface: Atlas
var _markers: Control
var _task_panel: VBoxContainer
var _workbench_button: Button
var _coords: Label
var _selection: Label
var _page: MarginContainer
var _modal: ColorRect
var _resume_focus: Control
var _dragging := false
var _camera_initialized := false


func _ready() -> void:
	_build_page()
	var path := ASSETS + "manifest.json"
	var expected := FileAccess.get_file_as_string(ASSETS + "manifest.sha256").strip_edges()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if expected.is_empty() or FileAccess.get_sha256(path) != expected or not parsed is Dictionary:
		_page.get_child(0).add_child(_label("Не удалось открыть пакет карты неба.", 23, GOLD))
		return
	_manifest = parsed
	if _manifest.get("schemaVersion") != 1 or _manifest.get("coordinateSystem") != "ICRF/J2000":
		_page.get_child(0).add_child(_label("Эта версия карты не поддерживается.", 23, GOLD))
		return
	var texture := _texture(_manifest["texture"]["file"])
	if texture == null:
		_page.get_child(0).add_child(_label("Не удалось открыть подложку карты неба.", 23, GOLD))
		return
	for target: Dictionary in _manifest["taskTargets"]:
		_task_records[target["id"]] = target
	if task_ids.is_empty():
		task_ids = PackedStringArray(_manifest["taskIds"])
	_map_cards = _manifest["galaxies"] + _manifest["discoveries"]
	if show_tasks:
		var mapped_ids := {}
		for card: Dictionary in _map_cards:
			mapped_ids[card["id"]] = true
		for id: String in task_ids:
			if not mapped_ids.has(id) and _task_records.has(id):
				_map_cards.append(_task_records[id])
	_build_atlas(texture)
	_surface_resized.call_deferred()


func _build_page() -> void:
	var background := ColorRect.new()
	background.color = Color("#0a1623")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_page = MarginContainer.new()
	add_child(_page)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		_page.add_theme_constant_override("margin_" + edge, 20)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	_page.add_child(page)

	var header := HBoxContainer.new()
	page.add_child(header)
	var heading := _label(page_title, 30)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	header.add_child(_button(return_title, _close_map))


func _build_atlas(texture: Texture2D) -> void:
	var page := _page.get_child(0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(row)

	_surface = Atlas.new()
	_surface.texture = texture
	_surface.stars = _manifest["stars"]
	_surface.constellations = _manifest["constellations"]
	_surface.clip_contents = true
	_surface.focus_mode = Control.FOCUS_ALL
	_surface.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_surface.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_surface.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_surface.gui_input.connect(_pan_with_mouse)
	_surface.resized.connect(_surface_resized)
	row.add_child(_surface)
	_markers = Control.new()
	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.add_child(_markers)
	_markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = 280
	row.add_child(scroll)
	var sidebar := VBoxContainer.new()
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar.add_theme_constant_override("separation", 11)
	scroll.add_child(sidebar)

	_add_navigation(sidebar)
	_task_panel = VBoxContainer.new()
	_task_panel.add_theme_constant_override("separation", 7)
	sidebar.add_child(_task_panel)
	if show_tasks:
		_refresh_tasks()
	_selection = _label("Выбери точку на карте.", 15, TEAL)
	sidebar.add_child(_selection)

	var footer := HBoxContainer.new()
	_coords = _label("", 15, TEAL)
	_coords.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coords.autowrap_mode = TextServer.AUTOWRAP_OFF
	footer.add_child(_coords)
	var credit := _label(
		"NASA SVS / Ernie Wright · HYG v4.1 (CC BY-SA 4.0) · Stellarium · ICRS/J2000", 14, MUTED
	)
	credit.autowrap_mode = TextServer.AUTOWRAP_OFF
	footer.add_child(credit)
	page.add_child(footer)


func _add_navigation(sidebar: VBoxContainer) -> void:
	var controls := HBoxContainer.new()
	var zoom_button_size := Vector2(36, 36)
	var zoom_out := _button("−", _zoom_camera.bind(0.8), false)
	var zoom_in := _button("+", _zoom_camera.bind(1.25), false)
	zoom_out.custom_minimum_size = zoom_button_size
	zoom_in.custom_minimum_size = zoom_button_size
	controls.add_child(zoom_out)
	controls.add_child(zoom_in)
	controls.add_child(_button("Всё небо", _open_all_sky))
	sidebar.add_child(controls)
	sidebar.add_child(
		_label("Тяни карту мышью или двигай стрелками. Колесо и +/− меняют масштаб.", 15, MUTED)
	)
	sidebar.add_child(_button(_manifest["allSky"]["title"], _open_unplaced))


func _refresh_tasks() -> void:
	for child: Node in _task_panel.get_children():
		_task_panel.remove_child(child)
		child.queue_free()
	var count := 0
	for id: String in task_ids:
		if id in found_ids and _task_records.has(id):
			count += 1
	_task_panel.add_child(_label("Снимки задания · %d из %d" % [count, task_ids.size()], 20, GOLD))
	if count == task_ids.size():
		_workbench_button = _button("К рабочему столу", _open_workbench)
		_task_panel.add_child(_workbench_button)
		_workbench_button.grab_focus()
	else:
		_task_panel.add_child(
			_label(
				(
					"Ника хочет узнать, сможет ли модель различать галактики по форме. "
					+ "Собери четыре снимка для обучения. Их отмечают золотые метки."
				),
				15,
				MUTED
			)
		)
	for id: String in task_ids:
		if not _task_records.has(id):
			continue
		var target := _task_records[id] as Dictionary
		var text: String = target["name"]
		if id in found_ids:
			text += " · в выборке"
		_task_panel.add_child(_button(text, _aim_at_target.bind(target)))


func _surface_resized() -> void:
	if not is_instance_valid(_coords) or _surface.size.x < 40.0 or _surface.size.y < 40.0:
		return
	if _camera_initialized:
		_camera_changed()
	else:
		_open_all_sky()


func _open_all_sky() -> void:
	var focus_target: Control = _surface
	if not _camera_initialized and is_instance_valid(_workbench_button):
		focus_target = _workbench_button
	_camera_initialized = true
	_surface.ra = 180.0
	_surface.dec = 0.0
	var pivot := _surface.aim()
	var width := minf(pivot.x, _surface.size.x - pivot.x) * 2.0
	var height := minf(pivot.y, _surface.size.y - pivot.y) * 2.0
	_surface.zoom = maxf(0.7, minf((width - 40.0) / 360.0, (height - 40.0) / 180.0))
	_camera_changed()
	focus_target.grab_focus()


func _camera_changed() -> void:
	if (
		not is_instance_valid(_markers)
		or not is_instance_valid(_coords)
		or _surface.size.x <= MARKER_SIZE
		or _surface.size.y <= MARKER_SIZE
	):
		return
	_coords.text = "RA %.2f°   Dec %+.2f°   ×%.2f" % [_surface.ra, _surface.dec, _surface.zoom]
	_surface.queue_redraw()
	var previous := get_viewport().gui_get_focus_owner()
	var focus_ids: Array = []
	if is_instance_valid(previous) and previous.get_parent() == _markers:
		focus_ids = previous.get_meta("object_ids", [])
	for child: Node in _markers.get_children():
		_markers.remove_child(child)
		child.queue_free()

	var groups: Array[Dictionary] = []
	var viewport := Rect2(Vector2.ZERO, _surface.size).grow(-MARKER_SIZE * 0.5)
	for card: Dictionary in _map_cards:
		var point := _surface.project(card["ra"], card["dec"])
		if not viewport.has_point(point):
			continue
		var group: Dictionary = {}
		for candidate: Dictionary in groups:
			if point.distance_to(candidate["point"]) < MARKER_SIZE + 5.0:
				group = candidate
				break
		if group.is_empty():
			groups.append({"point": point, "cards": [card]})
		else:
			group["cards"].append(card)

	var deferred_focus: Button
	for group: Dictionary in groups:
		var cards := group["cards"] as Array
		var names := PackedStringArray()
		var ids: Array = []
		var has_task_snapshot := false
		for card: Dictionary in cards:
			names.append(_title(card))
			ids.append(card["id"])
			has_task_snapshot = has_task_snapshot or not _collectable_id(card).is_empty()
		var marker := "●" if cards.size() == 1 else str(cards.size())
		var hint := " · ".join(names)
		if has_task_snapshot:
			marker = "◆" if cards.size() == 1 else "◇"
			hint = "Снимок задания · " + hint
		var button := _button(marker, _open_group.bind(cards), false)
		if has_task_snapshot:
			button.add_theme_color_override("font_color", GOLD)
			button.add_theme_stylebox_override(
				"normal", _style(Color("#43361e"), GOLD, 2, 6, false)
			)
			button.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, INK, 3, 2, false))
		button.tooltip_text = hint
		button.set_meta("object_ids", ids)
		_markers.add_child(button)
		button.position = Vector2(group["point"]) - Vector2.ONE * (MARKER_SIZE * 0.5)
		button.size = Vector2.ONE * MARKER_SIZE
		button.focus_entered.connect(_show_marker_name.bind(hint))
		button.mouse_entered.connect(_show_marker_name.bind(hint))
		if not focus_ids.is_empty() and focus_ids[0] in ids:
			deferred_focus = button
	if deferred_focus != null:
		deferred_focus.grab_focus()
	elif not focus_ids.is_empty():
		_surface.grab_focus()


func _show_marker_name(hint: String) -> void:
	_selection.text = hint


func _pan_with_mouse(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			_zoom_camera(1.18 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18)
			_surface.accept_event()
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			_dragging = event.pressed
			if _dragging:
				_surface.grab_focus()
			_surface.accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_move_camera(event.relative / _surface.zoom)
		_surface.accept_event()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey and event.pressed):
		return
	if event.keycode == KEY_ESCAPE:
		if is_instance_valid(_modal):
			_close_card()
		else:
			_close_map()
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_modal) or not is_instance_valid(_surface):
		return
	var step := (80.0 if event.shift_pressed else 28.0) / _surface.zoom
	match event.keycode:
		KEY_LEFT:
			_move_camera(Vector2(-step, 0))
		KEY_RIGHT:
			_move_camera(Vector2(step, 0))
		KEY_UP:
			_move_camera(Vector2(0, step))
		KEY_DOWN:
			_move_camera(Vector2(0, -step))
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
			_zoom_camera(1.25)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom_camera(0.8)
		_:
			return
	get_viewport().set_input_as_handled()


func _move_camera(offset: Vector2) -> void:
	_surface.ra = fposmod(_surface.ra + offset.x, 360.0)
	_surface.dec = clampf(_surface.dec + offset.y, -85.0, 85.0)
	_camera_changed()


func _zoom_camera(factor: float) -> void:
	_surface.zoom = clampf(_surface.zoom * factor, 0.7, 80.0)
	_camera_changed()


func _aim_at_target(target: Dictionary) -> void:
	_surface.ra = target["ra"]
	_surface.dec = clampf(target["dec"], -85.0, 85.0)
	_surface.zoom = maxf(_surface.zoom, 7.5)
	_camera_changed()
	for marker: Button in _markers.get_children():
		if target["id"] in marker.get_meta("object_ids"):
			marker.grab_focus()
			return


func _open_group(cards: Array) -> void:
	if cards.size() == 1:
		_open_card(cards[0])
	else:
		_open_list("Материалы в этой области неба", cards)


func _open_unplaced() -> void:
	_open_list(_manifest["allSky"]["title"], _manifest["allSky"]["discoveries"])


func _open_list(title: String, cards: Array) -> void:
	var content := _open_panel(title)
	for card: Dictionary in cards:
		content.add_child(_button(_title(card), _open_card.bind(card)))


func _open_card(card: Dictionary) -> void:
	var content := _open_panel(_title(card))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 9)
	content.add_child(actions)
	var inspect := _button("Рассмотреть", _inspect_card.bind(card))
	var talk := _button("Поговорить с Никой", _talk_about_card.bind(card))
	actions.add_child(inspect)
	actions.add_child(talk)
	var action_width := maxf(inspect.get_minimum_size().x, talk.get_minimum_size().x)
	inspect.custom_minimum_size.x = action_width
	talk.custom_minimum_size.x = action_width
	var target_id := _collectable_id(card)
	if not target_id.is_empty():
		actions.add_child(_button(collect_title, _collect_target.bind(target_id)))

	var note := String(card.get("locationNote", ""))
	if not note.is_empty():
		content.add_child(_label(note, 16, TEAL))
	if card["ra"] != null and card["dec"] != null:
		content.add_child(
			_label("RA %.5f°   Dec %+.5f°   ·   ICRS/J2000" % [card["ra"], card["dec"]], 16, MUTED)
		)
	_add_card_photo(content, card, 220)
	_add_card_explanation(content, card)
	_add_card_sources(content, card)

	object_selected.emit(card["id"])


func _inspect_card(card: Dictionary) -> void:
	var content := _open_panel(_title(card))
	if not _add_card_photo(content, card, 420):
		var caption := String(card.get("alt", ""))
		if not caption.is_empty():
			content.add_child(_label(caption, 19))
	_add_card_sources(content, card)


func _talk_about_card(card: Dictionary) -> void:
	var content := _open_panel(_title(card))
	content.add_child(_label("Ника", 18, TEAL))
	_add_card_explanation(content, card)
	_add_card_sources(content, card)


func _add_card_photo(content: VBoxContainer, card: Dictionary, height: float) -> bool:
	var image_file: Variant = card.get("image", card.get("src"))
	if not image_file is String or image_file.is_empty():
		return false
	var texture := _texture(image_file)
	if texture == null:
		content.add_child(_label("Не удалось открыть снимок.", 16, GOLD))
		return false
	var photo := TextureRect.new()
	photo.name = "CardPhoto"
	photo.texture = texture
	photo.tooltip_text = card.get("alt", _title(card))
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.custom_minimum_size.y = height
	content.add_child(photo)
	return true


func _add_card_explanation(content: VBoxContainer, card: Dictionary) -> void:
	var description := String(
		card.get("text", card.get("explanation", card.get("sourceCaption", "")))
	)
	if not description.is_empty():
		content.add_child(_label(description, 19))
	var details := String(card.get("detail", ""))
	if not details.is_empty():
		content.add_child(_label(details, 17, MUTED))


func _add_card_sources(content: VBoxContainer, card: Dictionary) -> void:
	content.add_child(_label(card["credit"], 15, MUTED))
	_add_link(
		content,
		"Источник иллюстрации" if card.has("imageSource") else "Страница снимка",
		String(card.get("imageSource", card["source"]))
	)
	if card.has("imageSource"):
		_add_link(content, "Источник истории", card["source"])
	if card.has("coordinateSource") and card["coordinateSource"] is String:
		var coordinate_source := String(card["coordinateSource"])
		if coordinate_source.begins_with("SIMBAD: "):
			_add_link(content, coordinate_source, _manifest["discoveryCoordinateSource"]["url"])
		else:
			_add_link(content, "Источник координат", coordinate_source)


func _open_panel(title: String) -> VBoxContainer:
	if not is_instance_valid(_modal):
		_resume_focus = get_viewport().gui_get_focus_owner()
	_page.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_remove_panel()
	_modal = ColorRect.new()
	_modal.name = "CardOverlay"
	_modal.color = Color("#040913d9")
	add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color("#111f31"), Color("#405e78"), 1, 12))
	_modal.add_child(panel)
	panel.set_anchor(SIDE_LEFT, 0.16)
	panel.set_anchor(SIDE_RIGHT, 0.84)
	panel.set_anchor(SIDE_TOP, 0.07)
	panel.set_anchor(SIDE_BOTTOM, 0.93)
	panel.offset_left = 0.0
	panel.offset_right = 0.0
	panel.offset_top = 0.0
	panel.offset_bottom = 0.0
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	box.add_child(header)
	var heading := _label(title, 24)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	var back := _button("Вернуться к небу", _close_card)
	header.add_child(back)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 9)
	scroll.add_child(content)
	back.grab_focus()
	return content


func _collectable_id(card: Dictionary) -> String:
	if not show_tasks:
		return ""
	var card_id: String = card["id"]
	if card_id in task_ids:
		return card_id if _can_collect(card_id) else ""
	var files: Dictionary = _manifest["filesSha256"]
	var image: Variant = card.get("image", card.get("src"))
	var digest: String = files.get(image, "")
	if digest.is_empty():
		return ""
	var match_id := ""
	for id: String in task_ids:
		var target: Dictionary = _task_records.get(id, {})
		if files.get(target.get("src"), "") != digest:
			continue
		if not match_id.is_empty():
			return ""
		match_id = id
	return match_id if _can_collect(match_id) else ""


func _can_collect(id: String) -> bool:
	return show_tasks and id in task_ids and id not in found_ids


func _collect_target(id: String) -> void:
	if not _can_collect(id):
		return
	found_ids.append(id)
	_close_card()
	_camera_changed()
	_surface.grab_focus()
	_refresh_tasks()
	target_collected.emit(id)


func _close_card() -> void:
	_remove_panel()
	_page.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(_resume_focus):
		_resume_focus.grab_focus()
	else:
		_surface.grab_focus()
	_resume_focus = null


func _remove_panel() -> void:
	if is_instance_valid(_modal):
		remove_child(_modal)
		_modal.queue_free()
		_modal = null


func _close_map() -> void:
	hide()
	closed.emit()


func _open_workbench() -> void:
	hide()
	workbench_requested.emit()


func _title(card: Dictionary) -> String:
	return String(card.get("title", card.get("name", card["id"])))


func _texture(relative: String) -> Texture2D:
	var path := ASSETS + relative
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _add_link(content: VBoxContainer, title: String, url: String) -> void:
	var link := LinkButton.new()
	link.text = title
	link.tooltip_text = url
	link.uri = url
	link.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	link.add_theme_color_override("font_color", TEAL)
	content.add_child(link)


func _label(text: String, font_size: int, color := INK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(text: String, action: Callable, roomy := true) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 36 if roomy else 0
	button.add_theme_font_size_override("font_size", 17 if roomy else 15)
	button.add_theme_stylebox_override(
		"normal", _style(Color("#162b42"), Color("#49677d"), 1, 6, roomy)
	)
	button.add_theme_stylebox_override("hover", _style(Color("#244560"), TEAL, 1, 6, roomy))
	button.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, GOLD, 2, 6, roomy))
	button.pressed.connect(action)
	return button


func _style(fill: Color, outline: Color, border: int, radius: int, roomy := true) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(border)
	style.set_corner_radius_all(radius)
	if roomy:
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			style.set_content_margin(side, 10.0)
	return style
