extends SceneTree

var failures := 0
var accepted: Array[String] = []
var captures := ""


func _initialize() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures="):
			captures = arg.trim_prefix("--captures=")
	_run.call_deferred()


func _run() -> void:
	var script := load("res://night_finder.gd") as GDScript
	if not script or not script.can_instantiate():
		printerr("Missing night finder")
		quit(1)
		return
	for field in 2:
		var finder: Control = script.new()
		finder.field_index = field
		finder.viewpoint = field
		finder.identified.connect(func(id: String) -> void: accepted.append(id))
		root.add_child(finder)
		await process_frame
		await process_frame
		var goal := "archive_ngc4634" if field == 0 else "child_ngc5023"
		var other_disc := "archive_ngc4452" if field == 0 else "archive_ngc4013"
		var broad := "child_m85" if field == 0 else "archive_m101"
		var different_shape: Button = finder.buttons[broad]
		var wrong_direction: Button = finder.buttons[other_disc]
		var correct: Button = finder.buttons[goal]
		var a := different_shape.global_position
		var b := correct.global_position
		var c := wrong_direction.global_position
		_expect(
			a.y < b.y and b.y < c.y if field == 0 else a.x < b.x and b.x < c.x,
			"Ориентация и последовательность кандидатов"
		)
		for candidate: Button in [different_shape, wrong_direction, correct]:
			# Enter examines a mark. A second action records the player's decision.
			await _activate(candidate, field == 0)
			_expect(
				finder.preview.texture != null and not finder.credit.text.is_empty(),
				"Снимок и источник"
			)
			if not captures.is_empty() and candidate == correct:
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				_expect(
					image.save_png(captures.path_join("finder-%d.png" % field)) == OK,
					"Сохранить кадр"
				)
			await _activate(finder.confirm, field == 0)
			if candidate != correct:
				_expect(
					not finder.feedback.text.is_empty() and accepted.size() == field,
					"Цель ещё не определена"
				)
		_expect(
			accepted.size() == field + 1 and accepted.back() == goal, "Новый объект в другом поле"
		)
		finder.queue_free()
		await process_frame
	# A fresh finder accepts a correct identification on the very first card.
	var direct: Control = script.new()
	direct.field_index = 1
	direct.identified.connect(func(id: String) -> void: accepted.append(id))
	root.add_child(direct)
	await process_frame
	await process_frame
	await _activate(direct.buttons["child_ngc5023"], false)
	await _activate(direct.confirm, false)
	_expect(
		accepted.size() == 3 and accepted.back() == "child_ngc5023", "Прямой выбор в новом поле"
	)
	direct.queue_free()
	await process_frame
	print("Night finder failures: ", failures)
	quit(1 if failures else 0)


func _activate(button: Button, mouse: bool) -> void:
	if mouse:
		var point := button.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		root.push_input(motion, true)
		for down: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = point
			click.pressed = down
			click.global_position = point
			click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			root.push_input(click, true)
			await process_frame
		return
	for i in 12:
		if button.has_focus():
			break
		await _key(KEY_TAB)
	_expect(button.has_focus(), "Метка или действие достижимы через Tab")
	await _key(KEY_ENTER)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		root.push_input(key, true)
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr(message)
