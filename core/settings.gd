extends Node
## Player preferences, persisted to user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"
const SECTION := "settings"
const SENSITIVITY_RANGE := Vector2(0.2, 3.0)
const FOV_RANGE := Vector2(60.0, 110.0)

var mouse_sensitivity := 1.0
var fov := 80.0
var fullscreen := false

## Tests turn this off so they never touch the player's real settings file.
var persist := true


func _ready() -> void:
	load_settings()
	_apply_window_mode()


func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = clampf(value, SENSITIVITY_RANGE.x, SENSITIVITY_RANGE.y)
	_commit()


func set_fov(value: float) -> void:
	fov = clampf(value, FOV_RANGE.x, FOV_RANGE.y)
	_commit()


func set_fullscreen(value: bool) -> void:
	fullscreen = value
	_apply_window_mode()
	_commit()


func load_settings() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	mouse_sensitivity = clampf(
		float(file.get_value(SECTION, "mouse_sensitivity", mouse_sensitivity)),
		SENSITIVITY_RANGE.x, SENSITIVITY_RANGE.y)
	fov = clampf(float(file.get_value(SECTION, "fov", fov)), FOV_RANGE.x, FOV_RANGE.y)
	fullscreen = bool(file.get_value(SECTION, "fullscreen", fullscreen))


func _commit() -> void:
	changed.emit()
	if not persist:
		return
	var file := ConfigFile.new()
	file.set_value(SECTION, "mouse_sensitivity", mouse_sensitivity)
	file.set_value(SECTION, "fov", fov)
	file.set_value(SECTION, "fullscreen", fullscreen)
	file.save(PATH)


func _apply_window_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
