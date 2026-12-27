class_name NpcRoute
extends RefCounted
## A daily walk, as in a structure's npc_spot marker: legs that each leave at an hour and walk a path
## of positions at a steady pace, then wait at the path's end until the next leg leaves. Pure logic:
## where the NPC is follows from the hour alone, so every peer (whose clocks the host keeps in step)
## puts it in the same place without sending positions.
##
## Legs are sorted by leave hour and each starts where the one before ended (the last wraps round to
## the first over midnight). from_marker() checks this and returns null for a bad route.

## Each: {leave: float hour, path: Array[Vector3] (local feet positions)}.
var legs: Array[Dictionary] = []


## The route in a marker's "route" (positions made world-space by `offset`), or null if it has none
## or it is malformed.
static func from_marker(marker: Dictionary, offset: Vector3 = Vector3.ZERO) -> NpcRoute:
	var raw: Variant = marker.get("route")
	if not raw is Array or (raw as Array).is_empty():
		return null
	var r := NpcRoute.new()
	for leg: Variant in raw:
		if not leg is Dictionary:
			return null
		var leave: Variant = leg.get("leave")
		var points: Variant = leg.get("path")
		if not (leave is float or leave is int) or not points is Array or (points as Array).size() < 2:
			return null
		var path: Array[Vector3] = []
		for p: Variant in points:
			if not p is Array or (p as Array).size() != 3:
				return null
			for c: Variant in p:
				if not (c is float or c is int):
					return null
			path.append(Vector3(float(p[0]), float(p[1]), float(p[2])) + offset)
		r.legs.append({"leave": DayClock.wrap_hour(float(leave)), "path": path})
	r.legs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.leave < b.leave)
	for i in r.legs.size():
		var before: Array[Vector3] = r.legs[i - 1].path  # i - 1 = -1: the last leg, over midnight
		if not before.back().is_equal_approx(r.legs[i].path[0]):
			return null
	return r


## Where the NPC is at `hour`, walking `blocks_per_hour`: {pos: Vector3, facing: Vector3 (flat,
## normalized: the way it walks or last walked), walking: bool, home: bool (they have come to where the last walk of the day ends)}.
func at(hour: float, blocks_per_hour: float) -> Dictionary:
	var h := DayClock.wrap_hour(hour)
	var i_leg := legs.size() - 1  # before the first leave: the last leg, from yesterday
	for i in legs.size():
		if legs[i].leave <= h:
			i_leg = i
	var leg := legs[i_leg]
	var walked := fposmod(h - float(leg.leave), 24.0) * blocks_per_hour
	var path: Array[Vector3] = leg.path
	var facing := Vector3.BACK
	for i in range(1, path.size()):
		var seg := path[i] - path[i - 1]
		var length := seg.length()
		var flat := Vector3(seg.x, 0, seg.z)
		if flat.length() > 0.01:
			facing = flat.normalized()
		if walked < length:
			return {"pos": path[i - 1] + seg * (walked / length), "facing": facing, "walking": true, "home": false}
		walked -= length
	return {"pos": path.back(), "facing": facing, "walking": false, "home": i_leg == legs.size() - 1}
