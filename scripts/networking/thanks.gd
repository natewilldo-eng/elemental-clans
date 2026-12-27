class_name Thanks
extends RefCounted
## S14-2: what players have been given for driving off a villain (ThiefSync, ShipSync), and what of it still waits for room in their pack.
## HOST only, never saved.

var building: BuildingController
var _owed: Dictionary = {}  # peer -> {item: count}


## `things` for `peer`, and `keepsake` too if they carry none: {ok, keepsake: bool, full: bool (some of it waits for room)}.
func give(peer: int, things: Dictionary, keepsake: String) -> Dictionary:
	var inv: Inventory = building.inventories.get(peer)
	if inv == null:
		return {"ok": false, "keepsake": false, "full": false}
	var owed: Dictionary = _owed.get(peer, {})
	var first := keepsake != "" and inv.count(keepsake) == 0 and not owed.has(keepsake)
	if first:
		owed[keepsake] = 1
	for item: String in things:
		owed[item] = int(owed.get(item, 0)) + int(things[item])
	_owed[peer] = owed
	return {"ok": true, "keepsake": first, "full": not hand_over(peer)}


## What `peer` is owed, as far as there is room. True: that is all of it.
func hand_over(peer: int) -> bool:
	var inv: Inventory = building.inventories.get(peer)
	if inv == null:
		_owed.erase(peer)
		return true
	var left := {}
	for item: String in _owed.get(peer, {}):
		var over := inv.add(item, int(_owed[peer][item]))
		if over > 0:
			left[item] = over
	if left.is_empty():
		_owed.erase(peer)
	else:
		_owed[peer] = left
	return left.is_empty()


## Once a second.
func tick() -> void:
	for peer: int in _owed.keys():
		hand_over(peer)
