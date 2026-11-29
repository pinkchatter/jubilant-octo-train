class_name Railcar
extends Node3D
## The party's steam railcar. For now it stands still: the firebox takes fuel
## and the gauge shows the tank. Driving comes with the track.

const DARK_WOOD := Color(0.22, 0.16, 0.12)
const ROOF_RED := Color(0.3, 0.14, 0.12)
const IRON := Color(0.12, 0.12, 0.14)
const EMBER := Color(1.0, 0.45, 0.15)
## The cab sits at this X; the firebox and gauge are on its -Z side.
const CAB_X := -1.7
const CAB_SIDE_Z := -1.0
const GAUGE_WIDTH := 0.86

## The lobby shows a plain model without the firebox.
var interactive := true
var firebox: Interactable

var _gauge_text: Label3D
var _gauge_fill: Node3D


func _ready() -> void:
	_build_model()
	if not interactive:
		return
	_build_firebox()
	if Game.run != null:
		Game.run.fuel_changed.connect(_refresh_gauge)
		_refresh_gauge(Game.run.fuel)


func gauge_text() -> String:
	return _gauge_text.text if _gauge_text != null else ""


func _build_model() -> void:
	Blockout.box(self, Vector3(5.2, 0.3, 2.2), Vector3(0.0, 0.8, 0.0), DARK_WOOD)
	Blockout.box(self, Vector3(1.6, 1.9, 2.0), Vector3(CAB_X, 1.9, 0.0), ROOF_RED)
	Blockout.box(self, Vector3(2.0, 0.12, 2.3), Vector3(CAB_X, 2.9, 0.0), IRON, false)
	var boiler := Blockout.cylinder(self, 0.6, 2.2, Vector3(0.7, 1.55, 0.0), IRON)
	boiler.rotation_degrees.z = 90.0
	Blockout.cylinder(self, 0.2, 1.0, Vector3(1.4, 2.5, 0.0), IRON)
	for x: float in [-1.8, 1.8]:
		for side: float in [-1.0, 1.0]:
			var wheel := Blockout.cylinder(self, 0.42, 0.12, Vector3(x, 0.45, side * 0.78), IRON)
			wheel.rotation_degrees.x = 90.0


func _build_firebox() -> void:
	Blockout.box(self, Vector3(1.0, 0.9, 0.06), Vector3(CAB_X, 1.55, CAB_SIDE_Z - 0.03), IRON, false)
	firebox = Blockout.interactable_box(self, Vector3(0.8, 0.7, 0.14),
		Vector3(CAB_X, 1.55, CAB_SIDE_Z - 0.09), EMBER, "Firebox", 0.5)
	firebox.prompt_source = _firebox_prompt
	firebox.interacted.connect(_on_firebox_used)

	Blockout.box(self, Vector3(GAUGE_WIDTH + 0.08, 0.2, 0.04),
		Vector3(CAB_X, 2.3, CAB_SIDE_Z - 0.02), IRON, false)
	_gauge_fill = Blockout.box(self, Vector3(GAUGE_WIDTH, 0.12, 0.04),
		Vector3(CAB_X, 2.3, CAB_SIDE_Z - 0.04), Color(0.95, 0.75, 0.2), false, 1.2)
	_gauge_text = Blockout.label(self, "", Vector3(CAB_X, 2.58, CAB_SIDE_Z - 0.05), 44,
		Color(1.0, 0.9, 0.72))
	_gauge_text.rotation_degrees.y = 180.0


func _refresh_gauge(fuel: float) -> void:
	_gauge_text.text = "FUEL %d%%" % roundi(fuel * 100.0)
	_gauge_fill.scale.x = maxf(fuel, 0.001)
	# Seen from the platform side the bar fills from the left, which is +X here.
	_gauge_fill.position.x = CAB_X + GAUGE_WIDTH * (1.0 - fuel) / 2.0


func _firebox_prompt(player: Player) -> String:
	var run := Game.run
	if run == null:
		return "Firebox"
	if run.fuel >= 1.0:
		return "Firebox - the tank is full"
	if player.state != null:
		var slot := player.state.inventory.find_kind(ItemDef.Kind.FUEL)
		if slot >= 0:
			var def := ItemDb.get_def(player.state.inventory.id_at(slot))
			return "Load %s (+%d%% fuel)" % [def.title.to_lower(), roundi(def.fuel_value * 100.0)]
	return "Firebox - needs coal from the store"


func _on_firebox_used(player: Player) -> void:
	var run := Game.run
	if run == null:
		return
	match run.request_load_fuel(player.player_id):
		RunState.Result.OK:
			Game.notify("Fuel %d%%" % roundi(run.fuel * 100.0))
		RunState.Result.TANK_FULL:
			Game.notify("The tank is full")
		_:
			Game.notify("You have no coal - buy some at the store")
