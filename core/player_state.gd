class_name PlayerState
extends RefCounted
## What one player owns during a run.

signal money_changed(money: int)

var player_id := 0
var money := 0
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
