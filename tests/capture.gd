extends Node
## Renders reference screenshots of the lobby flow. Needs a display, e.g.:
##
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 \
##       --fixed-fps 60 --path . res://tests/capture.tscn -- --out=/tmp/shots

const FPS := 60

var _out := "user://screenshots"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	Game.pause_on_focus_loss = false
	Settings.persist = false
	await get_tree().process_frame
	get_tree().current_scene = null
	# Software rendering is slow, so only draw the frames that get saved.
	RenderingServer.render_loop_enabled = false

	await Game.return_to_lobby()
	var lobby := get_tree().current_scene
	var player: Player = lobby.player
	await _frames(30)
	await _shot("01_spawn")

	_place(player, Vector3(0.0, 0.05, -3.0), 0.0, 0.12)
	await _shot("02_platform")

	_place(player, Vector3(-8.2, 1.05, -13.2), -1.2, 0.05)
	await _shot("03_portal_row")

	_place(player, Vector3(0.0, 1.05, -13.0), PI, 0.05)
	await _shot("04_town_from_platform")

	_place(player, Vector3(13.0, 0.05, -15.5), -0.5, 0.0)
	await _shot("05_railcar")

	var house: Node3D = get_tree().get_nodes_in_group(&"houses")[0]
	var size: Vector3 = house.get_meta(&"size")
	var doorstep := house.global_transform * Vector3(0.0, 0.05, size.z / 2.0 + 2.2)
	var inward := (house.global_position - doorstep).normalized()
	_place(player, doorstep, atan2(-inward.x, -inward.z), 0.0)
	await _frames(5)
	_press_key(KEY_E)
	await _shot("06_locked_door")
	# Let the message fade before the next shots.
	await _frames(4 * FPS)

	_place(player, Vector3(2.7, 0.05, 5.2), -0.53, 0.0)
	await _shot("07_notice_board")

	var portal: PartyPortal = lobby.portals[1]
	_place(player, portal.exit_position(), 0.0, 0.0)
	await _frames(5)
	Input.action_press(&"move_forward")
	await _frames(30)
	Input.action_release(&"move_forward")
	# Wait for the view to finish turning toward the square.
	await _frames(40)
	await _shot("08_party_size")

	_press_key(KEY_3)
	await _shot("09_waiting")

	_press_key(KEY_ENTER)
	await _frames(40)
	await _shot("10_countdown")

	for i in 10 * FPS:
		if Game.is_in_run() and not Game.is_changing_scene():
			break
		await get_tree().physics_frame
	await _frames(20)
	await _shot("11_station")

	_press_key(KEY_ESCAPE)
	await _shot("12_pause_menu")

	get_tree().quit()


func _place(player: Player, at: Vector3, yaw: float, pitch: float) -> void:
	player.teleport(at)
	player.yaw = yaw
	player.pitch = pitch


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	await _frames(6)
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	var path := _out.path_join(shot_name + ".png")
	var error := image.save_png(path)
	print("saved " if error == OK else "FAILED ", path)


func _press_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
