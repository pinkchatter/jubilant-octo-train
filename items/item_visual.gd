class_name ItemVisual
extends RefCounted
## Builds the greybox model of an item from its definition.


## The model stands on its base at the returned node's origin. No collision.
static func build(id: StringName) -> Node3D:
	var root := Node3D.new()
	var def := ItemDb.get_def(id)
	if def == null:
		return root
	for part: Array in def.parts:
		var emission: float = part[3] if part.size() > 3 else 0.0
		Blockout.box(root, part[0], part[1], part[2], false, emission)
	return root


static func bounds(id: StringName) -> AABB:
	var def := ItemDb.get_def(id)
	if def == null or def.parts.is_empty():
		return AABB(Vector3(-0.15, 0.0, -0.15), Vector3(0.3, 0.3, 0.3))
	var box := _part_box(def.parts[0])
	for part: Array in def.parts:
		box = box.merge(_part_box(part))
	return box


static func _part_box(part: Array) -> AABB:
	var size: Vector3 = part[0]
	var offset: Vector3 = part[1]
	return AABB(offset - size / 2.0, size)
