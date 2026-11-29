class_name RunConfig
extends RefCounted
## Parameters of one run, decided in a lobby portal.

## Number of players who actually departed.
var party_size := 1
## Party size the portal owner asked for.
var capacity := 1
var member_ids := PackedInt32Array()
var run_seed := 0
