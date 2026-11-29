class_name Player
extends CharacterBody3D
## First-person character: walk, sprint, jump, look around and interact.
##
## The body never rotates. Facing lives in `yaw`/`pitch`, and the camera rig
## follows the physics-interpolated body every rendered frame so movement
## stays smooth at any refresh rate while looking stays instant.

signal stamina_changed(value: float)
signal focus_changed(prompt: String)

const WALK_SPEED := 5.0
const SPRINT_SPEED := 7.5
const GROUND_ACCEL := 45.0
const AIR_ACCEL := 10.0
const GRAVITY := 22.0
const JUMP_HEIGHT := 1.2
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.12
const MAX_STAMINA := 100.0
const STAMINA_DRAIN := 15.0
const STAMINA_REGEN := 22.0
const STAMINA_REGEN_DELAY := 1.0
const STAMINA_RECOVER_AT := 15.0
const INTERACT_RANGE := 3.0
const LOOK_SPEED := 0.0022
const MAX_PITCH := 1.53
const SPRINT_FOV_KICK := 6.0
const KILL_PLANE_Y := -25.0
const DROP_DISTANCE := 1.2
const WORLD_MASK := 1
const SLOT_ACTIONS: Array[StringName] = [&"slot_1", &"slot_2", &"slot_3", &"slot_4"]
## Where the held item sits in front of the camera. Kept inside the body's
## radius so it does not poke through walls.
const HAND_OFFSET := Vector3(0.19, -0.15, -0.2)
const HAND_SCALE := 0.16

@export var player_id := 1
@export var is_local := true

## Wallet and inventory for the run; null in the lobby. Set before entering the tree.
var state: PlayerState
## The vehicle the player is riding, if any. Set by the vehicle.
var carrier: Node3D
var yaw := 0.0
var pitch := 0.0
var stamina := MAX_STAMINA
var sprinting := false
## True while something else owns the body, e.g. standing in a lobby portal.
var movement_locked := false
var focus_prompt := ""
var hud: Hud

var _jump_velocity := sqrt(2.0 * GRAVITY * JUMP_HEIGHT)
var _coyote := 0.0
var _jump_buffer := 0.0
var _regen_delay := 0.0
var _exhausted := false
var _focus: Object = null
var _spawn_position := Vector3.ZERO
var _spawn_yaw := 0.0
var _rig: Node3D
var _camera: Camera3D
var _hand: Node3D
var _held_id := &""

@onready var _head: Node3D = $Head


func _ready() -> void:
	add_to_group(&"players")
	add_to_group(&"carriables")
	yaw = rotation.y
	rotation = Vector3.ZERO
	_spawn_position = global_position
	_spawn_yaw = yaw
	floor_snap_length = 0.3
	floor_constant_speed = true
	if is_local:
		_build_camera_rig()
		hud = Hud.new()
		add_child(hud)
		hud.bind(self)
		if state != null:
			hud.bind_state(state)
			state.inventory.changed.connect(_refresh_held_item)
			_refresh_held_item()


func _physics_process(delta: float) -> void:
	var grounded := is_on_floor()
	_coyote = COYOTE_TIME if grounded else maxf(_coyote - delta, 0.0)
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)

	var input := Vector2.ZERO
	var wants_sprint := false
	if is_local and not movement_locked:
		input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		wants_sprint = Input.is_action_pressed(&"sprint")
		if Input.is_action_just_pressed(&"jump"):
			_jump_buffer = JUMP_BUFFER

	if _exhausted and stamina >= STAMINA_RECOVER_AT:
		_exhausted = false
	sprinting = wants_sprint and input.y < -0.1 and not _exhausted

	var wish := Basis(Vector3.UP, yaw) * Vector3(input.x, 0.0, input.y)
	var target := wish * (SPRINT_SPEED if sprinting else WALK_SPEED)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(target, (GROUND_ACCEL if grounded else AIR_ACCEL) * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not grounded:
		velocity.y -= GRAVITY * delta
	if _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = _jump_velocity
		_jump_buffer = 0.0
		_coyote = 0.0

	move_and_slide()
	_update_stamina(delta, horizontal.length())
	_update_focus()
	if global_position.y < KILL_PLANE_Y:
		respawn()


func _process(delta: float) -> void:
	if _rig == null:
		return
	_sync_rig()
	var target_fov := Settings.fov + (SPRINT_FOV_KICK if sprinting else 0.0)
	_camera.fov = move_toward(_camera.fov, target_fov, delta * 40.0)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local:
		return
	if event is InputEventMouseMotion:
		if _can_look():
			add_look(event.relative * LOOK_SPEED * Settings.mouse_sensitivity)
	elif event.is_action(&"look_hold"):
		# While a UI holds the cursor, holding the button borrows it for looking.
		if Game.is_cursor_free():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.is_pressed() else Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed(&"interact"):
		interact_with_focus()
	elif state != null and not movement_locked:
		_handle_item_input(event)


## Turns the view by a screen-space delta in radians (x right, y down).
func add_look(delta: Vector2) -> void:
	yaw = wrapf(yaw - delta.x, -PI, PI)
	pitch = clampf(pitch - delta.y, -MAX_PITCH, MAX_PITCH)


func interact_with_focus() -> void:
	if is_instance_valid(_focus) and not movement_locked:
		_focus.interact(self)


func held_item() -> StringName:
	return state.inventory.selected_id() if state != null else &""


## Puts one of the selected item down in front of the player. On a vehicle
## the item stays with the vehicle.
func drop_selected() -> ItemPickup:
	if state == null:
		return null
	var id := state.inventory.selected_id()
	if id == &"" or not state.inventory.remove_at(state.inventory.selected):
		return null
	var ground := _find_drop_ground()
	var holder: Node = ground.get("collider")
	while holder != null and not holder.is_in_group(&"carriers"):
		holder = holder.get_parent()
	var pickup := ItemPickup.create(id)
	(holder if holder != null else get_parent()).add_child(pickup)
	pickup.global_position = ground.position
	pickup.global_rotation = Vector3(0.0, yaw, 0.0)
	return pickup


## Moved along by the vehicle the player stands on, or is pushed by.
func carry_to(to: Vector3, turn: float) -> void:
	global_position = to
	yaw = wrapf(yaw + turn, -PI, PI)


func teleport(to: Vector3) -> void:
	global_position = to
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func hold_at(to: Vector3) -> void:
	movement_locked = true
	teleport(to)


func release_to(to: Vector3) -> void:
	movement_locked = false
	teleport(to)


func respawn() -> void:
	yaw = _spawn_yaw
	pitch = 0.0
	teleport(_spawn_position)


func eye_transform() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), _head.global_position)


func _can_look() -> bool:
	return not Game.is_cursor_free() or Input.is_action_pressed(&"look_hold")


func _update_stamina(delta: float, speed: float) -> void:
	var before := stamina
	if sprinting and speed > WALK_SPEED * 0.5:
		stamina = maxf(stamina - STAMINA_DRAIN * delta, 0.0)
		_regen_delay = STAMINA_REGEN_DELAY
		if stamina <= 0.0:
			_exhausted = true
	elif _regen_delay > 0.0:
		_regen_delay -= delta
	else:
		stamina = minf(stamina + STAMINA_REGEN * delta, MAX_STAMINA)
	if not is_equal_approx(before, stamina):
		stamina_changed.emit(stamina)


func _update_focus() -> void:
	var target: Object = null
	if is_local and not movement_locked and not Game.is_cursor_free():
		var eye := eye_transform()
		var query := PhysicsRayQueryParameters3D.create(
			eye.origin, eye.origin - eye.basis.z * INTERACT_RANGE)
		query.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.collider.has_method(&"interact"):
			target = hit.collider
	_focus = target
	# Asked every frame: prompts change with money, inventory and fuel.
	var prompt: String = _focus.get_prompt(self) if _focus != null else ""
	if prompt != focus_prompt:
		focus_prompt = prompt
		focus_changed.emit(prompt)


func _handle_item_input(event: InputEvent) -> void:
	var inventory := state.inventory
	if event.is_action_pressed(&"slot_next"):
		inventory.select_offset(1)
	elif event.is_action_pressed(&"slot_prev"):
		inventory.select_offset(-1)
	elif event.is_action_pressed(&"drop"):
		drop_selected()
	else:
		for i in SLOT_ACTIONS.size():
			if event.is_action_pressed(SLOT_ACTIONS[i]):
				inventory.select(i)


## The spot in front of the player where a dropped item lands, as a dictionary
## with its `position` and, when something is underfoot, the `collider`.
func _find_drop_ground() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var eye := _head.global_position
	var reach := eye + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -DROP_DISTANCE)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, reach, WORLD_MASK))
	if not hit.is_empty():
		# Stay on this side of whatever is in the way.
		reach = eye.lerp(hit.position, 0.7)
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(
		reach, reach + Vector3.DOWN * 6.0, WORLD_MASK))
	if hit.is_empty():
		return {"position": Vector3(reach.x, global_position.y, reach.z)}
	return hit


func _refresh_held_item() -> void:
	var id := held_item()
	if _hand == null or id == _held_id:
		return
	_held_id = id
	for child in _hand.get_children():
		child.queue_free()
	if id == &"":
		return
	var model := ItemVisual.build(id)
	for part in model.get_children():
		if part is GeometryInstance3D:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hand.add_child(model)


func _build_camera_rig() -> void:
	_rig = Node3D.new()
	_rig.name = "CameraRig"
	_rig.top_level = true
	# Driven by hand in _process, so the engine must not interpolate it again.
	_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_rig)
	_camera = Camera3D.new()
	_camera.fov = Settings.fov
	_camera.near = 0.05
	_camera.far = 400.0
	_rig.add_child(_camera)
	_camera.make_current()
	_hand = Node3D.new()
	_hand.position = HAND_OFFSET
	_hand.rotation = Vector3(-0.35, 0.0, -0.15)
	_hand.scale = Vector3.ONE * HAND_SCALE
	_camera.add_child(_hand)
	_sync_rig()


func _sync_rig() -> void:
	_rig.global_transform = Transform3D(
		Basis.from_euler(Vector3(pitch, yaw, 0.0)),
		_head.get_global_transform_interpolated().origin)
