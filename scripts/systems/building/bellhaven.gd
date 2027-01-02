class_name Bellhaven
extends RefCounted
## S24-1 (terrain version 16): Bellhaven, the eighth land (docs/BELLHAVEN.md): a city under a dome of glass on the bed of a deep basin in the open
## sea, where lights were seen under the water (StormMurals), and a raft over it. Pure functions of the seed. Only open sea is changed.
##
##   Bellhaven.center(seed)      -> Vector2: the middle of the dome
##   Bellhaven.on(seed, x, z)    -> true where the sea bed is this land's
##   Bellhaven.column(seed, x, z, h)  a column of it, as TerrainGenerator._column_v4 gives columns
##   Bellhaven.in_dome(seed, pos)     -> true in the dry air under the dome
##   Bellhaven.has_air(seed, pos)     -> true where a swimmer can breathe: in a stream of bubbles, or along the bell's chain
##
## Worlds where somebody had changed something there before stay version 15 (may_sink).

## The city's ground, and how far out from the middle everything lies.
const FLOOR := -30
const REACH := 112.0
## The dome: half its width (to the outside of the glass), and how high it is for each block of that.
const DOME := 31.5
const TALL := 0.8
## The level ground under and round it.
const FLAT := 39.0
## Half the width of the streets, and of the gates they lead to; how high the gates are.
const STREET := 1
const GATE_HIGH := 4
## The seven lamps round the city.
const LAMPS := 7
const LAMPS_OUT := 47.0
## The bell's chain, from the middle of the city.
const CHAIN := Vector2i(0, 11)
## The raft: half its width. Its deck is at the height of the sea.
const RAFT := 5
const BUBBLES := 16
## A stream of bubbles: how wide, and how high it can be breathed.
const STREAM := 1.7
const STREAM_HIGH := 26.0
const CHAIN_AIR := 2.2
## Open sea this wide is wanted round the middle.
const WIDE := 50.0
const TRIES := 112

# (Not const: the terrain is made on many threads, see Ruins.AROUND.)
static var WAYS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
static var CORALS: Array[int] = [TerrainGenerator.CORAL_RED, TerrainGenerator.CORAL_GOLD, TerrainGenerator.CORAL_VIOLET]
static var _centers: Dictionary = {}  # seed -> Vector2
static var _built: Dictionary = {}  # seed -> {Vector2i(x, z): {y: block}}
static var _lanes: Dictionary = {}  # seed -> lanes
static var _mutex := Mutex.new()


static func exists() -> bool:
	return TerrainGenerator.version >= 16


# --- Where --------------------------------------------------------------------------------------

## The `n`-th place where the lights might be: far out from the Storm Isles, all round.
static func maybe(world_seed: int, n: int) -> Vector2:
	var turn := StormIsles.way(world_seed).angle() + PI * 0.5 + TAU * float(n % 16) / 16.0
	return StormIsles.center(world_seed) + Vector2.from_angle(turn) * (360.0 + 60.0 * floorf(n / 16.0))


## Whether there is open sea all round `at`, so wide that it is deep too.
static func is_deep(world_seed: int, at: Vector2) -> bool:
	for d: Vector2 in [Vector2.ZERO, Vector2(34, 0), Vector2(-34, 0), Vector2(0, 34), Vector2(0, -34)]:
		if TerrainGenerator.out_to_sea(world_seed, roundi(at.x + d.x), roundi(at.y + d.y)) < WIDE:
			return false
	return true


## S24-4: the Salvor is beaten: bellfins live in the city (SalvorSync sets it on every peer).
static var freed := false


static func center(world_seed: int) -> Vector2:
	_mutex.lock()
	var known: Variant = _centers.get(world_seed)
	_mutex.unlock()
	if known != null:
		return known
	var out := Vector2.INF
	for n in TRIES:
		if is_deep(world_seed, maybe(world_seed, n)):
			out = maybe(world_seed, n)
			break
	if out == Vector2.INF:  # (no wide sea out there: in the first sea then, half way between Lightspire and the far shore)
		out = Lightspire.center(world_seed) + StormIsles.way(world_seed) * ((Lightspire.RADIUS + TerrainGenerator.FIRST_SEA_RADIUS) * 0.5 + 4.0)
	out = out.round()
	_mutex.lock()
	_centers[world_seed] = out
	_mutex.unlock()
	return out


static func middle(world_seed: int) -> Vector2i:
	return Vector2i(center(world_seed))


## How much x, z belongs to the basin: 0 outside, 1 where it is as deep as it gets.
static func weight(world_seed: int, x: int, z: int) -> float:
	if not exists():
		return 0.0
	var d := Vector2(x, z).distance_to(center(world_seed))
	if d >= REACH:
		return 0.0
	return (1.0 - smoothstep(64.0, REACH - 2.0, d)) * smoothstep(3.0, 14.0, TerrainGenerator.out_to_sea(world_seed, x, z))


static func on(world_seed: int, x: int, z: int) -> bool:
	return weight(world_seed, x, z) > 0.0


## Near enough to the middle to be here at all, whatever the height.
static func near(world_seed: int, pos: Vector3, reach := REACH) -> bool:
	return exists() and pos.y >= Underhaven.FROM and Vector2(pos.x, pos.z).distance_squared_to(center(world_seed)) < reach * reach


## How far out `pos` is in the dome: below 1 is inside, about 1 the glass.
static func _out(world_seed: int, pos: Vector3) -> float:
	var c := center(world_seed) + Vector2(0.5, 0.5)
	return Vector3(pos.x - c.x, (pos.y - FLOOR - 0.5) / TALL, pos.z - c.y).length() / DOME


## Whether `pos` is in the dry air of the city.
static func in_dome(world_seed: int, pos: Vector3) -> bool:
	return near(world_seed, pos, DOME + 1.0) and pos.y > FLOOR - 0.5 and _out(world_seed, pos) < 1.0


## Whether the block `id` at `cell` is the dome's own glass or brass, which nobody can break.
static func is_shell(world_seed: int, cell: Vector3i, id: int) -> bool:
	if not (id == TerrainGenerator.TIDE_GLASS or id == TerrainGenerator.BRASS) or cell.y <= FLOOR or not near(world_seed, Vector3(cell), DOME + 1.0):
		return false
	return Vector3(cell.x - middle(world_seed).x, (cell.y - FLOOR) / TALL, cell.z - middle(world_seed).y).length() > DOME - 1.45


## Whether water keeps out of `cell` whatever is dug there: the dome, and the ground under it.
static func keeps_dry(world_seed: int, cell: Vector3i) -> bool:
	if not near(world_seed, Vector3(cell), DOME + 1.0):
		return false
	var at := Vector3(cell) + Vector3.ONE * 0.5
	return _out(world_seed, at) < 1.0 if cell.y > FLOOR else Vector2(at.x, at.z).distance_to(center(world_seed)) < DOME


## Whether `pos` is down in the basin, in the water or in the city.
static func deep_down(world_seed: int, pos: Vector3) -> bool:
	return pos.y < TerrainGenerator.SEA_LEVEL - 3.0 and near(world_seed, pos)


## Whether somebody whose head is at `pos`, under water, has air there.
static func has_air(world_seed: int, pos: Vector3) -> bool:
	if in_dome(world_seed, pos):
		return true
	if not deep_down(world_seed, pos):
		return near(world_seed, pos, 20.0) and _off_chain(world_seed, pos) < CHAIN_AIR
	if _off_chain(world_seed, pos) < CHAIN_AIR:
		return true
	if DeepPlaces.in_vent(world_seed, pos - Vector3(0, 1.6, 0)) >= 0:
		return true
	for v: Vector3 in bubbles(world_seed):
		if pos.y > v.y - 1.0 and pos.y < v.y + STREAM_HIGH and Vector2(pos.x - v.x, pos.z - v.z).length() < STREAM:
			return true
	return false


static func _off_chain(world_seed: int, pos: Vector3) -> float:
	var c := bell_down(world_seed)
	return Vector2(pos.x - c.x, pos.z - c.z).length()


# --- The ground ---------------------------------------------------------------------------------

## The sea bed at x, z, where it was at `was` before.
static func ground(world_seed: int, x: int, z: int, was: int) -> int:
	var w := weight(world_seed, x, z)
	if w <= 0.0 or was >= TerrainGenerator.SEA_LEVEL:
		return was
	var d := Vector2(x, z).distance_to(center(world_seed))
	var n := TerrainGenerator._noises_for(world_seed)
	var rough := n.hills.get_noise_2d(x * 1.9 + 300.0, z * 1.9) * 7.0 + n.bumps.get_noise_2d(x * 1.6, z * 1.6) * 1.6
	var bed := FLOOR + rough * smoothstep(FLAT, FLAT + 22.0, d) + 5.0 * smoothstep(50.0, 95.0, d)
	return mini(was, roundi(lerpf(lerpf(was, bed, w), DeepPlaces.LEVEL, DeepPlaces.levelled(world_seed, x, z))))


## Column x, z of this land, its ground at `h`.
static func column(world_seed: int, x: int, z: int, h: int) -> Dictionary:
	var p := Vector2i(x, z)
	var d := Vector2(p).distance_to(center(world_seed))
	var r := TerrainGenerator.roll(world_seed ^ 0x6be11, x, z)
	var n := TerrainGenerator._noises_for(world_seed)
	var bed: int = TerrainGenerator.SHELL_SAND if n.flowers.get_noise_2d(x * 0.8, z * 0.8) + r * 0.2 > 0.3 else TerrainGenerator.SAND
	var steep := absi(TerrainGenerator.height_at(world_seed, x + 3, z) - TerrainGenerator.height_at(world_seed, x - 3, z)) \
		+ absi(TerrainGenerator.height_at(world_seed, x, z + 3) - TerrainGenerator.height_at(world_seed, x, z - 3))
	var rock := steep >= 8
	var col := {"h": h, "top": TerrainGenerator.SEA_LEVEL, "tree": {}, "trees": [], "flower": false, "plant": TerrainGenerator.AIR,
		"ground": TerrainGenerator.SEA_STONE if rock else bed, "rock": rock, "rock_block": TerrainGenerator.SEA_STONE, "sky": Vector2i(1, 0),
		"water": true, "bath": true, "site": null, "falls": {}}
	if not rock:
		col["under"] = bed
	var part := {}
	if d < DOME + 2.0:
		_dome(world_seed, x, z, part)
	var more: Dictionary = built(world_seed).get(p, {})
	part.merge(more, true)
	if not part.is_empty():
		col["ruin"] = part
		col["deep"] = true  # (its lights are looked for everywhere)
		for y: int in part:
			if part[y] != TerrainGenerator.AIR:
				col.top = maxi(int(col.top), y)
	return col


## The dome over x, z: glass between ribs of brass, air under it, and the paving.
static func _dome(world_seed: int, x: int, z: int, out: Dictionary) -> void:
	var off := Vector2i(x, z) - middle(world_seed)
	var flat := Vector2(off).length()
	if flat > DOME:
		return
	out[FLOOR] = TerrainGenerator.PEARL_BRICKS if mini(absi(off.x), absi(off.y)) <= STREET or flat < 13.0 else TerrainGenerator.MOSS
	var gate := mini(absi(off.x), absi(off.y)) <= STREET
	for y in range(FLOOR + 1, FLOOR + ceili(DOME * TALL) + 2):
		var o := Vector3(off.x, (y - FLOOR) / TALL, off.y).length()
		if o > DOME:
			break
		if o <= DOME - 1.45:
			out[y] = TerrainGenerator.AIR
			continue
		if gate and y <= FLOOR + GATE_HIGH:
			out[y] = TerrainGenerator.AIR
			continue
		var turn := fposmod(Vector2(off).angle() / TAU * 16.0 + 0.5, 1.0)
		var rib := absf(turn - 0.5) * TAU * flat / 16.0 < 0.75
		var ring := (y - FLOOR) in [1, 9, 17] or flat < 3.6 or Vector2(off - CHAIN).length() < 2.6
		var arch := y <= FLOOR + GATE_HIGH + 1 and mini(absi(off.x), absi(off.y)) <= STREET + 1
		out[y] = TerrainGenerator.BRASS if rib or ring or arch else TerrainGenerator.TIDE_GLASS


# --- What stands there --------------------------------------------------------------------------

## Everything that was built or has grown here: {Vector2i(x, z): {y: block}}. (Not a copy.)
static func built(world_seed: int) -> Dictionary:
	_mutex.lock()
	var known: Variant = _built.get(world_seed)
	_mutex.unlock()
	if known != null:
		return known
	var cells := {}
	_coral(world_seed, cells)
	_lower_town(world_seed, cells)
	_lamps(world_seed, cells)
	_city(world_seed, cells)
	_raft(world_seed, cells)
	DeepPlaces.build(world_seed, cells)  # S24-2
	for v: Vector3 in bubbles(world_seed):
		_vent(Vector3i(v.floor()), cells)
	_mutex.lock()
	if not _built.has(world_seed):
		_built[world_seed] = cells
	var out: Dictionary = _built[world_seed]
	_mutex.unlock()
	return out


static func _put(cells: Dictionary, x: int, y: int, z: int, block: int) -> void:
	(cells.get_or_add(Vector2i(x, z), {}) as Dictionary)[y] = block


## Lays `block` only where nothing is yet.
static func _add(cells: Dictionary, x: int, y: int, z: int, block: int) -> void:
	var there: Dictionary = cells.get_or_add(Vector2i(x, z), {})
	if not there.has(y):
		there[y] = block


static func _bed(world_seed: int, x: int, z: int) -> int:
	return TerrainGenerator.height_at(world_seed, x, z)


## How thick coral grows at x, z (kelp grows where it does not): the noise that divides the basin.
static func garden(world_seed: int, x: float, z: float) -> float:
	return TerrainGenerator._noises_for(world_seed).groves.get_noise_2d(x * 2.6 + 50.0, z * 2.6)


static func _coral(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	var salt := world_seed ^ 0x4c0a1
	const CELL := 7
	@warning_ignore("integer_division")
	var reach := int(REACH) / CELL
	for gz in range(-reach, reach + 1):
		for gx in range(-reach, reach + 1):
			var x := c.x + gx * CELL + int(TerrainGenerator.roll(salt, gx, gz) * CELL)
			var z := c.y + gz * CELL + int(TerrainGenerator.roll(salt ^ 3, gx, gz) * CELL)
			var d := Vector2(x - c.x, z - c.y).length()
			var g := garden(world_seed, x, z)
			if d < DOME + 6.0 or d > REACH - 12.0 or weight(world_seed, x, z) < 0.6 or absf(d - LAMPS_OUT) < 4.0 or TerrainGenerator.roll(salt ^ 5, gx, gz) > 0.35 + g * 1.6:
				continue
			if mini(absi(x - c.x), absi(z - c.y)) < 5 and d < 60.0:
				continue  # (the roads out of the gates)
			var y := _bed(world_seed, x, z)
			var kind := int(TerrainGenerator.roll(salt ^ 7, gx, gz) * 3.0)
			var block: int = CORALS[int(TerrainGenerator.roll(salt ^ 9, gx, gz) * 3.0) % 3]
			var size := 1.4 + 2.4 * TerrainGenerator.roll(salt ^ 11, gx, gz)
			if kind == 0:  # a round one
				for dx in range(-4, 5):
					for dz in range(-4, 5):
						for dy in range(0, 4):
							if Vector3(dx, dy * 1.2, dz).length() < size:
								_add(cells, x + dx, y + dy, z + dz, block)
			elif kind == 1:  # one that branches
				var tall := 3 + int(size * 1.6)
				for h in range(0, tall):
					_add(cells, x, y + h, z, block)
				for k in 5:
					var w := Vector2.from_angle(TAU * (k + TerrainGenerator.roll(salt ^ (20 + k), gx, gz)) / 5.0)
					var from := 1 + int(TerrainGenerator.roll(salt ^ (30 + k), gx, gz) * (tall - 2))
					for s in range(1, 4):
						var q := Vector2i((w * s).round())
						_add(cells, x + q.x, y + from + s, z + q.y, block)
						_add(cells, x + q.x, y + from + s - 1, z + q.y, block)
			else:  # a table on a foot
				for h in range(0, 2 + int(size * 0.6)):
					_add(cells, x, y + h, z, block)
				for dx in range(-4, 5):
					for dz in range(-4, 5):
						if Vector2(dx, dz).length() < size + 0.4:
							_add(cells, x + dx, y + 2 + int(size * 0.6), z + dz, block)


## What is left of the town outside the dome: broken walls and columns, along the roads that led to the gates.
static func _lower_town(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	var salt := world_seed ^ 0x70d3
	for w in 4:
		var way := WAYS[w]
		var side := Vector2i(-way.y, way.x)
		for a in range(33, 66):  # the road
			for b in range(-1, 2):
				var p := c + way * a + side * b
				if TerrainGenerator.roll(salt ^ w, p.x, p.y) < 1.1 - a / 80.0:
					_put(cells, p.x, _bed(world_seed, p.x, p.y), p.y, TerrainGenerator.CITY_STONE)
		for k in 4:
			for s: int in [-1, 1]:
				var p := c + way * (37 + k * 7) + side * 4 * s
				if (p - c).length() > LAMPS_OUT - 3.0 and (p - c).length() < LAMPS_OUT + 3.0:
					continue
				var y := _bed(world_seed, p.x, p.y)
				var tall := 1 + int(TerrainGenerator.roll(salt ^ 40, p.x, p.y) * 6.0)
				for h in range(1, tall + 1):
					_put(cells, p.x, y + h, p.y, TerrainGenerator.CARVED_STONE if h % 4 == 1 else TerrainGenerator.CITY_STONE)
	for k in 9:
		var a := TAU * (k + 0.5 * TerrainGenerator.roll(salt ^ 50, k, 1)) / 9.0
		var p := c + Vector2i((Vector2.from_angle(a) * (60.0 + 24.0 * TerrainGenerator.roll(salt ^ 51, k, 2))).round())
		if weight(world_seed, p.x, p.y) < 0.8:
			continue
		var y := _bed(world_seed, p.x, p.y)
		for dx in range(-4, 5):
			for dz in range(-3, 4):
				var edge := absi(dx) == 4 or absi(dz) == 3
				if not edge:
					_put(cells, p.x + dx, y, p.y + dz, TerrainGenerator.PEARL_BRICKS if TerrainGenerator.roll(salt, p.x + dx, p.y + dz) < 0.7 else TerrainGenerator.SAND)
					continue
				if dz == 3 and absi(dx) < 2:
					continue  # (where its door was)
				for h in range(-1, 1 + int(TerrainGenerator.roll(salt ^ 52, (p.x + dx) / 2, (p.y + dz) / 2) * 6.0)):
					if not (h == 2 and posmod(dx + dz, 3) == 0):
						_put(cells, p.x + dx, y + h, p.y + dz, TerrainGenerator.MOSSY_CITY_STONE if TerrainGenerator.roll(salt ^ h, p.x + dx, p.y + dz) < 0.35 else TerrainGenerator.PEARL_BRICKS)


## The foot of lamp `k` of the seven.
static func lamp(world_seed: int, k: int) -> Vector3i:
	var p := middle(world_seed) + Vector2i((Vector2.from_angle(TAU * (k + 0.25) / LAMPS) * LAMPS_OUT).round())
	return Vector3i(p.x, _bed(world_seed, p.x, p.y), p.y)


static func _lamps(world_seed: int, cells: Dictionary) -> void:
	for k in LAMPS:
		var f := lamp(world_seed, k)
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				var far := maxi(absi(dx), absi(dz))
				for h in range(-2, 13):
					var b := -1
					if h <= 0:
						b = TerrainGenerator.PEARL_BRICKS
					elif h == 1 and far == 2 and absi(dx) != absi(dz) or h <= 2 and far <= 1:
						b = TerrainGenerator.PEARL_BRICKS if h == 2 or far == 1 else TerrainGenerator.CARVED_STONE
					elif h <= 8 and far == 0:
						b = TerrainGenerator.CARVED_STONE
					elif h == 8 and far == 1 or h == 12 and far <= 1:
						b = TerrainGenerator.BRASS
					elif h in [9, 10, 11] and far <= 1:
						b = TerrainGenerator.LIGHT_CRYSTAL if far == 0 else TerrainGenerator.BRASS if absi(dx) == 1 and absi(dz) == 1 else TerrainGenerator.TIDE_GLASS
					if b >= 0:
						_put(cells, f.x + dx, f.y + h, f.z + dz, b)


## The city: the tower of the seventh lamp in the middle, and a quarter between each two streets.
static func _city(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed)
	for dx in range(-4, 5):
		for dz in range(-4, 5):
			var d := Vector2(dx, dz).length()
			for h in range(1, 23):
				var b := -1
				if h <= 14 and d <= 3.6:
					b = TerrainGenerator.PEARL_BRICKS if d > 2.4 else TerrainGenerator.AIR
					if d > 2.4 and h % 5 == 0:
						b = TerrainGenerator.CARVED_STONE
					if h in [7, 8, 12] and mini(absi(dx), absi(dz)) == 0:
						b = TerrainGenerator.TIDE_GLASS if d > 2.4 else b
				elif h == 15 and d <= 4.3:
					b = TerrainGenerator.BRASS if d > 3.3 else TerrainGenerator.PEARL_BRICKS
				elif h > 15 and h < 20 and d <= 3.2:
					b = TerrainGenerator.LIGHT_CRYSTAL if d < 1.5 else TerrainGenerator.TIDE_GLASS if d > 2.2 else TerrainGenerator.AIR
					if d > 2.2 and absi(dx) == absi(dz):
						b = TerrainGenerator.BRASS
				elif h >= 20 and d <= 3.6 - (h - 20) * 1.3:
					b = TerrainGenerator.BRASS
				if b >= 0:
					_put(cells, c.x + dx, FLOOR + h, c.y + dz, b)
	for h in [1, 2, 3]:  # its door, to the bell
		_put(cells, c.x, FLOOR + h, c.y + 3, TerrainGenerator.AIR)
		_put(cells, c.x, FLOOR + h, c.y + 4, TerrainGenerator.AIR)
	for h in range(1, 15):
		_put(cells, c.x, FLOOR + h, c.y - 2, BlockLibrary.LADDER + 3)  # (its wall is on the -z side)
	_put(cells, c.x, FLOOR + 15, c.y - 2, BlockLibrary.LADDER + 3)
	for a in 4:  # lamps where the streets leave the square
		for s: int in [-1, 1]:
			var side := Vector2i(-WAYS[a].y, WAYS[a].x)
			for out: int in [13, 24]:
				var p := c + WAYS[a] * out + side * 3 * s
				_put(cells, p.x, FLOOR + 1, p.y, TerrainGenerator.CARVED_STONE)
				_put(cells, p.x, FLOOR + 2, p.y, TerrainGenerator.PEARL_LAMP)
	for q in 4:
		var turn := Vector2i(1 if q in [0, 3] else -1, 1 if q < 2 else -1)
		_house(cells, c + turn * 12, turn, 4, 6 + q % 2 * 2, q)
		_house(cells, c + Vector2i(turn.x * 21, turn.y * 7), turn, 3, 4, q + 4)
		_house(cells, c + Vector2i(turn.x * 7, turn.y * 21), turn, 3, 5, q + 8)
		for g in 9:  # gardens
			var p := c + Vector2i(turn.x * (18 + g % 3), turn.y * (16 + g / 3))
			if Vector2(p - c).length() < DOME - 4.0:
				_add(cells, p.x, FLOOR + 1, p.y, [TerrainGenerator.FERN, TerrainGenerator.GLOWCAP, TerrainGenerator.FLOWER][(g + q) % 3])


## A house of the city, `half` from its middle to its walls, with a round roof. Its door looks along x to the street. What is in it: `kind`.
static func _house(cells: Dictionary, at: Vector2i, turn: Vector2i, half: int, high: int, kind: int) -> void:
	var y := FLOOR
	var door := -turn.x * half
	for dx in range(-half, half + 1):
		for dz in range(-half, half + 1):
			var edge := absi(dx) == half or absi(dz) == half
			var corner := absi(dx) == half and absi(dz) == half
			_put(cells, at.x + dx, y, at.y + dz, BlockLibrary.PLANKS)
			for h in range(1, high + half + 1):
				var b: int = TerrainGenerator.AIR
				if h <= high:
					if edge:
						b = TerrainGenerator.CARVED_STONE if corner else TerrainGenerator.PEARL_BRICKS
						if dx == door and dz == 0 and h <= 2:
							b = TerrainGenerator.AIR
						elif not corner and h % 4 == 2 and (absi(dz) == 2 or absi(dx) == 1) and dz != 0:
							b = TerrainGenerator.TIDE_GLASS
				else:
					var o := Vector3(dx, (h - high) * 1.15, dz).length()
					if o > half + 0.45:
						continue
					b = [TerrainGenerator.CORAL_RED, TerrainGenerator.BRASS, TerrainGenerator.CORAL_VIOLET, TerrainGenerator.CORAL_GOLD][kind % 4] if o > half - 0.75 else TerrainGenerator.AIR
				_put(cells, at.x + dx, y + h, at.y + dz, b)
	_put(cells, at.x, y + high, at.y, TerrainGenerator.PEARL_BRICKS)  # (a beam with a lamp on it)
	_put(cells, at.x, y + high + 1, at.y, TerrainGenerator.PEARL_LAMP)
	_put(cells, at.x + turn.x * (half - 1), y + 1, at.y - half + 1, TerrainGenerator.PEARL_LAMP)
	var back := at.x + turn.x * (half - 1)
	var to_wall := 0 if turn.x > 0 else 1
	match kind:
		0, 1:  # where guests sleep
			for dz: int in [-1, 1]:
				_put(cells, back, y + 1, at.y + dz * 2, BlockLibrary.BED)
				_put(cells, back, y + 1, at.y + dz * 2 + 1, BlockLibrary.BED_HEAD)
			_put(cells, back, y + 1, at.y, BlockLibrary.CHEST + 1 - to_wall)
			_put(cells, at.x - turn.x * (half - 1), y + 1, at.y + half - 1, BlockLibrary.HEARTH)
		2, 3:  # books, and a table to read at
			for dz in range(-half + 2, half):
				for h in range(1, 4):
					_put(cells, back, y + h, at.y + dz, BlockLibrary.BOOKSHELF + to_wall)
			_put(cells, at.x, y + 1, at.y, BlockLibrary.TABLE)
			_put(cells, at.x + turn.x, y + 1, at.y, BlockLibrary.CHAIR + to_wall)
		_:
			if kind % 2 == 0:
				_put(cells, at.x, y + 1, at.y, BlockLibrary.TABLE)
				_put(cells, back, y + 1, at.y + 1, BlockLibrary.PET_BED)
			else:
				_put(cells, back, y + 1, at.y, BlockLibrary.WORKBENCH)
				_put(cells, back, y + 1, at.y + 1, BlockLibrary.KILN)


## The raft: planks on the water with lamps at its corners, two beds, and a frame for the bell to hang in.
static func _raft(world_seed: int, cells: Dictionary) -> void:
	var c := middle(world_seed) + CHAIN
	var y := TerrainGenerator.SEA_LEVEL
	for dx in range(-RAFT, RAFT + 1):
		for dz in range(-RAFT, RAFT + 1):
			var edge := maxi(absi(dx), absi(dz)) == RAFT
			_put(cells, c.x + dx, y, c.y + dz, BlockLibrary.LYING_PINE if edge and absi(dz) == RAFT else TerrainGenerator.PINE_LOG if edge else BlockLibrary.PLANKS)
			if absi(dx) == RAFT and absi(dz) == RAFT:
				_put(cells, c.x + dx, y + 1, c.y + dz, TerrainGenerator.PEARL_LAMP)
	for s: int in [-1, 1]:
		for h in range(1, 6):
			_put(cells, c.x + 3 * s, y + h, c.y, TerrainGenerator.PINE_LOG)
		_put(cells, c.x + 4 * s, y + 1, c.y - 3, BlockLibrary.BED)
		_put(cells, c.x + 4 * s, y + 1, c.y - 2, BlockLibrary.BED_HEAD)
	for dx in range(-3, 4):
		_put(cells, c.x + dx, y + 6, c.y, BlockLibrary.PLANKS)


## Where the bubbles rise from: the middle of each vent, on the sea bed. (Not a copy.)
static func bubbles(world_seed: int) -> PackedVector3Array:
	var key := "b%d" % world_seed
	_mutex.lock()
	var known: Variant = _built.get(key)
	_mutex.unlock()
	if known != null:
		return known
	var c := middle(world_seed)
	var out := PackedVector3Array()
	for k in BUBBLES * 6:
		if out.size() >= BUBBLES:
			break
		var far := 38.0 + 3.6 * out.size()
		var p := c + Vector2i((Vector2.from_angle(k * 2.4 + TerrainGenerator.roll(world_seed ^ 0xb0b, k, 1)) * far).round())
		if weight(world_seed, p.x, p.y) < 0.75 or DeepPlaces.at_site(world_seed, p.x, p.y) >= 0 or mini(absi(p.x - c.x), absi(p.y - c.y)) < 6 or range(LAMPS).any(func(i: int) -> bool: return Vector2i(lamp(world_seed, i).x, lamp(world_seed, i).z).distance_to(p) < 7.0):
			continue
		out.append(Vector3(p.x + 0.5, _bed(world_seed, p.x, p.y) + 1.0, p.y + 0.5))
	out.append_array(DeepPlaces.air(world_seed))  # S24-2
	_mutex.lock()
	_built[key] = out
	_mutex.unlock()
	return out


## The rim of stone round a vent; what had grown over it is gone.
static func _vent(at: Vector3i, cells: Dictionary) -> void:
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var d := Vector2(dx, dz).length()
			var there: Dictionary = cells.get_or_add(Vector2i(at.x + dx, at.z + dz), {})
			for y: int in there.keys():
				if y >= at.y and y < TerrainGenerator.SEA_LEVEL - 2:
					there.erase(y)
			if d > 1.2 and d < 2.5:
				there[at.y] = TerrainGenerator.SEA_STONE


# --- The bell -----------------------------------------------------------------------------------

## Where somebody stands who is in the bell: down on the square, and up on the raft.
static func bell_down(world_seed: int) -> Vector3:
	var c := middle(world_seed) + CHAIN
	return Vector3(c.x + 0.5, FLOOR + 1.0, c.y + 0.5)


static func bell_up(world_seed: int) -> Vector3:
	var c := middle(world_seed) + CHAIN
	return Vector3(c.x + 0.5, TerrainGenerator.SEA_LEVEL + 1.0, c.y + 0.5)


## Beside the bell: where one arrives, or wakes.
static func square_spot(world_seed: int) -> Vector3:
	return bell_down(world_seed) + Vector3(3.0, 0.05, 1.0)


static func raft_spot(world_seed: int) -> Vector3:
	return bell_up(world_seed) + Vector3(0.0, 0.05, 3.0)


# --- The way there ------------------------------------------------------------------------------

## Whether `pos` is in one of those winds, high over the sea: nobody could follow there.
static func in_wind(world_seed: int, pos: Vector3) -> bool:
	if not exists() or pos.y < TerrainGenerator.SEA_LEVEL + 4.0:
		return false
	for l: Dictionary in lanes(world_seed):
		var points: Array = l.points
		for i in points.size() - 1:
			if Geometry3D.get_closest_point_to_segment(pos, points[i], points[i + 1]).distance_squared_to(pos) < 25.0:
				return true
	return false


## The wind from the landing isle of the Storm Isles down to the raft, and the one back, as StormIsles.lanes gives them (once the storm is over).
static func lanes(world_seed: int) -> Array:
	if not _lanes.has(world_seed):  # (only ever asked on the main thread)
		_lanes[world_seed] = _make_lanes(world_seed)
	return _lanes[world_seed]


static func _make_lanes(world_seed: int) -> Array:
	var landing: Dictionary = StormIsles.isles(world_seed)[StormIsles.LANDING]
	var a := StormIsles._over(world_seed, landing, StormIsles.spot(landing, -14.0, -16.0), 1.2)
	var b := StormIsles._over(world_seed, landing, StormIsles.spot(landing, -4.0, -17.0), 0.1)
	var up := bell_up(world_seed)
	var land := up + Vector3(2.0, 0.1, 3.0)
	var off := up + Vector3(-3.0, 1.2, 3.0)
	var high := Vector3.UP * 55.0
	return [{"from": StormIsles.LANDING, "to": StormIsles.SEA, "points": StormIsles._curve(a, a.lerp(land, 0.3) + high, a.lerp(land, 0.85) + high, land)},
		{"from": StormIsles.SEA, "to": StormIsles.LANDING, "points": StormIsles._curve(off, off.lerp(b, 0.15) + high * 1.6, off.lerp(b, 0.7) + high, b)}]


# --- Older worlds -------------------------------------------------------------------------------

## Whether the city can be there in a world where the cells of `edits` have been changed.
static func may_sink(world_seed: int, edits: Array) -> bool:
	var c := center(world_seed)
	return not edits.any(func(e: Vector3i) -> bool: return e.y < TerrainGenerator.SEA_LEVEL + 30 and Vector2(e.x, e.z).distance_to(c) < REACH)
