extends SceneTree

const SCRIPT := "res://campaign_session.gd"
const Investigation = preload("res://investigation.gd")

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
		_bridge_briefing()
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
	_guided_run(false)
	action("GUIDE_CONFIRM_COMPARE")
	action("RUN", {}, false)
	expect(session.set_layers(1, ["d", "bn", "r"]).is_empty(), "Manual rearrangement")
	action("RUN")
	action("FINISH", {}, false)
	var saved := JSON.parse_string(JSON.stringify(session.serialize())) as Dictionary
	_restore_saved_result(saved)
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


func _restore_saved_result(saved: Dictionary) -> void:
	var directory := OS.get_temp_dir().path_join("science-day-restore-" + str(OS.get_process_id()))
	expect(DirAccess.make_dir_recursive_absolute(directory.path_join("sky")) == OK, "Test pack")
	var shard: String = session.catalog.resultFiles[saved.state.current.architecture]
	var files := [
		"manifest.json",
		"manifest.sha256",
		"sky/manifest.json",
		"sky/manifest.sha256",
		session.catalog.resultFiles["d1-r"],
		session.catalog.resultFiles["d2-r"],
		shard,
	]
	for name: String in files:
		expect(
			DirAccess.copy_absolute(pack.path_join(name), directory.path_join(name)) == OK,
			"Copy " + name
		)
	var progress := Investigation.new()
	progress.pack_root = directory
	progress.checkpoint_path = directory.path_join("campaign.json")
	expect(progress.load_catalog().is_empty(), "Load temporary pack")
	expect(progress.campaign.restore(saved).is_empty(), "Restore initial workbench")
	expect(progress.dispatch("RESUME").is_empty(), "Resume initial workbench")
	progress.view = "workbench"
	progress.sample_index = 2
	progress.found_ids = progress.task_ids.duplicate()
	progress.save_progress()
	var before := FileAccess.get_file_as_bytes(progress.checkpoint_path)
	var prediction: Dictionary = progress.campaign.state.current.duplicate(true)
	var labels: Dictionary = progress.campaign.state.labels.duplicate(true)

	var restored := Investigation.new()
	restored.pack_root = directory
	restored.checkpoint_path = progress.checkpoint_path
	var result_path := directory.path_join(shard)
	expect(DirAccess.remove_absolute(result_path) == OK, "Remove saved architecture result")
	expect(restored.load_catalog().is_empty(), "Catalog still opens without result")
	var malformed := saved.duplicate(true)
	malformed.state.current.labelKey = "2222222"
	expect(
		restored.campaign.restore(malformed) == session.BAD_SAVE,
		"Reject a stale saved result reference even while its table is missing"
	)
	expect(
		restored.restore_progress() == Investigation.RESTORE_RESULTS_UNAVAILABLE,
		"Missing saved result is a retryable resource error"
	)
	restored.save_progress()
	expect(FileAccess.get_file_as_bytes(progress.checkpoint_path) == before, "Keep saved bytes")
	expect(
		restored.view == "intro" and restored.campaign.state.current == null,
		"Keep old results off screen"
	)

	var corrupted := FileAccess.open(result_path, FileAccess.WRITE)
	corrupted.store_string("{}")
	corrupted.close()
	expect(restored.load_catalog().is_empty(), "Catalog still opens with corrupt result")
	expect(
		restored.restore_progress() == Investigation.RESTORE_RESULTS_UNAVAILABLE,
		"Corrupt saved result is the same retryable resource error"
	)

	expect(
		DirAccess.copy_absolute(pack.path_join(shard), result_path) == OK,
		"Return the verified result file"
	)
	expect(restored.load_catalog().is_empty(), "Reload the pack")
	expect(restored.restore_progress().is_empty(), "Retry restores the saved investigation")
	expect(
		restored.view == "workbench" and restored.sample_index == 2, "Restore workbench and photo"
	)
	expect(restored.campaign.state.architecture == saved.state.architecture, "Restore exact schema")
	expect(restored.campaign.state.current == prediction, "Restore exact verified prediction")
	expect(restored.campaign.state.labels == labels, "Restore the original seven labels")
	expect(
		FileAccess.get_file_as_bytes(progress.checkpoint_path) == before, "Retry keeps saved bytes"
	)
	expect(restored.dispatch("RESUME").is_empty(), "Use the restored lesson")
	restored.sample_index = 1
	restored.save_progress()
	expect(FileAccess.get_file_as_bytes(progress.checkpoint_path) != before, "Save after recovery")

	var bad_path := directory.path_join("bad-campaign.json")
	var bad_file := FileAccess.open(bad_path, FileAccess.WRITE)
	bad_file.store_string('{"schema":999}')
	bad_file.close()
	restored.checkpoint_path = bad_path
	expect(restored.load_catalog().is_empty(), "Load pack before opening incompatible save")
	expect(restored.restore_progress() == session.BAD_SAVE, "Incompatible save is not retryable")
	expect(restored.save_warning.contains("Новая смена"), "Incompatible save explains restart")
	restored.save_progress()
	expect(FileAccess.get_file_as_string(bad_path) == '{"schema":999}', "Keep incompatible save")

	for name: String in files + ["campaign.json", "bad-campaign.json", "sky"]:
		DirAccess.remove_absolute(directory.path_join(name))
	DirAccess.remove_absolute(directory)


func _bridge_briefing() -> void:
	var improved := Investigation.bridge_briefing(0, 2, 3)
	var unchanged := Investigation.bridge_briefing(1, 1, 3)
	var worsened := Investigation.bridge_briefing(2, 1, 3)
	expect(improved.contains("больше") and improved.contains("с 0 до 2 из 3"), "Rising score")
	expect(unchanged.contains("осталось прежним") and unchanged.contains("1 из 3"), "Same score")
	expect(worsened.contains("меньше") and worsened.contains("с 2 до 1 из 3"), "Falling score")


func _guided_run(expect_changed: bool) -> void:
	var lesson := Investigation.new()
	lesson.campaign = session
	expect(lesson.guide_briefing().contains("изменятся ли ответы"), "Leave the outcome open")
	var before: Array = session.state.correctedReview.result.review.predictions
	action("RUN")
	var after: Array = session.state.current.result.review.predictions
	var changed := false
	for i in before.size():
		changed = changed or before[i].predicted != after[i].predicted
	expect(changed == expect_changed, "Check the actual classes in the comparison")
	var prompt := lesson.guide_briefing()
	expect(
		(
			prompt.contains("Сравни")
			and prompt.contains("прежними")
			and prompt.contains("справочными")
		),
		"Invite comparison with earlier predictions and reference labels"
	)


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
	_guided_run(true)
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
