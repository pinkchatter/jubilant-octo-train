extends Node
## Headless end-to-end checks for the whole game, driven through real input.
##
##   godot --headless --fixed-fps 60 --path . res://tests/test_runner.tscn
##
## Exits with code 0 when every check passes, 1 otherwise.

const FPS := 60

var _checks := 0
var _failures: Array[String] = []
var _notices: Array[String] = []
## While set, every rendered frame records where the railcar appears from this camera.
var _watch_rig: Node3D
var _watch_car: Railcar
var _watch_seen: Array[Vector3] = []
var _watch_fractions: Array[float] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After the player, whose _process moves the camera.
	process_priority = 100
	Game.pause_on_focus_loss = false
	Settings.persist = false
	Game.notice_posted.connect(func(text: String) -> void: _notices.append(text))
	await get_tree().process_frame
	# Stop being the "current scene" so scene changes do not free the runner.
	get_tree().current_scene = null

	await _test_portal_rules()
	_test_inventory_rules()
	_test_store_rules()
	_test_track_rules()
	_test_combat_rules()
	_test_spawn_rules()
	await _test_movement()
	await _test_world()
	await _test_portal_flow()
	await _test_station()
	await _test_railcar()
	await _test_zone()
	await _test_combat()
	await _test_combat_on_railcar()
	await _test_bodies()
	await _test_zone_enemies()
	await _test_death()
	await _test_ride_smoothness()
	await _test_full_ride()
	await _test_pause()

	print("\n%d checks, %d failed" % [_checks, _failures.size()])
	for failure in _failures:
		print("  FAILED: ", failure)
	get_tree().quit(1 if _failures.size() > 0 else 0)


func _process(_delta: float) -> void:
	if _watch_rig == null:
		return
	_watch_seen.append(_watch_rig.global_transform.affine_inverse()
		* _watch_car.get_global_transform_interpolated().origin)
	_watch_fractions.append(Engine.get_physics_interpolation_fraction())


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
	await _wait_for_scene(Game.RUN_SCENE)
	_check(_current_path() == Game.RUN_SCENE, "the countdown ends at Station 1")
	_check(Game.is_in_run() and Game.run.config.party_size == 1 and Array(Game.run.config.member_ids) == [1],
		"the run knows its party")

	var leg := get_tree().current_scene
	player = leg.player
	await _frames(30)
	_check(player.is_on_floor() and not Game.is_cursor_free(), "the player has control at the station")
	before = player.global_position
	await _hold([&"move_forward"], 0.5)
	_check(before.z - player.global_position.z > 1.8, "the player can walk at the station")

	_press_key(KEY_ESCAPE)
	await _frames(3)
	var to_lobby: Button = Game._pause_menu._to_lobby
	_check(Game.is_paused() and to_lobby.is_visible_in_tree(), "the pause menu offers a way back to the lobby")
	to_lobby.pressed.emit()
	await _wait_for_scene(Game.LOBBY_SCENE)
	_check(_current_path() == Game.LOBBY_SCENE and not Game.is_in_run() and not Game.is_paused(),
		"it returns to the lobby and ends the run")


# --- Station 1: money bag, store, hotbar, dropping, fuel -----------------------

func _test_station() -> void:
	print("station")
	var leg := await _load_leg(7)
	var station: Station = leg.stations[0]
	var player: Player = leg.player
	var state := player.state
	var hud := player.hud
	var inventory := state.inventory
	_check(state != null and state == Game.run.player_state(player.player_id), "the player carries the run's state")
	_check(state.money == 0 and player.held_item() == &"stone_shovel",
		"the run starts with a stone shovel in hand and no money")
	_check(hud.money_text() == "$0" and hud.slot_text(0) == "Stone shovel" and hud.slot_text(1) == "",
		"the HUD shows the wallet and the hotbar")
	_check(player._hand.get_child_count() == 1, "the held item is shown in the hand")
	_check(player.global_position.distance_to(station.spawn_point()) < 0.2 and hud.location_text() == "Station 1",
		"the run begins on the platform of Station 1")

	var railcar: Railcar = leg.railcar
	await _board(leg)
	await _look(player, railcar.firebox)
	_check(railcar.gauge_text() == "FUEL 65%", "the railcar's gauge shows 65% fuel")
	_check(player.focus_prompt == "Firebox - needs coal from the store", "the firebox asks for coal")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(_notices == ["You have no coal - buy some at the store"] and is_equal_approx(Game.run.fuel, 0.65),
		"an empty-handed player cannot add fuel")

	_check(station.money_bags.size() == 1 and station.money_bags[0].amount == 50, "one $50 money bag waits at the station")
	var bag: MoneyBag = station.money_bags[0]
	var bag_at := bag.global_position
	await _aim(player, Vector3(bag_at.x, 0.05, bag_at.z + 1.6), bag_at + Vector3(0.0, 0.25, 0.0))
	_check(player.focus_prompt == "Pick up money bag ($50)", "looking at the bag offers to pick it up")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(state.money == 50 and hud.money_text() == "$50" and _notices == ["+$50"], "picking it up pays $50")
	_check(not is_instance_valid(bag) and player.focus_prompt == "", "the bag is gone")

	_check(station.offers.keys() == [&"coal", &"bandage", &"torch", &"rope", &"hatchet", &"sword"],
		"the store sells coal, bandages, torches, rope, hatchets and swords")
	await _face_offer(station, player, &"coal")
	_check(player.focus_prompt == "Buy Coal - $15", "looking at the coal shows its price")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(state.money == 35 and inventory.count_of(&"coal") == 1 and _notices == ["Bought Coal for $15"],
		"pressing E buys it")
	_check(hud.money_text() == "$35" and hud.slot_text(1) == "Coal", "the HUD follows the purchase")
	_press_key(KEY_E)
	await _frames(3)
	_check(state.money == 20 and hud.slot_text(1) == "Coal x2", "a second coal stacks in the same slot")

	await _face_offer(station, player, &"sword")
	_check(player.focus_prompt == "Buy Sword - $60", "the sword is on display for $60")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(state.money == 20 and inventory.count_of(&"sword") == 0
		and _notices == ["Not enough money - Sword costs $60"], "it cannot be bought with $20")

	await _face_offer(station, player, &"bandage")
	_press_key(KEY_E)
	await _frames(3)
	await _face_offer(station, player, &"torch")
	_press_key(KEY_E)
	await _frames(3)
	_check(state.money == 0 and hud.slot_text(2) == "Bandage" and hud.slot_text(3) == "Torch",
		"a bandage and a torch use up the rest of the money")
	state.add_money(100)
	await _face_offer(station, player, &"rope")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(state.money == 100 and hud.money_text() == "$100" and _notices == ["No free slot - drop something with G"],
		"a full hotbar cannot take another kind of item")

	_press_key(KEY_2)
	await _frames(3)
	_check(inventory.selected == 1 and player.held_item() == &"coal", "key 2 selects the second slot")
	_scroll(MOUSE_BUTTON_WHEEL_DOWN)
	await _frames(3)
	_check(inventory.selected == 2 and player.held_item() == &"bandage", "the mouse wheel selects the next slot")
	_scroll(MOUSE_BUTTON_WHEEL_UP)
	_scroll(MOUSE_BUTTON_WHEEL_UP)
	await _frames(3)
	_check(inventory.selected == 0 and player.held_item() == &"stone_shovel", "and scrolls back")

	var open_ground := Vector3(-3.0, 0.05, -4.0)
	player.teleport(open_ground)
	player.yaw = 0.0
	player.pitch = 0.0
	_press_key(KEY_2)
	await _frames(8)
	_press_key(KEY_G)
	await _frames(3)
	var dropped := _find_pickup(&"coal", leg.loot)
	_check(dropped != null and inventory.count_of(&"coal") == 1 and hud.slot_text(1) == "Coal",
		"G drops one of the held item")
	_check(dropped.get_parent() == leg and dropped.global_position.distance_to(Vector3(-3.0, 0.0, -5.2)) < 0.1,
		"it lands on the ground in front of the player")
	await _hold([&"move_forward"], 0.8)
	_check(player.global_position.z < -6.6, "a dropped item does not block the way")
	await _aim(player, open_ground, dropped.global_position + Vector3(0.0, 0.1, 0.0))
	_check(player.focus_prompt == "Pick up Coal", "looking at it offers to pick it up")
	_press_key(KEY_E)
	await _frames(3)
	_check(inventory.count_of(&"coal") == 2 and _find_pickup(&"coal", leg.loot) == null,
		"picking it up puts it back in the stack")

	_press_key(KEY_G)
	_press_key(KEY_G)
	_press_key(KEY_G)
	await _frames(3)
	_check(inventory.count_of(&"coal") == 0 and player.held_item() == &"",
		"an empty slot has nothing more to drop")
	_check(player._hand.get_child_count() == 0, "and the hand is empty")
	_press_key(KEY_E)
	await _frames(3)
	_check(inventory.count_of(&"coal") == 1 and _find_pickup(&"coal", leg.loot) != null,
		"one of the two is picked up again")

	# The store's west wall: the item must stay on the player's side of it.
	player.teleport(Vector3(-6.6, 0.05, -19.0))
	player.yaw = -PI / 2.0
	_press_key(KEY_1)
	await _frames(8)
	var shovel := player.drop_selected()
	_check(shovel != null and shovel.global_position.x < -6.0 and absf(shovel.global_position.y) < 0.05,
		"an item dropped against a wall stays on this side of it")
	await _frames(2)
	shovel.interact(player)
	_check(inventory.id_at(0) == &"stone_shovel", "the shovel can be taken back")

	await _board(leg)
	await _look(player, railcar.firebox)
	_check(player.focus_prompt == "Load coal (+25% fuel)", "with coal the firebox offers to load it")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(is_equal_approx(Game.run.fuel, 0.9) and inventory.count_of(&"coal") == 0 and _notices == ["Fuel 90%"],
		"loading coal burns it and adds 25% fuel")
	_check(railcar.gauge_text() == "FUEL 90%", "the gauge follows")
	Game.run.request_buy(player.player_id, &"coal", 1)
	Game.run.request_buy(player.player_id, &"coal", 1)
	_press_key(KEY_E)
	await _frames(3)
	_check(is_equal_approx(Game.run.fuel, 1.0) and railcar.gauge_text() == "FUEL 100%", "the tank tops out at 100%")
	_check(player.focus_prompt == "Firebox - the tank is full", "the firebox says the tank is full")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(inventory.count_of(&"coal") == 1 and _notices == ["The tank is full"], "a full tank keeps the coal")

	var lobby := await _load_lobby()
	_check(not Game.is_in_run() and lobby.player.state == null and not lobby.player.hud._hotbar.visible,
		"the lobby has no wallet or hotbar")
	leg = await _load_leg(7)
	state = leg.player.state
	_check(state.money == 0 and state.inventory.count_of(&"coal") == 0 and state.inventory.id_at(0) == &"stone_shovel"
		and is_equal_approx(Game.run.fuel, 0.65) and leg.stations[0].money_bags.size() == 1,
		"a new run starts from scratch")
	await _load_lobby()


# --- The railcar: boarding, driving, riding, fuel --------------------------------

func _test_railcar() -> void:
	print("railcar")
	var leg := await _load_leg(7)
	var player: Player = leg.player
	var car: Railcar = leg.railcar
	var hud := player.hud
	var run := Game.run
	var state := player.state
	var path: TrackPath = leg.path
	_check(is_equal_approx(car.distance, 100.0) and car.global_position.length() < 0.01 and car.speed == 0.0,
		"the railcar waits at Station 1")
	_check(player.carrier == null and hud.drive_text() == "", "on the platform there is no driving readout")

	# Boarding.
	player.teleport(car.to_global(Vector3(Railcar.REAR - 1.2, 0.05, 0.0)))
	_face_along(player, car, 1.0)
	await _frames(10)
	await _hold([&"move_forward"], 1.2)
	await _frames(10)
	var spot := _on_car(car, player)
	_check(absf(spot.y - Railcar.DECK_TOP) < 0.03 and spot.x > Railcar.DECK_REAR and player.is_on_floor(),
		"the steps at the back lead up onto the deck (now at x %.2f, y %.2f)" % [spot.x, spot.y])
	_check(player.carrier == car and hud.drive_text() == "At Station 1\nStopped\nFuel 65%",
		"aboard, the HUD shows where the railcar is, its speed and its fuel")

	player.teleport(car.to_global(Vector3(0.1, 0.05, -1.9)))
	player.yaw = car.global_rotation.y + PI
	player.pitch = 0.0
	await _frames(10)
	_check(player.carrier == null and hud.drive_text() == "", "standing beside the railcar is not riding it")
	Input.action_press(&"jump")
	await _hold([&"move_forward"], 0.6)
	Input.action_release(&"jump")
	await _frames(20)
	spot = _on_car(car, player)
	_check(absf(spot.y - Railcar.DECK_TOP) < 0.03 and absf(spot.z) < Railcar.HALF_WIDTH and player.carrier == car,
		"a jump from the side lands on the deck (now at z %.2f, y %.2f)" % [spot.z, spot.y])

	# Setting off.
	await _board(leg)
	await _look(player, car.throttle_lever, 0.3)
	_check(player.focus_prompt == "Throttle: go forward", "the throttle lever offers to set off")
	var seat := _on_car(car, player)
	_press_key(KEY_E)
	await _frames(2 * FPS)
	_check(car.throttle and car.speed > 2.8 and car.speed < 3.1,
		"pulling it sets the railcar moving at 1.5 m/s² (%.2f m/s after 2 s)" % car.speed)
	_check(player.focus_prompt == "Throttle: stop", "the lever now offers to stop")
	await _frames(7 * FPS)
	_check(is_equal_approx(car.speed, Railcar.MAX_SPEED), "it tops out at 12 m/s")
	_check(_on_car(car, player).distance_to(seat) < 0.02 and player.is_on_floor(),
		"the driver stays in place on the moving deck")

	var fuel_before := run.fuel
	var from := car.distance
	await _frames(5 * FPS)
	var travelled := car.distance - from
	_check(absf(travelled - 60.0) < 0.5, "at full speed it covers 60 m in 5 s")
	_check(absf((fuel_before - run.fuel) - travelled / Railcar.TANK_RANGE) < 0.0001, "and burns a full tank every 4 km")
	_check(hud.drive_text() == "Station 2 in %.1f km\n12 m/s forward\nFuel %d%%"
		% [(3100.0 - car.distance) / 1000.0, roundi(run.fuel * 100.0)], "the HUD follows the ride")
	_check(car.gauge_text() == "FUEL %d%%" % roundi(run.fuel * 100.0), "and so does the gauge on the boiler")

	# Walking and jumping on the moving deck.
	_face_along(player, car, 1.0)
	await _hold([&"move_forward"], 0.6)
	await _frames(10)
	spot = _on_car(car, player)
	var door_face := Railcar.BACKHEAD_X - 0.125 - 0.12
	_check(absf(spot.x - (door_face - Railcar.BODY_RADIUS)) < 0.03 and absf(spot.z) < 0.03,
		"walking forward ends at the firebox door, not inside it (x %.3f)" % spot.x)
	_face_along(player, car, -1.0)
	await _hold([&"move_forward"], 0.5)
	await _frames(10)
	var walked := spot.x - _on_car(car, player).x
	_check(walked > 1.8 and walked < 2.6, "walking back along the deck covers the same ground as on land (%.2f m)" % walked)
	spot = _on_car(car, player)
	var peak := spot.y
	Input.action_press(&"jump")
	for i in 70:
		await get_tree().physics_frame
		if i == 2:
			Input.action_release(&"jump")
		peak = maxf(peak, _on_car(car, player).y)
	var landed := _on_car(car, player)
	_check(peak - spot.y > 1.0 and Vector2(landed.x - spot.x, landed.z - spot.z).length() < 0.03
		and absf(landed.y - Railcar.DECK_TOP) < 0.03, "a jump on the moving deck comes down on the same spot")

	# Things put down on the deck travel with it.
	_press_key(KEY_G)
	await _frames(3)
	var shovel := _find_pickup(&"stone_shovel", [])
	_check(shovel != null and shovel.get_parent() == car, "an item dropped on the deck belongs to the railcar")
	var lying := car.to_local(shovel.global_position)
	var lay_at := shovel.global_position
	await _frames(FPS)
	_check(car.to_local(shovel.global_position).distance_to(lying) < 0.001 and absf(lying.y - Railcar.DECK_TOP) < 0.02
		and shovel.global_position.distance_to(lay_at) > 11.0, "it lies on the deck and rides along")
	await _look(player, shovel, 0.05)
	_check(player.focus_prompt == "Pick up Stone shovel", "it can be picked up on the move")
	_press_key(KEY_E)
	await _frames(3)
	_check(state.inventory.id_at(0) == &"stone_shovel" and _find_pickup(&"stone_shovel", []) == null, "and is back in hand")

	state.inventory.add(&"coal")
	await _board(leg)
	var fuel_was := run.fuel
	await _look(player, car.firebox)
	_check(player.focus_prompt == "Load coal (+25% fuel)", "the firebox can be fed on the move")
	_press_key(KEY_E)
	await _frames(3)
	_check(run.fuel > fuel_was + 0.24 and state.inventory.count_of(&"coal") == 0, "which adds fuel while the railcar keeps going")

	# Curves turn the railcar and everyone on it.
	var curve: TrackPiece = null
	for piece in path.pieces:
		if piece.turn != 0.0 and curve == null:
			curve = piece
	_check(curve != null, "this track has a curve")
	car.place_at(curve.offset - 20.0)
	await _board(leg)
	seat = _on_car(car, player)
	var yaw_before := player.yaw
	var heading_before := car.global_rotation.y
	await _until(func() -> bool: return car.distance >= curve.offset + curve.length, 40.0)
	_check(absf(wrapf(player.yaw - yaw_before, -PI, PI) - curve.turn) < 0.01
		and absf(wrapf(car.global_rotation.y - heading_before, -PI, PI) - curve.turn) < 0.01,
		"a curve turns the railcar and the rider's view by its 24 degrees")
	_check(_on_car(car, player).distance_to(seat) < 0.03, "the rider keeps their place through the curve")

	# Brakes.
	await _until(func() -> bool: return is_equal_approx(car.speed, Railcar.MAX_SPEED), 10.0)
	await _look(player, car.throttle_lever, 0.3)
	_press_key(KEY_E)
	await _until(func() -> bool: return not car.throttle, 1.0)
	var braked_from := car.distance
	await _until(func() -> bool: return car.speed == 0.0, 6.0)
	var braking := car.distance - braked_from
	_check(not car.throttle and braking > 13.0 and braking < 15.5,
		"closing the throttle brakes to a stop in about 14 m (%.1f m)" % braking)

	# Reverser.
	car.set_throttle(true)
	await _frames(FPS)
	await _look(player, car.reverser, 0.3)
	_check(player.focus_prompt == "Reverser - stop first", "the reverser is locked while moving")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(car.direction == 1 and _notices == ["Stop the railcar before changing direction"], "and says so when tried")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 5.0)
	await _frames(3)
	_check(player.focus_prompt == "Reverser: set to reverse", "once stopped it offers reverse")
	_press_key(KEY_E)
	await _frames(3)
	_check(car.direction == -1 and player.focus_prompt == "Reverser: set to forward", "pulling it selects reverse")
	await _look(player, car.throttle_lever, 0.3)
	_check(player.focus_prompt == "Throttle: go in reverse", "and the throttle now offers to back up")
	var backed_from := car.distance
	_press_key(KEY_E)
	await _frames(6 * FPS)
	_check(is_equal_approx(car.speed, -Railcar.REVERSE_SPEED) and car.distance < backed_from - 10.0, "in reverse it backs up at 6 m/s")
	_check(hud.drive_text().begins_with("Station 1 in ") and hud.drive_text().contains("\n6 m/s reverse\n"),
		"the HUD shows the way back")
	car.place_at(car.min_distance + 12.0)
	await _board(leg)
	_notices.clear()
	await _until(func() -> bool: return not car.throttle, 8.0)
	_check(is_equal_approx(car.distance, car.min_distance) and car.speed == 0.0 and _notices == ["End of the line"],
		"the buffer stop at the end of the track halts it")
	_check(car.toggle_direction() and car.direction == 1, "and it can be set forward again")

	# Stepping off a moving railcar.
	car.set_throttle(true)
	await _until(func() -> bool: return car.distance > 140.0 and is_equal_approx(car.speed, Railcar.MAX_SPEED), 16.0)
	player.yaw = car.global_rotation.y
	Input.action_press(&"move_forward")
	await _until(func() -> bool: return player.carrier == null, 2.0)
	Input.action_release(&"move_forward")
	var left_at := path.closest_distance(player.global_position)
	await _frames(FPS)
	var slid := path.closest_distance(player.global_position) - left_at
	_check(player.carrier == null and player.is_on_floor() and absf(player.global_position.y) < 0.03,
		"stepping off the side lands on the ground")
	_check(slid > 1.5 and slid < 9.0, "still carrying some of the railcar's speed (%.1f m further)" % slid)
	_check(_on_car(car, player).x < -5.0 and player.velocity.length() < 0.01, "then standing still while the railcar drives on")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 5.0)

	# Standing in its way.
	player.teleport(car.to_global(Vector3(Railcar.FRONT + 6.0, 0.05, 0.0)))
	await _frames(10)
	var pushed_from := player.global_position
	var closest := INF
	car.set_throttle(true)
	for i in 8 * FPS:
		await get_tree().physics_frame
		closest = minf(closest, _on_car(car, player).x - Railcar.FRONT)
	_check(closest > Railcar.BODY_RADIUS and closest <= Railcar.BUMPER,
		"someone standing on the track is pushed ahead of the railcar, never run through (gap %.2f m)" % closest)
	_check(player.global_position.distance_to(pushed_from) > 20.0 and player.carrier == null
		and absf(player.global_position.y) < 0.05, "they are shoved down the line, not picked up")
	player.yaw = car.global_rotation.y
	await _hold([&"move_forward"], 0.6)
	await _frames(90)
	spot = _on_car(car, player)
	_check(absf(spot.z) > Railcar.HALF_WIDTH + 0.3 and spot.x < Railcar.FRONT, "stepping aside lets the railcar pass")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 5.0)

	# Running dry.
	await _board(leg)
	run.fuel = 0.001
	_notices.clear()
	car.set_throttle(true)
	await _until(func() -> bool: return run.fuel == 0.0, 5.0)
	await _frames(3)
	_check(car.speed > 2.0 and car.throttle and _notices == ["Out of fuel - load the firebox"],
		"when the tank runs dry the driver is told")
	_check(car.gauge_text() == "FUEL 0%" and hud.drive_text().ends_with("Fuel 0%"), "the gauge and the HUD read empty")
	await _until(func() -> bool: return car.speed == 0.0, 8.0)
	_check(car.speed == 0.0 and car.throttle, "without fuel it rolls to a stop with the throttle still open")
	state.inventory.add(&"coal")
	await _use(player, car.firebox)
	await _frames(2 * FPS)
	_check(run.fuel > 0.24 and car.speed > 2.5, "fed again, it pulls away by itself")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 5.0)
	run.fuel = 0.0
	await _look(player, car.throttle_lever, 0.3)
	_check(player.focus_prompt == "Throttle - the tank is empty", "an empty railcar says so at the throttle")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(not car.throttle and _notices == ["The tank is empty - load coal into the firebox"], "and will not set off")
	run.fuel = 0.5

	# Arriving.
	var stop: float = path.pieces[-1].feature_distance()
	car.place_at(stop - 80.0)
	await _board(leg)
	_notices.clear()
	car.set_throttle(true)
	await _until(func() -> bool: return stop - car.distance < 30.0, 15.0)
	_check(hud.drive_text().begins_with("At Station 2"), "the HUD announces Station 2 on the approach")
	_check(run.station == 1, "but rolling in is not yet arriving")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 6.0)
	await _frames(3)
	_check(run.station == 2 and _notices == ["Arrived at Station 2"], "coming to a stop at the platform is")
	_check(hud.location_text() == "Station 2", "the HUD names the station")

	var station: Station = leg.stations[1]
	_check(station.number == 2 and station.money_bags.is_empty(), "Station 2 has no starter money")
	_check(station.offers.keys() == [&"coal", &"bandage", &"torch", &"rope", &"hatchet", &"sword", &"revolver", &"ammo"],
		"its store adds the revolver and ammo")
	state.add_money(15)
	await _face_offer(station, player, &"ammo")
	_check(player.focus_prompt == "Buy Ammo x12 - $15", "ammo is on the counter")
	_press_key(KEY_E)
	await _frames(3)
	_check(state.inventory.count_of(&"ammo") == 12 and state.money == 0, "and can be bought there")

	await _board(leg)
	_notices.clear()
	car.set_throttle(true)
	await _until(func() -> bool: return not car.throttle, 12.0)
	_check(is_equal_approx(car.distance, car.max_distance) and _notices == ["End of the line"],
		"past Station 2 the line ends at a buffer stop")
	_check(hud.drive_text().begins_with("At Station 2"), "which still counts as Station 2")


# --- The Dry Flats: rubble, caches, loot, the fog ---------------------------------

func _test_zone() -> void:
	print("zone")
	var leg := await _load_leg(7)
	var player: Player = leg.player
	var car: Railcar = leg.railcar
	var state := player.state
	var run := Game.run
	var path: TrackPath = leg.path
	var planks: Array = leg.loot.filter(func(pickup: ItemPickup) -> bool: return pickup.item_id == &"plank")
	var coal: Array = leg.loot.filter(func(pickup: ItemPickup) -> bool: return pickup.item_id == &"coal")
	_check(leg.rubble.size() == 2 and leg.caches.size() == 3, "the zone holds two rubble piles and three caches")
	_check(planks.size() == 4 and coal.size() == 1, "four planks lie in the barns and a lump of coal by the wreck")

	# Rubble on the track.
	var pile: Diggable = leg.rubble[0]
	var at: float = pile.get_meta(&"distance")
	_check(pile.global_position.distance_to(path.transform_at(at).origin) < 0.01, "rubble lies on the track")
	car.place_at(at - 45.0)
	await _board(leg)
	_notices.clear()
	car.set_throttle(true)
	await _until(func() -> bool: return not car.throttle, 12.0)
	var halted_at := at - DryFlats.RUBBLE_CLEARANCE - Railcar.FRONT
	_check(is_equal_approx(car.distance, halted_at) and car.speed == 0.0, "the railcar stops short of the rubble")
	_check(_notices == ["Rubble blocks the track - clear it with the shovel"], "and says why")
	_notices.clear()
	await _use(player, car.throttle_lever, 0.3)
	await _frames(10)
	_check(is_equal_approx(car.distance, halted_at) and not car.throttle and _notices.size() == 1, "it will not push through")

	_press_key(KEY_2)
	await _aim(player, pile.to_global(Vector3(0.0, 0.05, 2.6)), pile.to_global(Vector3(0.0, 0.5, 0.0)))
	_check(player.focus_prompt == "Rubble - hold the stone shovel to clear it", "without the shovel in hand the rubble only gives a hint")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(pile.digs_left == 3 and _notices == ["You need the stone shovel in your hand"], "and cannot be dug")
	_press_key(KEY_1)
	await _frames(3)
	_check(player.focus_prompt == "Clear rubble - 3 digs left", "with the shovel it offers to dig")
	_press_key(KEY_E)
	await _frames(3)
	_check(pile.digs_left == 2 and pile.visual.scale.x < 0.9 and player.focus_prompt == "Clear rubble - 2 digs left",
		"each dig shrinks the pile")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(player.focus_prompt == "Clear rubble - 1 dig left", "down to the last dig")
	_press_key(KEY_E)
	await _frames(3)
	_check(not is_instance_valid(pile) and leg.rubble.size() == 1 and _notices == ["The track is clear"],
		"three digs clear the track")
	await _board(leg)
	car.set_throttle(true)
	await _frames(6 * FPS)
	_check(car.distance > at + 5.0, "and the railcar can go on")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 5.0)

	# A buried cache.
	var cache: Diggable = leg.caches[0]
	var money: int = cache.get_meta(&"money")
	var cache_at := cache.global_position
	var cache_gap: float = leg.track_gap(cache)
	_check(money >= 10 and money <= 25 and money % 5 == 0 and cache_gap > 8.9 and cache_gap < 22.1,
		"a cache holds $10 to $25 and lies 9 to 22 m from the track ($%d, %.1f m)" % [money, cache_gap])
	await _aim(player, cache_at + Vector3(0.0, 0.05, 1.7), cache_at + Vector3(0.0, 0.2, 0.0))
	_check(player.focus_prompt == "Dig up the cache - 2 digs left", "with the shovel a cache can be dug up")
	_press_key(KEY_E)
	await _frames(3)
	_press_key(KEY_E)
	await _frames(3)
	var bag := _nearest_money_bag(cache_at)
	_check(not is_instance_valid(cache) and leg.caches.size() == 2 and bag != null and bag.amount == money,
		"two digs turn it into a money bag")
	var had := state.money
	await _look(player, bag, 0.25)
	_press_key(KEY_E)
	await _frames(3)
	_check(state.money == had + money and not is_instance_valid(bag), "worth what the cache held")

	# Fuel lying about.
	var plank: ItemPickup = planks[0]
	var barn: Node3D = plank.get_parent()
	await _aim(player, barn.to_global(plank.position + Vector3(0.0, 0.02, 1.5)), plank.global_position + Vector3(0.0, 0.05, 0.0))
	_check(player.focus_prompt == "Pick up Plank", "a plank in a barn can be picked up")
	_press_key(KEY_E)
	await _frames(3)
	_check(state.inventory.count_of(&"plank") == 1 and not is_instance_valid(plank), "into the hotbar")
	await _board(leg)
	var fuel_was := run.fuel
	await _look(player, car.firebox)
	_check(player.focus_prompt == "Load plank (+10% fuel)", "and burned in the firebox")
	_press_key(KEY_E)
	await _frames(3)
	_check(is_equal_approx(run.fuel, fuel_was + 0.1) and state.inventory.count_of(&"plank") == 0, "for 10% of a tank")

	# The fog.
	var open: TrackPiece = null
	for piece in path.pieces:
		if piece.feature == TrackPiece.Feature.NONE and open == null:
			open = piece
	var frame := path.transform_at(open.offset + 100.0)
	var clear: float = leg.environment.fog_density
	player.teleport(frame * Vector3(0.0, 0.05, 60.0))
	await _frames(5)
	_check(is_equal_approx(leg.environment.fog_density, clear) and absf(leg.track_gap(player) - 60.0) < 0.1,
		"60 m from the track the air is as clear as on it")
	_check(player.hud.location_text() == "Zone 1 - Dry Flats", "the HUD names the zone")
	player.teleport(frame * Vector3(0.0, 0.05, 135.0))
	player.yaw = frame.basis.get_euler().y + PI
	player.pitch = 0.0
	player.stamina = Player.MAX_STAMINA
	_notices.clear()
	await _hold([&"move_forward", &"sprint"], 5.0)
	var gap: float = leg.track_gap(player)
	_check(gap > 149.5 and gap < 150.01, "the fog stops anyone 150 m from the track (%.2f m)" % gap)
	_check(_notices == ["The fog is too thick out here - stay near the track"], "and says so, once")
	_check(leg.environment.fog_density > clear * 4.9, "out there it is five times as thick")
	player.yaw += PI
	await _hold([&"move_forward"], 2.0)
	gap = leg.track_gap(player)
	_check(gap < 143.0 and leg.environment.fog_density < clear * 4.8, "walking back in thins it again (%.1f m)" % gap)


# --- Riding must look smooth on frames that fall between physics ticks ----------

func _test_ride_smoothness() -> void:
	print("ride smoothness")
	var leg := await _load_leg(7)
	var player: Player = leg.player
	var car: Railcar = leg.railcar
	await _board(leg)
	car.set_throttle(true)
	await _until(func() -> bool: return is_equal_approx(car.speed, Railcar.MAX_SPEED), 10.0)
	# Fewer physics ticks than frames, so most frames show an in-between state.
	Engine.physics_ticks_per_second = 45
	for i in 10:
		await get_tree().process_frame
	_watch_seen.clear()
	_watch_fractions.clear()
	_watch_car = car
	_watch_rig = player._rig
	for i in 120:
		await get_tree().process_frame
	_watch_rig = null
	Engine.physics_ticks_per_second = FPS
	await _frames(5)

	var wobble := 0.0
	for seen in _watch_seen:
		wobble = maxf(wobble, seen.distance_to(_watch_seen[0]))
	var spread: float = _watch_fractions.max() - _watch_fractions.min()
	_check(_watch_seen.size() >= 119 and spread > 0.5, "frames are drawn between physics ticks")
	_check(leg.path.piece_at(car.distance).turn == 0.0 and wobble < 0.002,
		"seen from the driving spot the moving railcar holds perfectly still (%.4f m of wobble)" % wobble)
	car.set_throttle(false)


# --- A whole trip from Station 1 to Station 2, played through the controls --------

func _test_full_ride() -> void:
	print("full ride")
	var leg := await _load_leg(2024, true)
	var player: Player = leg.player
	var car: Railcar = leg.railcar
	var station: Station = leg.stations[0]
	var run := Game.run
	var destination: float = leg.path.pieces[-1].feature_distance()

	var bag: MoneyBag = station.money_bags[0]
	await _aim(player, bag.global_position + Vector3(0.0, 0.05 - Station.BAG_TABLE_HEIGHT, 1.6),
		bag.global_position + Vector3(0.0, 0.25, 0.0))
	_press_key(KEY_E)
	await _frames(3)
	await _face_offer(station, player, &"coal")
	_press_key(KEY_E)
	await _frames(3)
	await _board(leg)
	await _use(player, car.firebox)
	_check(is_equal_approx(run.fuel, 0.9) and player.state.money == 35, "one coal from the store brings the tank to 90%")
	_notices.clear()
	await _use(player, car.throttle_lever, 0.3)

	var cleared := 0
	var worst_slip := 0.0
	var ticks := 0
	var arrived := false
	while ticks < 420 * FPS and not arrived:
		await get_tree().physics_frame
		ticks += 1
		if car.throttle:
			worst_slip = maxf(worst_slip, _on_car(car, player).distance_to(Railcar.DRIVER_SPOT))
			if destination - car.distance < 19.0:
				await _use(player, car.throttle_lever, 0.3)
		elif car.speed == 0.0:
			if absf(destination - car.distance) <= Railcar.STOP_RANGE:
				arrived = true
			else:
				# Halted by rubble: get down, dig it away, climb back up and go on.
				var pile: Diggable = leg.rubble[0]
				await _aim(player, pile.to_global(Vector3(0.0, 0.05, 2.6)), pile.to_global(Vector3(0.0, 0.5, 0.0)))
				for i in 3:
					_press_key(KEY_E)
					await _frames(3)
				cleared += 1
				await _board(leg)
				await _use(player, car.throttle_lever, 0.3)
	await _frames(5)
	_check(arrived and run.station == 2 and _notices.has("Arrived at Station 2"),
		"the railcar reaches Station 2 (%.0f s of game time)" % (ticks / float(FPS)))
	_check(cleared == 2 and leg.rubble.is_empty(), "after clearing both rubble piles on the way")
	_check(worst_slip < 0.1, "the driver never slips from the driving spot (%.3f m at most)" % worst_slip)
	_check(run.fuel > 0.14 and run.fuel < 0.17, "the 3 km cost three quarters of a tank (%.1f%% left)" % (run.fuel * 100.0))
	_check(player.hud.location_text() == "Station 2" and player.hud.drive_text().begins_with("At Station 2"),
		"the HUD shows Station 2")
	_check(player.state.is_alive(), "a driver who clears rubble quickly and drives on survives the zone (%d health left)" % ceili(player.state.health))


# --- Combat: enemies, weapons, healing ---------------------------------------------

func _test_combat() -> void:
	print("combat")
	var leg := await _load_leg(7)
	var player: Player = leg.player
	var state := player.state
	var hud := player.hud
	var inventory := state.inventory
	# Open ground on the far side of the track from the station.
	var field := Vector3(40.0, 0.05, 30.0)
	var ahead := Vector3(1.0, 0.0, 0.0)
	_check(leg.enemies.is_empty() and state.health == 100.0 and hud.health_text() == "100", "a run starts at full health")

	# Sight, the chase and the blow.
	player.teleport(field)
	await _frames(10)
	var husk: Enemy = leg.spawn_enemy(&"husk", field + Vector3(30.0, -0.05, 0.0))
	await _frames(FPS)
	_check(husk.mode == Enemy.Mode.IDLE and absf(husk.global_position.x - 70.0) < 0.05, "a husk 30 m away does not notice the player")
	player.teleport(field + ahead * 10.0)
	await _frames(20)
	_check(husk.mode == Enemy.Mode.CHASE and husk.target == player, "from 20 m it does, and comes")
	var from := husk.global_position
	await _frames(2 * FPS)
	var walked := from.x - husk.global_position.x
	_check(walked > 4.0 and walked < 4.5, "it shambles along at 2.2 m/s (%.2f m in 2 s)" % walked)
	await _until(func() -> bool: return state.health < 100.0, 12.0)
	_check(state.health == 90.0 and hud.health_text() == "90", "when it reaches the player it hits for 10")
	_check(hud.hurt_flash() > 0.2, "the screen flashes red")
	var gap := husk.global_position.distance_to(player.global_position)
	_check(gap < 1.75, "it strikes from arm's length (%.2f m)" % gap)
	await _frames(FPS)
	_check(state.health == 90.0, "the next blow does not come within a second")
	await _frames(int(0.4 * FPS))
	_check(state.health == 80.0, "but 1.2 s after the first")
	await _until(func() -> bool: return husk.mode == Enemy.Mode.WINDUP, 3.0)
	player.teleport(player.global_position - ahead * 4.0)
	await _frames(int(0.6 * FPS))
	_check(state.health == 80.0, "stepping back while it winds up makes the blow miss")

	# The stone shovel.
	husk.set_physics_process(false)
	player.teleport(husk.global_position - ahead * 4.0 + Vector3(0.0, 0.05, 0.0))
	await _frames(5)
	await _strike(player, husk)
	_check(husk.health == 40.0, "a swing from 4 m away does not reach")
	player.teleport(husk.global_position - ahead * 2.0 + Vector3(0.0, 0.05, 0.0))
	await _frames(5)
	player.yaw = 0.0
	player.pitch = 0.0
	await _press_attack()
	_check(husk.health == 40.0, "nor does a swing in another direction")
	await _strike(player, husk)
	_check(husk.health == 25.0 and husk._bar.visible, "a blow with the stone shovel does 15 damage and shows the enemy's health")
	await _strike(player, husk)
	await _strike(player, husk)
	var drops := _coin_drops()
	_check(not is_instance_valid(husk) and leg.enemies.is_empty() and state.kills == 1, "three blows kill a husk")
	_check(drops.size() == 1 and drops[0].amount == 3 and drops[0].global_position.distance_to(player.global_position) > 1.5,
		"it leaves $3 in coins where it fell")
	var money := state.money
	_notices.clear()
	player.teleport(drops[0].global_position + Vector3(0.0, 0.05, 0.0))
	await _frames(3)
	_check(state.money == money + 3 and _notices == ["+$3"] and _coin_drops().is_empty(), "walking over the coins collects them")

	# Hatchet, sword and torch.
	player.teleport(field)
	player.yaw = -PI / 2.0
	player.pitch = 0.0
	inventory.add(&"hatchet")
	inventory.add(&"sword")
	inventory.add(&"torch")
	_press_key(KEY_2)
	var target := _dummy(leg, &"husk", field + Vector3(2.0, -0.05, 0.0))
	await _frames(5)
	await _strike(player, target)
	_check(target.health == 10.0, "the hatchet does 30 damage")
	await _clear_field(leg)

	var left := _dummy(leg, &"husk", field + Vector3(2.0, -0.05, -0.8))
	var right := _dummy(leg, &"husk", field + Vector3(2.0, -0.05, 0.8))
	_press_key(KEY_1)
	await _frames(5)
	await _strike(player, left)
	_check(left.health == 25.0 and right.health == 40.0, "the shovel hits only the enemy aimed at")
	_press_key(KEY_3)
	player.yaw = -PI / 2.0
	player.pitch = 0.0
	await _frames(5)
	await _press_attack()
	_check(not is_instance_valid(left) and not is_instance_valid(right) and state.kills == 3 and _coin_drops().size() == 2,
		"one sweep of the sword does 45 damage to both")
	await _clear_field(leg)

	_press_key(KEY_4)
	await _frames(5)
	_check(player.holds_flame() and player._flame.visible, "a torch in hand burns with a light")
	var wolf := _dummy(leg, &"fog_wolf", field + Vector3(1.8, -0.05, 0.0))
	await _strike(player, wolf)
	_check(wolf.health == 20.0 and wolf.is_burning(), "the torch does 10 damage and sets the enemy alight")
	var health_before := state.health
	wolf.set_physics_process(true)
	await _frames(FPS)
	var nearest := INF
	for i in int(3.5 * FPS):
		await get_tree().physics_frame
		nearest = minf(nearest, wolf.global_position.distance_to(player.global_position))
	_check(absf(wolf.health - 8.0) < 0.3 and not wolf.is_burning(), "the fire burns for 4 s and takes another 12 (%.1f left)" % wolf.health)
	_check(nearest > 5.0 and state.health == health_before, "a fog wolf keeps away from the torch and does not attack (never nearer than %.1f m)" % nearest)
	_press_key(KEY_1)
	await _until(func() -> bool: return state.health < health_before, 5.0)
	_check(state.health == health_before - 8.0 and not player._flame.visible, "with the torch put away it bites for 8")
	await _clear_field(leg)
	state.heal(100.0)

	# The revolver.
	inventory.remove_at(1)
	inventory.remove_at(2)
	inventory.add(&"revolver")
	inventory.add(&"ammo", 12)
	state.set_loaded_rounds(6)
	player.teleport(field)
	_press_key(KEY_2)
	await _frames(5)
	_check(hud.status_text() == "Revolver  6 / 12   [R] reload", "the HUD shows the rounds in the gun and the spare ammo")
	var far := _dummy(leg, &"husk", field + Vector3(20.0, -0.05, 0.0))
	var listener: Enemy = leg.spawn_enemy(&"husk", field + Vector3(-60.0, -0.05, 0.0))
	var deaf: Enemy = leg.spawn_enemy(&"husk", field + Vector3(-130.0, -0.05, 0.0))
	await _frames(20)
	_check(listener.mode == Enemy.Mode.IDLE and deaf.mode == Enemy.Mode.IDLE, "husks 60 m and 130 m away are unaware")
	await _strike(player, far)
	_check(not is_instance_valid(far) and state.loaded_rounds == 5 and _coin_drops().size() == 1,
		"a revolver shot kills a husk 20 m away")
	_check(hud.status_text() == "Revolver  5 / 12   [R] reload", "and uses a round")
	_check(listener.mode == Enemy.Mode.CHASE and deaf.mode == Enemy.Mode.IDLE, "the shot is heard 60 m away, not 130 m")
	await _clear_field(leg)
	player.pitch = 1.2
	await _press_attack()
	_check(state.loaded_rounds == 4, "a shot in the air is a round wasted")
	player.pitch = 0.0
	Input.action_press(&"attack")
	await _frames(FPS)
	Input.action_release(&"attack")
	await _frames(30)
	_check(state.loaded_rounds == 1, "held down, it fires every 0.45 s")
	await _press_attack()
	_notices.clear()
	await _press_attack()
	_check(state.loaded_rounds == 0 and _notices.has("Empty - press R to reload"), "an empty gun only clicks")
	_notices.clear()
	_press_key(KEY_R)
	await _frames(3)
	_check(state.loaded_rounds == 6 and inventory.count_of(&"ammo") == 6 and _notices == ["Reloaded"], "R reloads it from the ammo")
	await _press_attack(20)
	_check(state.loaded_rounds == 6, "reloading takes a moment")
	await _frames(FPS)
	await _press_attack()
	_check(state.loaded_rounds == 5, "then it shoots again")
	state.set_loaded_rounds(0)
	_press_key(KEY_R)
	await _frames(90)
	state.set_loaded_rounds(0)
	_notices.clear()
	_press_key(KEY_R)
	await _frames(3)
	_check(state.loaded_rounds == 0 and inventory.count_of(&"ammo") == 0 and _notices == ["No ammo left"], "without ammo there is nothing to reload")

	# Bandages.
	inventory.add(&"bandage", 2)
	_press_key(KEY_3)
	state.take_damage(state.health - 50.0)
	await _frames(5)
	_notices.clear()
	await _press_attack(50)
	_check(state.health == 90.0 and inventory.count_of(&"bandage") == 1 and _notices == ["+40 health"] and hud.health_text() == "90",
		"using a bandage heals 40")
	await _press_attack(50)
	_check(state.health == 100.0 and inventory.count_of(&"bandage") == 0, "the next one tops health up to 100")
	inventory.add(&"bandage")
	_notices.clear()
	await _press_attack(50)
	_check(inventory.count_of(&"bandage") == 1 and _notices == ["You are not hurt"], "an unhurt player keeps the bandage")


func _test_combat_on_railcar() -> void:
	print("combat on the railcar")
	var leg := await _load_leg(7)
	var player: Player = leg.player
	var car: Railcar = leg.railcar
	var state := player.state

	# Ramming.
	await _board(leg)
	var husk := _dummy(leg, &"husk", car.to_global(Vector3(60.0, 0.0, 0.0)))
	var alpha := _dummy(leg, &"alpha_wolf", car.to_global(Vector3(80.0, 0.0, 0.0)))
	car.set_throttle(true)
	await _until(func() -> bool: return car.distance > 185.0, 20.0)
	var drops := _coin_drops()
	_check(not is_instance_valid(husk) and drops.size() == 1 and absf(drops[0].global_position.z) > 2.0,
		"at full speed the railcar kills a husk on the track and throws it clear")
	_check(state.kills == 0, "which is nobody's kill")
	_check(is_instance_valid(alpha) and alpha.health == 30.0 and absf(alpha.global_position.z) > 2.0,
		"an alpha wolf survives the 60 damage and is thrown aside")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 5.0)
	await _clear_field(leg)

	var slow := _dummy(leg, &"husk", car.to_global(Vector3(Railcar.FRONT + 0.5, 0.0, 0.0)))
	var pushed_from := slow.global_position
	car.set_throttle(true)
	await _frames(int(1.5 * FPS))
	_check(car.speed < 3.0 and slow.health == 40.0 and slow.global_position.distance_to(pushed_from) > 1.0,
		"at walking pace an enemy on the track is only pushed along")
	await _until(func() -> bool: return slow.health < 40.0, 3.0)
	_check(car.speed >= Railcar.RAM_SPEED and car.speed < 4.2 and absf(slow.health - 20.0) < 1.0,
		"from 4 m/s on it is rammed, for 5 damage per m/s")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 5.0)
	await _clear_field(leg)

	# Boarding.
	car.place_at(100.0)
	await _board(leg)
	var boarder: Enemy = leg.spawn_enemy(&"husk", car.to_global(Vector3(Railcar.REAR - 6.0, 0.0, 0.0)))
	var aboard := func(enemy: Enemy) -> bool:
		return enemy.carrier == car and car.to_local(enemy.global_position).y > Railcar.DECK_TOP - 0.05
	await _until(func() -> bool: return aboard.call(boarder), 10.0)
	_check(aboard.call(boarder), "a husk behind the stopped railcar climbs its steps onto the deck")
	await _until(func() -> bool: return state.health < 100.0, 6.0)
	_check(state.health == 90.0, "and attacks the driver")
	car.set_throttle(true)
	await _frames(3 * FPS)
	var riding := car.to_local(boarder.global_position)
	_check(car.distance > 105.0 and riding.x > Railcar.DECK_REAR and riding.x < Railcar.FRONT and absf(riding.z) < Railcar.HALF_WIDTH
		and absf(riding.y - Railcar.DECK_TOP) < 0.05, "once aboard it rides along when the railcar leaves")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 5.0)
	await _clear_field(leg)
	state.heal(100.0)

	await _board(leg)
	var beside: Enemy = leg.spawn_enemy(&"husk", car.to_global(Vector3(-0.3, 0.0, 5.0)))
	await _until(func() -> bool: return state.health < 100.0, 8.0)
	_check(state.health == 90.0 and not aboard.call(beside) and absf(beside.global_position.y) < 0.05,
		"a husk coming from the side hits the driver from the ground")
	await _clear_field(leg)
	state.heal(100.0)

	# Standing on the far edge of the deck, out of its reach.
	player.teleport(car.to_global(Vector3(-0.3, Railcar.DECK_TOP + 0.02, -0.85)))
	var flanker: Enemy = leg.spawn_enemy(&"husk", car.to_global(Vector3(-1.0, 0.0, 7.0)))
	await _until(func() -> bool: return aboard.call(flanker), 20.0)
	_check(aboard.call(flanker) and state.health == 100.0, "one that cannot reach across the deck walks round to the steps and boards")


# --- Bodies: carrying, the flatbed, the rope and the bounty -------------------------

func _test_bodies() -> void:
	print("bodies")
	var leg := await _load_leg(7)
	var player: Player = leg.player
	var car: Railcar = leg.railcar
	var state := player.state
	var hud := player.hud
	var inventory := state.inventory
	var path: TrackPath = leg.path
	var field := Vector3(40.0, 0.05, 30.0)

	player.teleport(field)
	player.yaw = -PI / 2.0
	var alpha := _dummy(leg, &"alpha_wolf", field + Vector3(3.0, -0.05, 0.0))
	await _frames(5)
	alpha.take_damage(90.0, player)
	await _frames(3)
	var bodies := _bodies()
	_check(bodies.size() == 1 and _coin_drops().is_empty() and state.kills == 1, "a dead alpha wolf leaves a body and no coins")
	var body: Body = bodies[0]
	_check(body.value == 30 and body.title == "Alpha wolf" and absf(body.global_position.y) < 0.01
		and body.global_position.distance_to(field + Vector3(3.0, -0.05, 0.0)) < 0.1, "the body lies where it fell and is worth $30")

	await _aim(player, body.global_position + Vector3(-2.0, 0.05, 0.0), body.global_position + Vector3(0.0, 0.3, 0.0))
	_check(player.focus_prompt == "Pick up the alpha wolf's body - bounty $30", "looking at it offers to pick it up")
	_press_key(KEY_E)
	await _frames(3)
	_check(player.carried_body == body and hud.status_text() == "Carrying the alpha wolf's body  -  [G] put it down",
		"E lifts the body, and the HUD says so")
	_check(not player._hand.visible and player.focus_prompt == "", "the hands are full: the item in hand is put away")

	var start := player.global_position
	await _hold([&"move_forward"], 1.0)
	var paced := start.distance_to(player.global_position)
	_check(paced > 3.1 and paced < 3.5, "carrying it slows walking by 30%% (%.2f m in 1 s)" % paced)
	await _frames(10)
	var bystander := _dummy(leg, &"husk", player.global_position + Vector3(1.6, -0.05, 0.0))
	await _frames(3)
	await _strike(player, bystander)
	_press_key(KEY_2)
	await _frames(3)
	_check(bystander.health == 40.0 and inventory.selected == 0, "with a body in the arms there is no fighting or changing items")
	await _clear_field(leg)

	player.yaw = -PI / 2.0
	player.pitch = 0.0
	var feet := player.global_position
	_press_key(KEY_G)
	await _frames(3)
	_check(player.carried_body == null and body.get_parent() == leg
		and body.global_position.distance_to(Vector3(feet.x + 1.2, 0.0, feet.z)) < 0.1 and player._hand.visible,
		"G lays it on the ground in front of the player")

	# The flatbed.
	await _look(player, body, 0.3)
	_press_key(KEY_E)
	await _frames(3)
	player.teleport(car.to_global(Vector3(-0.6, Railcar.DECK_TOP + 0.02, 0.0)))
	_face_along(player, car, -1.0)
	await _frames(8)
	_press_key(KEY_G)
	await _frames(3)
	_check(body.railcar == car and car.cargo_count() == 1 and body.get_parent() == car
		and car.to_local(body.global_position).distance_to(Railcar.CARGO_PLACES[car.cargo.find(body)]) < 0.01,
		"put down on the deck, it goes onto a cargo place of the flatbed")
	await _look(player, body, 0.2)
	_check(player.focus_prompt == "Pick up the alpha wolf's body - bounty $30\nNot tied down: it will slide off in curves",
		"the prompt warns that it is loose")

	var curve: TrackPiece = null
	for piece in path.pieces:
		if piece.turn != 0.0 and curve == null:
			curve = piece
	car.place_at(curve.offset - 30.0)
	await _board(leg)
	_notices.clear()
	car.set_throttle(true)
	await _until(func() -> bool: return car.distance > curve.offset, 12.0)
	_check(body.railcar == car and car.speed > Railcar.SLIDE_SPEED, "on straight track a loose body stays put at any speed")
	await _until(func() -> bool: return body.railcar == null, 6.0)
	var slid_after := (car.distance - curve.offset) / car.speed
	var frame := path.transform_at(path.closest_distance(body.global_position))
	var landed := frame.affine_inverse() * body.global_position
	_check(body.railcar == null and car.cargo_count() == 0 and body.get_parent() == leg and slid_after > 1.0 and slid_after < 2.2,
		"about 1.5 s into a fast curve it slides off the flatbed")
	_check(absf(absf(landed.z) - 3.0) < 0.4 and landed.z * curve.turn > 0.0 and absf(body.global_position.y) < 0.01,
		"and lands beside the track on the outside of the bend (%.1f m out)" % absf(landed.z))
	_check(_notices.has("A body slid off the flatbed - tie bodies down with rope"), "the driver is told")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 5.0)

	# The rope.
	await _aim(player, body.global_position + frame.basis.z * signf(landed.z) * 2.2 + Vector3(0.0, 0.05, 0.0),
		body.global_position + Vector3(0.0, 0.3, 0.0))
	_press_key(KEY_E)
	await _frames(3)
	_check(player.carried_body == body, "it can be picked up again")
	player.teleport(car.to_global(Vector3(-0.6, Railcar.DECK_TOP + 0.02, 0.0)))
	_face_along(player, car, -1.0)
	await _frames(8)
	_press_key(KEY_G)
	await _frames(3)
	inventory.add(&"rope")
	_press_key(KEY_2)
	await _look(player, body, 0.2)
	_check(player.focus_prompt == "Pick up the alpha wolf's body - bounty $30\n[Left mouse] Tie it down with the rope",
		"with a rope in hand the prompt offers to tie it down")
	_notices.clear()
	await _press_attack()
	_check(body.tied and inventory.count_of(&"rope") == 0 and _notices == ["Tied down"], "the left mouse button ties it down and uses the rope")
	_check(player.focus_prompt == "Untie and pick up the alpha wolf's body", "the prompt now offers to untie it")
	car.place_at(curve.offset - 30.0)
	await _board(leg)
	car.set_throttle(true)
	await _until(func() -> bool: return car.distance > curve.offset + curve.length, 30.0)
	_check(body.tied and body.railcar == car and car.cargo_count() == 1
		and car.to_local(body.global_position).distance_to(Railcar.CARGO_PLACES[car.cargo.find(body)]) < 0.01,
		"a tied body rides through the whole curve")
	car.set_throttle(false)
	await _until(func() -> bool: return car.speed == 0.0, 5.0)
	await _look(player, body, 0.2)
	_press_key(KEY_E)
	await _frames(3)
	_check(player.carried_body == body and not body.tied and inventory.count_of(&"rope") == 1 and car.cargo_count() == 0,
		"picking it up unties it and gives the rope back")

	var extras: Array[Body] = []
	for i in 4:
		var extra := Body.create(&"alpha_wolf")
		car.load_body(extra, car.global_position)
		extras.append(extra)
	player.teleport(car.to_global(Vector3(-0.6, Railcar.DECK_TOP + 0.02, 0.0)))
	_face_along(player, car, -1.0)
	await _frames(8)
	_notices.clear()
	_press_key(KEY_G)
	await _frames(3)
	_check(car.cargo_count() == 4 and player.carried_body == body and _notices == ["The flatbed is full"],
		"the flatbed holds four bodies and refuses a fifth")
	for extra in extras:
		car.unload_body(extra)
		extra.free()

	# The bounty.
	var station: Station = leg.stations[0]
	var square := station.bounty
	_check(square.global_position.distance_to(Vector3(-11.5, 0.0, -5.8)) < 0.01, "Station 1 has a bounty square at the end of its platform")
	player.teleport(Vector3(-8.0, 0.05, -2.0))
	player.yaw = 0.0
	player.pitch = 0.0
	await _frames(8)
	_notices.clear()
	_press_key(KEY_G)
	await _frames(3)
	_check(is_instance_valid(body) and body.get_parent() == leg and _notices.is_empty(), "a body laid beside the square is not bought")
	await _look(player, body, 0.3)
	_press_key(KEY_E)
	await _frames(3)
	player.teleport(square.global_position + Vector3(0.0, 0.05, 1.0))
	player.yaw = 0.0
	await _frames(8)
	var money := state.money
	_press_key(KEY_G)
	await _frames(30)
	_check(not is_instance_valid(body) and _bodies().is_empty() and player.carried_body == null, "laid on the square, the body disappears")
	_check(_notices == ["Bounty paid: $30 for the alpha wolf"], "the office announces the bounty")
	var bag := _nearest_money_bag(square.global_position)
	_check(bag != null and bag.amount == 30 and absf(bag.global_position.y) < 0.01 and state.money == money,
		"and a money bag with $30 drops out")
	await _look(player, bag, 0.25)
	_press_key(KEY_E)
	await _frames(3)
	_check(state.money == money + 30, "which is the player's to take")

	# Dying on the deck.
	car.place_at(100.0)
	var stowaway := _dummy(leg, &"alpha_wolf", car.to_global(Vector3(-2.0, Railcar.DECK_TOP, 0.3)))
	await _frames(3)
	stowaway.take_damage(90.0, player)
	await _frames(3)
	bodies = _bodies()
	_check(bodies.size() == 1 and bodies[0].railcar == car and car.cargo_count() == 1,
		"an alpha wolf killed on the deck drops straight onto the flatbed")


# --- The zone's own enemies ---------------------------------------------------------

func _test_zone_enemies() -> void:
	print("zone enemies")
	var leg := await _load_leg(7, true)
	var player: Player = leg.player
	var car: Railcar = leg.railcar
	var path: TrackPath = leg.path
	var expected := 0
	for i in path.pieces.size():
		expected += DryFlats.spawn_plan(path.pieces[i], i, 1).size()
	var alphas: Array = leg.enemies.filter(func(enemy: Enemy) -> bool: return enemy.def.id == &"alpha_wolf")
	_check(leg.enemies.size() == expected and expected >= 9, "the zone is filled from its spawn plan (%d enemies on this track)" % expected)
	_check(alphas.size() == 1, "among them one alpha wolf")
	await _frames(2 * FPS)
	_check(leg.enemies.all(func(enemy: Enemy) -> bool: return enemy.mode == Enemy.Mode.IDLE) and player.state.health == 100.0,
		"at Station 1 nothing is hunting the player yet")
	var grounded: bool = leg.enemies.all(func(enemy: Enemy) -> bool: return absf(enemy.global_position.y) < 0.05)
	_check(grounded, "every enemy stands on the ground")

	var pile: Diggable = leg.rubble[0]
	var at: float = pile.get_meta(&"distance")
	car.place_at(at - 90.0)
	await _board(leg)
	car.set_throttle(true)
	await _until(func() -> bool: return not car.throttle, 20.0)
	var hunting := 0
	for enemy: Enemy in leg.enemies:
		if (enemy.def.id == &"husk" and enemy.mode != Enemy.Mode.IDLE
				and enemy.global_position.distance_to(pile.global_position) < 40.0):
			hunting += 1
	_check(hunting >= 3, "the noise of the railcar wakes the husks lying in ambush by the rubble (%d coming)" % hunting)
	await _until(func() -> bool: return player.state.health < 100.0, 25.0)
	_check(player.state.health < 100.0, "left alone, they reach the stopped railcar and attack")


# --- Death ---------------------------------------------------------------------------

func _test_death() -> void:
	print("death")
	var leg := await _load_leg(7)
	var player: Player = leg.player
	var state := player.state
	var field := Vector3(40.0, 0.05, 30.0)
	player.teleport(field)
	state.take_damage(95.0)
	await _frames(5)
	_check(state.health == 5.0 and player.hud.health_text() == "5" and leg.run_over == null, "a badly hurt player is still in the run")
	var husk: Enemy = leg.spawn_enemy(&"husk", field + Vector3(3.0, -0.05, 0.0))
	await _until(func() -> bool: return not state.is_alive(), 6.0)
	await _frames(5)
	_check(not state.is_alive() and player.hud.health_text() == "0", "the next blow kills")
	_check(leg.run_over != null and Game.is_cursor_free() and player.movement_locked, "the run is over: a screen says so and frees the cursor")
	var at := player.global_position
	await _hold([&"move_forward"], 0.5)
	Input.action_press(&"attack")
	await _frames(20)
	Input.action_release(&"attack")
	_check(player.global_position.distance_to(at) < 0.05 and husk.health == 40.0, "the dead neither walk nor fight")
	await _frames(FPS)
	_check(husk.mode == Enemy.Mode.IDLE, "the husk loses interest")
	_press_key(KEY_ENTER)
	await _wait_for_scene(Game.LOBBY_SCENE)
	_check(_current_path() == Game.LOBBY_SCENE and not Game.is_in_run() and not Game.is_cursor_free(), "Enter returns to the lobby")
	leg = await _load_leg(7)
	_check(leg.player.state.health == 100.0 and leg.run_over == null and not leg.player.movement_locked, "the next run starts healthy")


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


# --- Inventory and store rules, without a scene ---------------------------------

func _test_inventory_rules() -> void:
	print("inventory rules")
	var inventory := Inventory.new()
	var changes := [0]
	inventory.changed.connect(func() -> void: changes[0] += 1)
	_check(inventory.selected == 0 and inventory.selected_id() == &"" and inventory.count_of(&"coal") == 0,
		"a new inventory is empty")
	_check(inventory.add(&"coal") == 1 and inventory.id_at(0) == &"coal" and inventory.count_at(0) == 1,
		"the first item goes into the first slot")
	_check(inventory.add(&"coal", 3) == 3 and inventory.count_at(0) == 4 and inventory.count_at(1) == 0,
		"the same item stacks in its slot")
	_check(inventory.add(&"coal") == 1 and inventory.count_at(0) == 4 and inventory.count_at(1) == 1,
		"a full stack overflows into the next slot")
	_check(inventory.add(&"sword") == 1 and inventory.add(&"hatchet") == 1 and inventory.id_at(3) == &"hatchet",
		"other items take the free slots")
	_check(inventory.add(&"sword") == 0 and inventory.add(&"torch") == 0, "nothing fits once every slot is taken")
	_check(inventory.room_for(&"coal", 5) == 3 and inventory.room_for(&"torch") == 0,
		"room is counted from open stacks and free slots")
	_check(inventory.add(&"coal", 5) == 3 and inventory.count_of(&"coal") == 8, "a partial add reports what fitted")
	_check(inventory.add(&"no_such_item") == 0, "unknown items are refused")
	changes[0] = 0
	inventory.select(2)
	_check(inventory.selected_id() == &"sword" and changes[0] == 1, "selecting a slot holds its item")
	inventory.select_offset(1)
	inventory.select_offset(1)
	_check(inventory.selected == 0, "cycling forward wraps around")
	inventory.select_offset(-1)
	_check(inventory.selected == 3, "and backward too")
	inventory.select(9)
	_check(inventory.selected == 3, "slots outside the hotbar are ignored")
	_check(not inventory.remove_at(2, 2) and inventory.id_at(2) == &"sword", "more than a slot holds cannot be removed")
	_check(inventory.remove_at(2) and inventory.id_at(2) == &"" and inventory.count_at(2) == 0,
		"removing the last item empties the slot")
	_check(inventory.find_kind(ItemDef.Kind.FUEL) == 0, "fuel is found in the first stack")
	inventory.select(1)
	_check(inventory.find_kind(ItemDef.Kind.FUEL) == 1, "the selected stack is preferred")
	_check(inventory.find_kind(ItemDef.Kind.CONSUMABLE) == -1, "a kind that is not carried is not found")


func _test_store_rules() -> void:
	print("store rules")
	var config := RunConfig.new()
	config.party_size = 2
	config.member_ids = PackedInt32Array([1, 2])
	var run := RunState.new(config)
	var one := run.player_state(1)
	var two := run.player_state(2)
	_check(one != null and two != null and run.player_state(3) == null, "every party member has a state")
	_check(one.money == 0 and one.inventory.id_at(0) == &"stone_shovel" and one.inventory.count_at(1) == 0,
		"players start with a stone shovel and no money")
	_check(is_equal_approx(run.fuel, 0.65), "the railcar starts with 65% fuel")
	_check(run.request_buy(1, &"coal", 1) == RunState.Result.NO_MONEY, "nothing can be bought without money")
	_check(run.request_load_fuel(1) == RunState.Result.NO_FUEL_ITEM, "the firebox needs a fuel item")
	_check(run.request_collect_money(1, 50) == RunState.Result.OK and one.money == 50 and two.money == 0,
		"money goes to the player who picked it up")
	_check(run.request_buy(1, &"coal", 1) == RunState.Result.OK and one.money == 35
		and one.inventory.count_of(&"coal") == 1, "coal costs $15")
	_check(run.request_buy(1, &"sword", 1) == RunState.Result.NO_MONEY and one.money == 35,
		"the $60 sword is out of reach")
	_check(run.request_buy(1, &"rifle", 1) == RunState.Result.NOT_SOLD
		and run.request_buy(1, &"stone_shovel", 1) == RunState.Result.NOT_SOLD
		and run.request_buy(1, &"no_such_item", 1) == RunState.Result.NOT_SOLD,
		"later-station, unsold and unknown items are refused")
	_check(run.request_buy(9, &"coal", 1) == RunState.Result.UNKNOWN_PLAYER
		and run.request_collect_money(9, 5) == RunState.Result.UNKNOWN_PLAYER
		and run.request_load_fuel(9) == RunState.Result.UNKNOWN_PLAYER, "strangers are refused")
	_check(run.request_buy(1, &"bandage", 1) == RunState.Result.OK and run.request_buy(1, &"torch", 1) == RunState.Result.OK
		and one.money == 15, "a bandage and a torch cost $10 each")
	_check(run.request_buy(1, &"rope", 1) == RunState.Result.NO_SPACE and one.money == 15,
		"a full hotbar refuses a new kind of item and takes no money")
	_check(run.request_buy(1, &"coal", 1) == RunState.Result.OK and one.money == 0
		and one.inventory.count_of(&"coal") == 2, "but an item that stacks still fits")
	_check(run.request_load_fuel(1) == RunState.Result.OK and is_equal_approx(run.fuel, 0.9)
		and one.inventory.count_of(&"coal") == 1, "one coal adds 25% fuel")
	_check(run.request_load_fuel(1) == RunState.Result.OK and is_equal_approx(run.fuel, 1.0)
		and one.inventory.count_of(&"coal") == 0, "the tank never goes above 100%")
	one.add_money(15)
	run.request_buy(1, &"coal", 1)
	_check(run.request_load_fuel(1) == RunState.Result.TANK_FULL and one.inventory.count_of(&"coal") == 1,
		"a full tank refuses fuel and keeps the coal")
	_check(not one.try_spend(1) and one.money == 0, "a wallet cannot go below zero")

	var ids := func(stock: Array[ItemDef]) -> Array:
		return stock.map(func(def: ItemDef) -> StringName: return def.id)
	_check(ids.call(ItemDb.stock_for_station(1)) == [&"coal", &"bandage", &"torch", &"rope", &"hatchet", &"sword"],
		"Station 1 stocks six goods")
	_check(ids.call(ItemDb.stock_for_station(4)).has(&"rifle") and not ids.call(ItemDb.stock_for_station(3)).has(&"rifle"),
		"stronger weapons arrive at later stations")
	two.add_money(15)
	_check(run.request_buy(2, &"ammo", 1) == RunState.Result.NOT_SOLD and two.money == 15,
		"the store at Station 1 has no ammo")
	_check(run.request_buy(2, &"ammo", 2) == RunState.Result.OK and two.inventory.count_of(&"ammo") == 12 and two.money == 0,
		"the store at Station 2 sells it twelve at a time")

	var burning := RunState.new(config)
	burning.burn_fuel(0.25)
	_check(is_equal_approx(burning.fuel, 0.4), "burning fuel lowers the tank")
	burning.burn_fuel(5.0)
	_check(burning.fuel == 0.0, "the tank cannot go below empty")
	_check(not burning.request_arrive(1) and burning.station == 1, "the run begins at Station 1")
	_check(burning.request_arrive(2) and burning.station == 2 and not burning.request_arrive(2),
		"arriving at a new station is recorded once")


# --- Combat and spawn rules, without a scene ---------------------------------------

func _test_combat_rules() -> void:
	print("combat rules")
	var config := RunConfig.new()
	config.member_ids = PackedInt32Array([1])
	var run := RunState.new(config)
	var state := run.player_state(1)
	var inventory := state.inventory
	var deaths := [0]
	state.died.connect(func() -> void: deaths[0] += 1)
	_check(state.health == 100.0 and state.is_alive(), "players start with 100 health")
	_check(run.request_damage(1, 30.0) == RunState.Result.OK and state.health == 70.0, "damage lowers it")
	_check(run.request_damage(9, 5.0) == RunState.Result.UNKNOWN_PLAYER, "strangers cannot be hurt")

	_check(run.request_heal(1) == RunState.Result.NO_ITEM and state.health == 70.0, "healing needs a healing item in hand")
	inventory.add(&"bandage", 2)
	inventory.select(1)
	_check(run.request_heal(1) == RunState.Result.OK and state.health == 100.0 and inventory.count_of(&"bandage") == 1,
		"a bandage heals 40, never past 100, and is used up")
	_check(run.request_heal(1) == RunState.Result.NOT_HURT and inventory.count_of(&"bandage") == 1,
		"at full health the bandage is kept")

	inventory.select(0)
	_check(run.request_fire(1) == RunState.Result.NO_ITEM and run.request_reload(1) == RunState.Result.NO_ITEM,
		"a shovel cannot shoot or be reloaded")
	state.add_money(105)
	_check(run.request_buy(1, &"revolver", 2) == RunState.Result.OK and state.loaded_rounds == 6,
		"a revolver is sold loaded with 6 rounds")
	inventory.select(2)
	for i in 6:
		run.request_fire(1)
	_check(state.loaded_rounds == 0 and run.request_fire(1) == RunState.Result.NO_AMMO, "six shots empty it")
	_check(run.request_reload(1) == RunState.Result.NO_AMMO, "it cannot be reloaded without ammo")
	run.request_buy(1, &"ammo", 2)
	_check(run.request_reload(1) == RunState.Result.OK and state.loaded_rounds == 6 and inventory.count_of(&"ammo") == 6,
		"reloading moves 6 rounds out of the ammo")
	_check(run.request_reload(1) == RunState.Result.FULL and inventory.count_of(&"ammo") == 6, "a full gun takes no more")
	run.request_fire(1)
	run.request_fire(1)
	_check(run.request_reload(1) == RunState.Result.OK and state.loaded_rounds == 6 and inventory.count_of(&"ammo") == 4,
		"a partial reload takes only what is missing")

	inventory.remove_at(1)
	inventory.add(&"torch")
	inventory.select(1)
	_check(not run.burn_torch(1, 299.0) and inventory.count_of(&"torch") == 1, "a torch burns for five minutes")
	_check(run.burn_torch(1, 1.5) and inventory.count_of(&"torch") == 0 and state.torch_left == 300.0,
		"then it is gone, and the next torch starts fresh")
	inventory.select(0)
	_check(not run.burn_torch(1, 1000.0), "nothing burns while no torch is in hand")

	run.request_damage(1, 250.0)
	_check(state.health == 0.0 and not state.is_alive() and deaths[0] == 1, "health stops at zero and the player dies once")
	_check(run.request_damage(1, 5.0) == RunState.Result.DEAD and run.request_heal(1) == RunState.Result.DEAD
		and run.request_fire(1) == RunState.Result.DEAD and deaths[0] == 1, "the dead take no damage, healing or shots")

	var husk := EnemyDb.get_def(&"husk")
	var wolf := EnemyDb.get_def(&"fog_wolf")
	var alpha := EnemyDb.get_def(&"alpha_wolf")
	_check(husk.max_health == 40.0 and husk.coins == 3 and husk.body_value == 0 and not husk.fears_fire,
		"a husk has 40 health and is worth $3")
	_check(wolf.max_health == 30.0 and wolf.coins == 4 and wolf.fears_fire and wolf.speed > husk.speed * 2.0,
		"a fog wolf has 30 health, is worth $4, is fast and fears fire")
	_check(alpha.max_health == 90.0 and alpha.coins == 0 and alpha.body_value == 30 and not alpha.fears_fire,
		"an alpha wolf has 90 health and pays only as a body, $30")


func _test_spawn_rules() -> void:
	print("spawn rules")
	var quiet_ok := true
	var ambush_ok := true
	var lair_ok := true
	var clear_ok := true
	var spaced_ok := true
	var crowd_ok := true
	var total := 0
	for layout_seed in 100:
		var path := TrackLayout.generate(layout_seed, 1)
		for i in path.pieces.size():
			var piece := path.pieces[i]
			var plan := DryFlats.spawn_plan(piece, i, 1)
			total += plan.size()
			var kinds := {}
			for spawn in plan:
				kinds[spawn.kind] = kinds.get(spawn.kind, 0) + 1
				var centre := path.transform_at(path.closest_distance(spawn.at)).origin
				clear_ok = clear_ok and spawn.at.distance_to(centre) > 9.0
			for a in plan.size():
				for b in a:
					spaced_ok = spaced_ok and plan[a].at.distance_to(plan[b].at) > 1.0
			if piece.feature == TrackPiece.Feature.STATION or i <= 1:
				quiet_ok = quiet_ok and plan.is_empty()
			if piece.feature == TrackPiece.Feature.RUBBLE:
				var pile := piece.transform_at(piece.feature_along).origin
				ambush_ok = ambush_ok and kinds.size() == 1 and kinds.get(&"husk", 0) >= 3 and kinds.get(&"husk", 0) <= 4
				for spawn in plan:
					var gap: float = spawn.at.distance_to(pile)
					ambush_ok = ambush_ok and gap > 15.0 and gap < 31.0
				crowd_ok = crowd_ok and DryFlats.spawn_plan(piece, i, 4).size() == roundi(plan.size() * 2.5)
			if piece.feature == TrackPiece.Feature.TOWER:
				lair_ok = lair_ok and kinds.size() == 2 and kinds.get(&"alpha_wolf", 0) == 1 and kinds.get(&"fog_wolf", 0) == 2
				crowd_ok = crowd_ok and DryFlats.spawn_plan(piece, i, 4).size() == 6
	_check(quiet_ok, "stations and the first stretch out of them have no enemies")
	_check(ambush_ok, "3 or 4 husks lie in ambush 15 to 31 m from every rubble pile")
	_check(lair_ok, "one alpha wolf and two fog wolves lair at every water tower")
	_check(clear_ok, "nothing spawns within 9 m of the track")
	_check(spaced_ok, "members of a group do not stand inside each other")
	_check(crowd_ok, "a party of four meets groups two and a half times as large, but still one alpha")
	_check(total > 2000 and total < 4500, "a zone holds about 30 enemies (%.1f on average)" % (total / 100.0))
	var path := TrackLayout.generate(7, 1)
	var same := true
	for i in path.pieces.size():
		var first := DryFlats.spawn_plan(path.pieces[i], i, 1)
		var second := DryFlats.spawn_plan(path.pieces[i], i, 1)
		same = same and first.size() == second.size()
		for j in mini(first.size(), second.size()):
			same = same and first[j].kind == second[j].kind and first[j].at.is_equal_approx(second[j].at)
	_check(same, "the same track always holds the same enemies")


# --- Track layout and geometry, without a scene ----------------------------------

func _test_track_rules() -> void:
	print("track rules")
	var path := TrackLayout.generate(7, 1)
	var first: TrackPiece = path.pieces[0]
	var last: TrackPiece = path.pieces[-1]
	_check(path.pieces.size() == 16 and is_equal_approx(path.length, 3200.0), "a leg is 16 pieces of 200 m")
	_check(first.feature == TrackPiece.Feature.STATION and first.station_number == 1 and first.turn == 0.0
		and last.feature == TrackPiece.Feature.STATION and last.station_number == 2 and last.turn == 0.0,
		"it runs from Station 1 to Station 2, both on straight track")
	_check(is_equal_approx(last.feature_distance() - first.feature_distance(), 3000.0), "the stations are 3 km apart")
	_check(_describe(TrackLayout.generate(7, 1)) == _describe(path), "the same seed always gives the same track")
	_check(_describe(TrackLayout.generate(8, 1)) != _describe(path)
		and _describe(TrackLayout.generate(7, 2)) != _describe(path), "another seed or another leg gives another track")

	var expected := TrackLayout.ZONE_FEATURES.duplicate()
	expected.append_array([TrackPiece.Feature.NONE, TrackPiece.Feature.NONE])
	expected.sort()
	var headings_ok := true
	var features_ok := true
	var joints_ok := true
	var forward_ok := true
	var curved := 0
	for layout_seed in 200:
		var track := TrackLayout.generate(layout_seed, 1)
		var heading := 0.0
		var features := []
		for i in track.pieces.size():
			var piece := track.pieces[i]
			heading += piece.turn
			headings_ok = headings_ok and absf(heading) <= TrackLayout.MAX_HEADING + 0.001
			forward_ok = forward_ok and piece.transform_at(piece.length).origin.x > piece.start.origin.x + 100.0
			if piece.turn != 0.0:
				curved += 1
			if i > 0:
				var a := track.transform_at(piece.offset - 0.001)
				var b := track.transform_at(piece.offset + 0.001)
				joints_ok = joints_ok and a.origin.distance_to(b.origin) < 0.01 and a.basis.x.dot(b.basis.x) > 0.9999
			if i > 0 and i < track.pieces.size() - 1:
				features.append(piece.feature)
		features_ok = features_ok and features[0] == TrackPiece.Feature.NONE and features[-1] == TrackPiece.Feature.NONE
		features.sort()
		features_ok = features_ok and features == expected
	_check(headings_ok, "no track turns more than 48 degrees away from its start")
	_check(forward_ok, "every piece leads onward, so a track cannot cross itself")
	_check(joints_ok, "pieces join without a gap or a kink")
	_check(features_ok, "every zone has 2 rubble piles, 2 barns, a wreck, 3 caches and a water tower")
	_check(curved > 1000 and curved < 2200, "about half of the zone pieces are curves (%d of 2800)" % curved)

	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var worst_step := 0.0
	var worst_found := 0.0
	for i in 400:
		var distance := rng.randf_range(1.0, path.length - 2.0)
		var here := path.transform_at(distance)
		worst_step = maxf(worst_step, absf(here.origin.distance_to(path.transform_at(distance + 1.0).origin) - 1.0))
		var beside := here * Vector3(0.0, 0.0, rng.randf_range(-140.0, 140.0))
		worst_found = maxf(worst_found, absf(path.closest_distance(beside) - distance))
	_check(worst_step < 0.002, "distance along the track is in metres (off by %.4f at most)" % worst_step)
	_check(worst_found < 0.05, "the nearest point of the track is found from either side (off by %.3f m at most)" % worst_found)
	_check(is_zero_approx(path.closest_distance(path.transform_at(0.0) * Vector3(-50.0, 0.0, 20.0)))
		and is_equal_approx(path.closest_distance(path.transform_at(path.length) * Vector3(50.0, 0.0, 20.0)), path.length),
		"beyond its ends the nearest point is the end of the track")


func _describe(path: TrackPath) -> String:
	var text := ""
	for piece in path.pieces:
		var bend := "L" if piece.turn > 0.0 else ("R" if piece.turn < 0.0 else "S")
		text += "%d%s%d/%d " % [piece.feature, bend, roundi(piece.feature_along), roundi(piece.feature_side)]
	return text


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


## Starts a run. The zone is empty of enemies unless asked for, so that each
## test meets only the ones it brings.
func _load_leg(run_seed: int, with_enemies := false) -> Node3D:
	var config := RunConfig.new()
	config.member_ids = PackedInt32Array([Game.LOCAL_PLAYER_ID])
	config.run_seed = run_seed
	Game.enemies_enabled = with_enemies
	await Game.start_run(config)
	Game.enemies_enabled = true
	await _frames(30)
	return get_tree().current_scene


## An enemy that stands still and does nothing, to be hit.
func _dummy(leg: Node3D, kind: StringName, at: Vector3) -> Enemy:
	var enemy: Enemy = leg.spawn_enemy(kind, at)
	enemy.set_physics_process(false)
	return enemy


## Removes every enemy and coin drop without rewards.
func _clear_field(leg: Node3D) -> void:
	for enemy: Enemy in leg.enemies.duplicate():
		enemy.queue_free()
	leg.enemies.clear()
	for drop in get_tree().get_nodes_in_group(&"coin_drops"):
		drop.queue_free()
	await _frames(2)


func _look_point(player: Player, point: Vector3) -> void:
	var direction := (point - player.eye_transform().origin).normalized()
	player.yaw = atan2(-direction.x, -direction.z)
	player.pitch = asin(direction.y)
	await _frames(2)


## Holds the attack button long enough for one use, then waits out the cooldown.
func _press_attack(wait := 42) -> void:
	Input.action_press(&"attack")
	await _frames(3)
	Input.action_release(&"attack")
	await _frames(wait)


## Looks at an enemy and uses the item in hand on it once.
func _strike(player: Player, enemy: Enemy) -> void:
	await _look_point(player, enemy.aim_point())
	await _press_attack()


func _coin_drops() -> Array:
	return get_tree().get_nodes_in_group(&"coin_drops").filter(
		func(drop: Node) -> bool: return not drop.is_queued_for_deletion())


func _bodies() -> Array:
	return get_tree().get_nodes_in_group(&"bodies").filter(
		func(body: Node) -> bool: return not body.is_queued_for_deletion())


## Stands the player at `from`, looking at `target`.
func _aim(player: Player, from: Vector3, target: Vector3) -> void:
	player.teleport(from)
	await _frames(8)
	var direction := (target - player.eye_transform().origin).normalized()
	player.yaw = atan2(-direction.x, -direction.z)
	player.pitch = asin(direction.y)
	await _frames(3)


## Stands the player at the store counter, looking at one of the goods.
func _face_offer(station: Station, player: Player, id: StringName) -> void:
	var offer: ShopOffer = station.offers[id]
	await _aim(player, offer.to_global(Vector3(0.0, 0.05 - Station.COUNTER_HEIGHT, 1.7)),
		offer.to_global(Vector3(0.0, 0.5, 0.0)))


## Waits until `condition` holds, for at most `seconds` of game time.
func _until(condition: Callable, seconds: float) -> bool:
	for i in int(seconds * FPS):
		if condition.call():
			return true
		await get_tree().physics_frame
	return condition.call()


## A dropped item of the given kind that is not one of `ignore`.
func _find_pickup(id: StringName, ignore: Array) -> ItemPickup:
	for pickup: ItemPickup in get_tree().get_nodes_in_group(&"item_pickups"):
		if pickup.item_id == id and not ignore.has(pickup) and not pickup.is_queued_for_deletion():
			return pickup
	return null


func _nearest_money_bag(at: Vector3) -> MoneyBag:
	for bag: MoneyBag in get_tree().get_nodes_in_group(&"money_bags"):
		if bag.global_position.distance_to(at) < 0.5 and not bag.is_queued_for_deletion():
			return bag
	return null


## Puts the player on the railcar's driving spot, facing the front.
func _board(leg: Node3D) -> void:
	var car: Railcar = leg.railcar
	var player: Player = leg.player
	player.teleport(car.to_global(Railcar.DRIVER_SPOT + Vector3(0.0, 0.02, 0.0)))
	_face_along(player, car, 1.0)
	await _frames(6)


## Turns the player to look along the railcar: 1 toward its front, -1 its back.
func _face_along(player: Player, car: Railcar, way: float) -> void:
	player.yaw = car.global_rotation.y - way * PI / 2.0
	player.pitch = 0.0


## Turns the player's view to something from where they stand.
func _look(player: Player, target: Node3D, lift := 0.0) -> void:
	var direction := (target.global_position + Vector3(0.0, lift, 0.0)
		- player.eye_transform().origin).normalized()
	player.yaw = atan2(-direction.x, -direction.z)
	player.pitch = asin(direction.y)
	await _frames(3)


## Looks at something and presses the interact key.
func _use(player: Player, target: Node3D, lift := 0.0) -> void:
	await _look(player, target, lift)
	_press_key(KEY_E)
	await _frames(3)


## The player's position measured on the railcar: +X front, +Z right.
func _on_car(car: Railcar, player: Player) -> Vector3:
	return car.to_local(player.global_position)


func _scroll(button: MouseButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)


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
