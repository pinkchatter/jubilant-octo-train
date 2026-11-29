class_name EnemyDb
extends RefCounted
## Every enemy in the game, defined in one place.

const HUSK_SKIN := Color(0.38, 0.45, 0.36)
const HUSK_RAGS := Color(0.25, 0.24, 0.22)
const HUSK_EYE := Color(0.9, 0.95, 0.7)
const WOLF_FUR := Color(0.42, 0.44, 0.52)
const WOLF_EYE := Color(1.0, 0.85, 0.3)
const ALPHA_FUR := Color(0.16, 0.16, 0.2)
const ALPHA_EYE := Color(1.0, 0.2, 0.15)

static var _defs := {}


static func get_def(id: StringName) -> EnemyDef:
	_ensure()
	return _defs.get(id)


## The enemy's model, standing at the origin and facing -Z. No collision.
static func build_model(id: StringName) -> Node3D:
	var root := Node3D.new()
	var def := get_def(id)
	if def == null:
		return root
	for part: Array in def.parts:
		var emission: float = part[3] if part.size() > 3 else 0.0
		Blockout.box(root, part[0], part[1], part[2], false, emission)
	root.scale = Vector3.ONE * def.scale
	return root


## Box around the unscaled model.
static func bounds(id: StringName) -> AABB:
	var def := get_def(id)
	var box := AABB()
	for i in def.parts.size():
		var size: Vector3 = def.parts[i][0]
		var offset: Vector3 = def.parts[i][1]
		var part := AABB(offset - size / 2.0, size)
		box = part if i == 0 else box.merge(part)
	return box


static func _ensure() -> void:
	if not _defs.is_empty():
		return
	_add(&"husk", "Husk", {
		max_health = 40.0, speed = 2.2, damage = 10.0, attack_interval = 1.2, reach = 1.0,
		sight = 22.0, hearing = 1.5, coins = 3, radius = 0.35, height = 1.8,
	}, [
		[Vector3(0.2, 0.75, 0.22), Vector3(-0.14, 0.375, 0.0), HUSK_RAGS],
		[Vector3(0.2, 0.75, 0.22), Vector3(0.14, 0.375, 0.0), HUSK_RAGS],
		[Vector3(0.52, 0.7, 0.3), Vector3(0.0, 1.1, 0.0), HUSK_RAGS.lightened(0.12)],
		[Vector3(0.32, 0.32, 0.32), Vector3(0.0, 1.62, 0.0), HUSK_SKIN],
		[Vector3(0.13, 0.13, 0.6), Vector3(-0.3, 1.3, -0.35), HUSK_SKIN],
		[Vector3(0.13, 0.13, 0.6), Vector3(0.3, 1.3, -0.35), HUSK_SKIN],
		[Vector3(0.07, 0.05, 0.02), Vector3(-0.08, 1.66, -0.165), HUSK_EYE, 2.0],
		[Vector3(0.07, 0.05, 0.02), Vector3(0.08, 1.66, -0.165), HUSK_EYE, 2.0],
	])
	_add(&"fog_wolf", "Fog wolf", {
		max_health = 30.0, speed = 6.5, damage = 8.0, attack_interval = 0.9, reach = 1.0,
		sight = 30.0, coins = 4, fears_fire = true, radius = 0.4, height = 0.9,
	}, _wolf_parts(WOLF_FUR, WOLF_EYE))
	_add(&"alpha_wolf", "Alpha wolf", {
		max_health = 90.0, speed = 6.0, damage = 14.0, attack_interval = 1.1, reach = 1.2,
		sight = 34.0, body_value = 30, radius = 0.55, height = 1.3, scale = 1.45,
	}, _wolf_parts(ALPHA_FUR, ALPHA_EYE))


static func _wolf_parts(fur: Color, eye: Color) -> Array:
	var dark := fur.darkened(0.2)
	return [
		[Vector3(0.4, 0.42, 1.1), Vector3(0.0, 0.62, 0.05), fur],
		[Vector3(0.3, 0.3, 0.4), Vector3(0.0, 0.78, -0.68), fur.lightened(0.08)],
		[Vector3(0.16, 0.14, 0.22), Vector3(0.0, 0.72, -0.96), dark],
		[Vector3(0.08, 0.14, 0.06), Vector3(-0.1, 0.98, -0.6), dark],
		[Vector3(0.08, 0.14, 0.06), Vector3(0.1, 0.98, -0.6), dark],
		[Vector3(0.12, 0.42, 0.12), Vector3(-0.14, 0.21, -0.38), dark],
		[Vector3(0.12, 0.42, 0.12), Vector3(0.14, 0.21, -0.38), dark],
		[Vector3(0.12, 0.42, 0.12), Vector3(-0.14, 0.21, 0.48), dark],
		[Vector3(0.12, 0.42, 0.12), Vector3(0.14, 0.21, 0.48), dark],
		[Vector3(0.1, 0.1, 0.45), Vector3(0.0, 0.78, 0.78), fur],
		[Vector3(0.05, 0.04, 0.02), Vector3(-0.08, 0.84, -0.885), eye, 2.5],
		[Vector3(0.05, 0.04, 0.02), Vector3(0.08, 0.84, -0.885), eye, 2.5],
	]


static func _add(id: StringName, enemy_title: String, numbers: Dictionary, parts: Array) -> void:
	var def := EnemyDef.new()
	def.id = id
	def.title = enemy_title
	def.parts = parts
	for key: String in numbers:
		def.set(key, numbers[key])
	_defs[id] = def
