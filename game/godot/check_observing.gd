extends "res://check_scene.gd"


func _run() -> void:
	if checkpoint.is_empty():
		quit(2)
		return
	scene = SCENE.instantiate()
	scene.investigation.checkpoint_path = checkpoint
	scene.journal.path = checkpoint + ".journal"
	root.add_child(scene)
	await _frames()
	if "--resume-observation" in OS.get_cmdline_user_args():
		await _check_resumed()
		_report()
		return
	if "--legacy-observation" in OS.get_cmdline_user_args():
		_expect(scene.investigation.found_ids.size() > 0, "Прочитать прежнюю выборку")
		_expect(scene.investigation.measurements.is_empty(), "Для старой смены измерений ещё нет")
		await _activate("Продолжить смену")
		_expect(scene.investigation.save_warning == "", "Продолжить старую смену без ошибок")
		_report()
		return
	await _activate("На балкон")
	await _activate("К окуляру")
	_expect(
		scene.nika.world_feet.distance_to(scene.world.anchor(&"scope_stand")) < 0.03,
		"Подойти к телескопу на балконе"
	)
	await _activate("Найти галактику")
	if failed:
		_report()
		return
	await _capture("02-finder")
	await _activate("Проверить наведение")
	_expect(_find(scene, "Отправить снимок на компьютер") == null, "Вне поля цель недоступна")
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _key(KEY_UP)
	await _key(KEY_UP)
	await _activate("Проверить наведение")
	_expect(_find(scene, "Messier 85", true) != null, "Наведение открыло архивную карточку M85")
	await _capture("03-found-archive")
	await _activate("Отправить снимок на компьютер")
	_expect(
		scene.investigation.found_ids == PackedStringArray(["child_m85"]), "Собрать M85 один раз"
	)
	await _activate("На балкон")
	await _activate("В комнату")
	await _activate("Продолжить смену")
	_expect(
		(
			scene.nika.view == &"room"
			and scene.nika.world_feet.distance_to(scene.world.anchor(&"desk_stand")) < 0.03
		),
		"Через дверь вернуться в лабораторию и дойти до стола"
	)
	if failed:
		_report()
		return
	var plate: Control = scene.find_child("ArchivePlate", true, false)
	_expect(plate != null, "Открыть архивный кадр за компьютером")
	if plate == null:
		_report()
		return
	_check_plate(plate)
	for fraction: Vector2 in [Vector2(0.50, 0.50), Vector2(0.72, 0.63)]:
		var point := plate.get_global_rect().position + plate.size * fraction
		_mouse_move(point)
		_mouse_button(point, true)
		_mouse_button(point, false)
		await _frames()
	_expect(_find(scene, "Разница", true) != null, "Сравнить две точки на снимке")
	await _capture("04-archive-measured")
	var restored = scene.investigation.get_script().new()
	restored.checkpoint_path = checkpoint
	_expect(
		restored.load_catalog() == "" and restored.restore_progress() == "", "Открыть сохранение"
	)
	_expect(restored.measurements.has("child_m85"), "Восстановить обе точки M85")
	_expect(restored.found_ids.size() == 1, "Один снимок в выборке")
	_report()


func _check_plate(plate: Control) -> void:
	var record: Dictionary = scene.investigation.photo("child_m85")
	_expect(
		plate.picture.resource_path == "res://assets/generated/" + String(record.file),
		"Открыть файл найденного объекта"
	)
	_expect(
		record.file == "potw1905a.jpg" and _find(scene, record.credit, true) != null,
		"Показать авторство M85"
	)
	_expect(_find(scene, "Архив Hubble · Messier 85", true) != null, "Назвать объект у компьютера")


func _check_resumed() -> void:
	await _activate("Продолжить смену")
	var plate: Control = scene.find_child("ArchivePlate", true, false)
	if plate == null:
		_expect(false, "После перезапуска открыть снимок у компьютера")
		return
	_check_plate(plate)
	_expect(
		plate.points == scene.investigation.measurements["child_m85"] and plate.points.size() == 2,
		"Вернуть обе точки"
	)
	var raw := Image.new()
	_expect(
		(
			raw.load_jpg_from_buffer(
				FileAccess.get_file_as_bytes("res://assets/generated/potw1905a.jpg")
			)
			== OK
		),
		"Декодировать исходный JPEG"
	)
	var values: Array[int] = []
	for p: Array in plate.points:
		var color := raw.get_pixelv(
			Vector2i(float(p[0]) * raw.get_width(), float(p[1]) * raw.get_height())
		)
		values.append(roundi((color.r8 + color.g8 + color.b8) / 3.0))
	_expect(
		_find(scene, "Разница · %d из 255." % absi(values[0] - values[1]), true) != null,
		"Числа соответствуют JPEG"
	)
	await _activate("Выбрать новые точки")
	await _key(KEY_ENTER)
	await _key(KEY_LEFT)
	await _key(KEY_ENTER)
	_expect(
		scene.investigation.measurements["child_m85"] == plate.points,
		"Заменить измерение с клавиатуры"
	)
	await _activate("К работе смены")
	await _activate("В комнату")
	await _activate("К окуляру")
	await _activate("Найти галактику")
	_expect(_find(scene, "IC 5332", true) != null, "Предложить следующую цель каталога")
	await _activate("На балкон")
	await _activate("В комнату")
	await _activate("Новая смена")
	await _activate("Начать заново")
	_expect(
		scene.investigation.found_ids.is_empty() and scene.investigation.measurements.is_empty(),
		"Новая смена очищает выборку и точки"
	)


func _report() -> void:
	if is_instance_valid(scene):
		scene.free()
	super()


func _activate(text: String, scope: Node = null) -> void:
	await super(text, scope)
	for i in 480:
		if scene.nika.route.is_empty():
			break
		scene.nika.advance_walk(1.0 / 60.0)
	await _frames()
