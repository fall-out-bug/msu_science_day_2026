extends Control

signal closed
signal sound_requested
signal tuned(strengths: PackedFloat32Array, pans: PackedFloat32Array, found_mask: int)

const SkyMap = preload("res://sky_map.gd")
const Dial = preload("res://receiver_dial.gd")
const TARGETS := ["child_ngc5023", "child_m85", "archive_m81"]
const VOICES := ["Нижний голос", "Звонкий ответ", "Верхний голос"]
const WORDS := [
	"Я протянула этот низкий звук от края до края, как светлую полоску диска.",
	"Слышишь короткие переливы? Этим голосом я отвечаю долгой ноте.",
	"Здесь лёгкие верхние ноты. Мне нравится, как они ложатся поверх остальных."
]
const FIELD := Rect2(42, 94, 846, 510)
const GOLD := Color("#ffd594")
const INK := Color("#e6eced")
const TEAL := Color("#99d3cb")
const MUTED := Color("#adc1c9")


class ReceiverAtlas:
	extends SkyMap.Atlas

	func aim() -> Vector2:
		return size * 0.5


var dial := Dial.new()
var records: Array[Dictionary] = []
var return_button: Button
var sound: Button
var photo: TextureRect
var photo_title: Label
var voice: Label
var speech: Label
var caption: Label
var original: LinkButton
var reception: Label
var complete := false
var reveal: Tween


func setup(host: Control, muted: bool) -> void:
	var background := ColorRect.new()
	background.color = Color("#07121c")
	host._fixed(self, background, Rect2(0, 0, 1280, 720))
	host._fixed(self, host._label("Ночной приёмник", 30, INK), Rect2(42, 19, 650, 46))
	sound = host._button("", sound_requested.emit)
	host._fixed(self, sound, Rect2(900, 20, 150, 44))
	set_muted(muted)
	return_button = host._button("В комнату", closed.emit)
	host._fixed(self, return_button, Rect2(1062, 20, 176, 44))

	var path := host.investigation.pack_root as String
	var sky: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(path.path_join("sky/manifest.json"))
	)
	var atlas := ReceiverAtlas.new()
	atlas.texture = load(SkyMap.ASSETS + sky.texture.file)
	atlas.stars = sky.stars
	atlas.ra = 175.0
	atlas.dec = 43.0
	atlas.zoom = 8.8
	atlas.clip_contents = true
	atlas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host._fixed(self, atlas, FIELD)
	var points := PackedVector2Array()
	var names := PackedStringArray()
	for id: String in TARGETS:
		for record: Dictionary in sky.galaxies:
			if record.id == id:
				records.append(record)
				points.append(atlas.project(record.ra, record.dec))
				names.append(record.name)
				break
	host._fixed(self, dial, FIELD)
	dial.setup(points, names)
	dial.aimed.connect(tuned.emit)
	dial.discovered.connect(_show_discovery)
	dial.reception_changed.connect(_signal_changed)
	reception = host._label("", 18, GOLD)
	host._fixed(self, reception, Rect2(42, 610, 846, 34))
	_signal_changed(false)
	var controls := "Веди прицел мышью или стрелками. Щёлкни или нажми пробел, чтобы сохранить голос."
	host._fixed(self, host._label(controls, 17, INK), Rect2(42, 648, 846, 34))
	host._fixed(
		self,
		host._label(
			"Карта неба · NASA SVS / Ernie Wright · звёзды HYG v4.1 (CC BY-SA 4.0)", 13, MUTED
		),
		Rect2(42, 684, 846, 28)
	)

	photo = host._texture("nika-curious-v1.png")
	host._fixed(self, photo, Rect2(919, 101, 310, 238))
	photo_title = host._label("Ника", 24, TEAL)
	host._fixed(self, photo_title, Rect2(918, 351, 324, 37))
	voice = host._label("Этюд «Ребром»", 19, GOLD)
	host._fixed(self, voice, Rect2(918, 397, 330, 32))
	speech = host._label(
		(
			"Я разложила три голоса своей пьесы в разных местах на карте. Поверни приёмник туда, "
			+ "где музыка слышнее. Видишь дугу вокруг прицела? Она смотрит в ту же сторону."
		),
		19,
		INK
	)
	speech.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	host._fixed(self, speech, Rect2(918, 443, 321, 153))
	caption = host._label("", 13, MUTED)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	host._fixed(self, caption, Rect2(918, 605, 321, 80))
	original = LinkButton.new()
	original.text = "Исходный снимок Hubble"
	host._fixed(self, original, Rect2(918, 685, 265, 26))
	original.hide()


func set_muted(muted: bool) -> void:
	sound.text = "Звук выключен" if muted else "Звук включён"


func enter() -> void:
	show()
	dial.grab_focus()
	dial.refresh()


func _signal_changed(near: bool) -> void:
	if near:
		reception.text = "Сигнал в центре · щелчок или пробел"
	elif complete:
		reception.text = "Все три голоса звучат вместе."
	else:
		reception.text = "Ищи голос по звуку или по светлой дуге."


func _show_discovery(index: int, is_new: bool) -> void:
	var record := records[index]
	photo.texture = load(SkyMap.ASSETS + record.src)
	photo_title.text = record.name
	voice.text = VOICES[index] + " · «Ребром»"
	caption.text = record.credit
	original.uri = record.source
	original.show()
	complete = dial.found_mask == (1 << records.size()) - 1
	speech.text = WORDS[index]
	if complete:
		speech.text = "Теперь слышна вся пьеса. Послушаем? Можно вернуться к любому огоньку."
		reception.text = "Все три голоса звучат вместе."
	elif is_new:
		reception.text = "Голос остался в музыке. Поищи ещё один."
	if reveal:
		reveal.kill()
	photo.modulate.a = 0.2
	reveal = create_tween().set_trans(Tween.TRANS_SINE)
	reveal.tween_property(photo, "modulate:a", 1.0, 0.85)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
