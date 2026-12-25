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
const COVER := 5
## How often a box has coal, and iron (below IRON_TOP).
const COAL := 0.42
const IRON := 0.3
const IRON_TOP := 14


## The ore in column x, z, whose ground is at `h`: {y: block id}.
static func column(world_seed: int, x: int, z: int, h: int) -> Dictionary:
	var out := {}
	var cx := floori(float(x) / CELL)
	var cz := floori(float(z) / CELL)
	var bottom := LOWEST
	while bottom <= h - COVER:
		var salt := world_seed ^ (0x51a7e000 + bottom * 7919)
		var r := TerrainGenerator.roll(salt, cx, cz)
		var iron := bottom + LAYER <= IRON_TOP and r >= 1.0 - IRON
		if iron or r < COAL:
			var spot := int(TerrainGenerator.roll(salt ^ 0x3b9, cx, cz) * 100000.0)
			var dx := x - (cx * CELL + 2 + spot % 6)
			var dz := z - (cz * CELL + 2 + (spot / 6) % 6)
			if absi(dx) <= 2 and absi(dz) <= 2:
				var middle := bottom + 2 + (spot / 36) % 4
				var wide := (1.5 if iron else 1.9) + float((spot / 144) % 5) * 0.12
				for y in range(middle - 2, middle + 3):
					var far := sqrt(float(dx * dx + dz * dz + (y - middle) * (y - middle)))
					if y <= h - COVER and far <= wide - 0.7 * TerrainGenerator.roll(salt ^ (y * 613), x, z):
						out[y] = TerrainGenerator.IRON_ORE if iron else TerrainGenerator.COAL_ORE
		bottom += LAYER
	return out
