extends Node3D
## Station 1, where every run begins. The party picks up its starter money,
## shops at the general store and fuels the railcar. The line beyond the
## station opens with the next step.

const PLAYER_SCENE := preload("res://player/player.tscn")

const HALF_EXTENT := 24.0
const SPAWN_POINT := Vector3(0.0, 0.1, 4.0)
const RAIL_Z := 9.0
## The cab, with the firebox, stops right behind the spawn point.
const RAILCAR_AT := Vector3(-Railcar.CAB_X, 0.0, RAIL_Z)
const BAG_TABLE_AT := Vector3(2.2, 0.0, 1.5)
const BAG_TABLE_HEIGHT := 0.8
const BAG_SPACING := 0.6
## Store interior: local X from -6 to 6, local Z from -3 (back) to 3 (open front).
const STORE_AT := Vector3(0.0, 0.0, -10.0)
const STORE_SIZE := Vector3(12.0, 3.6, 6.0)
const COUNTER_HEIGHT := 0.9
const COUNTER_Z := -2.3
const OFFER_SPACING := 1.6

const DIRT := Color(0.3, 0.26, 0.2)
const COBBLE := Color(0.36, 0.34, 0.33)
const WOOD := Color(0.37, 0.27, 0.19)
const DARK_WOOD := Color(0.22, 0.16, 0.12)
const WALL := Color(0.5, 0.42, 0.34)
const ROOF_RED := Color(0.3, 0.14, 0.12)

const NOTICE_TEXT := """BEFORE YOU LEAVE

1. Pick up your money bag.
2. Buy coal at the general store.
3. Load it into the railcar's firebox.

1-4 or mouse wheel  choose item
G  drop item

The line ahead is not open yet."""

var player: Player
var railcar: Railcar
var money_bags: Array[MoneyBag] = []
## Store offers by item id.
var offers := {}


func _ready() -> void:
	var run := Game.ensure_run()
	Atmosphere.dusk(self)
	_build_ground()
	_build_platform(run)
	_build_store(run.station)
	_build_bounds()
	_spawn_player(run)


func _build_ground() -> void:
	Blockout.box(self, Vector3(200.0, 1.0, 200.0), Vector3(0.0, -0.5, 0.0), DIRT)
	# Platform slab and the path to the store, visual only.
	Blockout.box(self, Vector3(26.0, 0.04, 9.0), Vector3(0.0, 0.0, 3.0), COBBLE, false)
	Blockout.box(self, Vector3(5.0, 0.04, 5.6), Vector3(0.0, 0.0, -4.3), COBBLE.darkened(0.12), false)


func _build_platform(run: RunState) -> void:
	RailTrack.straight(self, Vector3(0.0, 0.0, RAIL_Z), 200.0)
	railcar = Railcar.new()
	railcar.position = RAILCAR_AT
	add_child(railcar)

	# One starter bag for every member of the party.
	var bags := run.players.size()
	var table_width := 0.5 + BAG_SPACING * bags
	Blockout.box(self, Vector3(table_width, BAG_TABLE_HEIGHT, 0.7),
		BAG_TABLE_AT + Vector3(BAG_SPACING * (bags - 1) / 2.0, BAG_TABLE_HEIGHT / 2.0, 0.0), WOOD)
	for i in bags:
		var bag := MoneyBag.create(RunState.STARTER_BAG_MONEY)
		bag.position = BAG_TABLE_AT + Vector3(BAG_SPACING * i, BAG_TABLE_HEIGHT, 0.0)
		add_child(bag)
		money_bags.append(bag)

	Props.sign_board(self, Vector3(7.5, 0.0, -2.5), -35.0, Vector2(4.4, 1.1),
		"STATION %d" % run.station, 110, 1.9)
	Props.sign_board(self, Vector3(-5.5, 0.0, -3.0), 35.0, Vector2(3.6, 2.2), NOTICE_TEXT, 30)
	for at: Vector3 in [
		Vector3(-9.0, 0.0, 0.0), Vector3(9.0, 0.0, 0.0),
		Vector3(-9.0, 0.0, 6.5), Vector3(9.0, 0.0, 6.5),
	]:
		Props.lamp(self, at)


func _build_store(station: int) -> void:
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

	# Goods stand on a counter along the back wall.
	var stock := ItemDb.stock_for_station(station)
	var counter_width := OFFER_SPACING * stock.size() + 0.8
	Blockout.box(store, Vector3(counter_width, COUNTER_HEIGHT - 0.06, 0.9),
		Vector3(0.0, (COUNTER_HEIGHT - 0.06) / 2.0, COUNTER_Z), DARK_WOOD)
	# A pale top so dark goods like coal stand out.
	Blockout.box(store, Vector3(counter_width + 0.1, 0.06, 1.0),
		Vector3(0.0, COUNTER_HEIGHT - 0.03, COUNTER_Z), Color(0.62, 0.52, 0.38))
	for i in stock.size():
		var offer := ShopOffer.create(stock[i].id)
		offer.position = Vector3(
			(i - (stock.size() - 1) / 2.0) * OFFER_SPACING, COUNTER_HEIGHT, COUNTER_Z)
		store.add_child(offer)
		offers[stock[i].id] = offer


func _build_bounds() -> void:
	var length := HALF_EXTENT * 2.0
	Props.fence(self, Vector3(-HALF_EXTENT, 0.0, 0.0), length, true)
	Props.fence(self, Vector3(HALF_EXTENT, 0.0, 0.0), length, true)
	Props.fence(self, Vector3(0.0, 0.0, HALF_EXTENT), length, false)
	Props.fence(self, Vector3(0.0, 0.0, -HALF_EXTENT), length, false)


func _spawn_player(run: RunState) -> void:
	player = PLAYER_SCENE.instantiate() as Player
	player.player_id = Game.LOCAL_PLAYER_ID
	player.state = run.player_state(Game.LOCAL_PLAYER_ID)
	player.position = SPAWN_POINT
	add_child(player)
	player.hud.set_location("Station %d" % run.station)
	Game.notify("Pick up your money bag, then visit the store")
