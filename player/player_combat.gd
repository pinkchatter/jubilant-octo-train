class_name PlayerCombat
extends Node
## What a player does with the item in hand: swing it, shoot it, reload it,
## heal with it, or burn it down if it is a torch.

const MELEE_WINDUP := 0.12
const SHOT_RANGE := 60.0
## How far a gunshot is heard.
const SHOT_NOISE := 80.0
const RELOAD_TIME := 1.2
const WORLD_MASK := 1
const TRACER_TIME := 0.06
const TRACER := Color(1.0, 0.9, 0.55)

var player: Player
## Seconds until the item can be used again.
var cooldown := 0.0

var _swing: ItemDef
var _swing_left := 0.0


func _physics_process(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if _swing != null:
		_swing_left -= delta
		if _swing_left <= 0.0:
			var def := _swing
			_swing = null
			_land_swing(def)
	if Game.run != null and player.holds_flame():
		if Game.run.burn_torch(player.player_id, delta):
			Game.notify("Your torch burned out")


## Uses the item in hand, on whatever the player is looking at.
func try_use() -> void:
	if cooldown > 0.0 or _swing != null or not _can_act():
		return
	var id := player.held_item()
	var def := ItemDb.get_def(id)
	if def == null:
		return
	var focus := player.focus_object()
	if focus != null and focus.has_method(&"use_item") and focus.use_item(player, id):
		cooldown = 0.3
		return
	if def.ranged:
		_shoot(def)
	elif def.reach > 0.0:
		cooldown = def.use_interval
		_swing = def
		_swing_left = MELEE_WINDUP
		player.animate_hand(&"swing")
	elif def.heal > 0.0:
		_heal(def)


func reload() -> void:
	if cooldown > 0.0 or not _can_act():
		return
	var def := ItemDb.get_def(player.held_item())
	if def == null or not def.ranged:
		return
	match Game.run.request_reload(player.player_id):
		RunState.Result.OK:
			cooldown = RELOAD_TIME
			Game.notify("Reloaded")
		RunState.Result.NO_AMMO:
			Game.notify("No ammo left")


func _can_act() -> bool:
	return (Game.run != null and player.state != null and player.state.is_alive()
		and player.carried_body == null and not player.movement_locked)


## The blow lands a moment after the swing starts.
func _land_swing(def: ItemDef) -> void:
	var eye := player.eye_transform()
	var forward := Vector3(-eye.basis.z.x, 0.0, -eye.basis.z.z)
	var space := player.get_world_3d().direct_space_state
	var struck: Array[Enemy] = []
	var best: Enemy = null
	var best_angle := INF
	for enemy: Enemy in get_tree().get_nodes_in_group(&"enemies"):
		var to := enemy.aim_point() - eye.origin
		if to.length() - enemy.def.radius > def.reach:
			continue
		# Only the direction on the ground counts, so low enemies need no aiming down.
		var flat := Vector3(to.x, 0.0, to.z)
		var angle := forward.angle_to(flat) if flat.length() > enemy.def.radius else 0.0
		if angle > deg_to_rad(def.arc):
			continue
		var wall := PhysicsRayQueryParameters3D.create(eye.origin, enemy.aim_point(), WORLD_MASK)
		if not space.intersect_ray(wall).is_empty():
			continue
		struck.append(enemy)
		if angle < best_angle:
			best_angle = angle
			best = enemy
	if not def.sweeps and best != null:
		struck = [best]
	for enemy in struck:
		var push := enemy.global_position - player.global_position
		push.y = 0.0
		if def.burn > 0.0:
			enemy.ignite(def.burn, player)
		enemy.take_damage(def.damage, player, push.normalized())


func _shoot(def: ItemDef) -> void:
	match Game.run.request_fire(player.player_id):
		RunState.Result.OK:
			pass
		RunState.Result.NO_AMMO:
			cooldown = 0.3
			Game.notify("Empty - press R to reload")
			return
		_:
			return
	cooldown = def.use_interval
	player.animate_hand(&"kick")
	var eye := player.eye_transform()
	var aim := -eye.basis.z
	var end := eye.origin + aim * SHOT_RANGE
	var query := PhysicsRayQueryParameters3D.create(eye.origin, end, WORLD_MASK | Enemy.LAYER)
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		end = hit.position
		var enemy := hit.collider as Enemy
		if enemy != null:
			enemy.take_damage(def.damage, player, aim)
	_draw_tracer(player.muzzle_position(), end)
	get_tree().call_group(&"enemies", &"hear", player.global_position, SHOT_NOISE)


func _heal(def: ItemDef) -> void:
	match Game.run.request_heal(player.player_id):
		RunState.Result.OK:
			cooldown = 0.8
			Game.notify("+%d health" % roundi(def.heal))
		RunState.Result.NOT_HURT:
			cooldown = 0.5
			Game.notify("You are not hurt")


## A short streak of light along the bullet's path.
func _draw_tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.3:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.025, 0.025, length)
	var tracer := MeshInstance3D.new()
	tracer.mesh = mesh
	tracer.material_override = Blockout.material(TRACER, 3.0)
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	player.get_parent().add_child(tracer)
	var along := (to - from) / length
	var up := Vector3.RIGHT if absf(along.y) > 0.99 else Vector3.UP
	tracer.global_transform = Transform3D(Basis.looking_at(along, up), (from + to) / 2.0)
	get_tree().create_timer(TRACER_TIME, false).timeout.connect(tracer.queue_free)
