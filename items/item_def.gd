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
## Greybox model: boxes as [size, offset, colour, emission], standing on its base.
var parts: Array = []
