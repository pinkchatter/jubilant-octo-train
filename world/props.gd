class_name Props
extends RefCounted
## Small set pieces shared by the levels.

const IRON := Color(0.12, 0.12, 0.14)
const DARK_WOOD := Color(0.22, 0.16, 0.12)
const LAMP_GLOW := Color(1.0, 0.78, 0.4)
const SIGN_TEXT := Color(1.0, 0.9, 0.72)


static func lamp(parent: Node3D, at: Vector3) -> void:
	Blockout.box(parent, Vector3(0.16, 3.6, 0.16), at + Vector3(0.0, 1.8, 0.0), IRON)
	Blockout.box(parent, Vector3(0.45, 0.45, 0.45), at + Vector3(0.0, 3.8, 0.0), LAMP_GLOW, false, 2.5)
	Blockout.box(parent, Vector3(0.7, 0.08, 0.7), at + Vector3(0.0, 4.07, 0.0), IRON, false)
	var light := OmniLight3D.new()
	light.position = at + Vector3(0.0, 3.7, 0.0)
	light.omni_range = 11.0
	light.light_energy = 1.8
	light.light_color = Color(1.0, 0.75, 0.45)
	parent.add_child(light)


## A fence with a tall invisible wall on top, so nobody jumps out of the level.
static func fence(parent: Node3D, center: Vector3, length: float, along_z: bool) -> void:
	var root := Node3D.new()
	root.position = center
	if along_z:
		root.rotation_degrees.y = 90.0
	parent.add_child(root)
	for height: float in [0.55, 1.05]:
		Blockout.box(root, Vector3(length, 0.1, 0.08), Vector3(0.0, height, 0.0), DARK_WOOD, false)
	var posts := int(length / 2.8) + 1
	for i in posts:
		var x := -length / 2.0 + i * (length / (posts - 1))
		Blockout.box(root, Vector3(0.16, 1.3, 0.16), Vector3(x, 0.65, 0.0), DARK_WOOD, false)
	Blockout.collider(root, Vector3(length + 1.0, 16.0, 0.6), Vector3(0.0, 8.0, 0.0))


## A board on two posts with text readable from its +Z side. `clearance` is the
## height of the board's lower edge.
static func sign_board(parent: Node3D, at: Vector3, yaw_degrees: float, size: Vector2,
		text: String, font_size: int, clearance := 0.75) -> Node3D:
	var root := Node3D.new()
	root.position = at
	root.rotation_degrees.y = yaw_degrees
	parent.add_child(root)
	var middle := clearance + size.y / 2.0
	var post_height := clearance + size.y + 0.05
	for side: float in [-1.0, 1.0]:
		Blockout.box(root, Vector3(0.14, post_height, 0.14),
			Vector3(side * size.x / 2.0, post_height / 2.0, 0.0), DARK_WOOD)
	Blockout.box(root, Vector3(size.x, size.y, 0.1), Vector3(0.0, middle, 0.0), DARK_WOOD.darkened(0.2))
	Blockout.label(root, text, Vector3(0.0, middle, 0.06), font_size, SIGN_TEXT)
	return root
