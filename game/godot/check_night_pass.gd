extends "res://check_scene.gd"


func _run() -> void:
	if checkpoint.is_empty() or mode not in ["keyboard", "mouse"]:
		quit(2)
		return
	await _load_shift()
	await _activate("Звук включён")
	await _activate("Карта дежурства")
	_expect(_find(scene, "Наблюдать · Гончие Псы") != null, "Оба поля доступны с начала")
	await _activate("Наблюдать · Волосы Вероники")
	await _activate("Взвести затвор")
	if failed:
		_report()
		return
	var campaign_before: Dictionary = scene.investigation.campaign.serialize().duplicate(true)
	_expect(
		scene.nika.world_feet.distance_to(scene.world.anchor(&"shutter_stand")) < 0.02,
		"Подойти к пульту"
	)
	await _activate("Спустить затвор")
	_expect(
		scene.investigation.night_pass.result == "dark", "Снять тёмный кадр при закрытой заслонке"
	)
	await _activate("Взвести затвор")
	await _activate("На балкон")
	await _activate("К спуску")
	await _capture("01-pass-balcony")
	await _phase(1, "indexed")
	await _phase(1, "armed")
	await _activate("Спустить затвор")
	_expect(
		scene.investigation.night_pass.result == "dark" and "заслонк" in scene.terrace.words.text,
		"Увидеть снаружи причину того же тёмного кадра"
	)
	await _activate("Взвести затвор")
	await _phase(1, "indexed")
	await _capture("02-pass-window")
	await _activate("Спустить затвор")
	_expect(scene.investigation.night_pass.result == "light", "Получить запись в открытое окно")
	await _identify("А", "Б")
	if failed:
		_report()
		return
	await _activate("В комнату")
	await _activate("Карта дежурства")
	_expect(_find(scene, "NGC 4634", true) != null, "Оставить находку на карте")
	await _activate("Наблюдать · Гончие Псы")
	await _activate("Взвести затвор")
	await _activate("Довернуть вал")
	await _activate("Спустить затвор")
	_expect(
		scene.investigation.night_pass.result == "light",
		"Предсказать правильный момент из комнаты во втором поле"
	)
	await _identify("Б", "В")
	_expect(
		scene.investigation.night_pass.records[1].get("seen", 0) == 4,
		"Решить второе поле без обязательного тёмного кадра и выхода на балкон"
	)
	_expect(
		scene.investigation.campaign.serialize() == campaign_before,
		"Сохранить прежнюю научную кампанию"
	)
	await _capture("03-pass-conclusion")
	scene.queue_free()
	await _frames()
	await _load_shift()
	await _activate("Карта дежурства")
	_expect(
		_find(scene, "NGC 4634", true) != null and _find(scene, "NGC 5023", true) != null,
		"Восстановить обе находки и их поля после отдельной загрузки"
	)
	if failed:
		_report()
		return
	await _capture("04-pass-records")
	await _activate("Наблюдать · Волосы Вероники")
	await _activate("Сверить по атласу")
	_expect(
		is_instance_valid(scene.exposure.finder) and scene.exposure.finder.field_index == 0,
		"Вернуться к исходному полю"
	)
	await _activate("Назад к прибору")
	await _activate("Разобрать снимки")
	_expect(_find(scene, "Найти галактики на карте") != null, "Оставить изначальную игру доступной")
	scene.queue_free()
	await _frames()
	_report()


func _load_shift() -> void:
	scene = SCENE.instantiate()
	scene.investigation.checkpoint_path = checkpoint
	scene.journal.path = checkpoint + ".journal"
	root.add_child(scene)
	await _frames()


func _phase(side: int, phase: String) -> void:
	var deadline := create_timer(11.0)
	while scene.exposure.cues[side].phase != phase and deadline.time_left > 0.0:
		await process_frame
	_expect(scene.exposure.cues[side].phase == phase, "Механизм самостоятельно достигает " + phase)


func _identify(first: String, second: String) -> void:
	await _activate("Сверить по атласу")
	if failed:
		return
	await _activate(first)
	await _activate(second)
	await _activate("Отметить галактику в журнале")
	_expect(not is_instance_valid(scene.exposure.finder), "Вернуться от атласа к месту наблюдения")
