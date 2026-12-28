class_name TownLook
extends RefCounted
## S15-1 (docs/TOWNS.md): what players have made of an old city: its homes, its shop, its garden, its bridge, and how one walks from
## one to the other. It never asks for a style: a home is whatever has a roof, walls, a light and a bed. Works on a copy of what
## players changed, so that TownSync can have it done on a worker thread (it takes a while: the seed is asked for the rest).
##
## A place one can stand in is told by its feet: the cell they are in (over a floor, or on a rug or a slab in that cell).

## How far from the middle of the city things count (blocks).
const REACH := 80
## A room is no bigger than this, and no smaller. A roof may be so high.
const ROOM_MOST := 420
const ROOM_LEAST := 3
const ROOM_EMPTY := 8
const ROOF := 12
## So much of what is round a room must be wall (doorways, stairs and windows may stay open).
const WALLED := 0.6
const HOMES := 8
## So many blocks standing free in a room, with somebody able to walk on both sides, are a counter or shelves: a shop.
const COUNTER := 4
const SETTLED := 1000
## Climbing over a counter is as long a way as so many steps round it.
const CLIMB := 12.0
## A garden: so many plants this near one another.
const PLANTS := 12
const PLANTS_NEAR := 7
## A bridge: so many blocks over water that hang together.
const BRIDGE := 6
const BRIDGE_HIGH := 7
## The bells: at least and at most so far from one another.
const BELLS_APART := 6.0
const BELLS_WIDE := 48.0
## The most places looked at for one way.
const STEPS := 14000

## What a block is to this (kinds()).
enum {OPEN = 1, FLOOR = 2, LOW = 4, DOOR = 8, LIGHT = 16, WATER = 32, LEAVES = 64, PLANTED = 128, LADDER = 256, WALL = 512, GOODS = 1024, SIGN = 2048, BED = 4096, SOIL = 8192, FOOT = 16384}

var world_seed := 0
var middle := Vector3i.ZERO
## Cell -> block: everything players changed around here.
var edits: Dictionary = {}
var kind: PackedInt32Array
var _columns: Dictionary = {}


## What every block is, by id: worked out once, on the main thread (`gives_light`: Callable(id) -> bool).
static func kinds(gives_light: Callable) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(512)
	for id in 512:
		var k := 0
		var start := BlockLibrary.run_start(id)
		var low := BlockLibrary.SLABS.has(id) or BlockLibrary.STAIRS.has(start)
		var shapes: Array[AABB] = BlockLibrary.boxes(id)
		if not low and not shapes.is_empty() and shapes.all(func(b: AABB) -> bool: return b.end.y <= 0.2):
			low = true  # (a rug)
		if BlockLibrary.is_water(id):
			k |= WATER
		elif BlockLibrary.walk_through(id):
			k |= OPEN
		if low:
			k |= LOW
		if BuildingController.is_solid(id):
			k |= FLOOR
		if BlockLibrary.is_door(id) or BlockLibrary.is_gate(id):
			k |= DOOR
		if gives_light.call(id):
			k |= LIGHT
		if BlockLibrary.is_leaves(id):
			k |= LEAVES
		if BlockLibrary.is_ladder(id):
			k |= LADDER
		if BlockLibrary.is_sign(id):
			k |= SIGN
		if start in [BlockLibrary.BED, BlockLibrary.BED_HEAD]:
			k |= BED
		if start == BlockLibrary.BED:
			k |= FOOT
		if Farming.is_crop(id) or (id in BlockLibrary.PLANTS and not id in [TerrainGenerator.TALL_GRASS, TerrainGenerator.WATER_LILY]):
			k |= PLANTED
		if Farming.is_farmland(id):
			k |= SOIL
		if BlockLibrary.is_chest(id) or start in [BlockLibrary.TABLE, BlockLibrary.WORKBENCH, BlockLibrary.KILN, BlockLibrary.HEARTH, BlockLibrary.BOOKSHELF]:
			k |= GOODS
		if k & (OPEN | WATER | LOW | DOOR | LADDER | SIGN) == 0:
			k |= WALL  # (whatever stands in the way)
		out[id] = k
	return out


func block(c: Vector3i) -> int:
	var id: Variant = edits.get(c)
	if id != null:
		return id
	var flat := Vector2i(c.x, c.z)
	var col: Variant = _columns.get(flat)
	if col == null:
		col = TerrainGenerator.column_at(world_seed, c.x, c.z)
		_columns[flat] = col
	return TerrainGenerator.block_in_column(col, c.x, c.y, c.z)


func is_kind(c: Vector3i, what: int) -> bool:
	return kind[clampi(block(c), 0, 511)] & what != 0


## Whether somebody can stand with their feet in cell `c`.
func stands(c: Vector3i) -> bool:
	if not is_kind(c + Vector3i.UP, OPEN | DOOR | LADDER):
		return false
	if is_kind(c, LOW | LADDER):
		return true
	return is_kind(c, OPEN | DOOR) and (is_kind(c + Vector3i.DOWN, FLOOR) and not is_kind(c + Vector3i.DOWN, OPEN | LEAVES))


## Where the feet of whoever stands in `c` are.
func feet(c: Vector3i) -> Vector3:
	var id := block(c)
	var up := 0.0
	if kind[id] & LOW:
		up = 0.5 if kind[id] & FLOOR else 0.1
	return Vector3(c) + Vector3(0.5, up, 0.5)


func _roofed(c: Vector3i) -> bool:
	for y in range(2, ROOF + 1):
		var up := c + Vector3i(0, y, 0)
		if is_kind(up, FLOOR) and not is_kind(up, LEAVES | LIGHT):
			return true
	return false


## Where one step from `c` towards `way` leads, or null.
func _step(c: Vector3i, way: Vector3i) -> Variant:
	for up: int in [0, 1, -1]:
		var to := c + way + Vector3i(0, up, 0)
		if not stands(to):
			continue
		if up == 1 and not is_kind(c + Vector3i(0, 2, 0), OPEN) or up == -1 and not is_kind(to + Vector3i(0, 2, 0), OPEN | DOOR):
			continue
		return to
	return null


## The room somebody standing in `from` is in: {cells: {cell: true}, doors: [cell], missing: ["roof", "walls", "light"] of these}.
func room(from: Vector3i) -> Dictionary:
	var cells := {from: true}
	var todo: Array[Vector3i] = [from]
	var walls := 0
	var gaps := 0
	var doors: Array[Vector3i] = []
	if not _roofed(from):
		return {"cells": cells, "missing": ["roof"], "doors": doors}
	while not todo.is_empty() and cells.size() < ROOM_MOST:
		var c: Vector3i = todo.pop_back()
		for way in _ways():
			var side := c + way
			if is_kind(side, DOOR):
				walls += 1
				doors.append(side)
				continue
			var to: Variant = _step(c, way)
			if to == null:
				if is_kind(side, WALL) or is_kind(side + Vector3i.UP, WALL):
					walls += 1
				else:
					gaps += 1
			elif cells.has(to):
				pass
			elif not _roofed(to):
				gaps += 1
			else:
				cells[to] = true
				todo.append(to)
		if is_kind(c, LADDER) or is_kind(c + Vector3i.UP, LADDER):
			for up: int in [1, -1]:
				var to := c + Vector3i(0, up, 0)
				if stands(to) and not cells.has(to):
					cells[to] = true
					todo.append(to)
	var missing: Array[String] = []
	if cells.size() < ROOM_LEAST or cells.size() >= ROOM_MOST or float(walls) / maxi(walls + gaps, 1) < WALLED:
		missing.append("walls")
	if not _lit(cells):
		missing.append("light")
	return {"cells": cells, "missing": missing, "doors": doors}


## (A new one each time: worker threads must not read a `const` Array.)
func _ways() -> Array[Vector3i]:
	return [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]


func _lit(cells: Dictionary) -> bool:
	for c: Vector3i in cells:
		for y in range(0, 6):
			for way: Vector3i in [Vector3i.ZERO] + _ways():
				var at := c + way + Vector3i(0, y, 0)
				if edits.has(at) and is_kind(at, LIGHT):
					return true
	return false


## Somewhere to stand beside `c`, or null.
func beside(c: Vector3i) -> Variant:
	for up: int in [0, -1, 1]:
		for way in _ways():
			var to := c + way + Vector3i(0, up, 0)
			if stands(to) and not is_kind(to, DOOR):
				return to
	return null


## How somebody lies in the bed whose foot is at `foot`: [the middle of its top, towards their feet], or [] if it is no whole bed.
func lie(foot: Vector3i) -> Array:
	var best: Variant = null
	for way in _ways():
		if not is_kind(foot + way, BED) or is_kind(foot + way, FOOT):
			continue
		var feet_there := 0
		for w in _ways():
			feet_there += 1 if is_kind(foot + way + w, FOOT) else 0
		if best == null or feet_there == 1:  # (of beds side by side: the half that can only be this one's)
			best = way
	if best == null or not is_kind(foot, FOOT):
		return []
	return [SleepSync.bed_top(foot) + Vector3(best) * 0.5, -Vector3(best)]


## Everywhere one can stand beside the bed whose foot is at `foot`, on any side of it. (A rug or a step can part a small room in two for
## _step, so one side is not enough to tell whose room it is.)
func sides(foot: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var halves: Array[Vector3i] = [foot]
	var how := lie(foot)
	if not how.is_empty():
		halves.append(foot - Vector3i((how[1] as Vector3).round()))
	for half in halves:
		for up: int in [0, -1, 1]:
			for way in _ways():
				var to := half + way + Vector3i(0, up, 0)
				if stands(to) and not is_kind(to, DOOR) and not is_kind(to, BED) and not out.has(to):
					out.append(to)
	return out


# --- All of it --------------------------------------------------------------------------------------

## Looks at the whole city. `taken`: the beds players sleep in. Gives
## {homes: [{bed, cell}], spare: [{bed, cell}] (more beds in those homes), unready: [{at, missing}] (beds and goods in what is no room yet), vacant: [cell] (rooms with neither), players: int (homes
##  of players), shop: {cell, face: Vector3i (which way the keeper looks: over the counter), sign: bool} or {}, garden: {cell, plants: int} or {}, soil: [every field], bridge: {cell, long: int} or {}, bells: see bells()}.
func survey(taken: Array) -> Dictionary:
	var beds: Array[Vector3i] = []
	var goods: Array[Vector3i] = []
	var plants: Array[Vector3i] = []
	var lights: Array[Vector3i] = []
	var out := {"homes": [], "spare": [], "unready": [], "vacant": [], "players": 0, "shop": {}, "garden": {}, "soil": [], "bridge": {}, "bells": []}
	for c: Vector3i in edits:
		var k := kind[clampi(int(edits[c]), 0, 511)]
		if k & FOOT:
			beds.append(c)
		if k & (GOODS | SIGN):
			goods.append(c)
		if k & PLANTED:
			plants.append(c)
		if k & SOIL:
			out.soil.append(c)
		if k & LIGHT:
			lights.append(c)
	out.soil.sort()
	for list: Array[Vector3i] in [beds, goods, plants, lights] as Array[Array]:
		list.sort()
	var rooms: Array[Dictionary] = []  # {cells, missing, use}
	# First the rooms of players, all round their beds: nobody else moves in there.
	for bed in beds:
		if not bed in taken:
			continue
		var fresh := false
		for at in sides(bed):
			var r := _room_of(rooms, at)
			fresh = fresh or r.use != "player"
			r.use = "player"
		out.players += 1 if fresh else 0
	for bed in beds:
		if bed in taken:
			continue
		var all := sides(bed)
		if all.is_empty() or all.any(func(c: Vector3i) -> bool: return rooms.any(func(o: Dictionary) -> bool: return o.use == "player" and o.cells.has(c))):
			continue
		var at := all[0]
		for c in all:
			if _room_of(rooms, c).missing.is_empty():
				at = c
				break
		var r := _room_of(rooms, at)
		if not r.missing.is_empty():
			out.unready.append({"at": bed, "missing": r.missing})
		elif r.use == "" and out.homes.size() < HOMES:
			r.use = "home"
			out.homes.append({"bed": bed, "cell": at})
		elif r.use == "home":
			out.spare.append({"bed": bed, "cell": at})
	# The shop: the room with the most to it that nobody sleeps in. A counter and shelves say more than a workbench. A sign settles it.
	for g in goods:
		var at: Variant = beside(g)
		if at == null:
			continue
		var r := _room_of(rooms, at)
		if not r.missing.is_empty():
			if is_kind(g, SIGN) and r.missing != ["roof"]:
				out.unready.append({"at": g, "missing": r.missing})
			continue
		if r.use in ["home", "player"]:
			continue
		r.use = "shop"
		r["worth"] = int(r.get("worth", 0)) + (SETTLED if is_kind(g, SIGN) else 2 if block(g) == BlockLibrary.TABLE else 1)
		r["keeper"] = at
		r["face"] = Vector3i.ZERO
	var lit: Array[Vector3i] = []  # (where one stands under each light that hangs in a room)
	for l in lights:
		var at: Variant = beside(l)
		for down in 5:
			if at == null:
				at = beside(l + Vector3i(0, -down, 0))
		if at != null and _roofed(at):
			lit.append(at)
			_room_of(rooms, at)
	var best := 0
	for r in rooms:
		if not r.missing.is_empty() or r.use in ["home", "player"]:
			continue
		var c := _counter(r)
		if not c.is_empty():
			r.use = "shop"
			r["worth"] = int(r.get("worth", 0)) + int(c.long)
			r["keeper"] = c.cell
			r["face"] = c.face
		if int(r.get("worth", 0)) > best:
			best = r.worth
			out.shop = {"cell": r.keeper, "face": r.face, "sign": best >= SETTLED}
	for at in lit:
		var r := _room_of(rooms, at)
		if r.missing.is_empty() and r.use == "" and r.cells.size() >= ROOM_EMPTY and not _under_one_roof(rooms, r):
			r.use = "vacant"
			out.vacant.append(at)
	out.garden = _garden(plants)
	out.bridge = _bridge()
	out.bells = bells(rooms.filter(func(r: Dictionary) -> bool: return r.missing.is_empty() and r.use != ""))
	return out


## S18-6: where four bells hang in this town, so that the Bell Thief has something to come for: [the paving in the midst of them, [on the
## roof, the ground before the bell, the hook, away from the wall] four times over], the four in the order one passes them going round; or
## [] if there are not enough walls near one another. They hang outside, beside a door if there is room, whatever the house is built like.
func bells(rooms: Array) -> Array:
	var pool: Array = []  # [room, cost, roof, spot (cell), hook, away]
	for i in rooms.size():
		var r: Dictionary = rooms[i]
		var roof: Variant = _top_of(r.cells)
		if roof == null:
			continue
		var own: Array = []
		for c: Vector3i in r.cells:
			for way in _ways():
				var h := _hang(c, way)
				if h.is_empty():
					continue
				var door := 9.0
				for d: Vector3i in r.doors:
					door = minf(door, Vector3(d).distance_to(Vector3(h[0])))
				own.append([i, absf(door - 2.5) + (8.0 if _roofed(h[0]) else 0.0), roof, h[0], h[1], Vector3(way)])
		own.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1] or a[1] == b[1] and a[3] < b[3])
		var kept: Array = []
		for o: Array in own:
			if kept.size() < 3 and kept.all(func(k: Array) -> bool: return Vector3(k[3]).distance_to(Vector3(o[3])) >= BELLS_APART):
				kept.append(o)
		pool.append_array(kept)
	var best: Array = []
	var least := INF
	for first: Array in pool:
		var four: Array = [first]
		var cost := Vector3(first[3]).distance_to(Vector3(middle)) * 0.3
		while four.size() < 4:
			var next: Array = []
			var near_by := INF
			for o: Array in pool:
				if not four.all(func(k: Array) -> bool: return Vector3(k[3]).distance_to(Vector3(o[3])) >= BELLS_APART and Vector3(k[3]).distance_to(Vector3(o[3])) <= BELLS_WIDE):
					continue
				var far := Vector3(first[3]).distance_to(Vector3(o[3])) + float(o[1])
				if four.any(func(k: Array) -> bool: return k[0] == o[0]):
					far += 25.0  # (another house rather than another wall of this one)
				if far < near_by:
					near_by = far
					next = o
			if next.is_empty():
				break
			cost += near_by
			four.append(next)
		if four.size() == 4 and cost < least:
			least = cost
			best = four
	if best.is_empty():
		return []
	var mid := Vector3.ZERO
	for o: Array in best:
		mid += Vector3(o[3]) * 0.25
	best.sort_custom(func(a: Array, b: Array) -> bool: return atan2(a[3].x - mid.x, a[3].z - mid.z) < atan2(b[3].x - mid.x, b[3].z - mid.z))
	var square: Variant = near(Vector3i(mid.round()))
	var out: Array = [(square if square != null else best[0][3]) + Vector3i.DOWN]
	for o: Array in best:
		out.append([o[2], feet(o[3]), o[4], o[5]])
	return out


## The top of the roof over a room, where somebody could stand, or null.
func _top_of(cells: Dictionary) -> Variant:
	var best: Variant = null
	for c: Vector3i in cells:
		for up in range(ROOF + 6, 2, -1):
			var at := c + Vector3i(0, up, 0)
			if best != null and at.y <= best.y:
				break
			if is_kind(at + Vector3i.DOWN, WALL) and is_kind(at + Vector3i.DOWN, FLOOR) and not is_kind(at + Vector3i.DOWN, LEAVES | LIGHT) and stands(at):
				best = at
				break
	return null if best == null else feet(best)


## A bell on the outside of the wall that is `way` from the cell `c` of a room: [where one stands before it, its hook], or [].
func _hang(c: Vector3i, way: Vector3i) -> Array:
	if not is_kind(c + way + Vector3i.UP, WALL):
		return []
	for thick in range(2, 5):
		var out := c + way * thick
		if is_kind(out + Vector3i.UP, WALL):
			continue
		for down: int in [0, -1, -2, 1]:
			var spot := out + Vector3i(0, down, 0)
			var wall := spot - way + Vector3i.UP
			if stands(spot) and is_kind(spot, OPEN) and is_kind(wall, WALL) and is_kind(wall, FLOOR) and not is_kind(wall, LIGHT | LEAVES) and is_kind(spot + Vector3i(0, 2, 0), OPEN):
				return [spot, Vector3(wall) + Vector3(0.5, 0.9, 0.5) + Vector3(way) * 0.5]
		return []
	return []


## The counter and shelves of a room: {cell: where whoever keeps the shop stands, face: which way the counter is, long: how many blocks}, or {}. No pillar and no wall counts:
## there must be air over them.
func _counter(r: Dictionary) -> Dictionary:
	var found: Array[Vector3i] = []
	var behind: Array[Vector3i] = []
	for c: Vector3i in r.cells:
		for way: Vector3i in [Vector3i(1, 0, 0), Vector3i(0, 0, 1)]:
			var at := c + way
			if found.has(at) or not r.cells.has(at + way) or not edits.has(at) or not is_kind(at, WALL) or is_kind(at, BED) or not is_kind(at + Vector3i(0, 2, 0), OPEN):
				continue
			found.append(at)
			if is_kind(at + Vector3i.UP, OPEN):  # (one can look over it)
				behind.append(c)
				behind.append(at + way)
	if found.size() < COUNTER:
		return {}
	if behind.is_empty():
		return {"cell": r.cells.keys()[0], "face": Vector3i.ZERO, "long": found.size()}
	# Behind the counter: the side that is further from the door.
	var best := behind[0]
	var most := -1
	for c in behind:
		var far := 1000
		for d: Vector3i in r.doors:
			far = mini(far, absi(c.x - d.x) + absi(c.z - d.z))
		if far > most or far == most and c < best:
			most = far
			best = c
	var face := Vector3i.ZERO
	for way in _ways():
		if found.has(best + way) and is_kind(best + way + Vector3i.UP, OPEN):
			face = way
	return {"cell": best, "face": face, "long": found.size()}


func _room_of(rooms: Array[Dictionary], at: Vector3i) -> Dictionary:
	for r in rooms:
		if r.cells.has(at):
			return r
	var fresh := room(at)
	fresh["use"] = ""
	rooms.append(fresh)
	return fresh


## Whether room `r` is a loft or a landing of one that somebody uses.
func _under_one_roof(rooms: Array[Dictionary], r: Dictionary) -> bool:
	for other in rooms:
		if other.use == "" or other == r:
			continue
		for c: Vector3i in r.cells:
			for y in range(-6, 7):
				if other.cells.has(c + Vector3i(0, y, 0)):
					return true
	return false


func _garden(plants: Array[Vector3i]) -> Dictionary:
	var best: Array[Vector3i] = []
	for i in range(0, plants.size(), 3):
		var near: Array[Vector3i] = plants.filter(func(c: Vector3i) -> bool:
			return absi(c.x - plants[i].x) <= PLANTS_NEAR and absi(c.z - plants[i].z) <= PLANTS_NEAR and absi(c.y - plants[i].y) <= 4)
		if near.size() > best.size():
			best = near
	if best.size() < PLANTS:
		return {}
	var sum := Vector3.ZERO
	for c in best:
		sum += Vector3(c)
	var mid := Vector3i((sum / best.size()).round())
	best.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.distance_squared_to(mid) < b.distance_squared_to(mid))
	for c in best:
		if stands(c):
			return {"cell": c, "plants": best.size()}
		var at: Variant = beside(c)
		if at != null:
			return {"cell": at, "plants": best.size()}
	return {}


func _bridge() -> Dictionary:
	var over := {}
	for c: Vector3i in edits:
		if not is_kind(c, FLOOR) or is_kind(c, LEAVES) or not is_kind(c + Vector3i.UP, OPEN) or not is_kind(c + Vector3i.DOWN, OPEN | WATER):
			continue
		for y in range(1, BRIDGE_HIGH + 1):
			var under := c + Vector3i(0, -y, 0)
			if is_kind(under, WATER):
				over[c] = true
				break
			if not is_kind(under, OPEN):
				break
	var best := {}
	while not over.is_empty():
		var from: Vector3i = over.keys()[0]
		over.erase(from)
		var todo: Array[Vector3i] = [from]
		var lot: Array[Vector3i] = []
		while not todo.is_empty():
			var c: Vector3i = todo.pop_back()
			lot.append(c)
			for x in range(-1, 2):
				for z in range(-1, 2):
					for y in range(-1, 2):
						if over.erase(c + Vector3i(x, y, z)):
							todo.append(c + Vector3i(x, y, z))
		if lot.size() >= BRIDGE and lot.size() > int(best.get("long", 0)):
			lot.sort()
			@warning_ignore("integer_division")
			best = {"cell": lot[lot.size() / 2] + Vector3i.UP, "long": lot.size()}
	return best


# --- Ways -------------------------------------------------------------------------------------------

## The way from `from` to `to` as a person walks it: points for their feet, only where they turn. Empty if there is none.
func way(from: Vector3i, to: Vector3i) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var came := {from: from}
	var cost := {from: 0.0}
	var rings: Array = []  # the open places, by how long the whole way would be
	var reckon := func(c: Vector3i) -> int: return absi(c.x - to.x) + absi(c.z - to.z) + absi(c.y - to.y)
	var put := func(c: Vector3i, at: int) -> void:
		while rings.size() <= at:
			rings.append([])
		(rings[at] as Array).append(c)
	put.call(from, int(reckon.call(from)))
	var ring := 0
	var steps := 0
	while ring < rings.size() and steps < STEPS:
		if (rings[ring] as Array).is_empty():
			ring += 1
			continue
		var c: Vector3i = (rings[ring] as Array).pop_back()
		steps += 1
		if c == to:
			break
		var next: Array[Vector3i] = []
		for w in _ways():
			var n: Variant = _step(c, w)
			if n != null:
				next.append(n)
		if is_kind(c, LADDER) or is_kind(c + Vector3i.UP, LADDER) or is_kind(c + Vector3i.DOWN, LADDER):
			for up: int in [1, -1]:
				if stands(c + Vector3i(0, up, 0)):
					next.append(c + Vector3i(0, up, 0))
		for n in next:
			var so_far: float = cost[c] + 1.0
			if n.y > c.y and not is_kind(n, LOW | LADDER) and edits.has(n + Vector3i.DOWN) and _roofed(n):
				so_far += CLIMB
			if so_far < float(cost.get(n, INF)):
				cost[n] = so_far
				came[n] = c
				put.call(n, maxi(int(so_far) + int(reckon.call(n)), ring))
	if not came.has(to):
		return out
	var cells: Array[Vector3i] = [to]
	while cells.back() != from:
		cells.append(came[cells.back()])
	cells.reverse()
	for i in cells.size():
		var here := feet(cells[i])
		if out.size() >= 2 and (out[-1] - out[-2]).normalized().is_equal_approx((here - out[-1]).normalized()):
			out[-1] = here
		else:
			out.append(here)
	return out


## Somewhere to stand `far` steps from `c` (or as near to that as one can get), so that two people are not in one place.
func apart(c: Vector3i, far: int) -> Vector3i:
	var ring: Array[Vector3i] = [c]
	var seen := {c: true}
	for i in far:
		var next: Array[Vector3i] = []
		for at in ring:
			for w in _ways():
				var to: Variant = _step(at, w)
				if to != null and not seen.has(to) and not is_kind(to, DOOR):
					seen[to] = true
					next.append(to)
		if next.is_empty():
			break
		ring = next
	return ring[0]


## The nearest place to stand to `c`, no more than `reach` away, or null.
func near(c: Vector3i, reach: int = 6) -> Variant:
	for r in reach + 1:
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				if maxi(absi(x), absi(z)) == r:
					for y: int in [0, 1, -1, 2, -2, 3, -3]:
						if stands(c + Vector3i(x, y, z)):
							return c + Vector3i(x, y, z)
	return null
