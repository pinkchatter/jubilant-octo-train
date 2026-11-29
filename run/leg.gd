extends Node3D
## One leg of a run: the station the party starts from, a zone of track and
## the next station, all laid out from the run's seed.

const PLAYER_SCENE := preload("res://player/player.tscn")

const ZONE_NAME := "Zone 1 - Dry Flats"
## How far from the track the fog lets anyone wander.
const FOG_WARN := 100.0
const FOG_LIMIT := 150.0
const FOG_THICKENING := 5.0
const FOG_NOTICE_EVERY := 5.0
## Track the railcar may use beyond the first and the last stop.
const OVERRUN := 45.0
## How near a stop, along the track, counts as being at that station.
const STATION_REACH := 60.0

const START_NOTICE := """BEFORE YOU LEAVE

1. Pick up your money bag.
2. Buy coal at the general store.
3. Board the railcar by the steps at
   its back, or jump on.
4. Feed the firebox, pull the throttle.

Left mouse: use item    R: reload
1-4 / wheel: choose item    G: drop"""

const END_NOTICE := """END OF THE LINE

The track beyond this station
is not open yet.

The store here also sells
revolvers and ammo."""

var path: TrackPath
var stations: Array[Station] = []
var railcar: Railcar
var player: Player
## Rubble piles still on the track.
var rubble: Array[Diggable] = []
## Buried caches not yet dug up.
var caches: Array[Diggable] = []
## Items lying about the zone.
var loot: Array[ItemPickup] = []
var environment: Environment
## Enemies alive in the zone.
var enemies: Array[Enemy] = []
## Shown once the party is dead.
var run_over: RunOverScreen

var _stops: Array[float] = []
var _clear_fog := 0.0
var _fog_notice_wait := 0.0
var _location := ""


func _ready() -> void:
	var run := Game.ensure_run()
	# Runs after the players have moved, to keep them near the track.
	process_physics_priority = 10
	# The first station's stopping point is the world origin.
	path = TrackLayout.generate(run.config.run_seed, run.station,
		Transform3D(Basis.IDENTITY, Vector3(-TrackLayout.STATION_STOP, 0.0, 0.0)))
	environment = Atmosphere.dusk(self).environment
	_clear_fog = environment.fog_density
	add_child(Ground.create(path.bounds().grow(FOG_LIMIT + 100.0), DryFlats.SAND))
	RailTrack.build(self, path)
	_build_pieces(run)
	_build_railcar()
	if Game.enemies_enabled:
		_spawn_enemies(run)
	_spawn_player(run)


func _physics_process(delta: float) -> void:
	_fog_notice_wait = maxf(_fog_notice_wait - delta, 0.0)
	for body: Node3D in get_tree().get_nodes_in_group(&"players"):
		_keep_near_track(body)


## How far a body is from the centre line of the track.
func track_gap(body: Node3D) -> float:
	var at := body.global_position
	var centre := path.transform_at(path.closest_distance(at)).origin
	return Vector2(at.x - centre.x, at.z - centre.z).length()


func _build_pieces(run: RunState) -> void:
	for piece in path.pieces:
		var content := DryFlats.build_piece(self, piece)
		if piece.feature == TrackPiece.Feature.STATION:
			var first := stations.is_empty()
			var station := Station.create(piece.station_number,
				run.players.size() if first else 0, START_NOTICE if first else END_NOTICE)
			station.transform = piece.transform_at(piece.feature_along)
			add_child(station)
			stations.append(station)
			_stops.append(piece.feature_distance())
		if content.has(&"rubble"):
			var pile: Diggable = content[&"rubble"]
			pile.set_meta(&"distance", piece.feature_distance())
			pile.finished.connect(_on_rubble_cleared.bind(pile))
			rubble.append(pile)
		if content.has(&"cache"):
			var cache: Diggable = content[&"cache"]
			cache.finished.connect(func(_player: Player) -> void: caches.erase(cache))
			caches.append(cache)
		if content.has(&"pickups"):
			loot.append_array(content[&"pickups"])


func _build_railcar() -> void:
	railcar = Railcar.new()
	add_child(railcar)
	railcar.attach(path, _stops[0], _stops[0] - OVERRUN, _stops[-1] + OVERRUN)
	for i in stations.size():
		railcar.stops.append({distance = _stops[i], name = "Station %d" % stations[i].number})
	for pile in rubble:
		railcar.add_blocker(pile, pile.get_meta(&"distance"), DryFlats.RUBBLE_CLEARANCE,
			"Rubble blocks the track - clear it with the shovel")
	railcar.arrived.connect(_on_railcar_arrived)
	railcar.cargo_lost.connect(_on_cargo_lost)
	RailTrack.buffer_stop(self, path.transform_at(railcar.min_distance + Railcar.REAR - 1.5))
	RailTrack.buffer_stop(self, path.transform_at(railcar.max_distance + Railcar.FRONT + 1.5))


func _spawn_player(run: RunState) -> void:
	var start := stations[0]
	player = PLAYER_SCENE.instantiate() as Player
	player.player_id = Game.LOCAL_PLAYER_ID
	player.state = run.player_state(Game.LOCAL_PLAYER_ID)
	player.position = start.spawn_point()
	player.rotation.y = start.global_rotation.y
	add_child(player)
	player.state.died.connect(_on_player_died)
	Game.notify("Pick up your money bag, then visit the store")


func _on_rubble_cleared(_player: Player, pile: Diggable) -> void:
	rubble.erase(pile)
	railcar.remove_blocker(pile)
	Game.notify("The track is clear")


# --- Enemies ------------------------------------------------------------------

func spawn_enemy(kind: StringName, at: Vector3, facing := 0.0) -> Enemy:
	var enemy := Enemy.create(kind)
	enemy.position = at
	enemy.yaw = facing
	add_child(enemy)
	enemy.died.connect(_on_enemy_died)
	enemies.append(enemy)
	return enemy


func _spawn_enemies(run: RunState) -> void:
	for i in path.pieces.size():
		for spawn in DryFlats.spawn_plan(path.pieces[i], i, run.players.size()):
			spawn_enemy(spawn.kind, spawn.at, spawn.facing)


## Ordinary enemies leave coins; strong ones leave a body worth a bounty.
func _on_enemy_died(enemy: Enemy, killer: Player) -> void:
	enemies.erase(enemy)
	if killer != null and killer.state != null:
		killer.state.kills += 1
	var car := enemy.carrier as Railcar
	if enemy.def.body_value > 0:
		var body := Body.create(enemy.def.id)
		# One that dies on the railcar stays on its flatbed if there is room.
		if car != null and car.load_body(body, enemy.global_position):
			return
		add_child(body)
		body.global_position = Vector3(enemy.global_position.x, 0.0, enemy.global_position.z)
		body.rotation.y = enemy.yaw
	elif enemy.def.coins > 0:
		var coins := CoinDrop.create(enemy.def.coins)
		if car != null:
			car.add_child(coins)
			coins.global_position = enemy.global_position
		else:
			add_child(coins)
			coins.global_position = Vector3(enemy.global_position.x, 0.0, enemy.global_position.z)


func _on_cargo_lost(_body: Body) -> void:
	Game.notify("A body slid off the flatbed - tie bodies down with rope")


func _on_player_died() -> void:
	# Alone, a death ends the run.
	run_over = RunOverScreen.new()
	add_child(run_over)


func _on_railcar_arrived(stop_index: int) -> void:
	var station := stations[stop_index]
	if Game.run.request_arrive(station.number):
		Game.notify("Arrived at Station %d" % station.number)


## The fog closes in away from the track: it thickens, then holds people back.
func _keep_near_track(body: Node3D) -> void:
	var at := body.global_position
	var along := path.closest_distance(at)
	var centre := path.transform_at(along).origin
	var away := Vector2(at.x - centre.x, at.z - centre.z)
	var gap := away.length()
	if gap > FOG_LIMIT:
		away *= FOG_LIMIT / gap
		body.global_position = Vector3(centre.x + away.x, at.y, centre.z + away.y)
		if _fog_notice_wait <= 0.0:
			_fog_notice_wait = FOG_NOTICE_EVERY
			Game.notify("The fog is too thick out here - stay near the track")
	if body == player:
		environment.fog_density = _clear_fog \
			* lerpf(1.0, FOG_THICKENING, smoothstep(FOG_WARN, FOG_LIMIT, gap))
		_show_location(along)


func _show_location(along: float) -> void:
	var location := ZONE_NAME
	for i in stations.size():
		if absf(along - _stops[i]) <= STATION_REACH:
			location = "Station %d" % stations[i].number
	if location != _location:
		_location = location
		player.hud.set_location(location)
