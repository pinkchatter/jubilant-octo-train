class_name Body
extends Interactable
## The body of a strong enemy. It can be carried, loaded on the railcar's
## flatbed, tied down with a rope and sold for a bounty at a station.

const ROPE := Color(0.7, 0.58, 0.36)

var kind: StringName
var title := ""
## Bounty paid for it at a station.
var value := 0
## Held to the flatbed by a rope.
var tied := false
## The railcar whose flatbed the body lies on, if any.
var railcar: Railcar
## Seconds it has spent sliding about in curves.
var slip := 0.0

var _collision: CollisionShape3D
var _rope: Node3D


static func create(enemy_kind: StringName) -> Body:
	var def := EnemyDb.get_def(enemy_kind)
	var body := Body.new()
	body.kind = enemy_kind
	body.title = def.title
	body.value = def.body_value
	return body


func _ready() -> void:
	collision_layer = ItemPickup.ITEMS_LAYER
	collision_mask = 0
	add_to_group(&"bodies")

	# The standing model, tipped onto its side and resting on the ground.
	var def := EnemyDb.get_def(kind)
	var box := EnemyDb.bounds(kind)
	var lying := Node3D.new()
	lying.rotation.z = PI / 2.0
	lying.position = Vector3(box.get_center().y, -box.position.x, 0.0) * def.scale
	lying.add_child(EnemyDb.build_model(kind))
	add_child(lying)

	var size := Vector3(box.size.y, box.size.x, box.size.z) * def.scale
	var shape := BoxShape3D.new()
	shape.size = size
	_collision = CollisionShape3D.new()
	_collision.shape = shape
	_collision.position = Vector3(0.0, size.y / 2.0, box.get_center().z * def.scale)
	add_child(_collision)

	# Two straps over the body, shown once it is tied down.
	_rope = Node3D.new()
	_rope.visible = false
	add_child(_rope)
	for z: float in [-0.3, 0.3]:
		var at_z := _collision.position.z + z * size.z
		Blockout.box(_rope, Vector3(size.x + 0.14, 0.05, 0.09), Vector3(0.0, size.y + 0.025, at_z), ROPE, false)
		for side: float in [-1.0, 1.0]:
			Blockout.box(_rope, Vector3(0.05, size.y + 0.05, 0.09),
				Vector3(side * (size.x / 2.0 + 0.045), size.y / 2.0, at_z), ROPE, false)


func get_prompt(player: Player) -> String:
	if player.carried_body != null:
		return "Your hands are full"
	var who := title.to_lower()
	if tied:
		return "Untie and pick up the %s's body" % who
	var text := "Pick up the %s's body - bounty $%d" % [who, value]
	if railcar != null:
		var held := ItemDb.get_def(player.held_item())
		if held != null and held.ties:
			text += "\n[Left mouse] Tie it down with the rope"
		else:
			text += "\nNot tied down: it will slide off in curves"
	return text


func interact(player: Player) -> void:
	player.pick_up_body(self)
	interacted.emit(player)


## Called when a player uses the item in hand on the body. A rope ties it down.
func use_item(player: Player, item_id: StringName) -> bool:
	var def := ItemDb.get_def(item_id)
	if def == null or not def.ties or railcar == null or tied:
		return false
	if not player.state.inventory.remove_at(player.state.inventory.selected):
		return false
	set_tied(true)
	Game.notify("Tied down")
	return true


func set_tied(on: bool) -> void:
	tied = on
	slip = 0.0
	_rope.visible = on


## While carried it cannot be looked at or used.
func set_carried(on: bool) -> void:
	_collision.disabled = on
