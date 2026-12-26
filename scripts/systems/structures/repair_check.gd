class_name RepairCheck
extends RefCounted
## S5-32: whether a ruined building has been repaired, in whatever style its players like ("repair" markers in
## data/structures). Any block will do: a floor, walls to above head height, something overhead, a light.
## Some of each may stay open (doorways, windows, a stair down). Pure functions of the blocks, so every peer
## finds the same.

## S5-39: a city square ("what": "square") counts by other things: its paving, its columns and its lights.
const SQUARE_PARTS: Array[String] = ["paving", "columns", "light"]

## What can be missing, in the order it is told (strings "repair.missing.<name>").
const PARTS: Array[String] = ["floor", "walls", "roof", "light"]
## How far above its floor a building may have its roof.
const ROOF_REACH := 16


## What the building at `origin` (its floor's corner) of `size` still needs. `marker`: wall_top (the highest wall
## row that counts), wall_from (the lowest: 1), open_floor, open_walls, open_roof (cells that may stay open), roof
## (false: it may stand under the open sky, and lights on its walls count too) and lights (how many it takes: 1). `block_at`:
## Callable(Vector3i) -> int; `is_light`: Callable(int) -> bool. `gaps` (S9-1) is filled with where: {part: [Vector3i]}, only
## for parts that are missing (doorways and windows are among them: nobody can tell which holes are meant to be).
## `counts` (S11-1) is filled with how many blocks each part still wants, lights, and lights_needed.
static func missing(origin: Vector3i, size: Vector3i, marker: Dictionary, block_at: Callable, is_light: Callable, gaps: Dictionary = {}, counts: Dictionary = {}) -> Array[String]:
	gaps.merge({"floor": [], "walls": [], "roof": []}, true)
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
						gaps.walls.append(at + Vector3i(0, y, 0))
				if not roofed:  # (a lookout: its lamps may as well stand on the wall)
					for y in range(1, ROOF_REACH + 1):
						if bool(is_light.call(int(block_at.call(at + Vector3i(0, y, 0))))):
							lights += 1
				continue
			if BlockLibrary.walk_through(int(block_at.call(at))):
				floor_open += 1
				gaps.floor.append(at)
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
				gaps.roof.append(at + Vector3i(0, wall_top + 1, 0))
	var out: Array[String] = []
	if floor_open > JsonUtil.int_or(marker.get("open_floor"), 0):
		out.append("floor")
	if wall_open > JsonUtil.int_or(marker.get("open_walls"), 0):
		out.append("walls")
	if roof_open > JsonUtil.int_or(marker.get("open_roof"), 0):
		out.append("roof")
	if lights < JsonUtil.int_or(marker.get("lights"), 1):
		out.append("light")
	counts.merge({"floor": maxi(0, floor_open - JsonUtil.int_or(marker.get("open_floor"), 0)), "walls": maxi(0, wall_open - JsonUtil.int_or(marker.get("open_walls"), 0)),
		"roof": maxi(0, roof_open - JsonUtil.int_or(marker.get("open_roof"), 0)), "lights": lights, "lights_needed": JsonUtil.int_or(marker.get("lights"), 1)}, true)
	_only(gaps, out)
	return out


static func _only(gaps: Dictionary, parts: Array[String]) -> void:
	for part: String in gaps.keys():
		if not part in parts:
			gaps.erase(part)


## What the old city square whose corner is at `origin` still needs (S5-39). `marker`: size (its cells along a side),
## radius (of the paving), open_floor (paving cells that may stay open), stairs [x, z, width, depth] (the way down to
## the catacombs: never counted), columns [[x, z], ...] with column_height (blocks above the paving), and lights (how
## many it takes, anywhere on the square up to `reach` blocks up). `placed`: {Vector3i: block id}, what players
## changed around there: a square has no light of its own, so only those are looked at. `open`: as `gaps` above.
static func square_missing(origin: Vector3i, marker: Dictionary, block_at: Callable, placed: Dictionary, is_light: Callable, open: Dictionary = {},
		counts: Dictionary = {}) -> Array[String]:
	open.merge({"paving": [], "columns": []}, true)
	var side := JsonUtil.int_or(marker.get("size"), 21)
	var middle := (side - 1) / 2.0
	var stairs: Array = marker.get("stairs", [0, 0, 0, 0])
	var steps := Rect2i(int(stairs[0]), int(stairs[1]), int(stairs[2]), int(stairs[3]))
	var gaps := 0
	var lights := 0
	for z in side:
		for x in side:
			if Vector2(x - middle, z - middle).length() > float(marker.get("radius", middle)):
				continue
			var at := origin + Vector3i(x, 0, z)
			if not steps.has_point(Vector2i(x, z)):
				var id := int(block_at.call(at))
				if BlockLibrary.walk_through(id) or id in BlockLibrary.SOIL:
					gaps += 1
					open.paving.append(at)
	for at: Vector3i in placed:
		var from := at - origin
		if from.y >= 1 and from.y <= JsonUtil.int_or(marker.get("reach"), 8) \
				and Vector2(from.x - middle, from.z - middle).length() <= float(marker.get("radius", middle)) and bool(is_light.call(int(placed[at]))):
			lights += 1
	var short := false
	for c: Array in marker.get("columns", []):
		for y in range(1, JsonUtil.int_or(marker.get("column_height"), 4) + 1):
			var at := origin + Vector3i(int(c[0]), y, int(c[1]))
			if BlockLibrary.walk_through(int(block_at.call(at))):
				short = true
				open.columns.append(at)
	var out: Array[String] = []
	if gaps > JsonUtil.int_or(marker.get("open_floor"), 0):
		out.append("paving")
	if short:
		out.append("columns")
	if lights < JsonUtil.int_or(marker.get("lights"), 4):
		out.append("light")
	counts.merge({"paving": maxi(0, gaps - JsonUtil.int_or(marker.get("open_floor"), 0)), "columns": (open.columns as Array).size(),
		"lights": lights, "lights_needed": JsonUtil.int_or(marker.get("lights"), 4)}, true)
	_only(open, out)
	return out


## The cells of that square whose blocks square_missing asks `block_at` for: its paving and its columns.
static func square_cells(origin: Vector3i, marker: Dictionary) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var side := JsonUtil.int_or(marker.get("size"), 21)
	var middle := (side - 1) / 2.0
	for z in side:
		for x in side:
			if Vector2(x - middle, z - middle).length() <= float(marker.get("radius", middle)):
				out.append(origin + Vector3i(x, 0, z))
	for c: Array in marker.get("columns", []):
		for y in range(1, JsonUtil.int_or(marker.get("column_height"), 4) + 1):
			out.append(origin + Vector3i(int(c[0]), y, int(c[1])))
	return out
