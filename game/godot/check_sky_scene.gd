extends SceneTree

const SKY_MANIFEST := "res://assets/generated/sky/manifest.json"
const COLLECT_ACTION := "Добавить в выборку"

var scene: Control
var surface: Control
var failures := 0
var opened: Array[String] = []
var collected: Array[String] = []
var close_count := 0


func _initialize() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	Input.use_accumulated_input = false
	_run.call_deferred()


func _run() -> void:
	var atlas := load("res://sky_map.tscn") as PackedScene
	_expect(atlas != null, "Открыть самостоятельную сцену карты")
	if atlas == null or not await _open_atlas(atlas, false):
		quit(1)
		return
	_check_zoom_controls()

	var texture := surface.get("texture") as Texture2D
	_expect(
		texture != null and texture.get_size() == Vector2(8192, 4096), "Загрузить подложку NASA"
	)
	_expect(surface.get("stars").size() == 2058, "Загрузить все звёзды")
	_expect(surface.get("constellations").size() == 8, "Загрузить восемь созвездий")
	var marker_ids := _marker_ids()
	_expect(marker_ids.size() == 34, "Показать 24 галактики и 10 историй с координатами")
	_expect("seti-candidates" not in marker_ids, "Не поставить метку для истории по всему небу")

	var initial := _camera()
	var m85 := _marker("child_m85")
	_expect(m85 != null, "Найти галактику в группе близких объектов")
	if m85 != null:
		await _click(m85)
		_expect(_find(_overlay(), "Messier 85") != null, "Раскрыть группу Messier 85")
		_expect(
			_find(_overlay(), "Messier 85: плавное свечение") != null, "Сохранить историю в группе"
		)
		await _click(_find(_overlay(), "Messier 85"))
		_expect(_find(_overlay(), COLLECT_ACTION) == null, "Свободная карта без кнопки сбора")
		_expect(
			not opened.is_empty() and opened.back() == "child_m85",
			"Передать идентификатор открытой галактики"
		)
		var photo := scene.find_child("CardPhoto", true, false) as TextureRect
		_expect(photo != null, "Загрузить снимок Hubble")
		if _check_card_actions() and photo != null:
			var preview_texture := photo.texture
			var preview_height := photo.size.y
			await _click(_find(_overlay(), "Рассмотреть"))
			var enlarged := scene.find_child("CardPhoto", true, false) as TextureRect
			_expect(
				(
					enlarged != null
					and enlarged.texture == preview_texture
					and enlarged.size.y > preview_height
				),
				"Увеличить исходный снимок Hubble"
			)
			await _key(KEY_ESCAPE)
			_expect(_overlay() == null and _camera() == initial, "Esc возвращает из просмотра")
			await _click(m85)
			await _click(_find(_overlay(), "Messier 85"))
			await _tab_to(_find(_overlay(), "Поговорить с Никой"))
			_expect(_has_text(scene, "Ника"), "Открыть разговор с Никой с клавиатуры")
			_expect(
				_has_text(scene, "Плавное овальное свечение"),
				"В разговоре показать наблюдение из карточки Messier 85"
			)
		await _click(_find(_overlay(), "Вернуться к небу"))
		_expect(_camera() == initial, "Восстановить центр и масштаб с кнопки карточки")
		_expect(root.gui_get_focus_owner() == m85, "Вернуть фокус на исходную группу")

	await _key(KEY_RIGHT)
	_expect(_camera().x > initial.x, "Переместить карту клавишей со стрелкой")
	await _key(KEY_EQUAL)
	_expect(_camera().z > initial.z, "Приблизить карту с клавиатуры")
	var zoomed := _camera()
	var from := surface.get_global_rect().position + Vector2(30, 30)
	await _drag(from, Vector2(35, 18))
	_expect(_camera().x > zoomed.x and _camera().y > zoomed.y, "Переместить карту мышью")
	_mouse(from, MOUSE_BUTTON_WHEEL_UP, true)
	_mouse(from, MOUSE_BUTTON_WHEEL_UP, false)
	await _frames()
	_expect(_camera().z > zoomed.z, "Приблизить карту колесом")
	var explored := _camera()

	await _click(_find(scene, "Открытия по всему небу"))
	var overlay := _overlay()
	_expect(
		overlay != null and _buttons(overlay).size() == 10,
		"Показать отдельный список девяти историй"
	)
	await _tab_to(_find(overlay, "Восемь радиосигналов-кандидатов"))
	_expect(
		not opened.is_empty() and opened.back() == "seti-candidates",
		"Открыть историю через Tab и Enter"
	)
	_expect(scene.find_child("CardPhoto", true, false) == null, "Оставить историю без иллюстрации")
	_expect(_has_text(scene, "NRAO/AUI/NSF."), "Показать кредит истории без иллюстрации")
	_expect(
		_has_link(scene, "https://public.nrao.edu/gallery/green-bank-telescope/"),
		"Сохранить исходную ссылку истории без иллюстрации"
	)
	if _check_card_actions():
		await _click(_find(_overlay(), "Рассмотреть"))
		_expect(
			(
				scene.find_child("CardPhoto", true, false) == null
				and _has_text(scene, "Радиотелескоп Green Bank")
				and _has_link(scene, "https://public.nrao.edu/gallery/green-bank-telescope/")
			),
			"В просмотре истории без локального снимка показать описание и ссылку на иллюстрацию"
		)
		await _key(KEY_ESCAPE)
		_expect(_overlay() == null and _camera() == explored, "Esc возвращает из просмотра истории")
		await _click(_find(scene, "Открытия по всему небу"))
		await _tab_to(_find(_overlay(), "Восемь радиосигналов-кандидатов"))
		await _click(_find(_overlay(), "Поговорить с Никой"))
		_expect(
			(
				_has_text(scene, "Ника")
				and _has_text(scene, "При повторной проверке")
				and _has_text(scene, "кандидаты для исследования")
			),
			"В разговоре показать оба пояснения из истории"
		)
	await _key(KEY_ESCAPE)
	_expect(_camera() == explored, "Esc возвращает к прежнему центру и масштабу")
	_expect(scene.get_node_or_null("CardOverlay") == null, "Esc закрывает карточку")
	await _check_atlas_coverage()
	await _key(KEY_ESCAPE)
	_expect(close_count == 1 and not scene.visible, "Esc закрывает свободную карту")
	scene.queue_free()
	if not await _open_atlas(atlas, true):
		quit(1)
		return

	var expected := {
		"Messier 85": "child_m85",
		"IC 5332": "child_ic5332",
		"NGC 5023": "child_ngc5023",
		"NGC 3318": "fixed_ngc3318",
	}
	await _open_marker_card("ngc691", "NGC 691: рисунок спирали")
	_expect(_find(_overlay(), COLLECT_ACTION) == null, "Посторонний снимок нельзя добавить")
	await _key(KEY_ESCAPE)
	if await _open_marker_card("child_ic5332", "IC 5332"):
		_expect(_find(_overlay(), COLLECT_ACTION) != null, "Добавить снимок IC 5332 из каталога")
		await _key(KEY_ESCAPE)
	if await _open_marker_card("ic5332", "IC 5332: почти лицом к нам"):
		var collect_story := _find(_overlay(), COLLECT_ACTION)
		_expect(collect_story != null, "Добавить тот же снимок IC 5332 из истории")
		if collect_story != null:
			await _click(collect_story)
			_expect(
				collected == ["child_ic5332"],
				"История добавляет канонический учебный снимок IC 5332"
			)
		else:
			await _key(KEY_ESCAPE)
	for name: String in expected:
		if not await _open_marker_card(expected[name], name):
			continue
		_check_card_actions()
		if expected[name] == "fixed_ngc3318":
			var coordinates := "RA %.5f°   Dec %+.5f°" % [159.317625, -41.6275278]
			_expect(
				_has_text(_overlay(), coordinates), "Сохранить опубликованные координаты NGC 3318"
			)
		var collect := _find(_overlay(), COLLECT_ACTION)
		if expected[name] == "child_ic5332":
			_expect(collect == null, "Учебная карточка не добавляет снимок IC 5332 повторно")
			await _key(KEY_ESCAPE)
			continue
		_expect(collect != null, "Предложить добавить с карты снимок «%s»" % name)
		if collect == null:
			await _key(KEY_ESCAPE)
			continue
		await _click(collect)
		if await _open_marker_card(expected[name], name):
			_expect(_find(_overlay(), COLLECT_ACTION) == null, "Скрыть повторный сбор «%s»" % name)
			await _key(KEY_ESCAPE)
	_expect(
		collected.size() == 4 and scene.get("found_ids").size() == 4, "Собрать четыре цели один раз"
	)
	_expect(_has_text(scene, "Снимки задания · 4 из 4"), "Показать собранную выборку")
	await _key(KEY_ESCAPE)
	_expect(close_count == 2 and not scene.visible, "Esc закрывает учебную карту")
	print("Sky scene: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


func _open_atlas(atlas: PackedScene, show_tasks: bool) -> bool:
	scene = atlas.instantiate()
	scene.set("show_tasks", show_tasks)
	scene.connect("object_selected", _record_open)
	scene.connect("target_collected", _record_collect)
	scene.connect("closed", _record_close)
	root.add_child(scene)
	await _frames()
	surface = scene.get("_surface") as Control
	var ready := surface != null and surface.size.x > 500
	_expect(ready, "Развернуть карту в окне 1280 × 720")
	return ready


func _open_marker_card(id: String, title: String) -> bool:
	var marker := _marker(id)
	_expect(marker != null, "Найти на карте маркер «%s»" % title)
	if marker == null:
		return false
	var count := opened.size()
	var ids: Array = marker.get_meta("object_ids")
	await _click(marker)
	if ids.size() > 1:
		await _click(_find(_overlay(), title))
	var ready: bool = opened.size() == count + 1 and opened.back() == id
	_expect(ready, "Открыть с карты карточку «%s»" % title)
	return ready


func _check_atlas_coverage() -> void:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKY_MANIFEST))
	_expect(manifest is Dictionary, "Прочитать ожидаемый состав атласа")
	if manifest is not Dictionary:
		return
	var located := _card_titles(manifest.galaxies + manifest.discoveries)
	var unplaced := _card_titles(manifest.allSky.discoveries)
	var catalog := located.duplicate()
	catalog.merge(unplaced)
	_expect(
		(
			manifest.galaxies.size() == 24
			and manifest.discoveries.size() == 10
			and located.size() == 34
			and unplaced.size() == 9
			and catalog.size() == 43
		),
		"Ожидать 24 галактики, 10 историй с координатами и 9 заметок без координат"
	)
	await _click(_find(scene, "Всё небо"))
	var whole_sky := _camera()
	await _drag(surface.get_global_rect().position + Vector2(3, 3), Vector2(4, 4))
	_expect(_camera() != whole_sky, "Проверять возврат к сдвинутой карте")
	var first_open := opened.size()
	for id: String in _marker_ids():
		var marker := _marker(id)
		_expect(marker != null and located.has(id), "Найти метку материала с координатами: %s" % id)
		if marker != null and located.has(id):
			var grouped: bool = marker.get_meta("object_ids").size() > 1
			var list := "Материалы в этой области неба" if grouped else ""
			await _visit_atlas_card(marker, id, located[id], list)
	var all_sky := _find(scene, "Открытия по всему небу")
	for id: String in unplaced:
		await _visit_atlas_card(all_sky, id, unplaced[id], "Открытия по всему небу")
	var actual := opened.slice(first_open)
	var expected := catalog.keys()
	actual.sort()
	expected.sort()
	var complete := actual == expected and actual.size() == 43
	_expect(
		complete, "Открыть все 43 карточки ровно по одному разу. Получены сигналы: %s" % [actual]
	)
	if complete:
		print("Sky atlas: 43 cards (24 galaxies, 10 located stories, 9 all-sky stories)")


func _card_titles(cards: Array) -> Dictionary:
	var titles := {}
	for card: Dictionary in cards:
		titles[card.id] = String(card.get("title", card.get("name", "")))
	return titles


func _visit_atlas_card(entry: Button, id: String, title: String, list: String) -> void:
	var camera := _camera()
	var count := opened.size()
	await _click(entry)
	if not list.is_empty():
		_expect(_has_text(_overlay(), list, true), "Показать список «%s» для %s" % [list, id])
		_expect(opened.size() == count, "Дождаться выбора карточки в списке: %s" % id)
		await _click(_find(_overlay(), title))
	var card := _overlay()
	_expect(_has_text(card, title, true), "Показать заголовок карточки «%s»" % title)
	_expect(_find(card, COLLECT_ACTION) == null, "Свободная карта без сбора: %s" % id)
	_expect(
		opened.size() == count + 1 and opened.back() == id,
		"Передать ровно один ID карточки: %s" % id
	)
	await _click(_find(card, "Вернуться к небу"))
	_expect(_overlay() == null and _camera() == camera, "Закрыть %s и сохранить камеру" % id)
	_expect(
		is_instance_valid(entry) and root.gui_get_focus_owner() == entry,
		"Вернуть фокус после %s" % id
	)


func _check_zoom_controls() -> void:
	var zoom_out := _find(scene, "−")
	var zoom_in := _find(scene, "+")
	var all_sky := _find(scene, "Всё небо")
	_expect(zoom_out != null and zoom_in != null and all_sky != null, "Показать кнопки масштаба")
	if zoom_out == null or zoom_in == null or all_sky == null:
		return
	for button: Button in [zoom_out, zoom_in]:
		_expect(
			button.size.x >= 36 and button.size.y >= 36,
			"Кнопка «%s»: размер не меньше 36 × 36, получен %s" % [button.text, button.size]
		)
	var controls := all_sky.get_parent() as HBoxContainer
	_expect(
		controls != null and zoom_out.get_parent() == controls and zoom_in.get_parent() == controls,
		"Расположить кнопки масштаба рядом с «Всё небо»"
	)
	if controls != null:
		_expect(
			controls.get_combined_minimum_size().x <= controls.size.x and controls.size.x <= 280,
			"Уместить ряд кнопок в боковой панели шириной 280 px"
		)


func _check_card_actions() -> bool:
	var overlay := _overlay()
	var inspect := _find(overlay, "Рассмотреть")
	var talk := _find(overlay, "Поговорить с Никой")
	var returns := _buttons(overlay).filter(
		func(button: Button) -> bool: return button.text == "Вернуться к небу"
	)
	_expect(
		returns.size() == 1 and _find(overlay, "Закрыть") == null,
		"Оставить одну кнопку возврата к небу"
	)
	_expect(inspect != null and talk != null, "Показать оба действия в карточке неба")
	if inspect == null or talk == null:
		return false
	_expect(
		(
			inspect.size == talk.size
			and inspect.get_parent() == talk.get_parent()
			and inspect.position.y == talk.position.y
			and inspect.size.y >= 36
		),
		"Поставить кнопки одинакового размера в один ряд"
	)
	_expect(
		not inspect.disabled and not talk.disabled, "Предложить оба действия в активном состоянии"
	)
	_expect(
		(
			inspect.get_theme_font("font") == talk.get_theme_font("font")
			and inspect.get_theme_font_size("font_size") == talk.get_theme_font_size("font_size")
		),
		"Использовать одинаковый шрифт и кегль для двух действий"
	)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var first := inspect.get_theme_stylebox(state)
		var second := talk.get_theme_stylebox(state)
		for property in first.get_property_list():
			if property.usage & PROPERTY_USAGE_STORAGE:
				_expect(
					first.get(property.name) == second.get(property.name),
					"Одинаковое оформление кнопок: %s.%s" % [state, property.name]
				)
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_expect(
			inspect.get_theme_color(color) == talk.get_theme_color(color),
			"Одинаковый цвет текста кнопок: %s" % color
		)
	return true


func _marker_ids() -> Array:
	var result := []
	for button in _buttons(surface):
		result.append_array(button.get_meta("object_ids", []))
	return result


func _marker(id: String) -> Button:
	return find_marker(scene, id)


static func find_marker(atlas: Control, id: String) -> Button:
	var markers: Control = atlas.get("_markers")
	for button: Button in markers.get_children():
		if id in button.get_meta("object_ids", []):
			return button
	return null


func _camera() -> Vector3:
	return Vector3(surface.get("ra"), surface.get("dec"), surface.get("zoom"))


func _record_open(id: String) -> void:
	opened.append(id)


func _record_collect(id: String) -> void:
	collected.append(id)


func _record_close() -> void:
	close_count += 1


func _tab_to(button: Button) -> void:
	_expect(button != null, "Найти кнопку для клавиатуры")
	if button == null:
		return
	for attempt in range(12):
		if root.gui_get_focus_owner() == button:
			await _key(KEY_ENTER)
			return
		await _key(KEY_TAB)
	_expect(false, "Дойти клавишей Tab до «%s»" % button.text)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await _frames()


func _click(button: Button) -> void:
	_expect(button != null, "Найти видимую кнопку")
	if button == null:
		return
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	_mouse(point, MOUSE_BUTTON_LEFT, true)
	_mouse(point, MOUSE_BUTTON_LEFT, false)
	await _frames()


func _drag(point: Vector2, delta: Vector2) -> void:
	_mouse(point, MOUSE_BUTTON_LEFT, true)
	var motion := InputEventMouseMotion.new()
	motion.position = point + delta
	motion.global_position = point + delta
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	_mouse(point + delta, MOUSE_BUTTON_LEFT, false)
	await _frames()


func _mouse(point: Vector2, button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button == MOUSE_BUTTON_LEFT else 0
	root.push_input(event, true)


func _find(node: Node, title: String) -> Button:
	for button in _buttons(node):
		if button.text == title:
			return button
	return null


func _overlay() -> Node:
	return scene.get_node_or_null("CardOverlay")


func _buttons(node: Node) -> Array[Button]:
	var found: Array[Button] = []
	if node == null:
		return found
	if node is Control and not node.is_visible_in_tree():
		return found
	if node is Button:
		found.append(node)
	for child: Node in node.get_children():
		found.append_array(_buttons(child))
	return found


func _has_text(node: Node, text: String, exact := false) -> bool:
	if node == null:
		return false
	if (
		node is Label
		and node.is_visible_in_tree()
		and (node.text == text if exact else text in node.text)
	):
		return true
	for child: Node in node.get_children():
		if _has_text(child, text, exact):
			return true
	return false


func _has_link(node: Node, url: String) -> bool:
	if node is LinkButton and node.is_visible_in_tree() and node.uri == url:
		return true
	for child: Node in node.get_children():
		if _has_link(child, url):
			return true
	return false


func _frames() -> void:
	await process_frame
	await process_frame
	await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
