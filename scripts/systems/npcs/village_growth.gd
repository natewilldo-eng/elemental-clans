class_name VillageGrowth
extends RefCounted
## S9-5: a village that grows: one building after another, asked for on a board in its square, paid for by the players
## together, raised by the villagers block by block, and somebody new living in each (data/village_growth.json). Pure functions,
## the same on every PC from the seed, the village and the place chosen for the building; VillageSync is the host doing it. The
## buildings are world edits, never terrain. Main thread only.

const DIR := "village_new/"
## There is room for this many buildings behind the first houses: two on each side.
const SITES := 8
## How far from the middle a new building's front row is, and how far to the side its door.
const FRONT := 23
const ASIDE := 8
## The ground may be this much lower or higher than the village where one is built.
const FILL := 7
const CUT := 6
## Air is made this high over a building's ground, at least.
const HEADROOM := 9
## The first newcomer is person number this in their village (those before live there from the start).
const FIRST := 10
## Where the board may stand, from the middle: the first of these that is free. And which way it looks.
const BOARD_SPOTS: Array[Vector3i] = [Vector3i(-3, 1, 3), Vector3i(3, 1, -3), Vector3i(-7, 1, 6), Vector3i(7, 1, -6), Vector3i(-6, 1, 7)]
const BOARD := BlockLibrary.SIGN + 3

## What a style builds with instead of stone bricks, their stairs and slabs.
const STYLE := {
	"coast": {BlockLibrary.STONE_BRICKS: TerrainGenerator.SEA_STONE, BlockLibrary.STONE_STAIRS: BlockLibrary.SEA_STAIRS, BlockLibrary.STONE_SLAB: BlockLibrary.SEA_SLAB, TerrainGenerator.LOG: TerrainGenerator.PINE_LOG},
	"ruinwood": {BlockLibrary.STONE_BRICKS: TerrainGenerator.CITY_STONE, BlockLibrary.STONE_STAIRS: BlockLibrary.CITY_STAIRS, BlockLibrary.STONE_SLAB: BlockLibrary.CITY_SLAB},
	"highlands": {BlockLibrary.STONE_STAIRS: BlockLibrary.PLANK_STAIRS, BlockLibrary.STONE_SLAB: BlockLibrary.PLANK_SLAB},
}
## What may be cleared away or built over: what grows and lies about, never anything made.
const WILD: Array[int] = [TerrainGenerator.AIR, TerrainGenerator.GRASS, TerrainGenerator.DIRT, TerrainGenerator.STONE, TerrainGenerator.LOG, TerrainGenerator.LEAVES,
	TerrainGenerator.FLOWER, TerrainGenerator.BIRCH_LOG, TerrainGenerator.BIRCH_LEAVES, TerrainGenerator.PINE_LOG, TerrainGenerator.PINE_NEEDLES, TerrainGenerator.ELDER_LOG,
	TerrainGenerator.ELDER_LEAVES, TerrainGenerator.MOSS, TerrainGenerator.FERN, TerrainGenerator.GLOWCAP, TerrainGenerator.SNOW, TerrainGenerator.SKYSTONE,
	TerrainGenerator.WATER, TerrainGenerator.SURF, TerrainGenerator.SEA_STONE, TerrainGenerator.SHELL_SAND, TerrainGenerator.BEACH_GRASS, TerrainGenerator.TALL_GRASS, TerrainGenerator.REEDS,
	TerrainGenerator.BUSH, TerrainGenerator.BERRY_BUSH, TerrainGenerator.RIPE_BERRY_BUSH, TerrainGenerator.WATER_LILY, TerrainGenerator.SEA_GLASS, TerrainGenerator.COAL_ORE,
	TerrainGenerator.IRON_ORE, BlockLibrary.SAND, TerrainGenerator.DRIFTWOOD, TerrainGenerator.DRIFTWOOD + 1, TerrainGenerator.FALLEN_LOG, TerrainGenerator.FALLEN_LOG + 1]

## Loose stones of an old ruin may be cleared away too, if there are no more than RUBBLE_MOST of them.
const RUBBLE: Array[int] = [TerrainGenerator.CITY_STONE, TerrainGenerator.MOSSY_CITY_STONE, TerrainGenerator.ROAD,
	TerrainGenerator.VINES, TerrainGenerator.VINES + 1, TerrainGenerator.VINES + 2, TerrainGenerator.VINES + 3]
const RUBBLE_MOST := 60

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file("res://data/village_growth.json")
		if d is Dictionary:
			_data = d
		else:
			push_error("VillageGrowth: cannot read data/village_growth.json")
			_data = {"steps": [], "rest": 1.0}
	return _data


static func steps() -> Array:
	return data().steps


## What building `n` takes: {item: count}.
static func needs(n: int) -> Dictionary:
	var out := {}
	if n >= 0 and n < steps().size():
		for item: String in steps()[n].needs:
			out[item] = int(steps()[n].needs[item])
	return out


## True once `given` {item: count} is all that building `n` takes.
static func is_paid(n: int, given: Dictionary) -> bool:
	var all := needs(n)
	return not all.is_empty() and all.keys().all(func(item: String) -> bool: return int(given.get(item, 0)) >= all[item])


## The side of the village that place `site` (0 to SITES - 1) is behind, and which way along it the door is.
static func side_of(site: int) -> Vector2i:
	return Villages.SIDES[site % 4]


static func along(site: int) -> Vector2i:
	var side := side_of(site)
	return Vector2i(-side.y, side.x) * (1 if site < 4 else -1)


## Building `n` of the village `p` (a Regions place) at `site`: {structure (turned into place), at: its corner in the world}, or {}.
static func building(world_seed: int, p: Dictionary, n: int, site: int) -> Dictionary:
	if n < 0 or n >= steps().size() or site < 0 or site >= SITES:
		return {}
	var style := Villages.style_of(p.biome)
	var what: String = steps()[n].build
	var c: Vector2i = p.center
	var made := StructurePlacer.structure("%s%s_home_%s" % [Villages.DIR, style, "a" if TerrainGenerator.roll(world_seed ^ 0x6209, c.x, c.y) < 0.5 else "b"]) if what == "home" \
		else StructurePlacer.structure(DIR + what)
	if made == null:
		return {}
	var side := side_of(site)
	var s := Villages._opening(made, -side)
	if what != "home":
		s = _in_style(s, style)
	var size := Vector2i(s.size.x, s.size.z)
	var at := along(site) * ASIDE - size / 2
	if side.x != 0:
		at.x = FRONT if side.x > 0 else -FRONT - size.x + 1
	else:
		at.y = FRONT if side.y > 0 else -FRONT - size.y + 1
	return {"structure": s, "at": Vector3i(c.x + at.x, int(p.floor), c.y + at.y)}


static func _in_style(as_made: Structure, style: String) -> Structure:
	var s := as_made.mirrored().mirrored()  # (a copy: the one that was loaded is shared)
	var swap: Dictionary = STYLE.get(style, {})
	for cell: Vector3i in s.blocks:
		var id: int = s.blocks[cell]
		var start := BlockLibrary.run_start(id)
		if swap.has(start):
			s.blocks[cell] = int(swap[start]) + id - start
	return s


## Everything there is to do for building `n` at `site`, in order: [[cell, block], ...]: the ground is cleared from the top down, a way
## laid from the square, and the building raised from the ground up. `made_at`: Callable(cell) -> int, what the seed puts there.
static func plan(world_seed: int, p: Dictionary, n: int, site: int, made_at: Callable) -> Array:
	var b := building(world_seed, p, n, site)
	if b.is_empty():
		return []
	var s: Structure = b.structure
	var o: Vector3i = b.at
	var out := clearing(s, o, made_at)
	# The way: three wide, from the ring to the doorstep.
	var pave: int = Villages.STYLES[Villages.style_of(p.biome)].pave
	var side := side_of(site)
	var across := along(site)
	var worn: int = Villages.STYLES[Villages.style_of(p.biome)].worn
	for d in range(Villages.RING, FRONT):
		for w in [-1, 0, 1]:
			var flat := side * d + across * (ASIDE + int(w))
			var cell := Vector3i(int(p.center.x) + flat.x, int(p.floor), int(p.center.y) + flat.y)
			if TerrainGenerator.roll(world_seed ^ 0x9a7e, cell.x, cell.z) < (0.98 if w == 0 else 0.72):
				if made_at.call(cell + Vector3i.UP) == TerrainGenerator.FLOWER:
					out.append([cell + Vector3i.UP, TerrainGenerator.AIR])
				out.append([cell, worn if TerrainGenerator.roll(world_seed ^ 0x9a7f, cell.x, cell.z) < 0.15 else pave])
	out.append_array(raising(s, o, made_at))
	return out


## What has to go so that `s` can stand at `o`, from the top down: [[cell, AIR], ...] (and what is left of the trees that stood there).
static func clearing(s: Structure, o: Vector3i, made_at: Callable) -> Array:
	var clear := {}
	var trunks := {}
	for x in range(-1, s.size.x + 1):
		for z in range(-1, s.size.z + 1):
			for y in range(1, maxi(s.size.y + 1, HEADROOM)):
				var cell := o + Vector3i(x, y, z)
				var id: int = made_at.call(cell)
				if id != TerrainGenerator.AIR:
					clear[cell] = true
					if TreeFaller.is_trunk(id):
						trunks[Vector2i(cell.x, cell.z)] = true
	for t: Vector2i in trunks:  # (and what is left of the trees that stood there)
		for x in range(-3, 4):
			for z in range(-3, 4):
				for y in range(1, 20):
					var cell := Vector3i(t.x + x, o.y + y, t.y + z)
					var id: int = made_at.call(cell)
					if BlockLibrary.is_leaves(id) or (TreeFaller.is_trunk(id) and trunks.has(Vector2i(cell.x, cell.z))):
						clear[cell] = true
	var out: Array = []
	for cell: Vector3i in clear:
		if not s.blocks.has(cell - o):
			out.append([cell, TerrainGenerator.AIR])
	out.sort_custom(func(a: Array, c: Array) -> bool: return a[0].y > c[0].y)
	return out


## The blocks of `s` at `o`, from the ground up, with ground under it where the land falls away: [[cell, block], ...].
static func raising(s: Structure, o: Vector3i, made_at: Callable) -> Array:
	var out: Array = []
	# The ground under it, where the land falls away.
	for x in s.size.x:
		for z in s.size.z:
			var low := o + Vector3i(x, -1, z)
			while low.y > o.y - FILL - 2 and not _holds(made_at.call(low)):
				out.append([low, TerrainGenerator.STONE])
				low += Vector3i.DOWN
			if not s.blocks.has(Vector3i(x, 0, z)) and not _holds(made_at.call(o + Vector3i(x, 0, z))):
				out.append([o + Vector3i(x, 0, z), TerrainGenerator.GRASS])
	var cells := s.blocks.keys()
	cells.sort_custom(func(a: Vector3i, c: Vector3i) -> bool:
		return a.y < c.y or (a.y == c.y and (a.z < c.z or (a.z == c.z and a.x < c.x))))
	for cell: Vector3i in cells:
		out.append([o + cell, int(s.blocks[cell])])
	return out


static func _holds(id: int) -> bool:
	return not BlockLibrary.walk_through(id)


## True if there is room at `site`: nothing made or built is there, and the ground is about as high as the village.
## `edited`: Callable(cell) -> bool, whether anybody has changed that cell.
static func has_room(world_seed: int, p: Dictionary, n: int, site: int, made_at: Callable, edited: Callable) -> bool:
	var b := building(world_seed, p, n, site)
	if b.is_empty():
		return false
	var s: Structure = b.structure
	var o: Vector3i = b.at
	var rubble := 0
	for x in range(-1, s.size.x + 1):
		for z in range(-1, s.size.z + 1):
			var h := TerrainGenerator.height_at(world_seed, o.x + x, o.z + z)
			if h < o.y - FILL or h > o.y + CUT:
				return false
			for y in range(-1, HEADROOM):
				var cell := o + Vector3i(x, y, z)
				var id: int = made_at.call(cell)
				if id in RUBBLE:
					rubble += 1
				if edited.call(cell) or rubble > RUBBLE_MOST or not (id in WILD or id in RUBBLE):
					return false
	return true


## The day of the newcomer in building `n` at `site`: at work, by the well at noon and in the evening, home at night.
static func route(world_seed: int, p: Dictionary, n: int, site: int) -> NpcRoute:
	var b := building(world_seed, p, n, site)
	if b.is_empty():
		return null
	var s: Structure = b.structure
	var from_corner: Vector3i = b.at - Vector3i(p.center.x, p.floor, p.center.y)
	var spot := func(m: Dictionary) -> Array:
		var at: Vector3i = m.pos + from_corner
		return [at.x, at.y, at.z]
	var flat := func(v: Vector2i) -> Array: return [v.x, 1, v.y]
	var side := side_of(site)
	var across := along(site)
	var doorway := s.markers_of("way_in")
	doorway.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return str(a.id) < str(c.id))
	var way_in: Array = [flat.call(side * Villages.RING + across * ASIDE), flat.call(side * (FRONT - 1) + across * ASIDE)] + doorway.map(spot)
	var works := s.markers_of("work")
	var rest: Array = spot.call(s.markers_of("rest")[0])
	var work: Array = spot.call(works[0]) if not works.is_empty() else spot.call(doorway.back())
	var to_work: Array = way_in + [work]
	var home: Array = way_in + [rest]
	var out := func(way: Array) -> Array:
		var back := way.duplicate()
		back.reverse()
		return back
	var by_well: Array = flat.call(side * 7 + across * 4)
	var late := TerrainGenerator.roll(world_seed ^ 0x57, p.center.x + n, p.center.y) * 0.8
	return NpcRoute.from_marker({"route": [
		{"leave": 6.4 + late, "path": [rest, spot.call(doorway.back()), work]},
		{"leave": 11.7 + late * 0.5, "path": out.call(to_work) + [by_well]},
		{"leave": 13.5 + late * 0.5, "path": [by_well] + to_work},
		{"leave": 17.3 + late * 0.5, "path": out.call(to_work) + [by_well]},
		{"leave": 20.4 + late, "path": [by_well] + home},
	]}, Vector3(p.center.x, p.floor, p.center.y) + Vector3(0.5, 0, 0.5))


## Who moves into building `n` (as VillagePeople.people gives them); `people`: who lives there from the start.
static func newcomer(world_seed: int, p: Dictionary, n: int, people: Array[Dictionary]) -> Dictionary:
	var taken: Array[String] = []
	for one in people:
		taken.append_array([str(one.display_name).get_slice(" ", 0), str(one.manner)])
	for before in n:  # (nobody is called as another newcomer is, nor just like them)
		VillagePeople._untaken(VillagePeople.manners().keys(), taken, world_seed, p.center, (FIRST + before + 1) * 40 + 9)
		VillagePeople._untaken(VillagePeople.data().given, taken, world_seed, p.center, (FIRST + before + 1) * 40)
	var out := VillagePeople.person(world_seed, p, FIRST + n, str(steps()[n].work), taken, VillagePeople.places_known(world_seed, p))
	VillagePeople.among(out, VillagePeople.first_names(people))
	return out
