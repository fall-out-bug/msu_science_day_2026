extends VBoxContainer

signal listen_requested
signal stop_requested

const SOURCE := "https://doi.org/10.18727/archive/47"
const PAPER := "https://doi.org/10.1093/mnras/stad114"

var listen: Button
var details: Button
var photo_link := LinkButton.new()
var etude := false
var listening := false
var heard := [false, false]
var muted := false
var dialog: AcceptDialog


func setup(host: Control, etude_source: String) -> void:
	add_theme_constant_override("separation", 2)
	listen = host._button("Послушать спектр", _press_listen)
	add_child(listen)
	details = host._button("Как это звучит?", _show_details)
	details.flat = true
	add_child(details)
	photo_link.text = "Исходный снимок Hubble"
	photo_link.uri = etude_source
	photo_link.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(photo_link)
	photo_link.hide()
	dialog = AcceptDialog.new()
	dialog.title = "Как звучит спектр"
	dialog.ok_button_text = "К окуляру"
	dialog.exclusive = true
	dialog.transient = true
	add_child(dialog)
	dialog.visibility_changed.connect(_restore_focus)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 13)
	column.custom_minimum_size.x = 530
	dialog.add_child(column)
	_add_copy(column, host._label("IC 5332 · область H II № 38", 23, Color("#ffd487")))
	var observation := (
		"Спектрограф MUSE на телескопе VLT измерил, как светится газ "
		+ "в одной области звездообразования галактики IC 5332. "
		+ "Для озвучки мы выбрали отдельные линии из архивного каталога PHANGS–MUSE."
	)
	var mapping := (
		"Для опорной ноты мы опустили частоту линии водорода Hα на 40 октав. "
		+ "Остальные ноты подобрали для созвучия и добавили тихий бас. "
		+ "Чем сильнее измеренная линия, тем громче её нота. "
		+ "Разницу громкости уменьшили, чтобы были слышны слабые линии."
	)
	_add_copy(column, host._label(observation, 18))
	_add_copy(column, host._label(mapping, 18))
	_add_copy(column, host._label("Groves и соавт. (2023) · PHANGS–MUSE, VLT/ESO", 16))
	var links := HBoxContainer.new()
	links.add_theme_constant_override("separation", 24)
	column.add_child(links)
	_add_link(links, "Каталог ESO", SOURCE)
	_add_link(links, "Статья о данных", PAPER)


func _add_copy(column: VBoxContainer, label: Label) -> void:
	label.custom_minimum_size.x = column.custom_minimum_size.x
	label.size.x = column.custom_minimum_size.x
	column.add_child(label)


func _add_link(row: HBoxContainer, words: String, uri: String) -> void:
	var link := LinkButton.new()
	link.text = words
	link.uri = uri
	row.add_child(link)


func _press_listen() -> void:
	if listening:
		stop_requested.emit()
	else:
		listen_requested.emit()


func select_etude(active: bool) -> void:
	etude = active
	details.visible = not active
	photo_link.visible = active
	_update_text()


func playback_started() -> void:
	listening = true
	heard[int(etude)] = true
	_update_text()


func playback_finished() -> void:
	listening = false
	_update_text()


func set_muted(value: bool) -> void:
	muted = value
	_update_text()


func _update_text() -> void:
	if listening:
		listen.text = "Остановить"
	elif muted:
		listen.text = "Включить и слушать"
	elif heard[int(etude)]:
		listen.text = "Послушать ещё раз"
	else:
		listen.text = "Послушать этюд" if etude else "Послушать спектр"


func _show_details() -> void:
	dialog.popup_centered(Vector2i(620, 410))
	dialog.get_ok_button().grab_focus()


func _restore_focus() -> void:
	if not dialog.visible and details.is_visible_in_tree():
		details.grab_focus()
