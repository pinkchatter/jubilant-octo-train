extends Node
## Renders reference screenshots of the whole game flow. Needs a display, e.g.:
##
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 \
##       --fixed-fps 60 --path . res://tests/capture.tscn -- --out=/tmp/shots

const FPS := 60
## A fixed seed, so the track in the pictures is always the same.
const RUN_SEED := 7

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

	await _capture_lobby()
	await _capture_station()
	await _capture_ride()
	await _capture_combat()
	await _capture_bodies()
	await _capture_death()
	get_tree().quit()


func _capture_lobby() -> void:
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

	_place(player, Vector3(13.0, 0.05, -14.5), -0.35, 0.0)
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


func _capture_station() -> void:
	var leg := await _start_run()
	var player: Player = leg.player
	var station: Station = leg.stations[0]
	await _shot("11_station_arrival")

	var bag: MoneyBag = station.money_bags[0]
	await _aim(player, bag.global_position + Vector3(-0.5, 0.05 - Station.BAG_TABLE_HEIGHT, 1.7),
		bag.global_position + Vector3(0.0, 0.25, 0.0))
	await _shot("12_money_bag")
	_press_key(KEY_E)
	await _frames(4 * FPS)

	_place(player, Vector3(0.0, 0.05, -14.0), 0.0, 0.0)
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

	await _aim(player, Vector3(-8.5, 0.05, -7.0), Vector3(-0.5, 1.2, 0.0))
	await _shot("16_railcar")

	await _aim(player, Vector3(-9.0, 0.05, -1.6), Vector3(-3.6, 0.7, 0.0))
	await _shot("17_boarding_steps")


func _capture_ride() -> void:
	var leg := get_tree().current_scene
	var player: Player = leg.player
	var car: Railcar = leg.railcar
	var path: TrackPath = leg.path

	_press_key(KEY_2)
	await _board(leg)
	await _look(player, car.firebox)
	await _shot("18_firebox")
	_press_key(KEY_E)
	await _look(player, car.throttle_lever, 0.3)
	await _shot("19_throttle")
	_press_key(KEY_E)
	_face_along(player, car, 1.0)
	player.pitch = -0.12
	await _frames(11 * FPS)
	await _shot("20_riding")

	var curve: TrackPiece = null
	for piece in path.pieces:
		if piece.turn != 0.0 and curve == null:
			curve = piece
	car.place_at(curve.offset + 20.0)
	await _board(leg)
	player.pitch = -0.12
	await _frames(9 * FPS)
	await _shot("21_curve")
	player.yaw += 2.4
	player.pitch = -0.2
	await _shot("22_looking_back")

	var pile: Diggable = leg.rubble[0]
	car.place_at(pile.get_meta(&"distance") - 45.0)
	await _board(leg)
	player.pitch = -0.15
	await _until(func() -> bool: return not car.throttle, 12.0)
	await _shot("23_rubble_ahead")
	await _frames(4 * FPS)
	_press_key(KEY_1)
	await _aim(player, pile.to_global(Vector3(-1.2, 0.05, 3.0)), pile.to_global(Vector3(0.0, 0.5, 0.0)))
	_press_key(KEY_E)
	await _shot("24_clearing_rubble")
	_press_key(KEY_E)
	await _frames(3)
	_press_key(KEY_E)
	await _frames(4 * FPS)

	var cache: Diggable = leg.caches[0]
	await _aim(player, cache.to_global(Vector3(-0.6, 0.05, 2.2)), cache.to_global(Vector3(0.0, 0.3, 0.0)))
	await _shot("25_buried_cache")
	_press_key(KEY_E)
	await _frames(3)
	_press_key(KEY_E)
	await _shot("26_cache_dug_up")
	await _frames(4 * FPS)

	var barn: Node3D = null
	for pickup in leg.loot:
		if pickup.item_id == &"plank" and barn == null:
			barn = pickup.get_parent()
	await _aim(player, barn.to_global(Vector3(2.5, 0.05, 8.5)), barn.to_global(Vector3(0.0, 1.4, 0.0)))
	await _shot("27_barn")

	var stop: float = path.pieces[-1].feature_distance()
	car.place_at(stop - 110.0)
	await _board(leg)
	player.pitch = -0.1
	car.set_throttle(true)
	await _until(func() -> bool: return stop - car.distance < 60.0, 15.0)
	await _shot("28_station_two_ahead")
	await _until(func() -> bool: return stop - car.distance < 17.0, 15.0)
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 6.0)
	player.yaw = car.global_rotation.y + 0.5
	await _shot("29_arrived")
	await _frames(4 * FPS)

	var station: Station = leg.stations[1]
	player.teleport(station.to_global(Vector3(0.0, 0.05, -14.0)))
	player.yaw = station.global_rotation.y
	player.pitch = 0.0
	await _shot("30_station_two_store")

	_press_key(KEY_ESCAPE)
	await _shot("31_pause_menu")
	_press_key(KEY_ESCAPE)
	await _frames(5)


func _capture_combat() -> void:
	var leg := await _start_run(true)
	var player: Player = leg.player
	var state := player.state
	var inventory := state.inventory
	var field := Vector3(40.0, 0.05, 30.0)
	_place(player, field, -PI / 2.0, -0.05)
	await _frames(10)

	for at: Vector3 in [Vector3(9.0, 0.0, -1.5), Vector3(10.5, 0.0, 1.0), Vector3(12.0, 0.0, -0.4), Vector3(13.5, 0.0, 2.2)]:
		leg.spawn_enemy(&"husk", field + at - Vector3(0.0, 0.05, 0.0))
	await _frames(2 * FPS)
	await _shot("32_husks_coming")

	await _until(func() -> bool: return state.health < 100.0, 10.0)
	var nearest: Enemy = _nearest_enemy(leg, player)
	await _look_point(player, nearest.aim_point())
	Input.action_press(&"attack")
	await _frames(12)
	Input.action_release(&"attack")
	await _shot("33_fighting")
	for enemy: Enemy in leg.enemies.duplicate():
		if enemy.def.id == &"husk" and enemy.global_position.distance_to(player.global_position) < 20.0:
			enemy.take_damage(100.0, player)
	player.pitch = -0.35
	await _shot("34_coins")
	await _frames(4 * FPS)

	inventory.add(&"torch")
	inventory.add(&"revolver")
	inventory.add(&"ammo", 12)
	state.set_loaded_rounds(6)
	state.heal(100.0)
	_place(player, field + Vector3(0.0, 0.0, 25.0), -PI / 2.0, -0.05)
	_press_key(KEY_2)
	for at: Vector3 in [Vector3(12.0, 0.0, -2.0), Vector3(13.0, 0.0, 1.5), Vector3(15.0, 0.0, 0.0)]:
		leg.spawn_enemy(&"fog_wolf", player.global_position + at - Vector3(0.0, 0.05, 0.0))
	await _frames(int(2.5 * FPS))
	await _look_point(player, _nearest_enemy(leg, player).aim_point())
	await _shot("35_wolves_fear_the_torch")

	_press_key(KEY_3)
	await _frames(5)
	await _shot("36_revolver")
	for enemy: Enemy in leg.enemies.duplicate():
		if enemy.def.id == &"fog_wolf" and enemy.global_position.distance_to(player.global_position) < 30.0:
			enemy.take_damage(100.0, player)
	await _frames(4 * FPS)


func _capture_bodies() -> void:
	var leg := get_tree().current_scene
	var player: Player = leg.player
	var car: Railcar = leg.railcar
	var state := player.state
	var path: TrackPath = leg.path

	# The pack at the water tower, as the zone spawned it.
	var alpha: Enemy = null
	for enemy: Enemy in leg.enemies:
		if enemy.def.id == &"alpha_wolf":
			alpha = enemy
	var toward_track := path.transform_at(path.closest_distance(alpha.global_position)).origin - alpha.global_position
	_press_key(KEY_1)
	await _aim(player, alpha.global_position + toward_track.normalized() * 11.0 + Vector3(0.0, 0.05, 0.0), alpha.aim_point())
	await _shot("37_alpha_pack")

	var spot := alpha.global_position
	for enemy: Enemy in leg.enemies.duplicate():
		if enemy.global_position.distance_to(spot) < 15.0:
			if enemy.def.id == &"alpha_wolf":
				enemy.take_damage(200.0, player)
			else:
				enemy.queue_free()
				leg.enemies.erase(enemy)
	state.heal(100.0)
	await _frames(5)
	var body: Body = get_tree().get_nodes_in_group(&"bodies")[0]
	await _aim(player, body.global_position + toward_track.normalized() * 3.2 + Vector3(0.0, 0.05, 0.0),
		body.global_position + Vector3(0.0, 0.3, 0.0))
	await _shot("38_body")
	_press_key(KEY_E)
	await _frames(5)
	player.pitch = -0.1
	await _shot("39_carrying")

	# Onto the flatbed, tied down with a rope.
	car.place_at(100.0)
	player.teleport(car.to_global(Vector3(-0.6, Railcar.DECK_TOP + 0.02, 0.0)))
	_face_along(player, car, -1.0)
	await _frames(8)
	_press_key(KEY_G)
	await _frames(5)
	state.inventory.remove_at(1)
	state.inventory.add(&"rope")
	_press_key(KEY_2)
	player.teleport(car.to_global(Vector3(0.4, Railcar.DECK_TOP + 0.02, 0.0)))
	await _frames(8)
	await _look(player, body, 0.25)
	await _shot("40_body_on_flatbed")
	Input.action_press(&"attack")
	await _frames(4)
	Input.action_release(&"attack")
	await _shot("41_tied_down")
	await _frames(4 * FPS)

	# The bounty office at Station 1.
	var square: BountySquare = leg.stations[0].bounty
	await _aim(player, square.global_position + Vector3(4.5, 0.05, 3.5), square.global_position + Vector3(0.0, 1.0, -1.0))
	await _shot("42_bounty_office")
	await _look(player, body, 0.25)
	player.teleport(car.to_global(Vector3(-0.3, Railcar.DECK_TOP + 0.02, 0.0)))
	await _frames(8)
	await _look(player, body, 0.25)
	_press_key(KEY_E)
	await _frames(5)
	_place(player, square.global_position + Vector3(0.0, 0.05, 1.1), 0.0, -0.3)
	await _frames(8)
	_press_key(KEY_G)
	await _frames(30)
	await _shot("43_bounty_paid")
	await _frames(4 * FPS)


func _capture_death() -> void:
	var leg := get_tree().current_scene
	var player: Player = leg.player
	var field := Vector3(40.0, 0.05, 30.0)
	_place(player, field, -PI / 2.0, 0.0)
	player.state.take_damage(player.state.health - 5.0)
	leg.spawn_enemy(&"husk", field + Vector3(2.5, -0.05, 0.3))
	leg.spawn_enemy(&"husk", field + Vector3(3.5, -0.05, -1.0))
	await _until(func() -> bool: return not player.state.is_alive(), 8.0)
	await _frames(50)
	await _shot("44_run_over")


func _nearest_enemy(leg: Node3D, player: Player) -> Enemy:
	var nearest: Enemy = null
	for enemy: Enemy in leg.enemies:
		if nearest == null or (enemy.global_position.distance_to(player.global_position)
				< nearest.global_position.distance_to(player.global_position)):
			nearest = enemy
	return nearest


func _look_point(player: Player, point: Vector3) -> void:
	var direction := (point - player.eye_transform().origin).normalized()
	player.yaw = atan2(-direction.x, -direction.z)
	player.pitch = asin(direction.y)
	await _frames(2)


func _start_run(with_enemies := false) -> Node3D:
	var config := RunConfig.new()
	config.member_ids = PackedInt32Array([Game.LOCAL_PLAYER_ID])
	config.run_seed = RUN_SEED
	Game.enemies_enabled = with_enemies
	await Game.start_run(config)
	Game.enemies_enabled = true
	await _frames(30)
	return get_tree().current_scene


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


func _face_offer(station: Station, player: Player, id: StringName) -> void:
	var offer: ShopOffer = station.offers[id]
	await _aim(player, offer.to_global(Vector3(0.0, 0.05 - Station.COUNTER_HEIGHT, 1.9)),
		offer.to_global(Vector3(0.0, 0.5, 0.0)))


## Puts the player on the railcar's driving spot, facing the front.
func _board(leg: Node3D) -> void:
	var car: Railcar = leg.railcar
	var player: Player = leg.player
	player.teleport(car.to_global(Railcar.DRIVER_SPOT + Vector3(0.0, 0.02, 0.0)))
	_face_along(player, car, 1.0)
	await _frames(6)


func _face_along(player: Player, car: Railcar, way: float) -> void:
	player.yaw = car.global_rotation.y - way * PI / 2.0
	player.pitch = 0.0


func _look(player: Player, target: Node3D, lift := 0.0) -> void:
	var direction := (target.global_position + Vector3(0.0, lift, 0.0)
		- player.eye_transform().origin).normalized()
	player.yaw = atan2(-direction.x, -direction.z)
	player.pitch = asin(direction.y)
	await _frames(3)


func _until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * FPS):
		if condition.call():
			return true
		await get_tree().physics_frame
	return condition.call()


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
