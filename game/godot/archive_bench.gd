extends RefCounted

const ArchivePlate = preload("res://archive_plate.gd")


static func show_photo(host: Control, id: String, photo: Dictionary) -> void:
	var tabs: HBoxContainer = host._row(host.body)
	for collected in host.investigation.found_ids:
		var tab: Button = host._button(
			host.investigation.photo(collected).name, host._open_archive_photo.bind(collected)
		)
		tab.disabled = collected == id
		tabs.add_child(tab)
	var bench: HBoxContainer = host._row(host.body, 20)
	var plate := ArchivePlate.new()
	plate.name = "ArchivePlate"
	plate.setup(host._asset(photo.file), host.investigation.measurements.get(id, []))
	bench.add_child(plate)
	var controls := VBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 13)
	bench.add_child(controls)
	controls.add_child(host._label("Сравни центр и край", 24, host.GOLD))
	controls.add_child(
		host._label("Щёлкни в двух местах снимка. С клавиатуры — стрелки и Enter.", 18)
	)
	var reading: Label = host._label(plate.readout(), 21, host.TEAL)
	controls.add_child(reading)
	var scale_note := (
		"Яркость пикселя — среднее трёх каналов RGB от 0 до 255. "
		+ "Это шкала обработанного изображения на экране."
	)
	controls.add_child(host._label(scale_note, 16, host.MUTED))
	controls.add_child(host._button("Выбрать новые точки", plate.retry))
	plate.message.connect(func(words: String) -> void: reading.text = words)
	plate.measured.connect(
		func(pair: Array) -> void:
			host.investigation.measurements[id] = pair
			host._checkpoint()
	)
	host.body.add_child(host._label(photo.credit + " · " + photo.license, 15, host.MUTED))
	var source := LinkButton.new()
	source.text = "Оригинал снимка · ESA/Hubble"
	source.uri = photo.source
	host.body.add_child(source)
	host.body.add_child(host._button("К работе смены", host._return_from_archive))
	plate.grab_focus()
