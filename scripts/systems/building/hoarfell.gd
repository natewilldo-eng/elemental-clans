class_name Hoarfell
extends RefCounted
## S25-1 (terrain version 17): Hoarfell, the ninth land (docs/HOARFELL.md): a mountain of rock and old ice alone in the open sea beyond Bellhaven, in
## four steps with a cliff between each two, crevasses across its glacier, and a camp with a fire on every step. Pure functions of the seed. Only
## open sea is changed.
##
##   Hoarfell.center(seed)          -> Vector2: the middle of the mountain
##   Hoarfell.on(seed, x, z)        -> true on its land
##   Hoarfell.ground(seed, x, z, was)  its height there, where the sea bed was at `was`
##   Hoarfell.column(seed, x, z, h)    a column of it, as TerrainGenerator._column_v4 gives columns
##   Hoarfell.camp_spot(seed, i)    -> Vector3: where one stands beside the fire of camp i (0: by the shore, 3: on the top)
##
## Worlds where somebody had changed something there before stay version 16 (may_rise).

const REACH := 100.0
## How high the steps are, and how far out from the middle each goes.
const STEPS := 4
const LEVEL_0 := 28
const TOP := 100
## Crevasses: half as wide at the bottom, and at the top.
const NARROW := 2.2
const WIDE := 5.8
## A place where the rock shows through the ice of a cliff, with rings in it: half as wide.
const WINDOW := 5.0
## A camp: the level ground round its fire.
const CAMP := 5.5
## Open sea this wide is wanted all round.
const OPEN := 45.0
const TRIES := 280
const NOWHERE := -1000000

# (Not const: the terrain is made on many threads, see Ruins.AROUND.)
static var LEVELS: Array[int] = [28, 48, 72, 100]
static var EDGES: Array[float] = [74.0, 56.0, 39.0, 23.0]
## How deep the crevasses of a step go (0: it has none).
static var DEPTHS: Array[int] = [0, 15, 19, 0]
## Where things are round the mountain, as angles from the way to Bellhaven: the camps, the windows (in the cliff up to step i), and the crevasses of each step.
static var CAMPS: Array[float] = [0.0, 0.75, 3.05, 5.35]
static var WINDOWS: Array[float] = [0.0, 0.4, 2.75, 5.65]
static var CRACKS: Array = [[], [1.4, 2.1, 3.7, 5.2], [3.75, 4.75, 1.9, 0.6], []]
## S25-3: true once its beacon burns again (RimeSync): no cold, no gusts, nothing that stirs in the ice. The land itself does not change.
static var calm := false
static var _centers: Dictionary = {}  # seed -> Vector2
static var _built: Dictionary = {}  # seed -> {Vector2i: {y: block}}
static var _lanes: Dictionary = {}
static var _mutex := Mutex.new()


static func exists() -> bool:
	return TerrainGenerator.version >= 17


# --- Where --------------------------------------------------------------------------------------

## The `n`-th place where it might be: round Bellhaven, further and further out.
static func maybe(world_seed: int, n: int) -> Vector2:
	var b := Bellhaven.center(world_seed)
	var turn := (b - Lightspire.center(world_seed)).angle() + TAU * float(n % 20) / 20.0
	return (b + Vector2.from_angle(turn) * (275.0 + 45.0 * floorf(n / 20.0))).round()


## How wide the open sea round `at` is, at its narrowest; -INF where another land is in the way.
static func _open(world_seed: int, at: Vector2) -> float:
	if at.distance_to(Lightspire.center(world_seed)) < REACH + Lightspire.RADIUS or at.distance_to(StormIsles.center(world_seed)) < StormIsles.SHUT:
		return -INF
	var out := INF
	for k in 13:
		var q := at + (Vector2.from_angle(TAU * k / 12.0) * 72.0 if k < 12 else Vector2.ZERO)
		out = minf(out, TerrainGenerator.out_to_sea(world_seed, roundi(q.x), roundi(q.y)))
		if out < 0.0:
			return out
	return out


static func center(world_seed: int) -> Vector2:
	_mutex.lock()
	var known: Variant = _centers.get(world_seed)
	_mutex.unlock()
	if known != null:
		return known
	var best := maybe(world_seed, 0)
	var most := -INF
	for n in TRIES:
		var p := maybe(world_seed, n)
		var o := _open(world_seed, p)
		if o > most:
			most = o
			best = p
		if o >= OPEN:
			break
	_mutex.lock()
	_centers[world_seed] = best
	_mutex.unlock()
	return best


static func middle(world_seed: int) -> Vector2i:
	return Vector2i(center(world_seed))


static func near(world_seed: int, pos: Vector3, reach := REACH) -> bool:
	return exists() and pos.y >= Underhaven.FROM and Vector2(pos.x, pos.z).distance_squared_to(center(world_seed)) < reach * reach


## The way from the middle to Bellhaven, which everything round the mountain is told from.
static func _front(world_seed: int) -> float:
	return (Bellhaven.center(world_seed) - center(world_seed)).angle()


# --- The shape ----------------------------------------------------------------------------------

## The mountain at x, z without its beach: {h, step (which one it is on), rim (blocks in from the edge of that step), crack (true down in a crevasse),
## window (true where rock shows in the cliff), needle}. {} outside.
static func at(world_seed: int, x: int, z: int) -> Dictionary:
	var c := center(world_seed)
	var off := Vector2(x, z) - c
	var far := off.length()
	if far >= REACH:
		return {}
	var n := TerrainGenerator._noises_for(world_seed)
	var turn := off.angle() - _front(world_seed)
	var bend: float = n.hills.get_noise_2d(x * 1.7 + 900.0, z * 1.7) * 5.0 + n.bumps.get_noise_2d(x * 1.3, z * 1.3 + 70.0) * 1.8
	var bump: float = n.bumps.get_noise_2d(x * 0.9 + 40.0, z * 0.9) * 1.6
	var r := far + bend * clampf((far - 8.0) / 20.0, 0.0, 1.0)
	var step := -1
	while step < STEPS - 1 and r <= EDGES[step + 1]:
		step += 1
	if step < 0:  # the beach, and down into the sea
		return {"h": roundi(LEVELS[0] - (r - EDGES[0]) * 0.9 + bump * 0.4), "step": -1, "rim": 0.0, "crack": false, "window": false, "needle": false}
	var rim := EDGES[step] - r
	var h := float(LEVELS[step]) + bump * smoothstep(1.0, 6.0, rim)
	var window := false
	if step > 0:
		window = absf(_aside(turn, WINDOWS[step], far)) < WINDOW
		# A ledge half way up the cliff, here and there, and always beside the rings.
		var ledge: float = n.flowers.get_noise_2d(x * 0.35, z * 0.35 + 300.0)
		if rim < 2.6 and (ledge > 0.12 or window):
			h = lerpf(LEVELS[step - 1], LEVELS[step], 0.5 + 0.18 * signf(ledge))
	var out := {"h": 0, "step": step, "rim": rim, "crack": false, "window": window, "needle": false}
	if DEPTHS[step] > 0 and rim > 0.0:
		var bottom := float(LEVELS[step] - DEPTHS[step])
		var inner: float = EDGES[step + 1] + 1.0
		for a: float in CRACKS[step]:
			var d := absf(_aside(turn, a, far) + n.hills.get_noise_2d(x * 4.0, z * 4.0 + 500.0) * 3.0)
			if absf(angle_difference(turn, a)) > 1.0 or d >= WIDE + 1.0:
				continue
			var in_the_middle := Vector2.from_angle(a + _front(world_seed)) * ((EDGES[step] + inner) * 0.5)
			if off.distance_to(in_the_middle) < 1.6:
				out.needle = true
				h = LEVELS[step] + 10.0
			elif d < WIDE and r > inner + 0.5:
				var up := smoothstep(NARROW, WIDE, d)
				h = minf(h, bottom + (h - bottom) * up * up)
				out.crack = d < WIDE - 1.0
	for i in STEPS:  # the camps stand on level ground
		var m := camp_at(world_seed, i)
		var from := Vector2(x, z).distance_to(Vector2(m))
		if from < CAMP + 2.0 and (i == step or from < CAMP):
			h = lerpf(LEVELS[i], h, smoothstep(CAMP - 1.0, CAMP + 2.0, from))
	out.h = roundi(h)
	return out


## How many blocks `turn` is aside from `a`, `far` out.
static func _aside(turn: float, a: float, far: float) -> float:
	return angle_difference(a, turn) * far


static func on(world_seed: int, x: int, z: int) -> bool:
	if not exists() or Vector2(x, z).distance_squared_to(center(world_seed)) >= REACH * REACH:
		return false
	return int(at(world_seed, x, z).h) >= TerrainGenerator.SEA_LEVEL


## The height of the ground at x, z, where the sea bed was at `was`.
static func ground(world_seed: int, x: int, z: int, was: int) -> int:
	if was >= TerrainGenerator.SEA_LEVEL or Vector2(x, z).distance_squared_to(center(world_seed)) >= REACH * REACH:
		return was
	return maxi(was, int(at(world_seed, x, z).h))


## Where the fire of camp `i` stands.
static func camp_at(world_seed: int, i: int) -> Vector2i:
	var a := CAMPS[i] + _front(world_seed)
	var far: float = [66.0, 47.0, 31.5, 15.0][i]
	return Vector2i((center(world_seed) + Vector2.from_angle(a) * far).round())


## Where one stands beside it: on the side of the middle.
static func camp_spot(world_seed: int, i: int) -> Vector3:
	var m := camp_at(world_seed, i)
	var to := (center(world_seed) - Vector2(m)).normalized() * 2.0
	return Vector3(m.x + roundi(to.x) + 0.5, LEVELS[i] + 1.05, m.y + roundi(to.y) + 0.5)


## The fire of each camp. (Not a copy.)
static func fires(world_seed: int) -> Array:
	return range(STEPS).map(func(i: int) -> Vector3i:
		var m := camp_at(world_seed, i)
		return Vector3i(m.x, LEVELS[i] + 1, m.y))


## Column x, z of this land, its ground at `h`.
static func column(world_seed: int, x: int, z: int, h: int) -> Dictionary:
	var a := at(world_seed, x, z)
	var r := TerrainGenerator.roll(world_seed ^ 0x40a2f, x, z)
	var step: int = a.step
	var stuff: int = TerrainGenerator.FROST_STONE
	var top: int = TerrainGenerator.SNOW
	if a.needle:
		top = TerrainGenerator.FROST_STONE
	elif a.crack:
		stuff = TerrainGenerator.BLUE_ICE
		top = TerrainGenerator.SOFT_SNOW if h <= LEVELS[step] - DEPTHS[step] + 1 else TerrainGenerator.BLUE_ICE
	elif step > 0 and float(a.rim) < 7.0:  # the cliff
		var glass: bool = step > 1 and not a.window
		stuff = TerrainGenerator.FROST_STONE if a.window else TerrainGenerator.GLASS_ICE if glass else TerrainGenerator.BLUE_ICE
		if glass and float(a.rim) < 3.6 or a.window and float(a.rim) < 2.6:
			top = stuff
	elif step == 1 or step == 2:
		stuff = TerrainGenerator.BLUE_ICE
		if TerrainGenerator._noises_for(world_seed).flowers.get_noise_2d(x * 0.7 + 90.0, z * 0.7) > 0.3 + r * 0.08:
			top = TerrainGenerator.BLUE_ICE  # (bare patches of the glacier)
	elif step < 0 and h <= TerrainGenerator.SEA_LEVEL + 2 and r < 0.6:
		top = TerrainGenerator.FROST_STONE
	var col := {"h": h, "top": h, "tree": {}, "trees": [], "flower": false, "plant": TerrainGenerator.AIR, "ground": top, "rock": true, "rock_block": stuff,
		"sky": Vector2i(1, 0), "site": null, "falls": {}, "under": TerrainGenerator.SNOW if top == TerrainGenerator.SNOW else top}
	var part: Dictionary = (built(world_seed).get(Vector2i(x, z), {}) as Dictionary).duplicate()
	if step > 1 and a.window and float(a.rim) < 5.0:  # rings, one over the other
		var side := _aside((Vector2(x, z) - center(world_seed)).angle() - _front(world_seed), WINDOWS[step], center(world_seed).distance_to(Vector2(x, z)))
		if absf(side) < 1.1:
			for y in range(LEVELS[step - 1] + 6, LEVELS[step], 6):
				if y < h:
					part[y] = TerrainGenerator.ICE_RING
	if a.needle:
		for y: int in [h - 1, h - 4]:
			part[y] = TerrainGenerator.ICE_RING
	if not part.is_empty():
		col["ruin"] = part
		for y: int in part:
			if part[y] != TerrainGenerator.AIR:
				col.top = maxi(int(col.top), y)
	return col


# --- What stands there --------------------------------------------------------------------------

## Everything that was built or has grown here: {Vector2i(x, z): {y: block}}. (Not a copy.)
static func built(world_seed: int) -> Dictionary:
	_mutex.lock()
	var known: Variant = _built.get(world_seed)
	_mutex.unlock()
	if known != null:
		return known
	var cells := {}
	_cornices(world_seed, cells)
	_pines(world_seed, cells)
	_spikes(world_seed, cells)
	for i in STEPS:
		_camp(world_seed, i, cells)
	_beacon(world_seed, cells)
	_mutex.lock()
	if not _built.has(world_seed):
		_built[world_seed] = cells
	var out: Dictionary = _built[world_seed]
	_mutex.unlock()
	return out


static func _put(cells: Dictionary, x: int, y: int, z: int, block: int) -> void:
	(cells.get_or_add(Vector2i(x, z), {}) as Dictionary)[y] = block


## Brows of glass ice that hang out over the upper two cliffs, with icicles, but not over the rings.
static func _cornices(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	for x in range(-50, 51):
		for z in range(-50, 51):
			var a := at(world_seed, c.x + x, c.y + z)
			var step: int = a.step
			if step < 1 or step > 2 or a.crack or a.needle:
				continue
			var out: float = float(a.rim) - (EDGES[step] - EDGES[step + 1])  # (0 at the foot of the next cliff, less further out)
			var turn := Vector2(x, z).angle() - _front(world_seed)
			if out < -2.4 or absf(_aside(turn, WINDOWS[step + 1], Vector2(x, z).length())) < WINDOW + 2.0:
				continue
			var y := LEVELS[step + 1]
			_put(cells, c.x + x, y, c.y + z, TerrainGenerator.GLASS_ICE)
			if out > -1.5:
				_put(cells, c.x + x, y - 1, c.y + z, TerrainGenerator.GLASS_ICE)
			var r := TerrainGenerator.roll(world_seed ^ 0x1c1c1e, x, z)
			if r < 0.3:
				for d in range(1, 2 + int(r * 12.0)):
					_put(cells, c.x + x, y - d, c.y + z, TerrainGenerator.GLASS_ICE)


static func _free(world_seed: int, p: Vector2i, step: int, clear: float) -> Dictionary:
	var a := at(world_seed, p.x, p.y)
	if a.is_empty() or a.step != step or a.crack or a.needle or float(a.rim) < clear or (step < STEPS - 1 and float(a.rim) > EDGES[step] - EDGES[step + 1] - 4.0):
		return {}
	for i in STEPS:
		if Vector2(p).distance_to(Vector2(camp_at(world_seed, i))) < CAMP + 4.0:
			return {}
	return a


## Pines bent under the snow, on the two lower steps.
static func _pines(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	for k in 60:
		var step := 0 if k < 46 else 1
		var far := lerpf(EDGES[step + 1] + 5.0, EDGES[step] - 4.0, TerrainGenerator.roll(world_seed ^ 0x9147, k, 1))
		var p := c + Vector2i((Vector2.from_angle(k * 2.4) * far).round())
		var a := _free(world_seed, p, step, 4.0)
		if a.is_empty():
			continue
		var y: int = a.h
		var tall := 5 + int(TerrainGenerator.roll(world_seed ^ 0x9148, k, 2) * 5.0)
		for h in range(1, tall + 1):
			_put(cells, p.x, y + h, p.y, TerrainGenerator.PINE_LOG)
		for h in range(2, tall + 2):
			var under := tall + 1 - h  # wide boughs and narrow ones by turns, down from the tip
			var wide := clampf(0.6 + under * 0.35, 0.0, 2.3) if under % 2 == 1 else clampf(0.4 + under * 0.32, 0.0, 1.5)
			for dx in range(-2, 3):
				for dz in range(-2, 3):
					if Vector2(dx, dz).length() <= wide and not (dx == 0 and dz == 0 and h <= tall):
						_put(cells, p.x + dx, y + h, p.y + dz, TerrainGenerator.PINE_NEEDLES)
		_put(cells, p.x, y + tall + 1, p.y, TerrainGenerator.PINE_NEEDLES)
		_put(cells, p.x, y + tall + 2, p.y, TerrainGenerator.SNOW)


## Spikes of blue ice that lean out of the snow.
static func _spikes(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	for k in 54:
		var step := k % 3
		var far := lerpf(EDGES[step + 1] + 5.0, EDGES[step] - 4.0, TerrainGenerator.roll(world_seed ^ 0x5b1ce, k, 1))
		var p := c + Vector2i((Vector2.from_angle(k * 2.4 + 1.1) * far).round())
		var a := _free(world_seed, p, step, 4.0)
		if a.is_empty() or cells.has(p):
			continue
		var lean: Vector2 = Vector2.from_angle(TerrainGenerator.roll(world_seed ^ 0x5b1cf, k, 2) * TAU) * 0.4
		var tall := 3 + int(TerrainGenerator.roll(world_seed ^ 0x5b1d0, k, 3) * 5.0)
		for h in range(0, tall):
			var wide := 1.5 * (1.0 - float(h) / tall)
			for dx in range(-3, 4):
				for dz in range(-3, 4):
					if (Vector2(dx, dz) - lean * h).length() <= wide:
						_put(cells, p.x + dx, int(a.h) + h, p.y + dz, TerrainGenerator.BLUE_ICE)


## Camp `i`: a fire in the lee of a wall, two beds, a chest's place kept free, a lantern.
static func _camp(world_seed: int, i: int, cells: Dictionary) -> void:
	var m := camp_at(world_seed, i)
	var y := LEVELS[i]
	var out := (Vector2(m) - center(world_seed)).normalized()
	for dx in range(-6, 7):
		for dz in range(-6, 7):
			var d := Vector2(dx, dz)
			if d.length() > CAMP - 0.5:
				continue
			var there: Dictionary = cells.get_or_add(m + Vector2i(dx, dz), {})
			for h: int in there.keys():
				there.erase(h)
			if d.length() < 2.3:
				_put(cells, m.x + dx, y, m.y + dz, TerrainGenerator.FROST_STONE)
			if d.length() > CAMP - 1.7 and d.normalized().dot(out) > 0.35:  # the wall, on the side of the sea
				for h in range(1, 4 - (1 if TerrainGenerator.roll(world_seed ^ 0xca3b, m.x + dx, m.y + dz) < 0.35 else 0)):
					_put(cells, m.x + dx, y + h, m.y + dz, TerrainGenerator.FROST_STONE if h < 3 else TerrainGenerator.SNOW)
	_put(cells, m.x, y + 1, m.y, BlockLibrary.HEARTH)
	var side := Vector2i(roundi(-out.y), roundi(out.x)) if absf(out.x) > absf(out.y) else Vector2i(roundi(-out.y), 0)
	if side == Vector2i.ZERO:
		side = Vector2i(0, 1)
	for s: int in [-1, 1]:
		var b := m + side * 3 * s
		_put(cells, b.x, y + 1, b.y, BlockLibrary.BED)
		_put(cells, b.x, y + 1, b.y + 1, BlockLibrary.BED_HEAD)


## The cold beacon in the middle of the top.
static func _beacon(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	var y := LEVELS[STEPS - 1]
	for dx in range(-4, 5):
		for dz in range(-4, 5):
			var d := Vector2(dx, dz).length()
			var ground_y: int = at(world_seed, c.x + dx, c.y + dz).h
			for h in range(mini(ground_y - y, 0), 13):
				var b := -1
				if h <= 1 and d <= 4.2 or h == 2 and d <= 3.0:
					b = TerrainGenerator.FROST_STONE
				elif h > 2 and h < 9 and d <= 1.0:
					b = TerrainGenerator.FROST_STONE
				elif h == 9 and d <= 2.3:
					b = TerrainGenerator.FROST_STONE
				elif h > 9 and h < 12 and d <= 1.5:
					b = TerrainGenerator.DARK_CRYSTAL if d < 1.0 else TerrainGenerator.GLASS_ICE
				elif h == 12 and d < 1.0:
					b = TerrainGenerator.DARK_CRYSTAL
				if b >= 0:
					_put(cells, c.x + dx, y + h, c.y + dz, b)


## Whether `cell` is part of a camp's fire, which nobody can put out.
static func is_fire(world_seed: int, cell: Vector3i) -> bool:
	return near(world_seed, Vector3(cell)) and fires(world_seed).has(cell)


# --- The way there ------------------------------------------------------------------------------

## The wind from the raft over Bellhaven to the first camp, and the one back, as StormIsles.lanes gives them (once the Salvor is beaten).
static func lanes(world_seed: int) -> Array:
	if not _lanes.has(world_seed):  # (only ever asked on the main thread)
		var up := Bellhaven.bell_up(world_seed)
		var camp := camp_spot(world_seed, 0)
		var out := (Vector2(camp.x, camp.z) - center(world_seed)).normalized()
		var aside := Vector3(-out.y, 0, out.x)
		var land := camp + aside * 2.0
		var from := up + Vector3(0, 1.2, -4.0)
		var off := camp + aside * 8.0
		off.y = TerrainGenerator.height_at(world_seed, floori(off.x), floori(off.z)) + 2.2
		var back := up + Vector3(2.0, 0.1, -3.0)
		var high := Vector3.UP * 40.0
		_lanes[world_seed] = [{"from": StormIsles.SEA, "to": StormIsles.SEA, "points": StormIsles._curve(from, from.lerp(land, 0.2) + high, from.lerp(land, 0.8) + high, land)},
			{"from": StormIsles.SEA, "to": StormIsles.SEA, "points": StormIsles._curve(off, off.lerp(back, 0.2) + high, off.lerp(back, 0.8) + high, back)}]
	return _lanes[world_seed]


## Whether `pos` is in one of those winds, high over the sea: nobody could follow there.
static func in_wind(world_seed: int, pos: Vector3) -> bool:
	if not exists() or pos.y < TerrainGenerator.SEA_LEVEL + 12.0:
		return false
	for l: Dictionary in lanes(world_seed):
		var points: PackedVector3Array = l.points
		for i in points.size() - 1:
			if Geometry3D.get_closest_point_to_segment(pos, points[i], points[i + 1]).distance_squared_to(pos) < 16.0:
				return true
	return false


# --- Older worlds -------------------------------------------------------------------------------

## Whether the mountain can be there in a world where the cells of `edits` have been changed.
static func may_rise(world_seed: int, edits: Array) -> bool:
	var c := center(world_seed)
	return not edits.any(func(e: Vector3i) -> bool: return Vector2(e.x, e.z).distance_squared_to(c) < REACH * REACH)


## Where somebody at `pos` is once it has risen: beside it if they were in its way.
static func clear_of(world_seed: int, pos: Vector3) -> Vector3:
	var c := center(world_seed)
	var off := Vector2(pos.x, pos.z) - c
	if off.length() >= REACH or pos.y > TOP + 20.0:
		return pos
	var p := c + (off.normalized() if off.length() > 0.5 else Vector2.RIGHT) * (REACH + 2.0)
	return Vector3(p.x, maxf(pos.y, TerrainGenerator.SEA_LEVEL + 0.6), p.y)
