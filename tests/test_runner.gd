extends Node
## Headless end-to-end checks for the lobby, driven through real input.
##
##   godot --headless --fixed-fps 60 --path . res://tests/test_runner.tscn
##
## Exits with code 0 when every check passes, 1 otherwise.

const FPS := 60

var _checks := 0
var _failures: Array[String] = []
var _notices: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.pause_on_focus_loss = false
	Settings.persist = false
	Game.notice_posted.connect(func(text: String) -> void: _notices.append(text))
	await get_tree().process_frame
	# Stop being the "current scene" so scene changes do not free the runner.
	get_tree().current_scene = null

	await _test_portal_rules()
	await _test_movement()
	await _test_world()
	await _test_portal_flow()
	await _test_pause()

	print("\n%d checks, %d failed" % [_checks, _failures.size()])
	for failure in _failures:
		print("  FAILED: ", failure)
	get_tree().quit(1 if _failures.size() > 0 else 0)


# --- Portal state machine, with several simulated players --------------------

func _test_portal_rules() -> void:
	print("portal rules")
	var portal := PartyPortal.new()
	add_child(portal)
	var launches: Array[RunConfig] = []
	portal.launched.connect(func(config: RunConfig) -> void: launches.append(config))

	_check(portal.state == PartyPortal.State.EMPTY, "portal starts empty")
	_check(portal.request_enter(1), "first player may enter")
	_check(portal.state == PartyPortal.State.CONFIGURING and portal.is_owner(1),
		"first player owns the portal and chooses the size")
	_check(not portal.request_enter(2), "portal is reserved while the owner chooses")
	_check(not portal.request_set_capacity(2, 2), "only the owner may pick the size")
	_check(not portal.request_set_capacity(1, 0) and not portal.request_set_capacity(1, 5),
		"party size must be 1 to 4")
	_check(portal.request_set_capacity(1, 3) and portal.capacity == 3, "owner picks 3 players")
	_check(portal.state == PartyPortal.State.WAITING, "portal waits for more players")
	_check(not portal.request_set_capacity(1, 2), "size cannot be changed afterwards")
	_check(portal.request_enter(2) and portal.state == PartyPortal.State.WAITING,
		"second player joins, still waiting")
	_check(not portal.request_enter(2), "a member cannot join twice")
	_check(not portal.request_start_now(2), "only the owner can start early")
	_check(portal.request_enter(3) and portal.state == PartyPortal.State.COUNTDOWN,
		"third player fills the party and starts the countdown")
	_check(is_equal_approx(portal.time_left, PartyPortal.COUNTDOWN_FULL), "full party counts down from 10")
	_check(not portal.request_enter(4), "a full portal rejects more players")
	_check(portal.request_leave(1) and portal.state == PartyPortal.State.WAITING,
		"someone leaving cancels the countdown")
	_check(portal.owner_id == 2 and portal.members == [2, 3], "ownership passes to the next member")
	_check(portal.request_enter(4) and portal.state == PartyPortal.State.COUNTDOWN,
		"refilled party counts down again")
	await _frames(int(PartyPortal.COUNTDOWN_FULL * FPS) - 30)
	_check(launches.is_empty() and portal.seconds_left() == 1, "no launch before the countdown ends")
	await _frames(40)
	_check(launches.size() == 1 and portal.state == PartyPortal.State.LAUNCHED, "run launches at zero")
	_check(launches.size() == 1 and launches[0].party_size == 3 and launches[0].capacity == 3
		and Array(launches[0].member_ids) == [2, 3, 4], "launch carries the party")
	_check(not portal.request_leave(2) and not portal.request_enter(9), "a launched portal is closed")
	portal.free()

	portal = PartyPortal.new()
	add_child(portal)
	launches.clear()
	portal.launched.connect(func(config: RunConfig) -> void: launches.append(config))
	portal.request_enter(7)
	_check(portal.request_set_capacity(7, 1) and portal.state == PartyPortal.State.COUNTDOWN
		and is_equal_approx(portal.time_left, PartyPortal.COUNTDOWN_SOLO), "solo party starts its countdown at once")
	_check(portal.request_leave(7) and portal.state == PartyPortal.State.EMPTY
		and portal.capacity == 0 and portal.members.is_empty(), "last player leaving resets the portal")
	await _frames(int(PartyPortal.COUNTDOWN_SOLO * FPS) + 20)
	_check(launches.is_empty(), "an abandoned countdown never launches")

	portal.request_enter(1)
	portal.request_set_capacity(1, 4)
	portal.request_enter(2)
	_check(portal.request_start_now(1) and portal.state == PartyPortal.State.COUNTDOWN
		and is_equal_approx(portal.time_left, PartyPortal.COUNTDOWN_FORCED), "owner can start early")
	_check(portal.request_enter(3), "players may still join an early start with free spots")
	await _frames(int(PartyPortal.COUNTDOWN_FORCED * FPS) + 10)
	_check(launches.size() == 1 and launches[0].party_size == 3 and launches[0].capacity == 4,
		"early start launches with whoever is inside")
	portal.free()


# --- Run, jump, look around ---------------------------------------------------

func _test_movement() -> void:
	print("movement")
	var lobby := await _load_lobby()
	var player: Player = lobby.player
	_check(player.is_on_floor(), "player stands on the ground after spawning")
	_check(player.global_position.distance_to(Vector3(0.0, 0.0, 10.0)) < 0.2, "player spawns in the square")
	_check(not Game.is_cursor_free(), "mouse is captured for looking around")

	var start := player.global_position
	await _hold([&"move_forward"], 1.0)
	var walked := start.z - player.global_position.z
	_check(walked > 4.2 and walked < 5.2, "walks forward at about 5 m/s (moved %.2f m)" % walked)
	_check(absf(player.global_position.x - start.x) < 0.01, "walks in a straight line")
	await _frames(20)
	_check(player.velocity.length() < 0.01, "stops when the key is released")

	start = player.global_position
	await _hold([&"move_forward", &"sprint"], 1.0)
	var sprinted := start.z - player.global_position.z
	_check(sprinted > walked + 1.5, "sprints faster than walking (moved %.2f m)" % sprinted)
	_check(player.stamina < Player.MAX_STAMINA - 10.0, "sprinting drains stamina")
	await _frames(20)

	start = player.global_position
	await _hold([&"move_right"], 0.5)
	_check(player.global_position.x - start.x > 1.8, "strafes right")
	await _hold([&"move_left"], 0.5)
	await _hold([&"move_back"], 0.5)
	_check(player.global_position.z - start.z > 1.8, "walks backward")
	await _frames(20)

	var ground := player.global_position.y
	var peak := ground
	Input.action_press(&"jump")
	for i in 90:
		await get_tree().physics_frame
		if i == 2:
			Input.action_release(&"jump")
		peak = maxf(peak, player.global_position.y)
	_check(peak - ground > 1.0 and peak - ground < 1.45, "jumps about 1.2 m high (peak %.2f m)" % (peak - ground))
	_check(player.is_on_floor() and absf(player.global_position.y - ground) < 0.02, "lands back on the ground")

	await _frames(int(Player.STAMINA_REGEN_DELAY * FPS) + 120)
	_check(player.stamina > Player.MAX_STAMINA - 1.0, "stamina recovers at rest")

	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(200.0, -100.0)
	Input.parse_input_event(motion)
	await _frames(3)
	_check(player.yaw < -0.3 and player.pitch > 0.15, "mouse turns the view right and up")
	player.add_look(Vector2(0.0, -100.0))
	_check(is_equal_approx(player.pitch, Player.MAX_PITCH), "view cannot flip over the top")

	player.yaw = PI / 2.0
	player.pitch = 0.0
	start = player.global_position
	await _hold([&"move_forward"], 0.5)
	_check(start.x - player.global_position.x > 1.8 and absf(player.global_position.z - start.z) < 0.05,
		"forward follows the direction the player faces")

	player.teleport(Vector3(0.0, -40.0, 0.0))
	await _frames(5)
	_check(player.global_position.distance_to(Vector3(0.0, 0.0, 10.0)) < 0.5, "falling out of the world respawns the player")


# --- Town layout, stairs, locked houses, bounds --------------------------------

func _test_world() -> void:
	print("world")
	var lobby := await _load_lobby()
	var player: Player = lobby.player

	var portals: Array[PartyPortal] = lobby.portals
	_check(portals.size() == 4, "there are four portals")
	var in_a_row := true
	for i in range(1, portals.size()):
		var step := portals[i].position - portals[i - 1].position
		in_a_row = in_a_row and step.is_equal_approx(Vector3(lobby.PORTAL_SPACING, 0.0, 0.0))
	_check(in_a_row, "portals stand in one evenly spaced row")
	_check(is_equal_approx(portals[0].position.y, lobby.DECK_TOP), "portals stand on the raised platform")

	player.teleport(Vector3(0.0, 0.05, -9.0))
	player.yaw = 0.0
	await _frames(10)
	await _hold([&"move_forward"], 1.1)
	await _frames(10)
	_check(absf(player.global_position.y - lobby.DECK_TOP) < 0.03 and player.is_on_floor()
		and player.global_position.z < lobby.DECK_FRONT_Z,
		"the staircase leads up onto the platform (y %.2f)" % player.global_position.y)
	player.yaw = PI
	await _hold([&"move_forward"], 1.1)
	await _frames(10)
	_check(absf(player.global_position.y) < 0.03 and player.is_on_floor(), "and back down again")

	var houses := get_tree().get_nodes_in_group(&"houses")
	_check(houses.size() == 8, "the town has 8 houses")
	var all_shut := true
	for house: Node3D in houses:
		var size: Vector3 = house.get_meta(&"size")
		var doorstep := house.global_transform * Vector3(0.0, 0.05, size.z / 2.0 + 1.6)
		var inward := (house.global_position - doorstep).normalized()
		player.teleport(doorstep)
		player.yaw = atan2(-inward.x, -inward.z)
		player.pitch = 0.0
		await _frames(5)
		if house == houses[0]:
			_check(player.focus_prompt == "Open door", "looking at a door offers to open it")
			_notices.clear()
			_press_key(KEY_E)
			await _frames(3)
			_check(_notices.size() == 1 and _notices[0].begins_with("Locked"), "the door says it is locked")
		await _hold([&"move_forward"], 1.2)
		var local := house.global_transform.affine_inverse() * player.global_position
		all_shut = all_shut and local.z > size.z / 2.0 + 0.3
	_check(all_shut, "no house can be entered")

	# Run and jump at every fence: the player must stay inside the lobby.
	var runs := [
		[Vector3(-13.0, 0.05, -10.5), 0.0], [Vector3(3.5, 0.05, 12.0), PI],
		[Vector3(-12.0, 0.05, -10.5), PI / 2.0], [Vector3(12.0, 0.05, -10.5), -PI / 2.0],
	]
	var contained := true
	for run: Array in runs:
		player.teleport(run[0])
		player.yaw = run[1]
		player.stamina = Player.MAX_STAMINA
		Input.action_press(&"move_forward")
		Input.action_press(&"sprint")
		for i in 6 * FPS:
			await get_tree().physics_frame
			if i % 45 == 0:
				Input.action_press(&"jump")
			elif i % 45 == 3:
				Input.action_release(&"jump")
		Input.action_release(&"move_forward")
		Input.action_release(&"sprint")
		Input.action_release(&"jump")
		# Distance to the nearest fence line: positive inside, small once the fence is reached.
		var at := player.global_position
		var half: float = lobby.HALF_EXTENT
		var north: float = lobby.NORTH_EDGE
		var gap := minf(minf(half - absf(at.x), half - at.z), at.z - north)
		if gap <= 0.0 or gap > 1.0:
			contained = false
			print("    stopped at ", at)
	_check(contained, "fences keep the player inside on all four sides")


# --- Walking into a portal, the party UI, launching a run ----------------------

func _test_portal_flow() -> void:
	print("portal flow")
	var lobby := await _load_lobby()
	var player: Player = lobby.player
	var portal: PartyPortal = lobby.portals[1]
	var ui: PortalUi = lobby.portal_ui

	await _walk_into(lobby, portal)
	_check(lobby.active_portal == portal, "walking into a portal enters it")
	_check(portal.state == PartyPortal.State.CONFIGURING and portal.is_owner(player.player_id),
		"the first one in is asked for the party size")
	_check(player.movement_locked and player.global_position.distance_to(portal.stand_position()) < 0.05,
		"the player is held in the portal")
	_check(ui.is_open() and Game.is_cursor_free(), "the portal UI opens with a free cursor")
	_check(ui._sizes.visible and ui._sizes.get_child_count() == 4 and not ui._start.visible,
		"the UI offers party sizes 1 to 4")
	_check(ui._leave.is_visible_in_tree() and ui._leave.position.y < 60.0, "a Leave button sits at the top of the screen")
	await _frames(40)
	_check(absf(wrapf(player.yaw - PI, -PI, PI)) < 0.01, "the view turns to face the square")

	await _hold([&"move_forward"], 0.4)
	await _hold([&"move_back", &"move_left"], 0.6)
	Input.action_press(&"jump")
	await _frames(30)
	Input.action_release(&"jump")
	_check(player.global_position.distance_to(portal.stand_position()) < 0.05, "the player cannot walk or jump out")

	ui._leave.pressed.emit()
	await _frames(3)
	_check(portal.state == PartyPortal.State.EMPTY and lobby.active_portal == null, "the Leave button frees the portal")
	_check(not player.movement_locked and not ui.is_open() and not Game.is_cursor_free(),
		"leaving gives control back")
	_check(player.global_position.distance_to(portal.exit_position()) < 0.3, "the player is put down in front of the portal")
	# The view now faces the square, so forward leads away from the portal.
	var before := player.global_position
	await _hold([&"move_forward"], 0.4)
	_check(player.global_position.z - before.z > 1.0, "the player can walk again")

	await _walk_into(lobby, portal)
	_press_key(KEY_3)
	await _frames(3)
	_check(portal.state == PartyPortal.State.WAITING and portal.capacity == 3, "pressing 3 asks for three players")
	_check(ui._start.visible and not ui._sizes.visible, "the owner may start early while waiting")
	_check(portal.status_text() == "1 / 3 players", "the sign shows 1 / 3 players")
	_press_key(KEY_ENTER)
	await _frames(3)
	_check(portal.state == PartyPortal.State.COUNTDOWN, "Enter starts the countdown")
	_press_key(KEY_L)
	await _frames(3)
	_check(portal.state == PartyPortal.State.EMPTY and not player.movement_locked, "L leaves and cancels the countdown")
	await _frames(int(PartyPortal.COUNTDOWN_FORCED * FPS) + 30)
	_check(not Game.is_in_run(), "a cancelled countdown does not start a run")

	var other: PartyPortal = lobby.portals[3]
	await _walk_into(lobby, other)
	_check(lobby.active_portal == other and portal.state == PartyPortal.State.EMPTY, "any of the portals can be used")
	(ui._sizes.get_child(0) as Button).pressed.emit()
	await _frames(3)
	_check(other.state == PartyPortal.State.COUNTDOWN and other.capacity == 1, "choosing 1 starts a solo countdown")
	await _frames(int(PartyPortal.COUNTDOWN_SOLO * FPS) - 30)
	_check(not Game.is_in_run(), "the run does not start before the countdown ends")
	await _wait_for_scene(Game.STATION_SCENE)
	_check(_current_path() == Game.STATION_SCENE, "the countdown ends at Station 1")
	_check(Game.is_in_run() and Game.run.party_size == 1 and Array(Game.run.member_ids) == [1],
		"the run knows its party")

	var station := get_tree().current_scene
	player = station.player
	await _frames(30)
	_check(player.is_on_floor() and not Game.is_cursor_free(), "the player has control at the station")
	before = player.global_position
	await _hold([&"move_forward"], 0.5)
	_check(before.z - player.global_position.z > 1.8, "the player can walk at the station")

	player.teleport(Vector3(0.0, 0.05, -5.0))
	player.yaw = 0.0
	player.pitch = 0.0
	await _frames(5)
	_check(player.focus_prompt == "Return to lobby", "the station door offers a way back")
	_press_key(KEY_E)
	await _wait_for_scene(Game.LOBBY_SCENE)
	_check(_current_path() == Game.LOBBY_SCENE and not Game.is_in_run(), "the door returns to the lobby")


func _test_pause() -> void:
	print("pause")
	var lobby := await _load_lobby()
	var player: Player = lobby.player
	_press_key(KEY_ESCAPE)
	await _frames(3)
	_check(Game.is_paused() and Game.is_cursor_free(), "Esc pauses and frees the cursor")
	var menu: PauseMenu = Game._pause_menu
	_check(menu.is_visible_in_tree()
		and menu.get_global_rect().size.is_equal_approx(get_viewport().get_visible_rect().size),
		"the pause menu covers the whole screen")
	_check(not player.hud._crosshair.visible, "the crosshair hides under the pause menu")
	var before := player.global_position
	await _hold([&"move_forward"], 0.5)
	_check(player.global_position.is_equal_approx(before), "nothing moves while paused")
	_press_key(KEY_ESCAPE)
	await _frames(3)
	_check(not Game.is_paused() and not Game.is_cursor_free(), "Esc resumes")
	await _hold([&"move_forward"], 0.5)
	_check(before.z - player.global_position.z > 1.8, "the player moves again after resuming")


# --- Helpers --------------------------------------------------------------------

func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("  ok    ", description)
	else:
		print("  FAIL  ", description)
		_failures.append(description)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _hold(actions: Array[StringName], seconds: float) -> void:
	for action in actions:
		Input.action_press(action)
	await _frames(int(seconds * FPS))
	for action in actions:
		Input.action_release(action)


func _press_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)


func _current_path() -> String:
	var scene := get_tree().current_scene
	return scene.scene_file_path if scene != null else ""


func _load_lobby() -> Node3D:
	await Game.return_to_lobby()
	await _frames(30)
	return get_tree().current_scene


func _wait_for_scene(path: String) -> void:
	for i in 10 * FPS:
		if _current_path() == path and not Game.is_changing_scene():
			return
		await get_tree().physics_frame


## Walks the player from in front of the portal into it.
func _walk_into(lobby: Node3D, portal: PartyPortal) -> void:
	var player: Player = lobby.player
	player.teleport(portal.exit_position())
	player.yaw = 0.0
	player.pitch = 0.0
	await _frames(5)
	await _hold([&"move_forward"], 0.5)
	await _frames(5)
