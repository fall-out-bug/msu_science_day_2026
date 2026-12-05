extends SceneTree

const SCENE := preload("res://observatory.tscn")
const BalconyCheck = preload("res://check_scene_balcony.gd")
const JournalCheck = preload("res://check_scene_journal.gd")
const SkyCheck = preload("res://check_sky_scene.gd")

var scene: Control
var checkpoint := ""
var captures := ""
var mode := ""
var failed := false


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--checkpoint="):
			checkpoint = argument.trim_prefix("--checkpoint=")
		if argument.begins_with("--captures="):
			captures = argument.trim_prefix("--captures=")
		if (
			argument
			in [
				"keyboard",
				"mouse",
				"nika-room",
				"cnn-help",
				"journal",
				"resource-recovery",
				"result-recovery",
				"stop-map",
				"resume-map",
				"resume-labels",
				"stop-repair",
				"resume-repair",
				"resume-guide",
				"stop-editor",
				"resume-editor",
				"resume-own-comparison",
				"resume-own-result",
				"resume-finish",
				"resume-final",
				"resume-sky",
				"zero"
			]
		):
			mode = argument
	Input.use_accumulated_input = false
	_run.call_deferred()


func _run() -> void:
	if checkpoint.is_empty() or mode.is_empty():
		push_error("Pass a route and --checkpoint=PATH. See the Godot README for usage.")
		quit(2)
		return
	scene = SCENE.instantiate()
	scene.get("investigation").checkpoint_path = checkpoint
	scene.journal.path = checkpoint + ".journal"
	scene.journal.export_directory = checkpoint.get_base_dir()
	if mode == "resource-recovery":
		await _resource_recovery()
		_report()
		return
	root.add_child(scene)
	await _frames()
	_expect(root.get_visible_rect().size == Vector2(1280, 720), "Размер окна 1280 × 720")
	if _find(scene, "Ночь открытий: приключение в обсерватории", true) == null:
		_expect(false, "Показать полное название на старте")
		_report()
		return
	if mode in ["mouse", "keyboard"]:
		await BalconyCheck.new().run(self)
	if mode == "nika-room":
		await BalconyCheck.new().walk_lab(self)
	if failed or mode == "nika-room" or await _resume_checkpoint():
		_report()
		return
	if mode in ["resume-map", "resume-labels"]:
		await _activate("Продолжить смену")
	else:
		await _capture("01-intro")
		await _activate("Разобрать снимки")
		_expect(
			(
				_find(scene, "Меня тоже зовут Вероника, но можно просто Ника.", true) != null
				and _find(scene, "С волосами у меня и без созвездия хватает хлопот.", true) != null
			),
			"Открыть имя и шутку Ники до поиска M85"
		)
		await _capture("01a-briefing")
		await _activate("Найти галактики на карте")
	if mode == "resume-labels":
		_expect(_find(scene, "Размечено 2 из 4", true) != null, "Восстановить две метки")
	else:
		await _collect()
		if failed or mode == "stop-map":
			_report()
			return
		await _try_tutorial()
	if mode == "zero":
		await _zero_route()
		_report()
		return
	await _mark_photos()
	if mode != "resume-map":
		await _first_prediction()
		await _repair_and_guide()
		if mode == "result-recovery" and not failed:
			await _result_recovery()
		if not failed and mode in ["mouse", "keyboard", "stop-editor", "journal"]:
			await _start_independent_draft()
			if mode != "stop-editor" and not failed:
				await _run_independent()
				await _finish_independent()
				if not failed:
					if mode == "journal":
						await _finish_shift()
						if not failed:
							await JournalCheck.new().run(self)
					else:
						await _all_architectures()
						await _finish_shift()
						if not failed:
							await _activate("Исследовать звёздное небо")
							await _explore(false)
	_report()


func _resource_recovery() -> void:
	var pack := checkpoint + ".test-pack"
	_expect(
		DirAccess.make_dir_absolute(pack) == OK, "Создать отдельный каталог для проверки отказа"
	)
	if failed:
		return
	var saved := preload("res://investigation.gd").new()
	saved.checkpoint_path = checkpoint
	_expect(not FileAccess.file_exists(checkpoint), "Использовать отдельное тестовое сохранение")
	_expect(saved.load_catalog().is_empty() and saved.dispatch("START").is_empty(), "Начать смену")
	if failed:
		return
	saved.view = "map"
	saved.found_ids.append(saved.task_ids[0])
	saved.save_progress()
	var before := FileAccess.get_file_as_bytes(checkpoint)
	scene.investigation.pack_root = pack
	root.add_child(scene)
	await _frames()
	var retry := "Повторить загрузку"
	_expect(_find(scene, "пакет научных данных", true) != null, "Указать отказ научного пакета")
	_expect(_find(scene, "полный комплект", true) != null, "Объяснить восстановление офлайн")
	_expect(_find(scene, "из исходников", true) != null, "Подсказать восстановление при сборке")
	_expect(_find(scene, "Новая смена") == null, "Скрыть сброс прогресса при отказе ресурсов")
	var button := _find(scene, retry) as Button
	_expect(button != null and button.has_focus(), "Передать фокус кнопке повторной загрузки")
	if failed:
		return
	for control in scene.find_children("*", "Control", true, false):
		_expect(
			root.get_visible_rect().encloses(control.get_global_rect()),
			"Экран отказа целиком виден"
		)
	await _capture("resource-failure")
	await _activate(retry)
	_expect(_find(scene, "пакет научных данных", true) != null, "Повторить проверку при отказе")
	_expect(
		DirAccess.make_dir_absolute(pack.path_join("sky")) == OK, "Создать каталог тестового атласа"
	)
	for file in ["manifest.json", "manifest.sha256", "sky/manifest.sha256"]:
		_copy_pack_file(pack, file)
	var broken := FileAccess.open(pack.path_join("sky/manifest.json"), FileAccess.WRITE)
	broken.store_string("{}")
	broken.close()
	await _activate(retry)
	_expect(
		_find(scene, "целостности списка целей карты", true) != null,
		"Распознать повреждённый атлас"
	)
	_expect(before == FileAccess.get_file_as_bytes(checkpoint), "Сохранить смену при отказах")
	_copy_pack_file(pack, "sky/manifest.json")
	await _activate(retry)
	_expect(_find(scene, retry) == null, "Убрать экран отказа после восстановления")
	_expect(_find(scene, "Продолжить смену") != null, "Открыть сохранённую смену")
	await _activate("Продолжить смену")
	_expect(_find(scene, "Снимки задания · 1 из 4", true) != null, "Восстановить собранный снимок")


func _copy_pack_file(pack: String, relative: String) -> void:
	var bytes := FileAccess.get_file_as_bytes("res://assets/generated/".path_join(relative))
	var file := FileAccess.open(pack.path_join(relative), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _result_recovery() -> void:
	var pack := checkpoint + ".test-pack"
	_expect(
		DirAccess.make_dir_recursive_absolute(pack.path_join("sky")) == OK,
		"Подготовить копию пакета без результата одной схемы"
	)
	if failed:
		return
	for file in [
		"manifest.json",
		"manifest.sha256",
		"sky/manifest.json",
		"sky/manifest.sha256",
		"cnn-d1-r.json"
	]:
		_copy_pack_file(pack, file)
	var before := FileAccess.get_file_as_bytes(checkpoint)
	root.remove_child(scene)
	scene.queue_free()
	scene = SCENE.instantiate()
	scene.investigation.checkpoint_path = checkpoint
	scene.journal.path = checkpoint + ".journal"
	scene.investigation.pack_root = pack
	root.add_child(scene)
	await _frames()
	var retry := "Повторить загрузку"
	_expect(
		_find(scene, "Не удалось прочитать результаты сети. Прогресс сохранён.", true) != null,
		"Показать, что не прочитан результат сети, а сохранение цело"
	)
	_expect(_find(scene, "полный комплект", true) != null, "Объяснить, как вернуть результат")
	_expect(_find(scene, "Новая смена") == null, "Не предлагать сбросить совместимую смену")
	var button := _find(scene, retry) as Button
	_expect(button != null and button.has_focus(), "Передать фокус кнопке повторной загрузки")
	if failed:
		return
	await _capture("result-failure")
	await _activate(retry)
	_expect(_find(scene, retry) != null, "При отсутствующем результате оставить повтор загрузки")
	_expect(before == FileAccess.get_file_as_bytes(checkpoint), "Сохранить байты смены при отказе")
	_copy_pack_file(pack, "cnn-d2-r.json")
	await _activate(retry)
	_expect(_find(scene, retry) == null, "Закрыть экран отказа после восстановления результата")
	await _activate("Продолжить смену")
	_expect(
		_find(scene, "d2-r · Снимок", true) != null,
		"Восстановить проверенную схему на рабочем столе"
	)
	_task_photo_selected()
	_check_comparison("d1-r", "1021121", "d2-r", "1021121")
	_expect(before == FileAccess.get_file_as_bytes(checkpoint), "Сохранить метки и результат")
	await _capture("result-recovered")


func _resume_checkpoint() -> bool:
	if mode in ["resume-finish", "resume-final", "resume-sky"]:
		await _activate("Продолжить смену")
		match mode:
			"resume-finish":
				await _finish_shift()
			"resume-final":
				await _check_final()
				await _activate("Исследовать звёздное небо")
				await _key(KEY_RIGHT)
				await _key(KEY_EQUAL)
			"resume-sky":
				await _explore(true)
		return true
	if mode in ["resume-editor", "resume-own-comparison", "resume-own-result"]:
		await _activate("Продолжить смену")
		await _resume_independent()
		return true
	if mode in ["resume-repair", "resume-guide"]:
		await _activate("Продолжить смену")
		if mode == "resume-repair":
			await _repair_and_guide()
		else:
			await _observe()
		return true
	return false


func _collect() -> void:
	var targets := ["Messier 85", "IC 5332", "NGC 5023", "NGC 3318"]
	var start := 2 if mode == "resume-map" else 0
	var end := 2 if mode == "stop-map" else targets.size()
	if mode == "resume-map":
		_expect(
			_find(scene, "Снимки задания · 2 из 4", true) != null, "Восстановить снимки на карте"
		)
	for index in range(start, end):
		await _collect_photo(scene.investigation.task_ids[index], targets[index])
		if failed:
			return
	_expect(
		_find(scene, "Снимки задания · %d из 4" % end, true) != null,
		"Собрать %d разных целей на карте" % end
	)
	await _capture("02-map")
	if not failed and mode != "stop-map":
		await _activate("В комнату")


func _collect_photo(id: String, title: String) -> void:
	await _activate(title, scene.sky.get("_task_panel"))
	await _press_button(SkyCheck.find_marker(scene.sky, id), title)
	var card: Node = scene.sky.get_node_or_null("CardOverlay")
	_expect(card != null, "Открыть метку " + title)
	if card != null and _find(card, title, true) == null:
		await _activate(title, card)
		card = scene.sky.get_node_or_null("CardOverlay")
	if not failed:
		await _activate("Добавить в выборку", card)


func _try_tutorial() -> void:
	await _activate("К рабочему столу")
	_expect(_find(scene, "IC 2006", true) != null, "Открыть отдельный пример")
	_check_station_mentor()
	if mode == "journal":
		await _activate("Попросить подсказку")
	await _activate("Видна спираль")
	_expect(_find(scene, "Твоя пробная метка", true) != null, "Объяснить пробную метку")
	await _capture("03-tutorial")
	var saved := _saved_campaign()
	for id in ["child_m85", "child_ic5332", "child_ngc5023", "fixed_ngc3318"]:
		var labels: Dictionary = saved.get("labels", {})
		_expect(labels.has(id) and labels[id] == null, "Проба не записала метку %s" % id)
	_expect(
		"tutorial_ic2006" not in saved.get("labels", {}),
		"Пример не редактирует фиксированную метку"
	)
	await _activate("Перейти к разметке")
	_expect(_find(scene, "Размечено 0 из 4", true) != null, "Оставить учебные метки пустыми")


func _mark_photos() -> void:
	_check_station_mentor()
	var targets := ["Messier 85", "IC 5332", "NGC 5023", "NGC 3318"]
	var choices := ["Видна спираль", "Гладкая", "Вид с ребра", "Видна спираль"]
	var start := 2 if mode == "resume-labels" else 0
	var end := 2 if mode == "resume-map" else targets.size()
	for index in range(start, end):
		await _activate(targets[index])
		await _activate(choices[index])
	_expect(_find(scene, "Размечено %d из 4" % end, true) != null, "Записать %d меток" % end)
	await _capture("04-labels")


func _check_station_mentor() -> void:
	var mentor := scene.find_child("StationNika", true, false) as TextureRect
	_expect(
		mentor != null and mentor.is_visible_in_tree() and mentor.texture != null,
		"Показать Нику рядом с текущим снимком"
	)
	if mentor == null:
		return
	_expect(_find(scene, "Ника", true) != null, "Подписать реплику Ники")
	_expect(mentor.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Ника пропускает нажатия")
	var card := _find(scene, "Гладкая").get_parent().get_parent() as PanelContainer
	_expect(
		(
			mentor.get_global_rect().intersects(card.get_global_rect())
			and card.is_greater_than(mentor)
		),
		"Прикрыть низ фигуры Ники передней карточкой выбора класса"
	)


func _first_prediction() -> void:
	await _activate("Проверить на других снимках")
	for line in [
		"заранее рассчитанный",
		"искусственного интеллекта (ИИ)",
		"по признакам на снимке",
		"Предсказание — метка, которую выбрала модель",
		"на них сеть не училась",
		"оставить те же снимки и схему сети, изменятся ли ответы?"
	]:
		_expect(_find(scene, line, true) != null, "Пояснить первый опыт: " + line)
	var saved := _saved_campaign()
	var reference: Dictionary = saved.get("current", {})
	_expect(reference.get("labelKey") == "1021100", "Сохранить семь меток в порядке протокола")
	_expect(reference.get("architecture") == "d1-r", "Запустить исходную односвёрточную CNN")
	var asset := "res://assets/generated/cnn-d1-r.json"
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(asset))
	var words := {"smooth": "Гладкая", "spiral": "Видна спираль", "edge_on": "Вид с ребра"}
	for prediction: Dictionary in source["1021100"].review.predictions:
		var title: String = scene.investigation.photo(prediction.id).name
		var pair := "%s · Модель: %s" % [title, words[prediction.predicted]]
		_expect(_find(scene, pair, true) != null, "Показать точный ответ %s" % pair)
	_expect(_find(scene, "NGC 2768", true) == null, "Сохранить итоговую выборку отдельно")
	await _capture("05-review")


func _repair_and_guide() -> void:
	if mode != "resume-repair":
		await _activate("Проверить старые метки")
		_check_station_mentor()
		if failed:
			return
		await _activate("Подтвердить прежнюю метку")
		_expect(_find(scene, "Подтверждено 1 из 3", true) != null, "Принять прежнее значение")
		_expect(_find(scene, "Проверить исправления") == null, "Не пускать до трёх подписей")
		if mode == "stop-repair":
			return
	else:
		_expect(_find(scene, "Подтверждено 1 из 3", true) != null, "Восстановить проверку меток")
		_check_station_mentor()
	await _activate("NGC 7090")
	await _activate("Вид с ребра")
	await _activate("NGC 691")
	await _activate("Видна спираль")
	await _activate("Проверить исправления")
	_expect(
		_saved_campaign().current.labelKey == "1021121", "Записать новые метки в порядке протокола"
	)
	_check_comparison("d1-r", "1021100", "d1-r", "1021121")
	var speech := _find(scene, "Ника ·", true) as Label
	_expect(
		speech != null and "стало больше" in speech.text and "с 0 до 2 из 3" in speech.text,
		"Сказать в реплике Ники, что после исправления меток совпадений стало больше"
	)
	await _capture("06-repair-comparison")
	await _activate("NGC 4762")
	await _activate("Посмотреть готовую сеть")
	_expect(_find(scene, "Архитектура", true) != null, "Объяснить CNN до действия")
	for explanation in [
		"среднее каждой карты признаков",
		"оценку для каждого класса",
		"от 0 до 1",
		"сумма равна 1",
		"Класс с наибольшим значением"
	]:
		_expect(_find(scene, explanation, true) != null, "Объяснить этап CNN: " + explanation)
	if mode in ["mouse", "keyboard", "cnn-help", "journal"]:
		await _check_cnn_help()
		if failed or mode == "cnn-help":
			return
	await _activate("Добавить вторую свёртку")
	_expect(_saved_campaign().current == null, "Не показывать прежний результат как новый")
	await _activate("Проверить две свёртки")
	_check_comparison("d1-r", "1021121", "d2-r", "1021121")
	if mode not in ["resume-repair", "result-recovery"]:
		await _observe()


func _check_cnn_help() -> void:
	var help := _find(scene, "Как устроена сеть?") as Button
	_expect(help != null, "Показать справку до первого изменения схемы")
	if help == null:
		return
	_expect(
		root.get_visible_rect().encloses(help.get_global_rect()),
		"Справка целиком видна до перевода фокуса"
	)
	var before := FileAccess.get_file_as_bytes(checkpoint)
	await _activate(help.text)
	for line in [
		"Карта признаков",
		"Участок 3 × 3",
		"Фильтр 3 × 3",
		"Отклик",
		"= 5",
		"Учебная иллюстрация",
		"ReLU",
		"BatchNorm",
		"Dropout"
	]:
		var explanation := _find(scene, line, true)
		_expect(explanation != null, "Показать в справке: " + line)
		if explanation != null:
			_expect(
				root.get_visible_rect().encloses(explanation.get_global_rect()),
				"Вместить на экран справку: " + line
			)
	var close := _find(scene, "Вернуться к схеме") as Button
	_expect(close != null and close.has_focus(), "Передать фокус кнопке закрытия справки")
	if failed:
		return
	await _key(KEY_TAB)
	_expect(close.has_focus(), "Удержать фокус внутри открытой справки")
	await _capture("06a-cnn-help")
	if mode == "mouse":
		await _activate(close.text)
	else:
		await _key(KEY_ESCAPE)
		await _frames()
	_expect(_find(scene, "Вернуться к схеме") == null, "Закрыть справку")
	_expect(is_instance_valid(help) and help.has_focus(), "Вернуть фокус кнопке справки")
	_expect(
		FileAccess.get_file_as_bytes(checkpoint) == before, "Справка не меняет контрольную точку"
	)
	_task_photo_selected()
	_expect(_find(scene, "Добавить вторую свёртку") != null, "Вернуться к той же учебной схеме")
	await _capture("06b-cnn-help-closed")


func _observe() -> void:
	_expect(_saved_campaign().cnnGuide == "observe", "Восстановить сравнение CNN")
	_check_comparison("d1-r", "1021121", "d2-r", "1021121")
	_task_photo_selected()
	await _capture("07-guide-observe")
	await _activate("Ошибки и метрики")
	_expect(_find(scene, "Матрица ошибок", true) != null, "Открыть матрицу ошибок")
	await _activate("Подробнее о метриках")
	_expect(_find(scene, "precision", true) != null, "Объяснить точность класса")
	_expect(_find(scene, "recall", true) != null, "Показать полноту класса")
	_expect(_find(scene, "F1", true) != null, "Показать F1")
	for line in [
		"Гладкая · precision 0.50 · recall 1.00 · F1 0.67",
		"Видна спираль · precision — · recall 0.00 · F1 0.00",
		"Вид с ребра · precision 1.00 · recall 1.00 · F1 1.00"
	]:
		_expect(_find(scene, line, true) != null, "Метрики опыта d2-r / 1021121: " + line)
	await _activate("Вернуться к сравнению")
	await _activate("Я сравнил ответы")
	_expect(_saved_campaign().cnnGuide == "independent", "Завершить учебный опыт")


func _task_photo_selected(title := "NGC 4762") -> void:
	var selected := _find(scene, title) as Button
	var photo := scene.get("guide_photo") as TextureRect
	var has_selection := selected != null and selected.button_pressed and selected.icon != null
	var correct_photo := has_selection and photo != null and photo.texture == selected.icon
	_expect(correct_photo, "Выделить миниатюру и показать выбранный снимок " + title)


func _start_independent_draft() -> void:
	_expect(_find(scene, "Проверить мою схему") == null, "Ждать изменения исходной схемы")
	var photo := scene.get("guide_photo") as TextureRect
	var initial_rect := photo.get_global_rect()
	await _activate("Убрать вторую свёртку")
	await _activate("Добавить BatchNorm")
	await _activate("Добавить Dropout")
	_expect(
		_saved_campaign().get("architecture") == "d1-r-bn-d", "Подготовить BatchNorm к перестановке"
	)
	if mode == "mouse":
		await _check_layer_drag()
		if failed:
			return
		await _activate("Выше: ReLU")
	else:
		await _activate("Выше: BatchNorm")
	_expect(_saved_campaign().get("architecture") == "d1-bn-r-d", "Поставить BatchNorm перед ReLU")
	if mode == "keyboard":
		var focused := root.gui_get_focus_owner() as Button
		var after_first := focused.text if focused != null else ""
		await _key(KEY_ENTER)
		await _frames()
		focused = root.gui_get_focus_owner() as Button
		var after_second := focused.text if focused != null else ""
		print("Фокус перестановки · Выше: BatchNorm → %s → %s" % [after_first, after_second])
		_expect(after_first == "Ниже: BatchNorm", "Перенести фокус на BatchNorm после подъёма")
		_expect(
			_saved_campaign().get("architecture") == "d1-r-bn-d",
			"Повторным Enter переместить тот же BatchNorm"
		)
		_expect(after_second == "Ниже: BatchNorm", "Сохранить фокус на BatchNorm после спуска")
		if failed:
			return
		await _activate("Выше: BatchNorm")
	var state := _saved_campaign()
	_expect(state.get("architecture") == "d1-bn-r-d", "Собрать схему видимыми операциями")
	_expect(state.get("current") == null, "Отделить черновик схемы от прежних ответов")
	_expect(
		_find(scene, "Предыдущий результат относится к другой архитектуре", true) != null,
		"Явно отметить результат другой схемы"
	)
	_expect(
		is_instance_valid(photo) and photo.get_global_rect() == initial_rect,
		"Редактировать на том же столе, сохранив положение снимка"
	)
	_task_photo_selected()


func _check_layer_drag() -> void:
	var destination := _drag_layer("1. ReLU", "3. Dropout")
	if not destination.is_finite():
		return
	var dragging := root.gui_is_dragging()
	_expect(dragging, "Начать перетаскивание ReLU в графическом интерфейсе")
	_expect(_saved_campaign().get("architecture") == "d1-r-bn-d", "Менять схему при отпускании")
	if dragging:
		await _capture("07a-active-layer-drag")
	_mouse_button(destination, false)
	await _frames()
	if not dragging:
		return
	_expect(
		not root.gui_is_dragging() and root.gui_is_drag_successful(),
		"Завершить перетаскивание на третьей строке"
	)
	_expect(_saved_campaign().get("architecture") == "d1-bn-d-r", "Вставить ReLU после Dropout")
	var focused := _find(scene, "Выше: ReLU")
	_expect(
		focused != null and root.gui_get_focus_owner() == focused,
		"Перевести фокус на кнопку перенесённого ReLU"
	)
	if failed:
		return
	await _capture("07b-layer-dropped")
	var saved := FileAccess.get_file_as_bytes(checkpoint)
	destination = _drag_layer("3. ReLU", "1. BatchNorm")
	if not destination.is_finite():
		return
	_expect(root.gui_is_dragging(), "Начать второе перетаскивание для проверки Escape")
	await _key(KEY_ESCAPE)
	_mouse_button(destination, false)
	await _frames()
	_expect(
		not root.gui_is_dragging() and not root.gui_is_drag_successful(), "Отменить жест Escape"
	)
	_expect(saved == FileAccess.get_file_as_bytes(checkpoint), "Сохранить порядок после Escape")
	_expect(
		_find(scene, "3. ReLU", true) != null and root.gui_get_focus_owner() == focused,
		"После Escape оставить редактор и фокус на ReLU"
	)
	if not failed:
		print("Перетаскивание ReLU · d1-r-bn-d → d1-bn-d-r · фокус «Выше: ReLU» · Escape")


func _drag_layer(from_label: String, to_label: String) -> Vector2:
	var from := _find(scene, from_label, true)
	var to := _find(scene, to_label, true)
	_expect(from != null and to != null, "Найти начало и цель перетаскивания")
	if from == null or to == null:
		return Vector2.INF
	_expect(
		(
			root.get_visible_rect().encloses(from.get_global_rect())
			and root.get_visible_rect().encloses(to.get_global_rect())
		),
		"Показать обе строки в окне до начала жеста"
	)
	var start := from.get_global_rect().get_center()
	var finish := to.get_global_rect().get_center()
	_mouse_move(start)
	_mouse_button(start, true)
	_mouse_move(finish, finish - start)
	return finish


func _run_independent() -> void:
	await _activate("Проверить мою схему")
	var state := _saved_campaign()
	_expect(state.get("cnnGuide") == "independent-observe", "Открыть самостоятельное сравнение")
	if not failed:
		_check_comparison("d2-r", "1021121", "d1-bn-r-d", "1021121")
		await _capture("08-independent-comparison")


func _finish_independent() -> void:
	_expect(_find(scene, "Выбери любую из трёх миниатюр", true) != null, "Предложить снимки")
	await _activate("NGC 3982")
	_expect(_saved_campaign().get("cnnGuide") == "complete", "Закончить самостоятельный опыт")
	_task_photo_selected("NGC 3982")
	for line in ["Ника · NGC 3982:", "Снимок и обучающие метки те же"]:
		_expect(_find(scene, line, true) != null, "Разобрать выбранный снимок: " + line)


func _resume_independent() -> void:
	var state := _saved_campaign()
	_expect(state.get("architecture") == "d1-bn-r-d", "Восстановить точную схему")
	_expect(_find(scene, "d1-bn-r-d · Снимок", true) != null, "Показать восстановленную схему")
	_task_photo_selected("NGC 3982" if mode == "resume-own-result" else "NGC 4762")
	if mode == "resume-editor":
		_expect(state.get("current") == null, "Восстановить черновик без выдуманного результата")
		_expect(
			_find(scene, "Предыдущий результат относится к другой архитектуре", true) != null,
			"Восстановить пометку о предыдущей схеме"
		)
		await _run_independent()
	else:
		var stage := "independent-observe" if mode == "resume-own-comparison" else "complete"
		_expect(state.get("cnnGuide") == stage, "Восстановить этап самостоятельного опыта")
		_check_comparison("d2-r", "1021121", "d1-bn-r-d", "1021121")
		if mode == "resume-own-comparison":
			await _finish_independent()
		else:
			await _activate("Проверить мою схему")
			_check_comparison("d2-r", "1021121", "d1-bn-r-d", "1021121")


func _all_architectures() -> void:
	# The path uses only public editor operations and visits each legal ordering.
	var order := {
		"r": "",
		"r-bn": "Добавить BatchNorm",
		"bn-r": "Выше: BatchNorm",
		"bn-r-d": "Добавить Dropout",
		"bn-d-r": "Выше: Dropout",
		"d-bn-r": "Выше: Dropout",
		"d-r-bn": "Ниже: BatchNorm",
		"r-d-bn": "Выше: ReLU",
		"r-bn-d": "Выше: BatchNorm",
		"r-d": "Убрать BatchNorm",
		"d-r": "Выше: Dropout",
	}
	var previous := "d1-bn-r-d"
	var visited := []
	await _activate("Убрать BatchNorm")
	await _activate("Убрать Dropout")
	await _activate("Добавить вторую свёртку")
	for depth in [2, 1]:
		for tail: String in order:
			if not order[tail].is_empty():
				await _activate(order[tail])
			var arch := "d%d-%s" % [depth, tail]
			var draft := _saved_campaign()
			_expect(draft.get("architecture") == arch and draft.get("current") == null, arch)
			_expect(_find(scene, arch + " · Снимок", true) != null, "Показать схему " + arch)
			await _activate("Проверить мою схему")
			var current: Variant = _saved_campaign().get("current")
			_expect(
				(
					current is Dictionary
					and current.get("architecture") == arch
					and current.get("labelKey") == "1021121"
				),
				"Открыть точный опыт %s / 1021121" % arch
			)
			_check_comparison(previous, "1021121", arch, "1021121")
			if failed:
				return
			visited.append(arch)
			previous = arch
		if depth == 2:
			await _activate("Убрать Dropout")
			await _activate("Убрать вторую свёртку")
	visited.sort()
	var protocol: Array = scene.investigation.campaign.catalog.architectures.duplicate()
	protocol.sort()
	_expect(visited == protocol, "Собрать и сравнить все 22 архитектуры исходного протокола")


func _finish_shift() -> void:
	await _activate("К итоговым снимкам")
	if not failed:
		await _check_final()


func _check_final() -> void:
	var state := _saved_campaign()
	_expect(state.phase == "final", "Открыть итоговую выборку")
	var shard := "res://assets/generated/cnn-%s.json" % state.architecture
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(shard))
	var result: Dictionary = table[state.current.labelKey].final
	var summary := "На итоговых снимках: %d из %d" % [result.correct, result.total]
	_expect(_find(scene, summary, true) != null, summary)
	_expect(
		_find(scene, "известны авторам", true) != null, "Указать происхождение итоговой выборки"
	)
	for p: Dictionary in result.predictions:
		var photo: Dictionary = scene.investigation.photo(p.id)
		var label: String = scene.investigation.class_label(p.predicted)
		_expect(_find(scene, "%s · Модель: %s" % [photo.name, label], true) != null, photo.name)
	_expect(_find(scene, "Messier 49", true) == null, "Не смешивать review и final")
	await _activate("Итоговые метрики")
	var acc := "Доля правильных ответов: %d из %d" % [result.correct, result.total]
	_expect(_find(scene, acc, true) != null, "Метрики итоговых трёх")
	await _activate("К итоговым снимкам")


func _explore(resumed: bool) -> void:
	var atlas: Control = scene.sky
	_expect(
		is_instance_valid(atlas) and atlas.visible and not atlas.show_tasks, "Свободный режим карты"
	)
	if failed:
		return
	var surface: Control = atlas.get("_surface")
	var manifest: Dictionary = atlas.get("_manifest")
	_expect(
		manifest.galaxies.size() == 24 and manifest.discoveries.size() == 10,
		"Материалы с координатами"
	)
	_expect(atlas.get("_task_panel").get_child_count() == 0, "Свободное небо без учебных целей")
	if resumed:
		var camera: Array = JSON.parse_string(FileAccess.get_file_as_string(checkpoint)).get(
			"camera", []
		)
		_expect(
			camera.size() == 3 and absf(surface.ra - 180.0) > 0.1, "Восстановить изменённую камеру"
		)
		if camera.size() == 3:
			_expect(
				is_equal_approx(surface.ra, camera[0]) and is_equal_approx(surface.zoom, camera[2]),
				"Восстановить центр и масштаб"
			)
	else:
		await _activate("Всё небо")
		var marker_ids := []
		for marker in atlas.get("_markers").get_children():
			marker_ids.append_array(marker.get_meta("object_ids"))
		_expect(marker_ids.size() == 34, "Показать 34 объекта прямо на карте")
		await _key(KEY_RIGHT)
		await _key(KEY_EQUAL)
	var pos := Vector3(surface.ra, surface.dec, surface.zoom)
	await _activate("Открытия по всему небу")
	for item: Dictionary in manifest.allSky.discoveries:
		_expect(_find(scene, item.title) != null, "Доступно открытие " + str(item.title))
	await _activate("Восемь радиосигналов-кандидатов")
	_expect(_find(scene, "NRAO/AUI/NSF.", true) != null, "Открыть научную карточку из итогов")
	await _key(KEY_ESCAPE)
	_expect(atlas.get_node_or_null("CardOverlay") == null, "Esc закрывает карточку")
	_expect(
		Vector3(surface.ra, surface.dec, surface.zoom) == pos, "Сохранить камеру после карточки"
	)
	await _key(KEY_ESCAPE)
	_expect(_find(scene, "Исследовать звёздное небо") != null, "Esc возвращает к итогам")
	await _activate("О проекте")
	for text in [
		"Игра „Ночь открытий: приключение в обсерватории“ создана на Факультете",
		"магистрант",
		"преподаватель",
		"GPT-6 Astra",
		"Работает без кофе, но под присмотром"
	]:
		_expect(_find(scene, text, true) != null, "Кредиты: " + text)
	await _activate("Вернуться к итогам")


func _zero_route() -> void:
	var ids: Array = scene.investigation.campaign.catalog.editableIds
	var words := ["Гладкая", "Видна спираль", "Вид с ребра"]
	var key := "0202212"
	for i in 4:
		await _activate(scene.investigation.photo(ids[i]).name)
		await _activate(words[int(key[i])])
	await _activate("Проверить на других снимках")
	await _activate("Проверить старые метки")
	for i in range(4, 7):
		await _activate(scene.investigation.photo(ids[i]).name)
		await _activate(words[int(key[i])])
	await _activate("Проверить исправления")
	await _activate("Посмотреть готовую сеть")
	await _activate("Добавить вторую свёртку")
	await _activate("Проверить две свёртки")
	await _activate("Я сравнил ответы")
	await _activate("Убрать вторую свёртку")
	await _activate("Проверить мою схему")
	_expect(_find(scene, "К итоговым снимкам") == null, "Финал закрыт до собственного сравнения")
	await _finish_independent()
	await _finish_shift()
	_expect(_find(scene, "На итоговых снимках: 0 из 3", true) != null, "Финал при 0/3")


func _check_comparison(a: String, k1: String, b: String, k2: String) -> void:
	var prefix := "res://assets/generated/cnn-"
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(prefix + a + ".json"))
	var after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(prefix + b + ".json"))
	var words := {"smooth": "Гладкая", "spiral": "Видна спираль", "edge_on": "Вид с ребра"}
	for i in range(3):
		var first: Dictionary = before[k1].review.predictions[i]
		var second: Dictionary = after[k2].review.predictions[i]
		var photo: Dictionary = scene.investigation.photo(first.id)
		var expected := (
			"%s · %s → %s" % [photo.name, words[first.predicted], words[second.predicted]]
		)
		var visible := _find(scene, expected, true)
		_expect(visible != null, expected)
		if visible != null:
			_expect(
				root.get_visible_rect().encloses(visible.get_global_rect()),
				"Показать весь результат на экране до перевода фокуса"
			)


func _saved_campaign() -> Dictionary:
	if not FileAccess.file_exists(checkpoint):
		_expect(false, "Сохранить контрольную точку на диске")
		return {}
	var decoded: Variant = JSON.parse_string(FileAccess.get_file_as_string(checkpoint))
	if decoded is not Dictionary:
		_expect(false, "Записать читаемую контрольную точку")
		return {}
	return decoded.get("campaign", {}).get("state", {})


func _activate(text: String, scope: Node = null) -> void:
	var button := _find(scene if scope == null else scope, text) as Button
	await _press_button(button, text)


func _press_button(button: Button, text: String) -> void:
	_expect(button != null, "Найти действие «%s»" % text)
	if button == null:
		return
	var main_actions := [
		"Проверить старые метки",
		"Проверить исправления",
		"К итоговым снимкам",
		"Исследовать звёздное небо",
		"Посмотреть готовую сеть",
		"Проверить две свёртки",
		"Я сравнил ответы",
		"Проверить мою схему",
		"Разобрать снимки",
		"Найти галактики на карте",
		"К рабочему столу",
		"Перейти к разметке",
		"Проверить на других снимках",
	]
	if (
		text in main_actions
		or text.begins_with("Добавить ")
		or text.begins_with("Убрать ")
		or text.begins_with("Выше: ")
		or text.begins_with("Ниже: ")
	):
		_expect(
			root.get_visible_rect().encloses(button.get_global_rect()),
			"Показать видимое действие «%s» до перевода фокуса" % text
		)
	if mode == "mouse":
		var point := button.get_global_rect().get_center()
		if button.is_in_group(&"place_markers"):
			point = button.global_position + Vector2(button.get("pin"))
		_mouse_move(point)
		_mouse_button(point, true)
		_mouse_button(point, false)
	else:
		for attempt in range(80):
			if root.gui_get_focus_owner() == button:
				break
			await _key(KEY_TAB)
		_expect(root.gui_get_focus_owner() == button, "Дойти клавишей Tab до «%s»" % button.text)
		if root.gui_get_focus_owner() == button:
			await _key(KEY_ENTER)
	await _frames()
	await _wait_for_walk()


func _mouse_move(point: Vector2, drag := Vector2.ZERO) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.relative = drag
	if drag != Vector2.ZERO:
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)


func _mouse_button(point: Vector2, down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = point
	click.global_position = point
	click.pressed = down
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(click, true)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame


func _find(node: Node, text: String, label := false) -> Control:
	if node is Control and not node.is_visible_in_tree():
		return null
	if label and node is Label and text in node.text:
		return node
	if not label and node is Button and not node.disabled and node.text == text:
		return node
	for child: Node in node.get_children():
		var result := _find(child, text, label)
		if result != null:
			return result
	return null


func _capture(name: String) -> void:
	if captures.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image != null:
		_expect(
			image.save_png(captures.path_join(name + ".png")) == OK, "Сохранить кадр «%s»" % name
		)


func _frames() -> void:
	await process_frame
	await process_frame


func _wait_for_walk() -> void:
	if not is_instance_valid(scene.nika) or scene.nika.route.is_empty():
		return
	var timeout := create_timer(12.0)
	while not scene.nika.route.is_empty() and timeout.time_left > 0.0:
		await process_frame
	_expect(scene.nika.route.is_empty(), "Дойти до цели, прежде чем продолжить")
	await _frames()


func _expect(condition: bool, description: String) -> void:
	if not condition:
		push_error(description)
		failed = true


func _report() -> void:
	if not failed:
		print("Godot scene PASS · %s" % mode)
	quit(1 if failed else 0)
