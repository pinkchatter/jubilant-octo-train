class_name TrackLayout
extends RefCounted
## Lays out one leg of a run: a station, a zone of random pieces and the next
## station. The same seed always gives the same track.

const PIECE_LENGTH := 200.0
const ZONE_PIECES := 14
## Change of heading over one curved piece.
const TURN := PI * 24.0 / 180.0
## The track never points further than this from its starting direction, so
## it can never loop back onto itself.
const MAX_HEADING := PI * 48.0 / 180.0
## How far into its piece a station's stopping point lies.
const STATION_STOP := 100.0
## What the zone holds between its first and last piece, which stay empty.
const ZONE_FEATURES := [
	TrackPiece.Feature.RUBBLE, TrackPiece.Feature.RUBBLE,
	TrackPiece.Feature.BARN, TrackPiece.Feature.BARN,
	TrackPiece.Feature.WRECK,
	TrackPiece.Feature.CACHE, TrackPiece.Feature.CACHE, TrackPiece.Feature.CACHE,
	TrackPiece.Feature.TOWER,
	TrackPiece.Feature.NONE, TrackPiece.Feature.NONE, TrackPiece.Feature.NONE,
]


static func generate(run_seed: int, from_station: int, origin := Transform3D.IDENTITY) -> TrackPath:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d" % [run_seed, from_station])
	var path := TrackPath.new(origin)
	_add_station(path, from_station, rng)
	var features := _shuffled_features(rng)
	var heading := 0.0
	for i in ZONE_PIECES:
		var turn := _pick_turn(rng, heading)
		heading += turn
		var piece := path.add_piece(PIECE_LENGTH, turn)
		piece.content_seed = rng.randi()
		piece.feature = features[i]
		piece.feature_along = rng.randf_range(70.0, 130.0)
		# Always drawn, so every feature uses the random stream alike.
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var spread := rng.randf()
		piece.feature_side = side * _feature_reach(piece.feature, spread)
	_add_station(path, from_station + 1, rng)
	return path


static func _add_station(path: TrackPath, number: int, rng: RandomNumberGenerator) -> void:
	var piece := path.add_piece(PIECE_LENGTH)
	piece.feature = TrackPiece.Feature.STATION
	piece.feature_along = STATION_STOP
	piece.station_number = number
	piece.content_seed = rng.randi()


static func _pick_turn(rng: RandomNumberGenerator, heading: float) -> float:
	var roll := rng.randf()
	var turn := 0.0
	if roll < 0.3:
		turn = TURN
	elif roll < 0.6:
		turn = -TURN
	if absf(heading + turn) > MAX_HEADING + 0.001:
		return 0.0
	return turn


static func _shuffled_features(rng: RandomNumberGenerator) -> Array:
	var middle := ZONE_FEATURES.duplicate()
	for i in range(middle.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: int = middle[i]
		middle[i] = middle[j]
		middle[j] = held
	return [TrackPiece.Feature.NONE] + middle + [TrackPiece.Feature.NONE]


## Metres from the centre line at which a feature stands.
static func _feature_reach(feature: TrackPiece.Feature, spread: float) -> float:
	match feature:
		TrackPiece.Feature.BARN:
			return 13.0
		TrackPiece.Feature.WRECK:
			return 8.5
		TrackPiece.Feature.CACHE:
			return lerpf(9.0, 22.0, spread)
		TrackPiece.Feature.TOWER:
			return 11.0
	return 0.0
