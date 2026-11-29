class_name CoinDrop
extends Node3D
## Coins left by a dead enemy. Whoever walks over them gets the money.

const PICKUP_RANGE := 1.3
const GOLD := Color(0.95, 0.78, 0.25)

var amount := 1


static func create(dollars: int) -> CoinDrop:
	var drop := CoinDrop.new()
	drop.amount = dollars
	return drop


func _ready() -> void:
	add_to_group(&"coin_drops")
	for at: Vector3 in [Vector3(-0.09, 0.03, 0.02), Vector3(0.08, 0.03, -0.06), Vector3(0.0, 0.08, 0.05)]:
		Blockout.box(self, Vector3(0.14, 0.05, 0.14), at, GOLD, false, 0.8)
	var tag := Blockout.label(self, "$%d" % amount, Vector3(0.0, 0.42, 0.0), 32, Color(1.0, 0.85, 0.35))
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED


func _physics_process(_delta: float) -> void:
	if Game.run == null:
		return
	for player: Player in get_tree().get_nodes_in_group(&"players"):
		var to := player.global_position - global_position
		if absf(to.y) > 1.5 or Vector2(to.x, to.z).length() > PICKUP_RANGE:
			continue
		if Game.run.request_collect_money(player.player_id, amount) == RunState.Result.OK:
			Game.notify("+$%d" % amount)
			queue_free()
			return
