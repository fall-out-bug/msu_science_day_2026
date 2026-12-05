extends "res://check_scene.gd"

var step := ""


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument in ["return-from-final", "resume-free-experiment"]:
			step = argument
	mode = step
	super()


func _resume_checkpoint() -> bool:
	_expect(not step.is_empty(), "Use return-from-final or resume-free-experiment.")
	if failed:
		return true
	await _activate("Продолжить смену")
	if failed:
		return true
	if step == "return-from-final":
		await _activate("Исследовать звёздное небо")
		await _key(KEY_RIGHT)
		await _key(KEY_EQUAL)
		await _activate("В комнату")
		if not failed:
			await _draft_after_final()
	else:
		await _finish_after_final()
	if not failed:
		print("Godot final return PASS · %s" % step)
	return true


func _draft_after_final() -> void:
	var final_snapshot := _snapshot()
	var previous: Dictionary = final_snapshot.campaign.state
	_expect(previous.phase == "final", "Начать возврат с итогового экрана")
	_expect(previous.architecture == "d1-d-r", "Начать с проверенной схемы d1-d-r")
	_expect(final_snapshot.camera.size() == 3, "Запомнить положение свободного неба")
	var back := _find(scene, "Вернуться к опытам") as Button
	if back != null:
		_expect(
			root.get_visible_rect().encloses(back.get_global_rect()), "Показать кнопку возврата"
		)
	await _press_button(back, "Вернуться к опытам")
	if failed:
		return
	var bench_snapshot := _snapshot()
	var returned: Dictionary = bench_snapshot.campaign.state
	_expect(bench_snapshot.view == "workbench", "Открыть существующий рабочий стол")
	_expect(returned.labels == previous.labels, "Сохранить семь меток игрока")
	_expect(bench_snapshot.found == final_snapshot.found, "Сохранить собранные снимки")
	_expect(bench_snapshot.camera == final_snapshot.camera, "Сохранить положение свободного неба")
	_expect(returned.current == previous.current, "Вернуть проверенный результат той же схемы")
	_expect(returned.cnnGuide == "complete", "Сохранить завершённый самостоятельный опыт")
	await _activate("Добавить вторую свёртку")


func _finish_after_final() -> void:
	var draft := _saved_campaign()
	_expect(draft.architecture == "d2-d-r", "Показать черновик новой схемы")
	_expect(draft.current == null, "Отделить черновик от прежнего результата")
	_expect(_find(scene, "К итоговым снимкам") == null, "Скрыть итог до проверки черновика")
	_expect(
		_find(scene, "Предыдущий результат относится к другой архитектуре (d1-d-r)", true) != null,
		"Пометить прежний результат до нового запуска"
	)
	await _activate("Проверить мою схему")
	if failed:
		return
	_check_comparison("d1-d-r", "1021121", "d2-d-r", "1021121")
	await _activate("К итоговым снимкам")
	if failed:
		return
	_expect(_find(scene, "Повторный просмотр", true) != null, "Обозначить повторный просмотр")
	_expect(_find(scene, "На итоговых снимках: 1 из 3", true) != null, "Показать итог новой схемы")
	await _check_final()


func _snapshot() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(checkpoint))
