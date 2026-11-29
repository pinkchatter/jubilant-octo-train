class_name Interactable
extends StaticBody3D
## A solid object the player can look at and use with the interact key.

signal interacted(player: Player)

@export var prompt := "Use"
## Optional `func(player: Player) -> String` for a prompt that depends on state.
var prompt_source := Callable()


func get_prompt(player: Player) -> String:
	return prompt_source.call(player) if prompt_source.is_valid() else prompt


func interact(player: Player) -> void:
	interacted.emit(player)
