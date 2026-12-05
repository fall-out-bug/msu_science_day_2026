extends Control

const Investigation = preload("res://investigation.gd")
const LayerHandle = preload("res://layer_handle.gd")
const CnnHelp = preload("res://cnn_help.gd")
const ClassSample = preload("res://class_sample.gd")
const ObservatoryJournal = preload("res://observatory_journal.gd")
const Sources = preload("res://sources.gd")
const SkyMap = preload("res://sky_map.tscn")
const TelescopeSky = preload("res://telescope_sky.gd")
const ArchiveBench = preload("res://archive_bench.gd")
const Eyepiece = preload("res://eyepiece.tscn")
const NightReceiver = preload("res://night_receiver.tscn")
const NightAudio = preload("res://night_audio.gd")
const Terrace = preload("res://terrace.gd")
const PlaceMarker = preload("res://place_marker.gd")
const NikaWalk = preload("res://nika_walk.gd")
const RoomTube = preload("res://room_tube.gd")
const RoomLight = preload("res://observatory_light.gdshader")
const TITLE := "Ночь открытий: приключение в обсерватории"
const INK := Color("#e8f1f8")
const MUTED := Color("#acc2d6")
const GOLD := Color("#ffd487")
const TEAL := Color("#86e2d0")
const PANEL := Color("#101d2eee")
const DARK := Color("#091420")
const EDITOR_STAGES := ["independent", "independent-observe", "complete"]

const Space = preload("res://observatory_space.gd")
@onready var world: Space = $ModelViewport/World

var investigation := Investigation.new()
var journal := ObservatoryJournal.new()
var room: Control
var place_hint_timer := Timer.new()
var room_actions: Control
var nika: NikaWalk
var exposure := preload("res://night_exposure.gd").new()
var night_audio := NightAudio.new()
var terrace: Terrace
var door_button: Button
var from_terrace := false
var room_light := ShaderMaterial.new()
var room_art: TextureRect
var walk_ink := ShaderMaterial.new()
var receiver: Control
var receiver_button: Button
var eyepiece: Control
var eyepiece_button: Button
var sound_button: Button
var muted := false
var computer: Button
var room_message: Label
var room_line := ""
var warning: Label
var desk_photo: TextureRect
var telescope_sky: Control
var sky: Control
var modal_shade: ColorRect
var body: VBoxContainer
var notice: Label
var class_feedback: Label
var label_progress: Label
var station_next: Button
var active_photo: TextureRect
var photo_frame: Button
var guide_photo: TextureRect
var guide_credit: Label
var guide_tabs: Array[Button] = []
var guide_speech: Label
var guide_scheme: Label
var guide_fixed_stages: Label
var guide_results: Label
var guide_action: Button
var guide_metrics: Button
var guide_help: Button
var finish: Button
var camera_timer: Timer
var guide_editor: VBoxContainer
var depth_button: Button
var add_batchnorm: Button
var add_dropout: Button
var editor_rows: Array[HBoxContainer] = []


func _ready() -> void:
	get_window().title = TITLE
	journal.load_local()
	_load_game()


func _load_game(previous: Control = null) -> void:
	if previous != null:
		remove_child(previous)
		previous.queue_free()
	var failure := investigation.load_catalog()
	if failure.is_empty():
		var status := investigation.restore_progress()
		failure = status if status == Investigation.RESTORE_RESULTS_UNAVAILABLE else ""
	if not failure.is_empty():
		var card := _card(self)
		var panel := card.get_parent() as PanelContainer
		panel.add_theme_stylebox_override("panel", _style(PANEL, TEAL, 1, 16, 24))
		panel.position = Vector2(188, 155)
		panel.size = Vector2(904, 360)
		card.add_theme_constant_override("separation", 20)
		card.add_child(_label("Не удалось загрузить материалы игры", 30, GOLD))
		card.add_child(_label(failure, 22))
		card.add_child(_label(Investigation.RESOURCE_HELP, 20))
		var retry := _button("Повторить загрузку", _load_game.bind(panel))
		card.add_child(retry)
		retry.grab_focus()
		return
	_build_room()
	_show_room()


func _build_room() -> void:
	add_child(night_audio)
	room = Control.new()
	_fixed(self, room, Rect2(0, 0, 1280, 720))
	room_art = _texture("")
	room_art.texture = load("res://assets/lab/room-shell.webp")
	room_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	room_light.shader = RoomLight
	_fixed(room, room_art, Rect2(0, 0, 1280, 720))
	var tube := RoomTube.new()
	tube.world = world
	room.add_child(tube)
	var glow := ColorRect.new()
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.material = room_light
	_fixed(room, glow, Rect2(0, 0, 1280, 720))
	_fixed(room, _label(TITLE, 25), Rect2(32, 13, 708, 45))

	room_actions = Control.new()
	_fixed(room, room_actions, Rect2(0, 0, 1280, 720))
	nika = NikaWalk.new()
	nika.name = "NikaWalk"
	nika.world = world
	nika.crossed_door.connect(_cross_door)
	nika.stepped.connect(_order_actor)
	_fixed(room_actions, nika, Rect2(0, 0, 1280, 720))
	walk_ink.shader = preload("res://walk_occlusion.gdshader")
	walk_ink.set_shader_parameter("occlusion", preload("res://assets/lab/room-occlusion.svg"))
	nika.actor.material = walk_ink
	_order_actor()
	nika.spoke.connect(
		func(line: String) -> void: room_message.text = room_line if line.is_empty() else line
	)
	sound_button = _button("Звук включён", _toggle_sound)
	_fixed(room_actions, sound_button, Rect2(766, 17, 150, 40))
	var credits := _button("О проекте", _show_credits)
	_fixed(room_actions, credits, Rect2(930, 17, 132, 40))
	var reset := _button("Новая смена", _ask_restart)
	_fixed(room_actions, reset, Rect2(1075, 17, 169, 40))

	door_button = _room_marker("На балкон", _open_terrace, &"door_sill", Vector2(-167, 29), Vector2(139, 43), GOLD)
	eyepiece_button = _room_marker("К окуляру", _approach_scope, &"eyepiece", Vector2(-260, 9), Vector2(130, 39), TEAL)
	receiver_button = _room_marker("Поиск по звуку", _approach_receiver, &"receiver_base", Vector2(-91, 58), Vector2(173, 39), TEAL)
	computer = _room_marker("Разобрать снимки", _approach_desk, &"desk", Vector2(-91, 89), Vector2(201, 44), GOLD)

	var speech := Panel.new()
	speech.mouse_filter = Control.MOUSE_FILTER_STOP
	speech.add_theme_stylebox_override(
		"panel", _style(Color("#142025ed"), Color("#9b8161"), 1, 7, 13)
	)
	_fixed(room_actions, speech, Rect2(783, 504, 457, 170))
	_fixed(speech, _label("Ника", 17, GOLD), Rect2(14, 8, 429, 26))
	room_message = _label("", 19)
	room_message.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_fixed(speech, room_message, Rect2(14, 36, 429, 99))
	_fixed(
		speech, _label("Щёлкните по полу, чтобы Ника подошла", 15, MUTED), Rect2(14, 137, 429, 25)
	)
	desk_photo = _texture("")
	_fixed(room, desk_photo, Rect2(world.project_anchor(&"desk", &"room") + Vector2(-114, -85), Vector2(102, 82)))
	room.move_child(desk_photo, room_actions.get_index())
	warning = _label("", 17, GOLD)
	_fixed(room, warning, Rect2(28, 664, 1216, 48))

	terrace = Terrace.new()
	terrace.setup(self)
	terrace.closed.connect(_close_terrace)
	terrace.eyepiece_requested.connect(_approach_scope)
	terrace.receiver_requested.connect(_approach_receiver)
	terrace.drive_changed.connect(night_audio.set_drive_speed)
	terrace.sound_requested.connect(_toggle_sound)
	terrace.sound_button.text = sound_button.text
	add_child(exposure)
	exposure.setup(self)
	place_hint_timer.one_shot = true
	place_hint_timer.wait_time = 4.8
	add_child(place_hint_timer)
	place_hint_timer.timeout.connect(get_tree().call_group.bind(&"place_markers", &"reveal", false))
	_add_places_help(room_actions, Vector2(26, 626))
	_add_places_help(terrace.hints, Vector2(26, 20))


func _add_places_help(parent: Control, at: Vector2) -> void:
	var help := _button("Показать места", _reveal_places)
	help.add_theme_font_size_override("font_size", 16)
	help.tooltip_text = "Подсветить предметы на несколько секунд (H)"
	_fixed(parent, help, Rect2(at, Vector2(159, 36)))


func _reveal_places() -> void:
	if terrace.is_visible_in_tree():
		terrace._reveal_hints()
	get_tree().call_group(&"place_markers", &"reveal", true)
	place_hint_timer.start()



func _room_marker(title: String, action: Callable, site: StringName, offset: Vector2, extent: Vector2, tint: Color) -> Button:
	var pin := world.project_anchor(site, &"room")
	var button := _place_marker(room_actions, title, action, pin, Rect2(pin + offset, extent), tint)
	button.visible = world.visible_site(site, &"room")
	return button


func _approach_scope() -> void:
	nika.walk_to(world.anchor(&"scope_stand"), _open_eyepiece)


func _approach_receiver() -> void:
	var site := &"remote_stand" if nika.view == &"balcony" else &"base_stand"
	nika.walk_to(world.anchor(site), _open_receiver)


func _approach_desk() -> void:
	nika.walk_to(world.anchor(&"desk_stand"), _open_current)


func _open_terrace() -> void:
	nika.walk_to(world.anchor(&"balcony_entry"))


func _close_terrace() -> void:
	nika.walk_to(world.anchor(&"room_entry"))


func _cross_door(view: StringName) -> void:
	if view == &"balcony":
		nika.reparent(terrace, false)
		terrace.move_child(nika, terrace.hints.get_index() - 1)
		walk_ink.set_shader_parameter("occlusion", terrace.layers.foreground.get_texture())
		walk_ink.set_shader_parameter("room_plate", false)
		nika.material = walk_ink
		room.hide()
		night_audio.set_outdoors(true)
		terrace.enter()
	else:
		nika.reparent(room_actions, false)
		room_actions.move_child(nika, 0)
		walk_ink.set_shader_parameter("occlusion", preload("res://assets/lab/room-occlusion.svg"))
		walk_ink.set_shader_parameter("room_plate", true)
		nika.material = null
		terrace.hide()
		night_audio.set_outdoors(false)
		_show_room()
		door_button.grab_focus()


func _order_actor() -> void:
	if nika.view == &"balcony":
		terrace.layers.set_walker(nika.world_feet)
		var observing := nika.at_eyepiece()
		terrace.mount.tube.material_override.set_shader_parameter("at_eyepiece", observing)
		terrace.eyepiece_button.set("show_leader", not observing)
		var toward_camera := world.camera(&"balcony").global_basis.z
		toward_camera.y = 0.0
		var nearer := toward_camera.dot(nika.world_feet - world.anchor(&"receiver")) > 0.0
		if nearer != (terrace.radio.get_index() < nika.get_index()):
			terrace.move_child(nika, terrace.radio.get_index())
	else:
		walk_ink.set_shader_parameter("foot_y", nika.feet.y)


func _show_room() -> void:
	journal.enter(investigation.view)
	_drop_panel()
	room.show()
	room_actions.show()
	eyepiece_button.set("pin", world.project_anchor(&"eyepiece", &"room") - eyepiece_button.position)
	eyepiece_button.queue_redraw()
	warning.text = investigation.save_warning
	if investigation.view == Investigation.INTRO:
		room_line = exposure.room_note()
		computer.text = "Разобрать снимки"
	elif investigation.campaign.state.phase == "intro":
		room_line = "Снимки и твои метки остались на столе. Продолжим?"
		computer.text = "Продолжить смену"
	else:
		room_line = "Продолжим работу за компьютером."
		computer.text = "Продолжить смену"
	if not investigation.found_ids.is_empty() and investigation.view in ["briefing", "map", "archive"]:
		var latest := investigation.photo(investigation.found_ids[-1])
		room_line = "На компьютере снимок %s. Нажми «Продолжить смену», чтобы вернуться к работе." % latest.name
	room_message.text = room_line
	desk_photo.visible = not investigation.found_ids.is_empty()
	if desk_photo.visible:
		desk_photo.texture = _asset(investigation.photo(investigation.found_ids[-1]).file)
	computer.grab_focus()


func _open_receiver() -> void:
	if not is_instance_valid(receiver):
		receiver = NightReceiver.instantiate()
		add_child(receiver)
		receiver.setup(self, muted)
		receiver.closed.connect(_close_receiver)
		receiver.sound_requested.connect(_toggle_sound)
		receiver.tuned.connect(night_audio.update_receiver)
	from_terrace = is_instance_valid(terrace) and terrace.visible
	if from_terrace:
		terrace.hide()
	receiver.return_button.text = "На балкон" if from_terrace else "В комнату"
	room.hide()
	night_audio.start_receiver()
	receiver.enter()


func _close_receiver() -> void:
	night_audio.stop_receiver()
	receiver.hide()
	if from_terrace:
		terrace.enter(terrace.receiver_button)
		return
	_show_room()
	receiver_button.grab_focus()


func _open_eyepiece() -> void:
	if not is_instance_valid(eyepiece):
		eyepiece = Eyepiece.instantiate()
		add_child(eyepiece)
		eyepiece.setup(
			self, investigation.photo("child_ic5332"), investigation.photo("child_ngc5023"), muted
		)
		eyepiece.closed.connect(_close_eyepiece)
		eyepiece.search_requested.connect(_open_telescope_sky)
		eyepiece.focus_turned.connect(night_audio.focus_tick)
		eyepiece.focus_found.connect(night_audio.focus_found)
		eyepiece.sound_requested.connect(_toggle_sound)
		eyepiece.listening_requested.connect(_listen_to_photo)
		eyepiece.listening_stop_requested.connect(night_audio.stop_listening)
		night_audio.listening_started.connect(eyepiece.listening_started)
		night_audio.listening_finished.connect(eyepiece.listening_controls.playback_finished)
	from_terrace = is_instance_valid(terrace) and terrace.visible
	if from_terrace:
		terrace.hide()
	eyepiece.return_button.text = "На балкон" if from_terrace else "В комнату"
	room.hide()
	night_audio.set_eyepiece(true)
	eyepiece.enter()


func _close_eyepiece() -> void:
	eyepiece.leave()
	night_audio.set_eyepiece(false)
	if from_terrace:
		terrace.enter(terrace.eyepiece_button)
		return
	_show_room()
	if eyepiece.etude:
		room_line = "Оставлю NGC 5023 в окуляре. Этюд можно послушать ещё раз."
	elif eyepiece.shared:
		room_line = "Окуляр оставим так. Если захочешь ещё взглянуть на рукава, снимок на месте."
	room_message.text = room_line
	eyepiece_button.grab_focus()


func _listen_to_photo(etude: bool) -> void:
	if muted:
		_toggle_sound()
	if etude:
		night_audio.play_etude()
	else:
		night_audio.play_spectrum()


func _toggle_sound() -> void:
	muted = not muted
	night_audio.set_muted(muted)
	exposure.set_muted(muted)
	sound_button.text = "Звук выключен" if muted else "Звук включён"
	if is_instance_valid(terrace):
		terrace.sound_button.text = sound_button.text
	if is_instance_valid(eyepiece):
		eyepiece.set_muted(muted)
	if is_instance_valid(receiver):
		receiver.set_muted(muted)


func _resume_shift() -> bool:
	if investigation.view == Investigation.INTRO:
		if not _perform("START"):
			return false
		investigation.view = "briefing"
		_checkpoint()
	elif investigation.campaign.state.phase == "intro":
		var saved_session_id := investigation.journal_session_id
		if not _perform("RESUME"):
			return false
		if investigation.journal_session_id != saved_session_id:
			_checkpoint()
	return true


func _open_telescope_sky() -> void:
	if not _resume_shift():
		return
	eyepiece.leave()
	night_audio.set_eyepiece(false)
	telescope_sky = SkyMap.instantiate()
	telescope_sky.set_script(TelescopeSky)
	telescope_sky.task_ids = investigation.task_ids
	telescope_sky.found_ids = investigation.found_ids.duplicate()
	telescope_sky.return_title = "На балкон" if from_terrace else "В комнату"
	telescope_sky.target_collected.connect(_file_telescope_image)
	telescope_sky.closed.connect(_leave_telescope_sky)
	add_child(telescope_sky)


func _file_telescope_image(id: String) -> void:
	if is_instance_valid(sky):
		sky.queue_free()
		sky = null
	investigation.view = "archive"
	_record_target(id)


func _leave_telescope_sky() -> void:
	telescope_sky.queue_free()
	telescope_sky = null
	_close_eyepiece()


func _open_current() -> void:
	if not _resume_shift():
		return
	journal.enter(investigation.view)
	match investigation.view:
		"archive":
			_open_archive_photo()
		"map":
			_open_map()
		"free-sky":
			_open_map(true)
		"final":
			_show_final()
		"final-metrics", "final-metrics-detail":
			_show_metrics(investigation.view == "final-metrics-detail")
		"tutorial", "labels", "repair":
			_show_station()
		"workbench":
			_show_workbench()
		"metrics", "metrics-detail":
			_show_metrics(investigation.view == "metrics-detail")
		"review":
			_show_review()
		_:
			_show_briefing()


func _show_briefing() -> void:
	_open_panel("Найдём галактики для нашей модели")
	body.add_child(_label(Investigation.EUCLID_BRIEFING, 24))
	body.add_child(_label("Источник · ESA: Euclid Galaxy Zoo и ZooBot", 17, MUTED))
	var progress := investigation.found_ids.size()
	var prompt := (
		"Ника · Первый снимок — M85, в созвездии Волосы Вероники. Меня тоже зовут "
		+ "Вероника, но можно просто Ника. С волосами у меня и без созвездия хватает хлопот. "
		+ "Найдём четыре галактики и сравним их форму."
	)
	if progress > 0:
		prompt = (
			"Собрано %d из %d снимков. Вернёмся к карте и закончим."
			% [progress, investigation.task_ids.size()]
		)
	var ready := investigation.collection_complete()
	if ready:
		prompt = "Все четыре снимка собраны. Теперь разметим один пример вместе."
	body.add_child(_label(prompt, 22, GOLD))
	var next := _button(
		"К рабочему столу" if ready else "Найти галактики на карте",
		_begin_trial if ready else _open_map
	)
	body.add_child(next)
	next.grab_focus()


func _open_map(free := false) -> void:
	_drop_panel()
	room.hide()
	investigation.view = "free-sky" if free else "map"
	_checkpoint()
	if is_instance_valid(sky) and sky.show_tasks != free:
		sky.show()
		return
	if is_instance_valid(sky):
		sky.queue_free()
	sky = SkyMap.instantiate()
	if free:
		sky.set_script(Investigation.FreeSky)
		sky.set("initial_camera", investigation.camera)
		sky.connect("camera_moved", _remember_camera)
		camera_timer = Timer.new()
		camera_timer.one_shot = true
		camera_timer.wait_time = 0.25
		sky.add_child(camera_timer)
		camera_timer.timeout.connect(_checkpoint)
	else:
		sky.set("task_ids", investigation.task_ids)
		sky.set("found_ids", investigation.found_ids.duplicate())
		sky.connect("target_collected", _record_target)
		sky.connect("workbench_requested", _begin_trial)
	sky.set("show_tasks", not free)
	sky.connect("closed", _close_map)
	add_child(sky)


func _remember_camera(position: Array) -> void:
	investigation.camera = position
	camera_timer.start()


func _exit_tree() -> void:
	if investigation.view == "free-sky" and investigation.campaign.state.get("phase") == "final":
		investigation.save_progress()


func _record_target(id: String) -> void:
	if id in investigation.task_ids and id not in investigation.found_ids:
		investigation.found_ids.append(id)
		journal.record("map_target_collected", {"imageId": id})
		_checkpoint()


func _close_map() -> void:
	room.show()
	if investigation.view == "free-sky":
		camera_timer.stop()
		_show_final()
		return
	investigation.view = "briefing"
	_checkpoint()
	_show_briefing()


func _begin_trial() -> void:
	room.show()
	investigation.view = "tutorial"
	_checkpoint()
	_show_station()


func _show_station(keep_tab_focus := false) -> void:
	var trial: bool = investigation.view == "tutorial"
	var repair := investigation.view == "repair"
	var catalog: Dictionary = investigation.campaign.catalog
	var child_ids: Array = catalog.oldIds if repair else catalog.childIds
	var id: String = catalog.tutorialId
	var selected: Variant = investigation.trial_choice
	if not trial:
		id = child_ids[investigation.sample_index]
		selected = investigation.campaign.state.labels[id]
	var photo: Dictionary = investigation.photo(id)
	var title := "Разберём один снимок" if trial else "Разметим учебные примеры"
	_open_panel("Проверим старые метки" if repair else title)
	if not trial:
		_add_sample_tabs(child_ids, id)
	var study := _row(body, 20)
	_add_photo(study, photo)
	var station := VBoxContainer.new()
	station.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	station.add_theme_constant_override("separation", 6)
	study.add_child(station)
	var dialogue := _row(station)
	var portrait_space := Control.new()
	portrait_space.custom_minimum_size = Vector2(180, 174)
	portrait_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialogue.add_child(portrait_space)
	var portrait := _texture("nika-warm-v1.png")
	portrait.name = "StationNika"
	portrait_space.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	portrait.offset_left = -18
	portrait.offset_top = -174
	portrait.size = Vector2(216, 216)
	var explanation := VBoxContainer.new()
	explanation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	explanation.add_theme_constant_override("separation", 7)
	dialogue.add_child(explanation)
	explanation.add_child(_label(photo.name, 24, GOLD))
	if repair:
		var old: String = catalog.initialOldLabels[id]
		var caption := "Старая подпись · " + investigation.class_label(old)
		explanation.add_child(_label(caption, 16, MUTED))
	var briefing: String = (
		Investigation.TRIAL_BRIEFING if trial else Investigation.LABEL_BRIEFINGS[id]
	)
	explanation.add_child(_label("Ника · " + briefing, 19))
	class_feedback = _label("", 17, TEAL)
	explanation.add_child(class_feedback)
	_add_classes(station, id, trial, selected)
	var help := _button("Попросить подсказку", _show_hint.bind(photo.explanation, id))
	if repair:
		var buttons := _row(station)
		buttons.add_child(help)
		buttons.add_child(_button("Подтвердить прежнюю метку", _confirm_old.bind(id)))
	else:
		station.add_child(help)
	label_progress = _label("", 17, TEAL)
	body.add_child(label_progress)
	if not trial and not repair:
		body.add_child(_label(Investigation.REVIEW_BRIEFING, 15, MUTED))
	var next_action := _start_labels if trial else _run_first
	var next_text := "Перейти к разметке" if trial else "Проверить на других снимках"
	if repair:
		next_action = _run_repair
		next_text = "Проверить исправления"
	station_next = _button(next_text, next_action)
	body.add_child(station_next)
	_update_station(trial, photo, selected)
	if not keep_tab_focus or trial:
		photo_frame.grab_focus()


func _add_sample_tabs(ids: Array, current_id: String) -> void:
	var tabs := _row(body)
	for index in range(ids.size()):
		var id: String = ids[index]
		var tab := _button(investigation.photo(id).name, _switch_sample.bind(index))
		tab.toggle_mode = true
		tab.button_pressed = current_id == id
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tab)
		if current_id == id:
			tab.grab_focus()


func _add_photo(parent: Control, photo: Dictionary) -> void:
	var gallery := VBoxContainer.new()
	parent.add_child(gallery)
	photo_frame = _button("", _zoom_centre)
	photo_frame.tooltip_text = "Увеличить снимок"
	photo_frame.custom_minimum_size = Vector2(460, 254)
	photo_frame.clip_contents = true
	photo_frame.gui_input.connect(_pick_photo_part)
	gallery.add_child(photo_frame)
	active_photo = _texture(photo.file)
	active_photo.set_meta("zoom", false)
	_fixed(photo_frame, active_photo, Rect2(Vector2(4, 4), Vector2(452, 246)))
	gallery.add_child(_button("Увеличить снимок", _zoom_centre))
	gallery.add_child(_label(photo.credit, 13, MUTED))


func _add_classes(parent: Control, id: String, trial: bool, selected: Variant) -> void:
	var row := _row(parent)
	var group := ButtonGroup.new()
	for entry: Dictionary in investigation.campaign.catalog.classes:
		var card := _card(row)
		var sample := ClassSample.new()
		sample.kind = entry.id
		sample.custom_minimum_size.y = 25
		sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(sample)
		var choice := _button(entry.label, _choose_class.bind(id, entry.id, trial))
		choice.toggle_mode = true
		choice.button_group = group
		choice.button_pressed = entry.id == selected
		card.add_child(choice)
		card.add_child(_label(entry.hint, 14, MUTED))


func _choose_class(id: String, value: String, trial: bool) -> void:
	if trial:
		investigation.trial_choice = value
		journal.record("label_set", {"phase": "tutorial", "imageId": id, "after": value})
	elif not _perform("SET_LABEL", {"id": id, "label": value}):
		return
	_checkpoint()
	_update_station(trial, investigation.photo(id), value)


func _confirm_old(id: String) -> void:
	var value: String = investigation.campaign.catalog.initialOldLabels[id]
	if _perform("SET_LABEL", {"id": id, "label": value}, true):
		_checkpoint()
		_show_station(true)


func _update_station(trial: bool, photo: Dictionary, selected: Variant) -> void:
	if trial:
		class_feedback.text = "Как выглядит галактика на снимке?"
		if not investigation.trial_choice.is_empty():
			class_feedback.text = (
				"Твоя пробная метка — «%s». %s Проба не меняет обучающие метки."
				% [investigation.class_label(investigation.trial_choice), photo.explanation]
			)
		label_progress.hide()
		station_next.disabled = investigation.trial_choice.is_empty()
	else:
		class_feedback.text = (
			"Твоя метка · " + investigation.class_label(selected)
			if selected != null
			else "Выбери одну метку для снимка."
		)
		if investigation.view == "repair":
			var count_old: int = investigation.campaign.state.reviewedOldIds.size()
			label_progress.text = "Подтверждено %d из 3" % count_old
			station_next.disabled = count_old != investigation.campaign.catalog.oldIds.size()
			return
		var count := investigation.label_count()
		label_progress.text = "Размечено %d из 4" % count
		station_next.disabled = count != investigation.task_ids.size()


func _show_hint(text: String, id: String) -> void:
	journal.record("help_opened", {"imageId": id})
	class_feedback.text = text


func _switch_sample(index: int) -> void:
	investigation.sample_index = index
	_checkpoint()
	_show_station(true)


func _pick_photo_part(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_zoom_photo(event.position)
		photo_frame.accept_event()


func _zoom_centre() -> void:
	_zoom_photo(photo_frame.size / 2.0)


func _zoom_photo(point: Vector2) -> void:
	var zoom: bool = not active_photo.get_meta("zoom")
	active_photo.set_meta("zoom", zoom)
	var canvas := photo_frame.size - Vector2(8, 8)
	active_photo.size = canvas * (1.65 if zoom else 1.0)
	var fraction := (point / photo_frame.size).clamp(Vector2.ZERO, Vector2.ONE)
	active_photo.position = Vector2(4, 4) + (canvas - active_photo.size) * fraction


func _start_labels() -> void:
	if not _perform("LABELS"):
		return
	investigation.view = "labels"
	_checkpoint()
	_show_station()


func _run_first() -> void:
	if not _perform("RUN"):
		return
	investigation.view = "review"
	_checkpoint()
	_show_review()


func _show_review() -> void:
	_open_panel("Первые предсказания")
	body.add_child(_label(Investigation.AI_BRIEFING, 20))
	body.add_child(_label(Investigation.REVIEW_BRIEFING, 20))
	body.add_child(_label("Показан заранее рассчитанный результат для твоих меток.", 17, TEAL))
	var results: Dictionary = investigation.campaign.state.current.result.review
	_result_cards(results)
	var score := "Совпадения со справочными метками: %d из %d." % [results.correct, results.total]
	body.add_child(_label(score, 19, GOLD))
	body.add_child(_label(Investigation.REPAIR_BRIEFING, 19, TEAL))
	var repair := _button("Проверить старые метки", _start_repair)
	body.add_child(repair)
	repair.grab_focus()


func _result_cards(results: Dictionary) -> void:
	var cards := _row(body, 12)
	for prediction: Dictionary in results.predictions:
		var photo: Dictionary = investigation.photo(prediction.id)
		var card := _card(cards)
		var image := _texture(photo.file)
		image.custom_minimum_size.y = 145
		card.add_child(image)
		var model_label := investigation.class_label(prediction.predicted)
		card.add_child(_label("%s · Модель: %s" % [photo.name, model_label], 17))
		card.add_child(
			_label("Справочная метка: " + investigation.class_label(prediction.expected), 16, MUTED)
		)
		card.add_child(_label(photo.credit, 12, MUTED))


func _finish_shift() -> void:
	var repeat: bool = investigation.campaign.state.finalSeen
	if _perform("FINISH"):
		_show_final(repeat)


func _show_final(repeat := true) -> void:
	investigation.view = "final"
	_checkpoint()
	_open_panel("Смена завершена")
	var result: Dictionary = investigation.campaign.state.current.result.final
	var score := "На итоговых снимках: %d из %d" % [result.correct, result.total]
	body.add_child(_label(score + (" · Повторный просмотр" if repeat else ""), 23, GOLD))
	body.add_child(_label(Investigation.FINAL_EXPLANATION, 18))
	_result_cards(result)
	var actions := _row(body)
	var explore := _button("Исследовать звёздное небо", _open_map.bind(true))
	actions.add_child(explore)
	actions.add_child(_button("Вернуться к опытам", _back_to_workbench))
	actions.add_child(_button("Итоговые метрики", _show_metrics.bind(false)))
	actions.add_child(_button("О проекте", _show_credits))
	explore.grab_focus()


func _start_repair() -> void:
	if not _perform("REPAIR"):
		return
	investigation.view = "repair"
	investigation.sample_index = 0
	_checkpoint()
	_show_station()


func _run_repair() -> void:
	if not _perform("RUN"):
		return
	investigation.view = "workbench"
	investigation.sample_index = 0
	_checkpoint()
	_show_workbench()


func _show_workbench() -> void:
	_open_panel("Рабочий стол · проверка сети", 614)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.follow_focus = true
	body.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	var desk := _row(content, 20)
	var gallery := VBoxContainer.new()
	gallery.custom_minimum_size.x = 345
	desk.add_child(gallery)
	guide_photo = _texture("")
	guide_photo.custom_minimum_size = Vector2(335, 249)
	gallery.add_child(guide_photo)
	var tabs := _row(gallery)
	guide_tabs.clear()
	for i in investigation.campaign.catalog.reviewIds.size():
		var id: String = investigation.campaign.catalog.reviewIds[i]
		var photo := investigation.photo(id)
		var tab := _button(photo.name, _choose_review_photo.bind(i))
		tab.toggle_mode = true
		tab.add_theme_font_size_override("font_size", 13)
		tab.icon = _asset(photo.file)
		tab.add_theme_constant_override("icon_max_width", 26)
		tabs.add_child(tab)
		guide_tabs.append(tab)
	guide_credit = _label("", 12, MUTED)
	gallery.add_child(guide_credit)
	gallery.add_child(_label(Investigation.TRAINING_SOURCE, 16, MUTED))
	var study := VBoxContainer.new()
	study.add_theme_constant_override("separation", 8)
	study.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desk.add_child(study)
	guide_speech = _label("", 18)
	study.add_child(guide_speech)
	# The longest photo comparison wraps to three lines at the workbench width.
	guide_speech.custom_minimum_size.y = (
		3 * guide_speech.get_line_height() + 2 * guide_speech.get_theme_constant("line_spacing")
	)
	guide_scheme = _label("", 17, TEAL)
	study.add_child(guide_scheme)
	_build_editor(study)
	guide_results = _label("", 17, GOLD)
	study.add_child(guide_results)
	guide_fixed_stages = _label(Investigation.FIXED_STAGES_BRIEFING, 16, MUTED)
	content.add_child(guide_fixed_stages)
	var controls := _row(body)
	guide_action = _button("", _advance_guide)
	guide_metrics = _button("Ошибки и метрики", _show_metrics.bind(false))
	guide_help = _button(
		"Как устроена сеть?", journal.explain.bind(CnnHelp.open_from.bind(body, _button, _label))
	)
	finish = _button("К итоговым снимкам", _finish_shift)
	for button in [guide_action, guide_metrics, finish, guide_help]:
		controls.add_child(button)
	_update_guide()
	_focus_workbench()


func _choose_review_photo(index: int) -> void:
	var stage: String = investigation.campaign.state.cnnGuide
	if stage == "independent-observe" and not _perform("INDEPENDENT_CONFIRM"):
		_update_guide_photo()
		return
	investigation.sample_index = index
	_checkpoint()
	_update_guide()


func _update_guide_photo() -> void:
	var index := investigation.sample_index
	var photo := investigation.photo(investigation.campaign.catalog.reviewIds[index])
	guide_photo.texture = _asset(photo.file)
	guide_credit.text = "%s · %s" % [photo.name, photo.credit]
	for i in guide_tabs.size():
		guide_tabs[i].set_pressed_no_signal(i == index)


func _build_editor(parent: Control) -> void:
	guide_editor = VBoxContainer.new()
	parent.add_child(guide_editor)
	var controls := _row(guide_editor)
	depth_button = _button("", _edit_layers.bind("depth"))
	add_batchnorm = _button("Добавить BatchNorm", _edit_layers.bind("add", "bn"))
	add_dropout = _button("Добавить Dropout", _edit_layers.bind("add", "d"))
	for button in [depth_button, add_batchnorm, add_dropout]:
		controls.add_child(button)
	editor_rows.clear()
	for i in range(3):
		var row := _row(guide_editor)
		editor_rows.append(row)
		row.add_child(LayerHandle.new(investigation, i, _edit_layers, INK))
		row.add_child(_button("", _edit_layers.bind("move", i, -1)))
		row.add_child(_button("", _edit_layers.bind("move", i, 1)))
		row.add_child(_button("", _edit_layers.bind("remove", i)))


func _edit_layers(operation: String, arg: Variant = null, offset := 0) -> void:
	if not _show_action_result(investigation.edit_layers(operation, arg, offset)):
		return
	journal.selected_architecture(investigation.campaign.state.architecture)
	var focus := get_viewport().gui_get_focus_owner() as Button
	_checkpoint()
	_update_guide()
	if operation == "move":
		var row := editor_rows[int(arg) + offset]
		var same_direction := row.get_child(1 if offset < 0 else 2) as Button
		var opposite_direction := row.get_child(2 if offset < 0 else 1) as Button
		(same_direction if not same_direction.disabled else opposite_direction).grab_focus()
	elif focus != null and (focus.disabled or not focus.is_visible_in_tree()):
		depth_button.grab_focus()


func _update_editor(parts: PackedStringArray, editable: bool) -> void:
	var tail := parts.slice(1)
	depth_button.text = ("Добавить вторую свёртку" if parts[0] == "d1" else "Убрать вторую свёртку")
	depth_button.disabled = not editable
	add_batchnorm.disabled = not editable or "bn" in tail
	add_dropout.disabled = not editable or "d" in tail
	for i in editor_rows.size():
		var row := editor_rows[i]
		row.visible = i < tail.size()
		if not row.visible:
			continue
		var title: String = Investigation.LAYER_NAMES[tail[i]]
		var handle := row.get_child(0) as LayerHandle
		handle.text = "%d. %s" % [i + 1, title]
		handle.set_reorderable(editable and tail.size() > 1)
		for offset in [-1, 1]:
			var move := row.get_child(1 if offset < 0 else 2) as Button
			move.text = "%s: %s" % ["Выше" if offset < 0 else "Ниже", title]
			move.disabled = not editable or i + offset < 0 or i + offset >= tail.size()
		var remove := row.get_child(3) as Button
		remove.text = "Убрать %s" % title
		remove.disabled = not editable or tail[i] == "r"


func _update_guide() -> void:
	var s: Dictionary = investigation.campaign.state
	var stage: String = s.cnnGuide
	_update_guide_photo()
	finish.visible = stage == "complete" and s.current != null
	var action: Dictionary = Investigation.WORKBENCH_ACTIONS.get(stage, {})
	guide_action.visible = not action.is_empty()
	guide_action.text = action.get("label", "")
	guide_action.disabled = (
		stage == "independent" and s.architecture == s.independentBaseline.architecture
	)
	guide_metrics.visible = s.current != null and (stage == "observe" or stage in EDITOR_STAGES)
	guide_speech.text = investigation.guide_briefing()
	for control in [guide_scheme, guide_fixed_stages, guide_help]:
		control.visible = stage != "bridge"
	var parts: PackedStringArray = s.architecture.split("-")
	guide_scheme.text = investigation.scheme_text(s.architecture, parts)
	guide_editor.visible = stage in EDITOR_STAGES
	if guide_editor.visible:
		_update_editor(parts, stage != "independent-observe")

	if stage in EDITOR_STAGES:
		guide_results.text = investigation.own_result_text(s)
	elif stage == "compare":
		guide_results.text = (
			"Прежний результат · одна свёртка\n"
			+ investigation.prediction_lines(s.correctedReview.result.review)
		)
	elif stage in ["bridge", "intro"]:
		guide_results.text = investigation.comparison_text(
			"До и после проверки меток · одна свёртка", s.baseline, s.correctedReview
		)
	else:
		guide_results.text = investigation.comparison_text(
			"Одна → две свёртки · те же метки", s.correctedReview, s.current
		)


func _focus_workbench() -> void:
	if guide_action.visible:
		(depth_button if guide_action.disabled else guide_action).grab_focus()
	else:
		guide_tabs[investigation.sample_index].grab_focus()


func _advance_guide() -> void:
	var action: Dictionary = Investigation.WORKBENCH_ACTIONS.get(
		investigation.campaign.state.cnnGuide, {}
	)
	if not action.is_empty() and _perform(action.event):
		_checkpoint()
		_update_guide()
		_focus_workbench()


func _show_metrics(detail: bool) -> void:
	if detail:
		journal.record("explanation_opened")
	var final: bool = investigation.campaign.state.phase == "final"
	var base := "final-metrics" if final else "metrics"
	investigation.view = base + "-detail" if detail else base
	_checkpoint()
	_open_panel("Итоговые метрики" if final else "Ошибки и метрики")
	var result: Dictionary = investigation.campaign.state.current.result[
		"final" if final else "review"
	]
	var classes: Array = investigation.campaign.CLASSES
	var matrix := [[0, 0, 0], [0, 0, 0], [0, 0, 0]]
	for row: Dictionary in result.predictions:
		matrix[classes.find(row.expected)][classes.find(row.predicted)] += 1
	body.add_child(
		_label(
			(
				(
					"Доля правильных ответов: %d из %d. "
					+ "Три снимка не дают надёжной оценки качества на новых галактиках."
				)
				% [result.correct, result.total]
			),
			19
		)
	)
	body.add_child(
		_label("Матрица ошибок · строки — справочные метки, столбцы — предсказания.", 17, TEAL)
	)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 35)
	body.add_child(grid)
	grid.add_child(_label("Справочная метка", 16))
	for id: String in classes:
		grid.add_child(_label(investigation.class_label(id), 16))
	for i in classes.size():
		grid.add_child(_label(investigation.class_label(classes[i]), 16))
		for count: int in matrix[i]:
			grid.add_child(_label(str(count), 16))
	for cell: Label in grid.get_children():
		cell.autowrap_mode = TextServer.AUTOWRAP_OFF
	if detail:
		(
			body
			. add_child(
				_label(
					(
						"precision — доля верных среди ответов этого класса. "
						+ "recall — доля найденных среди снимков этого класса. F1 объединяет эти показатели. "
						+ "Прочерк означает, что знаменатель равен нулю."
					),
					16
				)
			)
		)
		for i in classes.size():
			var hits: int = matrix[i][i]
			var actual: int = matrix[i][0] + matrix[i][1] + matrix[i][2]
			var predicted: int = matrix[0][i] + matrix[1][i] + matrix[2][i]
			body.add_child(
				_label(
					(
						"%s · precision %s · recall %s · F1 %s"
						% [
							investigation.class_label(classes[i]),
							_ratio(hits, predicted),
							_ratio(hits, actual),
							_ratio(2 * hits, predicted + actual)
						]
					),
					16
				)
			)
	else:
		body.add_child(_button("Подробнее о метриках", _show_metrics.bind(true)))
	var back := (
		_button("К итоговым снимкам", _show_final)
		if final
		else _button("Вернуться к сравнению", _back_to_workbench)
	)
	body.add_child(back)
	back.grab_focus()


func _ratio(numerator: int, denominator: int) -> String:
	return "—" if denominator == 0 else "%.2f" % (float(numerator) / denominator)


func _back_to_workbench() -> void:
	if investigation.campaign.state.phase == "final" and not _perform("REOPEN_WORKBENCH"):
		return
	investigation.view = "workbench"
	_checkpoint()
	_show_workbench()


func _show_credits() -> void:
	_open_panel("О проекте")
	for paragraph: String in Investigation.CREDITS:
		body.add_child(_label(paragraph, 18))
	var link := LinkButton.new()
	link.text = "О факультете · ai.msu.ru"
	link.uri = "https://ai.msu.ru/"
	body.add_child(link)
	var actions := _row(body, 10)
	actions.add_child(_button("Источники и лицензии", _show_sources))
	actions.add_child(_button("Для стендиста: журнал смены", _show_journal))
	if investigation.campaign.state.phase == "final":
		body.add_child(_button("Вернуться к итогам", _show_final))


func _show_sources() -> void:
	_open_panel("Источники и лицензии")
	var sources := Sources.new()
	body.add_child(sources)
	sources.populate(investigation.pack_root, investigation.campaign.catalog)
	body.add_child(_button("Вернуться к проекту", _show_credits))


func _show_journal() -> void:
	_open_panel("Журнал смены")
	journal.add_panel(body, _label, _button, _show_credits, investigation.checkpoint_path)


func _ask_restart() -> void:
	_open_panel("Новая смена")
	body.add_child(_label("Начать сначала? Запись текущей смены будет заменена.", 25))
	body.add_child(_button("Начать заново", _restart))


func _restart() -> void:
	if is_instance_valid(receiver):
		receiver.queue_free()
		receiver = null
	if is_instance_valid(eyepiece):
		eyepiece.queue_free()
		eyepiece = null
	if is_instance_valid(sky):
		sky.queue_free()
		sky = null
	nika.new_shift()
	_order_actor()
	investigation.reset(journal.reset(investigation.journal_session_id))
	_show_room()


func _perform(action: String, payload := {}, confirm_old := false) -> bool:
	return _show_action_result(journal.perform(investigation, action, payload, confirm_old))


func _show_action_result(error: String) -> bool:
	if error.is_empty():
		return true
	if is_instance_valid(notice):
		notice.text = error
		notice.show()
	else:
		warning.text = error
	return false


func _checkpoint() -> void:
	investigation.save_progress()
	journal.enter(investigation.view)
	warning.text = investigation.save_warning


func _return_from_archive() -> void:
	if investigation.view == "archive":
		investigation.view = "briefing"
		_checkpoint()
	_open_current()


func _open_archive_photo(id: String = "") -> void:
	if investigation.found_ids.is_empty():
		return
	if id.is_empty():
		id = investigation.found_ids[-1]
	var photo := investigation.photo(id)
	_open_panel("Архив Hubble · " + String(photo.name), 590, false)
	ArchiveBench.show_photo(self, id, photo)


func _open_panel(title: String, panel_height := 570, archive_button := true) -> void:
	_drop_panel()
	room_actions.hide()
	modal_shade = ColorRect.new()
	modal_shade.color = Color("#07101bb5")
	_fixed(self, modal_shade, Rect2(0, 80, 1280, 640))
	var modal := PanelContainer.new()
	modal.add_theme_stylebox_override("panel", _style(PANEL, Color("#456783"), 1, 16, 16))
	_fixed(modal_shade, modal, Rect2(40, 10, 1200, panel_height))
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	modal.add_child(body)
	var heading := _row(body)
	var name_label := _label(title, 24, TEAL)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(name_label)
	if archive_button and not investigation.found_ids.is_empty():
		heading.add_child(_button("Архивные снимки", _open_archive_photo))
	var close := _button("В комнату", _show_room)
	heading.add_child(close)
	close.grab_focus()
	notice = _label("", 16, GOLD)
	notice.hide()
	body.add_child(notice)


func _drop_panel() -> void:
	if is_instance_valid(modal_shade):
		remove_child(modal_shade)
		modal_shade.queue_free()
		modal_shade = null


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H:
		if is_instance_valid(terrace) and (room_actions.is_visible_in_tree() or terrace.is_visible_in_tree()):
			_reveal_places()
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(modal_shade) and event.is_action_pressed("ui_cancel"):
		_show_room()
		get_viewport().set_input_as_handled()


func _card(parent: Control) -> VBoxContainer:
	var surface := PanelContainer.new()
	surface.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surface.add_theme_stylebox_override(
		"panel", _style(Color("#1b2c40"), Color("#40586c"), 1, 7, 9)
	)
	parent.add_child(surface)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	surface.add_child(column)
	return column


func _row(parent: Control, gap := 4) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	return row


func _fixed(parent: Control, child: Control, area: Rect2) -> void:
	parent.add_child(child)
	child.position = area.position
	child.size = area.size


func _label(text: String, point_size: int, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", point_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 36
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", GOLD)
	button.add_theme_color_override("font_disabled_color", MUTED.darkened(0.13))
	button.add_theme_stylebox_override("normal", _style(Color("#163048"), Color("#456783"), 1, 7))
	button.add_theme_stylebox_override("hover", _style(Color("#2a4d64"), TEAL, 1, 7))
	button.add_theme_stylebox_override("pressed", _style(Color("#234d57"), TEAL, 2, 7))
	button.add_theme_stylebox_override(
		"disabled", _style(Color("#162334e8"), Color("#455065"), 1, 7)
	)
	button.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), GOLD, 2, 7))
	button.pressed.connect(action)
	return button


func _place_marker(
	parent: Control, title: String, action: Callable, point: Vector2, area: Rect2, tint: Color
) -> Button:
	var button := PlaceMarker.new()
	button.text = title
	button.accent = tint
	button.pin = point - area.position
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Color("#f3efe3"))
	button.add_theme_stylebox_override(
		"normal", _style(Color("#101c23e5"), Color(tint, 0.62), 1, 5)
	)
	button.add_theme_stylebox_override("hover", _style(Color("#25353bf5"), tint, 1, 5))
	button.add_theme_stylebox_override("pressed", _style(Color("#34434a"), tint, 1, 5))
	button.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, tint, 2, 5))
	button.pressed.connect(action)
	_fixed(parent, button, area)
	return button


func _style(
	fill: Color, outline: Color, border: int, radius: int, padding: int = 8
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(border)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(padding)
	return style


func _texture(file_name: String) -> TextureRect:
	var result := TextureRect.new()
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not file_name.is_empty():
		result.texture = _asset(file_name)
	return result


func _asset(file_name: String) -> Texture2D:
	return load(Investigation.ASSETS + file_name) as Texture2D
