class_name Airfield
extends RefCounted
## S20-3: Larkfield, the abandoned airfield of the second chapter (docs/AIRFIELD.md): where in the world it lies (open, level land that nobody
## has found or built near), where everything on it stands, and the rules of the three jobs there. Pure functions: from the seed, and the
## place and way that the host has chosen (AirfieldSync).
##
##   Airfield.choose(seed, changed, avoid)  -> {} or {"at": Vector2i, "turn": 0 | 1}
##   Airfield.plan(seed, at, turn)          -> {center: Vector2, y, turn, pieces: {name: Placement}}
##
## The land's shape never changes: the host adds it all as world edits, once. Both can take a while: ask on a worker thread.

const PATH := "res://data/story/airfield.json"
## Half of the level land it takes: along the strip, and across.
const HALF := Vector2i(48, 21)
## The land under it may vary by this much: better first, and at most.
static var ROUGH: Array[int] = [8]
const NEAREST := 300.0
const FARTHEST := 1500.0
const RING := 30.0
const BESIDE := 30.0
## So far from anything built or found, and from other places of the world.
const CLEAR := 150.0
## Nobody has changed anything this near (squares of 32 blocks), nor this much in any square within CLEAR.
const UNTOUCHED := 2
const LIVED_IN := 60
const PLACES_CLEAR := 95.0
## The old cities lie on the levellest land of all: it may come this near to the middle of one.
const CITY_CLEAR := 110.0
## How far its golden grass reaches, and fades out over the last EDGE of it.
const RADIUS := 150.0
const EDGE := 60.0
## The kites hang this high over the strip; planes stay under them until they are down.
const KITES := 26.0
const UNDER_KITES := 13.0

## The pieces: name -> [structure, along, across, which way its front looks (1: up the numbers across), at the strip's own height].
static var PIECES: Dictionary = {
	"strip": ["airfield/strip", 0, -1, 1, true],
	"hangar_door": ["airfield/hangar", -27, -11, 1, true],
	"hangar_mast": ["airfield/hangar", 0, -11, 1, true],
	"hangar_wires": ["airfield/hangar", 27, -11, 1, true],
	"shed": ["airfield/shed", 34, 12, -1, false],
	"tower": ["airfield/tower", 8, 14, -1, false],
	"hut": ["airfield/hut", -30, 13, -1, false],
	"mast": ["airfield/mast", 46, -14, 1, false],
	"anchor_0": ["airfield/anchor", -14, 16, -1, false],
	"anchor_1": ["airfield/anchor", -42, -18, 1, false],
	"anchor_2": ["airfield/anchor", 20, 18, -1, false],
}
static var JOBS: Array[String] = ["door", "mast", "wires"]
## Which plane stands where: [piece, marker, the job that opens it ("": none)].
static var PLANES: Array[Array] = [["strip", "first", ""], ["hangar_door", "a", "door"], ["hangar_door", "b", "door"], ["hangar_mast", "a", "mast"], ["hangar_mast", "b", "mast"],
	["hangar_wires", "a", "wires"]]

# The great door: two winches. A winch held winds up; let go it runs back, faster when there are enough people to hold both.
const WIND := 0.2
const SLIP_ALONE := 0.035
const SLIP := 0.25
const WOUND_ALONE := 0.65
const WOUND := 0.95
# The signal mast: four flags of six kinds.
const DRUMS := 4
const SIGNS := 6
# The wires: a brake holds this long after it is let go, and the pin takes this many blows.
const ANCHORS := 3
const BRAKE_ALONE := 9.0
const BRAKE := 0.8
const BLOWS := 5

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary:
			_data = d
		else:
			push_error("Airfield: cannot read %s" % PATH)
	return _data


## From along and across the strip to the world, round `at`.
static func out(at: Vector2i, turn: int, along: int, across: int) -> Vector2i:
	return at + (Vector2i(along, across) if turn == 0 else Vector2i(-across, along))


## `changed`: the cells anybody has edited; `avoid`: Vector3 (x, z, radius) of what is too near. `stop.now` true: give up.
## The nearest good place to `home` is taken.
static func choose(world_seed: int, changed: Array, avoid: Array, stop: Dictionary = {}, home: Vector2i = Vector2i.ZERO) -> Dictionary:
	var used := {}  # squares of 32 blocks with edits: how many
	for c: Vector3i in changed:
		var square := Vector2i(floori(c.x / 32.0), floori(c.z / 32.0))
		used[square] = int(used.get(square, 0)) + 1
	for rough in ROUGH:
		var r := NEAREST
		while r < FARTHEST:
			var n := maxi(1, int(TAU * r / BESIDE))
			for k in n:
				if stop.get("now", false):
					return {}
				var at := home + Vector2i(Vector2.from_angle(TAU * k / n + 0.7) * r)
				for turn in 2:
					if _is_level(world_seed, at, turn, rough) and _is_free(world_seed, at, turn, used, avoid) and is_dry(world_seed, at, turn):
						return {"at": at, "turn": turn}
			r += RING
	return {}


static func _is_level(world_seed: int, at: Vector2i, turn: int, rough: int) -> bool:
	var lo := 1 << 30
	var hi := -(1 << 30)
	for step: int in [24, 8]:  # (roughly first: that rules most places out)
		for a in range(-HALF.x, HALF.x + 1, step):
			for b in range(-HALF.y, HALF.y + 1, mini(step, 14)):
				var p := out(at, turn, a, b)
				var h := TerrainGenerator.height_at(world_seed, p.x, p.y)
				lo = mini(lo, h)
				hi = maxi(hi, h)
				if h <= TerrainGenerator.SEA_LEVEL + 1 or hi - lo > rough:
					return false
	return true


static func is_dry(world_seed: int, at: Vector2i, turn: int) -> bool:
	for a in range(-HALF.x, HALF.x + 1, 6):
		for b in range(-HALF.y, HALF.y + 1, 6):
			var p := out(at, turn, a, b)
			if TerrainGenerator.is_wet(world_seed, p.x, p.y):
				return false
	return true


static func _is_free(world_seed: int, at: Vector2i, turn: int, used: Dictionary, avoid: Array) -> bool:
	var c := Vector2(at)
	for a: Vector3 in avoid:
		if c.distance_to(Vector2(a.x, a.y)) < a.z:
			return false
	var reach := ceili(CLEAR / 32.0)
	var here := Vector2i((c / 32.0).floor())
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			var edits: int = used.get(here + Vector2i(x, z), 0)
			if edits >= LIVED_IN or (edits > 0 and maxi(absi(x), absi(z)) <= UNTOUCHED):
				return false
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		if Vector2(p.center().x, p.center().z).distance_to(c) < CLEAR:
			return false
	if not Regions.places_near(world_seed, c, PLACES_CLEAR).is_empty() or not Ruins.hearts_near(world_seed, c, CITY_CLEAR).is_empty() \
			or not Mazes.near(world_seed, c, 80.0).is_empty() or not Caves.near(world_seed, c, 85.0).is_empty() or not DeepWays.near(world_seed, c, 70.0).is_empty() or not SkyIslands.near(world_seed, c, 90.0).is_empty():
		return false
	return TerrainGenerator.biome_at(world_seed, at.x, at.y) not in ["ruinwood", "highlands", "lightspire", "hoarfell", "sandhallow"]


## The cells of every tree that stands on the field, from the top down: an airfield has none.
static func trees(world_seed: int, at: Vector2i, turn: int) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	var half := HALF if turn == 0 else Vector2i(HALF.y, HALF.x)
	for giant: bool in [false, true]:
		var size := TerrainGenerator.GIANT_CELL if giant else TerrainGenerator.TREE_CELL
		for cz in range(floori(float(at.y - half.y) / size), floori(float(at.y + half.y) / size) + 1):
			for cx in range(floori(float(at.x - half.x) / size), floori(float(at.x + half.x) / size) + 1):
				_tree_cells(TerrainGenerator.giant_in_cell(world_seed, cx, cz) if giant else TerrainGenerator.tree_in_cell(world_seed, cx, cz), at, half, cells)
	return cells


static func _tree_cells(t: Dictionary, at: Vector2i, half: Vector2i, cells: Array[Vector3i]) -> void:
	if t.is_empty() or absi(int(t.x) - at.x) > half.x or absi(int(t.z) - at.y) > half.y:
		return
	var reach := int(t.get("radius", 2)) + 3
	for y in range(int(t.base) + int(t.height) + 4, int(t.base) - 1, -1):
		for x in range(int(t.x) - reach, int(t.x) + reach + 1):
			for z in range(int(t.z) - reach, int(t.z) + reach + 1):
				if TerrainGenerator.tree_block(t, x, y, z) != TerrainGenerator.AIR:
					cells.append(Vector3i(x, y, z))


## Where everything stands round `at`.
static func plan(world_seed: int, at: Vector2i, turn: int) -> Dictionary:
	var heights: Array[int] = []
	for a in range(-42, 43, 6):
		for b: int in [-13, -8, -1, 3]:
			var p := out(at, turn, a, b)
			heights.append(TerrainGenerator.height_at(world_seed, p.x, p.y))
	heights.sort()
	var y := heights[floori(heights.size() / 2.0)]
	var pieces := {}
	for key: String in PIECES:
		var d: Array = PIECES[key]
		var way := out(Vector2i.ZERO, turn, 0, int(d[3]))
		var s := SilentValley.facing(StructurePlacer.structure(d[0]), way)
		var c := out(at, turn, d[1], d[2])
		var o := Vector2i(c.x - floori(s.size.x / 2.0), c.y - floori(s.size.z / 2.0))
		var level := y
		if not d[4]:
			var under: Array[int] = []
			for x in range(0, s.size.x + 1, 2):
				for z in range(0, s.size.z + 1, 2):
					under.append(TerrainGenerator.height_at(world_seed, o.x + x, o.y + z))
			under.sort()
			level = clampi(under[floori(under.size() / 2.0)], y - 3, y + 3)
		pieces[key] = StructurePlacer._placement("airfield/" + key, s, Vector3i(o.x, level, o.y))
	return {"center": Vector2(at) + Vector2(0.5, 0.5), "at": at, "y": y, "turn": turn, "pieces": pieces}


## The middle of the bottom of the cell of marker `id` in piece `key`.
static func spot(p: Dictionary, key: String, id: String) -> Vector3:
	var place: StructurePlacer.Placement = p.pieces[key]
	for m in place.structure.markers:
		if m.id == id:
			return Vector3(place.to_world(m.pos)) + Vector3(0.5, 0, 0.5)
	return Vector3(place.origin)


## Where plane `i` stands: {pos, yaw}: its nose to the strip, and the first one's along it.
static func plane_spot(p: Dictionary, i: int) -> Dictionary:
	var way := out(Vector2i.ZERO, p.turn, -1, 0) if i == 0 else out(Vector2i.ZERO, p.turn, 0, 1)
	return {"pos": spot(p, PLANES[i][0], PLANES[i][1]), "yaw": atan2(-way.x, -way.y)}


## The cells of the door of the hangar that job `job` opens.
static func door_cells(p: Dictionary, job: String) -> Array[Vector3i]:
	var out_cells: Array[Vector3i] = []
	var place: StructurePlacer.Placement = p.pieces["hangar_" + job]
	for cell: Vector3i in place.structure.blocks:
		if int(place.structure.blocks[cell]) == TerrainGenerator.BIRCH_LOG:
			out_cells.append(place.to_world(cell))
	return out_cells


## The four flags on the mast (0 to SIGNS - 1 each), never all alike.
static func flags(world_seed: int) -> Array[int]:
	var all: Array[int] = []
	for i in DRUMS:
		all.append(int(TerrainGenerator.roll(world_seed ^ 0x1a2f, i, 41) * SIGNS) % SIGNS)
	if all.all(func(v: int) -> bool: return v == all[0]):
		all[2] = (all[2] + 2) % SIGNS
	return all


## 1 in the middle of Larkfield, 0 outside, softly between.
static func inside(at: Vector2, center: Vector2) -> float:
	return 1.0 - smoothstep(RADIUS - EDGE, RADIUS, at.distance_to(center))
