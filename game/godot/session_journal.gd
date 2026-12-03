extends RefCounted
## An offline record for the facilitator, independent of the playable save.

const PATH := "user://session-journal.json"
const CHANNEL := "desktop"
const MAX_SESSIONS := 20
const MAX_EVENTS := 2000
const MAX_BYTES := 1024 * 1024
const MAX_SEQUENCE := 2000000
const DAY_MS := 86400000
const MAX_JSON_INTEGER := 9007199254740991
const TYPES := [
	"session_started",
	"phase_entered",
	"map_target_collected",
	"label_set",
	"old_label_confirmed",
	"help_opened",
	"explanation_opened",
	"architecture_selected",
	"run_opened",
	"result_opened",
	"final_opened",
	"session_reset",
	"known_error",
]
const ENUM_FIELDS := {
	"phase":
	[
		"intro",
		"story",
		"collect",
		"tutorial",
		"labels",
		"review",
		"repair",
		"model",
		"final",
		"free"
	],
	"imageId":
	[
		"tutorial_ic2006",
		"child_m85",
		"child_ic5332",
		"child_ngc5023",
		"old_ngc3610",
		"old_ngc7090",
		"fixed_ngc3318",
		"fixed_ngc691",
		"fixed_ic755",
		"review_m49",
		"review_ngc3982",
		"review_ngc4762",
		"final_ngc2768",
		"final_ngc6814",
		"final_ngc5775",
	],
	"label": ["smooth", "spiral", "edge_on"],
	"scope": ["review", "final", "comparison"],
	"code":
	["network_error", "timeout", "storage_unavailable", "queue_overflow", "invalid_response"],
}

var _path: String
var _data := {"schema": 2, "sessions": [], "dropped": 0}
var _storage := "disk"
var _warning := ""
var _protected := false
var _crypto := Crypto.new()
var _id_pattern := RegEx.create_from_string(
	"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\\z"
)
var _version_pattern := RegEx.create_from_string("^[A-Za-z0-9._-]{1,64}\\z")
var _experiment_pattern := RegEx.create_from_string("^[0-2]{7}\\z")


func _init(path := PATH) -> void:
	_path = ProjectSettings.globalize_path(path).simplify_path()
	_load()


func start(game_version: String, protocol_version: String) -> String:
	if not _version_valid(game_version) or not _version_valid(protocol_version):
		return ""
	var last := _latest()
	if not last.is_empty():
		last.closed = true
	var shift := {
		"sessionId": _uuid(),
		"seq": 0,
		"startedAt": _now_ms(),
		"closed": false,
		"gameVersion": game_version,
		"protocolVersion": protocol_version,
		"channel": CHANNEL,
		"events": [],
	}
	_data.sessions.append(shift)
	record("session_started")
	return shift.sessionId


func restore(game_version: String, protocol_version: String, session_id: String) -> String:
	if has_open_shift(game_version, protocol_version, session_id):
		return session_id
	return start(game_version, protocol_version)


func has_open_shift(game_version: String, protocol_version: String, session_id: String) -> bool:
	var shift := _latest()
	return (
		not shift.is_empty()
		and not shift.closed
		and shift.sessionId == session_id
		and shift.gameVersion == game_version
		and shift.protocolVersion == protocol_version
	)


func record(type: String, detail := {}) -> bool:
	var shift := _latest()
	if type not in TYPES or not _detail_valid(detail) or shift.is_empty() or shift.closed:
		return false
	if shift.seq >= MAX_SEQUENCE:
		shift.incomplete = true
		_data.dropped += 1
		_persist()
		return false
	var elapsed_ms := clampi(_now_ms() - int(shift.startedAt), 0, DAY_MS)
	if not shift.events.is_empty():
		elapsed_ms = maxi(elapsed_ms, int(shift.events.back().elapsedMs))
	shift.seq = int(shift.seq) + 1
	(
		shift
		. events
		. append(
			{
				"schema": 1,
				"eventId": _uuid(),
				"sessionId": shift.sessionId,
				"seq": shift.seq,
				"elapsedMs": elapsed_ms,
				"gameVersion": shift.gameVersion,
				"protocolVersion": shift.protocolVersion,
				"channel": CHANNEL,
				"type": type,
				"detail": detail.duplicate(),
			}
		)
	)
	_persist()
	return true


func close() -> void:
	var shift := _latest()
	if not shift.is_empty() and not shift.closed:
		shift.closed = true
		_persist()


func export_json() -> String:
	return (
		JSON
		. stringify(
			{
				"schema": 1,
				"exportedAt": Time.get_datetime_string_from_system(true) + "Z",
				"sessions": _data.sessions,
				"dropped": _data.dropped,
			},
			"\t"
		)
	)


func export_to(path: String) -> Error:
	var destination := ProjectSettings.globalize_path(path).simplify_path()
	if destination == _path:
		return ERR_INVALID_PARAMETER
	return _write_atomic(destination, export_json())


func diagnostics() -> Dictionary:
	var shift := _latest()
	return {
		"sessionId": "" if shift.is_empty() or shift.closed else shift.sessionId,
		"sessions": _data.sessions.size(),
		"dropped": _data.dropped,
		"storage": _storage,
		"warning": _warning,
	}


func _latest() -> Dictionary:
	return {} if _data.sessions.is_empty() else _data.sessions.back()


func _now_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000)


func _uuid() -> String:
	var bytes := _crypto.generate_random_bytes(16)
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var hex := bytes.hex_encode()
	return (
		"%s-%s-%s-%s-%s"
		% [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20)]
	)


func _load() -> void:
	if not FileAccess.file_exists(_path):
		return
	var file := FileAccess.open(_path, FileAccess.READ)
	if file != null and file.get_length() <= MAX_BYTES:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if _journal_valid(parsed):
			_data = parsed
			return
	_protected = true
	_storage = "memory"
	_warning = "Предыдущий журнал недоступен. Новые события доступны до закрытия игры."


func _persist() -> void:
	var serialized := _prune()
	if _protected:
		return
	if _write_atomic(_path, serialized) == OK:
		_storage = "disk"
		_warning = ""
	else:
		_storage = "memory"
		_warning = "Журнал доступен только до закрытия игры. Его можно выгрузить."


func _prune() -> String:
	while _data.sessions.size() > MAX_SESSIONS:
		var oldest: Dictionary = _data.sessions.pop_front()
		_data.dropped += oldest.events.size()
	var remaining := 0
	for shift: Dictionary in _data.sessions:
		remaining += shift.events.size()
	while remaining > MAX_EVENTS:
		_discard_oldest_event()
		remaining -= 1
	var serialized := JSON.stringify(_data, "", false)
	# All journal fields are ASCII, so length is also the number of stored bytes.
	while serialized.length() > MAX_BYTES and remaining > 0:
		_discard_oldest_event()
		remaining -= 1
		serialized = JSON.stringify(_data, "", false)
	return serialized


func _discard_oldest_event() -> void:
	for shift: Dictionary in _data.sessions:
		if not shift.events.is_empty():
			shift.events.pop_front()
			shift.incomplete = true
			_data.dropped += 1
			return


func _write_atomic(path: String, content: String) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var temporary := path + "." + _uuid() + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(content)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error


func _version_valid(value: Variant) -> bool:
	return value is String and _version_pattern.search(value) != null


func _id_valid(value: Variant) -> bool:
	return value is String and _id_pattern.search(value) != null


func _whole_between(value: Variant, lower: int, upper: int) -> bool:
	return (
		(value is int or value is float)
		and value >= lower
		and value <= upper
		and floor(value) == value
	)


func _architecture_valid(value: Variant) -> bool:
	if value is not String:
		return false
	var layers: PackedStringArray = value.split("-")
	if layers.size() < 2 or layers.size() > 4 or layers[0] not in ["d1", "d2"]:
		return false
	var tail := Array(layers.slice(1))
	return (
		tail.has("r")
		and tail.all(
			func(layer: String) -> bool: return layer in ["r", "bn", "d"] and tail.count(layer) == 1
		)
	)


func _detail_valid(detail: Variant) -> bool:
	if detail is not Dictionary:
		return false
	for key: Variant in detail:
		if key is not String or not _detail_field_valid(key, detail[key]):
			return false
	return true


func _detail_field_valid(key: String, value: Variant) -> bool:
	match key:
		"architecture":
			return _architecture_valid(value)
		"experimentKey":
			return value is String and _experiment_pattern.search(value) != null
		"correct", "total":
			return _whole_between(value, 0, 99)
		"before", "after":
			key = "label"
	return value is String and value in ENUM_FIELDS.get(key, [])


func _journal_valid(raw: Variant) -> bool:
	if (
		raw is not Dictionary
		or raw.size() != 3
		or raw.get("schema") != 2
		or raw.get("sessions") is not Array
		or raw.sessions.size() > MAX_SESSIONS
		or not _whole_between(raw.get("dropped"), 0, MAX_JSON_INTEGER)
	):
		return false
	var sessions := {}
	var events := {}
	for index in raw.sessions.size():
		var shift: Variant = raw.sessions[index]
		if not _session_valid(shift) or sessions.has(shift.sessionId):
			return false
		if not shift.closed and index != raw.sessions.size() - 1:
			return false
		sessions[shift.sessionId] = true
		if not _events_valid(shift, events):
			return false
	return events.size() <= MAX_EVENTS


func _session_valid(shift: Variant) -> bool:
	return (
		shift is Dictionary
		and shift.size() == (9 if shift.has("incomplete") else 8)
		and shift.get("incomplete", false) is bool
		and _id_valid(shift.get("sessionId"))
		and _whole_between(shift.get("seq"), 1, MAX_SEQUENCE)
		and _whole_between(shift.get("startedAt"), 0, MAX_JSON_INTEGER)
		and shift.get("closed") is bool
		and _version_valid(shift.get("gameVersion"))
		and _version_valid(shift.get("protocolVersion"))
		and shift.get("channel") == CHANNEL
		and shift.get("events") is Array
	)


func _events_valid(shift: Dictionary, seen: Dictionary) -> bool:
	var skipped := int(shift.seq) - int(shift.events.size())
	if skipped < 0 or (skipped > 0 and not shift.get("incomplete", false)):
		return false
	var expected := skipped + 1
	var elapsed_ms := 0
	for event: Variant in shift.events:
		if not _event_valid(event, shift) or seen.has(event.eventId):
			return false
		if event.seq != expected or event.elapsedMs < elapsed_ms:
			return false
		seen[event.eventId] = true
		expected += 1
		elapsed_ms = int(event.elapsedMs)
	return true


func _event_valid(event: Variant, shift: Dictionary) -> bool:
	return (
		event is Dictionary
		and event.size() == 10
		and event.get("schema") == 1
		and _id_valid(event.get("eventId"))
		and event.get("sessionId") == shift.sessionId
		and _whole_between(event.get("seq"), 1, MAX_SEQUENCE)
		and _whole_between(event.get("elapsedMs"), 0, DAY_MS)
		and event.get("gameVersion") == shift.gameVersion
		and event.get("protocolVersion") == shift.protocolVersion
		and event.get("channel") == CHANNEL
		and event.get("type") in TYPES
		and _detail_valid(event.get("detail"))
	)
