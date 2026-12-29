class_name Ores
extends RefCounted
## S8-12 (terrain version 12): veins of coal and iron in the rock, from the seed. Coal at every depth, iron only deep
## down. They take the place of plain stone and of nothing else (TerrainGenerator.block_in_column), so whatever anybody
## built or dug stays as it is. Pure functions, called from the terrain threads.

## One vein at most to a box this wide and this high; it stays inside its box, so a column looks at one box a layer.
const CELL := 10
const LAYER := 8
## The lowest layer with veins in it, and how much rock lies over the highest ore.
const LOWEST := -64
## (No ground is this high.)
const HIGHEST := 256
const COVER := 5
## How often a box has coal, and iron (below IRON_TOP).
const COAL := 0.42
const IRON := 0.3
const IRON_TOP := 14


## The ore in column x, z, whose ground is at `h`: {y: block id}.
static func column(world_seed: int, x: int, z: int, h: int) -> Dictionary:
	var out := {}
	for v: Vein in _veins(world_seed, floori(float(x) / CELL), floori(float(z) / CELL)):
		if v.bottom > h - COVER:
			break  # (they come lowest first)
		var dx := x - v.x
		var dz := z - v.z
		if absi(dx) <= 2 and absi(dz) <= 2:
			for y in range(v.middle - 2, v.middle + 3):
				var far := sqrt(float(dx * dx + dz * dz + (y - v.middle) * (y - v.middle)))
				if y <= h - COVER and far <= v.wide - 0.7 * TerrainGenerator.roll(v.salt ^ (y * 613), x, z):
					out[y] = TerrainGenerator.IRON_ORE if v.iron else TerrainGenerator.COAL_ORE
	return out


class Vein:
	var bottom: int
	var salt: int
	var iron: bool
	var x: int
	var z: int
	var middle: int
	var wide: float


## All the veins under square (cx, cz) of CELL columns, the lowest first. S22-3: worked out once for the 100 columns of it.
static func _veins(world_seed: int, cx: int, cz: int) -> Array:
	var key := Vector4i(world_seed, cx, cz, -(TerrainGenerator.version * 8 + 1))
	var known: Variant = TerrainGenerator._recall(key)
	if known != null:
		return known
	var out: Array = []
	var bottom := LOWEST
	while bottom <= HIGHEST:
		var salt := world_seed ^ (0x51a7e000 + bottom * 7919)
		var r := TerrainGenerator.roll(salt, cx, cz)
		var iron := bottom + LAYER <= IRON_TOP and r >= 1.0 - IRON
		if iron or r < COAL:
			var spot := int(TerrainGenerator.roll(salt ^ 0x3b9, cx, cz) * 100000.0)
			var v := Vein.new()
			v.bottom = bottom
			v.salt = salt
			v.iron = iron
			v.x = cx * CELL + 2 + spot % 6
			v.z = cz * CELL + 2 + (spot / 6) % 6
			v.middle = bottom + 2 + (spot / 36) % 4
			v.wide = (1.5 if iron else 1.9) + float((spot / 144) % 5) * 0.12
			out.append(v)
		bottom += LAYER
	return TerrainGenerator._remember(key, out)
