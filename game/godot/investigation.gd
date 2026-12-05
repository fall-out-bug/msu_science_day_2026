extends RefCounted
## Persist the room, collection and workbench around the scientific lesson.

const CampaignSession = preload("res://campaign_session.gd")
const ASSETS := "res://assets/generated/"
const SAVE_PATH := "user://campaign.json"
const RESTORE_RESULTS_UNAVAILABLE := CampaignSession.RESTORE_RESULTS_UNAVAILABLE
const ROOM := "observatory-night-v4.png"
const INTRO := "intro"
const LAYER_NAMES := {"r": "ReLU", "bn": "BatchNorm", "d": "Dropout"}
const LABEL_BRIEFINGS := {
	"child_m85":
	(
		"Обучающая выборка — снимки с метками, по которым модель подбирает параметры. "
		+ "Твоя метка добавится к этому снимку."
	),
	"child_ic5332":
	(
		"Признаки — свойства объекта, по которым его можно описать и сравнить с другими. "
		+ "На снимках мы смотрим на форму галактики и распределение света."
	),
	"child_ngc5023":
	(
		"Ракурс — направление, с которого мы видим объект. Один и тот же объект "
		+ "может выглядеть по-разному. Учитывай это при выборе метки."
	),
	"fixed_ngc3318":
	(
		"Машинное обучение — подбор параметров модели по примерам. Здесь результаты обучения "
		+ "уже рассчитаны: после разметки откроем вариант для твоих меток."
	),
	"old_ngc3610":
	"Качество данных зависит и от чёткости снимка, и от верной метки. Проверь подпись.",
	"old_ngc7090":
	"Шум в метках — ошибки и неточности в разметке. Обучение использует и такие метки.",
	"fixed_ngc691":
	"В контролируемом эксперименте меняют одно условие. Меняем метки, сохраняя снимки и сеть.",
}
const TRIAL_BRIEFING := (
	"Класс — категория снимков с общими признаками. Метка класса указывает, к какому классу "
	+ "мы отнесли снимок. Разметка — назначение таких меток. Попробуем на одном примере."
)

const RESOURCE_HELP := (
	"Для игры офлайн восстановите полный комплект этой версии из архива. "
	+ "Если вы заменили приложение или файл .pck, закройте игру и откройте восстановленную копию.\n"
	+ "При запуске из исходников соберите ресурсы по инструкции game/godot/README.md "
	+ "и нажмите «Повторить загрузку»."
)
const EUCLID_BRIEFING := (
	"Астрономам тоже нужна помощь с разметкой. В проекте Euclid Galaxy Zoo люди "
	+ "отмечают форму галактик, а модель ZooBot учится по этим примерам."
)
const FIXED_STAGES_BRIEFING := (
	"Глобальное усреднение находит среднее каждой карты признаков. "
	+ "Линейный слой вычисляет оценку для каждого класса. "
	+ "Softmax переводит оценки в числа от 0 до 1. Их сумма равна 1. "
	+ "Класс с наибольшим значением становится ответом модели."
)
const AI_BRIEFING := (
	"Это пример искусственного интеллекта (ИИ). Обученная на примерах модель "
	+ "выбирает класс галактики по признакам на снимке."
)
const TRAINING_SOURCE := (
	"Обучение выполнено заранее. Здесь открывается опыт "
	+ "с выбранными метками и устройством сети."
)
const REVIEW_BRIEFING := (
	"Предсказание — метка, которую выбрала модель. Проверочная выборка состоит из "
	+ "трёх других снимков: на них сеть не училась."
)
const REPAIR_BRIEFING := (
	"Ника · Сначала проверим старые метки в обучающей выборке. "
	+ "Если исправить метки и оставить те же снимки и схему сети, изменятся ли ответы?"
)
const WORKBENCH_ACTIONS := {
	"bridge": {"label": "Посмотреть готовую сеть", "event": "GUIDE_OPEN"},
	"intro": {"label": "Добавить вторую свёртку", "event": "GUIDE_ADD_CONVOLUTION"},
	"compare": {"label": "Проверить две свёртки", "event": "RUN"},
	"observe": {"label": "Я сравнил ответы", "event": "GUIDE_CONFIRM_COMPARE"},
	"independent": {"label": "Проверить мою схему", "event": "RUN"},
	"complete": {"label": "Проверить мою схему", "event": "RUN"}
}
const GUIDE_BRIEFINGS := {
	"intro":
	(
		"Ника · Архитектура задаёт устройство сети. Каждый слой преобразует данные. "
		+ "Свёртка ищет признаки, например края светлых областей. Что изменит вторая свёртка?"
	),
	"compare":
	"Ника · В схеме теперь две свёртки. Метки и снимки те же. Проверим, изменятся ли ответы сети.",
	"observe": "Ника · Сравни ответы с прежними. Какие из них совпадают со справочными метками?",
	"independent":
	(
		"Ника · Изменятся ли ответы сети, если поменять схему, оставив те же снимки и метки? "
		+ "Выбери, что изменить — число свёрток, состав или порядок слоёв."
	),
	"independent-observe":
	(
		"Ника · Выбери любую из трёх миниатюр. Разберём, что ответила сеть "
		+ "на этом снимке до и после изменения схемы."
	),
	"complete": "Ника · Перепутала ли сеть какие-нибудь классы? Загляни в «Ошибки и метрики»."
}
const FINAL_EXPLANATION := (
	"Ника · Ты сам разметил четыре снимка для обучения. Чтобы понять, поможет ли модель разобрать "
	+ "архив, мы сравнили её ответы после проверки меток и смены схемы. "
	+ "Так работают в Data Science — науке о данных. Для сравнения взяли три проверочных снимка. "
	+ "Три итоговых были известны авторам, а сеть на них не училась. "
	+ "По этим примерам рано судить о качестве сортировки всего архива."
)
const CREDITS := [
	(
		"Игра „Ночь открытий: приключение в обсерватории“ создана на Факультете "
		+ "искусственного интеллекта МГУ имени М. В. Ломоносова."
	),
	(
		"Факультет объединяет образование, научные исследования и практическое "
		+ "применение искусственного интеллекта."
	),
	"Анастасия Колесникова — магистрант факультета ИИ. Научное содержание и проверка фактов.",
	"Андрей Жуков — преподаватель факультета ИИ. Техника и игровые механики.",
	"GPT-6 Astra — генеративный ИИ. Код, тексты и сборка. Работает без кофе, но под присмотром.",
	(
		"Снимки ESA/Hubble и NASA имеют индивидуальные кредиты. Обсерватория и Ника — "
		+ "художественные иллюстрации для Science Day, созданные с OpenAI image_gen."
	)
]
const PHASE_FOR_VIEW := {
	"briefing": "tutorial",
	"archive": "tutorial",
	"map": "tutorial",
	"tutorial": "tutorial",
	"labels": "labels",
	"review": "review",
	"repair": "repair",
	"workbench": "review",
	"metrics": "review",
	"metrics-detail": "review",
	"final": "final",
	"final-metrics": "final",
	"final-metrics-detail": "final",
	"free-sky": "final",
}


# The atlas owns navigation. The campaign only restores and observes its camera.
class FreeSky:
	extends "res://sky_map.gd"
	signal camera_moved(position: Array)

	var initial_camera: Array

	func _open_all_sky() -> void:
		if not initial_camera.is_empty() and not _camera_initialized:
			_camera_initialized = true
			_surface.ra = initial_camera[0]
			_surface.dec = initial_camera[1]
			_surface.zoom = initial_camera[2]
			initial_camera = []
			_camera_changed()
			_surface.grab_focus()
		else:
			super()

	func _camera_changed() -> void:
		super()
		if _camera_initialized:
			camera_moved.emit([_surface.ra, _surface.dec, _surface.zoom])


var campaign := CampaignSession.new()
var task_ids := PackedStringArray()
var found_ids := PackedStringArray()
var measurements := {}
var view := INTRO
var sample_index := 0
var trial_choice := ""
var camera := []
var pack_root := ASSETS
var night_pass := preload("res://night_pass.gd").new()
var checkpoint_path := SAVE_PATH
var save_warning := ""
var journal_session_id := ""
var _preserve_save := false


static func bridge_briefing(before_correct: int, after_correct: int, total: int) -> String:
	var prefix := "Ника · Число совпадений со справочными метками "
	var prompt := " Сравни ответы на тех же снимках."
	if before_correct == after_correct:
		return prefix + ("осталось прежним — %d из %d." % [after_correct, total]) + prompt
	var direction := "больше" if after_correct > before_correct else "меньше"
	return (
		prefix
		+ ("стало %s: с %d до %d из %d." % [direction, before_correct, after_correct, total])
		+ prompt
	)


func load_catalog() -> String:
	var error := campaign.load_pack(pack_root)
	if not error.is_empty():
		return error
	var path := pack_root.path_join("sky/manifest.json")
	var checksum := pack_root.path_join("sky/manifest.sha256")
	if not FileAccess.file_exists(path) or not FileAccess.file_exists(checksum):
		return "Не удалось открыть список целей карты."
	var digest := FileAccess.get_file_as_string(checksum).strip_edges()
	if digest.length() != 64 or FileAccess.get_sha256(path) != digest:
		return "Проверка целостности списка целей карты не пройдена."
	var sky: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if sky is not Dictionary or sky.get("taskIds") != campaign.catalog.childIds:
		return "Цели карты расходятся с учебной выборкой."
	task_ids = PackedStringArray(sky.taskIds)
	return ""


func dispatch(action: String, payload := {}) -> String:
	return campaign.dispatch(action, payload)


func guide_briefing() -> String:
	var state := campaign.state
	if state.cnnGuide == "complete":
		if not state.current:
			return "Ника · Проверь схему, чтобы сравнить ответы."
		var previous: Variant = _own_comparison_baseline(state)
		if previous != null:
			return _photo_comparison_briefing(previous, state.current)
	if state.cnnGuide != "bridge":
		return GUIDE_BRIEFINGS.get(state.cnnGuide, "")
	var baseline: Dictionary = state.baseline
	var corrected: Dictionary = state.correctedReview
	if baseline.labelKey == corrected.labelKey and baseline.architecture == corrected.architecture:
		return "Ника · Ты подтвердил старые метки. Данные и ответы сети остались прежними."
	var before: Dictionary = baseline.result.review
	var after: Dictionary = corrected.result.review
	return bridge_briefing(before.correct, after.correct, after.total)


func edit_layers(operation: String, arg: Variant, offset: int) -> String:
	var current: String = campaign.state.architecture
	var parts := current.split("-")
	var depth := int(parts[0].substr(1))
	var tail := Array(parts.slice(1))
	match operation:
		"depth":
			depth = 3 - depth
		"add":
			tail.append(arg)
		"remove":
			tail.remove_at(arg)
		"move":
			var destination := int(arg) + offset
			if (
				int(arg) < 0
				or int(arg) >= tail.size()
				or destination < 0
				or destination >= tail.size()
			):
				return "Выбери другую строку для слоя."
			var layer: Variant = tail[arg]
			tail.remove_at(arg)
			tail.insert(destination, layer)
	return campaign.set_layers(depth, tail)


func scheme_text(architecture: String, parts: PackedStringArray) -> String:
	var sequence := PackedStringArray(["Снимок", "свёртка"])
	if parts[0] == "d2":
		sequence.append_array(["ReLU", "свёртка"])
	for layer in parts.slice(1):
		sequence.append(LAYER_NAMES[layer])
	sequence.append_array(["глобальное усреднение", "линейный слой", "softmax"])
	return "%s · %s" % [architecture, " → ".join(sequence)]


func _own_comparison_baseline(state: Dictionary) -> Variant:
	if state.cnnGuide == "complete" and state.architectureBaseline != null:
		return state.architectureBaseline
	return state.independentBaseline


func _photo_comparison_briefing(previous: Dictionary, current: Dictionary) -> String:
	var before: Dictionary = previous.result.review.predictions[sample_index]
	var after: Dictionary = current.result.review.predictions[sample_index]
	var old_label := class_label(before.predicted)
	var new_label := class_label(after.predicted)
	var observation := "в обеих схемах сеть ответила «%s»." % new_label
	if previous.architecture == current.architecture:
		observation = "ты снова проверил ту же схему. Ответ сети — «%s»." % new_label
	elif old_label != new_label:
		observation = (
			"сначала сеть ответила «%s», а после смены схемы — «%s»." % [old_label, new_label]
		)
	return (
		"Ника · %s: %s Снимок и обучающие метки те же. Больше об ответах — в «Ошибки и метрики»."
		% [photo(after.id).name, observation]
	)


func own_result_text(s: Dictionary) -> String:
	var previous: Variant = _own_comparison_baseline(s)
	if previous == null:
		return prediction_lines(s.current.result.review) if s.current else ""
	if not s.current:
		return (
			"Предыдущий результат относится к другой архитектуре (%s)." % previous.architecture
			if previous.architecture != s.architecture
			else "Для этой схемы можно снова открыть предыдущий опыт."
		)
	if s.cnnGuide == "independent":
		return "Исходная схема самостоятельного опыта: %s." % s.current.architecture
	var title := "%s → %s · те же метки" % [previous.architecture, s.current.architecture]
	return comparison_text(title, previous, s.current, false)


func prediction_lines(result: Dictionary) -> String:
	var lines := PackedStringArray()
	for pred: Dictionary in result.predictions:
		var sample := photo(pred.id)
		lines.append("%s · %s" % [sample.name, class_label(pred.predicted)])
	return "\n".join(lines)


func comparison_text(
	title: String, previous: Dictionary, current: Dictionary, show_overview := true
) -> String:
	var a: Dictionary = previous.result.review
	var b: Dictionary = current.result.review
	var lines := PackedStringArray([title])
	var changed_photos := PackedStringArray()
	for i in b.predictions.size():
		var old: Dictionary = a.predictions[i]
		var new: Dictionary = b.predictions[i]
		var sample := photo(new.id)
		if old.predicted != new.predicted:
			changed_photos.append(sample.name)
		lines.append(
			(
				"%s · %s → %s  (справочная: %s)"
				% [
					sample.name,
					class_label(old.predicted),
					class_label(new.predicted),
					class_label(new.expected)
				]
			)
		)
	lines.append("Совпадения со справочными метками: %d/3 → %d/3." % [a.correct, b.correct])
	if not show_overview:
		return "\n".join(lines)
	var same_architecture: bool = previous.architecture == current.architecture
	var same_labels: bool = previous.labelKey == current.labelKey
	var comparison_context := ""
	if same_architecture and not same_labels:
		comparison_context = "Метки другие, а снимки и схема те же."
	elif same_labels and not same_architecture:
		comparison_context = "Снимки и метки те же."
	if not comparison_context.is_empty():
		var observation := "На этих снимках ответы сети остались прежними."
		if not changed_photos.is_empty():
			observation = "Для %s сеть теперь отвечает иначе." % ", ".join(changed_photos)
		lines.append("Ника · %s %s" % [comparison_context, observation])
	return "\n".join(lines)


func photo(id: String) -> Dictionary:
	return campaign.catalog.photos[id]


func class_label(id: String) -> String:
	for entry: Dictionary in campaign.catalog.classes:
		if entry.id == id:
			return entry.label
	return ""


func collection_complete() -> bool:
	return found_ids.size() == task_ids.size()


func label_count() -> int:
	var count := 0
	for id: String in campaign.catalog.childIds:
		if campaign.state.labels[id] != null:
			count += 1
	return count


func reset(new_journal_session_id := "") -> void:
	dispatch("RESET")
	view = INTRO
	journal_session_id = new_journal_session_id
	sample_index = 0
	trial_choice = ""
	found_ids.clear()
	measurements.clear()
	camera = []
	_preserve_save = false
	save_progress()


func restore_progress() -> String:
	journal_session_id = ""
	if not FileAccess.file_exists(checkpoint_path):
		return ""
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(checkpoint_path))
	var error := CampaignSession.BAD_SAVE
	if _valid_save(saved):
		error = campaign.restore(saved.campaign)
	if not error.is_empty():
		_preserve_save = true
		save_warning = (
			error
			if error == RESTORE_RESULTS_UNAVAILABLE
			else "Запись смены открыть не удалось. «Новая смена» позволит заменить её."
		)
		return error
	_preserve_save = false
	save_warning = ""
	night_pass.restore(saved.get("nightPass"))
	var saved_session_id: Variant = saved.get("journalSessionId")
	if saved_session_id is String:
		journal_session_id = saved_session_id
	if saved.view != INTRO:
		view = saved.view
		sample_index = int(saved.sample)
		trial_choice = saved.trial
		found_ids = PackedStringArray(saved.found)
		measurements = saved.get("measurements", {})
		camera = saved.get("camera", [])
	return ""


func _valid_save(saved: Variant) -> bool:
	if saved is not Dictionary or saved.get("schema") != 2 or saved.get("found") is not Array:
		return false
	if saved.get("campaign") is not Dictionary or saved.campaign.get("state") is not Dictionary:
		return false
	if saved.get("trial") not in (CampaignSession.CLASSES + [""]):
		return false
	var index: Variant = saved.get("sample")
	if not _valid_sample(index):
		return false
	var seen := {}
	for id: Variant in saved.found:
		if id not in task_ids or seen.has(id):
			return false
		seen[id] = true
	return (
		_valid_measurements(saved.get("measurements", {}), seen)
		and _valid_camera(saved.get("camera", []))
		and _valid_view(saved)
	)


func _valid_measurements(records: Variant, found: Dictionary) -> bool:
	if records is not Dictionary:
		return false
	for id: Variant in records:
		var pair: Variant = records[id]
		if not found.has(id) or pair is not Array or pair.size() != 2:
			return false
		for point: Variant in pair:
			if point is not Array or point.size() != 2:
				return false
			for axis: Variant in point:
				if (
					(axis is not float and axis is not int)
					or not is_finite(axis)
					or axis < 0
					or axis > 1
				):
					return false
	return true


func _valid_sample(index: Variant) -> bool:
	# JSON decodes even whole numbers as floats.
	if index is not int and index is not float:
		return false
	return index >= 0 and index < task_ids.size() and floorf(index) == index


func _valid_camera(position: Variant) -> bool:
	if position is not Array:
		return false
	if position.is_empty():
		return true
	if position.size() != 3:
		return false
	for value: Variant in position:
		if (value is not float and value is not int) or not is_finite(value):
			return false
	return (
		position[0] >= 0
		and position[0] < 360
		and absf(position[1]) <= 90
		and position[2] >= 0.7
		and position[2] <= 80
	)


func _valid_view(saved: Dictionary) -> bool:
	var destination: Variant = saved.get("view")
	var state: Dictionary = saved.campaign.state
	if destination == INTRO:
		return state.get("phase") == INTRO and saved.found.is_empty()
	if destination not in PHASE_FOR_VIEW or state.get("phase") != PHASE_FOR_VIEW[destination]:
		return false
	if destination == "archive" and saved.found.is_empty():
		return false
	if destination not in ["briefing", "map", "archive"] and saved.found.size() != task_ids.size():
		return false
	return _valid_workbench(saved, destination, state)


func _valid_workbench(saved: Dictionary, destination: String, state: Dictionary) -> bool:
	if destination == "repair" and saved.sample >= campaign.catalog.oldIds.size():
		return false
	if destination in ["workbench", "metrics", "metrics-detail"]:
		if (
			saved.sample >= campaign.catalog.reviewIds.size()
			or state.get("correctedReview") == null
		):
			return false
		if (
			destination != "workbench"
			and (
				state.get("current") == null
				or (
					state.get("cnnGuide")
					not in ["observe", "independent", "complete", "independent-observe"]
				)
			)
		):
			return false
	return true


func save_progress() -> void:
	if _preserve_save:
		return
	var temporary := checkpoint_path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		save_warning = "Не удалось записать смену на диск."
		return
	var snapshot := {
		"schema": 2,
		"campaign": campaign.serialize(),
		"view": view,
		"journalSessionId": journal_session_id,
		"sample": sample_index,
		"trial": trial_choice,
		"found": Array(found_ids),
		"measurements": measurements,
		"camera": camera,
		"nightPass": night_pass.snapshot(),
	}
	file.store_string(JSON.stringify(snapshot))
	file.flush()
	var write_error := file.get_error()
	file.close()
	var from := ProjectSettings.globalize_path(temporary)
	var to := ProjectSettings.globalize_path(checkpoint_path)
	if write_error != OK or DirAccess.rename_absolute(from, to) != OK:
		save_warning = "Не удалось записать смену на диск."
		return
	save_warning = ""
