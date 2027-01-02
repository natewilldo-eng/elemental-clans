class_name DeepHolds
extends RefCounted
## S28-3 (terrain version 20, docs/UNDERWORLD.md): lampholds: round halls that the lampwrights of old built in the far countries of Underhaven, each about a
## great lamp that has been dark for a long time. Ruins now: broken walls, a few pillars, a chest. At most one to a square of Regions, near the middle of its
## country (DeepLands), on level ground. Pure functions of the seed, on any thread.

const HALL := 9
const WALL := 8
const SLOPE := 15
const HEAD := 14
const TRIES := 40
const LAMP_UP := 3
## Column of blocks above the floor at the four pillars.
const PILLAR := 8

static var LOOT: Dictionary = {
	"crystal": {"ring_crystal": 10, "rose_crystal": 10, "moonsilver": 3, "light_shard": 6},
	"sea": {"sea_glass": 6, "moonsilver": 4, "glow_thread": 1, "light_shard": 6},
	"ember": {"sunstone": 6, "moonsilver": 3, "ember_flow": 4, "light_shard": 6}}
static var SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
## S28-4: the hall of the Lampeater, one in the whole of Underhaven: how wide, how far its skirt goes, how high it is at least, and its six standing stones.
const SUN := "sun"
const SUN_HALL := 24
const SUN_SLOPE := 38
const SUN_HEAD := 26
const SUN_EDGE := 44
const STONES := 6
const STONES_OUT := 13.0
const STONE_TALL := 4
static var _great: Dictionary = {}  # seed -> the great hall
static var _known: Dictionary = {}
static var _mutex := Mutex.new()


## The lamphold of square `q`: {id, kind, center: Vector2i, floor: y of its floor's blocks, turn: 0..3, lamp: Vector3i, chest: Vector3i, note: Vector3i, ...}, or {}.
static func in_square(world_seed: int, q: Vector2i) -> Dictionary:
	var land := DeepLands.in_square(world_seed, q)
	if land.is_empty() or land.kind == "woods":
		return {}
	var key := Vector3i(world_seed, q.x, q.y)
	_mutex.lock()
	var known: Variant = _known.get(key)
	_mutex.unlock()
	if known == null:
		known = _find(world_seed, q, land)
		_mutex.lock()
		_known[key] = known
		_mutex.unlock()
	return known


## The hall of the Lampeater, {} where there is none: under woods of mushrooms, as near to the middle of the world as there is room.
static func great(world_seed: int) -> Dictionary:
	if not DeepLands.exists():
		return {}
	_mutex.lock()
	var known: Variant = _great.get(world_seed)
	_mutex.unlock()
	if known == null:
		known = _find_great(world_seed)
		_mutex.lock()
		_great[world_seed] = known
		_mutex.unlock()
	return known


## What is closed or kept has changed (DeepLands.keep).
static func forget() -> void:
	_mutex.lock()
	_great.clear()
	_known.clear()
	_mutex.unlock()


static func _find_great(world_seed: int) -> Dictionary:
	var door := DeepWays.door(world_seed)  # (near() knows it only once it is open)
	for ring in range(1, 9):
		var best := {}
		var least := 16
		for qx in range(-ring, ring + 1):
			for qz in range(-ring, ring + 1):
				if maxi(absi(qx), absi(qz)) != ring:
					continue
				var q := Vector2i(qx, qz)
				var land := DeepLands.in_square(world_seed, q)
				if land.is_empty() or land.kind != "woods":
					continue
				for i in 9:
					var at := q * Regions.QUARTER + Vector2i(SUN_EDGE + (i % 3) * 84, SUN_EDGE + (i / 3) * 84)
					if not DeepWays.near(world_seed, Vector2(at), 90.0).is_empty() or not door.is_empty() and Vector2(door.center).distance_to(Vector2(at)) <= 90.0:
						continue
					var h := Underhaven.lie(world_seed, at.x, at.y)
					if h.x < Underhaven.LAKE + 3 or h.y < h.x + 14:
						continue
					var rough := 0
					for side in SIDES:
						for far: int in [14, 28]:
							var g := Underhaven.lie(world_seed, at.x + side.x * far, at.y + side.y * far)
							rough = maxi(rough, absi(g.x - h.x) if g.y > g.x + 8 else 12)
					if rough < least:
						least = rough
						best = {"center": at, "floor": h.x}
		if not best.is_empty():
			var c: Vector2i = best.center
			return {"id": "k_sun", "kind": SUN, "center": c, "floor": best.floor, "turn": 0, "hall": SUN_HALL, "slope": SUN_SLOPE, "head": SUN_HEAD,
				"name_key": "landmark.hold_sun", "radius": 24.0, "below": float(int(best.floor) + 20), "built": true}
	return {}


## Where the standing stones of the great hall are: the middle of the foot of each, on the floor.
static func stones(hold: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in STONES:
		var at := Vector2.from_angle(TAU * i / STONES + 0.26) * STONES_OUT
		out.append(Vector3(hold.center.x + roundi(at.x) + 0.5, hold.floor + 1.0, hold.center.y + roundi(at.y) + 0.5))
	return out


static func _find(world_seed: int, q: Vector2i, land: Dictionary) -> Dictionary:
	var salt := world_seed ^ 0x401d
	var best := {}
	var least := 9
	for i in TRIES:
		var at := Vector2i(((land.middle as Vector2) + Vector2.from_angle(TAU * TerrainGenerator.roll(salt ^ (i * 3 + 1), q.x, q.y)) * (62.0 * sqrt(TerrainGenerator.roll(salt ^ (i * 3 + 2), q.x, q.y)))).round())
		if DeepLands.weight(land, at.x, at.y) < 0.97 or ((land.cracks as Array) + (land.holes as Array)).any(func(o: Dictionary) -> bool: return (o.at as Vector2).distance_to(Vector2(at)) < 40.0):
			continue
		if not (land.way as Dictionary).is_empty() and Vector2(land.way.center).distance_to(Vector2(at)) < 60.0:
			continue
		var h := Underhaven.lie(world_seed, at.x, at.y)
		if h.x < Underhaven.LAKE + 2 or h.y < h.x + 16:
			continue
		var rough := 0
		for side in SIDES:
			for far: int in [5, 10]:
				var g := Underhaven.lie(world_seed, at.x + side.x * far, at.y + side.y * far)
				rough = maxi(rough, absi(g.x - h.x) if g.y > g.x + 10 else 9)
		if rough < least:
			least = rough
			best = {"center": at, "floor": h.x}
		if least <= 2:
			break
	if best.is_empty():
		return {}
	var turn := int(TerrainGenerator.roll(salt, q.x, q.y) * 4.0)
	var c: Vector2i = best.center
	var low: int = best.floor
	var spot := func(off: Vector2i, up: int) -> Vector3i:
		var o := turned(off, turn)
		return Vector3i(c.x + o.x, low + up, c.y + o.y)
	return {"hall": HALL, "slope": SLOPE, "head": HEAD, "id": "k%d_%d" % [q.x, q.y], "kind": land.kind, "center": c, "floor": low, "turn": turn, "lamp": spot.call(Vector2i.ZERO, LAMP_UP),
		"chest": spot.call(Vector2i(0, 6), 1), "note": spot.call(Vector2i(0, -6), 1), "name_key": "landmark.hold_%s" % land.kind, "radius": 12.0, "below": float(low + 14), "built": true}


static func turned(off: Vector2i, turn: int) -> Vector2i:
	for i in turn:
		off = Vector2i(-off.y, off.x)
	return off


## The one that any of the 16 x 16 columns from x, z on may belong to, or {}.
static func by_square(world_seed: int, x: int, z: int) -> Dictionary:
	if not DeepLands.exists():
		return {}
	var hold := in_square(world_seed, Regions.square_of(x, z))
	if hold.is_empty():
		hold = great(world_seed)
	return hold if not hold.is_empty() and Rect2(x, z, 16, 16).grow(hold.slope).has_point(Vector2(hold.center)) else {}


static func near(world_seed: int, pos: Vector2, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not DeepLands.exists():
		return out
	var a := Regions.square_of(floori(pos.x - reach), floori(pos.y - reach))
	var b := Regions.square_of(floori(pos.x + reach), floori(pos.y + reach))
	for qz in range(a.y, b.y + 1):
		for qx in range(a.x, b.x + 1):
			var h := in_square(world_seed, Vector2i(qx, qz))
			if not h.is_empty() and pos.distance_to(Vector2(h.center)) <= reach:
				out.append(h)
	var sun := great(world_seed)
	if not sun.is_empty() and pos.distance_to(Vector2(sun.center)) <= reach:
		out.append(sun)
	return out


## No mushroom stands at `at`: a hall is there.
static func clears(world_seed: int, at: Vector2i) -> bool:
	var hold := by_square(world_seed, at.x & ~15, at.y & ~15)
	return not hold.is_empty() and Vector2(hold.center).distance_to(Vector2(at)) < float(hold.hall) + 9.0


## The one called `id`, or {} (ids come from saves and the network: anything goes).
static func by_id(world_seed: int, id: String) -> Dictionary:
	if not DeepLands.exists() or not id.begins_with("k") or id.length() > 24:
		return {}
	if id == "k_sun":
		return great(world_seed)
	var parts := id.substr(1).split("_")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or maxi(absi(parts[0].to_int()), absi(parts[1].to_int())) > 1000000:
		return {}
	var h := in_square(world_seed, Vector2i(parts[0].to_int(), parts[1].to_int()))
	return h if h.get("id", "") == id else {}


## The chest and the words of `hold`, as a structure's placement.
static func things_of(hold: Dictionary) -> StructurePlacer.Placement:
	var s := Structure.new()
	s.id = "lamphold"
	s.name_key = hold.name_key
	s.embedded = true
	s.size = Vector3i.ONE
	s.markers.append({"type": "chest", "id": "chest", "pos": hold.chest, "loot": (LOOT[hold.kind] as Dictionary).duplicate()})
	s.markers.append({"type": "note", "id": "words", "pos": hold.note, "title": "note.hold.title", "text": "note.hold.%s" % hold.kind})
	return StructurePlacer._placement("%s/hold" % hold.id, s, Vector3i.ZERO)


# --- What it is made of ---------------------------------------------------------------------------

static func _round(x: int, z: int) -> float:  # (eight-sided)
	return maxf(maxf(absf(x), absf(z)), (absf(x) + absf(z)) * 0.72)


## Floor and roof of column x, z, where they would be `h`.
static func room(hold: Dictionary, x: int, z: int, h: Vector2i) -> Vector2i:
	var r := _round(x - int(hold.center.x), z - int(hold.center.y))
	var low: int = hold.floor
	var wide: int = hold.hall
	if r <= wide + 0.5:
		return Vector2i(low, maxi(h.y, low + int(hold.head)))
	if r < float(hold.slope) and h.y > h.x + 2:
		var by := ceili(r - wide)
		return Vector2i(clampi(h.x, low - by, low + by), maxi(h.y, low + int(hold.head) - by))
	return h


static func _build_sun(world_seed: int, hold: Dictionary, x: int, z: int, parts: Dictionary) -> int:
	var low: int = hold.floor
	var off := Vector2(x - int(hold.center.x), z - int(hold.center.y))
	var r := off.length()
	for i in STONES:
		var a := TAU * i / STONES + 0.26
		var foot := (Vector2.from_angle(a) * STONES_OUT).round()
		var way := Vector2.from_angle(a)
		var at := off - foot
		if absf(at.dot(way)) <= 0.75 and absf(at.dot(way.orthogonal())) <= 1.6:
			for y in range(1, STONE_TALL + 1):
				parts[low + y] = TerrainGenerator.CARVED_DEEP if y == 1 or y == STONE_TALL else TerrainGenerator.DEEP_BRICKS
	if _round(int(off.x), int(off.y)) > SUN_HALL - 0.5 and absf(off.x) > 2.5 and absf(off.y) > 2.5:  # (its wall, with four ways in)
		for y in range(1, 2 + int(5.0 * TerrainGenerator.roll(world_seed ^ 0x77e, floori(x / 4.0), floori(z / 4.0)))):
			parts[low + y] = TerrainGenerator.DEEP_BRICKS
	if r < 3.5 or absf(r - 7.5) < 0.6 or absf(r - 18.5) < 0.6:
		return TerrainGenerator.CARVED_DEEP
	return TerrainGenerator.DEEP_BRICKS if TerrainGenerator.roll(world_seed ^ 0x77d, x, z) > 0.1 else TerrainGenerator.DEEP_STONE


## Puts what stands in column x, z into `parts`. Returns the block of its floor, or -1: as it would be.
static func build(world_seed: int, hold: Dictionary, x: int, z: int, parts: Dictionary) -> int:
	var dx := x - int(hold.center.x)
	var dz := z - int(hold.center.y)
	var r := _round(dx, dz)
	if r > int(hold.hall) + 0.5:
		return -1
	var low: int = hold.floor
	for y: int in parts.keys():  # (no mushroom, no crystal stands in the hall)
		if y > low and y < low + int(hold.head):
			parts.erase(y)
	if hold.kind == SUN:
		return _build_sun(world_seed, hold, x, z, parts)
	var own := turned(Vector2i(dx, dz), (4 - int(hold.turn)) % 4)
	var bricks := TerrainGenerator.DEEP_BRICKS
	if r > WALL - 0.5 and r <= WALL + 0.5:
		var gate := absi(own.y) <= 1
		var high := 3 + int(6.0 * TerrainGenerator.roll(world_seed ^ 0x77a, floori(x / 3.0), floori(z / 3.0))) - int(TerrainGenerator.roll(world_seed ^ 0x77b, x, z) * 2.0)
		if absi(own.y) == 2:
			high = maxi(high, 5)
		for y in range(1, high + 1):
			if not gate or y > 4:
				parts[low + y] = TerrainGenerator.CARVED_DEEP if y == 3 and (absi(own.y) == 2 or posmod(dx * 3 + dz, 4) == 0) else bricks
	elif absi(own.x) == 4 and absi(own.y) == 4:
		var tall := PILLAR if own.x * own.y > 0 else 2 + int(4.0 * TerrainGenerator.roll(world_seed ^ 0x77c, x, z))
		for y in range(1, tall + 1):
			parts[low + y] = TerrainGenerator.CARVED_DEEP if y == 1 or y == PILLAR else bricks
	elif r <= 2.0:
		parts[low + 1] = bricks
		if r <= 1.0:
			parts[low + 2] = TerrainGenerator.CARVED_DEEP
		if r < 0.5:
			parts[low + LAMP_UP] = TerrainGenerator.DEEP_LAMP
	return bricks if TerrainGenerator.roll(world_seed ^ 0x77d, x, z) > 0.14 or r <= 2.0 else TerrainGenerator.DARK_LOAM
