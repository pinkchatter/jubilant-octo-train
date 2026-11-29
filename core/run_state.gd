class_name RunState
extends RefCounted
## Everything that lasts for one run: the party's wallets and inventories and
## the railcar's fuel.
##
## All changes go through request_* calls keyed by player id and answered with
## a Result, so a server can own this exact logic when online play is added.

signal fuel_changed(fuel: float)

enum Result {
	OK, UNKNOWN_PLAYER, NOT_SOLD, NO_MONEY, NO_SPACE, NO_FUEL_ITEM, TANK_FULL,
	DEAD, NOT_HURT, NO_ITEM, NO_AMMO, FULL,
}

const STARTING_FUEL := 0.65
const STARTER_ITEM := &"stone_shovel"
const STARTER_BAG_MONEY := 50
const AMMO_ITEM := &"ammo"

var config: RunConfig
## Number of the station the railcar last arrived at.
var station := 1
## Railcar tank, 0 to 1.
var fuel := STARTING_FUEL
## Player id -> PlayerState.
var players := {}


func _init(run_config: RunConfig) -> void:
	config = run_config
	for id in config.member_ids:
		var state := PlayerState.new()
		state.player_id = id
		state.inventory.add(STARTER_ITEM)
		players[id] = state


func player_state(player_id: int) -> PlayerState:
	return players.get(player_id)


func request_collect_money(player_id: int, amount: int) -> Result:
	var state := player_state(player_id)
	if state == null:
		return Result.UNKNOWN_PLAYER
	state.add_money(amount)
	return Result.OK


## Buys one purchase of an item at the store of station `at_station`.
func request_buy(player_id: int, item_id: StringName, at_station: int) -> Result:
	var state := player_state(player_id)
	if state == null:
		return Result.UNKNOWN_PLAYER
	var def := ItemDb.get_def(item_id)
	if def == null or def.price <= 0 or def.min_station > at_station:
		return Result.NOT_SOLD
	if state.money < def.price:
		return Result.NO_MONEY
	if state.inventory.room_for(item_id, def.bundle) < def.bundle:
		return Result.NO_SPACE
	state.try_spend(def.price)
	state.inventory.add(item_id, def.bundle)
	if def.ranged:
		# Guns are sold loaded.
		state.set_loaded_rounds(PlayerState.CYLINDER)
	return Result.OK


## Burns one fuel item from the player's inventory in the railcar's firebox.
func request_load_fuel(player_id: int) -> Result:
	var state := player_state(player_id)
	if state == null:
		return Result.UNKNOWN_PLAYER
	if fuel >= 1.0:
		return Result.TANK_FULL
	var slot := state.inventory.find_kind(ItemDef.Kind.FUEL)
	if slot < 0:
		return Result.NO_FUEL_ITEM
	var def := ItemDb.get_def(state.inventory.id_at(slot))
	state.inventory.remove_at(slot)
	fuel = minf(fuel + def.fuel_value, 1.0)
	fuel_changed.emit(fuel)
	return Result.OK


## The railcar uses up part of its tank.
func burn_fuel(amount: float) -> void:
	if amount <= 0.0 or fuel <= 0.0:
		return
	fuel = maxf(fuel - amount, 0.0)
	fuel_changed.emit(fuel)


## Records that the railcar has stopped at a station. True if it is a new one.
func request_arrive(station_number: int) -> bool:
	if station_number == station:
		return false
	station = station_number
	return true


# --- Combat -------------------------------------------------------------------

func request_damage(player_id: int, amount: float) -> Result:
	var state := player_state(player_id)
	if state == null:
		return Result.UNKNOWN_PLAYER
	if not state.is_alive():
		return Result.DEAD
	state.take_damage(amount)
	return Result.OK


## Uses up the healing item the player holds.
func request_heal(player_id: int) -> Result:
	var state := player_state(player_id)
	if state == null:
		return Result.UNKNOWN_PLAYER
	if not state.is_alive():
		return Result.DEAD
	var def := _held(state)
	if def == null or def.heal <= 0.0:
		return Result.NO_ITEM
	if state.health >= PlayerState.MAX_HEALTH:
		return Result.NOT_HURT
	state.inventory.remove_at(state.inventory.selected)
	state.heal(def.heal)
	return Result.OK


## Spends one loaded round of the gun the player holds.
func request_fire(player_id: int) -> Result:
	var state := player_state(player_id)
	if state == null:
		return Result.UNKNOWN_PLAYER
	if not state.is_alive():
		return Result.DEAD
	var def := _held(state)
	if def == null or not def.ranged:
		return Result.NO_ITEM
	if state.loaded_rounds <= 0:
		return Result.NO_AMMO
	state.set_loaded_rounds(state.loaded_rounds - 1)
	return Result.OK


## Fills the gun the player holds from the ammo in their inventory.
func request_reload(player_id: int) -> Result:
	var state := player_state(player_id)
	if state == null:
		return Result.UNKNOWN_PLAYER
	var def := _held(state)
	if def == null or not def.ranged:
		return Result.NO_ITEM
	var missing := PlayerState.CYLINDER - state.loaded_rounds
	if missing <= 0:
		return Result.FULL
	var taken := state.inventory.remove(AMMO_ITEM, missing)
	if taken == 0:
		return Result.NO_AMMO
	state.set_loaded_rounds(state.loaded_rounds + taken)
	return Result.OK


## Burns down the torch the player holds. True when it has just burned out.
func burn_torch(player_id: int, seconds: float) -> bool:
	var state := player_state(player_id)
	if state == null:
		return false
	var def := _held(state)
	if def == null or not def.lights:
		return false
	state.torch_left -= seconds
	if state.torch_left > 0.0:
		return false
	state.inventory.remove_at(state.inventory.selected)
	state.torch_left = PlayerState.TORCH_LIFE
	return true


func _held(state: PlayerState) -> ItemDef:
	return ItemDb.get_def(state.inventory.selected_id())
