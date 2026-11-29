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
	var station := get_tree().current_scene
	player = station.player
	await _shot("11_station_arrival")

	var bag_at: Vector3 = station.money_bags[0].global_position
	await _aim(player, Vector3(bag_at.x - 0.5, 0.05, bag_at.z + 1.7), bag_at + Vector3(0.0, 0.25, 0.0))
	await _shot("12_money_bag")
	_press_key(KEY_E)
	await _frames(4 * FPS)

	_place(player, Vector3(0.0, 0.05, -5.0), 0.0, 0.0)
	await _shot("13_store")

	await _face_offer(station, player, &"coal")
	await _shot("14_buy_prompt")
	_press_key(KEY_E)
	await _frames(5)
	_press_key(KEY_E)
	await _frames(5)
	await _face_offer(station, player, &"bandage")
	_press_key(KEY_E)
	await _frames(5)
	await _face_offer(station, player, &"sword")
	_press_key(KEY_E)
	await _shot("15_not_enough_money")
	await _frames(4 * FPS)

	_press_key(KEY_2)
	var firebox_at: Vector3 = station.railcar.firebox.global_position
	await _aim(player, Vector3(firebox_at.x + 0.5, 0.05, firebox_at.z - 2.2), firebox_at + Vector3(0.0, 0.3, 0.0))
	await _shot("16_firebox")
	_press_key(KEY_E)
	await _shot("17_fuel_loaded")
	await _frames(4 * FPS)

	_place(player, Vector3(-3.0, 0.05, 5.0), 0.0, -0.75)
	await _frames(5)
	_press_key(KEY_G)
	await _shot("18_dropped_item")

	# Nose against the store wall: the held item must not poke through it.
	_press_key(KEY_1)
	_place(player, Vector3(-6.36, 0.05, -10.0), -PI / 2.0 + 0.6, 0.0)
	await _shot("19_item_at_wall")

	_press_key(KEY_ESCAPE)
	await _shot("20_pause_menu")

	get_tree().quit()


func _place(player: Player, at: Vector3, yaw: float, pitch: float) -> void:
	player.teleport(at)
	player.yaw = yaw
	player.pitch = pitch


## Stands the player at `from`, looking at `target`.
func _aim(player: Player, from: Vector3, target: Vector3) -> void:
	player.teleport(from)
	await _frames(8)
	var direction := (target - player.eye_transform().origin).normalized()
	player.yaw = atan2(-direction.x, -direction.z)
	player.pitch = asin(direction.y)
	await _frames(3)


func _face_offer(station: Node3D, player: Player, id: StringName) -> void:
	var at: Vector3 = station.offers[id].global_position
	await _aim(player, Vector3(at.x, 0.05, at.z + 1.9), at + Vector3(0.0, 0.5, 0.0))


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
