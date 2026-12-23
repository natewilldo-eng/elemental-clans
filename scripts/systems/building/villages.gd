class_name Villages
extends RefCounted
## S5-12 (terrain version 8): small villages across the world, one to a Regions square, from the seed (pure
## functions). A village stands on ground levelled for it: a paved square round a well or a fountain, a home on
## each of its four sides, and a garden or a place of work at each corner. Its pieces are the hand-made
## structures in data/structures/village, turned and mirrored so that they open onto the square, laid together
## into one structure. Who lives there is VillagePeople's; the way each of them goes through the day is made
## here, as "npc_spot" markers with a route (NpcRoute).

const DIR := "village/"
## The ground is level this far from the middle (along x and z), then eases back to the land.
const FLAT := 23
const EASE := 45
const SIZE := 45
const MID := 22
## How far from the middle: a home's front row, a corner plot's middle, the ring people walk along.
const FRONT := 9
const PLOT := 15
const RING := 8
## No dark mist and no gloomwisps this near the middle.
const PEACE := 38.0
const FEWEST := 3
const MOST := 5

# (Not const: the terrain is made on many threads, which must never read a const list.)
static var STYLES: Dictionary = {
	"meadow": {"middle": "well", "pave": TerrainGenerator.PATH, "worn": TerrainGenerator.ROAD, "plots": ["garden", "hives", "yard", "garden"]},
	"highlands": {"middle": "well", "pave": TerrainGenerator.ROAD, "worn": TerrainGenerator.STONE, "plots": ["stones", "garden", "yard", "garden"]},
	"coast": {"middle": "fountain", "pave": TerrainGenerator.SEA_STONE, "worn": TerrainGenerator.PATH, "plots": ["racks", "garden", "racks", "yard"]},
	"ruinwood": {"middle": "fountain", "pave": TerrainGenerator.CITY_STONE, "worn": TerrainGenerator.MOSSY_CITY_STONE, "plots": ["garden", "stones", "hives", "yard"]},
}
## The sides (north, east, south, west) and the corners the plots stand at.
static var SIDES: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
static var CORNERS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]


## The way a village in `biome` is built (the woods of the Ancient Grove build as the meadow does).
static func style_of(biome: String) -> String:
	return biome if STYLES.has(biome) else "meadow"


## Every village within `reach` blocks of `pos` (x, z). None before version 8.
static func near(world_seed: int, pos: Vector2, reach: float) -> Array:
	return Regions.places_near(world_seed, pos, reach).filter(func(p: Dictionary) -> bool: return p.kind == Regions.VILLAGE and p.built)


## Ground `h` at x, z, levelled where a village stands.
static func levelled(world_seed: int, x: int, z: int, h: int) -> int:
	if TerrainGenerator.version < 8:
		return h
	var p := Regions.place_at(world_seed, x, z)
	if p.get("kind", "") != Regions.VILLAGE:
		return h
	var d := Vector2i(x, z) - (p.center as Vector2i)
	var out := maxi(absi(d.x), absi(d.y))
	if out >= EASE or (h < TerrainGenerator.SEA_LEVEL and out > FLAT):
		return h
	return roundi(lerpf(int(p.floor), h, smoothstep(FLAT, EASE, out)))


## How many people live in the village at `center`.
static func people_count(world_seed: int, center: Vector2i) -> int:
	return FEWEST + int(TerrainGenerator.roll(world_seed ^ 0x0f01c, center.x, center.y) * (MOST - FEWEST + 1))


## Where person `i` of a village in `biome` works: the kind of plot, or "square" for the fifth.
static func work_of(biome: String, i: int) -> String:
	return (STYLES[style_of(biome)].plots as Array)[i] if i < 4 else "square"


## The whole village `p` (a Regions place) as one structure, or null if its data is unusable.
static func build(world_seed: int, p: Dictionary) -> Structure:
	var style_id := style_of(p.biome)
	var style: Dictionary = STYLES[style_id]
	var c: Vector2i = p.center
	var salt := world_seed ^ 0x7111a6e
	var s := Structure.new()
	s.id = "village"
	s.name_key = "landmark.village"
	s.overlay = true
	var pieces: Array = []  # [structure, corner in the village]
	var middle := StructurePlacer.structure(DIR + str(style.middle))
	if middle == null:
		return null
	# The square, worn at its edges.
	for z in range(-7, 8):
		for x in range(-7, 8):
			var r := TerrainGenerator.roll(salt, c.x + x, c.y + z)
			if absi(x) + absi(z) <= 11 and (maxi(absi(x), absi(z)) < 7 or r < 0.7):
				s.blocks[Vector3i(MID + x, 0, MID + z)] = int(style.worn) if r > 0.45 and r < 0.6 else int(style.pave)
	pieces.append([middle, Vector2i(MID - 2, MID - 2)])
	var ways_in: Array = []  # by side: the points from the ring to inside the door, and the two places to rest
	for i in SIDES.size():
		var side: Vector2i = SIDES[i]
		var home := StructurePlacer.structure("%s%s_home_%s" % [DIR, style_id, "a" if TerrainGenerator.roll(salt ^ (i + 11), c.x, c.y) < 0.55 else "b"])
		if home == null:
			return null
		if TerrainGenerator.roll(salt ^ (i + 21), c.x, c.y) < 0.5:
			home = home.mirrored()
		home = _opening(home, -side)
		var size := Vector2i(home.size.x, home.size.z)
		var at := Vector2i(MID, MID) - size / 2
		if side.x != 0:  # its front row is FRONT from the middle, whichever way it faces
			at.x = MID + FRONT if side.x > 0 else MID - FRONT - size.x + 1
		else:
			at.y = MID + FRONT if side.y > 0 else MID - FRONT - size.y + 1
		pieces.append([home, at])
		var points: Array = [_point(side * RING)]
		var steps := home.markers_of("way_in")
		steps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
		for m in steps:
			points.append(_moved(m.pos, at))
		ways_in.append({"points": points, "rest": home.markers_of("rest").map(func(m: Dictionary) -> Array: return _moved(m.pos, at))})
	for i in CORNERS.size():
		var corner: Vector2i = CORNERS[i]
		var plot := StructurePlacer.structure(DIR + str((style.plots as Array)[i]))
		if plot == null:
			return null
		plot = _opening(plot, Vector2i(0, -corner.y))
		if corner.x > 0:
			plot = plot.mirrored()
		pieces.append([plot, Vector2i(MID, MID) + corner * PLOT - Vector2i(4, 4)])
	for piece: Array in pieces:
		var one: Structure = piece[0]
		for cell: Vector3i in one.blocks:
			s.blocks[cell + Vector3i(piece[1].x, 0, piece[1].y)] = one.blocks[cell]
	# Lanterns round the square.
	for corner: Vector2i in CORNERS:
		var at := Vector3i(MID + corner.x * 5, 1, MID + corner.y * 5)
		s.blocks[at] = BlockLibrary.FENCE
		s.blocks[at + Vector3i(0, 1, 0)] = BlockLibrary.FENCE
		s.blocks[at + Vector3i(0, 2, 0)] = BlockLibrary.LANTERN
	# Wildflowers on what is left of the grass (not on the sand of a beach).
	if style_id != "coast":
		for z in SIZE:
			for x in SIZE:
				var cell := Vector3i(x, 1, z)
				if not s.blocks.has(cell) and not s.blocks.has(cell + Vector3i.DOWN) and maxi(absi(x - MID), absi(z - MID)) > RING + 1 \
						and TerrainGenerator.roll(salt ^ 0x33, c.x + x, c.y + z) < 0.07:
					s.blocks[cell] = TerrainGenerator.FLOWER
					s.blocks[cell + Vector3i.DOWN] = TerrainGenerator.GRASS
	var top := 0
	for cell: Vector3i in s.blocks:
		top = maxi(top, cell.y)
	s.size = Vector3i(SIZE, top + 1, SIZE)
	for i in people_count(world_seed, c):
		s.markers.append({"type": "npc_spot", "id": "person%d" % i, "villager": i, "pos": Vector3i(MID, 1, MID),
			"route": _day(salt, c, i, ways_in[i % 4])})
	return s


## `piece`, made opening towards +z, turned to open towards `way`.
static func _opening(piece: Structure, way: Vector2i) -> Structure:
	if way == Vector2i(0, 1):
		return piece
	if way == Vector2i(1, 0):
		return piece.turned()
	if way == Vector2i(-1, 0):
		return piece.turned().mirrored()
	return piece.turned().mirrored().turned()


static func _moved(pos: Vector3i, at: Vector2i) -> Array:
	return [pos.x + at.x, pos.y, pos.z + at.y]


## The point `from_middle` on the village's ground.
static func _point(from_middle: Vector2i) -> Array:
	return [MID + from_middle.x, 1, MID + from_middle.y]


## The day of person `i`, whose home is entered by `way_in`: to work in the morning, to the square at noon and
## in the evening, home at night.
static func _day(salt: int, c: Vector2i, i: int, way_in: Dictionary) -> Array:
	var side: Vector2i = SIDES[i % 4]
	var into: Array = (way_in.points as Array).duplicate()
	into.append((way_in.rest as Array)[1 if i >= 4 else 0])
	var out := into.duplicate()
	out.reverse()
	var to_work: Array = []  # from the ring in front of home
	if i < 4:
		var corner: Vector2i = CORNERS[i]  # (the corner before this side, going round: no way crosses another home)
		var turn := Vector2i(corner.x * RING, corner.y * RING)
		to_work = [_point(turn), _point(Vector2i(corner.x * PLOT, turn.y)), _point(corner * PLOT)]
	else:
		to_work = [_point(side * 6), _point(side * 6 + Vector2i(3, 0))]
	var front := _point(side * RING)
	var by_well := _point(side * 4)
	var there: Array = [front] + to_work
	var back := there.duplicate()
	back.reverse()
	var late := TerrainGenerator.roll(salt ^ 0x55, c.x + i, c.y) * 0.8
	return [
		{"leave": 6.4 + late, "path": out + to_work},
		{"leave": 11.8 + late * 0.5, "path": back + [by_well]},
		{"leave": 13.6 + late * 0.5, "path": [by_well] + there},
		{"leave": 17.4 + late * 0.5, "path": back + [by_well]},
		{"leave": 20.6 + late, "path": [by_well] + into},
	]
