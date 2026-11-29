class_name PortalUi
extends CanvasLayer
## On-screen controls while the local player stands in a portal: the Leave
## button at the top, the party-size picker and the start countdown.

signal leave_requested
signal capacity_requested(count: int)
signal start_requested

var _portal: PartyPortal
var _player_id := 0
var _root: Control
var _leave: Button
var _title: Label
var _status: Label
var _sizes: HBoxContainer
var _start: Button
var _hint: Label


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	add_child(_root)

	_leave = UiKit.button("Leave portal  [L]", Vector2(240, 48))
	_leave.anchor_left = 0.5
	_leave.anchor_right = 0.5
	_leave.offset_left = -120.0
	_leave.offset_right = 120.0
	_leave.offset_top = 18.0
	_leave.offset_bottom = 66.0
	_leave.pressed.connect(func() -> void: leave_requested.emit())
	_root.add_child(_leave)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var panel := UiKit.panel()
	panel.custom_minimum_size = Vector2(460, 0)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 14)
	panel.add_child(column)

	_title = UiKit.label("", 26, UiKit.ACCENT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)

	_status = UiKit.label("", 20)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_status)

	_sizes = HBoxContainer.new()
	_sizes.alignment = BoxContainer.ALIGNMENT_CENTER
	_sizes.add_theme_constant_override(&"separation", 12)
	column.add_child(_sizes)
	for count in range(1, PartyPortal.MAX_PARTY_SIZE + 1):
		var button := UiKit.button(str(count), Vector2(84, 64))
		button.add_theme_font_size_override(&"font_size", 28)
		button.pressed.connect(func() -> void: capacity_requested.emit(count))
		_sizes.add_child(button)

	_start = UiKit.button("Start now  [Enter]")
	_start.pressed.connect(func() -> void: start_requested.emit())
	column.add_child(_start)

	_hint = UiKit.label("", 15, UiKit.MUTED)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_hint)


func _exit_tree() -> void:
	Game.release_cursor(&"portal")


func is_open() -> bool:
	return _portal != null


func bind(portal: PartyPortal, player_id: int) -> void:
	unbind()
	_portal = portal
	_player_id = player_id
	_portal.changed.connect(_refresh)
	_root.visible = true
	Game.hold_cursor(&"portal")
	_refresh()


func unbind() -> void:
	if _portal == null:
		return
	_portal.changed.disconnect(_refresh)
	_portal = null
	_root.visible = false
	Game.release_cursor(&"portal")


func _unhandled_key_input(event: InputEvent) -> void:
	if _portal == null or not event.is_pressed() or event.is_echo():
		return
	var key := event as InputEventKey
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code == KEY_L:
		leave_requested.emit()
	elif code == KEY_ENTER or code == KEY_KP_ENTER:
		if _start.visible:
			start_requested.emit()
	elif code >= KEY_1 and code <= KEY_4:
		if _sizes.visible:
			capacity_requested.emit(code - KEY_0)
	else:
		return
	get_viewport().set_input_as_handled()


func _refresh() -> void:
	var owns := _portal.is_owner(_player_id)
	_title.text = "Portal %d" % _portal.portal_number
	_sizes.visible = _portal.state == PartyPortal.State.CONFIGURING and owns
	_start.visible = _portal.state == PartyPortal.State.WAITING and owns
	_leave.disabled = _portal.state == PartyPortal.State.LAUNCHED
	match _portal.state:
		PartyPortal.State.CONFIGURING:
			_status.text = "How many players?" if owns else "The owner is choosing the party size..."
			_hint.text = "Click a number or press 1-4."
		PartyPortal.State.WAITING:
			_status.text = "%d / %d players - waiting for more" % [_portal.members.size(), _portal.capacity]
			_hint.text = "Hold the right mouse button to look around."
		PartyPortal.State.COUNTDOWN:
			_status.text = "Starting in %d..." % _portal.seconds_left()
			_hint.text = "Press Leave at the top to cancel."
		PartyPortal.State.LAUNCHED:
			_status.text = "Departing..."
			_hint.text = ""
		_:
			_status.text = ""
			_hint.text = ""
