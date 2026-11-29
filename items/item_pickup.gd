class_name ItemPickup
extends Interactable
## An item lying in the world that can be picked up.

## Physics layer 3: seen by the interact ray, never in the way of movement.
const ITEMS_LAYER := 4
const TALL := 0.5
const MIN_GRAB_SIZE := 0.35

var item_id: StringName
var count := 1


static func create(id: StringName, amount := 1) -> ItemPickup:
	var pickup := ItemPickup.new()
	pickup.item_id = id
	pickup.count = amount
	return pickup


func _ready() -> void:
	collision_layer = ITEMS_LAYER
	collision_mask = 0
	add_to_group(&"item_pickups")

	var visual := ItemVisual.build(item_id)
	var bounds := ItemVisual.bounds(item_id)
	var size := bounds.size
	var center := bounds.get_center()
	if size.y > TALL:
		# Long items lie flat, centred on the pickup.
		visual.rotation.z = -PI / 2.0
		visual.position = Vector3(-size.y / 2.0, bounds.end.x + 0.01, 0.0)
		size = Vector3(size.y, size.x, size.z)
		center = Vector3(0.0, size.y / 2.0, center.z)
	add_child(visual)

	var shape := BoxShape3D.new()
	shape.size = size.max(Vector3.ONE * MIN_GRAB_SIZE)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = center
	add_child(collision)


func get_prompt(_player: Player) -> String:
	var title := ItemDb.title(item_id)
	return "Pick up %s" % title if count == 1 else "Pick up %s x%d" % [title, count]


func interact(player: Player) -> void:
	if player.state == null:
		return
	var added := player.state.inventory.add(item_id, count)
	if added == 0:
		Game.notify("No free slot - drop something with G")
		return
	count -= added
	interacted.emit(player)
	if count <= 0:
		queue_free()
