class_name EnemyDef
extends RefCounted
## Static description of one kind of enemy.

var id: StringName
var title := ""
var max_health := 40.0
## Metres per second while chasing.
var speed := 2.2
var damage := 10.0
## Seconds between two attacks.
var attack_interval := 1.2
## How far beyond its own body it can hit.
var reach := 1.0
## Distance at which it notices a player.
var sight := 22.0
## Multiplies the distance at which it hears noise.
var hearing := 1.0
## Dropped as coins when it dies.
var coins := 0
## Bounty paid for its body at a station; 0 means it leaves no body.
var body_value := 0
## Keeps away from a lit torch and will not attack whoever holds one.
var fears_fire := false
## Size of its collision capsule.
var radius := 0.35
var height := 1.8
## Scale of the model built from `parts`.
var scale := 1.0
## Greybox model: boxes as [size, offset, colour, emission], standing at the
## origin and facing -Z.
var parts: Array = []
