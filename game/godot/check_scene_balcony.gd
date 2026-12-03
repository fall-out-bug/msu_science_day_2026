extends RefCounted


func run(check: SceneTree) -> void:
	await check._capture("01-observatory-room")
	await _open_at(check, "На балкон", Vector2(410, 441))
	var terrace: Control = check.scene.get("terrace")
	check._expect(terrace != null and terrace.visible, "Выйти из комнаты на балкон")
	if check.failed:
		return
	if check.mode == "mouse":
		check._mouse_move(Vector2(1050, 165))
	else:
		await check._key(KEY_RIGHT)
	await check.create_timer(0.35).timeout
	check._expect(terrace.gaze.x > 0.1, "Повернуть взгляд вправо на балконе")
	if not check.captures.is_empty():
		await check.create_timer(1.0).timeout
		await check._capture("01-balcony-lamp")
	await _open_at(check, "Приглушить лампу", Vector2(675, 474))
	check._expect(check._find(check.scene, "Зажечь лампу") != null, "Предложить зажечь лампу")
	check._expect(
		check.root.get_visible_rect().encloses(terrace.speech.get_global_rect()),
		"Показать реплику Ники целиком"
	)
	if check.failed:
		return
	await _watch_stars(check, terrace.get("hints"))
	if check.failed:
		return
	await check._activate("Зажечь лампу")
	check._expect(check._find(check.scene, "Приглушить лампу") != null, "Вернуть тёплый свет")
	await check._activate("Приглушить лампу")
	await _visit_instrument(check, "К окуляру", "Кольцо фокусировки", "На балкон")
	await _visit_instrument(check, "Поиск по звуку", "Ночной приёмник", "На балкон")
	check._expect(
		check._find(check.scene, "Зажечь лампу") != null,
		"Сохранить освещение балкона после приборов"
	)
	await check._activate("В комнату")
	await _visit_instrument(check, "К окуляру", "Кольцо фокусировки", "На балкон")
	await check._activate("В комнату")
	await _visit_instrument(check, "Поиск по звуку", "Ночной приёмник", "В комнату")
	check._expect(check._find(check.scene, "Разобрать снимки") != null, "Вернуться к текущей смене")


func _watch_stars(check: SceneTree, hints: Control) -> void:
	check._expect(hints != null, "Дать небу остаться без подсказок")
	if check.failed:
		return
	var wait := 5.9
	if not check.captures.is_empty():
		await check.create_timer(2.0).timeout
		await check._capture("01-balcony-first-star")
		wait -= 2.0
	await check.create_timer(wait).timeout
	check._expect(is_zero_approx(hints.modulate.a), "Скрыть подсказки, пока игрок смотрит на небо")
	await check._capture("01-balcony-sky")
	if check.mode == "mouse":
		check._mouse_move(Vector2(1020, 340))
	else:
		await check._key(KEY_TAB)
	await check._frames()
	check._expect(hints.modulate.a > 0.99, "Вернуть подсказки при действии игрока")


func _open_at(check: SceneTree, action: String, point: Vector2) -> void:
	if check.mode == "mouse":
		check._mouse_move(point)
		check._mouse_button(point, true)
		check._mouse_button(point, false)
		await check._frames()
		await check._wait_for_walk()
	else:
		await check._activate(action)


func _visit_instrument(check: SceneTree, action: String, title: String, return_to: String) -> void:
	await check._activate(action)
	check._expect(check._find(check.scene, title, true) != null, "Открыть «%s»" % title)
	check._expect(check._find(check.scene, return_to) != null, "Показать «%s»" % return_to)
	if check.mode == "keyboard" and action == "Поиск по звуку":
		await check._key(KEY_ESCAPE)
		await check._frames()
	else:
		await check._activate(return_to)
	check._expect(check._find(check.scene, title, true) == null, "Закрыть «%s»" % title)


func walk_lab(check: SceneTree) -> void:
	var nika = check.scene.find_child("NikaWalk", true, false)
	check._expect(nika != null, "Показать управляемую Нику в начальной комнате")
	if check.failed:
		return
	var rug := Vector2(300, 630)
	var desk := Vector2(740, 608)
	for point: Vector2 in [rug, desk, rug]:
		_floor_click(check, point)
		await check.create_timer(0.13).timeout
	check._expect("орбиту" in check.scene.room_message.text, "Заметить два разворота на ходу")
	check._expect(nika.walking and nika.actor.frame in [1, 2, 3], "Показать позу шага")
	await check._capture("01-lab-walk")
	await check._wait_for_walk()
	check._expect(nika.feet.distance_to(rug) < 1 and not nika.walking, "Дойти до точки на ковре")
	check._expect(nika.actor.frame == 0, "Вернуться к расслабленной позе после шага")
	_floor_click(check, desk)
	await check._wait_for_walk()
	check._expect(nika.feet.distance_to(desk) < 1, "Перейти от ковра к столу")
	await _wait_for_room_line(check, "кольцо", 5.0)
	check._expect("кольцо" in check.scene.room_message.text, "Дать совет у стола")
	await check._capture("01-lab-desk")
	await _wait_for_room_line(check, "В самый угол", 7.0)
	check._expect("В самый угол" in check.scene.room_message.text, "Заметить отскок заставки")
	check._expect(nika.actor.frame == 4, "Ника смеётся, прикрывая рот рукой")
	await check._capture("01-lab-star")
	await _wait_for_room_line(check, check.scene.room_line, 5.0)
	check._expect(nika.actor.frame == 0, "Вернуться к позе покоя после смешка")
	check._expect(check.scene.room_message.text == check.scene.room_line, "Дать реплике утихнуть")
	var start_x: float = nika.feet.x
	var key := InputEventKey.new()
	key.physical_keycode = KEY_A
	key.keycode = KEY_A
	key.pressed = true
	Input.parse_input_event(key)
	await check.create_timer(0.35).timeout
	key.pressed = false
	Input.parse_input_event(key)
	await check._frames()
	check._expect(nika.feet.x < start_x - 20, "Пройти по комнате с клавиатуры")
	await check._activate("К окуляру")
	check._expect(
		is_instance_valid(check.scene.eyepiece) and check.scene.eyepiece.visible,
		"Войти в прибор после свободной ходьбы"
	)
	await check._activate("На балкон")
	await check._activate("В комнату")
	check.scene.queue_free()
	await check._frames()


func _floor_click(check: SceneTree, point: Vector2) -> void:
	check._mouse_move(point)
	check._mouse_button(point, true)
	check._mouse_button(point, false)


func _wait_for_room_line(check: SceneTree, words: String, seconds: float) -> void:
	var timeout := check.create_timer(seconds)
	while words not in check.scene.room_message.text and timeout.time_left > 0.0:
		await check.process_frame
