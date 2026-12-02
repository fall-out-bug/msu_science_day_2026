extends SceneTree

const SCRIPT := "res://campaign_session.gd"

var pack := "res://assets/generated"
var failures := 0
var session: RefCounted


func _initialize() -> void:
	call_deferred("_test")


func expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func action(name: String, payload := {}, allowed := true) -> void:
	var before: Dictionary = session.serialize()
	var result: String = session.dispatch(name, payload)
	expect(result.is_empty() == allowed, "%s: %s" % [name, result])
	if not allowed:
		expect(before == session.serialize(), "Rejected action changed state: " + name)


func _test() -> void:
	if not ResourceLoader.exists(SCRIPT):
		printerr("FAIL: complete campaign session unavailable")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pack="):
			pack = arg.trim_prefix("--pack=")
	session = load(SCRIPT).new()
	var pack_error: String = session.load_pack(pack)
	expect(pack_error.is_empty(), pack_error)
	if failures == 0:
		_route()
		_zero_score_route()
		_corrupt_pack()
	print("Campaign failures: ", failures)
	quit(1 if failures else 0)


func _route() -> void:
	action("FINISH", {}, false)
	action("START")
	action("LABELS")
	action("RUN", {}, false)
	for id: String in session.catalog.childIds:
		action("SET_LABEL", {"id": id, "label": session.catalog.photos[id].label})
	action("RUN")
	expect(session.state.current.labelKey == "0121100", "Actual learner labels form baseline")
	action("GUIDE_OPEN", {}, false)
	action("REPAIR")
	for i in session.catalog.oldIds.size():
		action("RUN", {}, false)
		var id: String = session.catalog.oldIds[i]
		action("SET_LABEL", {"id": id, "label": session.catalog.initialOldLabels[id]})
	action("RUN")
	action("FINISH", {}, false)
	action("GUIDE_OPEN")
	action("GUIDE_ADD_CONVOLUTION")
	expect(session.state.current == null, "Old prediction distinguished from current")
	action("RUN")
	action("GUIDE_CONFIRM_COMPARE")
	action("RUN", {}, false)
	expect(session.set_layers(1, ["d", "bn", "r"]).is_empty(), "Manual rearrangement")
	action("RUN")
	action("FINISH", {}, false)
	var saved := JSON.parse_string(JSON.stringify(session.serialize())) as Dictionary
	var before_restore: Dictionary = session.serialize()
	var bad := saved.duplicate(true)
	bad.state.current.labelKey = "2222222"
	expect(not session.restore(bad).is_empty(), "Reject stale saved run")
	expect(session.serialize() == before_restore, "Restore failure must preserve state")
	expect(session.restore(saved).is_empty(), "Restore after independent check")
	action("RESUME")
	action("INDEPENDENT_CONFIRM")
	for arch: String in session.catalog.architectures:
		var pieces := arch.split("-")
		var depth := int(pieces[0].substr(1))
		expect(session.set_layers(depth, Array(pieces.slice(1))).is_empty(), "Build " + arch)
		action("RUN")
		expect(session.state.current.result.architectureId == arch, "Exact result: " + arch)
		expect(session.state.current.result.final.predictions.size() == 3, "Final data: " + arch)
	expect(not session.set_layers(1, ["bn", "bn"]).is_empty(), "Reject unsupported layers")
	action("FINISH")
	expect(session.state.phase == "final", "Finish after independent comparison")


func _zero_score_route() -> void:
	# Observed in the pinned NumPy table: this label key scores 0/3 on both splits.
	var key := "0202212"
	action("RESET")
	action("START")
	action("LABELS")
	for i in session.catalog.childIds.size():
		var id: String = session.catalog.childIds[i]
		var label: String = session.CLASSES[int(key[i])]
		action("SET_LABEL", {"id": id, "label": label})
	action("RUN")
	expect(session.state.current.labelKey == "0202100", "Four genuinely editable child labels")
	action("REPAIR")
	for i in session.catalog.oldIds.size():
		var id: String = session.catalog.oldIds[i]
		var label: String = session.CLASSES[int(key[i + 4])]
		action("SET_LABEL", {"id": id, "label": label})
	action("RUN")
	expect(session.state.current.labelKey == key, "All seven labels select the experiment")
	expect(session.state.current.result.review.correct == 0, "Pinned review score")
	action("GUIDE_OPEN")
	action("GUIDE_ADD_CONVOLUTION")
	action("RUN")
	action("GUIDE_CONFIRM_COMPARE")
	expect(session.set_layers(1, ["r"]).is_empty(), "Change convolution count")
	action("RUN")
	action("INDEPENDENT_CONFIRM")
	action("HOME")
	action("RESUME")
	action("FINISH")
	var final: Dictionary = session.state.current.result.final
	expect(final.correct == 0 and final.total == 3, "Finish with 0/3")
	var predicted := []
	for row: Dictionary in final.predictions:
		predicted.append(row.predicted)
	expect(predicted == ["spiral", "edge_on", "smooth"], "Pinned final predictions")


func _corrupt_pack() -> void:
	var directory := OS.get_temp_dir().path_join("science-day-campaign-" + str(OS.get_process_id()))
	expect(DirAccess.make_dir_absolute(directory) == OK, "Temporary test directory")
	for filename in ["manifest.json", "manifest.sha256"]:
		expect(
			DirAccess.copy_absolute(pack.path_join(filename), directory.path_join(filename)) == OK,
			"Copy " + filename
		)
	var other: RefCounted = load(SCRIPT).new()
	expect(other.load_pack(directory).is_empty(), "Shards load on demand")
	other.dispatch("START")
	other.dispatch("LABELS")
	for id: String in other.catalog.childIds:
		other.dispatch("SET_LABEL", {"id": id, "label": other.catalog.photos[id].label})
	expect(not other.dispatch("RUN").is_empty(), "Missing shard rejected")
	var shard: String = other.catalog.resultFiles["d1-r"]
	var file := FileAccess.open(directory.path_join(shard), FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	expect(not other.dispatch("RUN").is_empty(), "Digest mismatch rejected")
	expect(other.state.current == null, "No prediction on missing or corrupt table")
	for filename: String in [shard, "manifest.json", "manifest.sha256"]:
		DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
