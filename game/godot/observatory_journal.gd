extends RefCounted
## Records accepted lesson actions and presents the facilitator's local export.

const SessionJournal = preload("res://session_journal.gd")
const CampaignSession = preload("res://campaign_session.gd")
const GAME_VERSION := "godot-desktop.1"
const PHASES := {
	"briefing": "story",
	"archive": "collect",
	"map": "collect",
	"workbench": "model",
	"metrics": "model",
	"metrics-detail": "model",
	"final-metrics": "final",
	"final-metrics-detail": "final",
	"free-sky": "free",
}

var path := SessionJournal.PATH
var export_directory := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
var _session: SessionJournal
var _session_id := ""
var _active := false
var _last_phase := ""


func load_local() -> void:
	_session = SessionJournal.new(path)


func enter(view: String) -> void:
	var phase: String = PHASES.get(view, view)
	if _last_phase != phase and record("phase_entered", {"phase": phase}):
		_last_phase = phase


func record(type: String, detail := {}) -> bool:
	return _active and _session.record(type, detail)


func reset(previous_session_id := "") -> String:
	if _session.has_open_shift(GAME_VERSION, CampaignSession.PROTOCOL, previous_session_id):
		_session.record("session_reset")
	_session_id = _session.start(GAME_VERSION, CampaignSession.PROTOCOL)
	_active = true
	_last_phase = ""
	return _session_id


func perform(
	investigation: RefCounted, action: String, payload: Dictionary, confirm_old: bool
) -> String:
	var previous_label: Variant = investigation.campaign.state.labels.get(payload.get("id"))
	var error: String = investigation.dispatch(action, payload)
	if not error.is_empty():
		if error == CampaignSession.BAD_RESULT:
			record("known_error", {"code": "invalid_response"})
		return error
	var current: Dictionary = investigation.campaign.state
	match action:
		"START", "RESUME":
			investigation.journal_session_id = _begin(
				action == "RESUME", investigation.journal_session_id
			)
		"SET_LABEL":
			var detail := {"imageId": payload.id, "after": payload.label}
			if previous_label != null:
				detail["before"] = previous_label
			record("old_label_confirmed" if confirm_old else "label_set", detail)
		"GUIDE_ADD_CONVOLUTION":
			selected_architecture(current.architecture)
		"RUN":
			record("run_opened", _experiment(current.current, "review"))
			_result(current.current, "review")
		"FINISH":
			record("final_opened")
			_result(current.current, "final")
	return ""


func selected_architecture(architecture: String) -> void:
	record("architecture_selected", {"architecture": architecture})


func explain(open: Callable) -> void:
	record("explanation_opened")
	open.call()


func add_panel(
	body: VBoxContainer, label: Callable, button: Callable, back: Callable, checkpoint: String
) -> void:
	var report := _session.diagnostics()
	(
		body
		. add_child(
			(
				label
				. call(
					(
						"Журнал записывает действия в игре на этом устройстве. Имена и контакты не записываются. "
						+ "Игра не отправляет журнал по сети."
					),
					20
				)
			)
		)
	)
	body.add_child(
		label.call(
			(
				"Хранятся до 20 смен, 2000 событий и 1 МиБ данных. "
				+ "При переполнении старые записи удаляются. Новая смена получает свой журнал, "
				+ "а записи предыдущих остаются, пока позволяет объём."
			),
			18
		)
	)
	body.add_child(
		label.call(
			"Смен в журнале: %d. Пропущено событий: %d." % [report.sessions, report.dropped], 18
		)
	)
	body.add_child(
		label.call(
			(
				"Журнал хранится отдельно от сохранения игры."
				if report.warning.is_empty()
				else report.warning
			),
			18
		)
	)
	var status: Label = label.call("", 18)
	body.add_child(status)
	var export_button: Button = button.call(
		"Выгрузить JSON", _open_export.bind(body, status, checkpoint)
	)
	body.add_child(export_button)
	body.add_child(button.call("Вернуться к проекту", back))
	export_button.grab_focus()


func _begin(resume: bool, expected_session_id: String) -> String:
	if _active:
		return _session_id
	_active = true
	_session_id = _session.restore(GAME_VERSION, CampaignSession.PROTOCOL, expected_session_id)
	if not resume:
		if _session_id == expected_session_id:
			_last_phase = "intro"
		else:
			enter("intro")
	return _session_id


func _experiment(run: Dictionary, scope: String) -> Dictionary:
	return {"experimentKey": run.labelKey, "architecture": run.architecture, "scope": scope}


func _result(run: Dictionary, scope: String) -> void:
	var detail := _experiment(run, scope)
	detail["correct"] = run.result[scope].correct
	detail["total"] = run.result[scope].total
	record("result_opened", detail)


func _open_export(parent: Control, status: Label, checkpoint: String) -> void:
	var dialog := FileDialog.new()
	dialog.name = "JournalExport"
	dialog.title = "Выгрузить журнал смены"
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.ok_button_text = "Сохранить"
	dialog.cancel_button_text = "Отмена"
	dialog.add_filter("*.json", "JSON")
	dialog.current_file = "science-day-journal.json"
	if DirAccess.dir_exists_absolute(export_directory):
		dialog.current_dir = export_directory
	parent.add_child(dialog)
	dialog.canceled.connect(dialog.queue_free)
	dialog.file_selected.connect(_save_export.bind(status, dialog, checkpoint))
	dialog.popup_centered(Vector2i(700, 500))


func _save_export(
	destination: String, status: Label, dialog: FileDialog, checkpoint: String
) -> void:
	var save_path := ProjectSettings.globalize_path(checkpoint).simplify_path()
	if destination.simplify_path() == save_path:
		status.text = "Сохранение смены нельзя заменить журналом. Выбери другой файл."
	elif _session.export_to(destination) == OK:
		status.text = "Журнал сохранён."
	else:
		status.text = "Не удалось сохранить журнал. Выбери другой файл."
	dialog.queue_free()
