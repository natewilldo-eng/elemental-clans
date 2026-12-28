class_name IronDoor
extends RefCounted
## S17-1: the way down to the Snuffer (docs/FIRST_REGION.md, "The city"): a passage out of one of the southern corner rooms of the halls under
## the silent valley's city (Catacombs), and at its end a chamber with his black iron door. Pure functions of the seed. The land's shape does
## not change: the host adds it as world edits (EndingSync), once. The door, and the lanterns over it, are no blocks (DawnView).
##
##   plan(seed, city, side) -> {} or {side, cells: Vector3i -> block, door: Vector3 (the middle of its foot; it faces north, -z), before: Vector3,
##     mouth: Vector3 (in the room it leads out of), stair: Vector3 (the top of the halls' own stair, up in the square), box: AABB}

## East or west: neither the walled-up room nor the Hollow King's hall is ever at the southern corners.
static var SIDES: Array[int] = [1, -1]
const PASSAGE := 4
## The chamber: half as wide, not counting its middle; how long and how high.
const HALF := 3
const LONG := 7
const HIGH := 5


static func plan(world_seed: int, city: String, side: int) -> Dictionary:
	var h := Ruins.heart_by_id(world_seed, city)
	if h.is_empty() or not SIDES.has(side):
		return {}
	var above := Catacombs.plan(world_seed, h)
	if above.is_empty():
		return {}
	var halls: Dictionary = above.columns
	var entry: Vector3i = above.entry
	var floor_y: int = above.floor
	var x := entry.x + side * floori(Catacombs.GRID.x / 2.0) * Catacombs.PITCH
	# Out of the room to the south, to where its wall begins.
	var z := entry.z
	while z < entry.z + 6 and _is_open(halls, Vector3i(x, floor_y + 1, z)):
		z += 1
	if z == entry.z or z >= entry.z + 6:
		return {}
	var cells := {}
	var floors := {}
	var end := z + PASSAGE + LONG - 1
	for k in range(z, end + 1):
		var chamber := k >= z + PASSAGE
		var half := HALF if chamber else 1
		for dx in range(-half, half + 1):
			for up in range(1, (HIGH if chamber else Catacombs.HALL_HEIGHT) + 1):
				cells[Vector3i(x + dx, floor_y + up, k)] = TerrainGenerator.AIR
			if dx == 0 or chamber and absi(dx) == HALF:
				floors[Vector3i(x + dx, floor_y, k)] = TerrainGenerator.CARVED_STONE
	# Something to see by, and two pillars before the door.
	for dx: int in [-HALF, HALF]:
		cells[Vector3i(x + dx, floor_y + 1, z + PASSAGE)] = TerrainGenerator.GLOWCAP
		for up in range(1, HIGH + 1):
			cells[Vector3i(x + dx, floor_y + up, end)] = TerrainGenerator.CARVED_STONE if up in [1, HIGH] else TerrainGenerator.CITY_STONE
	var shell := {}
	for cell: Vector3i in cells:
		if cells[cell] == TerrainGenerator.CARVED_STONE or cells[cell] == TerrainGenerator.CITY_STONE:
			continue
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for dy in range(-1, 2):
					var n := cell + Vector3i(dx, dy, dz)
					if not cells.has(n) and not shell.has(n) and not (halls.get(Vector2i(n.x, n.z), {}) as Dictionary).has(n.y):
						shell[n] = floors.get(n, Ruins._aged(world_seed, TerrainGenerator.CITY_STONE, n.x, n.y, n.z))
	cells.merge(shell)
	var c: Vector2i = h.center
	return {"side": side, "cells": cells, "door": Vector3(x + 0.5, floor_y + 1, end + 1.0), "before": Vector3(x + 0.5, floor_y + 1, end - 1.5),
		"mouth": Vector3(x + 0.5, floor_y + 1, z - 0.5), "stair": Vector3(c.x + 0.5, int(above.level) + 1, c.y + Catacombs.STAIR_FROM + 0.5),
		"box": AABB(Vector3(x - HALF - 1, floor_y, z), Vector3(HALF * 2 + 3, HIGH + 2, PASSAGE + LONG + 1))}


static func _is_open(halls: Dictionary, cell: Vector3i) -> bool:
	return BlockLibrary.walk_through(int((halls.get(Vector2i(cell.x, cell.z), {}) as Dictionary).get(cell.y, TerrainGenerator.STONE)))


## Whether nobody has put anything where plan `p` goes (`edited`: Callable(Vector3i) -> int: what was changed there, or WorldEditLog.NO_EDIT;
## what was only dug away is in nobody's way), and there is rock for it to go through (`natural`: Callable(Vector3i) -> int).
static func has_room(p: Dictionary, edited: Callable, natural: Callable) -> bool:
	for cell: Vector3i in p.cells:
		var e := int(edited.call(cell))
		if e != WorldEditLog.NO_EDIT and e != TerrainGenerator.AIR:
			return false
		if e == WorldEditLog.NO_EDIT and not BuildingController.is_solid(int(natural.call(cell))):
			return false
	return true


## Where the lamp book stands: on the square by the top of the stair, at a spot where one can stand all round it. `block_at`: Callable(Vector3i)
## -> int. Vector3i.MIN if everything is built over.
static func book_spot(p: Dictionary, block_at: Callable) -> Vector3i:
	var top := Vector3i((p.stair as Vector3).floor())
	for far in range(4, 13):
		for aside: int in [0, 3, -3, 5, -5, 7, -7]:
			for up: int in [0, 1, -1, 2]:
				var at := top + Vector3i(aside, up, far)
				if _is_free(at, block_at):
					return at
	return Vector3i.MIN


static func _is_free(at: Vector3i, block_at: Callable) -> bool:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var n := at + Vector3i(dx, 0, dz)
			if not BuildingController.is_solid(int(block_at.call(n + Vector3i.DOWN))):
				return false
			for up in 3:
				if BuildingController.is_solid(int(block_at.call(n + Vector3i(0, up, 0)))):
					return false
	return true


## `n` places to stand round the book at `book`, in a half ring before it, on the ground as it is.
static func ring(book: Vector3i, n: int, block_at: Callable) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for k in 24:
		if out.size() >= n:
			break
		var a := PI * (0.08 + 0.84 * (k % 6) / 5.0)
		var far := 3.3 + 1.3 * floori(k / 6.0)
		var at := Vector3(book) + Vector3(0.5 + cos(a) * far, 0, 0.5 + sin(a) * far)
		for up: int in [0, 1, -1]:
			var cell := Vector3i(at.floor()) + Vector3i(0, up, 0)
			if BuildingController.is_solid(int(block_at.call(cell + Vector3i.DOWN))) and not BuildingController.is_solid(int(block_at.call(cell))) \
					and not BuildingController.is_solid(int(block_at.call(cell + Vector3i.UP))):
				out.append(Vector3(at.x, cell.y, at.z))
				break
	return out
