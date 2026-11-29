class_name Hud
extends CanvasLayer
## Local player's heads-up display: crosshair, interact prompt, stamina, messages.

const TOAST_TIME := 3.0
const STAMINA_HIDE_DELAY := 1.2

var _root: Control
var _crosshair: ColorRect
var _prompt: Label
var _toast: Label
var _location: Label
var _stamina: ProgressBar
var _money: Label
var _drive: Label
var _health: ProgressBar
var _health_text: Label
## One line above the hotbar: ammo, or what is being carried.
var _status: Label
var _hurt: ColorRect
var _hotbar: HBoxContainer
var _slots: Array[PanelContainer] = []
var _slot_labels: Array[Label] = []
var _slot_style := UiKit.panel_style(Color(0.06, 0.06, 0.08, 0.72), 8, 8)
var _selected_style := UiKit.panel_style(Color(0.16, 0.13, 0.1, 0.9), 8, 8)
var _state: PlayerState
var _player: Player
var _toast_left := 0.0
var _stamina_full_for := STAMINA_HIDE_DELAY


func _ready() -> void:
	# Keeps running while paused so the crosshair hides under the pause menu.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_crosshair = ColorRect.new()
	_crosshair.color = Color(1.0, 1.0, 1.0, 0.85)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.offset_left = -2.0
	_crosshair.offset_right = 2.0
	_crosshair.offset_top = -2.0
	_crosshair.offset_bottom = 2.0
	_root.add_child(_crosshair)

	_prompt = _wide_label(0.5, 28.0, 20, UiKit.TEXT)
	_toast = _wide_label(0.74, 0.0, 22, UiKit.ACCENT)
	_toast.modulate.a = 0.0

	_location = UiKit.label("", 16, UiKit.MUTED)
	_location.add_theme_constant_override(&"outline_size", 4)
	_location.position = Vector2(24.0, 16.0)
	_location.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_location)

	_stamina = ProgressBar.new()
	_stamina.show_percentage = false
	_stamina.max_value = Player.MAX_STAMINA
	_stamina.value = Player.MAX_STAMINA
	_stamina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamina.anchor_top = 1.0
	_stamina.anchor_bottom = 1.0
	_stamina.offset_left = 24.0
	_stamina.offset_right = 244.0
	_stamina.offset_top = -38.0
	_stamina.offset_bottom = -26.0
	_stamina.add_theme_stylebox_override(&"background", _bar_style(Color(0.0, 0.0, 0.0, 0.55)))
	_stamina.add_theme_stylebox_override(&"fill", _bar_style(Color(0.95, 0.8, 0.35)))
	_stamina.modulate.a = 0.0
	_root.add_child(_stamina)

	_health = ProgressBar.new()
	_health.show_percentage = false
	_health.max_value = PlayerState.MAX_HEALTH
	_health.value = PlayerState.MAX_HEALTH
	_health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health.anchor_top = 1.0
	_health.anchor_bottom = 1.0
	_health.offset_left = 24.0
	_health.offset_right = 244.0
	_health.offset_top = -68.0
	_health.offset_bottom = -46.0
	_health.add_theme_stylebox_override(&"background", _bar_style(Color(0.0, 0.0, 0.0, 0.55)))
	_health.add_theme_stylebox_override(&"fill", _bar_style(Color(0.75, 0.16, 0.13)))
	_health.visible = false
	_root.add_child(_health)
	_health_text = UiKit.label("", 15)
	_health_text.add_theme_constant_override(&"outline_size", 4)
	_health_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_health_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_health_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_health.add_child(_health_text)

	_status = _wide_label(1.0, -126.0, 18, UiKit.TEXT)

	# Flashes red when the player is hurt.
	_hurt = ColorRect.new()
	_hurt.color = Color(0.7, 0.0, 0.0)
	_hurt.modulate.a = 0.0
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hurt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_hurt)

	_money = UiKit.label("", 28, UiKit.ACCENT)
	_money.add_theme_constant_override(&"outline_size", 6)
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_money.anchor_left = 1.0
	_money.anchor_right = 1.0
	_money.offset_left = -260.0
	_money.offset_right = -24.0
	_money.offset_top = 12.0
	_money.offset_bottom = 50.0
	_money.visible = false
	_root.add_child(_money)

	_selected_style.border_color = UiKit.ACCENT
	_selected_style.set_border_width_all(2)
	_hotbar = HBoxContainer.new()
	_hotbar.alignment = BoxContainer.ALIGNMENT_CENTER
	_hotbar.add_theme_constant_override(&"separation", 8)
	_hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hotbar.anchor_right = 1.0
	_hotbar.anchor_top = 1.0
	_hotbar.anchor_bottom = 1.0
	_hotbar.offset_top = -92.0
	_hotbar.offset_bottom = -24.0
	_hotbar.visible = false
	_root.add_child(_hotbar)
	for i in Inventory.SIZE:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(128.0, 68.0)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(column)
		column.add_child(UiKit.label(str(i + 1), 13, UiKit.MUTED))
		var title := UiKit.label("", 16)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(title)
		_hotbar.add_child(slot)
		_slots.append(slot)
		_slot_labels.append(title)

	# Destination, speed and fuel, shown while riding the railcar.
	_drive = UiKit.label("", 18)
	_drive.add_theme_constant_override(&"outline_size", 5)
	_drive.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_drive.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_drive.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive.anchor_left = 1.0
	_drive.anchor_right = 1.0
	_drive.anchor_top = 1.0
	_drive.anchor_bottom = 1.0
	_drive.offset_left = -330.0
	_drive.offset_right = -24.0
	_drive.offset_top = -130.0
	_drive.offset_bottom = -28.0
	_drive.visible = false
	_root.add_child(_drive)

	Game.notice_posted.connect(show_toast)


func bind(player: Player) -> void:
	_player = player
	player.stamina_changed.connect(_on_stamina_changed)
	player.focus_changed.connect(_on_focus_changed)
	player.hurt.connect(_on_hurt)


## Shows the wallet and hotbar of a player who is in a run.
func bind_state(state: PlayerState) -> void:
	_state = state
	_money.visible = true
	_hotbar.visible = true
	state.money_changed.connect(_on_money_changed)
	state.inventory.changed.connect(_refresh_hotbar)
	_on_money_changed(state.money)
	_refresh_hotbar()
	_health.visible = true
	state.health_changed.connect(_on_health_changed)
	_on_health_changed(state.health)


func money_text() -> String:
	return _money.text


func health_text() -> String:
	return _health_text.text


## The line above the hotbar: ammo, or what is being carried.
func status_text() -> String:
	return _status.text


## How strongly the screen is flashing red, 0 to 1.
func hurt_flash() -> float:
	return _hurt.modulate.a


func slot_text(index: int) -> String:
	return _slot_labels[index].text


func drive_text() -> String:
	return _drive.text if _drive.visible else ""


func location_text() -> String:
	return _location.text


func set_location(text: String) -> void:
	_location.text = text


func show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	_toast_left = TOAST_TIME


func toast_text() -> String:
	return _toast.text if _toast_left > 0.0 else ""


func _process(delta: float) -> void:
	# The crosshair only makes sense while the mouse steers the camera.
	var aiming := not Game.is_cursor_free()
	_crosshair.visible = aiming
	_prompt.visible = aiming

	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.modulate.a = clampf(_toast_left / 0.4, 0.0, 1.0)

	if _stamina.value >= _stamina.max_value:
		_stamina_full_for += delta
	else:
		_stamina_full_for = 0.0
	var target_alpha := 0.0 if _stamina_full_for >= STAMINA_HIDE_DELAY else 1.0
	_stamina.modulate.a = move_toward(_stamina.modulate.a, target_alpha, delta * 4.0)

	var car: Railcar = null
	if _player != null and Game.run != null:
		car = _player.carrier as Railcar
	_drive.visible = car != null
	if car != null:
		_drive.text = "%s\n%s\nFuel %d%%" % [
			car.destination_text(), car.speed_text(), roundi(Game.run.fuel * 100.0)]

	_hurt.modulate.a = move_toward(_hurt.modulate.a, 0.0, delta * 1.6)
	var status := _status_line()
	if _status.text != status:
		_status.text = status


func _status_line() -> String:
	if _player == null or _state == null or not _state.is_alive():
		return ""
	if _player.carried_body != null:
		return "Carrying the %s's body  -  [G] put it down" % _player.carried_body.title.to_lower()
	var def := ItemDb.get_def(_player.held_item())
	if def != null and def.ranged:
		return "%s  %d / %d   [R] reload" % [
			def.title, _state.loaded_rounds, _state.inventory.count_of(RunState.AMMO_ITEM)]
	if def != null and def.lights:
		var left := ceili(_state.torch_left)
		@warning_ignore("integer_division")
		return "%s burns for %d:%02d" % [def.title, left / 60, left % 60]
	return ""


func _on_hurt(_amount: float) -> void:
	_hurt.modulate.a = 0.45


func _on_health_changed(health: float) -> void:
	_health.value = health
	_health_text.text = str(ceili(health))


func _on_stamina_changed(value: float) -> void:
	_stamina.value = value


func _on_focus_changed(prompt: String) -> void:
	_prompt.text = "" if prompt.is_empty() else "[E] %s" % prompt


func _on_money_changed(money: int) -> void:
	_money.text = "$%d" % money


func _refresh_hotbar() -> void:
	var inventory := _state.inventory
	for i in Inventory.SIZE:
		var count := inventory.count_at(i)
		var text := ItemDb.title(inventory.id_at(i))
		if count > 1:
			text += " x%d" % count
		_slot_labels[i].text = text
		_slots[i].add_theme_stylebox_override(&"panel",
			_selected_style if i == inventory.selected else _slot_style)


func _wide_label(anchor_y: float, offset_y: float, size: int, color: Color) -> Label:
	var node := UiKit.label("", size, color)
	node.add_theme_constant_override(&"outline_size", 5)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.anchor_right = 1.0
	node.anchor_top = anchor_y
	node.anchor_bottom = anchor_y
	node.offset_top = offset_y
	node.offset_bottom = offset_y + 32.0
	_root.add_child(node)
	return node


func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	return style
