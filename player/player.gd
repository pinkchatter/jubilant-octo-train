class_name Player
extends CharacterBody3D
## First-person character: walk, sprint, jump, look around and interact.
##
## The body never rotates. Facing lives in `yaw`/`pitch`, and the camera rig
## follows the physics-interpolated body every rendered frame so movement
## stays smooth at any refresh rate while looking stays instant.

signal stamina_changed(value: float)
signal focus_changed(prompt: String)
signal hurt(amount: float)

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
const HAND_REST := Vector3(-0.35, 0.0, -0.15)
const ENEMY_MASK := 8
## Share of normal speed while carrying a body.
const CARRY_PACE := 0.7
## Where a carried body shows at the edge of the view.
const CARRY_OFFSET := Vector3(-0.16, -0.24, -0.2)
const CARRY_SCALE := 0.13

@export var player_id := 1
@export var is_local := true

## Wallet and inventory for the run; null in the lobby. Set before entering the tree.
var state: PlayerState
## The vehicle the player is riding, if any. Set by the vehicle.
var carrier: Node3D
## The body the player is carrying, if any.
var carried_body: Body
var combat: PlayerCombat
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
var _carry_anchor: Node3D
var _flame: OmniLight3D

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
	collision_mask = WORLD_MASK | ENEMY_MASK
	if state != null:
		combat = PlayerCombat.new()
		combat.player = self
		add_child(combat)
		state.died.connect(_on_died)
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
	var pace := CARRY_PACE if carried_body != null else 1.0
	var target := wish * (SPRINT_SPEED if sprinting else WALK_SPEED) * pace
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
	if (is_local and combat != null and not movement_locked and not Game.is_cursor_free()
			and Input.is_action_pressed(&"attack")):
		combat.try_use()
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


## What the player is looking at and could use, if anything.
func focus_object() -> Object:
	return _focus if is_instance_valid(_focus) else null


## True while a lit torch is in hand.
func holds_flame() -> bool:
	if carried_body != null:
		return false
	var def := ItemDb.get_def(held_item())
	return def != null and def.lights


## Struck by an enemy.
func take_hit(amount: float, _from: Node3D = null) -> void:
	if Game.run == null:
		return
	if Game.run.request_damage(player_id, amount) == RunState.Result.OK:
		hurt.emit(amount)


## Where shots appear to leave from.
func muzzle_position() -> Vector3:
	return _hand.global_position if _hand != null else _head.global_position


## Moves the item in hand: &"swing" for a blow, &"kick" for a shot.
func animate_hand(kind: StringName) -> void:
	if _hand == null:
		return
	var away := HAND_REST + (Vector3(-0.95, 0.0, 0.25) if kind == &"swing" else Vector3(0.3, 0.0, 0.0))
	var tween := _hand.create_tween()
	tween.tween_property(_hand, "rotation", away, 0.07)
	tween.tween_property(_hand, "rotation", HAND_REST, 0.18)


# --- Carrying bodies ----------------------------------------------------------

func pick_up_body(body: Body) -> void:
	if carried_body != null or movement_locked or state == null:
		return
	if body.tied:
		body.set_tied(false)
		if state.inventory.add(&"rope") == 0:
			# No room for the rope: it stays where the body lay.
			var rope := ItemPickup.create(&"rope")
			body.get_parent().add_child(rope)
			rope.global_position = body.global_position
	if body.railcar != null:
		body.railcar.unload_body(body)
	carried_body = body
	body.set_carried(true)
	body.reparent(_carry_anchor if _carry_anchor != null else self, false)
	body.transform = Transform3D.IDENTITY
	_refresh_hands()


## Lays the carried body down in front of the player. On a railcar it goes
## onto the flatbed; on a bounty square it is sold.
func put_down_body() -> bool:
	if carried_body == null:
		return false
	return _lay_body(_find_drop_ground())


func _lay_body(ground: Dictionary) -> bool:
	var body := carried_body
	var holder: Node = ground.get("collider")
	while holder != null and not holder.is_in_group(&"carriers"):
		holder = holder.get_parent()
	var car := holder as Railcar
	if car != null:
		if not car.load_body(body, ground.position):
			Game.notify("The flatbed is full")
			return false
	else:
		body.reparent(get_parent(), false)
		body.global_position = ground.position
		body.global_rotation = Vector3(0.0, yaw, 0.0)
	carried_body = null
	body.set_carried(false)
	body.reset_physics_interpolation()
	_refresh_hands()
	get_tree().call_group(&"bounty_squares", &"offer", body)
	return true


func _on_died() -> void:
	movement_locked = true
	if carried_body != null:
		_lay_body({"position": global_position, "collider": carrier})
	if _hand != null:
		_hand.visible = false
		# The view sinks to the ground.
		create_tween().tween_property(_head, "position:y", 0.45, 0.6)


func _refresh_hands() -> void:
	if _hand != null:
		_hand.visible = carried_body == null
		_flame.visible = holds_flame()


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
	if carried_body != null:
		# Hands full: the only thing to do is to put the body down.
		if event.is_action_pressed(&"drop"):
			put_down_body()
		return
	var inventory := state.inventory
	if event.is_action_pressed(&"slot_next"):
		inventory.select_offset(1)
	elif event.is_action_pressed(&"slot_prev"):
		inventory.select_offset(-1)
	elif event.is_action_pressed(&"drop"):
		drop_selected()
	elif event.is_action_pressed(&"reload"):
		combat.reload()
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
	if _hand == null:
		return
	_flame.visible = holds_flame()
	if id == _held_id:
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
	_hand.rotation = HAND_REST
	_hand.scale = Vector3.ONE * HAND_SCALE
	_camera.add_child(_hand)
	_carry_anchor = Node3D.new()
	_carry_anchor.position = CARRY_OFFSET
	_carry_anchor.rotation = Vector3(0.0, 0.6, 0.0)
	_carry_anchor.scale = Vector3.ONE * CARRY_SCALE
	_camera.add_child(_carry_anchor)
	# The light of a torch in hand.
	_flame = OmniLight3D.new()
	_flame.position = Vector3(0.2, 0.0, -0.3)
	_flame.omni_range = 13.0
	_flame.light_energy = 2.2
	_flame.light_color = Color(1.0, 0.72, 0.4)
	_flame.visible = false
	_camera.add_child(_flame)
	_sync_rig()


func _sync_rig() -> void:
	_rig.global_transform = Transform3D(
		Basis.from_euler(Vector3(pitch, yaw, 0.0)),
		_head.get_global_transform_interpolated().origin)
