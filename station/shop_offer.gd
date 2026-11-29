class_name ShopOffer
extends Interactable
## One item on display in a store. Looking at it and pressing interact buys it.

const DISPLAY_SCALE := 1.4

var item_id: StringName
## Number of the station whose store this is.
var station := 1


static func create(id: StringName, station_number: int) -> ShopOffer:
	var offer := ShopOffer.new()
	offer.item_id = id
	offer.station = station_number
	return offer


func _ready() -> void:
	var def := ItemDb.get_def(item_id)
	var visual := ItemVisual.build(item_id)
	visual.scale = Vector3.ONE * DISPLAY_SCALE
	add_child(visual)
	Blockout.label(self, "%s\n$%d" % [_title(def), def.price], Vector3(0.0, 1.62, 0.0), 40,
		Color(1.0, 0.9, 0.72))

	var shape := BoxShape3D.new()
	shape.size = Vector3(1.0, 1.4, 0.7)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 0.7, 0.0)
	add_child(collision)


func get_prompt(_player: Player) -> String:
	var def := ItemDb.get_def(item_id)
	return "Buy %s - $%d" % [_title(def), def.price]


func interact(player: Player) -> void:
	if Game.run == null:
		return
	var def := ItemDb.get_def(item_id)
	match Game.run.request_buy(player.player_id, item_id, station):
		RunState.Result.OK:
			Game.notify("Bought %s for $%d" % [_title(def), def.price])
		RunState.Result.NO_MONEY:
			Game.notify("Not enough money - %s costs $%d" % [_title(def), def.price])
		RunState.Result.NO_SPACE:
			Game.notify("No free slot - drop something with G")
		_:
			Game.notify("Not for sale here")
	interacted.emit(player)


func _title(def: ItemDef) -> String:
	return def.title if def.bundle == 1 else "%s x%d" % [def.title, def.bundle]
