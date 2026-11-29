class_name DryFlats
extends RefCounted
## Zone 1, the Dry Flats: scenery and points of interest for a piece of track.

const SAND := Color(0.42, 0.35, 0.25)
const ROCK := Color(0.38, 0.35, 0.32)
const SHRUB := Color(0.2, 0.24, 0.13)
const CACTUS := Color(0.22, 0.34, 0.22)
const WOOD := Color(0.37, 0.27, 0.19)
const DARK_WOOD := Color(0.22, 0.16, 0.12)
const IRON := Color(0.12, 0.12, 0.14)
const DIRT := Color(0.3, 0.24, 0.17)
const RAG := Color(0.75, 0.12, 0.1)

const SCATTER_COUNT := 220
const SCATTER_REACH := 130.0
const TRACK_CLEARANCE := 5.0
const POLE_SPACING := 50.0
const POLE_SIDE := 5.0
## Half the length of track that a rubble pile keeps the railcar away from.
const RUBBLE_CLEARANCE := 2.6
## Scale of the spiral the members of an enemy group stand on: they end up
## at least about this far apart.
const GROUP_SPACING := 1.5
const GOLDEN_ANGLE := 2.39996
## How far behind the water tower the wolf pack lairs.
const LAIR_DISTANCE := 6.0

static var _meshes := {}


## Builds the scenery and the feature of one piece. Returns what the level
## needs to know about: `rubble`, `cache`, `pickups` and `bag`, when present.
static func build_piece(parent: Node3D, piece: TrackPiece) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = piece.content_seed
	_scatter(parent, piece, rng)
	_poles(parent, piece)

	var frame := piece.transform_at(piece.feature_along) \
		.translated_local(Vector3(0.0, 0.0, piece.feature_side))
	# Features are built facing +Z; on the right of the track that is away from it.
	if piece.feature_side > 0.0:
		frame = frame.rotated_local(Vector3.UP, PI)
	match piece.feature:
		TrackPiece.Feature.RUBBLE:
			return {&"rubble": _rubble(parent, frame, rng)}
		TrackPiece.Feature.CACHE:
			return {&"cache": _cache(parent, frame, rng)}
		TrackPiece.Feature.BARN:
			return _barn(parent, frame, rng)
		TrackPiece.Feature.WRECK:
			return _wreck(parent, frame)
		TrackPiece.Feature.TOWER:
			_tower(parent, frame)
	return {}


## Enemies waiting on a piece, each as {kind, at, facing}. `index` is the
## piece's place on the leg: the first stretch out of a station is always quiet.
static func spawn_plan(piece: TrackPiece, index: int, party_size: int) -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	if piece.feature == TrackPiece.Feature.STATION or index <= 1:
		return plan
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:spawns" % piece.content_seed)
	# Bigger parties meet bigger groups.
	var crowd := 1.0 + 0.5 * (party_size - 1)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var roll := rng.randf()
	var along := rng.randf_range(40.0, 160.0)
	var reach := side * rng.randf_range(14.0, 40.0)
	match piece.feature:
		TrackPiece.Feature.RUBBLE:
			# An ambush waits beside every rubble pile.
			_add_group(plan, piece, rng, _pack(&"husk", rng.randi_range(3, 4) * crowd),
				piece.feature_along, side * rng.randf_range(20.0, 26.0))
		TrackPiece.Feature.TOWER:
			# The alpha's pack lairs behind the water tower.
			var pack: Array[StringName] = [&"alpha_wolf"]
			pack.append_array(_pack(&"fog_wolf", 2 * crowd))
			_add_group(plan, piece, rng, pack, piece.feature_along,
				piece.feature_side + signf(piece.feature_side) * LAIR_DISTANCE)
		_:
			# Not on top of the piece's barn, wreck or cache.
			if (piece.feature != TrackPiece.Feature.NONE and signf(reach) == signf(piece.feature_side)
					and absf(along - piece.feature_along) < 14.0):
				reach = -reach
			if roll < 0.4:
				_add_group(plan, piece, rng, _pack(&"husk", rng.randi_range(3, 6) * crowd), along, reach)
			elif roll < 0.65:
				_add_group(plan, piece, rng, _pack(&"fog_wolf", rng.randi_range(2, 3) * crowd), along, reach)
	return plan


static func _pack(kind: StringName, count: float) -> Array[StringName]:
	var pack: Array[StringName] = []
	pack.resize(roundi(count))
	pack.fill(kind)
	return pack


## Adds a group of enemies gathered around a point beside the track. They
## stand on a sunflower spiral, which keeps them evenly apart.
static func _add_group(plan: Array[Dictionary], piece: TrackPiece, rng: RandomNumberGenerator,
		kinds: Array[StringName], along: float, side: float) -> void:
	var twist := rng.randf() * TAU
	for i in kinds.size():
		var spot := Vector2.from_angle(twist + i * GOLDEN_ANGLE) * GROUP_SPACING * sqrt(i + 0.5)
		var at := piece.transform_at(clampf(along + spot.x, 0.0, piece.length)) \
			.translated_local(Vector3(0.0, 0.0, side + spot.y)).origin
		plan.append({kind = kinds[i], at = at, facing = rng.randf() * TAU})


static func _scatter(parent: Node3D, piece: TrackPiece, rng: RandomNumberGenerator) -> void:
	var rocks: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	var cacti: Array[Transform3D] = []
	for i in SCATTER_COUNT:
		var along := rng.randf() * piece.length
		# Squared, so the ground is busier near the track where it shows speed.
		var reach := lerpf(TRACK_CLEARANCE, SCATTER_REACH, rng.randf() * rng.randf())
		var side := reach if rng.randf() < 0.5 else -reach
		var kind := rng.randf()
		var size := rng.randf_range(0.6, 1.5)
		var spin := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3.ZERO)
		var stretch := Vector3(rng.randf_range(0.6, 1.6), rng.randf_range(0.5, 1.3), 1.0)
		if _is_reserved(piece, along, side):
			continue
		var base := piece.transform_at(along)
		if kind < 0.5:
			shrubs.append(base.translated_local(Vector3(0.0, 0.23 * size, side))
				* spin.scaled_local(Vector3.ONE * size))
		elif kind < 0.86:
			rocks.append(base.translated_local(Vector3(0.0, 0.1 * size, side))
				* spin.scaled_local(stretch * size))
		else:
			cacti.append(base.translated_local(Vector3(0.0, 0.0, side))
				* spin.scaled_local(Vector3.ONE * size))
	Blockout.multimesh(parent, _mesh(&"shrub"), SHRUB, shrubs)
	Blockout.multimesh(parent, _mesh(&"rock"), ROCK, rocks)
	Blockout.multimesh(parent, _mesh(&"cactus"), CACTUS, cacti)


## True where scenery would stand inside a station or a feature.
static func _is_reserved(piece: TrackPiece, along: float, side: float) -> bool:
	if piece.feature == TrackPiece.Feature.STATION:
		return side < 4.0 and side > -36.0 and absf(along - piece.feature_along) < 24.0
	if piece.feature == TrackPiece.Feature.NONE:
		return false
	return absf(along - piece.feature_along) < 9.0 and absf(side - piece.feature_side) < 9.0


static func _poles(parent: Node3D, piece: TrackPiece) -> void:
	var poles: Array[Transform3D] = []
	for i in int(piece.length / POLE_SPACING):
		poles.append(piece.transform_at((i + 0.5) * POLE_SPACING)
			.translated_local(Vector3(0.0, 0.0, POLE_SIDE)))
	Blockout.multimesh(parent, _mesh(&"pole"), DARK_WOOD, poles)


static func _rubble(parent: Node3D, frame: Transform3D, rng: RandomNumberGenerator) -> Diggable:
	var pile := Diggable.new()
	pile.action = "Clear rubble"
	pile.tool_hint = "Rubble - hold the stone shovel to clear it"
	pile.digs_left = 3
	pile.transform = frame
	var heap := Node3D.new()
	pile.add_child(heap)
	pile.visual = heap
	for i in 10:
		var size := Vector3(
			rng.randf_range(0.5, 1.1), rng.randf_range(0.4, 0.9), rng.randf_range(0.5, 1.1))
		var at := Vector3(rng.randf_range(-0.8, 0.8), size.y * 0.4 + rng.randf() * 0.35,
			rng.randf_range(-1.3, 1.3))
		var rock := Blockout.box(heap, size, at, ROCK.darkened(0.08 * rng.randi_range(0, 3)), false)
		rock.rotation = Vector3(rng.randf() * 0.6, rng.randf() * TAU, rng.randf() * 0.6)
	_add_box_collider(pile, Vector3(2.4, 1.2, 3.2))
	parent.add_child(pile)
	return pile


static func _cache(parent: Node3D, frame: Transform3D, rng: RandomNumberGenerator) -> Diggable:
	var money := rng.randi_range(2, 5) * 5
	var cache := Diggable.new()
	cache.action = "Dig up the cache"
	cache.tool_hint = "Something is buried here - hold the stone shovel to dig"
	cache.digs_left = 2
	cache.set_meta(&"money", money)
	# Seen by the interact ray, but never in the way.
	cache.collision_layer = ItemPickup.ITEMS_LAYER
	cache.collision_mask = 0
	cache.transform = frame
	var mound := Node3D.new()
	cache.add_child(mound)
	cache.visual = mound
	Blockout.cylinder(mound, 0.8, 0.3, Vector3(0.0, 0.15, 0.0), DIRT, false, 0.0, 0.4, 10)
	# A marker that can be spotted from the railcar.
	Blockout.box(cache, Vector3(0.07, 1.5, 0.07), Vector3(0.75, 0.75, 0.0), DARK_WOOD, false)
	Blockout.box(cache, Vector3(0.4, 0.25, 0.03), Vector3(0.95, 1.33, 0.0), RAG, false)
	_add_box_collider(cache, Vector3(1.6, 0.6, 1.6))
	parent.add_child(cache)
	cache.finished.connect(func(_player: Player) -> void:
		var bag := MoneyBag.create(money)
		bag.transform = frame
		parent.add_child(bag))
	return cache


static func _barn(parent: Node3D, frame: Transform3D, rng: RandomNumberGenerator) -> Dictionary:
	var barn := Node3D.new()
	barn.transform = frame
	parent.add_child(barn)
	# Open toward the track, with three walls and a roof.
	Blockout.box(barn, Vector3(6.0, 0.04, 5.0), Vector3.ZERO, WOOD.darkened(0.3), false)
	Blockout.box(barn, Vector3(6.0, 3.0, 0.2), Vector3(0.0, 1.5, -2.4), WOOD)
	for side: float in [-1.0, 1.0]:
		Blockout.box(barn, Vector3(0.2, 3.0, 5.0), Vector3(side * 2.9, 1.5, 0.0), WOOD)
	Blockout.prism(barn, Vector3(6.8, 1.6, 5.8), Vector3(0.0, 3.8, 0.0), DARK_WOOD)

	var pickups: Array[ItemPickup] = []
	for at: Vector3 in [Vector3(-1.4, 0.03, -0.9), Vector3(0.5, 0.03, -1.5)]:
		var plank := ItemPickup.create(&"plank")
		plank.position = at
		plank.rotation.y = rng.randf() * TAU
		barn.add_child(plank)
		pickups.append(plank)
	var content := {&"pickups": pickups}
	if rng.randf() < 0.5:
		var bag := MoneyBag.create(10)
		bag.position = Vector3(1.9, 0.0, -1.5)
		barn.add_child(bag)
		content[&"bag"] = bag
	return content


static func _wreck(parent: Node3D, frame: Transform3D) -> Dictionary:
	var wreck := Node3D.new()
	wreck.transform = frame
	parent.add_child(wreck)
	var cart := Blockout.box(wreck, Vector3(2.6, 0.9, 1.6), Vector3(0.0, 0.65, 0.0), DARK_WOOD)
	cart.rotation_degrees = Vector3(0.0, 12.0, 24.0)
	Blockout.cylinder(wreck, 0.5, 0.12, Vector3(1.9, 0.06, 0.9), IRON)
	Blockout.box(wreck, Vector3(0.7, 0.7, 0.7), Vector3(-1.9, 0.35, 0.5), WOOD)
	var coal := ItemPickup.create(&"coal")
	coal.position = Vector3(-0.4, 0.02, 1.6)
	wreck.add_child(coal)
	var pickups: Array[ItemPickup] = [coal]
	return {&"pickups": pickups}


static func _tower(parent: Node3D, frame: Transform3D) -> void:
	var tower := Node3D.new()
	tower.transform = frame
	parent.add_child(tower)
	for x: float in [-1.3, 1.3]:
		for z: float in [-1.3, 1.3]:
			Blockout.box(tower, Vector3(0.22, 5.0, 0.22), Vector3(x, 2.5, z), DARK_WOOD)
	Blockout.cylinder(tower, 2.0, 2.4, Vector3(0.0, 6.2, 0.0), WOOD, false, 0.0, -1.0, 12)
	Blockout.cylinder(tower, 2.2, 0.9, Vector3(0.0, 7.85, 0.0), DARK_WOOD, false, 0.0, 0.0, 12)


static func _add_box_collider(body: CollisionObject3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, size.y / 2.0, 0.0)
	body.add_child(collision)


static func _mesh(kind: StringName) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var mesh: Mesh
	match kind:
		&"rock":
			var box := BoxMesh.new()
			box.size = Vector3(1.0, 0.7, 0.8)
			mesh = box
		&"shrub":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.38
			cone.height = 0.5
			cone.radial_segments = 5
			cone.rings = 1
			mesh = cone
		&"cactus":
			mesh = Blockout.merged_boxes([
				[Vector3(0.32, 2.0, 0.32), Vector3(0.0, 1.0, 0.0)],
				[Vector3(0.5, 0.2, 0.2), Vector3(0.4, 1.0, 0.0)],
				[Vector3(0.2, 0.7, 0.2), Vector3(0.55, 1.35, 0.0)],
				[Vector3(0.45, 0.2, 0.2), Vector3(-0.38, 0.7, 0.0)],
				[Vector3(0.2, 0.5, 0.2), Vector3(-0.5, 0.95, 0.0)],
			])
		&"pole":
			mesh = Blockout.merged_boxes([
				[Vector3(0.18, 6.0, 0.18), Vector3(0.0, 3.0, 0.0)],
				[Vector3(0.12, 0.12, 1.6), Vector3(0.0, 5.5, 0.0)],
			])
	_meshes[kind] = mesh
	return mesh
