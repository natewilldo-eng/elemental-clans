class_name Sprouting
extends RefCounted
## S15-6: what a right click with a Sprout Charm makes grow (the charm is spent): a crop or berry bush ripens, with those
## around it; a vine grows to its full length; bare ground turns green and flowers. A sapling becomes a tree: SaplingGrower
## does that. Pure functions; BuildingController (host) makes the edits. `block_at`: Callable(cell: Vector3i) -> int.

const CHARM := "sprout_charm"
## How far around it reaches (blocks to each side; one up and down), and how much of free ground gets something to grow.
const REACH := 2
const SPREAD := 0.5
## What grows on the ground by itself: a click on it means the ground under it.
const TUFTS := [TerrainGenerator.TALL_GRASS, TerrainGenerator.FERN, TerrainGenerator.FLOWER]


## True if a charm may do something to block `id` (whether it does depends on what is around: growth).
static func may(id: int) -> bool:
	return BlockLibrary.SAPLING_KINDS.has(id) or (Farming.is_crop(id) and not Farming.is_ripe(id)) or Farming.is_farmland(id) \
		or id in [TerrainGenerator.BERRY_BUSH, TerrainGenerator.CACTUS] or BlockLibrary.is_vine(id) or id in BlockLibrary.SOIL or id in TUFTS


## What changes around `cell`: {cell: the block it becomes}, or {} (also for a sapling).
static func growth(cell: Vector3i, block_at: Callable) -> Dictionary:
	var id: int = block_at.call(cell)
	if Farming.is_farmland(id) or Farming.is_crop(id) or id == TerrainGenerator.BERRY_BUSH:
		return _ripen(cell + Vector3i.UP if Farming.is_farmland(id) else cell, block_at)
	if id == TerrainGenerator.CACTUS:
		return _cactus(cell, block_at)
	if BlockLibrary.is_vine(id):
		return _hang(cell, id, block_at)
	if id in BlockLibrary.SOIL or id in TUFTS:
		return _green(cell if id in BlockLibrary.SOIL else cell + Vector3i.DOWN, block_at)
	return {}


## S27-5: to its full height, with fruit on it.
static func _cactus(cell: Vector3i, block_at: Callable) -> Dictionary:
	var out := {}
	while int(block_at.call(cell + Vector3i.UP)) == TerrainGenerator.CACTUS:
		cell += Vector3i.UP
	var there := func(at: Vector3i) -> int: return out.get(at, block_at.call(at))
	for i in PlantGrower.CACTUS_HIGH:
		var next := PlantGrower.cactus_grows(cell, there)
		if next.is_empty():
			break
		out[next.at] = next.id
		cell = next.at
	return out


static func _ripen(cell: Vector3i, block_at: Callable) -> Dictionary:
	var out := {}
	for at in _around(cell):
		var id: int = block_at.call(at)
		if id == TerrainGenerator.BERRY_BUSH:
			out[at] = TerrainGenerator.RIPE_BERRY_BUSH
		elif Farming.is_crop(id) and not Farming.is_ripe(id):
			out[at] = Farming.seed_of(id) + Farming.STAGES - 1
	return out


## A vine as long as PlantGrower would let it grow, down its wall.
static func _hang(cell: Vector3i, id: int, block_at: Callable) -> Dictionary:
	var out := {}
	var length := 1
	while length < PlantGrower.VINE_LENGTH and BlockLibrary.is_vine(block_at.call(cell + Vector3i(0, length, 0))):
		length += 1
	var at := cell + Vector3i.DOWN
	while length < PlantGrower.VINE_LENGTH and BlockLibrary.is_vine(block_at.call(at)):
		at += Vector3i.DOWN
		length += 1
	var wall: Vector3i = BlockLibrary.DIRS[BlockLibrary.way_of(id)]
	while length < PlantGrower.VINE_LENGTH and block_at.call(at) == TerrainGenerator.AIR and BuildingController.is_solid(block_at.call(at + wall)):
		out[at] = id
		at += Vector3i.DOWN
		length += 1
	return out


static func _green(cell: Vector3i, block_at: Callable) -> Dictionary:
	var out := {}
	for at in _around(cell):
		var id: int = block_at.call(at)
		if not id in BlockLibrary.SOIL:
			continue
		var over: int = block_at.call(at + Vector3i.UP)
		if id == TerrainGenerator.DIRT and BlockLibrary.walk_through(over) and not BlockLibrary.is_water(over):
			out[at] = TerrainGenerator.GRASS
		var roll := TerrainGenerator.roll(at.x, at.y, at.z)
		if over == TerrainGenerator.AIR and (roll < SPREAD or at == cell):
			out[at + Vector3i.UP] = TerrainGenerator.FERN if id == TerrainGenerator.MOSS \
				else TerrainGenerator.FLOWER if roll < SPREAD * 0.6 or at == cell else TerrainGenerator.TALL_GRASS
	return out


static func _around(cell: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for y: int in [0, 1, -1]:
		for x in range(-REACH, REACH + 1):
			for z in range(-REACH, REACH + 1):
				out.append(cell + Vector3i(x, y, z))
	return out
