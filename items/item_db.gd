class_name ItemDb
extends RefCounted
## Every item in the game, defined in one place.

const WOOD := Color(0.45, 0.32, 0.2)
const STONE := Color(0.5, 0.5, 0.52)
const STEEL := Color(0.72, 0.74, 0.78)
const GUNMETAL := Color(0.2, 0.2, 0.23)
const COAL := Color(0.07, 0.07, 0.08)
const CLOTH := Color(0.92, 0.9, 0.85)
const RED := Color(0.75, 0.12, 0.1)
const ROPE := Color(0.7, 0.58, 0.36)
const BRASS := Color(0.8, 0.65, 0.25)
const FLAME := Color(1.0, 0.6, 0.15)

static var _defs := {}
static var _order: Array[StringName] = []


static func get_def(id: StringName) -> ItemDef:
	_ensure()
	return _defs.get(id)


static func has(id: StringName) -> bool:
	_ensure()
	return _defs.has(id)


static func title(id: StringName) -> String:
	var def := get_def(id)
	return def.title if def != null else ""


## What the store at the given station sells, in shelf order.
static func stock_for_station(station: int) -> Array[ItemDef]:
	_ensure()
	var stock: Array[ItemDef] = []
	for id in _order:
		var def: ItemDef = _defs[id]
		if def.price > 0 and def.min_station <= station:
			stock.append(def)
	return stock


static func _ensure() -> void:
	if not _defs.is_empty():
		return
	_add(&"stone_shovel", "Stone shovel", ItemDef.Kind.TOOL, 0, {damage = 15.0, digs = true, reach = 2.2}, [
		[Vector3(0.05, 1.0, 0.05), Vector3(0.0, 0.5, 0.0), WOOD],
		[Vector3(0.24, 0.3, 0.05), Vector3(0.0, 1.13, 0.0), STONE],
	])
	_add(&"coal", "Coal", ItemDef.Kind.FUEL, 15, {max_stack = 4, fuel_value = 0.25}, [
		[Vector3(0.2, 0.16, 0.2), Vector3(-0.06, 0.08, 0.02), COAL],
		[Vector3(0.16, 0.14, 0.16), Vector3(0.11, 0.07, -0.05), COAL.lightened(0.08)],
		[Vector3(0.14, 0.12, 0.14), Vector3(0.02, 0.22, 0.0), COAL.lightened(0.04)],
	])
	_add(&"plank", "Plank", ItemDef.Kind.FUEL, 0, {max_stack = 4, fuel_value = 0.1}, [
		[Vector3(0.18, 1.3, 0.04), Vector3(0.0, 0.65, 0.0), WOOD.lightened(0.15)],
	])
	_add(&"bandage", "Bandage", ItemDef.Kind.CONSUMABLE, 10, {max_stack = 4, heal = 40.0}, [
		[Vector3(0.22, 0.16, 0.16), Vector3(0.0, 0.08, 0.0), CLOTH],
		[Vector3(0.12, 0.04, 0.01), Vector3(0.0, 0.08, 0.082), RED],
		[Vector3(0.04, 0.12, 0.01), Vector3(0.0, 0.08, 0.082), RED],
	])
	_add(&"torch", "Torch", ItemDef.Kind.TOOL, 10, {damage = 10.0, reach = 2.0, burn = 3.0, lights = true}, [
		[Vector3(0.05, 0.55, 0.05), Vector3(0.0, 0.275, 0.0), WOOD],
		[Vector3(0.11, 0.16, 0.11), Vector3(0.0, 0.62, 0.0), FLAME, 2.5],
	])
	_add(&"rope", "Rope", ItemDef.Kind.TOOL, 10, {ties = true}, [
		[Vector3(0.34, 0.1, 0.34), Vector3(0.0, 0.05, 0.0), ROPE],
		[Vector3(0.26, 0.1, 0.26), Vector3(0.0, 0.15, 0.0), ROPE.darkened(0.12)],
		[Vector3(0.18, 0.08, 0.18), Vector3(0.0, 0.24, 0.0), ROPE],
	])
	_add(&"hatchet", "Hatchet", ItemDef.Kind.WEAPON, 25,
		{damage = 30.0, reach = 2.0, use_interval = 0.45}, [
		[Vector3(0.045, 0.6, 0.045), Vector3(0.0, 0.3, 0.0), WOOD],
		[Vector3(0.2, 0.14, 0.04), Vector3(0.08, 0.52, 0.0), STEEL],
	])
	_add(&"sword", "Sword", ItemDef.Kind.WEAPON, 60,
		{damage = 45.0, reach = 2.5, arc = 55.0, sweeps = true, use_interval = 0.7}, [
		[Vector3(0.04, 0.18, 0.04), Vector3(0.0, 0.09, 0.0), GUNMETAL],
		[Vector3(0.2, 0.035, 0.05), Vector3(0.0, 0.19, 0.0), BRASS],
		[Vector3(0.06, 0.75, 0.02), Vector3(0.0, 0.58, 0.0), STEEL],
	])
	_add(&"revolver", "Revolver", ItemDef.Kind.WEAPON, 90,
		{damage = 50.0, min_station = 2, ranged = true, use_interval = 0.45}, [
		[Vector3(0.06, 0.16, 0.05), Vector3(-0.07, 0.08, 0.0), WOOD],
		[Vector3(0.08, 0.08, 0.07), Vector3(-0.02, 0.19, 0.0), STEEL],
		[Vector3(0.26, 0.05, 0.05), Vector3(0.07, 0.2, 0.0), GUNMETAL],
	])
	_add(&"ammo", "Ammo", ItemDef.Kind.AMMO, 15, {bundle = 12, max_stack = 48, min_station = 2}, [
		[Vector3(0.14, 0.08, 0.1), Vector3(0.0, 0.04, 0.0), BRASS],
	])
	_add(&"medkit", "Medkit", ItemDef.Kind.CONSUMABLE, 35,
		{max_stack = 2, heal = 100.0, min_station = 3}, [
		[Vector3(0.3, 0.2, 0.2), Vector3(0.0, 0.1, 0.0), RED],
		[Vector3(0.14, 0.05, 0.01), Vector3(0.0, 0.1, 0.102), CLOTH],
		[Vector3(0.05, 0.14, 0.01), Vector3(0.0, 0.1, 0.102), CLOTH],
	])
	_add(&"dynamite", "Dynamite", ItemDef.Kind.WEAPON, 40,
		{max_stack = 4, damage = 120.0, min_station = 4}, [
		[Vector3(0.05, 0.28, 0.05), Vector3(-0.055, 0.14, 0.0), RED],
		[Vector3(0.05, 0.28, 0.05), Vector3(0.0, 0.14, 0.0), RED.darkened(0.15)],
		[Vector3(0.05, 0.28, 0.05), Vector3(0.055, 0.14, 0.0), RED],
		[Vector3(0.012, 0.08, 0.012), Vector3(0.0, 0.32, 0.0), GUNMETAL],
	])
	_add(&"rifle", "Rifle", ItemDef.Kind.WEAPON, 180, {damage = 100.0, min_station = 4}, [
		[Vector3(0.08, 0.3, 0.05), Vector3(0.0, 0.15, 0.0), WOOD],
		[Vector3(0.04, 0.8, 0.04), Vector3(0.0, 0.7, 0.0), GUNMETAL],
	])


static func _add(id: StringName, item_title: String, kind: ItemDef.Kind, price: int,
		extras: Dictionary, parts: Array) -> void:
	var def := ItemDef.new()
	def.id = id
	def.title = item_title
	def.kind = kind
	def.price = price
	def.parts = parts
	for key: String in extras:
		def.set(key, extras[key])
	_defs[id] = def
	_order.append(id)
