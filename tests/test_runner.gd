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
	_test_inventory_rules()
	_test_store_rules()
	await _test_movement()
	await _test_world()
	await _test_portal_flow()
	await _test_station()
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
	_check(Game.is_in_run() and Game.run.config.party_size == 1 and Array(Game.run.config.member_ids) == [1],
		"the run knows its party")

	var station := get_tree().current_scene
	player = station.player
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
	var station := await _load_station()
	var player: Player = station.player
	var state := player.state
	var hud := player.hud
	var inventory := state.inventory
	_check(state != null and state == Game.run.player_state(player.player_id), "the player carries the run's state")
	_check(state.money == 0 and player.held_item() == &"stone_shovel",
		"the run starts with a stone shovel in hand and no money")
	_check(hud.money_text() == "$0" and hud.slot_text(0) == "Stone shovel" and hud.slot_text(1) == "",
		"the HUD shows the wallet and the hotbar")
	_check(player._hand.get_child_count() == 1, "the held item is shown in the hand")

	var railcar: Railcar = station.railcar
	var firebox_at := railcar.firebox.global_position
	var firebox_spot := Vector3(firebox_at.x, 0.05, firebox_at.z - 1.9)
	await _aim(player, firebox_spot, firebox_at)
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

	var open_ground := Vector3(-3.0, 0.05, 5.0)
	player.teleport(open_ground)
	player.yaw = 0.0
	player.pitch = 0.0
	_press_key(KEY_2)
	await _frames(8)
	_press_key(KEY_G)
	await _frames(3)
	var pickups := get_tree().get_nodes_in_group(&"item_pickups")
	_check(pickups.size() == 1 and inventory.count_of(&"coal") == 1 and hud.slot_text(1) == "Coal",
		"G drops one of the held item")
	var dropped: ItemPickup = pickups[0]
	_check(dropped.item_id == &"coal" and dropped.global_position.distance_to(Vector3(-3.0, 0.0, 3.8)) < 0.1,
		"it lands on the ground in front of the player")
	await _hold([&"move_forward"], 0.8)
	_check(player.global_position.z < 2.4, "a dropped item does not block the way")
	await _aim(player, open_ground, dropped.global_position + Vector3(0.0, 0.1, 0.0))
	_check(player.focus_prompt == "Pick up Coal", "looking at it offers to pick it up")
	_press_key(KEY_E)
	await _frames(3)
	_check(inventory.count_of(&"coal") == 2 and get_tree().get_nodes_in_group(&"item_pickups").is_empty(),
		"picking it up puts it back in the stack")

	_press_key(KEY_G)
	_press_key(KEY_G)
	_press_key(KEY_G)
	await _frames(3)
	pickups = get_tree().get_nodes_in_group(&"item_pickups")
	_check(pickups.size() == 2 and inventory.count_of(&"coal") == 0 and player.held_item() == &"",
		"an empty slot has nothing more to drop")
	_check(player._hand.get_child_count() == 0, "and the hand is empty")
	_press_key(KEY_E)
	await _frames(3)
	_check(inventory.count_of(&"coal") == 1 and get_tree().get_nodes_in_group(&"item_pickups").size() == 1,
		"one of the two is picked up again")

	# The store's west wall: the item must stay on the player's side of it.
	player.teleport(Vector3(-6.6, 0.05, -10.0))
	player.yaw = -PI / 2.0
	_press_key(KEY_1)
	await _frames(8)
	var shovel := player.drop_selected()
	_check(shovel != null and shovel.global_position.x < -6.0 and absf(shovel.global_position.y) < 0.05,
		"an item dropped against a wall stays on this side of it")
	await _frames(2)
	shovel.interact(player)
	_check(inventory.id_at(0) == &"stone_shovel", "the shovel can be taken back")

	await _aim(player, firebox_spot, firebox_at)
	_check(player.focus_prompt == "Load coal (+25% fuel)", "with coal the firebox offers to load it")
	_notices.clear()
	_press_key(KEY_E)
	await _frames(3)
	_check(is_equal_approx(Game.run.fuel, 0.9) and inventory.count_of(&"coal") == 0 and _notices == ["Fuel 90%"],
		"loading coal burns it and adds 25% fuel")
	_check(railcar.gauge_text() == "FUEL 90%", "the gauge follows")
	Game.run.request_buy(player.player_id, &"coal")
	Game.run.request_buy(player.player_id, &"coal")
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
	station = await _load_station()
	state = station.player.state
	_check(state.money == 0 and state.inventory.count_of(&"coal") == 0 and state.inventory.id_at(0) == &"stone_shovel"
		and is_equal_approx(Game.run.fuel, 0.65) and station.money_bags.size() == 1,
		"a new run starts from scratch")
	await _load_lobby()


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
	_check(run.request_buy(1, &"coal") == RunState.Result.NO_MONEY, "nothing can be bought without money")
	_check(run.request_load_fuel(1) == RunState.Result.NO_FUEL_ITEM, "the firebox needs a fuel item")
	_check(run.request_collect_money(1, 50) == RunState.Result.OK and one.money == 50 and two.money == 0,
		"money goes to the player who picked it up")
	_check(run.request_buy(1, &"coal") == RunState.Result.OK and one.money == 35
		and one.inventory.count_of(&"coal") == 1, "coal costs $15")
	_check(run.request_buy(1, &"sword") == RunState.Result.NO_MONEY and one.money == 35,
		"the $60 sword is out of reach")
	_check(run.request_buy(1, &"rifle") == RunState.Result.NOT_SOLD
		and run.request_buy(1, &"stone_shovel") == RunState.Result.NOT_SOLD
		and run.request_buy(1, &"no_such_item") == RunState.Result.NOT_SOLD,
		"later-station, unsold and unknown items are refused")
	_check(run.request_buy(9, &"coal") == RunState.Result.UNKNOWN_PLAYER
		and run.request_collect_money(9, 5) == RunState.Result.UNKNOWN_PLAYER
		and run.request_load_fuel(9) == RunState.Result.UNKNOWN_PLAYER, "strangers are refused")
	_check(run.request_buy(1, &"bandage") == RunState.Result.OK and run.request_buy(1, &"torch") == RunState.Result.OK
		and one.money == 15, "a bandage and a torch cost $10 each")
	_check(run.request_buy(1, &"rope") == RunState.Result.NO_SPACE and one.money == 15,
		"a full hotbar refuses a new kind of item and takes no money")
	_check(run.request_buy(1, &"coal") == RunState.Result.OK and one.money == 0
		and one.inventory.count_of(&"coal") == 2, "but an item that stacks still fits")
	_check(run.request_load_fuel(1) == RunState.Result.OK and is_equal_approx(run.fuel, 0.9)
		and one.inventory.count_of(&"coal") == 1, "one coal adds 25% fuel")
	_check(run.request_load_fuel(1) == RunState.Result.OK and is_equal_approx(run.fuel, 1.0)
		and one.inventory.count_of(&"coal") == 0, "the tank never goes above 100%")
	one.add_money(15)
	run.request_buy(1, &"coal")
	_check(run.request_load_fuel(1) == RunState.Result.TANK_FULL and one.inventory.count_of(&"coal") == 1,
		"a full tank refuses fuel and keeps the coal")
	_check(not one.try_spend(1) and one.money == 0, "a wallet cannot go below zero")

	var ids := func(stock: Array[ItemDef]) -> Array:
		return stock.map(func(def: ItemDef) -> StringName: return def.id)
	_check(ids.call(ItemDb.stock_for_station(1)) == [&"coal", &"bandage", &"torch", &"rope", &"hatchet", &"sword"],
		"Station 1 stocks six goods")
	_check(ids.call(ItemDb.stock_for_station(4)).has(&"rifle") and not ids.call(ItemDb.stock_for_station(3)).has(&"rifle"),
		"stronger weapons arrive at later stations")
	run.station = 2
	two.add_money(15)
	_check(run.request_buy(2, &"ammo") == RunState.Result.OK and two.inventory.count_of(&"ammo") == 12 and two.money == 0,
		"ammo is sold twelve at a time")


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


func _load_station() -> Node3D:
	var config := RunConfig.new()
	config.member_ids = PackedInt32Array([Game.LOCAL_PLAYER_ID])
	await Game.start_run(config)
	await _frames(30)
	return get_tree().current_scene


## Stands the player at `from`, looking at `target`.
func _aim(player: Player, from: Vector3, target: Vector3) -> void:
	player.teleport(from)
	await _frames(8)
	var direction := (target - player.eye_transform().origin).normalized()
	player.yaw = atan2(-direction.x, -direction.z)
	player.pitch = asin(direction.y)
	await _frames(3)


## Stands the player at the store counter, looking at one of the goods.
func _face_offer(station: Node3D, player: Player, id: StringName) -> void:
	var at: Vector3 = station.offers[id].global_position
	await _aim(player, Vector3(at.x, 0.05, at.z + 1.7), at + Vector3(0.0, 0.5, 0.0))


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
