extends RefCounted
## Scientific lesson state. Actions return an empty string on success.
## UI state such as camera position and selected photo belongs to the caller.

const DATASET := "2026-10-08-hubble-15-v4"
const PROTOCOL := "2026-10-08-cnn-constructor-v1"
const TABLE_SHA := "6add4c3a34a758526e2edbededba891b7b37a48981ceeb6bd66a406cb31a4118"
const CLASSES := ["smooth", "spiral", "edge_on"]
const PHASES := ["intro", "tutorial", "labels", "review", "repair", "final"]
const STAGES := [
	"bridge", "intro", "compare", "observe", "independent", "independent-observe", "complete"
]
const REFERENCES := [
	"baseline", "current", "correctedReview", "architectureBaseline", "independentBaseline"
]
const NOT_READY := "Сначала заверши предыдущий шаг."
const BAD_RESULT := "Нет проверенного результата для этих меток и схемы. Проверь комплект игры."
const BAD_SAVE := "Сохранённая смена несовместима с этой версией опыта."
const RESTORE_RESULTS_UNAVAILABLE := "Не удалось прочитать результаты сети. Прогресс сохранён."
const BAD_PACK := "Не удалось открыть согласованный пакет научных данных."

var catalog: Dictionary
var state: Dictionary
var _root := ""
var _cached_arch := ""
var _cached_rows: Dictionary


func _verified_object(path: String, digest: String) -> Dictionary:
	if (
		digest.length() != 64
		or not digest.is_valid_hex_number()
		or not FileAccess.file_exists(path)
	):
		return {}
	var bytes := FileAccess.get_file_as_bytes(path)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	if hash.finish().hex_encode() != digest:
		return {}
	var value: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	return value if value is Dictionary else {}


func load_pack(root := "res://assets/generated") -> String:
	var checksum_file := root.path_join("manifest.sha256")
	if not FileAccess.file_exists(checksum_file):
		return BAD_PACK
	var digest := FileAccess.get_file_as_string(checksum_file).strip_edges()
	var candidate := _verified_object(root.path_join("manifest.json"), digest)
	if not _valid_catalog(candidate):
		return BAD_PACK
	_root = root
	catalog = candidate
	_cached_arch = ""
	_cached_rows = {}
	state = _fresh()
	return ""


func _valid_catalog(data: Dictionary) -> bool:
	if (
		data.get("schemaVersion") != 2
		or data.get("datasetVersion") != DATASET
		or data.get("protocolVersion") != PROTOCOL
		or data.get("sourceTableSha256") != TABLE_SHA
	):
		return false
	for field in [
		"photos", "resultFiles", "initialOldLabels", "filesSha256", "fixedTrainingLabels"
	]:
		if data.get(field) is not Dictionary:
			return false
	var counts := {
		"classes": 3,
		"trainingIds": 9,
		"reviewIds": 3,
		"finalIds": 3,
		"childIds": 4,
		"oldIds": 3,
		"editableIds": 7,
		"architectures": 22
	}
	for field: String in counts:
		if data.get(field) is not Array or data[field].size() != counts[field]:
			return false
	for index in CLASSES.size():
		if data.classes[index] is not Dictionary or data.classes[index].get("id") != CLASSES[index]:
			return false
	return _valid_samples(data) and _valid_shards(data)


func _valid_samples(data: Dictionary) -> bool:
	if data.editableIds != data.childIds + data.oldIds or data.fixedTrainingLabels.size() != 2:
		return false
	var seen := {}
	for id: Variant in data.trainingIds + data.reviewIds + data.finalIds:
		if (
			id is not String
			or seen.has(id)
			or data.photos.get(id) is not Dictionary
			or data.photos[id].get("label") not in CLASSES
		):
			return false
		seen[id] = true
	seen.clear()
	for id: Variant in data.editableIds + data.fixedTrainingLabels.keys():
		if seen.has(id) or id not in data.trainingIds:
			return false
		seen[id] = true
	for id: String in data.fixedTrainingLabels:
		if data.fixedTrainingLabels[id] != data.photos[id].label:
			return false
	for id: String in data.oldIds:
		if data.initialOldLabels.get(id) not in CLASSES:
			return false
	return true


func _valid_shards(data: Dictionary) -> bool:
	var seen := {}
	for arch: Variant in data.architectures:
		if arch is not String or seen.has(arch):
			return false
		var file := "cnn-%s.json" % arch
		if data.resultFiles.get(arch) != file or data.filesSha256.get(file) is not String:
			return false
		seen[arch] = true
	return true


func _fresh() -> Dictionary:
	var labels := {}
	for id: String in catalog.oldIds:
		labels[id] = catalog.initialOldLabels[id]
	for id: String in catalog.childIds:
		labels[id] = null
	return {
		"phase": "intro",
		"resumePhase": "tutorial",
		"labels": labels,
		"architecture": "d1-r",
		"labelKey": null,
		"current": null,
		"baseline": null,
		"correctedReview": null,
		"architectureBaseline": null,
		"independentBaseline": null,
		"repairCheckedLabelKey": null,
		"reviewedOldIds": [],
		"modelSettings": false,
		"cnnGuide": "bridge",
		"finalSeen": false,
	}


func signature(labels: Dictionary) -> String:
	var key := ""
	for id: String in catalog.editableIds:
		var digit := CLASSES.find(labels.get(id))
		if digit < 0:
			return ""
		key += str(digit)
	return key


func _valid_scope(scope: Variant, ids: Array) -> bool:
	if (
		scope is not Dictionary
		or scope.get("total") != ids.size()
		or scope.get("predictions") is not Array
		or scope.predictions.size() != ids.size()
	):
		return false
	var correct := 0
	for i in ids.size():
		var p: Variant = scope.predictions[i]
		if (
			p is not Dictionary
			or p.get("id") != ids[i]
			or p.get("predicted") not in CLASSES
			or p.get("expected") != catalog.photos[ids[i]].label
		):
			return false
		correct += int(p.predicted == p.expected)
	return scope.get("correct") == correct


func _lookup(arch: String, key: String) -> Dictionary:
	if key.length() != 7 or arch not in catalog.architectures:
		return {}
	if _cached_arch != arch:
		var file: String = catalog.resultFiles[arch]
		var rows := _verified_object(_root.path_join(file), catalog.filesSha256[file])
		if rows.size() != 2187:
			return {}
		_cached_arch = arch
		_cached_rows = rows
	var row: Variant = _cached_rows.get(key)
	if row is not Dictionary or row.get("architectureId") != arch or row.get("key") != key:
		return {}
	if (
		row.get("blocks") != int(arch.substr(1, 1))
		or not _valid_scope(row.get("review"), catalog.reviewIds)
		or not _valid_scope(row.get("final"), catalog.finalIds)
	):
		return {}
	return {"architecture": arch, "labelKey": key, "resultKey": key, "result": row}


func dispatch(action: String, payload := {}) -> String:
	if state.is_empty():
		return BAD_PACK
	var error := ""
	match action:
		"SET_LABEL":
			error = _set_label(payload.get("id"), payload.get("label"))
		"SET_ARCHITECTURE":
			error = _select_architecture(payload.get("architecture"))
		"RUN":
			error = _run()
		"GUIDE_OPEN", "GUIDE_ADD_CONVOLUTION", "GUIDE_CONFIRM_COMPARE", "INDEPENDENT_CONFIRM":
			error = _guide(action)
		"START", "HOME", "RESUME", "RESET", "REOPEN_WORKBENCH":
			error = _navigate(action)
		_:
			error = _station(action)
	return error


func _navigate(action: String) -> String:
	match action:
		"START":
			if state.phase != "intro":
				return NOT_READY
			state.phase = "tutorial"
		"HOME":
			if state.phase != "intro":
				state.resumePhase = state.phase
				state.phase = "intro"
		"RESUME":
			if state.phase != "intro":
				return NOT_READY
			state.phase = state.resumePhase
		"RESET":
			state = _fresh()
		"REOPEN_WORKBENCH":
			if state.phase != "final":
				return NOT_READY
			state.phase = "review"
	return ""


func _station(action: String) -> String:
	match action:
		"LABELS":
			if state.phase not in ["tutorial", "labels", "review", "repair", "final"]:
				return NOT_READY
			state.phase = "labels"
			state.modelSettings = false
			if state.cnnGuide != "complete":
				state.merge(
					{
						"architecture": "d1-r",
						"current": null,
						"architectureBaseline": null,
						"cnnGuide": "intro"
					},
					true
				)
		"REPAIR":
			if state.phase not in ["review", "repair", "labels"] or not state.baseline:
				return NOT_READY
			state.phase = "repair"
			state.modelSettings = false
			if state.cnnGuide not in ["independent", "independent-observe", "complete"]:
				state.merge(
					{
						"architecture": "d1-r",
						"current": null,
						"architectureBaseline": null,
						"independentBaseline": null,
						"cnnGuide": "bridge"
					},
					true
				)
		"MODEL_SETTINGS":
			if not _can_edit():
				return NOT_READY
			state.modelSettings = true
		"FINISH":
			if (
				state.phase != "review"
				or state.cnnGuide != "complete"
				or not state.current
				or state.current.labelKey != state.repairCheckedLabelKey
			):
				return NOT_READY
			state.phase = "final"
			state.finalSeen = true
		_:
			return "Неизвестное действие."
	return ""


func _set_label(id: Variant, label: Variant) -> String:
	var allowed: Array = []
	if state.phase == "labels":
		allowed = catalog.childIds
	elif state.phase == "repair":
		allowed = catalog.oldIds
	if id not in allowed or label not in CLASSES:
		return "Выбери метку текущего снимка."
	if state.phase == "repair" and id not in state.reviewedOldIds:
		state.reviewedOldIds.append(id)
	if state.labels[id] == label:
		return ""
	state.labels[id] = label
	var key := signature(state.labels)
	state.merge(
		{
			"labelKey": key if key else null,
			"current": null,
			"repairCheckedLabelKey": null,
			"architectureBaseline": null,
			"independentBaseline": null,
			"correctedReview": null,
			"modelSettings": false
		},
		true
	)
	if state.cnnGuide != "complete":
		state.cnnGuide = "bridge"
	if state.phase == "labels":
		state.reviewedOldIds = []
	return ""


func _can_edit() -> bool:
	return (
		state.phase == "review"
		and state.cnnGuide in ["independent", "complete"]
		and state.repairCheckedLabelKey != null
		and state.repairCheckedLabelKey == signature(state.labels)
	)


func set_layers(depth: int, tail: Array) -> String:
	for item: Variant in tail:
		if item not in ["r", "bn", "d"]:
			return "Неизвестный слой."
	return _select_architecture("d%d-%s" % [depth, "-".join(tail)])


func _select_architecture(arch: Variant) -> String:
	if not _can_edit() or arch not in catalog.architectures:
		return NOT_READY
	if state.architecture != arch:
		if state.current:
			state.architectureBaseline = state.current
		state.architecture = arch
		state.current = null
		state.modelSettings = true
	return ""


func _run() -> String:
	if state.phase not in ["labels", "review", "repair"]:
		return NOT_READY
	if state.phase == "repair" and state.reviewedOldIds.size() != catalog.oldIds.size():
		return "Сначала подтверди метку на каждом старом снимке."
	if (
		state.cnnGuide == "independent"
		and (
			not state.independentBaseline
			or state.current
			or state.architecture == state.independentBaseline.architecture
		)
	):
		return "Сначала измени схему для собственного опыта."
	var key := signature(state.labels)
	if key.is_empty():
		return "Сначала разметь все четыре снимка."
	var result := _lookup(state.architecture, key)
	if result.is_empty():
		return BAD_RESULT
	if state.phase == "repair":
		state.correctedReview = result
		state.repairCheckedLabelKey = key
	if state.cnnGuide == "compare" and state.architecture == "d2-r":
		state.cnnGuide = "observe"
	elif state.cnnGuide == "independent":
		state.cnnGuide = "independent-observe"
	state.phase = "review"
	state.labelKey = key
	state.current = result
	state.modelSettings = false
	if not state.baseline:
		state.baseline = result
	return ""


func _guide(action: String) -> String:
	if (
		state.phase != "review"
		or not state.current
		or state.repairCheckedLabelKey != state.labelKey
	):
		return NOT_READY
	match action:
		"GUIDE_OPEN":
			if state.cnnGuide != "bridge" or state.architecture != "d1-r":
				return NOT_READY
			state.cnnGuide = "intro"
		"GUIDE_ADD_CONVOLUTION":
			if state.cnnGuide != "intro" or state.architecture != "d1-r":
				return NOT_READY
			state.architecture = "d2-r"
			state.architectureBaseline = state.current
			state.current = null
			state.modelSettings = false
			state.cnnGuide = "compare"
		"GUIDE_CONFIRM_COMPARE":
			if state.cnnGuide != "observe" or state.architecture != "d2-r":
				return NOT_READY
			state.architectureBaseline = state.current
			state.independentBaseline = state.current
			state.cnnGuide = "independent"
		"INDEPENDENT_CONFIRM":
			if (
				state.cnnGuide != "independent-observe"
				or not state.independentBaseline
				or state.current.labelKey != state.independentBaseline.labelKey
				or state.current.architecture == state.independentBaseline.architecture
			):
				return NOT_READY
			state.cnnGuide = "complete"
	return ""


func serialize() -> Dictionary:
	if state.is_empty():
		return {}
	var compact := state.duplicate()
	compact.erase("labelKey")
	for field: String in REFERENCES:
		var result: Variant = state[field]
		if result:
			compact[field] = {"architecture": result.architecture, "labelKey": result.labelKey}
	return {
		"schemaVersion": 1,
		"datasetVersion": DATASET,
		"protocolVersion": PROTOCOL,
		"state": compact.duplicate(true)
	}


func restore(saved: Dictionary) -> String:
	if (
		catalog.is_empty()
		or saved.get("schemaVersion") != 1
		or saved.get("datasetVersion") != DATASET
		or saved.get("protocolVersion") != PROTOCOL
		or saved.get("state") is not Dictionary
	):
		return BAD_SAVE
	var input: Dictionary = saved.state.duplicate(true)
	if not _valid_inputs(input) or not _valid_references(input):
		return BAD_SAVE
	var key := signature(input.labels)
	input.labelKey = key if key else null
	var effective: String = input.resumePhase if input.phase == "intro" else input.phase
	if not _valid_progress(input, effective):
		return BAD_SAVE
	if not _restore_results(input):
		return RESTORE_RESULTS_UNAVAILABLE
	input.phase = "intro"
	input.resumePhase = effective
	state = input
	return ""


func _valid_inputs(input: Dictionary) -> bool:
	if (
		input.get("phase") not in PHASES
		or input.get("resumePhase") not in PHASES
		or input.resumePhase == "intro"
		or input.get("architecture") not in catalog.architectures
		or input.get("cnnGuide") not in STAGES
		or input.get("labels") is not Dictionary
		or input.labels.size() != 7
		or input.get("reviewedOldIds") is not Array
		or input.get("modelSettings") is not bool
		or input.get("finalSeen") is not bool
		or not input.has("repairCheckedLabelKey")
	):
		return false
	for id: String in catalog.editableIds:
		if not input.labels.has(id):
			return false
		if (
			input.labels[id] not in CLASSES
			and not (id in catalog.childIds and input.labels[id] == null)
		):
			return false
	var seen := {}
	for id: Variant in input.reviewedOldIds:
		if id not in catalog.oldIds or seen.has(id):
			return false
		seen[id] = true
	return true


func _valid_references(input: Dictionary) -> bool:
	for field: String in REFERENCES:
		if not input.has(field):
			return false
		var ref: Variant = input[field]
		if ref == null:
			continue
		if (
			ref is not Dictionary
			or ref.get("architecture") not in catalog.architectures
			or ref.get("labelKey") is not String
			or ref.labelKey.length() != 7
		):
			return false
		for digit: String in ref.labelKey:
			if digit not in "012":
				return false
	return true


func _restore_results(input: Dictionary) -> bool:
	for field: String in REFERENCES:
		var ref: Variant = input[field]
		if ref == null:
			continue
		var run := _lookup(ref.architecture, ref.labelKey)
		if run.is_empty():
			return false
		input[field] = run
	return true


func _valid_progress(s: Dictionary, phase: String) -> bool:
	var key: Variant = s.labelKey
	if s.current and (s.current.labelKey != key or s.current.architecture != s.architecture):
		return false
	if (
		s.repairCheckedLabelKey != null
		and (s.repairCheckedLabelKey != key or s.reviewedOldIds.size() != 3)
	):
		return false
	if phase in ["review", "repair", "final"] and (not key or not s.baseline):
		return false
	if (
		phase == "final"
		and (
			not s.current
			or not s.finalSeen
			or s.cnnGuide != "complete"
			or s.repairCheckedLabelKey != key
		)
	):
		return false
	for field in ["architectureBaseline", "correctedReview", "independentBaseline"]:
		if s[field] and s[field].labelKey != key:
			return false
	return _valid_stage(s, phase)


func _valid_stage(s: Dictionary, phase: String) -> bool:
	var key: Variant = s.labelKey
	if (
		s.modelSettings
		and (
			phase != "review"
			or s.cnnGuide not in ["independent", "complete"]
			or s.repairCheckedLabelKey != key
		)
	):
		return false
	if s.cnnGuide in ["compare", "observe"]:
		return (
			phase == "review"
			and s.repairCheckedLabelKey == key
			and s.architecture == "d2-r"
			and s.architectureBaseline != null
			and s.architectureBaseline.architecture == "d1-r"
			and (s.current != null) == (s.cnnGuide == "observe")
		)
	if s.cnnGuide in ["independent", "independent-observe"]:
		if (
			phase not in ["review", "repair"]
			or not s.independentBaseline
			or s.independentBaseline.architecture != "d2-r"
			or s.repairCheckedLabelKey != key
		):
			return false
		if s.cnnGuide == "independent-observe":
			return (
				s.current != null and s.current.architecture != s.independentBaseline.architecture
			)
		return s.current == null or s.current.architecture == s.independentBaseline.architecture
	return true
