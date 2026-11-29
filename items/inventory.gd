class_name Inventory
extends RefCounted
## A player's hotbar: a few slots, each holding a stack of one kind of item.

signal changed

const SIZE := 4

var selected := 0

var _ids: Array[StringName] = []
var _counts := PackedInt32Array()


func _init() -> void:
	_ids.resize(SIZE)
	_counts.resize(SIZE)


func id_at(index: int) -> StringName:
	return _ids[index] if _counts[index] > 0 else &""


func count_at(index: int) -> int:
	return _counts[index]


func selected_id() -> StringName:
	return id_at(selected)


func count_of(id: StringName) -> int:
	var total := 0
	for i in SIZE:
		if _counts[i] > 0 and _ids[i] == id:
			total += _counts[i]
	return total


## How many of `count` more items would fit.
func room_for(id: StringName, count := 1) -> int:
	var def := ItemDb.get_def(id)
	if def == null:
		return 0
	var room := 0
	for i in SIZE:
		if _counts[i] == 0:
			room += def.max_stack
		elif _ids[i] == id:
			room += def.max_stack - _counts[i]
	return mini(room, count)


## Adds up to `count` items, topping up existing stacks before taking empty
## slots. Returns how many were added.
func add(id: StringName, count := 1) -> int:
	var def := ItemDb.get_def(id)
	if def == null or count <= 0:
		return 0
	var left := count
	for i in SIZE:
		if left > 0 and _counts[i] > 0 and _ids[i] == id:
			var take := mini(def.max_stack - _counts[i], left)
			_counts[i] += take
			left -= take
	for i in SIZE:
		if left > 0 and _counts[i] == 0:
			var take := mini(def.max_stack, left)
			_ids[i] = id
			_counts[i] = take
			left -= take
	if left != count:
		changed.emit()
	return count - left


func remove_at(index: int, count := 1) -> bool:
	if index < 0 or index >= SIZE or count <= 0 or _counts[index] < count:
		return false
	_counts[index] -= count
	if _counts[index] == 0:
		_ids[index] = &""
	changed.emit()
	return true


## Removes up to `count` items of a kind from whichever slots hold them.
## Returns how many were removed.
func remove(id: StringName, count: int) -> int:
	var left := count
	for i in SIZE:
		if left > 0 and _counts[i] > 0 and _ids[i] == id:
			var take := mini(_counts[i], left)
			_counts[i] -= take
			if _counts[i] == 0:
				_ids[i] = &""
			left -= take
	if left != count:
		changed.emit()
	return count - left


## Slot holding an item of the given kind, preferring the selected slot; -1 if none.
func find_kind(kind: ItemDef.Kind) -> int:
	for i in _selected_first():
		if _counts[i] > 0 and ItemDb.get_def(_ids[i]).kind == kind:
			return i
	return -1


func select(index: int) -> void:
	if index < 0 or index >= SIZE or index == selected:
		return
	selected = index
	changed.emit()


func select_offset(step: int) -> void:
	select(posmod(selected + step, SIZE))


func _selected_first() -> Array[int]:
	var order: Array[int] = [selected]
	for i in SIZE:
		if i != selected:
			order.append(i)
	return order
