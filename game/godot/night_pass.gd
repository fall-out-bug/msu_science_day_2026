extends RefCounted
## One revolution of the local camera's calibration wheel, shared by both releases.

const PERIOD := 10.0
const OPEN_AT := 0.4
const FIELDS := ["Волосы Вероники", "Гончие Псы"]

var field := 0
var fraction := 0.0
var running := false
var records := [{}, {}]

var result: String:
	get:
		return records[field].get("result", "")


func arm() -> void:
	fraction = 0.0
	running = true


func advance(delta: float) -> void:
	if running:
		fraction = fposmod(fraction + delta / PERIOD, 1.0)


func next_mark() -> void:
	fraction = OPEN_AT if fraction < OPEN_AT else 0.0


func expose(outdoors: bool) -> void:
	running = false
	var light := fraction >= OPEN_AT
	var entry: Dictionary = records[field]
	entry.result = "light" if light else "dark"
	entry.seen = int(entry.get("seen", 0)) | (1 << (int(light) * 2 + int(outdoors)))


func phase() -> String:
	if running:
		return "indexed" if fraction >= OPEN_AT else "armed"
	return "idle" if result.is_empty() else "exposed"


func select(index: int) -> void:
	if field != index:
		field = index
		running = false
		fraction = OPEN_AT if result == "light" else 0.0


func identify(card: Dictionary) -> bool:
	if result != "light" or card.is_empty():
		return false
	records[field].galaxy = card.id
	records[field].name = card.name
	return true


func snapshot() -> Dictionary:
	return {"field": field, "fraction": fraction, "running": running, "records": records}


func restore(data: Variant) -> void:
	if not data is Dictionary or not data.get("records") is Array or data.records.size() != 2:
		return
	var index: Variant = data.get("field")
	if not (index is float or index is int) or (index != 0 and index != 1):
		return
	if not data.get("running") is bool:
		return
	var position: Variant = data.get("fraction")
	if (
		not (position is float or position is int)
		or not is_finite(position)
		or position < 0
		or position >= 1
	):
		return
	for entry: Variant in data.records:
		if not _valid_record(entry):
			return
	field = int(data.field)
	fraction = position
	running = data.running
	records = data.records


func _valid_record(entry: Variant) -> bool:
	if not entry is Dictionary or entry.get("result", "") not in ["", "dark", "light"]:
		return false
	var seen: Variant = entry.get("seen", 0)
	return (
		(seen is float or seen is int)
		and seen == int(seen)
		and seen >= 0
		and seen <= 15
		and entry.get("name", "") is String
		and entry.get("galaxy", "") is String
		and entry.has("galaxy") == entry.has("name")
	)
