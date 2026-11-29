class_name Interactable
extends StaticBody3D
## A solid object the player can look at and use with the interact key.

signal interacted(player: Player)

@export var prompt := "Use"


func get_prompt(_player: Player) -> String:
	return prompt


func interact(player: Player) -> void:
	interacted.emit(player)
