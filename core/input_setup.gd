extends Node
## Registers the input actions in code so every binding lives in one place
## and can be rebound at runtime later.

const KEY_BINDINGS := {
	&"move_forward": [KEY_W, KEY_UP],
	&"move_back": [KEY_S, KEY_DOWN],
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"jump": [KEY_SPACE],
	&"sprint": [KEY_SHIFT],
	&"interact": [KEY_E],
	&"drop": [KEY_G],
	&"reload": [KEY_R],
	&"slot_1": [KEY_1],
	&"slot_2": [KEY_2],
	&"slot_3": [KEY_3],
	&"slot_4": [KEY_4],
	&"pause": [KEY_ESCAPE],
	&"toggle_fullscreen": [KEY_F11],
}

const MOUSE_BINDINGS := {
	&"look_hold": [MOUSE_BUTTON_RIGHT],
	&"attack": [MOUSE_BUTTON_LEFT],
	&"slot_next": [MOUSE_BUTTON_WHEEL_DOWN],
	&"slot_prev": [MOUSE_BUTTON_WHEEL_UP],
}


func _init() -> void:
	for action: StringName in KEY_BINDINGS:
		_ensure_action(action)
		for keycode: Key in KEY_BINDINGS[action]:
			var event := InputEventKey.new()
			# Physical keys keep WASD in place on non-QWERTY layouts.
			event.physical_keycode = keycode
			InputMap.action_add_event(action, event)
	for action: StringName in MOUSE_BINDINGS:
		_ensure_action(action)
		for button: MouseButton in MOUSE_BINDINGS[action]:
			var event := InputEventMouseButton.new()
			event.button_index = button
			InputMap.action_add_event(action, event)


func _ensure_action(action: StringName) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
