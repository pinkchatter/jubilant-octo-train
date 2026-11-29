class_name PauseMenu
extends Control
## Esc menu: resume, look settings, return to lobby, quit.

var _resume: Button
var _to_lobby: Button
var _sensitivity: HSlider
var _sensitivity_value: Label
var _fov: HSlider
var _fov_value: Label
var _fullscreen: CheckButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := UiKit.panel()
	panel.custom_minimum_size = Vector2(420, 0)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	panel.add_child(column)

	var title := UiKit.label("Paused", 30, UiKit.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	_resume = UiKit.button("Resume")
	_resume.pressed.connect(func() -> void: Game.set_paused(false))
	column.add_child(_resume)

	_sensitivity = _add_slider(column, "Mouse sensitivity",
		Settings.SENSITIVITY_RANGE.x, Settings.SENSITIVITY_RANGE.y, 0.05)
	_sensitivity_value = _sensitivity.get_meta(&"value_label")
	_sensitivity.value_changed.connect(func(value: float) -> void:
		Settings.set_mouse_sensitivity(value)
		_refresh_values())

	_fov = _add_slider(column, "Field of view", Settings.FOV_RANGE.x, Settings.FOV_RANGE.y, 1.0)
	_fov_value = _fov.get_meta(&"value_label")
	_fov.value_changed.connect(func(value: float) -> void:
		Settings.set_fov(value)
		_refresh_values())

	_fullscreen = CheckButton.new()
	_fullscreen.text = "Fullscreen (F11)"
	_fullscreen.add_theme_font_size_override(&"font_size", 18)
	_fullscreen.toggled.connect(func(on: bool) -> void: Settings.set_fullscreen(on))
	column.add_child(_fullscreen)

	_to_lobby = UiKit.button("Return to lobby")
	_to_lobby.pressed.connect(func() -> void: Game.return_to_lobby())
	column.add_child(_to_lobby)

	var quit := UiKit.button("Quit game")
	quit.pressed.connect(func() -> void: Game.quit_game())
	column.add_child(quit)

	visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		return
	_sensitivity.set_value_no_signal(Settings.mouse_sensitivity)
	_fov.set_value_no_signal(Settings.fov)
	_fullscreen.set_pressed_no_signal(Settings.fullscreen)
	_to_lobby.visible = Game.is_in_run()
	_refresh_values()
	_resume.grab_focus()


func _refresh_values() -> void:
	_sensitivity_value.text = "%.2f" % Settings.mouse_sensitivity
	_fov_value.text = "%d°" % int(Settings.fov)


func _add_slider(parent: Control, text: String, from: float, to: float, step: float) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	parent.add_child(row)
	var caption := UiKit.label(text, 16, UiKit.MUTED)
	caption.custom_minimum_size = Vector2(150, 0)
	row.add_child(caption)
	var slider := HSlider.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value := UiKit.label("", 16)
	value.custom_minimum_size = Vector2(48, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.set_meta(&"value_label", value)
	return slider
