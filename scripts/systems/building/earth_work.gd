class_name EarthWork
extends RefCounted
## S22-6: what the Earth Staff does: the soft ground round a cell, three blocks by three, rises or sinks by one block. Pure functions; the host
## makes the changes (BuildingController.host_work). Only ground moves: whatever has been built, and rock, stays where it is.

const ITEM := "earth_staff"
const KIND := "staff"
## How far above and below the middle its ground may lie and still move along.
const STEP := 2

## (Not a const: see AGENTS.md on threads. Tests and the host only, but it costs nothing.)
static var SOFT: Array[int] = [TerrainGenerator.GRASS, TerrainGenerator.DIRT, TerrainGenerator.MOSS, TerrainGenerator.GLIMMER_TURF, TerrainGenerator.SAND, TerrainGenerator.SNOW, TerrainGenerator.PATH]


static func is_soft(id: int) -> bool:
	return id in SOFT


## The block that lies under ground of kind `top`.
static func _under(top: int) -> int:
	return top if top in [TerrainGenerator.SAND, TerrainGenerator.SNOW] else TerrainGenerator.DIRT


## What changes when the ground at `cell` is raised, or lowered (`down`): [[cell, id], ...] in the order in which it is to be done. `block_at`:
## Callable(cell) -> int. `taken`: Callable(cell) -> bool: somebody is there, so that column stays. Optional.
static func changes(cell: Vector3i, down: bool, block_at: Callable, taken := Callable()) -> Array:
	var out: Array = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var at: Variant = _top(cell + Vector3i(dx, 0, dz), block_at)
			if at == null:
				continue
			var top: Vector3i = at
			if (down and top.y < cell.y) or (not down and top.y > cell.y):
				continue  # (so that a slope becomes level, not steeper)
			var id := int(block_at.call(top))
			var plant := int(block_at.call(top + Vector3i.UP))
			if BlockLibrary.is_water(plant):
				plant = TerrainGenerator.AIR
			if down:
				if not is_soft(int(block_at.call(top + Vector3i.DOWN))):
					continue
				out.append([top + Vector3i.DOWN, id])
				out.append([top, plant])
				if plant != TerrainGenerator.AIR:
					out.append([top + Vector3i.UP, TerrainGenerator.AIR])
			else:
				var room := int(block_at.call(top + Vector3i(0, 2, 0)))
				if room != TerrainGenerator.AIR and (plant != TerrainGenerator.AIR or not BlockLibrary.walk_through(room)):
					continue
				if taken.is_valid() and (taken.call(top + Vector3i.UP) or taken.call(top + Vector3i(0, 2, 0))):
					continue
				if plant != TerrainGenerator.AIR:
					out.append([top + Vector3i(0, 2, 0), plant])
				out.append([top + Vector3i.UP, id])
				out.append([top, _under(id)])
	return out


## The top of the ground near `cell` in its column, or null: soft, with nothing but air, a plant or water on it.
static func _top(cell: Vector3i, block_at: Callable) -> Variant:
	for y in range(STEP, -STEP - 1, -1):
		var c := cell + Vector3i(0, y, 0)
		if not is_soft(int(block_at.call(c))):
			continue
		var over := int(block_at.call(c + Vector3i.UP))
		return c if over == TerrainGenerator.AIR or over in BlockLibrary.PLANTS or BlockLibrary.is_water(over) else null
	return null
