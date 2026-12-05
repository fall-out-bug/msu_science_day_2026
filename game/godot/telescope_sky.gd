extends "res://sky_map.gd"
## The telescope starts in the target's neighbourhood. The player makes the final slew.

var reticle := Node2D.new()
var target: Dictionary
var status: Label
var handoff: String


func _add_navigation(sidebar: VBoxContainer) -> void:
	sidebar.add_child(_label("Наведение телескопа", 24, GOLD))
	sidebar.add_child(
		_label("Тяни карту мышью или двигай стрелками. Совмести ромб с кольцом в центре поля.", 17)
	)


func _ready() -> void:
	page_title = "Телескоп · поиск по каталогу"
	collect_title = "Отправить снимок на компьютер"
	super()
	if not is_instance_valid(_surface):
		return
	_markers.hide()
	_selection.hide()
	_surface.add_child(reticle)
	reticle.draw.connect(_draw_finder)


func _refresh_tasks() -> void:
	for child in _task_panel.get_children():
		_task_panel.remove_child(child)
		child.queue_free()
	if not handoff.is_empty():
		_task_panel.add_child(_label(handoff, 19, TEAL))
		_task_panel.add_child(_button(return_title, _close_map))
		_task_panel.get_child(-1).grab_focus()
		for id in task_ids:
			if id not in found_ids:
				_task_panel.add_child(_button("Искать следующую галактику", _next_target))
				break
		return
	target = {}
	for id in task_ids:
		if id not in found_ids:
			target = _task_records[id]
			break
	if target.is_empty():
		_task_panel.add_child(_label("Все снимки смены уже на компьютере в лаборатории.", 19, TEAL))
		return
	_task_panel.add_child(_label(target.name, 24, GOLD))
	_task_panel.add_child(_label("Ищи вблизи RA %.2f° и Dec %+.2f°." % [target.ra, target.dec], 18))
	_task_panel.add_child(_button("Проверить наведение", _check_pointing))
	status = _label("Телескоп наведён на окрестность галактики.", 17, TEAL)
	_task_panel.add_child(status)


func _next_target() -> void:
	handoff = ""
	_refresh_tasks()
	_open_all_sky()


func _open_all_sky() -> void:
	if target.is_empty():
		super()
		return
	_surface.zoom = 10.0
	_surface.ra = fposmod(float(target.ra) - 8.4, 360.0)
	_surface.dec = clampf(float(target.dec) - 5.6, -85.0, 85.0)
	_camera_initialized = true
	_camera_changed()
	_surface.grab_focus()


func _zoom_camera(factor: float) -> void:
	_surface.zoom = clampf(_surface.zoom * factor, 10.0, 80.0)
	_camera_changed()


func _camera_changed() -> void:
	super()
	reticle.queue_redraw()


func _draw_finder() -> void:
	var center := _surface.aim()
	reticle.draw_arc(center, 20, 0, TAU, 48, TEAL, 2.0, true)
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		reticle.draw_line(center + direction * 24, center + direction * 37, TEAL, 2, true)
	if target.is_empty():
		return
	var position := _surface.project(target.ra, target.dec)
	var points := PackedVector2Array()
	for offset in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		points.append(position + offset * 8)
	reticle.draw_polyline(points, GOLD, 2.0, true)


func _check_pointing() -> void:
	if _surface.project(target.ra, target.dec).distance_to(_surface.aim()) > 20.0:
		status.text = "Ромб ещё вне кольца. Сдвинь карту и проверь снова."
		return
	status.text = "Цель в поле телескопа. Для неё найден снимок в архиве Hubble."
	_open_card(target)


func _collect_target(id: String) -> void:
	if not _can_collect(id):
		return
	handoff = (
		("%s найдена. Архивный снимок Hubble уже на компьютере в лаборатории. " % target.name)
		+ "Вернись к столу и сравни яркость центра и края."
	)
	super(id)
