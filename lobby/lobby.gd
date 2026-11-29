extends Node3D
## Dusthaven Junction: the spawn town and the platform with the four party
## portals. The level is greybox geometry built from code.

const PLAYER_SCENE := preload("res://player/player.tscn")

const SPAWN_POINT := Vector3(0.0, 0.1, 10.0)
## Fence lines: east, west and south sit at +-HALF_EXTENT, north at NORTH_EDGE.
const HALF_EXTENT := 28.0
const NORTH_EDGE := -24.0
const DECK_TOP := 1.0
const DECK_WIDTH := 18.0
const DECK_DEPTH := 5.0
const DECK_FRONT_Z := -12.5
const STAIR_STEPS := 5
const STAIR_RUN := 0.35
const PORTAL_COUNT := 4
const PORTAL_SPACING := 3.6
const PORTAL_Z := -16.0
const RAIL_Z := -20.5

const GRASS := Color(0.17, 0.21, 0.16)
const COBBLE := Color(0.34, 0.32, 0.31)
const WOOD := Color(0.37, 0.27, 0.19)
const DARK_WOOD := Color(0.22, 0.16, 0.12)
const STONE := Color(0.3, 0.3, 0.33)
const IRON := Color(0.12, 0.12, 0.14)
const ROOF_RED := Color(0.3, 0.14, 0.12)
const LAMP_GLOW := Color(1.0, 0.78, 0.4)
const WINDOW_DARK := Color(0.08, 0.09, 0.12)

const NOTICE_TEXT := """WELCOME TO DUSTHAVEN JUNCTION

W A S D  move        Mouse  look
Space  jump        Shift  sprint
E  interact        Esc  menu

Climb the platform and step into a portal.
The first one in picks the party size."""

var player: Player
var portals: Array[PartyPortal] = []
## The portal the local player is standing in, if any.
var active_portal: PartyPortal
var portal_ui: PortalUi

var _hour_hand: Node3D
var _minute_hand: Node3D
var _clock_timer := 0.0


func _ready() -> void:
	Atmosphere.dusk(self)
	_build_ground()
	_build_platform()
	_build_railway()
	_build_town()
	_build_bounds()
	_update_clock()

	portal_ui = PortalUi.new()
	add_child(portal_ui)
	portal_ui.leave_requested.connect(leave_portal)
	portal_ui.capacity_requested.connect(_on_capacity_requested)
	portal_ui.start_requested.connect(_on_start_requested)

	_spawn_player()


func _process(delta: float) -> void:
	_clock_timer += delta
	if _clock_timer >= 1.0:
		_clock_timer = 0.0
		_update_clock()


# --- Portals ----------------------------------------------------------------

func leave_portal() -> void:
	if active_portal == null or active_portal.state == PartyPortal.State.LAUNCHED:
		return
	var portal := active_portal
	active_portal = null
	portal_ui.unbind()
	portal.request_leave(player.player_id)
	player.release_to(portal.exit_position())


func _on_body_stepped_in(body: Node3D, portal: PartyPortal) -> void:
	if body == player:
		# Deferred: the body is moved, which must not happen inside the physics callback.
		_enter_portal.call_deferred(portal)


func _enter_portal(portal: PartyPortal) -> void:
	if active_portal != null:
		return
	if not portal.request_enter(player.player_id):
		Game.notify("Portal %d is busy." % portal.portal_number)
		return
	active_portal = portal
	player.hold_at(portal.stand_position())
	portal_ui.bind(portal, player.player_id)
	# Turn the view to face the square rather than the wall behind the portal.
	var facing := portal.global_rotation.y + PI
	var turn := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	turn.tween_property(player, "yaw", player.yaw + wrapf(facing - player.yaw, -PI, PI), 0.5)
	turn.tween_property(player, "pitch", 0.0, 0.5)


func _on_capacity_requested(count: int) -> void:
	if active_portal != null:
		active_portal.request_set_capacity(player.player_id, count)


func _on_start_requested() -> void:
	if active_portal != null:
		active_portal.request_start_now(player.player_id)


func _on_portal_launched(config: RunConfig, portal: PartyPortal) -> void:
	if portal == active_portal:
		Game.start_run(config)


# --- Level construction -----------------------------------------------------

func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as Player
	player.player_id = Game.LOCAL_PLAYER_ID
	player.position = SPAWN_POINT
	add_child(player)
	player.hud.set_location("Dusthaven Junction - Lobby")
	Game.notify("Climb the platform and step into a portal")


func _build_ground() -> void:
	Blockout.box(self, Vector3(200.0, 1.0, 200.0), Vector3(0.0, -0.5, 0.0), GRASS)
	# Cobbled square, visual only: it sits a hair above the ground collider.
	Blockout.box(self, Vector3(34.0, 0.04, 27.0), Vector3(0.0, 0.0, 2.5), COBBLE, false)


func _build_platform() -> void:
	var deck_z := DECK_FRONT_Z - DECK_DEPTH / 2.0
	var back_z := DECK_FRONT_Z - DECK_DEPTH
	var wall_height := 3.9
	var wall_y := DECK_TOP + wall_height / 2.0

	Blockout.box(self, Vector3(DECK_WIDTH, DECK_TOP, DECK_DEPTH),
		Vector3(0.0, DECK_TOP / 2.0, deck_z), WOOD)
	Blockout.box(self, Vector3(DECK_WIDTH, 0.02, 0.15),
		Vector3(0.0, DECK_TOP + 0.01, DECK_FRONT_Z - 0.3), Color(0.95, 0.8, 0.25), false)
	Blockout.stairs(self, Vector3(0.0, 0.0, DECK_FRONT_Z + STAIR_STEPS * STAIR_RUN), 4.0,
		STAIR_STEPS, DECK_TOP / STAIR_STEPS, STAIR_RUN, STONE.lightened(0.25))

	# Shelter: back wall, short side walls, posts and a roof, like a bus stop.
	Blockout.box(self, Vector3(DECK_WIDTH, wall_height, 0.2),
		Vector3(0.0, wall_y, back_z + 0.1), DARK_WOOD)
	for side: float in [-1.0, 1.0]:
		Blockout.box(self, Vector3(0.2, wall_height, 2.4),
			Vector3(side * (DECK_WIDTH / 2.0 - 0.1), wall_y, back_z + 1.2), DARK_WOOD)
		Blockout.box(self, Vector3(1.8, 0.1, 0.5),
			Vector3(side * 7.7, DECK_TOP + 0.45, back_z + 0.5), WOOD.lightened(0.12))
		Blockout.box(self, Vector3(1.6, 0.45, 0.1),
			Vector3(side * 7.7, DECK_TOP + 0.22, back_z + 0.5), DARK_WOOD, false)
	for x: float in [-8.8, -3.6, 3.6, 8.8]:
		Blockout.box(self, Vector3(0.2, wall_height, 0.2),
			Vector3(x, wall_y, DECK_FRONT_Z - 0.2), DARK_WOOD)
	Blockout.box(self, Vector3(DECK_WIDTH + 1.2, 0.2, DECK_DEPTH + 1.2),
		Vector3(0.0, DECK_TOP + wall_height + 0.1, deck_z), ROOF_RED.darkened(0.3))
	Blockout.box(self, Vector3(8.4, 0.9, 0.12),
		Vector3(0.0, DECK_TOP + wall_height + 0.75, DECK_FRONT_Z + 0.5), DARK_WOOD, false)
	Blockout.label(self, "DUSTHAVEN JUNCTION",
		Vector3(0.0, DECK_TOP + wall_height + 0.75, DECK_FRONT_Z + 0.58), 96, Color(1.0, 0.85, 0.6))

	for i in PORTAL_COUNT:
		var portal := PartyPortal.new()
		portal.name = "Portal%d" % (i + 1)
		portal.portal_number = i + 1
		portal.position = Vector3(
			(i - (PORTAL_COUNT - 1) / 2.0) * PORTAL_SPACING, DECK_TOP, PORTAL_Z)
		add_child(portal)
		portal.body_stepped_in.connect(_on_body_stepped_in.bind(portal))
		portal.launched.connect(_on_portal_launched.bind(portal))
		portals.append(portal)


func _build_railway() -> void:
	Blockout.box(self, Vector3(200.0, 0.06, 3.4), Vector3(0.0, 0.03, RAIL_Z),
		Color(0.27, 0.25, 0.24), false)
	for side: float in [-1.0, 1.0]:
		Blockout.box(self, Vector3(200.0, 0.12, 0.1), Vector3(0.0, 0.2, RAIL_Z + side * 0.75),
			IRON, false)

	var sleeper := BoxMesh.new()
	sleeper.size = Vector3(0.25, 0.1, 2.4)
	var sleepers := MultiMesh.new()
	sleepers.transform_format = MultiMesh.TRANSFORM_3D
	sleepers.mesh = sleeper
	sleepers.instance_count = 240
	for i in sleepers.instance_count:
		sleepers.set_instance_transform(i,
			Transform3D(Basis.IDENTITY, Vector3((i - 120) * 0.8, 0.1, RAIL_Z)))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = sleepers
	instance.material_override = Blockout.material(DARK_WOOD)
	add_child(instance)

	# A parked railcar hints at what the portals lead to.
	var car := Node3D.new()
	car.position = Vector3(12.5, 0.0, RAIL_Z)
	add_child(car)
	Blockout.box(car, Vector3(5.2, 0.3, 2.2), Vector3(0.0, 0.8, 0.0), DARK_WOOD)
	Blockout.box(car, Vector3(1.6, 1.9, 2.0), Vector3(-1.7, 1.9, 0.0), ROOF_RED)
	Blockout.box(car, Vector3(2.0, 0.12, 2.3), Vector3(-1.7, 2.9, 0.0), IRON, false)
	var boiler := Blockout.cylinder(car, 0.6, 2.2, Vector3(0.7, 1.55, 0.0), IRON)
	boiler.rotation_degrees.z = 90.0
	Blockout.cylinder(car, 0.2, 1.0, Vector3(1.4, 2.5, 0.0), IRON)
	for x: float in [-1.8, 1.8]:
		for side: float in [-1.0, 1.0]:
			var wheel := Blockout.cylinder(car, 0.42, 0.12, Vector3(x, 0.45, side * 0.78), IRON)
			wheel.rotation_degrees.x = 90.0


func _build_town() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var walls: Array[Color] = [
		Color(0.55, 0.45, 0.36), Color(0.47, 0.42, 0.4),
		Color(0.5, 0.36, 0.3), Color(0.42, 0.44, 0.38),
	]
	var roofs: Array[Color] = [ROOF_RED, Color(0.18, 0.2, 0.26), Color(0.24, 0.18, 0.14)]
	# Each lot: position and the yaw that turns the front door toward the square.
	var lots := [
		[Vector3(-21.0, 0.0, -5.0), 90.0], [Vector3(-21.0, 0.0, 4.0), 90.0],
		[Vector3(-21.0, 0.0, 13.0), 90.0], [Vector3(21.0, 0.0, -5.0), -90.0],
		[Vector3(21.0, 0.0, 4.0), -90.0], [Vector3(21.0, 0.0, 13.0), -90.0],
		[Vector3(-10.0, 0.0, 22.0), 180.0], [Vector3(10.0, 0.0, 22.0), 180.0],
	]
	for lot: Array in lots:
		var size := Vector3(
			rng.randf_range(6.0, 7.4), rng.randf_range(3.2, 4.6), rng.randf_range(6.0, 7.0))
		_build_house(lot[0], lot[1], size,
			walls[rng.randi() % walls.size()], roofs[rng.randi() % roofs.size()], rng)

	_build_clock_tower(Vector3(0.0, 0.0, 22.5))
	_build_notice_board(Vector3(4.0, 0.0, 3.0), -30.0)
	for at: Vector3 in [
		Vector3(-11.0, 0.0, -8.0), Vector3(11.0, 0.0, -8.0), Vector3(-13.5, 0.0, 8.5),
		Vector3(13.5, 0.0, 8.5), Vector3(-5.0, 0.0, 17.0), Vector3(5.0, 0.0, 17.0),
	]:
		_build_lamp(at)


func _build_house(at: Vector3, yaw_degrees: float, size: Vector3, wall: Color, roof: Color,
		rng: RandomNumberGenerator) -> void:
	var house := Node3D.new()
	house.position = at
	house.rotation_degrees.y = yaw_degrees
	house.set_meta(&"size", size)
	house.add_to_group(&"houses")
	add_child(house)

	var front := size.z / 2.0
	var roof_height := size.x * 0.36
	Blockout.box(house, size, Vector3(0.0, size.y / 2.0, 0.0), wall)
	Blockout.prism(house, Vector3(size.x + 0.8, roof_height, size.z + 0.8),
		Vector3(0.0, size.y + roof_height / 2.0, 0.0), roof)
	Blockout.box(house, Vector3(0.6, 1.4, 0.6),
		Vector3(size.x * 0.25, size.y + roof_height * 0.6, -size.z * 0.2), STONE, false)

	# The door is solid and stays shut: houses cannot be entered yet.
	Blockout.box(house, Vector3(1.5, 2.3, 0.1), Vector3(0.0, 1.15, front + 0.01),
		DARK_WOOD.darkened(0.4), false)
	var door := Blockout.interactable_box(house, Vector3(1.1, 2.1, 0.14),
		Vector3(0.0, 1.05, front + 0.05), DARK_WOOD, "Open door")
	door.add_to_group(&"locked_doors")
	door.interacted.connect(_on_locked_door_used)
	Blockout.box(house, Vector3(0.1, 0.1, 0.08), Vector3(0.38, 1.05, front + 0.15),
		Color(0.8, 0.7, 0.3), false)
	Blockout.box(house, Vector3(1.8, 0.1, 0.7), Vector3(0.0, 0.05, front + 0.35), STONE, false)

	for side: float in [-1.0, 1.0]:
		var lit := rng.randf() < 0.7
		var at_window := Vector3(side * (size.x / 2.0 - 1.3), 1.9, front + 0.02)
		Blockout.box(house, Vector3(1.3, 1.3, 0.06), at_window, DARK_WOOD.darkened(0.4), false)
		Blockout.box(house, Vector3(1.1, 1.1, 0.08), at_window,
			LAMP_GLOW if lit else WINDOW_DARK, false, 1.6 if lit else 0.0)


func _on_locked_door_used(_player: Player) -> void:
	Game.notify("Locked. You can't go inside yet.")


func _build_clock_tower(at: Vector3) -> void:
	var tower := Node3D.new()
	tower.position = at
	add_child(tower)
	Blockout.box(tower, Vector3(3.4, 11.0, 3.4), Vector3(0.0, 5.5, 0.0), STONE)
	var roof := Blockout.cylinder(tower, 2.9, 3.0, Vector3(0.0, 12.5, 0.0), ROOF_RED,
		false, 0.0, 0.0, 4)
	roof.rotation_degrees.y = 45.0
	# The clock face looks north, over the square.
	var face_z := -1.76
	var face := Blockout.cylinder(tower, 1.25, 0.1, Vector3(0.0, 8.6, face_z),
		Color(0.93, 0.9, 0.8), false, 0.5)
	face.rotation_degrees.x = 90.0
	_hour_hand = _clock_hand(tower, Vector3(0.0, 8.6, face_z - 0.07), 0.65, 0.14)
	_minute_hand = _clock_hand(tower, Vector3(0.0, 8.6, face_z - 0.1), 1.0, 0.09)


func _clock_hand(parent: Node3D, pivot_at: Vector3, length: float, thickness: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pivot_at
	parent.add_child(pivot)
	Blockout.box(pivot, Vector3(thickness, length, 0.04), Vector3(0.0, length / 2.0, 0.0),
		IRON, false)
	return pivot


func _update_clock() -> void:
	var now := Time.get_time_dict_from_system()
	var minutes: float = now.minute + now.second / 60.0
	# Seen from the square, a positive turn about Z runs clockwise.
	_minute_hand.rotation.z = TAU * minutes / 60.0
	_hour_hand.rotation.z = TAU * (now.hour % 12 + minutes / 60.0) / 12.0


func _build_notice_board(at: Vector3, yaw_degrees: float) -> void:
	var board := Node3D.new()
	board.position = at
	board.rotation_degrees.y = yaw_degrees
	add_child(board)
	for side: float in [-1.0, 1.0]:
		Blockout.box(board, Vector3(0.14, 2.7, 0.14), Vector3(side * 1.6, 1.35, 0.0), DARK_WOOD)
	Blockout.box(board, Vector3(3.2, 1.9, 0.1), Vector3(0.0, 1.7, 0.0), DARK_WOOD.darkened(0.2))
	Blockout.label(board, NOTICE_TEXT, Vector3(0.0, 1.7, 0.06), 30, Color(1.0, 0.9, 0.72))


func _build_lamp(at: Vector3) -> void:
	Blockout.box(self, Vector3(0.16, 3.6, 0.16), at + Vector3(0.0, 1.8, 0.0), IRON)
	Blockout.box(self, Vector3(0.45, 0.45, 0.45), at + Vector3(0.0, 3.8, 0.0), LAMP_GLOW, false, 2.5)
	Blockout.box(self, Vector3(0.7, 0.08, 0.7), at + Vector3(0.0, 4.07, 0.0), IRON, false)
	var light := OmniLight3D.new()
	light.position = at + Vector3(0.0, 3.7, 0.0)
	light.omni_range = 11.0
	light.light_energy = 1.8
	light.light_color = Color(1.0, 0.75, 0.45)
	add_child(light)


func _build_bounds() -> void:
	var depth := HALF_EXTENT - NORTH_EDGE
	var mid_z := (HALF_EXTENT + NORTH_EDGE) / 2.0
	_build_fence(Vector3(-HALF_EXTENT, 0.0, mid_z), depth, true)
	_build_fence(Vector3(HALF_EXTENT, 0.0, mid_z), depth, true)
	_build_fence(Vector3(0.0, 0.0, HALF_EXTENT), HALF_EXTENT * 2.0, false)
	_build_fence(Vector3(0.0, 0.0, NORTH_EDGE), HALF_EXTENT * 2.0, false)


## A fence with a tall invisible wall on top, so nobody jumps out of the lobby.
func _build_fence(center: Vector3, length: float, along_z: bool) -> void:
	var fence := Node3D.new()
	fence.position = center
	if along_z:
		fence.rotation_degrees.y = 90.0
	add_child(fence)
	for height: float in [0.55, 1.05]:
		Blockout.box(fence, Vector3(length, 0.1, 0.08), Vector3(0.0, height, 0.0), DARK_WOOD, false)
	var posts := int(length / 2.8) + 1
	for i in posts:
		var x := -length / 2.0 + i * (length / (posts - 1))
		Blockout.box(fence, Vector3(0.16, 1.3, 0.16), Vector3(x, 0.65, 0.0), DARK_WOOD, false)
	Blockout.collider(fence, Vector3(length + 1.0, 16.0, 0.6), Vector3(0.0, 8.0, 0.0))
