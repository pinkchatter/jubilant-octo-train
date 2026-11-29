class_name Blockout
extends RefCounted
## Helpers for building greybox level geometry from code.

static var _materials := {}


## Shared flat-colour material; `emission` > 0 makes it glow.
static func material(color: Color, emission := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(), emission]
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.95
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_materials[key] = mat
	return mat


## A box centred on `at`. Solid boxes are StaticBody3D nodes with collision.
static func box(parent: Node3D, size: Vector3, at: Vector3, color: Color,
		solid := true, emission := 0.0) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := _mesh_instance(mesh, color, emission)
	if not solid:
		visual.position = at
		parent.add_child(visual)
		return visual
	var body := StaticBody3D.new()
	_fill_box_body(body, visual, size)
	body.position = at
	parent.add_child(body)
	return body


## A solid box the player can look at and use.
static func interactable_box(parent: Node3D, size: Vector3, at: Vector3, color: Color,
		prompt: String, emission := 0.0) -> Interactable:
	var mesh := BoxMesh.new()
	mesh.size = size
	var body := Interactable.new()
	body.prompt = prompt
	_fill_box_body(body, _mesh_instance(mesh, color, emission), size)
	body.position = at
	parent.add_child(body)
	return body


## Invisible collision box, used for level bounds.
static func collider(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = at
	parent.add_child(body)
	return body


## Upright cylinder (or cone when `top_radius` is 0) centred on `at`.
static func cylinder(parent: Node3D, radius: float, height: float, at: Vector3, color: Color,
		solid := false, emission := 0.0, top_radius := -1.0, sides := 16) -> Node3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	var visual := _mesh_instance(mesh, color, emission)
	if not solid:
		visual.position = at
		parent.add_child(visual)
		return visual
	var body := StaticBody3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(visual)
	body.add_child(collision)
	body.position = at
	parent.add_child(body)
	return body


## Gable roof: a triangular prism with its ridge along local Z.
static func prism(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.size = size
	var visual := _mesh_instance(mesh, color, 0.0)
	visual.position = at
	parent.add_child(visual)
	return visual


## Unshaded world-space text, readable from the +Z side.
static func label(parent: Node3D, text: String, at: Vector3, font_size := 48,
		color := Color.WHITE) -> Label3D:
	var node := Label3D.new()
	node.text = text
	node.font_size = font_size
	node.outline_size = maxi(font_size / 6, 4)
	node.modulate = color
	node.position = at
	parent.add_child(node)
	return node


## Steps rising toward local -Z from `at` (front edge of the first step).
## The visible steps are decoration: a single wedge carries the collision so
## the character walks up smoothly instead of bumping into each riser.
static func stairs(parent: Node3D, at: Vector3, width: float, steps: int, rise: float,
		run: float, color: Color) -> Node3D:
	var root := Node3D.new()
	root.position = at
	parent.add_child(root)
	for i in steps:
		var height := (i + 1) * rise
		var is_top := i == steps - 1
		# The top step is flush with the landing, so it gets real collision.
		box(root, Vector3(width, height, run), Vector3(0.0, height / 2.0, -(i + 0.5) * run),
			color.darkened(0.08 * (i % 2)), is_top)
	var half := width / 2.0
	var top := steps * rise
	var back := -(steps - 1) * run
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(-half, 0.0, run), Vector3(half, 0.0, run),
		Vector3(-half, 0.0, back), Vector3(half, 0.0, back),
		Vector3(-half, top, back), Vector3(half, top, back),
	])
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.add_child(collision)
	root.add_child(body)
	return root


## One mesh out of several boxes, each given as [size, centre].
static func merged_boxes(parts: Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in parts:
		var box := BoxMesh.new()
		box.size = part[0]
		surface.append_from(box, 0, Transform3D(Basis.IDENTITY, part[1]))
	return surface.commit()


## Many copies of one mesh drawn as a single batch. Visual only.
static func multimesh(parent: Node3D, mesh: Mesh, color: Color,
		transforms: Array[Transform3D]) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.material_override = material(color)
	parent.add_child(instance)
	return instance


static func _mesh_instance(mesh: Mesh, color: Color, emission: float) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material(color, emission)
	return visual


static func _fill_box_body(body: StaticBody3D, visual: MeshInstance3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(visual)
	body.add_child(collision)
