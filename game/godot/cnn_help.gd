extends ColorRect

const TEAL := Color("#86e2d0")
const GOLD := Color("#ffd487")
const MUTED := Color("#acc2d6")
const EXAMPLE := "1    0    1\n0    1    0\n1    0    1"

var _workbench: PanelContainer
var _return_focus: Control


static func open_from(
	workbench_body: VBoxContainer, make_button: Callable, make_label: Callable
) -> void:
	var overlay := new()
	overlay._build(workbench_body.get_parent(), make_button, make_label)


func _build(desk: PanelContainer, make_button: Callable, make_label: Callable) -> void:
	_workbench = desk
	_return_focus = desk.get_viewport().gui_get_focus_owner()
	desk.add_sibling(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("#07101be6")
	desk.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", desk.get_theme_stylebox("panel"))
	add_child(panel)
	panel.position = Vector2(102, 24)
	panel.size.x = 1076
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 13)
	panel.add_child(content)

	var heading := HBoxContainer.new()
	content.add_child(heading)
	var title: Label = make_label.call("От снимка к классу", 25, TEAL)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(title)
	var close: Button = make_button.call("Вернуться к схеме", _close)
	heading.add_child(close)

	content.add_child(
		make_label.call(
			(
				"Свёртка применяет один и тот же фильтр к небольшим участкам снимка. "
				+ "Она умножает числа фильтра на значения пикселей и складывает произведения. "
				+ "Карта признаков — таблица этих откликов по участкам снимка."
			),
			18
		)
	)
	var figure := HBoxContainer.new()
	figure.alignment = BoxContainer.ALIGNMENT_CENTER
	figure.add_theme_constant_override("separation", 22)
	content.add_child(figure)
	for item in [["Участок 3 × 3", EXAMPLE], ["Фильтр 3 × 3", EXAMPLE], ["Отклик", "5"]]:
		if item[0] != "Участок 3 × 3":
			var operator: Label = make_label.call(
				"×" if item[0] == "Фильтр 3 × 3" else "→", 28, TEAL
			)
			operator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			figure.add_child(operator)
		var values := VBoxContainer.new()
		values.custom_minimum_size.x = 150
		figure.add_child(values)
		var caption: Label = make_label.call(item[0], 17, TEAL)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		values.add_child(caption)
		var numbers: Label = make_label.call(item[1], 23, GOLD)
		numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		values.add_child(numbers)

	content.add_child(
		make_label.call("1·1 + 0·0 + 1·1 + 0·0 + 1·1 + 0·0 + 1·1 + 0·0 + 1·1 = 5", 18, GOLD)
	)
	content.add_child(
		make_label.call(
			(
				"Учебная иллюстрация на условных числах: 1 — светлый пиксель, 0 — тёмный. "
				+ "Активации рассчитанной сети здесь не показаны."
			),
			16,
			MUTED
		)
	)
	content.add_child(make_label.call("Что делают слои после свёртки", 21, TEAL))
	content.add_child(
		make_label.call(
			"ReLU заменяет отрицательные числа нулями. Остальные числа остаются прежними.", 18
		)
	)
	content.add_child(
		make_label.call(
			(
				"BatchNorm (пакетная нормализация) приводит значения к сопоставимому масштабу. "
				+ "При проверке он использует статистики, накопленные во время обучения."
			),
			18
		)
	)
	content.add_child(
		make_label.call(
			(
				"Dropout при обучении обнуляет каждое значение с вероятностью 20%. "
				+ "При проверке он оставляет значения без изменений."
			),
			18
		)
	)
	close.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	get_parent().remove_child(self)
	queue_free()
	_workbench.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(_return_focus):
		_return_focus.grab_focus()
