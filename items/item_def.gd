class_name ItemDef
extends RefCounted
## Static description of one kind of item.

enum Kind { TOOL, WEAPON, CONSUMABLE, FUEL, AMMO }

var id: StringName
var title := ""
var kind := Kind.TOOL
## Store price of one purchase; 0 means the item is never sold.
var price := 0
## How many the buyer gets per purchase.
var bundle := 1
var max_stack := 1
## First station whose store stocks the item.
var min_station := 1
var damage := 0.0
var heal := 0.0
## Share of the railcar's tank that one unit refills.
var fuel_value := 0.0
## True for tools that can dig, like the shovel.
var digs := false
## Seconds between two uses.
var use_interval := 0.6
## How far a swing reaches; 0 for items that cannot hit.
var reach := 0.0
## Half-width of a swing, in degrees.
var arc := 35.0
## A swing hits every enemy in its arc instead of one.
var sweeps := false
## Shoots bullets from its loaded rounds.
var ranged := false
## Damage per second of the fire it sets.
var burn := 0.0
## Carries a flame: gives light and keeps some enemies away.
var lights := false
## Ties cargo down.
var ties := false
## Greybox model: boxes as [size, offset, colour, emission], standing on its base.
var parts: Array = []
