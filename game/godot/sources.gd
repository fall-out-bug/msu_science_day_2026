extends HBoxContainer
## Offline reader for the notices and provenance of this desktop build.

const TEXT_FILES := {
	"Обсерватория и портреты Ники": "ART-CREDITS.md",
	"Исходный образ Ники": "NIKA-CREDITS.md",
	"Код игры · MIT": "LICENSE",
	"Материалы проекта · условия": "THIRD_PARTY_NOTICES.md",
	"Данные · CC BY 4.0": "sky/LICENSES/CC-BY-4.0.txt",
	"Данные · CC BY-SA 4.0": "sky/LICENSES/CC-BY-SA-4.0.txt",
	"Данные · Free Art License": "sky/LICENSES/FAL-1.3.txt",
	"Данные · GPL 2.0": "sky/LICENSES/GPL-2.0.txt",
}

var _topics := ItemList.new()
var _reader := RichTextLabel.new()
var _detail := OptionButton.new()
var _component_texts: Dictionary
var _loaders: Array[Callable] = []


func populate(pack_root: String, catalog: Dictionary) -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 18)
	_topics.custom_minimum_size.x = 340
	_topics.add_theme_font_size_override("font_size", 17)
	add_child(_topics)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(page)
	page.add_child(_detail)
	_detail.hide()
	_detail.item_selected.connect(_show_detail)
	_reader.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_reader.add_theme_font_size_override("normal_font_size", 18)
	_reader.focus_mode = Control.FOCUS_ALL
	_reader.selection_enabled = true
	page.add_child(_reader)
	_add_topic("Снимки и опыты", _experiments.bind(catalog))
	_add_topic("Учебные снимки Hubble", _cards.bind(catalog.photos.values()))
	_add_topic("Карта звёздного неба", _map_sources.bind(pack_root))
	_add_topic("Архив галактик и открытия", _atlas.bind(pack_root))
	_add_topic("Лаборатория Ники", _file.bind("res://assets/lab/ART-CREDITS.md"))
	_add_topic("Горный балкон", _file.bind("res://assets/balcony/ART-CREDITS.md"))
	for title: String in TEXT_FILES:
		_add_topic(title, _file.bind(pack_root.path_join(TEXT_FILES[title])))
	_add_topic("Движок Godot · MIT", Engine.get_license_text)
	_add_topic("Авторы компонентов Godot", _components)
	_add_topic("Лицензии компонентов Godot", Engine.get_license_info)
	_topics.item_selected.connect(_show_topic)
	_topics.select(0)
	_show_topic(0)
	_topics.grab_focus()


func _add_topic(title: String, loader: Callable) -> void:
	_topics.add_item(title)
	_loaders.append(loader)


func _show_topic(index: int) -> void:
	var content: Variant = _loaders[index].call()
	_detail.clear()
	_detail.visible = content is Dictionary
	if content is Dictionary:
		_component_texts = content
		var names := _component_texts.keys()
		names.sort()
		for title: String in names:
			_detail.add_item(title)
		if not names.is_empty():
			_detail.select(0)
			_show_detail(0)
	else:
		_reader.text = _topics.get_item_text(index) + "\n\n" + str(content)
		_reader.scroll_to_line(0)


func _show_detail(index: int) -> void:
	var title := _detail.get_item_text(index)
	_reader.text = title + "\n\n" + str(_component_texts[title])
	_reader.scroll_to_line(0)


func _file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "В этой сборке не найден файл " + path.get_file()
	var content := FileAccess.get_file_as_string(path)
	if path.ends_with("THIRD_PARTY_NOTICES.md"):
		return (
			"Справка проекта. Упомянутые в ней пути в ZIP относятся к браузерному выпуску.\n\n"
			+ content
		)
	return content


func _experiments(catalog: Dictionary) -> String:
	return (
		"Снимки взяты из архива Hubble. В игре открываются заранее рассчитанные ответы сети. "
		+ (
			"В наборе %d обучающих, %d проверочных и %d итоговых снимка. "
			% [catalog.trainingIds.size(), catalog.reviewIds.size(), catalog.finalIds.size()]
		)
		+ "Итоговые снимки были известны авторам по прежним опытам.\n\n"
		+ (
			"Таблица экспериментов в репозитории проекта\n%s\n\nSHA-256 таблицы\n%s"
			% [catalog.sourceTable, catalog.sourceTableSha256]
		)
	)


func _cards(cards: Array) -> String:
	var entries := PackedStringArray()
	for card: Dictionary in cards:
		var lines := PackedStringArray([card.get("title", card.get("name", "")), card.credit])
		if card.has("imageSource"):
			lines.append("Источник иллюстрации: " + str(card.imageSource))
		lines.append(str(card.source))
		var license_info: Variant = card.get("license", "")
		if license_info is Dictionary:
			lines.append(str(license_info.get("name", "")))
		elif license_info:
			lines.append(str(license_info))
		entries.append("\n".join(lines))
	return "\n\n".join(entries)


func _atlas(pack_root: String) -> String:
	var sky: Variant = JSON.parse_string(_file(pack_root.path_join("sky/manifest.json")))
	if sky is not Dictionary:
		return "Не удалось прочитать источники атласа."
	return _cards(sky.galaxies + sky.discoveries + sky.allSky.discoveries)


func _map_sources(pack_root: String) -> String:
	var sky: Variant = JSON.parse_string(
		_file(pack_root.path_join("sky/provenance/sky-provenance.json"))
	)
	if sky is not Dictionary:
		return "Не удалось прочитать источники карты."
	var entries := PackedStringArray(
		["Карта NASA SVS / Ernie Wright, каталог HYG 4.1 и созвездия Stellarium."]
	)
	for source: Dictionary in sky.sources + sky.constellations.upstream:
		entries.append("%s\n%s\n%s" % [str(source.file).get_file(), source.license, source.url])
	return "\n\n".join(entries)


func _components() -> Dictionary:
	var entries := {}
	for component: Dictionary in Engine.get_copyright_info():
		var parts := PackedStringArray()
		for part: Dictionary in component.parts:
			parts.append("\n".join(part.copyright))
			parts.append(part.license)
			parts.append("\n".join(part.files))
		entries[component.name] = "\n".join(parts)
	return entries
