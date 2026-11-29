class_name Railcar
extends Node3D
## The party's steam railcar. It runs along a track path, burns fuel while
## under power and carries whoever stands on it.

signal arrived(stop_index: int)
signal cargo_lost(body: Body)

enum Zone { NONE, PUSHED, ABOARD }

const MAX_SPEED := 12.0
const REVERSE_SPEED := 6.0
const ACCELERATION := 1.5
const BRAKING := 5.0
## Slowing down with the throttle open and the tank empty.
const COASTING := 1.0
## Metres travelled under power on a full tank.
const TANK_RANGE := 4000.0
## How near a stop the railcar must come to rest to count as arrived.
const STOP_RANGE := 50.0
## Loose cargo slides off after this long in curves taken faster than this.
const SLIDE_SPEED := 6.0
const SLIDE_TIME := 1.5
## From this speed on, the railcar rams enemies in its way instead of pushing them.
const RAM_SPEED := 4.0
## Damage a rammed enemy takes per metre per second of speed.
const RAM_DAMAGE := 5.0
## How far the engine is heard while under power.
const NOISE_RADIUS := 40.0
const NOISE_INTERVAL := 1.0

const DECK_TOP := 0.95
const HALF_WIDTH := 1.2
const FRONT := 3.6
const DECK_REAR := -3.6
const RAMP_STEPS := 3
const RAMP_RUN := 0.38
const RAMP_WIDTH := 1.3
## Rear tip of the boarding steps.
const REAR := DECK_REAR - (RAMP_STEPS + 1) * RAMP_RUN
## Reach of the zones in which the railcar pushes along whoever is in its way.
const BUMPER := 0.6
const BODY_RADIUS := 0.35
const WHEEL_RADIUS := 0.3
const BOILER_RADIUS := 0.5
const BACKHEAD_X := 1.1
const GAUGE_WIDTH := 0.86
## Where a driver stands: firebox ahead, throttle to the right, reverser to the left.
const DRIVER_SPOT := Vector3(-0.3, DECK_TOP, 0.0)
## The four cargo places of the flatbed.
const CARGO_PLACES: Array[Vector3] = [
	Vector3(-1.4, DECK_TOP, -0.55), Vector3(-1.4, DECK_TOP, 0.55),
	Vector3(-2.85, DECK_TOP, -0.55), Vector3(-2.85, DECK_TOP, 0.55),
]

const DARK_WOOD := Color(0.22, 0.16, 0.12)
const PLANK := Color(0.4, 0.3, 0.2)
const BOILER_RED := Color(0.3, 0.14, 0.12)
const IRON := Color(0.12, 0.12, 0.14)
const STEEL := Color(0.3, 0.3, 0.33)
const EMBER := Color(1.0, 0.45, 0.15)
const BRASS := Color(0.8, 0.65, 0.25)
const KNOB_RED := Color(0.8, 0.15, 0.1)
const CREAM := Color(1.0, 0.9, 0.72)

## The lobby shows a parked model without working controls.
var interactive := true
var path: TrackPath
## Distance of the railcar's centre along the track.
var distance := 0.0
## Metres per second along the track; negative in reverse.
var speed := 0.0
var throttle := false
## 1 forward, -1 reverse.
var direction := 1
var min_distance := 0.0
var max_distance := 0.0
## Places to stop at, each {distance: float, name: String}.
var stops: Array[Dictionary] = []
## What lies on each cargo place of the flatbed.
var cargo: Array[Body] = [null, null, null, null]
var firebox: Interactable
var throttle_lever: Interactable
var reverser: Interactable

var _blockers := {}
var _noise_wait := 0.0
var _carried: Array[Node3D] = []
var _wheels: Array[Node3D] = []
var _powered := false
var _told_empty := false
var _limit_message := ""
var _gauge_text: Label3D
var _gauge_fill: Node3D


func _ready() -> void:
	add_to_group(&"carriers")
	# Moves after the bodies it carries have taken their own step, so they
	# always collide with the railcar where it stood when they last saw it.
	# Colliders moved here only take effect in the physics step that follows.
	process_physics_priority = 5
	_build_model()
	if not interactive:
		set_physics_process(false)
		return
	_build_controls()
	_refresh_levers()
	if Game.run != null:
		Game.run.fuel_changed.connect(_refresh_gauge)
		_refresh_gauge(Game.run.fuel)


func _physics_process(delta: float) -> void:
	if path == null:
		return
	var was_moving := speed != 0.0
	var previous := distance
	_update_speed(delta)
	_advance(delta)
	_slide_cargo(delta)
	_make_noise(delta)

	var moved := distance != previous
	var before := global_transform
	var after := path.transform_at(distance) if moved else before
	_carry(before, after, moved)
	if moved:
		global_transform = after
		for wheel in _wheels:
			wheel.rotation.z = -distance / WHEEL_RADIUS
	if was_moving and speed == 0.0:
		_check_arrival()


# --- Setup --------------------------------------------------------------------

## Puts the railcar on a track, free to run between `from` and `to`.
func attach(track: TrackPath, at: float, from: float, to: float) -> void:
	path = track
	min_distance = from
	max_distance = to
	place_at(at)


## Moves the railcar to a distance along the track without carrying anyone.
func place_at(at: float) -> void:
	distance = clampf(at, min_distance, max_distance)
	speed = 0.0
	global_transform = path.transform_at(distance)
	reset_physics_interpolation()


## Keeps the railcar `clearance` metres away from the track at distance `at`.
func add_blocker(key: Variant, at: float, clearance: float, message: String) -> void:
	_blockers[key] = {at = at, clearance = clearance, message = message}


func remove_blocker(key: Variant) -> void:
	_blockers.erase(key)


# --- Controls -----------------------------------------------------------------

func set_throttle(on: bool) -> void:
	throttle = on
	_refresh_levers()


func can_reverse() -> bool:
	return not throttle and absf(speed) < 0.05


func toggle_direction() -> bool:
	if not can_reverse():
		return false
	direction = -direction
	_refresh_levers()
	return true


# --- Cargo --------------------------------------------------------------------

## Lays a body on the free cargo place nearest to `near`. False when the
## flatbed is full.
func load_body(body: Body, near: Vector3) -> bool:
	var local := to_local(near)
	var best := -1
	for i in CARGO_PLACES.size():
		if cargo[i] == null and (best < 0
				or CARGO_PLACES[i].distance_squared_to(local) < CARGO_PLACES[best].distance_squared_to(local)):
			best = i
	if best < 0:
		return false
	cargo[best] = body
	if body.get_parent() == null:
		add_child(body)
	else:
		body.reparent(self, false)
	# Lengthwise, head toward the front.
	body.transform = Transform3D(Basis(Vector3.UP, -PI / 2.0), CARGO_PLACES[best])
	body.railcar = self
	body.slip = 0.0
	return true


func unload_body(body: Body) -> void:
	var index := cargo.find(body)
	if index >= 0:
		cargo[index] = null
	body.railcar = null


func cargo_count() -> int:
	return cargo.size() - cargo.count(null)


## In a fast curve, bodies that are not tied down slide off the outer side.
func _slide_cargo(delta: float) -> void:
	if path == null or absf(speed) < SLIDE_SPEED:
		return
	var turn := path.piece_at(distance).turn
	if turn == 0.0:
		return
	for i in cargo.size():
		var body := cargo[i]
		if body == null or body.tied:
			continue
		body.slip += delta
		if body.slip < SLIDE_TIME:
			continue
		cargo[i] = null
		body.railcar = null
		body.slip = 0.0
		# A left turn throws things to the right, which is +Z.
		var landing := to_global(Vector3(CARGO_PLACES[i].x, 0.0, signf(turn) * (HALF_WIDTH + 1.8)))
		body.reparent(get_parent(), false)
		body.global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), landing)
		body.reset_physics_interpolation()
		cargo_lost.emit(body)


func _make_noise(delta: float) -> void:
	if not _powered:
		return
	_noise_wait -= delta
	if _noise_wait <= 0.0:
		_noise_wait = NOISE_INTERVAL
		get_tree().call_group(&"enemies", &"hear", global_position, NOISE_RADIUS)


# --- Readouts -----------------------------------------------------------------

func gauge_text() -> String:
	return _gauge_text.text if _gauge_text != null else ""


func speed_text() -> String:
	if speed == 0.0:
		return "Stopped"
	return "%d m/s %s" % [roundi(absf(speed)), "forward" if speed > 0.0 else "reverse"]


func destination_text() -> String:
	var ahead := ""
	var ahead_gap := INF
	for stop in stops:
		var gap: float = (stop.distance - distance) * direction
		if absf(gap) <= STOP_RANGE:
			return "At %s" % stop.name
		if gap > 0.0 and gap < ahead_gap:
			ahead_gap = gap
			ahead = stop.name
	if ahead.is_empty():
		return "Open track"
	if ahead_gap >= 1000.0:
		return "%s in %.1f km" % [ahead, ahead_gap / 1000.0]
	return "%s in %d m" % [ahead, roundi(ahead_gap / 10.0) * 10]


# --- Motion -------------------------------------------------------------------

func _update_speed(delta: float) -> void:
	var fuel := Game.run.fuel if Game.run != null else 0.0
	_powered = throttle and fuel > 0.0
	if _powered:
		var target := MAX_SPEED if direction > 0 else -REVERSE_SPEED
		speed = move_toward(speed, target, ACCELERATION * delta)
		_told_empty = false
	elif throttle:
		if not _told_empty:
			_told_empty = true
			Game.notify("Out of fuel - load the firebox")
		speed = move_toward(speed, 0.0, COASTING * delta)
	else:
		speed = move_toward(speed, 0.0, BRAKING * delta)


func _advance(delta: float) -> void:
	if speed == 0.0:
		return
	var heading := signf(speed)
	var target := distance + speed * delta
	var limit := _limit(heading)
	var stopped := (target - limit) * heading >= 0.0
	if stopped:
		target = limit
	if _powered:
		Game.run.burn_fuel(absf(target - distance) / TANK_RANGE)
	distance = target
	if stopped:
		speed = 0.0
		set_throttle(false)
		Game.notify(_limit_message)


## The furthest the railcar may go in the direction it is heading.
func _limit(heading: float) -> float:
	var limit := max_distance if heading > 0.0 else min_distance
	_limit_message = "End of the line"
	for key: Variant in _blockers:
		var blocker: Dictionary = _blockers[key]
		if heading > 0.0 and blocker.at > distance:
			var stop: float = blocker.at - blocker.clearance - FRONT
			if stop < limit:
				limit = stop
				_limit_message = blocker.message
		elif heading < 0.0 and blocker.at < distance:
			var stop: float = blocker.at + blocker.clearance - REAR
			if stop > limit:
				limit = stop
				_limit_message = blocker.message
	# Never drags the railcar back through where it already stands.
	return maxf(limit, distance) if heading > 0.0 else minf(limit, distance)


func _check_arrival() -> void:
	for i in stops.size():
		if absf(distance - stops[i].distance) <= STOP_RANGE:
			arrived.emit(i)


# --- Carrying -----------------------------------------------------------------

## Moves everybody on board, or in the railcar's way, along with it. Runs on
## plain positions, so it cannot lag a physics step behind the railcar.
func _carry(before: Transform3D, after: Transform3D, moved: bool) -> void:
	var inverse := before.affine_inverse()
	var turn := wrapf(after.basis.get_euler().y - before.basis.get_euler().y, -PI, PI)
	var carried: Array[Node3D] = []
	for body: Node3D in get_tree().get_nodes_in_group(&"carriables"):
		var local := inverse * body.global_position
		var zone := _zone(local)
		if zone == Zone.NONE:
			if _carried.has(body):
				_release(body, local, before.basis.x)
			continue
		if zone == Zone.PUSHED and speed >= RAM_SPEED and body.has_method(&"rammed"):
			body.rammed(self)
			continue
		carried.append(body)
		body.carrier = self if zone == Zone.ABOARD else null
		if moved:
			body.carry_to(after * local, turn)
	_carried = carried


func _zone(local: Vector3) -> Zone:
	if absf(local.z) >= HALF_WIDTH + 0.3 or local.y < -0.5 or local.y > DECK_TOP + 3.2:
		return Zone.NONE
	if local.x > FRONT:
		return Zone.PUSHED if local.x <= FRONT + BUMPER else Zone.NONE
	if local.x >= DECK_REAR:
		return Zone.ABOARD if local.y >= DECK_TOP - 0.35 else Zone.NONE
	if local.x >= REAR - BUMPER and absf(local.z) < RAMP_WIDTH / 2.0 + BODY_RADIUS:
		return Zone.ABOARD
	return Zone.NONE


## Somebody stepped or fell off: they keep the railcar's speed for a moment.
func _release(body: Node3D, local: Vector3, forward: Vector3) -> void:
	body.carrier = null
	# Far away means they were teleported, not that they stepped off.
	var nearby := local.x > REAR - 3.0 and local.x < FRONT + 3.0 and absf(local.z) < 4.0
	if nearby and speed != 0.0:
		body.velocity += forward * speed


# --- Model --------------------------------------------------------------------

func _build_model() -> void:
	# Deck, frame and wheels.
	Blockout.box(self, Vector3(FRONT - DECK_REAR, 0.3, HALF_WIDTH * 2.0),
		Vector3((FRONT + DECK_REAR) / 2.0, DECK_TOP - 0.15, 0.0), DARK_WOOD)
	Blockout.box(self, Vector3(6.6, 0.25, 1.1), Vector3(0.0, 0.52, 0.0), IRON, false)
	for x: float in [-2.6, -0.2, 2.4]:
		for side: float in [-1.0, 1.0]:
			_add_wheel(Vector3(x, 0.26 + WHEEL_RADIUS, side * RailTrack.GAUGE / 2.0))

	# Boiler, smokebox, chimney and headlamp.
	var boiler_y := DECK_TOP + BOILER_RADIUS + 0.03
	var boiler := Blockout.cylinder(self, BOILER_RADIUS, 2.3, Vector3(2.35, boiler_y, 0.0),
		BOILER_RED, true)
	boiler.rotation_degrees.z = 90.0
	var smokebox := Blockout.cylinder(self, BOILER_RADIUS + 0.04, 0.45,
		Vector3(3.32, boiler_y, 0.0), IRON)
	smokebox.rotation_degrees.z = 90.0
	# A stubby chimney, so the driver can see the track over it.
	Blockout.cylinder(self, 0.18, 0.36, Vector3(3.2, boiler_y + BOILER_RADIUS + 0.15, 0.0), IRON)
	Blockout.box(self, Vector3(0.14, 0.26, 0.26), Vector3(FRONT, boiler_y, 0.0),
		Color(1.0, 0.92, 0.7), false, 3.0)
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(FRONT + 0.2, boiler_y, 0.0)
	lamp.rotation_degrees = Vector3(-5.0, -90.0, 0.0)
	lamp.spot_range = 45.0
	lamp.spot_angle = 34.0
	lamp.light_energy = 3.0
	lamp.light_color = Color(1.0, 0.86, 0.6)
	add_child(lamp)

	# Backhead: the plate between the boiler and the driver.
	Blockout.box(self, Vector3(0.25, 1.0, 1.5), Vector3(BACKHEAD_X, DECK_TOP + 0.5, 0.0), IRON)

	# Flatbed: low side boards and four marked cargo places.
	for side: float in [-1.0, 1.0]:
		Blockout.box(self, Vector3(3.0, 0.18, 0.08),
			Vector3(-2.1, DECK_TOP + 0.09, side * (HALF_WIDTH - 0.04)), PLANK, false)
	for place in CARGO_PLACES:
		Blockout.box(self, Vector3(1.2, 0.01, 0.9), place + Vector3(0.0, 0.005, 0.0),
			PLANK.darkened(0.25), false)

	# Boarding steps at the rear.
	var steps := Blockout.stairs(self, Vector3(DECK_REAR - RAMP_STEPS * RAMP_RUN, 0.0, 0.0),
		RAMP_WIDTH, RAMP_STEPS, DECK_TOP / RAMP_STEPS, RAMP_RUN, STEEL)
	steps.rotation_degrees.y = -90.0


func _add_wheel(at: Vector3) -> void:
	var pivot := Node3D.new()
	pivot.position = at
	add_child(pivot)
	var tyre := Blockout.cylinder(pivot, WHEEL_RADIUS, 0.12, Vector3.ZERO, IRON)
	tyre.rotation_degrees.x = 90.0
	# A spoke, so the turning shows.
	Blockout.box(pivot, Vector3(WHEEL_RADIUS * 1.7, 0.07, 0.14), Vector3.ZERO, STEEL, false)
	_wheels.append(pivot)


func _build_controls() -> void:
	# Firebox door and fuel gauge on the backhead, facing the driver.
	var face := BACKHEAD_X - 0.125
	firebox = Blockout.interactable_box(self, Vector3(0.12, 0.42, 0.7),
		Vector3(face - 0.06, DECK_TOP + 0.35, 0.0), EMBER, "Firebox", 0.6)
	firebox.prompt_source = _firebox_prompt
	firebox.interacted.connect(_on_firebox_used)
	var glow := OmniLight3D.new()
	glow.position = Vector3(face - 0.5, DECK_TOP + 0.5, 0.0)
	glow.omni_range = 3.0
	glow.light_energy = 0.8
	glow.light_color = EMBER
	add_child(glow)

	Blockout.box(self, Vector3(0.04, 0.2, GAUGE_WIDTH + 0.08),
		Vector3(face - 0.02, DECK_TOP + 0.7, 0.0), Color(0.03, 0.03, 0.04), false)
	_gauge_fill = Blockout.box(self, Vector3(0.04, 0.12, GAUGE_WIDTH),
		Vector3(face - 0.04, DECK_TOP + 0.7, 0.0), Color(0.95, 0.75, 0.2), false, 1.2)
	_gauge_text = Blockout.label(self, "", Vector3(face - 0.03, DECK_TOP + 0.89, 0.0), 32, CREAM)
	_gauge_text.rotation_degrees.y = -90.0

	throttle_lever = _build_lever(Vector3(0.55, DECK_TOP, 0.95), "THROTTLE", KNOB_RED)
	throttle_lever.prompt_source = _throttle_prompt
	throttle_lever.interacted.connect(_on_throttle_used)
	reverser = _build_lever(Vector3(0.55, DECK_TOP, -0.95), "REVERSER", BRASS)
	reverser.prompt_source = _reverser_prompt
	reverser.interacted.connect(_on_reverser_used)


## A lever on a pedestal. Its arm is stored as the `arm` meta of the result.
func _build_lever(base: Vector3, title: String, knob: Color) -> Interactable:
	Blockout.box(self, Vector3(0.2, 0.9, 0.2), base + Vector3(0.0, 0.45, 0.0), IRON)
	var lever := Interactable.new()
	lever.position = base + Vector3(0.0, 0.9, 0.0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.5, 0.7, 0.3)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 0.3, 0.0)
	lever.add_child(collision)
	var arm := Node3D.new()
	lever.add_child(arm)
	Blockout.box(arm, Vector3(0.06, 0.5, 0.06), Vector3(0.0, 0.25, 0.0), STEEL, false)
	Blockout.box(arm, Vector3(0.13, 0.13, 0.13), Vector3(0.0, 0.55, 0.0), knob, false)
	lever.set_meta(&"arm", arm)
	add_child(lever)
	var tag := Blockout.label(self, title, base + Vector3(-0.11, 0.6, 0.0), 20, CREAM)
	tag.rotation_degrees.y = -90.0
	return lever


func _refresh_levers() -> void:
	if throttle_lever == null:
		return
	# Leaning toward the front means go, or forward.
	(throttle_lever.get_meta(&"arm") as Node3D).rotation.z = -0.6 if throttle else 0.35
	(reverser.get_meta(&"arm") as Node3D).rotation.z = -0.45 if direction > 0 else 0.45


func _refresh_gauge(fuel: float) -> void:
	var text := "FUEL %d%%" % roundi(fuel * 100.0)
	if _gauge_text.text != text:
		_gauge_text.text = text
	_gauge_fill.scale.z = maxf(fuel, 0.001)
	# Seen from the driver's spot the bar empties toward the left, which is -Z.
	_gauge_fill.position.z = -GAUGE_WIDTH * (1.0 - fuel) / 2.0


# --- Interactions -------------------------------------------------------------

func _firebox_prompt(player: Player) -> String:
	var run := Game.run
	if run == null:
		return "Firebox"
	if run.fuel >= 1.0:
		return "Firebox - the tank is full"
	if player.state != null:
		var slot := player.state.inventory.find_kind(ItemDef.Kind.FUEL)
		if slot >= 0:
			var def := ItemDb.get_def(player.state.inventory.id_at(slot))
			return "Load %s (+%d%% fuel)" % [def.title.to_lower(), roundi(def.fuel_value * 100.0)]
	return "Firebox - needs coal from the store"


func _on_firebox_used(player: Player) -> void:
	var run := Game.run
	if run == null:
		return
	match run.request_load_fuel(player.player_id):
		RunState.Result.OK:
			Game.notify("Fuel %d%%" % roundi(run.fuel * 100.0))
		RunState.Result.TANK_FULL:
			Game.notify("The tank is full")
		_:
			Game.notify("You have no coal - buy some at the store")


func _throttle_prompt(_player: Player) -> String:
	if throttle:
		return "Throttle: stop"
	if Game.run == null or Game.run.fuel <= 0.0:
		return "Throttle - the tank is empty"
	return "Throttle: go forward" if direction > 0 else "Throttle: go in reverse"


func _on_throttle_used(_player: Player) -> void:
	if throttle:
		set_throttle(false)
	elif Game.run == null or Game.run.fuel <= 0.0:
		Game.notify("The tank is empty - load coal into the firebox")
	else:
		set_throttle(true)


func _reverser_prompt(_player: Player) -> String:
	if not can_reverse():
		return "Reverser - stop first"
	return "Reverser: set to reverse" if direction > 0 else "Reverser: set to forward"


func _on_reverser_used(_player: Player) -> void:
	if not toggle_direction():
		Game.notify("Stop the railcar before changing direction")
