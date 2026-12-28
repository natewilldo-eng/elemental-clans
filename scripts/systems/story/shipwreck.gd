class_name Shipwreck
extends RefCounted
## S18-5: what is left of the Mist Captain's ship once he has been beaten: where on the shore below the lighthouse it comes to
## lie, and the blocks it takes (data/structures/story/wreck.json, added as world edits, once). Pure functions; where() is slow,
## for a worker thread.

const ID := "story/wreck"
## How far from the lamp it may lie, how uneven the ground under it may be, and how high above the sea.
const NEAREST := 22.0
const FARTHEST := 120.0
const ROUGH := 4
const HIGHEST := 14
const CHOICES := 6


static func placement(origin: Vector3i, turned: bool) -> StructurePlacer.Placement:
	var p := StructurePlacer.Placement.new()
	p.id = ID
	p.structure = StructurePlacer.structure(ID)
	if turned:
		p.structure = p.structure.turned()
	p.origin = origin
	return p


## The best places for it around the lamp at `lamp`, best first: [[origin, turned], ...]. Near the sea and near the lamp, on ground that
## is dry and level enough, with nothing standing there but what grows.
static func where(world_seed: int, lamp: Vector3i) -> Array:
	var size := StructurePlacer.structure(ID).size
	var heights := {}
	var height := func(x: int, z: int) -> int:
		var at := Vector2i(x, z)
		if not heights.has(at):
			heights[at] = TerrainGenerator.height_at(world_seed, x, z)
		return heights[at]
	var found: Array = []
	var r := NEAREST
	while r <= FARTHEST:
		var ways := int(r * 0.7)
		for i in ways:
			var a := TAU * i / ways
			# (on a grid of four, so that heights are asked for once)
			var mid := Vector2i(roundi((lamp.x + sin(a) * r) / 4.0) * 4, roundi((lamp.z + cos(a) * r) / 4.0) * 4)
			var here: int = height.call(mid.x, mid.y)
			if here < TerrainGenerator.SEA_LEVEL or here > TerrainGenerator.SEA_LEVEL + HIGHEST:
				continue
			for turned: bool in [false, true]:
				var half := Vector2i(12, 8) if turned else Vector2i(8, 12)
				var lo := here
				var hi := here
				for x in range(-half.x, half.x + 1, 4):
					for z in range(-half.y, half.y + 1, 4):
						var h: int = height.call(mid.x + x, mid.y + z)
						lo = mini(lo, h)
						hi = maxi(hi, h)
				if lo < TerrainGenerator.SEA_LEVEL or hi - lo > ROUGH:
					continue
				var wet := 0
				for way: Vector2i in [Vector2i(20, 0), Vector2i(-20, 0), Vector2i(0, 20), Vector2i(0, -20)]:
					if height.call(mid.x + way.x, mid.y + way.y) < TerrainGenerator.SEA_LEVEL:
						wet += 1
				var ground := TerrainGenerator.block_at(world_seed, mid.x, here, mid.y)
				var beach := 0.0 if ground == TerrainGenerator.SAND or ground == TerrainGenerator.SHELL_SAND else 25.0
				found.append([beach + (lo - TerrainGenerator.SEA_LEVEL) * 3.0 + (hi - lo) * 4.0 + r * 0.25 - mini(wet, 2) * 15.0, mid, turned])
		r += 6.0
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array = []
	for f: Array in found:
		if out.size() >= CHOICES:
			break
		var o: Variant = _fit(world_seed, f[1], f[2], size)
		if o != null and not out.has([o, f[2]]):
			out.append([o, f[2]])
	return out


## Where its corner goes with its middle at `mid`, every column looked at, or null if it does not fit there after all.
static func _fit(world_seed: int, mid: Vector2i, turned: bool, size: Vector3i) -> Variant:
	var w := size.z if turned else size.x
	var d := size.x if turned else size.z
	var from := mid - Vector2i(w / 2, d / 2)
	var lo := 1 << 30
	var hi := -(1 << 30)
	for x in range(-1, w + 1):
		for z in range(-1, d + 1):
			var h := TerrainGenerator.height_at(world_seed, from.x + x, from.y + z)
			lo = mini(lo, h)
			hi = maxi(hi, h)
	if lo < TerrainGenerator.SEA_LEVEL or hi - lo > ROUGH:
		return null
	for x in range(0, w, 2):
		for z in range(0, d, 2):
			for y in [hi + 1, hi + 2, hi + 4, hi + 7]:
				var id := TerrainGenerator.block_at(world_seed, from.x + x, y, from.y + z)
				if id != TerrainGenerator.AIR and not BlockLibrary.walk_through(id) and not TreeFaller.is_trunk(id) and not BlockLibrary.is_leaves(id):
					return null  # (somebody's house, a bridge, rock hanging over)
	return Vector3i(from.x, lo - 1, from.y)  # (it has dug itself in)


## The edits that put it there: [[cell, block], ...]: first what grows there goes, then the hull. The ground stays as it is but for
## what is inside.
static func steps(p: StructurePlacer.Placement, made_at: Callable) -> Array:
	var s := p.structure
	var out: Array = VillageGrowth.clearing(s, p.origin, made_at).filter(func(e: Array) -> bool:
		var id: int = made_at.call(e[0])
		return BlockLibrary.walk_through(id) or TreeFaller.is_trunk(id) or BlockLibrary.is_leaves(id))
	for cell: Vector3i in s.carve:
		out.append([p.origin + cell, TerrainGenerator.AIR])
	var cells := s.blocks.keys()
	cells.sort_custom(func(a: Vector3i, c: Vector3i) -> bool: return a.y < c.y)
	for cell: Vector3i in cells:
		out.append([p.origin + cell, int(s.blocks[cell])])
	return out
