class_name RunOverScreen
extends CanvasLayer
## Shown when the run has ended in the party's death. Leads back to the lobby.

var _button: Button


func _ready() -> void:
	layer = 50
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.0, 0.0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UiKit.panel()
	panel.custom_minimum_size = Vector2(460, 0)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 14)
	panel.add_child(column)

	var title := UiKit.label("YOU DIED", 34, Color(1.0, 0.35, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	var run := Game.run
	var state := run.player_state(Game.LOCAL_PLAYER_ID) if run != null else null
	var summary := ""
	if state != null:
		summary = "Reached Station %d\n%d %s  -  $%d in the wallet" % [
			run.station, state.kills, "kill" if state.kills == 1 else "kills", state.money]
	var details := UiKit.label(summary, 18)
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(details)

	_button = UiKit.button("Return to lobby  [Enter]")
	_button.pressed.connect(func() -> void: Game.return_to_lobby())
	column.add_child(_button)
	Game.hold_cursor(&"run_over")


func _exit_tree() -> void:
	Game.release_cursor(&"run_over")


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key := event as InputEventKey
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code == KEY_ENTER or code == KEY_KP_ENTER:
		get_viewport().set_input_as_handled()
		Game.return_to_lobby()
