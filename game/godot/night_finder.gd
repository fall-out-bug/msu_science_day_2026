extends "res://sky_map.gd"
## Identify a recorded field against real positions and archival Hubble images.

signal identified(id: String)

const Pass := preload("res://night_pass.gd")
const CANDIDATES := [
	["archive_ngc4452", "archive_ngc4634", "child_m85"],
	["archive_m101", "archive_ngc4013", "child_ngc5023"],
]
const AXIS := ["dec", "ra"]
const LETTERS := ["А", "Б", "В"]


class FieldChart:
	extends Atlas

	func aim() -> Vector2:
		return size * 0.5


var field_index := 0
var viewpoint := 0
var buttons := {}
var preview: TextureRect
var credit: Label
var feedback: Label
var confirm: Button
var source: LinkButton
var position_label: Label
var shape: Label
var candidates: Array[Dictionary] = []
var selected: Dictionary
var accepted := false
var goal: Dictionary


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page_title = "Атлас дежурного"
	if field_index >= 0 and field_index < Pass.FIELDS.size():
		page_title += " · " + Pass.FIELDS[field_index]
	return_title = "Назад к прибору"
	show_tasks = false
	super()


func _build_atlas(texture: Texture2D) -> void:
	var page := _page.get_child(0) as VBoxContainer
	if field_index < 0 or field_index >= CANDIDATES.size():
		page.add_child(_label("В программе дежурства нет такого поля.", 20, GOLD))
		return
	for id: String in CANDIDATES[field_index]:
		for card: Dictionary in _manifest.galaxies:
			if card.id == id:
				candidates.append(card)
				break
	if candidates.size() != CANDIDATES[field_index].size():
		page.add_child(_label("В архиве отсутствует карточка для этого поля.", 20, GOLD))
		return

	# The two fields avoid the RA seam. North is increasing Dec, east increasing RA.
	var axis: String = AXIS[field_index]
	for card in candidates:
		if card.label == "edge_on" and (goal.is_empty() or card[axis] > goal[axis]):
			goal = card
	var clue: String
	if viewpoint == 0:
		clue = [
			"В журнале два тонких диска. У искомого больше склонение (Dec) — он севернее.",
			"В журнале два тонких диска. У искомого больше прямое восхождение (RA) — он восточнее.",
		][field_index]
	else:
		clue = [
			"У трубы лежит схема. Из двух тонких дисков обведён тот, что ближе к северу.",
			"У трубы лежит схема. Из двух тонких дисков обведён тот, что ближе к востоку.",
		][field_index]
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 14)
	page.add_child(legend)
	if viewpoint == 1:
		var sketch := Control.new()
		sketch.custom_minimum_size = Vector2(102, 54)
		legend.add_child(sketch)
		sketch.draw.connect(_draw_sketch.bind(sketch))
	var instruction := _label(clue + " Открой метки и сравни снимки.", 21, GOLD)
	instruction.size_flags_horizontal = SIZE_EXPAND_FILL
	legend.add_child(instruction)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(left)
	left.add_child(_label("Север ↑      Восток ←", 18, TEAL))
	_surface = FieldChart.new()
	_surface.texture = texture
	_surface.stars = _manifest.stars
	_surface.constellations = _manifest.constellations
	_surface.clip_contents = true
	_surface.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(_surface)
	for i in candidates.size():
		var card := candidates[i]
		var mark := _button(LETTERS[i], _examine.bind(i), false)
		mark.custom_minimum_size = Vector2(44, 44)
		mark.tooltip_text = "Открыть архивный снимок " + LETTERS[i]
		_surface.add_child(mark)
		buttons[card.id] = mark
	_surface.resized.connect(_surface_resized)
	left.add_child(
		_label(
			"Прибор записал направление. Метки указывают на архивные снимки Hubble в этом поле.",
			16,
			MUTED
		)
	)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 394
	column.add_theme_constant_override("separation", 8)
	row.add_child(column)
	position_label = _label("Снимки Hubble", 21)
	column.add_child(position_label)
	preview = TextureRect.new()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(preview)
	shape = _label("Щёлкни метку или выбери её клавишей Tab и нажми Enter.", 18)
	column.add_child(shape)
	credit = _label("", 13, MUTED)
	column.add_child(credit)
	source = LinkButton.new()
	source.text = "Оригинал в архиве Hubble ↗"
	source.hide()
	column.add_child(source)
	feedback = _label("", 17, GOLD)
	column.add_child(feedback)
	confirm = _button("Отметить галактику в журнале", _confirm)
	confirm.disabled = true
	column.add_child(confirm)
	(
		page
		. add_child(
			_label(
				"Карта NASA SVS / Ernie Wright · звёзды HYG v4.1 · созвездия Stellarium · координаты J2000",
				14,
				MUTED
			)
		)
	)
	buttons[candidates[0].id].grab_focus()


func _draw_sketch(paper: Control) -> void:
	paper.draw_rect(Rect2(Vector2.ZERO, paper.size), Color("#e2d4b8"))
	var pencil := Color("#3d3837")
	var chosen := Vector2(51, 15) if field_index == 0 else Vector2(24, 27)
	var second := Vector2(51, 40) if field_index == 0 else Vector2(77, 27)
	for center: Vector2 in [chosen, second]:
		paper.draw_line(center - Vector2(14, 2), center + Vector2(14, 2), pencil, 3, true)
	paper.draw_arc(chosen, 19, -0.3, TAU, 48, pencil, 1.5, true)


func _surface_resized() -> void:
	if not is_instance_valid(_surface) or candidates.is_empty() or _surface.size.x < 100:
		return
	# Both chosen fields are far from the RA wrap and celestial poles.
	var bounds := Rect2(Vector2(candidates[0].ra, candidates[0].dec), Vector2.ZERO)
	for card in candidates:
		bounds = bounds.expand(Vector2(card.ra, card.dec))
	_surface.ra = bounds.get_center().x
	_surface.dec = bounds.get_center().y
	var usable := _surface.size - Vector2(92, 92)
	_surface.zoom = maxf(1, minf(usable.x / bounds.size.x, usable.y / bounds.size.y))
	for card in candidates:
		var mark: Button = buttons[card.id]
		mark.position = _surface.project(card.ra, card.dec) - mark.size * 0.5
	_surface.queue_redraw()


func _examine(index: int) -> void:
	selected = candidates[index]
	preview.texture = _texture(selected.src)
	position_label.text = (
		"%s · %s\nRA %.2f°   Dec %+.2f°"
		% [LETTERS[index], selected.name, selected.ra, selected.dec]
	)
	shape.text = selected.explanation
	credit.text = "%s  %s" % [selected.credit, selected.license]
	source.uri = selected.source
	source.tooltip_text = selected.source
	source.show()
	feedback.text = ""
	confirm.disabled = accepted or preview.texture == null


func _confirm() -> void:
	if selected.is_empty() or accepted:
		return
	if not goal.is_empty() and selected.id == goal.id:
		accepted = true
		confirm.disabled = true
		identified.emit(selected.id)
	elif selected.label != "edge_on":
		feedback.text = "Проверь форму. Нужен диск, который виден сбоку и выглядит как тонкая полоса."
	else:
		feedback.text = [
			"Форма подходит. Какой из двух узких дисков выше на карте?",
			"Форма подходит. Какой из двух узких дисков левее на карте?",
		][field_index]


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_map()
