extends Node
## A single instrument operated from either end of its cable.

const Finder := preload("res://night_finder.gd")
const Cue := preload("res://exposure_cue.gd")
const Pass := preload("res://night_pass.gd")
const VIEWS := [&"room", &"balcony"]
const SITES := [&"shutter_base", &"shutter_remote"]
const STANDS := [&"shutter_stand", &"remote_stand"]

var host: Control
var cycle: Pass
var releases: Array[Button] = []
var levers: Array[Button] = []
var cues: Array[Node2D] = []
var finder: Control
var previous_phase := ""
var last_field := -1
var chart_ink := Node2D.new()


func setup(observatory: Control) -> void:
	host = observatory
	cycle = host.investigation.night_pass
	for side in 2:
		var parent: Control = host.room_actions if side == 0 else host.terrace.hints
		var point: Vector2 = host.world.project_anchor(SITES[side], VIEWS[side])
		var area := Rect2(32, 267, 176, 38) if side == 0 else Rect2(685, 354, 185, 38)
		var primary: Button = host._place_marker(
			parent, "Взвести затвор", _approach.bind(side, false), point, area, host.GOLD
		)
		releases.append(primary)
		var lever: Button = host._button("Довернуть вал", _approach.bind(side, true))
		host._fixed(parent, lever, Rect2(area.position + Vector2(0, -42), area.size))
		levers.append(lever)
		var cue := Cue.new()
		cue.outdoors = bool(side)
		var surface: Control = host.room if side == 0 else host.terrace
		surface.add_child(cue)
		surface.move_child(cue, parent.get_index())
		cue.position = point
		cues.append(cue)
	host._room_marker(
		"Карта дежурства",
		_approach_chart,
		&"field_plan",
		Vector2(-76, 55),
		Vector2(173, 38),
		host.TEAL
	)
	host.room.add_child(chart_ink)
	host.room.move_child(chart_ink, host.room_actions.get_index())
	chart_ink.position = host.world.project_anchor(&"field_plan", &"room")
	chart_ink.draw.connect(_draw_log)
	_refresh()


func _draw_log() -> void:
	# Two pencil entries on the sheet painted on the desk.
	var paper := Transform2D(Vector2(0.65, -0.05), Vector2(0.32, 0.23), Vector2(-51, 2))
	chart_ink.draw_set_transform_matrix(paper)
	for index in 2:
		var baseline := Vector2(0, 3 + index * 13)
		var entry: Dictionary = cycle.records[index]
		var line := str(entry.get("name", "_______________"))
		chart_ink.draw_string(
			ThemeDB.fallback_font,
			baseline,
			line,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			13,
			Color("#625346")
		)


func _approach(side: int, lever: bool) -> void:
	var stand: Vector3 = host.world.anchor(STANDS[side])
	if host.nika.world_feet.distance_to(stand) < 0.10:
		_operate(side, lever)
	elif cycle.running:
		host.nika.walk_to(stand, _say.bind(side, "Я у спуска. Выбирай момент."))
	else:
		host.nika.walk_to(stand, _operate.bind(side, lever))


func _operate(side: int, lever: bool) -> void:
	if lever and cycle.running:
		cycle.next_mark()
	elif not lever and cycle.running:
		cycle.expose(bool(side))
		_say(side, _evidence(side))
	elif not lever and cycle.result == "light":
		_open_finder(side)
		return
	else:
		cycle.arm()
		_say(
			side,
			"Вал пошёл. Можно спустить затвор здесь или выйти к другому концу кабеля. Обороты повторяются."
		)
	_refresh()
	host._checkpoint()


func _evidence(side: int) -> String:
	if cycle.result == "dark":
		if side == 0:
			return "Чёрный кадр. Мотор работал. Что было перед объективом? Посмотрю с балкона."
		return "На первой метке окошко заслонки закрыто! Вот откуда тёмный кадр. Дождусь второй."
	if side == 0:
		return "Два щелчка — и на ленте метка направления. Какая здесь галактика?"
	return "На второй метке показалось стекло. Сверим записанное направление по атласу?"


func room_note() -> String:
	var entry: Dictionary = cycle.records[cycle.field]
	if cycle.running:
		return "Вал ещё крутится. В комнате ход видно по перу, на балконе — у самой трубы."
	if entry.has("galaxy"):
		return (
			"%s отмечена на карте дежурства. Можно выбрать другое поле или повторить спуск."
			% entry.name
		)
	if cycle.result == "dark":
		return "Снова чёрный кадр. Что происходит у трубы, пока в комнате щёлкает самописец?"
	if cycle.result == "light":
		return "На ленте осталась метка направления. Сверим её с атласом у пульта?"
	return "Вчера вышел чёрный кадр. Почему? Взведём затвор и посмотрим, что происходит у трубы."


func _say(side: int, line: String) -> void:
	if side == 0:
		host.room_line = line
		host.room_message.text = line
	else:
		host.terrace._say(line)


func _open_finder(side: int) -> void:
	if is_instance_valid(finder):
		return
	finder = Finder.new()
	finder.field_index = cycle.field
	finder.viewpoint = side
	finder.closed.connect(_close_finder.bind(side))
	finder.identified.connect(_identify.bind(side))
	host.room.hide()
	host.terrace.hide()
	host.add_child(finder)


func _close_finder(side: int) -> void:
	host.remove_child(finder)
	finder.queue_free()
	finder = null
	if side == 0:
		host._show_room()
	else:
		host.terrace.enter(releases[side])
	releases[side].grab_focus()


func _identify(id: String, side: int) -> void:
	if id != finder.goal.id or not cycle.identify(finder.goal):
		return
	host._checkpoint()
	chart_ink.queue_redraw()
	_close_finder(side)
	var target: String = cycle.records[cycle.field].name
	var line := (
		"%s! Запишу название на карте дежурства. Попробуем тот же затвор в другом поле?" % target
	)
	if cycle.records[1 - cycle.field].has("galaxy"):
		line = (
			"%s. Теперь на карте два имени. Разные галактики, а поймать момент помог один и тот же щелчок."
			% target
		)
	_say(side, line)


func _approach_chart() -> void:
	host.nika.walk_to(host.world.anchor(&"desk_stand"), _chart_open)


func _chart_open() -> void:
	host._open_panel("Карта дежурства", 515, false)
	var caption: Label = host._label("Выбери поле. У каждого своя лента и свои пометки.", 21)
	host.body.add_child(caption)
	for index in 2:
		var card: VBoxContainer = host._card(host.body)
		var entry: Dictionary = cycle.records[index]
		var title: String = Pass.FIELDS[index]
		if entry.has("galaxy"):
			title += "  ·  " + str(entry.name)
		card.add_child(host._label(title, 22, host.GOLD))
		var note := "Пока нет записей."
		var seen := int(entry.get("seen", 0))
		var notes := PackedStringArray()
		if seen & 1:
			notes.append("Пульт · на первой метке тёмный кадр.")
		if seen & 2:
			notes.append("Балкон · на первой метке заслонка закрыта.")
		if seen & 4:
			notes.append("Пульт · на второй метке записано направление.")
		if seen & 8:
			notes.append("Балкон · на второй метке открылась прорезь.")
		if not notes.is_empty():
			note = "   ".join(notes)
		card.add_child(host._label(note, 17))
		card.add_child(host._button("Наблюдать · " + Pass.FIELDS[index], _choose_field.bind(index)))


func _choose_field(index: int) -> void:
	cycle.select(index)
	_refresh()
	host._checkpoint()
	host._show_room()
	_say(
		0,
		(
			"Поле — %s. Можно подойти к пульту в комнате или спустить затвор с балкона."
			% Pass.FIELDS[index]
		)
	)


func _refresh() -> void:
	var phase := cycle.phase()
	for side in 2:
		var primary := releases[side]
		primary.text = "Спустить затвор" if cycle.running else "Взвести затвор"
		if not cycle.running and cycle.result == "light":
			primary.text = "Сверить по атласу"
		levers[side].text = "Довернуть вал" if cycle.running else "Снять ещё раз"
		cues[side].set_pass(cycle.fraction)
		if phase != previous_phase or last_field != cycle.field:
			cues[side].set_phase(phase, cycle.field, cycle.result == "light")
	previous_phase = phase
	last_field = cycle.field


func set_muted(value: bool) -> void:
	for cue in cues:
		cue.set_muted(value)


func _process(delta: float) -> void:
	if (
		not is_instance_valid(host)
		or not (host.room_actions.is_visible_in_tree() or host.terrace.is_visible_in_tree())
	):
		return
	cycle.advance(delta)
	if cycle.phase() != previous_phase:
		_refresh()
	for side in 2:
		var cue := cues[side]
		cue.set_pass(cycle.fraction)
		if not cue.is_visible_in_tree():
			continue
		var point: Vector2 = host.world.project_anchor(SITES[side], VIEWS[side])
		cue.position = point
		if side == 1:
			cue.set_optics(
				host.terrace.mount.objective_point() - point,
				host.terrace.mount.pivot_point() - point
			)
		var primary := releases[side]
		primary.set("pin", point - primary.position)
		primary.queue_redraw()
		var nearby: bool = host.nika.world_feet.distance_to(host.world.anchor(STANDS[side])) < 0.10
		if cycle.running:
			primary.text = "Спустить затвор" if nearby else "К спуску"
		levers[side].visible = nearby and (cycle.running or cycle.result == "light")
