class_name RailTrack
extends RefCounted
## Greybox railway: ballast, sleepers and rails laid along a track path.

const GAUGE := 1.5
const SLEEPER_SPACING := 0.8
const SEGMENT := 4.0
const BALLAST := Color(0.27, 0.25, 0.24)
const IRON := Color(0.12, 0.12, 0.14)
const SLEEPER := Color(0.22, 0.16, 0.12)
const BUFFER_RED := Color(0.7, 0.12, 0.1)


## Lays visual track along the whole path, as one batch of meshes per piece.
static func build(parent: Node3D, path: TrackPath) -> Node3D:
	var root := Node3D.new()
	root.name = "Track"
	parent.add_child(root)
	var sleeper := BoxMesh.new()
	sleeper.size = Vector3(0.25, 0.1, 2.4)
	for piece in path.pieces:
		var segments := ceili(piece.length / SEGMENT)
		var step := piece.length / segments
		var bed := BoxMesh.new()
		bed.size = Vector3(step + 0.06, 0.06, 3.4)
		var rail := BoxMesh.new()
		rail.size = Vector3(step + 0.03, 0.12, 0.1)

		var beds: Array[Transform3D] = []
		var rails: Array[Transform3D] = []
		for i in segments:
			var frame := piece.transform_at((i + 0.5) * step)
			beds.append(frame.translated_local(Vector3(0.0, 0.03, 0.0)))
			for side: float in [-1.0, 1.0]:
				rails.append(frame.translated_local(Vector3(0.0, 0.2, side * GAUGE / 2.0)))
		var sleepers: Array[Transform3D] = []
		for i in int(piece.length / SLEEPER_SPACING):
			sleepers.append(piece.transform_at((i + 0.5) * SLEEPER_SPACING)
				.translated_local(Vector3(0.0, 0.1, 0.0)))

		Blockout.multimesh(root, bed, BALLAST, beds)
		Blockout.multimesh(root, sleeper, SLEEPER, sleepers)
		Blockout.multimesh(root, rail, IRON, rails)
	return root


## Straight track along X, centred on `center`.
static func straight(parent: Node3D, center: Vector3, length: float) -> Node3D:
	var path := TrackPath.new(
		Transform3D(Basis.IDENTITY, center - Vector3(length / 2.0, 0.0, 0.0)))
	path.add_piece(length)
	return build(parent, path)


## The end of the line: a solid barrier across the rails.
static func buffer_stop(parent: Node3D, frame: Transform3D) -> Node3D:
	var root := Node3D.new()
	root.transform = frame
	parent.add_child(root)
	for side: float in [-1.0, 1.0]:
		Blockout.box(root, Vector3(0.22, 1.2, 0.22), Vector3(0.0, 0.6, side * GAUGE / 2.0), SLEEPER)
	Blockout.box(root, Vector3(0.3, 0.3, 2.3), Vector3(0.0, 1.05, 0.0), BUFFER_RED)
	Blockout.box(root, Vector3(0.16, 0.16, 0.16), Vector3(0.0, 1.32, 0.0), BUFFER_RED, false, 2.0)
	return root
