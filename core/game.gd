extends Node
## Scene flow, run state, pause menu and mouse-cursor ownership.

signal notice_posted(text: String)
signal scene_changed(path: String)

const LOBBY_SCENE := "res://lobby/lobby.tscn"
const RUN_SCENE := "res://run/leg.tscn"
const LOCAL_PLAYER_ID := 1
const FADE_TIME := 0.35

## The run in progress, or null while in the lobby.
var run: RunState = null
var pause_on_focus_loss := true
## Levels fill their zones with enemies. Tests of other things switch this off.
var enemies_enabled := true

var _cursor_holders := {}
var _changing_scene := false
var _fade: ColorRect
var _pause_menu: PauseMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var overlay := CanvasLayer.new()
	overlay.layer = 100
	add_child(overlay)
	_pause_menu = PauseMenu.new()
	_pause_menu.visible = false
	overlay.add_child(_pause_menu)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(_fade)
	_apply_mouse_mode()


func is_in_run() -> bool:
	return run != null


func is_changing_scene() -> bool:
	return _changing_scene


func start_run(config: RunConfig) -> void:
	if _changing_scene:
		return
	run = RunState.new(config)
	await _change_scene(RUN_SCENE)


## The current run, or a fresh solo run when a level is opened on its own.
func ensure_run() -> RunState:
	if run == null:
		var config := RunConfig.new()
		config.member_ids = PackedInt32Array([LOCAL_PLAYER_ID])
		run = RunState.new(config)
	return run


func return_to_lobby() -> void:
	if _changing_scene:
		return
	run = null
	await _change_scene(LOBBY_SCENE)


## Shows a short message on the local player's HUD.
func notify(text: String) -> void:
	notice_posted.emit(text)


# --- Cursor ownership -------------------------------------------------------
# The mouse stays captured for looking around unless some UI holds the cursor.

func hold_cursor(reason: StringName) -> void:
	_cursor_holders[reason] = true
	_apply_mouse_mode()


func release_cursor(reason: StringName) -> void:
	_cursor_holders.erase(reason)
	_apply_mouse_mode()


func is_cursor_free() -> bool:
	return not _cursor_holders.is_empty()


func _apply_mouse_mode() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_cursor_free() else Input.MOUSE_MODE_CAPTURED


# --- Pause ------------------------------------------------------------------

func is_paused() -> bool:
	return get_tree().paused


func set_paused(paused: bool) -> void:
	if paused and _changing_scene:
		return
	get_tree().paused = paused
	_pause_menu.visible = paused
	if paused:
		hold_cursor(&"pause")
	else:
		release_cursor(&"pause")


func quit_game() -> void:
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"toggle_fullscreen"):
		Settings.set_fullscreen(not Settings.fullscreen)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not is_cursor_free():
		# Browsers and some window managers drop the capture; a click restores it.
		_apply_mouse_mode()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and pause_on_focus_loss and is_inside_tree():
		set_paused(true)


func _change_scene(path: String) -> void:
	_changing_scene = true
	set_paused(false)
	await _fade_to(1.0)
	_cursor_holders.clear()
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("Could not load scene %s (error %d)" % [path, error])
	# The swap happens at the end of the frame; wait until the new scene is in.
	await get_tree().process_frame
	await get_tree().process_frame
	_apply_mouse_mode()
	scene_changed.emit(path)
	await _fade_to(0.0)
	_changing_scene = false


func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", alpha, FADE_TIME)
	await tween.finished
