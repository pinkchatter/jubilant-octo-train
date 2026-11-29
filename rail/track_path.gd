class_name TrackPath
extends RefCounted
## Centre line of a railway: pieces laid end to end, addressed by the distance
## travelled along them.

var pieces: Array[TrackPiece] = []
var length := 0.0

var _origin := Transform3D.IDENTITY


func _init(origin := Transform3D.IDENTITY) -> void:
	_origin = origin


## Appends a piece that continues from the end of the track.
func add_piece(piece_length: float, turn := 0.0) -> TrackPiece:
	var piece := TrackPiece.new()
	piece.start = end_transform()
	piece.offset = length
	piece.length = piece_length
	piece.turn = turn
	pieces.append(piece)
	length += piece_length
	return piece


func end_transform() -> Transform3D:
	if pieces.is_empty():
		return _origin
	var last: TrackPiece = pieces.back()
	return last.transform_at(last.length)


func piece_at(distance: float) -> TrackPiece:
	for piece in pieces:
		if distance < piece.offset + piece.length:
			return piece
	return pieces.back()


## Pose on the centre line: +X along the track, +Z to the right.
func transform_at(distance: float) -> Transform3D:
	var piece := piece_at(distance)
	return piece.transform_at(clampf(distance, 0.0, length) - piece.offset)


## Distance along the track of the point on it closest to `point`.
func closest_distance(point: Vector3) -> float:
	var best := 0.0
	var best_gap := INF
	for piece in pieces:
		var along := piece.closest_along(point)
		var at := piece.transform_at(along).origin
		var gap := Vector2(point.x - at.x, point.z - at.z).length_squared()
		if gap < best_gap:
			best_gap = gap
			best = piece.offset + along
	return best


## Box around the whole centre line.
func bounds() -> AABB:
	var box := AABB(transform_at(0.0).origin, Vector3.ZERO)
	var distance := 0.0
	while distance < length:
		box = box.expand(transform_at(distance).origin)
		distance += 25.0
	return box.expand(transform_at(length).origin)
