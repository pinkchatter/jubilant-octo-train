class_name RailTrack
extends RefCounted
## Greybox railway pieces.

const GAUGE := 1.5
const SLEEPER_SPACING := 0.8
const BALLAST := Color(0.27, 0.25, 0.24)
const IRON := Color(0.12, 0.12, 0.14)
const SLEEPER := Color(0.22, 0.16, 0.12)


## Straight track along X, centred on `center`. Visual only.
static func straight(parent: Node3D, center: Vector3, length: float) -> Node3D:
	var root := Node3D.new()
	root.position = center
	parent.add_child(root)
	Blockout.box(root, Vector3(length, 0.06, 3.4), Vector3(0.0, 0.03, 0.0), BALLAST, false)
	for side: float in [-1.0, 1.0]:
		Blockout.box(root, Vector3(length, 0.12, 0.1), Vector3(0.0, 0.2, side * GAUGE / 2.0),
			IRON, false)

	var sleeper := BoxMesh.new()
	sleeper.size = Vector3(0.25, 0.1, 2.4)
	var sleepers := MultiMesh.new()
	sleepers.transform_format = MultiMesh.TRANSFORM_3D
	sleepers.mesh = sleeper
	sleepers.instance_count = int(length / SLEEPER_SPACING)
	for i in sleepers.instance_count:
		var x := (i - sleepers.instance_count / 2.0) * SLEEPER_SPACING
		sleepers.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x, 0.1, 0.0)))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = sleepers
	instance.material_override = Blockout.material(SLEEPER)
	root.add_child(instance)
	return root
