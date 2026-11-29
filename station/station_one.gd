extends Node3D
## Station 1. A placeholder for now: it proves that a lobby portal hands the
## party over to a run. The store, the starter money bag and fuel come next.

const PLAYER_SCENE := preload("res://player/player.tscn")

const HALF_EXTENT := 20.0
const DIRT := Color(0.3, 0.26, 0.2)
const WOOD := Color(0.37, 0.27, 0.19)
const DARK_WOOD := Color(0.22, 0.16, 0.12)
const ROOF_RED := Color(0.3, 0.14, 0.12)

var player: Player


func _ready() -> void:
	Atmosphere.dusk(self)
	Blockout.box(self, Vector3(200.0, 1.0, 200.0), Vector3(0.0, -0.5, 0.0), DIRT)
	Blockout.box(self, Vector3(24.0, 0.04, 9.0), Vector3(0.0, 0.0, -2.0), Color(0.36, 0.34, 0.33), false)

	# Station building with a door that leads back to the lobby.
	Blockout.box(self, Vector3(11.0, 4.0, 6.0), Vector3(0.0, 2.0, -10.0), Color(0.5, 0.42, 0.34))
	Blockout.prism(self, Vector3(12.0, 2.6, 7.0), Vector3(0.0, 5.3, -10.0), ROOF_RED)
	Blockout.label(self, "STATION 1", Vector3(0.0, 3.3, -6.9), 110, Color(1.0, 0.85, 0.6))
	var door := Blockout.interactable_box(self, Vector3(1.2, 2.2, 0.14),
		Vector3(0.0, 1.1, -6.95), DARK_WOOD, "Return to lobby")
	door.interacted.connect(func(_player: Player) -> void: Game.return_to_lobby())

	var party := Game.run.party_size if Game.run != null else 1
	for side: float in [-1.0, 1.0]:
		Blockout.box(self, Vector3(0.14, 2.7, 0.14), Vector3(4.5 + side * 1.9, 1.35, -4.5), DARK_WOOD)
	Blockout.box(self, Vector3(3.8, 1.9, 0.1), Vector3(4.5, 1.7, -4.5), DARK_WOOD.darkened(0.2))
	Blockout.label(self,
		"RUN STARTED\nParty of %d\n\nThe store, the starter money bag\nand fuel arrive in the next step." % party,
		Vector3(4.5, 1.7, -4.44), 34, Color(1.0, 0.9, 0.72))

	# Rails behind the spawn point.
	for side: float in [-1.0, 1.0]:
		Blockout.box(self, Vector3(200.0, 0.12, 0.1), Vector3(0.0, 0.1, 7.0 + side * 0.75),
			Color(0.12, 0.12, 0.14), false)

	for side: float in [-1.0, 1.0]:
		Blockout.collider(self, Vector3(0.6, 16.0, HALF_EXTENT * 2.0), Vector3(side * HALF_EXTENT, 8.0, 0.0))
		Blockout.collider(self, Vector3(HALF_EXTENT * 2.0, 16.0, 0.6), Vector3(0.0, 8.0, side * HALF_EXTENT))

	player = PLAYER_SCENE.instantiate() as Player
	player.player_id = Game.LOCAL_PLAYER_ID
	player.position = Vector3(0.0, 0.1, 3.0)
	add_child(player)
	player.hud.set_location("Station 1")
	Game.notify("Run started - party of %d" % party)
