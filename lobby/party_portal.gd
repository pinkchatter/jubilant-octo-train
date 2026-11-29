class_name PartyPortal
extends Node3D
## One lobby portal. The first player to step in owns it and picks the party
## size; the run launches after a countdown once the party is ready.
##
## Every request is keyed by player id and answered with accepted/rejected, so
## a server can own this exact logic when online play is added.

signal changed
signal body_stepped_in(body: Node3D)
signal launched(config: RunConfig)

enum State { EMPTY, CONFIGURING, WAITING, COUNTDOWN, LAUNCHED }

const MAX_PARTY_SIZE := 4
const COUNTDOWN_FULL := 10.0
const COUNTDOWN_SOLO := 5.0
const COUNTDOWN_FORCED := 3.0
const WIDTH := 1.8
const HEIGHT := 2.5
const STATE_COLORS := {
	State.EMPTY: Color(0.3, 0.75, 1.0),
	State.CONFIGURING: Color(1.0, 0.85, 0.3),
	State.WAITING: Color(1.0, 0.55, 0.2),
	State.COUNTDOWN: Color(0.4, 1.0, 0.5),
	State.LAUNCHED: Color(0.6, 0.6, 0.65),
}

@export var portal_number := 1

var state := State.EMPTY
var capacity := 0
var owner_id := 0
var members: Array[int] = []
var time_left := 0.0

var _sign: Label3D
var _light: OmniLight3D
var _glow: StandardMaterial3D


func _ready() -> void:
	_build()
	_refresh()


func _physics_process(delta: float) -> void:
	if state != State.COUNTDOWN:
		return
	var shown := seconds_left()
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		_launch()
	elif seconds_left() != shown:
		_emit_changed()


# --- Requests ---------------------------------------------------------------

func request_enter(player_id: int) -> bool:
	if members.has(player_id):
		return false
	match state:
		State.EMPTY:
			owner_id = player_id
			members.append(player_id)
			state = State.CONFIGURING
		State.WAITING, State.COUNTDOWN:
			if members.size() >= capacity:
				return false
			members.append(player_id)
			if state == State.WAITING and members.size() >= capacity:
				_start_countdown(COUNTDOWN_FULL)
		_:
			# Reserved while the owner is choosing, and gone once launched.
			return false
	_emit_changed()
	return true


func request_set_capacity(player_id: int, count: int) -> bool:
	if state != State.CONFIGURING or player_id != owner_id:
		return false
	if count < 1 or count > MAX_PARTY_SIZE:
		return false
	capacity = count
	state = State.WAITING
	if members.size() >= capacity:
		_start_countdown(COUNTDOWN_SOLO if capacity == 1 else COUNTDOWN_FULL)
	_emit_changed()
	return true


## Lets the owner leave early with whoever is already in the portal.
func request_start_now(player_id: int) -> bool:
	if state != State.WAITING or player_id != owner_id:
		return false
	_start_countdown(COUNTDOWN_FORCED)
	_emit_changed()
	return true


func request_leave(player_id: int) -> bool:
	if state == State.LAUNCHED or not members.has(player_id):
		return false
	members.erase(player_id)
	if members.is_empty():
		_reset()
	else:
		if player_id == owner_id:
			owner_id = members[0]
		# A spot opened up, so the party goes back to waiting.
		if state == State.COUNTDOWN:
			state = State.WAITING
			time_left = 0.0
	_emit_changed()
	return true


# --- Queries ----------------------------------------------------------------

func is_owner(player_id: int) -> bool:
	return owner_id == player_id and members.has(player_id)


func seconds_left() -> int:
	return ceili(time_left)


## Where a party member stands, in world space.
func stand_position() -> Vector3:
	return global_position


## Where a player is put back after leaving, just in front of the arch.
func exit_position() -> Vector3:
	return global_transform * Vector3(0.0, 0.0, 1.7)


func status_text() -> String:
	match state:
		State.EMPTY:
			return "Empty - step in"
		State.CONFIGURING:
			return "Choosing party size..."
		State.WAITING:
			return "%d / %d players" % [members.size(), capacity]
		State.COUNTDOWN:
			return "%d / %d - starting in %d" % [members.size(), capacity, seconds_left()]
		_:
			return "Departed"


# --- Internals --------------------------------------------------------------

func _start_countdown(seconds: float) -> void:
	state = State.COUNTDOWN
	time_left = seconds


func _launch() -> void:
	state = State.LAUNCHED
	var config := RunConfig.new()
	config.party_size = members.size()
	config.capacity = capacity
	config.member_ids = PackedInt32Array(members)
	config.run_seed = randi()
	_emit_changed()
	launched.emit(config)


func _reset() -> void:
	state = State.EMPTY
	capacity = 0
	owner_id = 0
	time_left = 0.0
	members.clear()


func _emit_changed() -> void:
	_refresh()
	changed.emit()


func _refresh() -> void:
	if _sign == null:
		return
	var color: Color = STATE_COLORS[state]
	_sign.text = "PORTAL %d\n%s" % [portal_number, status_text()]
	_sign.modulate = color.lightened(0.35)
	_light.light_color = color
	_glow.albedo_color = Color(color, 0.4)
	_glow.emission = color


func _build() -> void:
	var stone := Color(0.24, 0.24, 0.3)
	var pillar := Vector3(0.3, HEIGHT, 0.5)
	Blockout.box(self, pillar, Vector3(-(WIDTH + 0.3) / 2.0, HEIGHT / 2.0, 0.0), stone)
	Blockout.box(self, pillar, Vector3((WIDTH + 0.3) / 2.0, HEIGHT / 2.0, 0.0), stone)
	Blockout.box(self, Vector3(WIDTH + 0.6, 0.3, 0.5), Vector3(0.0, HEIGHT + 0.15, 0.0), stone)

	# Own material per portal: its colour follows the portal's state.
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glow.emission_enabled = true
	_glow.emission_energy_multiplier = 1.2
	var quad := QuadMesh.new()
	quad.size = Vector2(WIDTH, HEIGHT)
	var curtain := MeshInstance3D.new()
	curtain.mesh = quad
	curtain.material_override = _glow
	curtain.position = Vector3(0.0, HEIGHT / 2.0, 0.0)
	add_child(curtain)

	Blockout.cylinder(self, 0.85, 0.04, Vector3(0.0, 0.02, 0.0), Color(0.15, 0.15, 0.2))
	_sign = Blockout.label(self, "", Vector3(0.0, HEIGHT + 0.72, 0.3), 44)

	_light = OmniLight3D.new()
	_light.omni_range = 5.0
	_light.light_energy = 1.3
	_light.position = Vector3(0.0, 1.5, 0.7)
	add_child(_light)

	var shape := BoxShape3D.new()
	shape.size = Vector3(WIDTH - 0.3, 2.0, 0.7)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 1.0, 0.0)
	var trigger := Area3D.new()
	trigger.collision_layer = 0
	trigger.collision_mask = 2
	trigger.monitorable = false
	trigger.add_child(collision)
	trigger.body_entered.connect(_on_body_entered)
	add_child(trigger)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group(&"players"):
		body_stepped_in.emit(body)
