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
	for origin in ["На балкон", "В комнату"]:
		await _visit_instrument(check, "К окуляру", "Кольцо фокусировки", origin)
		await _visit_instrument(check, "Поиск по звуку", "Ночной приёмник", origin)
		if origin == "На балкон":
			check._expect(
				check._find(check.scene, "Зажечь лампу") != null,
				"Сохранить освещение балкона после приборов"
			)
			await check._activate("В комнату")
	check._expect(check._find(check.scene, "Помочь Нике") != null, "Вернуться к текущей смене")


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
