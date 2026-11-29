class_name Station
extends Node3D
## A station beside the track: a platform, a general store and signs. Local
## +X runs along the track, the platform lies on the -Z side, and the origin
## is the point on the track where the railcar stops.

const SPAWN_AT := Vector3(0.0, 0.1, -5.0)
const BAG_TABLE_AT := Vector3(2.2, 0.0, -7.5)
const BAG_TABLE_HEIGHT := 0.8
const BAG_SPACING := 0.6
## Store interior: local X from -6 to 6, local Z from -3 (back) to 3 (open front).
const STORE_AT := Vector3(0.0, 0.0, -19.0)
const STORE_SIZE := Vector3(12.0, 3.6, 6.0)
const COUNTER_HEIGHT := 0.9
const COUNTER_Z := -2.3
const OFFER_SPACING := 1.6
## The square where bodies are sold, at the west end of the platform.
const BOUNTY_AT := Vector3(-11.5, 0.0, -5.8)

const COBBLE := Color(0.36, 0.34, 0.33)
const WOOD := Color(0.37, 0.27, 0.19)
const DARK_WOOD := Color(0.22, 0.16, 0.12)
const WALL := Color(0.5, 0.42, 0.34)
const ROOF_RED := Color(0.3, 0.14, 0.12)

var number := 1
## Starter money bags laid out on the platform table.
var starter_bags := 0
var notice := ""
var money_bags: Array[MoneyBag] = []
var bounty: BountySquare
## Store offers by item id.
var offers := {}


static func create(station_number: int, bags: int, notice_text: String) -> Station:
	var station := Station.new()
	station.number = station_number
	station.starter_bags = bags
	station.notice = notice_text
	return station


func _ready() -> void:
	_build_platform()
	_build_store()


## Where a player arriving at the station appears, in world space.
func spawn_point() -> Vector3:
	return to_global(SPAWN_AT)


func _build_platform() -> void:
	# Platform slab and the path to the store, visual only.
	Blockout.box(self, Vector3(26.0, 0.04, 9.0), Vector3(0.0, 0.0, -6.0), COBBLE, false)
	Blockout.box(self, Vector3(5.0, 0.04, 5.6), Vector3(0.0, 0.0, -13.3), COBBLE.darkened(0.12), false)

	if starter_bags > 0:
		var table_width := 0.5 + BAG_SPACING * starter_bags
		Blockout.box(self, Vector3(table_width, BAG_TABLE_HEIGHT, 0.7), BAG_TABLE_AT
			+ Vector3(BAG_SPACING * (starter_bags - 1) / 2.0, BAG_TABLE_HEIGHT / 2.0, 0.0), WOOD)
	for i in starter_bags:
		var bag := MoneyBag.create(RunState.STARTER_BAG_MONEY)
		bag.position = BAG_TABLE_AT + Vector3(BAG_SPACING * i, BAG_TABLE_HEIGHT, 0.0)
		add_child(bag)
		money_bags.append(bag)

	Props.sign_board(self, Vector3(7.5, 0.0, -11.5), -35.0, Vector2(4.4, 1.1),
		"STATION %d" % number, 110, 1.9)
	bounty = BountySquare.new()
	bounty.position = BOUNTY_AT
	add_child(bounty)
	if not notice.is_empty():
		Props.sign_board(self, Vector3(-5.5, 0.0, -12.0), 35.0, Vector2(3.6, 2.2), notice, 30)
	for at: Vector3 in [
		Vector3(-9.0, 0.0, -9.0), Vector3(9.0, 0.0, -9.0),
		Vector3(-9.0, 0.0, -2.5), Vector3(9.0, 0.0, -2.5),
	]:
		Props.lamp(self, at)


func _build_store() -> void:
	var store := Node3D.new()
	store.position = STORE_AT
	add_child(store)
	var half := STORE_SIZE / 2.0
	var height := STORE_SIZE.y

	Blockout.box(store, Vector3(STORE_SIZE.x, 0.04, STORE_SIZE.z), Vector3.ZERO, WOOD.darkened(0.2), false)
	Blockout.box(store, Vector3(STORE_SIZE.x, height, 0.2), Vector3(0.0, half.y, -half.z + 0.1), WALL)
	for side: float in [-1.0, 1.0]:
		Blockout.box(store, Vector3(0.2, height, STORE_SIZE.z),
			Vector3(side * (half.x - 0.1), half.y, 0.0), WALL)
	# The front is open below a beam that carries the sign.
	Blockout.box(store, Vector3(STORE_SIZE.x, 0.7, 0.2), Vector3(0.0, height - 0.35, half.z - 0.1), DARK_WOOD)
	Blockout.box(store, Vector3(STORE_SIZE.x + 1.2, 0.2, STORE_SIZE.z + 1.6),
		Vector3(0.0, height + 0.1, 0.3), ROOF_RED.darkened(0.3))
	Blockout.label(store, "GENERAL STORE", Vector3(0.0, height - 0.35, half.z + 0.02), 90,
		Color(1.0, 0.85, 0.6))

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, height - 0.6, -0.6)
	light.omni_range = 10.0
	light.light_energy = 2.4
	light.light_color = Color(1.0, 0.82, 0.6)
	store.add_child(light)

	# Goods stand on a counter along the back wall, closer together when there are many.
	var stock := ItemDb.stock_for_station(number)
	var spacing := minf(OFFER_SPACING, (STORE_SIZE.x - 1.6) / stock.size())
	var counter_width := spacing * stock.size() + 0.6
	Blockout.box(store, Vector3(counter_width, COUNTER_HEIGHT - 0.06, 0.9),
		Vector3(0.0, (COUNTER_HEIGHT - 0.06) / 2.0, COUNTER_Z), DARK_WOOD)
	# A pale top so dark goods like coal stand out.
	Blockout.box(store, Vector3(counter_width + 0.1, 0.06, 1.0),
		Vector3(0.0, COUNTER_HEIGHT - 0.03, COUNTER_Z), Color(0.62, 0.52, 0.38))
	for i in stock.size():
		var offer := ShopOffer.create(stock[i].id, number)
		offer.position = Vector3((i - (stock.size() - 1) / 2.0) * spacing, COUNTER_HEIGHT, COUNTER_Z)
		store.add_child(offer)
		offers[stock[i].id] = offer
