class_name RepairCheck
extends RefCounted
## S5-32: whether a ruined building has been repaired, in whatever style its players like ("repair" markers in
## data/structures). Any block will do: a floor, walls to above head height, something overhead, a light.
## Some of each may stay open (doorways, windows, a stair down). Pure functions of the blocks, so every peer
## finds the same.

## What can be missing, in the order it is told (strings "repair.missing.<name>").
const PARTS: Array[String] = ["floor", "walls", "roof", "light"]
## How far above its floor a building may have its roof.
const ROOF_REACH := 16


## What the building at `origin` (its floor's corner) of `size` still needs. `marker`: wall_top (the highest wall
## row that counts), wall_from (the lowest: 1), open_floor, open_walls, open_roof (cells that may stay open), roof
## (false: it may stand under the open sky) and lights (how many it takes: 1). `block_at`:
## Callable(Vector3i) -> int; `is_light`: Callable(int) -> bool.
static func missing(origin: Vector3i, size: Vector3i, marker: Dictionary, block_at: Callable, is_light: Callable) -> Array[String]:
	var wall_top := JsonUtil.int_or(marker.get("wall_top"), 3)
	var floor_open := 0
	var wall_open := 0
	var roof_open := 0
	var lights := 0
	var roofed: bool = marker.get("roof") != false
	for z in size.z:
		for x in size.x:
			var at := origin + Vector3i(x, 0, z)
			if x == 0 or z == 0 or x == size.x - 1 or z == size.z - 1:
				for y in range(JsonUtil.int_or(marker.get("wall_from"), 1), wall_top + 1):
					if BlockLibrary.walk_through(int(block_at.call(at + Vector3i(0, y, 0)))):
						wall_open += 1
				continue
			if BlockLibrary.walk_through(int(block_at.call(at))):
				floor_open += 1
			var covered := false
			for y in range(1, ROOF_REACH + 1):
				var id := int(block_at.call(at + Vector3i(0, y, 0)))
				if bool(is_light.call(id)):
					lights += 1
				if y > wall_top and not BlockLibrary.walk_through(id) and not bool(is_light.call(id)):
					covered = true
					break
			if roofed and not covered:
				roof_open += 1
	var out: Array[String] = []
	if floor_open > JsonUtil.int_or(marker.get("open_floor"), 0):
		out.append("floor")
	if wall_open > JsonUtil.int_or(marker.get("open_walls"), 0):
		out.append("walls")
	if roof_open > JsonUtil.int_or(marker.get("open_roof"), 0):
		out.append("roof")
	if lights < JsonUtil.int_or(marker.get("lights"), 1):
		out.append("light")
	return out
