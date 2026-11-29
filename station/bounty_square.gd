class_name BountySquare
extends Node3D
## The marked square in front of a station's bounty office. A body laid on it
## is bought: the body goes and a bag with its bounty drops out.

signal paid(amount: int)

const SIZE := 2.6
const YELLOW := Color(0.95, 0.8, 0.2)
const WALL := Color(0.34, 0.3, 0.27)
const DARK_WOOD := Color(0.22, 0.16, 0.12)
const ROOF_RED := Color(0.3, 0.14, 0.12)
const BAG_DROP_HEIGHT := 1.2
const BAG_DROP_TIME := 0.35


func _ready() -> void:
	add_to_group(&"bounty_squares")
	var half := SIZE / 2.0
	Blockout.box(self, Vector3(SIZE, 0.03, SIZE), Vector3(0.0, 0.015, 0.0), YELLOW.darkened(0.45), false)
	for side: float in [-1.0, 1.0]:
		Blockout.box(self, Vector3(SIZE, 0.04, 0.14), Vector3(0.0, 0.02, side * (half - 0.07)),
			YELLOW, false, 0.4)
		Blockout.box(self, Vector3(0.14, 0.04, SIZE), Vector3(side * (half - 0.07), 0.02, 0.0),
			YELLOW, false, 0.4)

	# The office: a booth behind the square with a hatch the money comes out of.
	var booth_z := -(half + 0.9)
	Blockout.box(self, Vector3(SIZE, 2.5, 1.4), Vector3(0.0, 1.25, booth_z), WALL)
	Blockout.box(self, Vector3(SIZE + 0.5, 0.16, 2.0), Vector3(0.0, 2.58, booth_z + 0.1), ROOF_RED.darkened(0.3))
	Blockout.box(self, Vector3(1.2, 0.7, 0.06), Vector3(0.0, 1.35, booth_z + 0.71), Color(0.05, 0.05, 0.06), false)
	Blockout.box(self, Vector3(1.4, 0.08, 0.3), Vector3(0.0, 0.96, booth_z + 0.8), DARK_WOOD, false)
	Blockout.label(self, "BOUNTY OFFICE", Vector3(0.0, 2.12, booth_z + 0.72), 60, Color(1.0, 0.85, 0.6))
	Blockout.label(self, "Lay bodies on the yellow square", Vector3(0.0, 0.6, booth_z + 0.72), 24,
		Color(1.0, 0.9, 0.72))


func contains(point: Vector3) -> bool:
	var local := to_local(point)
	return absf(local.x) <= SIZE / 2.0 and absf(local.z) <= SIZE / 2.0 and absf(local.y) < 1.0


## Buys the body if it lies on the square.
func offer(body: Body) -> bool:
	if body.value <= 0 or not contains(body.global_position):
		return false
	var bag := MoneyBag.create(body.value)
	get_parent().add_child(bag)
	bag.global_position = global_position + Vector3(0.0, BAG_DROP_HEIGHT, 0.0)
	bag.create_tween().tween_property(bag, "global_position:y", global_position.y, BAG_DROP_TIME)
	Game.notify("Bounty paid: $%d for the %s" % [body.value, body.title.to_lower()])
	paid.emit(body.value)
	body.queue_free()
	return true
