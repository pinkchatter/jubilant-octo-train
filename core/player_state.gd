class_name PlayerState
extends RefCounted
## What one player owns during a run.

signal money_changed(money: int)
signal health_changed(health: float)
signal ammo_changed
signal died

const MAX_HEALTH := 100.0
## Rounds a revolver holds.
const CYLINDER := 6
## Seconds a torch burns while it is held.
const TORCH_LIFE := 300.0

var player_id := 0
var money := 0
var health := MAX_HEALTH
## Rounds in the gun; the spare ammo is in the inventory.
var loaded_rounds := 0
## Seconds left on the torch in use.
var torch_left := TORCH_LIFE
var kills := 0
var inventory := Inventory.new()


func add_money(amount: int) -> void:
	if amount <= 0:
		return
	money += amount
	money_changed.emit(money)


func try_spend(amount: int) -> bool:
	if amount < 0 or amount > money:
		return false
	money -= amount
	money_changed.emit(money)
	return true


func is_alive() -> bool:
	return health > 0.0


func take_damage(amount: float) -> void:
	if amount <= 0.0 or not is_alive():
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health)
	if health <= 0.0:
		died.emit()


func heal(amount: float) -> void:
	if amount <= 0.0 or not is_alive():
		return
	health = minf(health + amount, MAX_HEALTH)
	health_changed.emit(health)


func set_loaded_rounds(count: int) -> void:
	loaded_rounds = clampi(count, 0, CYLINDER)
	ammo_changed.emit()
