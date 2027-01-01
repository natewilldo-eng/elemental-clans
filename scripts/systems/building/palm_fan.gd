class_name PalmFan
extends RefCounted
## S27-1: what the palm fan blows away: the loose sand and snow round a cell, a few blocks a puff, the highest first. Pure functions; the host makes the
## changes (BuildingController.host_work). Nothing else moves, and what is blown away is gone with the wind. Pushing whoever stands before it is
## ElementSync's, as with the breeze fan.

const ITEM := "palm_fan"
const KIND := "fan"
## How far it reaches (from the eye), how wide a puff is, how many blocks it takes at most, and how often one comes while the button is held.
const REACH := 9.0
const WIDE := 2
const PUFF := 7
const EVERY := 0.24
## How often it also pushes (ElementSync.COOLDOWN_MSEC).
const PUSHES := 0.75
## How much higher than the breeze fan it lifts somebody.
const LIFT := 2.1

static var LOOSE: Array[int] = [TerrainGenerator.SAND, TerrainGenerator.SHELL_SAND, TerrainGenerator.SNOW, TerrainGenerator.SOFT_SNOW]


static func is_loose(id: int) -> bool:
	return id in LOOSE


## The cells that one puff at `cell` lays bare, in the order in which they go: [[cell, AIR], ...]. `block_at`: Callable(cell) -> int.
static func changes(cell: Vector3i, block_at: Callable) -> Array:
	var found: Array = []
	for dx in range(-WIDE, WIDE + 1):
		for dy in range(-WIDE, WIDE + 1):
			for dz in range(-WIDE, WIDE + 1):
				var off := Vector3(dx, dy, dz)
				var at := cell + Vector3i(dx, dy, dz)
				if off.length() > WIDE + 0.5 or not is_loose(int(block_at.call(at))):
					continue
				var over := int(block_at.call(at + Vector3i.UP))
				if over == TerrainGenerator.AIR or over in BlockLibrary.PLANTS or at == cell:
					found.append([at, dy * 2.0 - Vector2(dx, dz).length(), over])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] or a[1] == b[1] and a[0] < b[0])
	var out: Array = []
	for f: Array in found.slice(0, PUFF):
		if int(f[2]) != TerrainGenerator.AIR and int(f[2]) in BlockLibrary.PLANTS:
			out.append([(f[0] as Vector3i) + Vector3i.UP, TerrainGenerator.AIR])
		out.append([f[0], TerrainGenerator.AIR])
	return out
