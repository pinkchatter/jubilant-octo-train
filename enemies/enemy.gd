class_name Enemy
extends CharacterBody3D
## A hostile creature. It notices players by sight or by noise, chases them,
## boards a stopped railcar by its steps, strikes in melee and dies. All its
## numbers come from its EnemyDef.

signal died(enemy: Enemy, killer: Player)

enum Mode { IDLE, CHASE, WINDUP, RECOVER, DEAD }

## Physics layer 4.
const LAYER := 8
const GRAVITY := 22.0
const ACCELERATION := 18.0
## Pause between deciding to strike and the blow, so it can be dodged.
const WINDUP_TIME := 0.4
## How much further than its reach a wound-up blow still lands.
const REACH_SLACK := 1.3
const MAX_HEIGHT_GAP := 1.7
const SCAN_INTERVAL := 0.25
## Gives up on a target this many times its sight away, after a while.
const GIVE_UP_RANGE := 3.0
const GIVE_UP_TIME := 6.0
const BURN_TIME := 4.0
## Enemies afraid of fire stay this far from a lit torch.
const FIRE_DISTANCE := 7.0
const KNOCKBACK := 3.5
const FLASH_TIME := 0.12
const PLAYER_RADIUS := 0.35
## Below this railcar speed an enemy heads for its boarding steps.
const BOARDING_SPEED := 3.0
const STUCK_TIME := 0.5
const SIDESTEP_TIME := 0.9

static var _flash_material: StandardMaterial3D

var def: EnemyDef
var health := 0.0
var mode := Mode.IDLE
var target: Player
## The vehicle the enemy stands on, if any. Set by the vehicle.
var carrier: Node3D
## Facing: 0 looks down -Z.
var yaw := 0.0

var _timer := 0.0
var _scan_wait := 0.0
var _lost_for := 0.0
var _burn_left := 0.0
var _burn_rate := 0.0
var _burner: Player
var _flash_left := 0.0
var _asleep := false
var _stuck_for := 0.0
var _sidestep_left := 0.0
var _sidestep_sign := 1.0
var _model: Node3D
var _bar: MeshInstance3D


static func create(kind: StringName) -> Enemy:
	var enemy := Enemy.new()
	enemy.def = EnemyDb.get_def(kind)
	enemy.health = enemy.def.max_health
	return enemy


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"carriables")
	collision_layer = LAYER
	collision_mask = 1 | 2 | LAYER
	floor_snap_length = 0.3

	var capsule := CapsuleShape3D.new()
	capsule.radius = def.radius
	capsule.height = def.height
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position = Vector3(0.0, def.height / 2.0, 0.0)
	add_child(collision)

	_model = EnemyDb.build_model(def.id)
	_model.rotation.y = yaw
	add_child(_model)
	_build_health_bar()
	# Spreads the scans of a group over several frames.
	_scan_wait = fmod(absf(position.x) + absf(position.z), SCAN_INTERVAL)


func _physics_process(delta: float) -> void:
	if mode == Mode.DEAD:
		return
	_update_flash(delta)
	if _burn_left > 0.0:
		_burn_left -= delta
		take_damage(_burn_rate * delta, _burner, Vector3.ZERO, false)
		if mode == Mode.DEAD:
			return

	var wish := Vector3.ZERO
	match mode:
		Mode.IDLE:
			_scan(delta)
			if _asleep:
				return
		Mode.CHASE:
			wish = _chase(delta)
		Mode.WINDUP:
			_timer -= delta
			if _timer <= 0.0:
				_strike()
		Mode.RECOVER:
			_timer -= delta
			if _timer <= 0.0:
				mode = Mode.CHASE

	var flat := Vector3(velocity.x, 0.0, velocity.z).move_toward(wish, ACCELERATION * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()
	_track_stuck(delta, wish)
	# An idle enemy at rest costs nothing until something wakes it.
	_asleep = mode == Mode.IDLE and is_on_floor() and velocity.length_squared() < 0.01
	_model.rotation.y = lerp_angle(_model.rotation.y, yaw, minf(delta * 10.0, 1.0))


# --- Senses -------------------------------------------------------------------

## A noise at `at` that carries `radius` metres wakes idle enemies in earshot.
func hear(at: Vector3, radius: float) -> void:
	if mode != Mode.IDLE or global_position.distance_to(at) > radius * def.hearing:
		return
	var source := _nearest_player(at, INF)
	if source != null:
		_notice(source)


func _scan(delta: float) -> void:
	_scan_wait -= delta
	if _scan_wait > 0.0:
		return
	_scan_wait = SCAN_INTERVAL
	var seen := _nearest_player(global_position, def.sight)
	if seen != null:
		_notice(seen)


func _nearest_player(from: Vector3, within: float) -> Player:
	var nearest: Player = null
	var nearest_gap := within
	for player: Player in get_tree().get_nodes_in_group(&"players"):
		if player.state == null or not player.state.is_alive():
			continue
		var gap := player.global_position.distance_to(from)
		if gap <= nearest_gap:
			nearest_gap = gap
			nearest = player
	return nearest


func _notice(player: Player) -> void:
	target = player
	mode = Mode.CHASE
	_lost_for = 0.0
	_asleep = false


func _calm() -> void:
	target = null
	mode = Mode.IDLE
	_lost_for = 0.0


func _target_valid() -> bool:
	return is_instance_valid(target) and target.state != null and target.state.is_alive()


# --- Chasing ------------------------------------------------------------------

## Decides what to do about the target. Returns the velocity it wants.
func _chase(delta: float) -> Vector3:
	if not _target_valid():
		_calm()
		return Vector3.ZERO
	var to := target.global_position - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var distance := flat.length()
	if distance > def.sight * GIVE_UP_RANGE:
		_lost_for += delta
		if _lost_for >= GIVE_UP_TIME:
			_calm()
			return Vector3.ZERO
	else:
		_lost_for = 0.0

	if def.fears_fire and target.holds_flame():
		_face(flat)
		if distance < FIRE_DISTANCE - 1.0:
			return -flat.normalized() * def.speed
		if distance < FIRE_DISTANCE + 1.0:
			return Vector3.ZERO
	elif distance - def.radius - PLAYER_RADIUS <= def.reach and absf(to.y) <= MAX_HEIGHT_GAP:
		_face(flat)
		mode = Mode.WINDUP
		_timer = WINDUP_TIME
		return Vector3.ZERO

	var step := _goal() - global_position
	step.y = 0.0
	if step.length() < 0.05:
		return Vector3.ZERO
	var heading := step.normalized()
	if _sidestep_left > 0.0:
		heading = (heading * 0.2 + Vector3(-heading.z, 0.0, heading.x) * _sidestep_sign).normalized()
	_face(heading)
	return heading * def.speed


## Where to walk: at the target, or round to the steps of the railcar they
## stand on, since its deck is too high to climb anywhere else.
func _goal() -> Vector3:
	var car := target.carrier as Railcar
	if car == null or absf(car.speed) >= BOARDING_SPEED:
		return target.global_position
	var local := car.to_local(global_position)
	if carrier == car and local.y > Railcar.DECK_TOP - 0.2:
		return target.global_position
	# From beside the deck, someone close enough to this edge can be hit from the ground.
	var side := -1.0 if local.z < 0.0 else 1.0
	var across := Railcar.HALF_WIDTH - side * car.to_local(target.global_position).z - PLAYER_RADIUS
	if absf(local.z) > Railcar.HALF_WIDTH and local.x > Railcar.DECK_REAR and across <= def.reach:
		return target.global_position
	if absf(local.z) < 0.3 and local.x < Railcar.DECK_REAR:
		return car.to_global(Vector3(Railcar.DECK_REAR + 0.8, Railcar.DECK_TOP, 0.0))
	return car.to_global(Vector3(Railcar.REAR - 0.8, 0.0, 0.0))


## Blocked by something? Then step sideways for a moment, alternating sides.
func _track_stuck(delta: float, wish: Vector3) -> void:
	if _sidestep_left > 0.0:
		_sidestep_left -= delta
		return
	if wish.length_squared() < 0.01 or get_real_velocity().length() > def.speed * 0.25:
		_stuck_for = 0.0
		return
	_stuck_for += delta
	if _stuck_for >= STUCK_TIME:
		_stuck_for = 0.0
		_sidestep_left = SIDESTEP_TIME
		_sidestep_sign = -_sidestep_sign


func _face(direction: Vector3) -> void:
	if direction.length_squared() > 0.0001:
		yaw = atan2(-direction.x, -direction.z)


# --- Fighting -----------------------------------------------------------------

func _strike() -> void:
	mode = Mode.RECOVER
	_timer = maxf(def.attack_interval - WINDUP_TIME, 0.1)
	if not _target_valid():
		return
	var to := target.global_position - global_position
	var gap := Vector3(to.x, 0.0, to.z).length() - def.radius - PLAYER_RADIUS
	if gap > def.reach * REACH_SLACK or absf(to.y) > MAX_HEIGHT_GAP:
		return
	if def.fears_fire and target.holds_flame():
		return
	var lunge := create_tween()
	lunge.tween_property(_model, "position", Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -0.3), 0.08)
	lunge.tween_property(_model, "position", Vector3.ZERO, 0.15)
	target.take_hit(def.damage, self)


## `push` is the direction a blow knocks the enemy in.
func take_damage(amount: float, by: Player = null, push := Vector3.ZERO, flash := true) -> void:
	if mode == Mode.DEAD or amount <= 0.0:
		return
	health -= amount
	_asleep = false
	_bar.visible = true
	_bar.scale.x = clampf(health / def.max_health, 0.02, 1.0)
	if flash:
		_flash_left = FLASH_TIME
		_set_flash(true)
		velocity += push * KNOCKBACK
	if mode == Mode.IDLE and by != null and by.state != null and by.state.is_alive():
		_notice(by)
	if health <= 0.0:
		_die(by)


## Sets the enemy alight: `rate` damage per second for a few seconds.
func ignite(rate: float, by: Player) -> void:
	if mode == Mode.DEAD:
		return
	_burn_left = BURN_TIME
	_burn_rate = rate
	_burner = by


func is_burning() -> bool:
	return _burn_left > 0.0


## Hit by a railcar at speed: hurt and thrown clear of the rails.
func rammed(car: Railcar) -> void:
	var local := car.to_local(global_position)
	var side := -1.0 if local.z < 0.0 else 1.0
	global_position = car.to_global(Vector3(local.x, local.y, side * (Railcar.HALF_WIDTH + 1.2)))
	velocity = car.global_basis.x * car.speed * 0.6 + car.global_basis.z * side * 3.0
	take_damage(absf(car.speed) * Railcar.RAM_DAMAGE)


## Moved along by the vehicle the enemy stands on, or is pushed by.
func carry_to(to: Vector3, turn: float) -> void:
	global_position = to
	yaw = wrapf(yaw + turn, -PI, PI)


## The point blows and shots are aimed at.
func aim_point() -> Vector3:
	return global_position + Vector3(0.0, def.height * 0.55, 0.0)


func _die(by: Player) -> void:
	mode = Mode.DEAD
	collision_layer = 0
	collision_mask = 0
	remove_from_group(&"enemies")
	remove_from_group(&"carriables")
	died.emit(self, by)
	queue_free()


# --- Looks --------------------------------------------------------------------

func _update_flash(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left -= delta
	if _flash_left <= 0.0:
		_set_flash(false)


func _set_flash(on: bool) -> void:
	if _flash_material == null:
		_flash_material = StandardMaterial3D.new()
		_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_material.albedo_color = Color(1.0, 1.0, 1.0, 0.6)
	for part in _model.get_children():
		if part is GeometryInstance3D:
			part.material_overlay = _flash_material if on else null


## A red bar over the head, shown once the enemy has been hurt.
func _build_health_bar() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.8, 0.07)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_color = Color(0.9, 0.15, 0.1)
	_bar = MeshInstance3D.new()
	_bar.mesh = quad
	_bar.material_override = material
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar.position = Vector3(0.0, def.height + 0.3, 0.0)
	_bar.visible = false
	add_child(_bar)
