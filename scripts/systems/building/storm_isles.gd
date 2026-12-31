class_name StormIsles
extends RefCounted
## S23-2 (terrain version 15): the Storm Isles, the seventh land (docs/STORM_ISLES.md): six isles hanging in the air round a storm, where the
## beam of Lightspire's great spire points. Pure functions of the seed. Nothing on the ground is changed: all of it is high up in open air.
##
##   StormIsles.isles(seed)  -> [{id, at: Vector2i, level (y of its grass), radius, long (how much longer than wide), turn}], the Eye last
##   StormIsles.shape(seed, col, x, z)  adds what hangs over column x, z to a column of the terrain
##   StormIsles.lanes(seed)  -> the rivers of wind: [{from, to, points: PackedVector3Array}]; `to` HOME leads back to Lightspire
##   StormIsles.push(seed, pos, open) -> how the storm throws back whoever comes too near (blocks a second)
##
## Worlds where somebody has built up there before stay version 14 (may_rise).

## From the middle of Lightspire to the middle of the storm.
const FAR := 880.0
const LANDING := 0
const EYE := 5
const HOME := -1
## S24-1: down to the raft over Bellhaven (Bellhaven.lanes).
const SEA := -2
const NAMES := ["landing", "anvil", "orchard", "bellows", "wreck", "eye"]
## The y of the landing isle's grass. (No mountain is as high as the lowest rock of an isle.)
const LEVEL := 144
## Everything lies within this far of the middle.
const REACH := 250.0
## The storm lets nobody nearer to the Eye than about this.
const WALL := 62.0
## Until the great spire burns it keeps everybody this far away.
const SHUT := 330.0
const PUSH := 36.0
## Half the length and half the width of the runway.
const RUNWAY := Vector2(38.0, 5.0)
const LANE_STEPS := 28

# (Not const: the terrain is made on many threads, see Ruins.AROUND.) Angle round the storm from the landing isle's side, how far out, radius,
# how much longer than wide, and how much higher than the landing isle.
static var PLACES: Array[Array] = [[0.0, 190.0, 27.0, 1.75, 0.0], [0.95, 128.0, 27.0, 1.1, 5.0], [-0.95, 128.0, 28.0, 1.15, 3.0],
	[2.15, 126.0, 26.0, 1.2, 9.0], [-2.15, 130.0, 27.0, 1.5, 7.0], [0.0, 0.0, 32.0, 1.0, 14.0]]
static var LINKS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 3), Vector2i(2, 4), Vector2i(3, 4)]
static var _isles: Dictionary = {}  # Vector2i(version, seed) -> Array
static var _built: Dictionary = {}  # the same -> [{Vector2i(x, z): {y: block}} for each isle]
static var _lanes: Dictionary = {}
static var _mutex := Mutex.new()


## S23-4. Every peer: the storm lets people in to the Eye (its four towers turn: StormSync), and on which isles it is calm.
static var eye_open := false
static var calm_on: Dictionary = {}


static func exists() -> bool:
	return TerrainGenerator.version >= 15


## Out over the sea from Lightspire, away from where everybody came from.
static func way(world_seed: int) -> Vector2:
	return Lightspire.center(world_seed).normalized()


static func center(world_seed: int) -> Vector2:
	return Lightspire.center(world_seed) + way(world_seed) * FAR


static func isles(world_seed: int) -> Array:
	var key := Vector2i(TerrainGenerator.version, world_seed)
	var known: Variant = _recall(_isles, key)
	if known != null:
		return known
	var c := center(world_seed)
	var out: Array = []
	for i in PLACES.size():
		var p := PLACES[i]
		var off := -way(world_seed).rotated(p[0])
		out.append({"id": i, "at": Vector2i((c + off * float(p[1])).round()), "level": LEVEL + int(p[4]), "radius": float(p[2]), "long": float(p[3]),
			"turn": (-off).angle() if i == LANDING else off.angle() + PI / 2.0})
	return _keep(_isles, key, out)


static func _recall(from: Dictionary, key: Vector2i) -> Variant:
	_mutex.lock()
	var known: Variant = from.get(key)
	_mutex.unlock()
	return known


static func _keep(into: Dictionary, key: Vector2i, what: Variant) -> Variant:
	_mutex.lock()
	if not into.has(key):
		into[key] = what
	var out: Variant = into[key]
	_mutex.unlock()
	return out


## Whether `pos` is up among the isles.
static func here(world_seed: int, pos: Vector3) -> bool:
	return exists() and pos.y > LEVEL - 34.0 and Vector2(pos.x, pos.z).distance_to(center(world_seed)) < REACH


## Whether `pos` is anywhere under or among them.
static func under(world_seed: int, pos: Vector3) -> bool:
	return exists() and Vector2(pos.x, pos.z).distance_to(center(world_seed)) < REACH + 30.0


## Whether `pos` is on the Eye.
static func on_eye(world_seed: int, pos: Vector3) -> bool:
	return exists() and pos.y > LEVEL - 10.0 and int(at(world_seed, floori(pos.x), floori(pos.z)).get("id", -1)) == EYE


## x, z as the isle has them: along its length, and across.
static func local(one: Dictionary, x: float, z: float) -> Vector2:
	return (Vector2(x, z) - Vector2(one.at)).rotated(-float(one.turn))


## The other way: from along and across to a cell.
static func spot(one: Dictionary, along: float, across: float) -> Vector2i:
	return Vector2i((Vector2(one.at) + Vector2(along, across).rotated(one.turn)).round())


## How far out x, z is on isle `one`: up to 1 is on it.
static func out_of(world_seed: int, one: Dictionary, x: float, z: float) -> float:
	var p := local(one, x, z)
	p.x /= float(one.long)
	var a := p.angle()
	var t := TerrainGenerator.roll(world_seed ^ 0x57a1, int(one.id), 2) * TAU
	return p.length() / (float(one.radius) * (1.0 + 0.09 * sin(a * 3.0 + t) + 0.06 * sin(a * 7.0 - t)))


## The isle over x, z, or {}.
static func at(world_seed: int, x: int, z: int) -> Dictionary:
	if not exists() or Vector2(x, z).distance_squared_to(center(world_seed)) > REACH * REACH:
		return {}
	for one: Dictionary in isles(world_seed):
		if Vector2(x, z).distance_squared_to(one.at) < 3600.0 and out_of(world_seed, one, x, z) <= 1.0:
			return one
	return {}


## The y of the top of the isle at x, z.
static func surface(world_seed: int, one: Dictionary, x: int, z: int) -> int:
	if one.id == LANDING:
		return one.level
	var n := TerrainGenerator._noises_for(world_seed).hills.get_noise_2d(x * 2.4 + 90.0, z * 2.4)
	var flat := smoothstep(12.0 if one.id == EYE else 7.0, 18.0 if one.id == EYE else 14.0, Vector2(x, z).distance_to(tower_spot(one)))  # (the tower stands on level ground)
	for mouth: Vector2i in _mouths(one):
		flat = minf(flat, smoothstep(3.0, 9.0, Vector2(x, z).distance_to(mouth)))
	return int(one.level) + roundi(n * 5.0 * flat * (1.0 - 0.6 * out_of(world_seed, one, x, z)))


static func tower_spot(one: Dictionary) -> Vector2i:
	return spot(one, 0.0, -float(one.radius) * 0.35) if one.id != EYE else one.at as Vector2i


# --- The terrain --------------------------------------------------------------------------------

static func shape(world_seed: int, col: Dictionary, x: int, z: int) -> void:
	if Vector2(x, z).distance_squared_to(center(world_seed)) > REACH * REACH:
		return
	var part := {}
	var one := at(world_seed, x, z)
	if not one.is_empty():
		_ground(world_seed, one, x, z, part)
	for cells: Dictionary in built(world_seed):
		if cells.has(Vector2i(x, z)):
			part.merge(cells[Vector2i(x, z)], true)
	if part.is_empty():
		return
	var there: Dictionary = (col.get("ruin", {}) as Dictionary).duplicate()
	there.merge(part)
	col["ruin"] = there
	col["deep"] = true  # (its lights are looked for everywhere)
	for y: int in part:
		if part[y] != TerrainGenerator.AIR:
			col.top = maxi(int(col.top), y)


static func _ground(world_seed: int, one: Dictionary, x: int, z: int, out: Dictionary) -> void:
	var o := out_of(world_seed, one, x, z)
	var top := surface(world_seed, one, x, z)
	var r := TerrainGenerator.roll(world_seed ^ 0x57b3, x, z)
	var deep := 2.0 + pow(1.0 - pow(o, 1.7), 1.0) * float(one.radius) * 0.62
	var n := TerrainGenerator._noises_for(world_seed).bumps.get_noise_2d(x * 3.0, z * 3.0)
	var low := int(one.level) - int(deep * (1.0 + 0.45 * n)) - int(r * 2.4)
	var id: int = one.id
	var bare: bool = id in [1, EYE]
	var rock: int = TerrainGenerator.SPIRESTONE if id == EYE else TerrainGenerator.STONE
	for y in range(low, top + 1):
		if bare or y < top - 2:
			var v := TerrainGenerator.roll(world_seed ^ (y * 613), x, z)
			out[y] = TerrainGenerator.SKYSTONE if v < 0.06 else TerrainGenerator.IRON_ORE if id == 1 and v > 0.93 else rock
		else:
			out[y] = TerrainGenerator.DIRT if y < top else TerrainGenerator.GRASS
	if id == 2:
		out[top] = TerrainGenerator.MOSS
	if bare or o > 0.96:
		if id == 1 and r > 0.72:
			out[top] = TerrainGenerator.DIRT
		return
	if id == LANDING:
		var p := local(one, x, z)
		if absf(p.x) <= RUNWAY.x and absf(p.y) <= RUNWAY.y:
			if absf(p.y) > RUNWAY.y - 1.0:
				out[top] = TerrainGenerator.STONE
			return
		if absf(p.x) <= RUNWAY.x + 4.0 and absf(p.y) <= RUNWAY.y + 3.0:
			return
	if Vector2(x, z).distance_to(tower_spot(one)) < (13.0 if id == EYE else 6.0) and id != LANDING or _mouths(one).any(func(m: Vector2i) -> bool: return Vector2(x, z).distance_to(m) < 3.5):
		return
	if r < (0.3 if id == 2 else 0.16):
		out[top + 1] = TerrainGenerator.FERN if id == 2 and r < 0.12 else TerrainGenerator.FLOWER if r < 0.07 else TerrainGenerator.TALL_GRASS


## What stands on the isles and hangs under them, one dictionary for each: {Vector2i(x, z): {y: block}}. (Not a copy.)
static func built(world_seed: int) -> Array:
	var key := Vector2i(TerrainGenerator.version, world_seed)
	var known: Variant = _recall(_built, key)
	if known != null:
		return known
	var out: Array = []
	for one: Dictionary in isles(world_seed):
		var cells := {}
		match int(one.id):
			LANDING:
				_camp(one, cells)
			2:
				_tower(world_seed, one, cells)
				_hanging_trees(world_seed, one, cells)
			3:
				_tower(world_seed, one, cells)
				_shutters(world_seed, one, cells)
			4:
				_airship(world_seed, one, cells)
				_tower(world_seed, one, cells)
			EYE:
				_engine(world_seed, one, cells)
			_:
				_tower(world_seed, one, cells)
				_rods(world_seed, one, cells)
		out.append(cells)
	return _keep(_built, key, out)


static func _put(cells: Dictionary, c: Vector2i, y: int, block: int) -> void:
	(cells.get_or_add(c, {}) as Dictionary)[y] = block


## On the landing isle: lamps along the runway, and beside it a roof with two beds, a hearth and a chest.
static func _camp(one: Dictionary, cells: Dictionary) -> void:
	var y: int = one.level
	for i in range(-3, 4):
		for s: float in [-1.0, 1.0]:
			_put(cells, spot(one, i * 12.0, s * (RUNWAY.y + 2.0)), y + 1, BlockLibrary.SKYSTONE_LAMP)
	var c := camp_cell(one)
	for dx in range(-3, 4):
		for dz in range(-2, 3):
			var p := c + Vector2i(dx, dz)
			_put(cells, p, y, BlockLibrary.PLANKS)
			_put(cells, p, y + 1, TerrainGenerator.AIR)
			if absi(dx) == 3 and absi(dz) == 2:
				for k in range(1, 4):
					_put(cells, p, y + k, TerrainGenerator.PINE_LOG)
			_put(cells, p, y + 4, BlockLibrary.PLANK_SLAB)
	for dx: int in [-2, 2]:
		_put(cells, c + Vector2i(dx, 0), y + 1, BlockLibrary.BED)
		_put(cells, c + Vector2i(dx, 1), y + 1, BlockLibrary.BED_HEAD)
	_put(cells, c + Vector2i(0, -1), y + 1, BlockLibrary.HEARTH)
	_put(cells, c + Vector2i(-1, 1), y + 1, BlockLibrary.SKYSTONE_LAMP)


static func camp_cell(one: Dictionary) -> Vector2i:
	return spot(one, 10.0, 17.0)


## Where somebody wakes or arrives: under the roof of the camp.
static func camp_spot(world_seed: int) -> Vector3:
	var one: Dictionary = isles(world_seed)[LANDING]
	var c := camp_cell(one)
	return Vector3(c.x + 0.5, float(one.level) + 1.05, c.y + 0.5)


## An old wind tower: round, of stone, with a gallery, a cap and four great sails that stand still. Its door looks to the middle of the isle.
static func _tower(world_seed: int, one: Dictionary, cells: Dictionary) -> void:
	var c := tower_spot(one)
	var y := surface(world_seed, one, c.x, c.y)
	for dx in range(-4, 5):
		for dz in range(-4, 5):
			var d := Vector2(dx, dz).length()
			var p := c + Vector2i(dx, dz)
			for k in range(1, 20):
				var r := 3.6 - 0.05 * k
				if d <= r and d > r - 1.1:
					_put(cells, p, y + k, TerrainGenerator.MOSSY_CITY_STONE if TerrainGenerator.roll(world_seed ^ (k * 77), p.x, p.y) < 0.25 else BlockLibrary.STONE_BRICKS)
				elif d <= r:
					_put(cells, p, y + k, BlockLibrary.PLANKS if k == 12 and dx < 1 else TerrainGenerator.AIR)
			if d <= 3.7:
				_put(cells, p, y, BlockLibrary.STONE_BRICKS)
			for k in 4:
				if d <= 3.7 - k:
					_put(cells, p, y + 20 + k, BlockLibrary.PLANKS)
	var face := facing(one)
	for k in [1, 2]:
		_put(cells, c + face * 3, y + k, TerrainGenerator.AIR)
		_put(cells, c + face * 4, y + k, TerrainGenerator.AIR)
	var side := Vector2i(-face.y, face.x)
	for k in [7, 15]:
		for s: int in [-1, 1]:
			_put(cells, c + side * 3 * s, y + k, BlockLibrary.GLASS)
	_put(cells, c + face * 4, y + 17, TerrainGenerator.LOG)  # (its sails: StormTowersView)


## The way the tower on `one` looks: along the nearest of the four sides, to the middle of the isle.
static func facing(one: Dictionary) -> Vector2i:
	if one.id == EYE:
		return Vector2i(0, 1)  # (its tower stands in the middle: the lever is before it, on this side)
	var d := Vector2(one.at) - Vector2(tower_spot(one))
	return Vector2i(signi(roundi(d.x)), 0) if absf(d.x) > absf(d.y) else Vector2i(0, signi(roundi(d.y)))


## The Anvil: tall iron rods, bent and burnt.
static func _rods(world_seed: int, one: Dictionary, cells: Dictionary) -> void:
	for top in rods(world_seed, one):
		var y := surface(world_seed, one, top.x, top.z)
		for h in range(1, top.y - y + 1):
			_put(cells, Vector2i(top.x, top.z), y + h, TerrainGenerator.CARVED_STONE if h < 3 else TerrainGenerator.IRON_ORE)


## The highest block of each rod (StormTowers).
static func rods(world_seed: int, one: Dictionary) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for k in 5:
		var p := spot(one, cos(k * TAU / 5.0) * float(one.radius) * 0.6, 3.0 + sin(k * TAU / 5.0) * float(one.radius) * 0.6)
		if Vector2(p).distance_to(tower_spot(one)) >= 8.0:
			out.append(Vector3i(p.x, surface(world_seed, one, p.x, p.y) + 5 + k % 3, p.y))
	return out


## The Orchard: trees that grow downwards from the underside.
static func _hanging_trees(world_seed: int, one: Dictionary, cells: Dictionary) -> void:
	for k in 9:
		var a := k * 2.4
		var p := spot(one, cos(a) * float(one.radius) * (0.35 + 0.06 * k), sin(a) * float(one.radius) * (0.3 + 0.055 * k))
		if out_of(world_seed, one, p.x, p.y) > 0.88:
			continue
		var part := {}
		_ground(world_seed, one, p.x, p.y, part)
		var y: int = part.keys().min()
		var tall := 5 + k % 4
		for h in range(1, tall + 1):
			_put(cells, p, y - h, TerrainGenerator.LOG)
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				for h in range(-2, 3):
					if Vector3(dx, h * 1.3, dz).length() < 3.1 + 0.5 * TerrainGenerator.roll(world_seed ^ (h + 9), p.x + dx, p.y + dz):
						var q := p + Vector2i(dx, dz)
						if not (cells.get(q, {}) as Dictionary).has(y - tall + h):
							_put(cells, q, y - tall + h, TerrainGenerator.BIRCH_LEAVES if k % 3 == 0 else TerrainGenerator.LEAVES)


## The Bellows: walls with a gap to pass, that will breathe one day.
static func _shutters(world_seed: int, one: Dictionary, cells: Dictionary) -> void:
	for k in 3:
		for n in 60:  # (in half steps and two thick: they stand at a slant, and must have no holes)
			@warning_ignore("integer_division")
			var a := (n / 2) * 0.5 - 7.25
			var p := spot(one, -14.0 + 14.0 * k - 0.8 * (n % 2), 8.0 + a)
			if out_of(world_seed, one, p.x, p.y) > 0.9 or absf(a) < 2.0:
				continue
			var y := surface(world_seed, one, p.x, p.y)
			for h in range(1, 5 if absf(a) < 5.5 else 3):
				_put(cells, p, y + h, TerrainGenerator.MOSSY_CITY_STONE if TerrainGenerator.roll(world_seed ^ h, p.x, p.y) < 0.4 else TerrainGenerator.CITY_STONE)


## The Wreck: an airship's hull, broken in two, over the length of the isle.
static func _airship(world_seed: int, one: Dictionary, cells: Dictionary) -> void:
	var base := int(one.level)
	for z in range(one.at.y - 44, one.at.y + 45):
		for x in range(one.at.x - 44, one.at.x + 45):
			var p := local(one, x, z)
			var u := p.x / 30.0
			if absf(u) >= 1.0 or absf(p.x) < 4.0 or absf(p.y - 9.0) > 8.0:
				continue
			var wide := 6.5 * sqrt(1.0 - u * u)
			var tilt := roundi(absf(u) * 5.0) - 1  # (both ends have risen where it broke)
			for h in 11:
				var d := Vector2(p.y - 9.0, (h - 5.0) * 1.15).length()
				if d > wide:
					continue
				var y := base + 1 + h + tilt
				var c := Vector2i(x, z)
				if d < wide - 1.3:  # (a deck to walk on, halfway)
					_put(cells, c, y, BlockLibrary.PLANKS if h == 3 else TerrainGenerator.AIR)
				elif TerrainGenerator.roll(world_seed ^ ((h / 2) * 31), x / 2, z / 2) > 0.09:  # (holes)
					var rib := fposmod(p.x, 6.0) < 1.0 or absf(p.y - 9.0) < 0.6 and h > 5
					_put(cells, c, y, TerrainGenerator.PINE_LOG if rib else BlockLibrary.PLANKS)


## The Eye: the Stormwright's engine, from afar: a dark tower with arms and a violet core.
static func _engine(world_seed: int, one: Dictionary, cells: Dictionary) -> void:
	var c: Vector2i = one.at
	var y := surface(world_seed, one, c.x, c.y)
	for dx in range(-6, 7):
		for dz in range(-6, 7):
			var d := maxf(absf(dx), absf(dz)) + minf(absf(dx), absf(dz)) * 0.4
			for h in range(0, 26):
				var r := 6.0 - h * 0.17
				if d <= r and (d > r - 1.6 or h % 8 == 0):
					_put(cells, c + Vector2i(dx, dz), y + h, TerrainGenerator.DARK_CRYSTAL if h % 8 == 4 else TerrainGenerator.CARVED_STONE)
	for i in 4:
		var side := Vector2i(1, 0) if i == 0 else Vector2i(-1, 0) if i == 1 else Vector2i(0, 1) if i == 2 else Vector2i(0, -1)
		for k in range(4, 15):
			_put(cells, c + side * k, y + 20 - absi(k - 9) / 2, TerrainGenerator.CARVED_STONE)
		for h in range(0, 18):
			_put(cells, c + side * 14, y + h, TerrainGenerator.DARK_CRYSTAL if h > 12 else TerrainGenerator.CARVED_STONE)


# --- The winds ----------------------------------------------------------------------------------

## The rivers of wind. Each link has one there and one back; the last leads home to Lightspire (it only goes a little way: then you are there).
static func lanes(world_seed: int) -> Array:
	var key := Vector2i(TerrainGenerator.version, world_seed)
	var known: Variant = _recall(_lanes, key)
	if known != null:
		return known
	var all := isles(world_seed)
	var out: Array = []
	for link in LINKS:
		for pair: Vector2i in [link, Vector2i(link.y, link.x)]:
			var a: Dictionary = all[pair.x]
			var b: Dictionary = all[pair.y]
			var from := _over(world_seed, a, _mouth(a, b, 5.0), 1.2)
			var to := _over(world_seed, b, _mouth(b, a, -5.0), 0.1)
			var high := Vector3.UP * (12.0 + 0.1 * from.distance_to(to))
			var mid := (from + to) / 2.0
			var off := Vector2(mid.x, mid.z) - center(world_seed)
			if off.length() < WALL + 25.0:  # (round the storm, not along its wall)
				high += Vector3(off.x, 0, off.y).normalized() * (WALL + 40.0 - off.length()) * 1.4
			out.append({"from": pair.x, "to": pair.y, "points": _curve(from, from.lerp(to, 0.25) + high, from.lerp(to, 0.8) + high, to)})
	var landing: Dictionary = all[LANDING]
	# S23-4: to the Eye and back, straight through the storm: only once it is open.
	var eye: Dictionary = all[EYE]
	for back_again: bool in [false, true]:
		var here := _over(world_seed, landing, _eye_mouth(landing, back_again), 0.1 if back_again else 1.2)
		var there := _over(world_seed, eye, _mouth(eye, landing, 5.0 if back_again else -5.0), 1.2 if back_again else 0.1)
		var a := there if back_again else here
		var b := here if back_again else there
		out.append({"from": EYE if back_again else LANDING, "to": LANDING if back_again else EYE, "eye": true,
			"points": _curve(a, a.lerp(b, 0.25) + Vector3.UP * 30.0, a.lerp(b, 0.8) + Vector3.UP * 30.0, b)})
	var off := _over(world_seed, landing, _home_mouth(landing), 1.2)
	var back := -way(world_seed)
	var end := off + Vector3(back.x, 0.12, back.y) * 90.0
	out.append({"from": LANDING, "to": HOME, "points": _curve(off, off + Vector3(back.x * 20.0, 12.0, back.y * 20.0), end + Vector3.UP * 6.0, end)})
	return _keep(_lanes, key, out)


## The wind from the first camp of Lightspire up to the isles, for whoever has been there: a plane may still stand up there. As a lane.
static func up_lane(world_seed: int) -> Dictionary:
	var key := Vector2i(-TerrainGenerator.version, world_seed)
	var known: Variant = _recall(_lanes, key)
	if known != null:
		return known
	var camp := Lightspire.camp_spot(world_seed, 0)
	var from := camp + Vector3(5, 1.2, 0)
	for i in 24:
		var p := camp + Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * (5.0 if i < 12 else 7.0)
		var c := Vector3i(p.floor())
		if TerrainGenerator.block_at(world_seed, c.x, c.y - 1, c.z) != TerrainGenerator.AIR and [0, 1, 2, 3].all(func(h: int) -> bool: return TerrainGenerator.block_at(world_seed, c.x, c.y + h, c.z) == TerrainGenerator.AIR):
			from = Vector3(c.x + 0.5, camp.y + 1.2, c.z + 0.5)
			break
	var out := way(world_seed)
	var end := from + Vector3(out.x * 45.0, 85.0, out.y * 45.0)
	return _keep(_lanes, key, {"from": HOME, "to": LANDING, "points": _curve(from, from + Vector3.UP * 40.0, end - Vector3(out.x, 1.0, out.y) * 20.0, end)})


static func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in LANE_STEPS + 1:
		out.append(a.bezier_interpolate(b, c, d, float(i) / LANE_STEPS))
	return out


## Where the wind between isle `a` and isle `b` touches `a`: near its rim, `aside` from the straight line.
static func _mouth(a: Dictionary, b: Dictionary, aside: float) -> Vector2i:
	var dir := (Vector2(b.at) - Vector2(a.at)).normalized()
	var p := dir.rotated(-float(a.turn))
	var rim := float(a.radius) / Vector2(p.x / float(a.long), p.y).length()
	return Vector2i((Vector2(a.at) + dir * (rim * 0.74) + dir.orthogonal() * aside).round())


static func _home_mouth(landing: Dictionary) -> Vector2i:
	return spot(landing, -14.0, 16.0)


## S23-4: where the wind to the Eye begins on the landing isle, and where the one from it ends: either side of the runway's far end.
static func _eye_mouth(landing: Dictionary, from_it: bool) -> Vector2i:
	return spot(landing, 31.0, -11.0 if from_it else 11.0)


## Every place on isle `one` where a wind begins or ends.
static func _mouths(one: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var id: int = one.id
	if id == EYE:  # (S23-4)
		return [_mouth(one, _place_of(one, LANDING), 5.0), _mouth(one, _place_of(one, LANDING), -5.0)]
	for link in LINKS:
		if link.x != id and link.y != id:
			continue
		var other := link.y if link.x == id else link.x
		var that := _place_of(one, other)
		out.append(_mouth(one, that, 5.0))
		out.append(_mouth(one, that, -5.0))
	if id == LANDING:
		out.append(_home_mouth(one))
		out.append(_eye_mouth(one, false))
		out.append(_eye_mouth(one, true))
	return out


## Isle `other`, seen from `one` (only where it is: isles() may not be ready yet).
static func _place_of(one: Dictionary, other: int) -> Dictionary:
	var mine := PLACES[one.id]
	var its := PLACES[other]
	var out_way := Vector2.from_angle(float(one.turn) - (0.0 if one.id == LANDING else PI / 2.0))  # (from the storm to it)
	if one.id == LANDING:
		out_way = -out_way
	var middle := Vector2(one.at) - out_way * float(mine[1])
	return {"at": middle + out_way.rotated(float(its[0]) - float(mine[0])) * float(its[1])}


static func _over(world_seed: int, one: Dictionary, c: Vector2i, up: float) -> Vector3:
	return Vector3(c.x + 0.5, surface(world_seed, one, c.x, c.y) + 1.0 + up, c.y + 0.5)


## How the storm throws back whoever is at `pos`, in blocks a second. `open`: the great spire burns.
static func push(world_seed: int, pos: Vector3, open: bool) -> Vector3:
	if not exists() or pos.y < LEVEL - 40.0 or open and eye_open:
		return Vector3.ZERO
	var off := Vector2(pos.x, pos.z) - center(world_seed)
	var wall := WALL if open else SHUT
	var d := off.length()
	if d > wall:
		return Vector3.ZERO
	var dir := off / d if d > 0.01 else -way(world_seed)
	var f := smoothstep(wall, wall - 12.0, d) * PUSH
	return Vector3(dir.x * f, 0.0, dir.y * f)


## Where whoever falls off isle `one` at `pos` is set down again: by the wind that leads on from it, on firm ground.
static func back_on(world_seed: int, one: Dictionary) -> Vector3:
	var c := camp_cell(one) if one.id == LANDING else tower_spot(one) + facing(one) * 7
	return _over(world_seed, one, c, 0.05)


## The isle nearest to `pos` (never the Eye).
static func nearest(world_seed: int, pos: Vector3) -> Dictionary:
	var best := {}
	var least := INF
	for one: Dictionary in isles(world_seed):
		var d := Vector2(pos.x, pos.z).distance_to(one.at) - float(one.radius)
		if one.id != EYE and d < least:
			least = d
			best = one
	return best


# --- Worlds from before the isles ---------------------------------------------------------------

## Whether the isles can be there in a world where the cells of `edits` have been changed.
static func may_rise(world_seed: int, edits: Array) -> bool:
	var c := center(world_seed)
	return not edits.any(func(e: Vector3i) -> bool: return e.y > LEVEL - 40 and Vector2(e.x, e.z).distance_to(c) < REACH)
