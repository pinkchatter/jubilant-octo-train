class_name TrackPiece
extends RefCounted
## One piece of track: a straight or a curve of constant radius.

enum Feature { NONE, STATION, RUBBLE, BARN, WRECK, CACHE, TOWER }

## Pose where the piece begins: origin on the centre line at ground level,
## +X along the track, +Z to the right.
var start := Transform3D.IDENTITY
## Distance along the whole track at which the piece begins.
var offset := 0.0
var length := 200.0
## Change of heading over the piece, in radians. Positive turns left.
var turn := 0.0
var feature := Feature.NONE
## Where the feature sits: metres from the start of the piece, and metres to
## the right of the centre line (negative is left).
var feature_along := 0.0
var feature_side := 0.0
var station_number := 0
## Seeds the scenery and loot of the piece.
var content_seed := 0


## Pose on the centre line `along` metres into the piece.
func transform_at(along: float) -> Transform3D:
	if turn == 0.0:
		return start * Transform3D(Basis.IDENTITY, Vector3(along, 0.0, 0.0))
	var bend := turn / length
	var angle := bend * along
	return start * Transform3D(Basis(Vector3.UP, angle),
		Vector3(sin(angle) / bend, 0.0, (cos(angle) - 1.0) / bend))


## Metres into the piece of the point on it closest to `point`.
func closest_along(point: Vector3) -> float:
	var local := start.affine_inverse() * point
	if turn == 0.0:
		return clampf(local.x, 0.0, length)
	var radius := length / absf(turn)
	var side := signf(turn)
	# The centre of the curve lies to the left for a left turn.
	var angle := atan2(local.x, (local.z + side * radius) * side)
	return clampf(angle * radius, 0.0, length)


## Distance along the whole track at which the feature sits.
func feature_distance() -> float:
	return offset + feature_along
