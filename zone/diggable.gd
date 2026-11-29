class_name Diggable
extends Interactable
## Something that takes a few digs with a shovel: rubble on the track, a
## buried cache.

signal finished(player: Player)

## Prompt while a digging tool is held, e.g. "Clear rubble".
var action := "Dig"
## Prompt while no digging tool is held.
var tool_hint := "Hold the stone shovel to dig"
var digs_left := 3
## Shrinks as the digging goes on.
var visual: Node3D

var _digs_total := 1


func _ready() -> void:
	_digs_total = maxi(digs_left, 1)


func get_prompt(player: Player) -> String:
	if not _can_dig(player):
		return tool_hint
	return "%s - %d %s left" % [action, digs_left, "dig" if digs_left == 1 else "digs"]


func interact(player: Player) -> void:
	if not _can_dig(player):
		Game.notify("You need the stone shovel in your hand")
		return
	digs_left -= 1
	interacted.emit(player)
	if digs_left > 0:
		if visual != null:
			visual.scale = Vector3.ONE * lerpf(0.5, 1.0, float(digs_left) / _digs_total)
		return
	finished.emit(player)
	queue_free()


func _can_dig(player: Player) -> bool:
	var def := ItemDb.get_def(player.held_item())
	return def != null and def.digs
