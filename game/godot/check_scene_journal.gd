extends RefCounted

const SCENE := preload("res://observatory.tscn")
const ObservatoryJournal = preload("res://observatory_journal.gd")
const CampaignSession = preload("res://campaign_session.gd")
const DETAILS := [
	"phase",
	"imageId",
	"before",
	"after",
	"label",
	"architecture",
	"experimentKey",
	"scope",
	"correct",
	"total",
	"code",
]


class FailedDispatch:
	extends RefCounted

	var campaign := {"state": {"labels": {}}}
	var response := CampaignSession.NOT_READY

	func dispatch(_action: String, _payload: Dictionary) -> String:
		return response


func run(check: SceneTree) -> void:
	var checkpoint: String = check.checkpoint
	var journal_path := checkpoint + ".journal"
	var final_campaign: Dictionary = check._saved_campaign()
	var export := await _export(check, "completed-shift.json", true)
	if check.failed:
		return
	var shift := _completed_shift(check, export, final_campaign)
	if check.failed:
		return

	await _reopen(check, checkpoint, journal_path)
	await check._activate("Продолжить смену")
	check._expect(
		check._find(check.scene, "Смена завершена", true) != null, "Открыть прежний финал"
	)
	await check._activate("О проекте")
	await check._activate("В комнату")
	_check_resume_events(check, shift, journal_path)
	_check_error_codes(check, checkpoint + ".errors")
	if check.failed:
		return
	var saved_hash := FileAccess.get_sha256(checkpoint)
	var journal_hash := FileAccess.get_sha256(journal_path)
	await check._activate("Новая смена")
	await check._key(KEY_ESCAPE)
	check._expect(FileAccess.get_sha256(checkpoint) == saved_hash, "Отмена сохраняет прогресс")
	check._expect(FileAccess.get_sha256(journal_path) == journal_hash, "Отмена сохраняет журнал")
	await check._activate("Новая смена")
	await check._activate("Начать заново")
	check._expect(check._saved_campaign().phase == "intro", "Явное подтверждение начинает смену")
	var reset_report := await _export(check, "after-reset.json")
	if check.failed:
		return
	check._expect(reset_report.sessions.size() == 2, "Выгрузить прежнюю и новую смены")
	if reset_report.sessions.size() != 2:
		return
	var previous: Dictionary = reset_report.sessions[0]
	var current: Dictionary = reset_report.sessions[1]
	check._expect(
		(
			previous.sessionId == shift.sessionId
			and previous.closed
			and previous.events.slice(0, shift.events.size()) == shift.events
		),
		"Продолжение сохраняет идентификатор, порядок и прежние события"
	)
	check._expect(
		previous.seq > shift.seq and previous.events.back().type == "session_reset",
		"Записать явный сброс в прежней смене после продолжения"
	)
	check._expect(
		current.sessionId != previous.sessionId and current.events[0].type == "session_started",
		"Новая смена получает новый идентификатор"
	)
	await _unavailable_storage(check, checkpoint)


func _check_resume_events(check: SceneTree, before: Dictionary, path: String) -> void:
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var resumed: Dictionary = stored.sessions.back()
	check._expect(resumed.sessionId == before.sessionId, "Продолжить прежний журнал")
	var phases := []
	for event: Dictionary in resumed.events.slice(before.events.size()):
		if event.type == "phase_entered":
			phases.append(event.detail.phase)
	check._expect(
		phases == ["final"],
		"Записать восстановленный финал без вступления при продолжении и возврате из «О проекте»"
	)


func _check_error_codes(check: SceneTree, path: String) -> void:
	var journal := ObservatoryJournal.new()
	journal.path = path
	journal.load_local()
	journal.reset()
	var failed_dispatch := FailedDispatch.new()
	var before := FileAccess.get_sha256(path)
	check._expect(
		(
			journal.perform(failed_dispatch, "RUN", {}, false) == CampaignSession.NOT_READY
			and FileAccess.get_sha256(path) == before
		),
		"Не считать недоступное действие ошибкой чтения результата"
	)
	failed_dispatch.response = CampaignSession.BAD_RESULT
	var response := journal.perform(failed_dispatch, "RUN", {}, false)
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var event: Dictionary = stored.sessions.back().events.back()
	check._expect(
		(
			response == CampaignSession.BAD_RESULT
			and event.type == "known_error"
			and event.detail == {"code": "invalid_response"}
		),
		"Записать известный код только для ошибки ресурса результата"
	)


func _completed_shift(check: SceneTree, export: Dictionary, campaign: Dictionary) -> Dictionary:
	check._expect(export.sessions.size() == 1 and export.dropped == 0, "Одна смена без потерь")
	if check.failed:
		return {}
	var shift: Dictionary = export.sessions[0]
	var counts := {}
	var phases := []
	var ids := {}
	var final_result := {}
	var previous_time := 0
	for index in shift.events.size():
		var event: Dictionary = shift.events[index]
		check._expect(
			(
				event.size() == 10
				and event.schema == 1
				and event.channel == "desktop"
				and event.sessionId == shift.sessionId
				and event.seq == index + 1
			),
			"Проверить поля и последовательность события %d" % (index + 1)
		)
		check._expect(
			(
				event.elapsedMs >= previous_time
				and event.elapsedMs <= 86400000
				and not ids.has(event.eventId)
				and event.gameVersion == "godot-desktop.1"
				and event.protocolVersion == check.scene.investigation.campaign.PROTOCOL
			),
			"Проверить время, UUID и версии события %d" % (index + 1)
		)
		ids[event.eventId] = true
		previous_time = int(event.elapsedMs)
		for key: String in event.detail:
			check._expect(key in DETAILS, "Выгружать только разрешённые поля")
		counts[event.type] = counts.get(event.type, 0) + 1
		if event.type == "phase_entered":
			phases.append(event.detail.phase)
		if event.type == "result_opened" and event.detail.scope == "final":
			final_result = event.detail
	check._expect(
		(
			shift.seq == shift.events.size()
			and shift.channel == "desktop"
			and counts.get("session_started") == 1
			and counts.get("map_target_collected") == 4
			and counts.get("label_set") == 7
			and counts.get("old_label_confirmed") == 1
			and counts.get("help_opened", 0) >= 1
			and counts.get("explanation_opened", 0) >= 2
			and counts.get("architecture_selected", 0) >= 2
			and counts.get("run_opened") == 4
			and counts.get("result_opened") == 5
			and counts.get("final_opened") == 1
		),
		"Записать весь видимый маршрут без дублей"
	)
	for phase in [
		"intro", "story", "collect", "tutorial", "labels", "review", "repair", "model", "final"
	]:
		check._expect(phase in phases, "Записать вход на этап «%s»" % phase)
	check._expect(
		(
			final_result.get("architecture") == campaign.current.architecture
			and final_result.get("experimentKey") == campaign.current.labelKey
			and final_result.get("total") == 3
		),
		"Сопоставить итог с реально выбранной схемой и сохранёнными метками"
	)
	return shift


func _export(check: SceneTree, name: String, cancel_first := false) -> Dictionary:
	var checkpoint: String = check.scene.investigation.checkpoint_path
	var journal_path: String = check.scene.journal.path
	var campaign_hash := FileAccess.get_sha256(checkpoint)
	var journal_hash := FileAccess.get_sha256(journal_path)
	var output: String = check.checkpoint.get_base_dir().path_join(name)
	await check._activate("О проекте")
	await check._activate("Для стендиста: журнал смены")
	for text in [
		"не отправляет журнал по сети", "20 смен, 2000 событий и 1 МиБ", "Пропущено событий: 0"
	]:
		check._expect(check._find(check.scene, text, true) != null, "Показать диагностику: " + text)
	if journal_hash.is_empty():
		check._expect(
			check._find(check.scene, "Журнал доступен только до закрытия игры", true) != null,
			"Показать режим хранения в памяти"
		)
	if check.failed:
		return {}
	await check._capture(name.get_basename() + "-diagnostics")
	if cancel_first:
		await _check_cancel(check, output.get_base_dir())
		if not check.failed:
			await _check_save_guard(check, checkpoint)
		if check.failed:
			return {}
	var dialog := await _open_dialog(check)
	if dialog == null:
		return {}
	await _type_destination(check, dialog, name)
	if check.failed:
		return {}
	await check._capture(name.get_basename() + "-dialog")
	await check._key(KEY_ENTER)
	await check._frames()
	check._expect(
		check._find(check.scene, "Журнал сохранён.", true) != null, "Показать успешную выгрузку"
	)
	check._expect(FileAccess.get_sha256(checkpoint) == campaign_hash, "Выгрузка не меняет смену")
	check._expect(FileAccess.get_sha256(journal_path) == journal_hash, "Выгрузка не меняет журнал")
	var hash := FileAccess.get_sha256(output)
	var raw := FileAccess.get_file_as_string(output) if not hash.is_empty() else ""
	var exported: Variant = JSON.parse_string(raw)
	check._expect(
		(
			exported is Dictionary
			and exported.size() == 4
			and exported.get("schema") == 1
			and exported.get("exportedAt", "").ends_with("Z")
			and exported.get("sessions") is Array
			and exported.get("dropped") == 0
			and hash.length() == 64
		),
		"Получить JSON нужной версии с SHA-256"
	)
	check._expect(
		checkpoint not in raw and not raw.contains("https://") and not raw.contains("deviceId"),
		"Не записывать путь к сохранению, ссылки и идентификатор устройства"
	)
	if check.failed:
		return {}
	print("Journal export · %s · SHA-256 %s" % [name, hash])
	return exported


func _check_cancel(check: SceneTree, directory: String) -> void:
	var dialog := await _open_dialog(check)
	if dialog == null:
		return
	await check._key(KEY_ESCAPE)
	check._expect(
		not FileAccess.file_exists(directory.path_join("science-day-journal.json")),
		"Отмена не создаёт файл"
	)
	check._expect(not is_instance_valid(dialog) or not dialog.visible, "Отмена закрывает диалог")


func _check_save_guard(check: SceneTree, checkpoint: String) -> void:
	var before := FileAccess.get_sha256(checkpoint)
	var dialog := await _open_dialog(check)
	if dialog == null:
		return
	await _type_destination(check, dialog, checkpoint.get_file())
	await check._key(KEY_ENTER)
	await check._key(KEY_ENTER)
	await check._frames()
	check._expect(
		check._find(check.scene, "Сохранение смены нельзя заменить журналом", true) != null,
		"Не разрешать выгрузку поверх текущего сохранения"
	)
	check._expect(FileAccess.get_sha256(checkpoint) == before, "Защитить сохранённую смену")


func _open_dialog(check: SceneTree) -> FileDialog:
	await check._activate("Выгрузить JSON")
	var dialog := check.scene.find_child("JournalExport", true, false) as FileDialog
	check._expect(
		dialog != null and dialog.visible and dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE,
		"Открыть встроенный диалог выбора файла"
	)
	if dialog == null or not dialog.visible:
		return null
	return dialog


func _type_destination(check: SceneTree, dialog: FileDialog, name: String) -> void:
	var field := dialog.get_line_edit()
	check._expect(field.has_focus(), "Выбрать поле имени файла при открытии")
	var select_all := InputEventKey.new()
	select_all.keycode = KEY_A
	select_all.meta_pressed = OS.get_name() == "macOS"
	select_all.ctrl_pressed = not select_all.meta_pressed
	select_all.pressed = true
	Input.parse_input_event(select_all)
	var release := select_all.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	for index in name.length():
		var character := InputEventKey.new()
		character.unicode = name.unicode_at(index)
		character.pressed = true
		Input.parse_input_event(character)
	await check._frames()
	check._expect(field.text == name, "Ввести имя файла видимым полем")


func _reopen(check: SceneTree, checkpoint: String, journal_path: String) -> void:
	check.root.remove_child(check.scene)
	check.scene.queue_free()
	check.scene = SCENE.instantiate()
	check.scene.investigation.checkpoint_path = checkpoint
	check.scene.journal.path = journal_path
	check.scene.journal.export_directory = checkpoint.get_base_dir()
	check.root.add_child(check.scene)
	await check._frames()


func _unavailable_storage(check: SceneTree, base_checkpoint: String) -> void:
	var campaign := base_checkpoint + ".memory"
	var inaccessible := base_checkpoint + ".missing-folder/journal.json"
	await _reopen(check, campaign, inaccessible)
	await check._activate("Помочь Нике")
	await check._activate("Найти галактики на карте")
	await check._activate("Messier 85")
	await check._activate("Добавить в выборку")
	check._expect(
		check._find(check.scene, "Снимки задания · 1 из 4", true) != null,
		"Продолжить игру при отказе диска журнала"
	)
	await check._activate("В комнату")
	await check._activate("В комнату")
	var recorded := await _export(check, "memory-shift.json")
	if check.failed:
		return
	var events: Array = recorded.sessions[0].events
	var collected_m85 := func(event: Dictionary) -> bool:
		return event.type == "map_target_collected" and event.detail.imageId == "child_m85"
	check._expect(events.any(collected_m85), "Выгрузить действия, записанные в память")
