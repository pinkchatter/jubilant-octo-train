class_name MoneyBag
extends Interactable
## A sack of money. Picking it up pays its amount into the player's wallet.

const SACK := Color(0.62, 0.5, 0.3)

var amount := 50


static func create(dollars: int) -> MoneyBag:
	var bag := MoneyBag.new()
	bag.amount = dollars
	return bag


func _ready() -> void:
	collision_layer = ItemPickup.ITEMS_LAYER
	collision_mask = 0
	add_to_group(&"money_bags")

	Blockout.cylinder(self, 0.2, 0.3, Vector3(0.0, 0.15, 0.0), SACK, false, 0.0, 0.12, 10)
	Blockout.cylinder(self, 0.06, 0.1, Vector3(0.0, 0.35, 0.0), SACK.darkened(0.25), false, 0.0, 0.1, 8)
	var tag := Blockout.label(self, "$%d" % amount, Vector3(0.0, 0.62, 0.0), 44, Color(1.0, 0.85, 0.35))
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED

	var shape := BoxShape3D.new()
	shape.size = Vector3(0.5, 0.5, 0.5)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 0.25, 0.0)
	add_child(collision)


func get_prompt(_player: Player) -> String:
	return "Pick up money bag ($%d)" % amount


func interact(player: Player) -> void:
	if Game.run == null:
		return
	if Game.run.request_collect_money(player.player_id, amount) != RunState.Result.OK:
		return
	Game.notify("+$%d" % amount)
	interacted.emit(player)
	queue_free()
