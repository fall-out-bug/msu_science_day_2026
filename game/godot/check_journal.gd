extends SceneTree

const SCRIPT := "res://session_journal.gd"
const GAME := "godot-desktop.1"
const PROTOCOL := "2026-10-08-cnn-constructor-v1"

var journal_script: GDScript
var failures := 0
var directory := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_expect(ResourceLoader.exists(SCRIPT), "The desktop journal model exists")
	if failures == 0:
		journal_script = load(SCRIPT) as GDScript
		_expect(journal_script != null and journal_script.can_instantiate(), "Load journal script")
	if failures == 0:
		directory = OS.get_temp_dir().path_join("science-day-journal-" + str(OS.get_process_id()))
		_expect(DirAccess.make_dir_absolute(directory) == OK, "Create isolated test directory")
	if failures == 0:
		_expect(_round_trip(), "Complete persistence and export scenario")
		_expect(_session_cap(), "Complete shift limit scenario")
		_expect(_event_cap(), "Complete event limit scenario")
		_expect(_byte_cap(), "Complete byte limit scenario")
		_expect(_write_failure(), "Complete storage failure and recovery scenario")
		_expect(_invalid_storage(), "Complete invalid storage scenario")
		DirAccess.remove_absolute(directory)
	print("Journal failures: ", failures)
	quit(1 if failures else 0)


func _round_trip() -> bool:
	var path := directory.path_join("round-trip.json")
	var output := directory.path_join("export.json")
	var journal: RefCounted = journal_script.new(path)
	var session: String = journal.start(GAME, PROTOCOL)
	var uuid := RegEx.create_from_string(
		"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"
	)
	_expect(uuid.search(session) != null, "Generate a random shift UUID")
	_expect(
		journal.record("map_target_collected", {"imageId": "child_m85"}), "Record visible action"
	)
	_expect(not journal.record("mousemove"), "Exclude raw pointer events")
	_expect(not journal.record("help_opened", {"name": "participant"}), "Exclude personal fields")
	_expect(not journal.record("help_opened", {"imageId": "/tmp/secret"}), "Exclude file paths")
	_expect(not journal.record("phase_entered", {"phase": "https://example.test/"}), "Exclude URLs")
	_expect(
		not journal.record("architecture_selected", {"architecture": "d1-r-r"}),
		"Reject impossible architecture"
	)
	_expect(not journal.record("label_set", {"label": "unrestricted text"}), "Exclude free text")
	_expect(
		not journal.record("run_opened", {"experimentKey": "2345678"}),
		"Reject invalid experiment key"
	)
	_expect(not journal.record("run_opened", {"correct": 1.1}), "Reject fractional counts")
	_expect(not journal.record("help_opened", {123: true}), "Reject non-string field names")

	var resumed: RefCounted = journal_script.new(path)
	_expect(
		resumed.restore(GAME, PROTOCOL, session) == session,
		"Continue the same shift after reopening"
	)
	_expect(
		resumed.record("label_set", {"imageId": "child_m85", "after": "smooth"}), "Record label"
	)
	_expect(resumed.record("session_reset"), "Record explicit reset")
	var next: String = resumed.start(GAME, PROTOCOL)
	_expect(next != session, "Start a different shift")
	resumed.close()
	_expect(not resumed.record("help_opened"), "Keep a closed shift closed")
	_expect(resumed.export_to(path) != OK, "Keep the export separate from the local journal")
	_expect(resumed.export_to(output) == OK, "Write standalone export")
	var exported: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(output))
	_expect(exported.keys().size() == 4 and exported.schema == 1, "Use the export envelope")
	_expect(exported.exportedAt.ends_with("Z") and exported.dropped == 0, "Include time and losses")
	_expect(exported.sessions.size() == 2, "Include both shifts")
	var first: Dictionary = exported.sessions[0]
	_expect(
		first.closed and first.sessionId == session and first.seq == 4,
		"Keep the closed first shift"
	)
	_expect(
		exported.sessions[1].closed and exported.sessions[1].sessionId == next,
		"Persist explicit closure"
	)
	var seen := {}
	var previous_time := 0
	for index in first.events.size():
		var event: Dictionary = first.events[index]
		_expect(event.size() == 10 and event.schema == 1, "Keep the event envelope")
		_expect(
			uuid.search(event.eventId) != null and not seen.has(event.eventId), "Unique event UUID"
		)
		seen[event.eventId] = true
		_expect(
			event.sessionId == session and event.seq == index + 1, "Keep successive event numbers"
		)
		_expect(event.elapsedMs >= previous_time, "Elapsed event time is nondecreasing")
		previous_time = int(event.elapsedMs)
		_expect(event.channel == "desktop" and event.gameVersion == GAME, "Use desktop metadata")
		_expect(event.protocolVersion == PROTOCOL, "Attach the scientific protocol version")
	_expect(
		first.events[0].type == "session_started" and first.events[2].detail.after == "smooth",
		"Keep accepted actions in order"
	)
	_expect(first.channel == "desktop" and first.startedAt > 0, "Timestamp the shift")
	var reopened: RefCounted = journal_script.new(path)
	_expect(reopened.restore(GAME, PROTOCOL, next) != next, "A closed shift cannot be reopened")
	var mismatch: RefCounted = journal_script.new(path)
	var prior: String = mismatch.diagnostics().sessionId
	_expect(
		mismatch.restore(GAME, "other-protocol", prior) != prior,
		"Start separately after protocol change"
	)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(output)
	return true


func _session_cap() -> bool:
	var path := directory.path_join("session-cap.json")
	var journal: RefCounted = journal_script.new(path)
	var oldest: String = journal.start(GAME, PROTOCOL)
	for index in 20:
		journal.start(GAME, PROTOCOL)
	var export: Dictionary = JSON.parse_string(journal.export_json())
	_expect(export.sessions.size() == 20 and export.dropped == 1, "Cap sessions and count the loss")
	_expect(export.sessions[0].sessionId != oldest, "Discard only the oldest shift")
	DirAccess.remove_absolute(path)
	return true


func _event_cap() -> bool:
	var journal: RefCounted = journal_script.new(directory.path_join("missing/events.json"))
	journal.start(GAME, PROTOCOL)
	for index in 2005:
		journal.record("help_opened")
	var export: Dictionary = JSON.parse_string(journal.export_json())
	var shift: Dictionary = export.sessions[0]
	_expect(
		shift.events.size() == 2000 and export.dropped == 6, "Cap retained events and count losses"
	)
	_expect(shift.incomplete and shift.events[0].seq == 7, "Mark a shift with a missing prefix")
	_expect(
		shift.seq == 2006 and shift.events.back().seq == 2006, "Keep numbering across truncation"
	)
	return true


func _byte_cap() -> bool:
	var path := directory.path_join("byte-cap.json")
	var journal: RefCounted = journal_script.new(path)
	journal.start("a".repeat(64), "b".repeat(64))
	var detail := {
		"phase": "tutorial",
		"imageId": "tutorial_ic2006",
		"before": "smooth",
		"after": "spiral",
		"label": "edge_on",
		"architecture": "d2-r-bn-d",
		"experimentKey": "0120012",
		"scope": "comparison",
		"correct": 2,
		"total": 3,
		"code": "invalid_response",
	}
	for index in 1999:
		journal.record("result_opened", detail)
	var storage := FileAccess.get_file_as_bytes(path)
	var export: Dictionary = JSON.parse_string(journal.export_json())
	var shift: Dictionary = export.sessions[0]
	_expect(
		storage.size() <= 1024 * 1024 and storage.size() > 900000,
		"Cap serialized storage at one MiB"
	)
	_expect(
		shift.incomplete and export.dropped > 0 and shift.events.size() < 2000,
		"Enforce bytes independently of event count"
	)
	_expect(export.dropped + shift.events.size() == 2000, "Count every discarded event")
	DirAccess.remove_absolute(path)
	return true


func _write_failure() -> bool:
	var parent := directory.path_join("absent")
	var path := parent.path_join("journal.json")
	var output := directory.path_join("memory-export.json")
	var journal: RefCounted = journal_script.new(path)
	var session: String = journal.start(GAME, PROTOCOL)
	_expect(
		journal.record("help_opened", {"imageId": "child_m85"}), "Keep accepting events in memory"
	)
	var diagnostic: Dictionary = journal.diagnostics()
	_expect(
		diagnostic.storage == "memory" and not diagnostic.warning.is_empty(), "Explain disk failure"
	)
	_expect(journal.export_to(output) == OK, "Allow export from memory")
	var exported: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(output))
	_expect(exported.sessions[0].events.size() == 2, "Include events since the write failure")
	_expect(journal.export_to(parent.path_join("output.json")) != OK, "Report export write failure")
	_expect(DirAccess.make_dir_absolute(parent) == OK, "Make storage available again")
	_expect(
		journal.record("known_error", {"code": "storage_unavailable"}),
		"Retry saving the full journal"
	)
	_expect(journal.diagnostics().storage == "disk", "Clear memory-only mode on successful write")
	var restarted: RefCounted = journal_script.new(path)
	_expect(
		restarted.restore(GAME, PROTOCOL, session) == session,
		"Persist original shift after storage returns"
	)
	_expect(restarted.diagnostics().warning.is_empty(), "Clear warning after recovery")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(output)
	DirAccess.remove_absolute(parent)
	return true


func _invalid_storage() -> bool:
	var path := directory.path_join("invalid.json")
	var journal: RefCounted = journal_script.new(path)
	journal.start(GAME, PROTOCOL)
	journal.record("help_opened")
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	content.sessions[0].events[1].detail = {"name": "cannot cross the export boundary"}
	var invalid := JSON.stringify(content)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(invalid)
	file.close()
	var reopened: RefCounted = journal_script.new(path)
	reopened.restore(GAME, PROTOCOL, "")
	_expect(
		not reopened.diagnostics().warning.is_empty(), "Report malformed previously stored data"
	)
	_expect(
		FileAccess.get_file_as_string(path) == invalid, "Keep previously stored bytes for recovery"
	)
	_expect(
		not reopened.export_json().contains("cannot cross the export boundary"),
		"Reject arbitrary fields on disk too"
	)
	DirAccess.remove_absolute(path)
	return true


func _expect(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
