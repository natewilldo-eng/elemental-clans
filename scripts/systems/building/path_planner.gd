class_name PathPlanner
extends RefCounted
## Worn paths and the old road (terrain version 5, S4-9). Pure functions of the seed, like trees and
## stones: every peer works out the same routes, and none of it is stored as edits.
##
## Routes link the places worth visiting: spawn to the watchtower (a path), and on from the tower to
## the first grove, the first lake and the waterfall's ravine (paths). The old road (wide enough for a
## jeep) runs between the two biggest landmarks, the watchtower and the ruined library (S4-11); paths
## climb from the falls to the overlook shrine and lead to the old stone bridge. Each is found by A*
## over a coarse grid that prefers gentle slopes, goes round landmarks, bends around steep ground and keeps river crossings short. The route is then laid block by block: its ground is
## evened out so no step along it is more than one block (cutting into slopes and filling hollows),
## and where it crosses water it goes over a plank bridge with rails.
##
## TerrainGenerator.height_at() uses at() for the evened-out ground, and column_at() for what the
## path is made of. Changing anything here changes generated worlds (terrain version 5 is still being
## built, so its golden values are provisional).

## The coarse grid's spacing in blocks, and how far around its ends a route may wander.
const CELL := 4
const MARGIN := 64
## A* costs: a climb (blocks up or down between neighbouring cells) costs this much per block; a climb
## steeper than STEEP blocks between cells costs STEEP_COST more; a cell of water BRIDGE_COST more.
const CLIMB_COST := 4.0
const STEEP := 3
const STEEP_COST := 60.0
const BRIDGE_COST := 25.0
## A* cost of a cell on a structure's site (S4-11): routes go round the landmarks, not through them.
const SITE_COST := 400.0
## How far from a structure's site the coarse route stays (blocks), so its straight steps never clip a
## corner of it.
const SITE_CLEARANCE := 3
## The bridge ruin's deck, in blocks above its origin (data/structures/bridge_ruin.json).
const BRIDGE_DECK := 6
## No fixed height at a route's end.
const NO_END := -1000000
## Paths are 3 blocks wide (packed dirt, its edges partly stone); the old road 5 (worn stone).
const PATH_RADIUS := 1
const ROAD_RADIUS := 2
## The path from spawn starts this far from the origin: players arrive on grass.
const SPAWN_GAP := 7.0

## What a column of a route is: {h: ground height, kind: "path" or "road", off: blocks from its middle, edge: true on its outer
## columns, bridge: true over water (its ground is left alone), rail: FENCE id for a bridge's edge}.
static var _cache: Dictionary = {}  # Vector2i(version, seed) -> {cols: Dictionary, routes: Array}
static var _mutex := Mutex.new()


## Not const: a const list read by several threads at once can give the wrong entry (Godot 4.4), and the
## terrain is made on many threads.
static var PLACE_NAMES: Array[String] = ["lake", "far_bank", "library", "grove"]


## The route column at x, z ({} if none). Version 5 only.
static func at(world_seed: int, x: int, z: int) -> Dictionary:
	if TerrainGenerator.version < 5:
		return {}
	return (_for(world_seed).cols as Dictionary).get(Vector2i(x, z), {})


## The routes of a world, for tests and the map: [{kind, from: String, to: String, line: Array of
## Vector2i (the middle of the route, one block a step), heights: PackedInt32Array (its ground)}].
static func routes(world_seed: int) -> Array:
	if TerrainGenerator.version < 5:
		return []
	return _for(world_seed).routes


## The places routes run between: name -> Vector2i, from the seed.
static func places(world_seed: int) -> Dictionary:
	var out := {}
	var tower_center := Vector2.ZERO
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		if p.id == StructurePlacer.WATCHTOWER:
			tower_center = Vector2(p.center().x, p.center().z)
			# Just outside the side of its site that faces spawn.
			var away := tower_center.normalized() if tower_center.length() > 0.1 else Vector2(1, 0)
			var reach := maxf(p.structure.size.x, p.structure.size.z) * 0.5 + 2.0
			out["tower"] = _v(tower_center - away * reach)
	# The path starts at the edge of the spot where players arrive, towards the tower.
	out["spawn"] = _v((tower_center.normalized() if tower_center.length() > 0.1 else Vector2(1, 0)) * SPAWN_GAP)
	var grove := TerrainGenerator.first_grove_center(world_seed)
	out["grove"] = _v(grove + (tower_center - grove).normalized() * TerrainGenerator.FIRST_GROVE_RADIUS * 0.6)
	# The first lake: the river runs through its middle, so its shores on either side of the river
	# (across the river's line) are on opposite banks. A path runs to the near one and on round the
	# lake to the far one, crossing the river on a bridge.
	var lake := TerrainGenerator.first_lake_center(world_seed)
	var side := river_normal(world_seed, lake)
	if side.dot(tower_center - lake) < 0.0:
		side = -side
	var reach := TerrainGenerator.FIRST_LAKE_RADIUS + 4.0
	out["lake"] = _v(lake + side * reach)
	out["far_bank"] = _v(lake - side * reach)
	for f: Dictionary in TerrainGenerator.waterfalls(world_seed):
		out["falls"] = (f.lip as Vector2i) + (f.dir as Vector2i) * (TerrainGenerator.FALL_GULLY - 2)
	# S4-11: the landmarks. Each route ends just outside its site, on the side it is walked to from.
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		var c := Vector2(p.center().x, p.center().z)
		match p.id:
			StructurePlacer.LIBRARY:
				out["library"] = _v(_doorstep(p, tower_center))
			StructurePlacer.SHRINE:
				out["shrine"] = _v(_doorstep(p, Vector2(out.get("falls", _v(tower_center)))))
			StructurePlacer.BRIDGE_RUIN:
				# Off the end of the bridge nearer the tower, along its length.
				var along := Vector2(1, 0) if p.structure.size.x > p.structure.size.z else Vector2(0, 1)
				var half := maxf(p.structure.size.x, p.structure.size.z) * 0.5 + 2.0
				if along.dot(tower_center - c) < 0.0:
					along = -along
				out["bridge"] = _v(c + along * half)
	return out


## Just outside landmark `p`'s site (two blocks past its edge) on the way to `toward`.
static func _doorstep(p: StructurePlacer.Placement, toward: Vector2) -> Vector2:
	var c := Vector2(p.center().x, p.center().z)
	var d := (toward - c).normalized()
	var half := Vector2(p.structure.size.x, p.structure.size.z) * 0.5
	var t := minf(half.x / absf(d.x) if absf(d.x) > 0.001 else INF, half.y / absf(d.y) if absf(d.y) > 0.001 else INF)
	return c + d * (t + 2.0)


## The ground height each landmark's route ends at: level with what you walk on there (the library's
## and the shrine's floors, the bridge's deck), so there is no step up or down at the door.
static func _end_heights(world_seed: int) -> Dictionary:
	var out := {}
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		match p.id:
			StructurePlacer.LIBRARY, StructurePlacer.SHRINE:
				out[p.id] = p.origin.y  # (their floor is the structure's bottom layer)
			StructurePlacer.BRIDGE_RUIN:
				out["bridge"] = p.origin.y + BRIDGE_DECK
	return out


## Across the river at `p`: the direction the river noise changes fastest (the river runs at right
## angles to it).
static func river_normal(world_seed: int, p: Vector2) -> Vector2:
	var n := TerrainGenerator._noises_for(world_seed)
	var g := Vector2(n.rivers.get_noise_2d(p.x + 2.0, p.y) - n.rivers.get_noise_2d(p.x - 2.0, p.y),
		n.rivers.get_noise_2d(p.x, p.y + 2.0) - n.rivers.get_noise_2d(p.x, p.y - 2.0))
	return g.normalized() if g.length() > 0.0 else Vector2(1, 0)


static func _v(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x), roundi(p.y))


static func _for(world_seed: int) -> Dictionary:
	var key := Vector2i(TerrainGenerator.version, world_seed)
	_mutex.lock()  # held while working them out: other threads wait rather than repeat the work
	var cached: Variant = _cache.get(key)
	if cached == null:
		cached = _plan(world_seed)
		_cache[key] = cached
	_mutex.unlock()
	return cached


static func _plan(world_seed: int) -> Dictionary:
	var p := places(world_seed)
	# The old road first (the stone wins where they meet): between the two biggest landmarks, the
	# watchtower and the library (S4-11). Then the paths. Each is evened out to meet the ground already
	# laid where it joins or crosses another, so no step is ever more than one.
	var legs := [["tower", "library", "road"], ["spawn", "tower", "path"], ["tower", "grove", "path"],
		["tower", "lake", "path"], ["lake", "far_bank", "path"], ["tower", "falls", "path"],
		["falls", "shrine", "path"]]
	if p.has("bridge"):  # from the nearest place a path already reaches
		var nearest := "tower"
		for k: String in PLACE_NAMES:
			if p.has(k) and Vector2(p[k]).distance_to(Vector2(p.bridge)) < Vector2(p[nearest]).distance_to(Vector2(p.bridge)):
				nearest = k
		legs.append([nearest, "bridge", "path"])
	var ends := _end_heights(world_seed)
	var cols: Dictionary = {}
	var out: Array = []
	for leg: Array in legs:
		if not p.has(leg[0]) or not p.has(leg[1]):
			continue
		var line := _line(_route(world_seed, p[leg[0]], p[leg[1]]))
		var heights := _even_out(world_seed, line, cols, int(ends.get(leg[1], NO_END)))
		var r := {"kind": leg[2], "from": leg[0], "to": leg[1], "line": line, "heights": heights}
		out.append(r)
		_lay(world_seed, cols, r, ROAD_RADIUS if leg[2] == "road" else PATH_RADIUS)
	_rail(cols)
	return {"cols": cols, "routes": out}


## A* over the coarse grid from `a` to `b`: the cell centres along the way (world columns).
static func _route(world_seed: int, a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var lo := Vector2i(mini(a.x, b.x) - MARGIN, mini(a.y, b.y) - MARGIN)
	var size := Vector2i((absi(a.x - b.x) + 2 * MARGIN) / CELL + 1, (absi(a.y - b.y) + 2 * MARGIN) / CELL + 1)
	var to_cell := func(p: Vector2i) -> Vector2i: return Vector2i(roundi(float(p.x - lo.x) / CELL), roundi(float(p.y - lo.y) / CELL))
	var to_world := func(c: Vector2i) -> Vector2i: return lo + c * CELL
	var start: Vector2i = to_cell.call(a)
	var goal: Vector2i = to_cell.call(b)
	var heights := {}
	var height := func(c: Vector2i) -> int:
		if not heights.has(c):
			var w: Vector2i = to_world.call(c)
			heights[c] = TerrainGenerator.height_before_paths(world_seed, w.x, w.y)
		return heights[c]
	var water := func(c: Vector2i) -> bool:
		var w: Vector2i = to_world.call(c)
		return int(height.call(c)) < TerrainGenerator.SEA_LEVEL and Vector2(w).length() > TerrainGenerator.DRY_RADIUS
	var sites: Array[Rect2i] = []  # every structure's site, grown by SITE_CLEARANCE
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		if p.id == StructurePlacer.LIGHTHOUSE:
			continue  # (v7: far from every route, which stay as version 6 laid them)
		sites.append(Rect2i(p.origin.x - SITE_CLEARANCE, p.origin.z - SITE_CLEARANCE,
			p.structure.size.x + 2 * SITE_CLEARANCE, p.structure.size.z + 2 * SITE_CLEARANCE))
	var inside := func(c: Vector2i) -> bool:  # on (or right by) a structure's site: go round
		var w: Vector2i = to_world.call(c)
		for r in sites:
			if r.has_point(w):
				return true
		return false
	# A route that ends by a landmark starts (or ends) from the nearest cell clear of its site.
	var clear := func(c: Vector2i, toward: Vector2i) -> Vector2i:
		var best := c
		var best_d := INF if inside.call(c) else -1.0
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var n := c + Vector2i(dx, dz)
				var d := Vector2(to_world.call(n) as Vector2i).distance_to(Vector2(toward))
				if best_d >= 0.0 and not inside.call(n) and d < best_d:
					best = n
					best_d = d
		return best
	start = clear.call(start, a)
	goal = clear.call(goal, b)
	var open := [[0.0, start]]  # [f, cell], kept sorted by f (small graphs: a sorted insert is enough)
	var g := {start: 0.0}
	var came := {}
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	while not open.is_empty():
		var cur: Vector2i = open.pop_front()[1]
		if cur == goal:
			break
		for d in dirs:
			var nxt := cur + d
			if nxt.x < 0 or nxt.y < 0 or nxt.x >= size.x or nxt.y >= size.y:
				continue
			var step := Vector2(d).length() * CELL
			var climb := absi(int(height.call(nxt)) - int(height.call(cur)))
			var cost := step + climb * CLIMB_COST
			if climb > STEEP * Vector2(d).length():
				cost += STEEP_COST * (climb - STEEP)
			if water.call(nxt):
				cost += BRIDGE_COST
			if nxt != goal and nxt != start and inside.call(nxt):
				cost += SITE_COST
			var ng: float = g[cur] + cost
			if ng < float(g.get(nxt, INF)):
				g[nxt] = ng
				came[nxt] = cur
				var f := ng + Vector2(nxt - goal).length() * CELL
				var i := open.bsearch_custom([f, nxt], func(x: Array, y: Array) -> bool: return x[0] < y[0])
				open.insert(i, [f, nxt])
	var cells: Array[Vector2i] = []
	var at := goal
	while true:
		cells.push_front(to_world.call(at))
		if not came.has(at):
			break
		at = came[at]
	# From exactly `a` and to exactly `b` (beside the first and last cells, or instead of them).
	if cells[0] != a:
		if Vector2(cells[0]).distance_to(Vector2(a)) < CELL * 0.75 and not inside.call(start):
			cells[0] = a
		else:
			cells.push_front(a)
	if cells[-1] != b:
		if Vector2(cells[-1]).distance_to(Vector2(b)) < CELL * 0.75 and not inside.call(goal):
			cells[-1] = b
		else:
			cells.push_back(b)
	return cells


## The route through `points`, one block a step (each step moves along x or z).
static func _line(points: Array[Vector2i]) -> Array:
	var out: Array = [points[0]]
	for i in range(1, points.size()):
		var from: Vector2i = out[-1]
		var to := points[i]
		var d := to - from
		var n := maxi(absi(d.x), absi(d.y))
		for k in range(1, n + 1):
			var p := from + Vector2i(roundi(d.x * float(k) / n), roundi(d.y * float(k) / n))
			var last: Vector2i = out[-1]
			if p.x != last.x and p.y != last.y:
				out.append(Vector2i(p.x, last.y))  # no diagonal steps
			if p != out[-1]:
				out.append(p)
	return _without_loops(out)


## `line` with any stretch that comes back to a column it already passed cut out (where the coarse
## route doubles back for a block, the line would otherwise cross itself at two heights).
static func _without_loops(line: Array) -> Array:
	var out: Array = []
	var index := {}  # column -> its place in out
	for p: Vector2i in line:
		if index.has(p):
			var keep: int = index[p] + 1
			for q: Vector2i in out.slice(keep):
				index.erase(q)
			out.resize(keep)
			continue
		index[p] = out.size()
		out.append(p)
	return out


## The route's ground, evened out so that each step is at most one block up or down. Over water the
## bridge deck (one above the water) is fixed and the ground around it follows.
static func _even_out(world_seed: int, line: Array, laid: Dictionary, end_h: int = NO_END) -> PackedInt32Array:
	var n := line.size()
	var h := PackedInt32Array()
	h.resize(n)
	var fixed := PackedByteArray()
	fixed.resize(n)
	for i in n:
		var p: Vector2i = line[i]
		h[i] = TerrainGenerator.height_before_paths(world_seed, p.x, p.y)
		if laid.has(p):  # where it meets a route already laid: that route's ground
			var old: Dictionary = laid[p]
			h[i] = int(old.deck) if old.get("bridge", false) else int(old.h)
			fixed[i] = 1
			continue
		if h[i] < TerrainGenerator.SEA_LEVEL and Vector2(p).length() > TerrainGenerator.DRY_RADIUS:
			h[i] = TerrainGenerator.SEA_LEVEL + 1  # a bridge: walked on like ground this high (its deck)
			fixed[i] = 1
		elif Vector2(p).length() <= TerrainGenerator.DRY_RADIUS:
			fixed[i] = 1  # the spawn meadow keeps its ground exactly (only its surface becomes path)
	if end_h != NO_END:  # it ends at a landmark's door: level with its floor
		h[n - 1] = end_h
		fixed[n - 1] = 1
	for _pass in 4:
		for i in range(1, n):
			if fixed[i] == 0:
				h[i] = clampi(h[i], h[i - 1] - 1, h[i - 1] + 1)
		for i in range(n - 2, -1, -1):
			if fixed[i] == 0:
				h[i] = clampi(h[i], h[i + 1] - 1, h[i + 1] + 1)
	# No one-block dips or bumps along the way (a pothole, or a single step up and down again).
	for i in range(1, n - 1):
		if fixed[i] == 0 and h[i - 1] == h[i + 1] and h[i] != h[i - 1]:
			h[i] = h[i - 1]
	return h


## Writes route `r` into `cols`, `radius` blocks to each side of its middle. A column beside the middle
## takes the average ground of every middle column within `radius` of it, so a road climbing a slope
## has even steps across its width (not pits where two steps meet).
static func _lay(world_seed: int, cols: Dictionary, r: Dictionary, radius: int) -> void:
	var line: Array = r.line
	var heights: PackedInt32Array = r.heights
	var near := {}  # column -> [nearest off, height sum, count, height of the middle when off is 0]
	for i in line.size():
		var p: Vector2i = line[i]
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var c := p + Vector2i(dx, dz)
				var off := maxi(absi(dx), absi(dz))  # how far from the middle
				var n: Array = near.get(c, [radius + 1, 0, 0, 0])
				if off < int(n[0]):
					n[0] = off
					n[3] = heights[i]
				n[1] = int(n[1]) + heights[i]
				n[2] = int(n[2]) + 1
				near[c] = n
	for c: Vector2i in near:
		if StructurePlacer.at_column(world_seed, c.x, c.y) != null:
			continue  # the tower's own ground
		var n: Array = near[c]
		var off := int(n[0])
		var old: Dictionary = cols.get(c, {})
		# Already laid: the road is never changed by a path, and nearer the middle of a route wins
		# (where a route meets another, the one laid first keeps its ground).
		if not old.is_empty() and (old.kind == "road" and r.kind == "path" or int(old.off) <= off):
			continue
		var ground := TerrainGenerator.height_before_paths(world_seed, c.x, c.y)
		var water := ground < TerrainGenerator.SEA_LEVEL and Vector2(c).length() > TerrainGenerator.DRY_RADIUS
		var h := int(n[3]) if off == 0 else roundi(float(n[1]) / float(n[2]))
		var e := {"h": h, "kind": r.kind, "edge": off == radius, "off": off, "bridge": water}
		if Vector2(c).length() <= TerrainGenerator.DRY_RADIUS:
			e.h = ground  # the spawn meadow keeps its ground exactly
		if water:
			e.h = ground
			e["deck"] = TerrainGenerator.SEA_LEVEL + 1
		cols[c] = e


## Rails along the sides of every bridge: on each bridge column at the edge of its route, a fence
## running the way its railed neighbours do, so the rails join up even where a bridge runs slantwise.
static func _rail(cols: Dictionary) -> void:
	var railed := func(c: Vector2i) -> bool:
		var e: Dictionary = cols.get(c, {})
		return e.get("bridge", false) and e.get("edge", false)
	for c: Vector2i in cols:
		if not railed.call(c):
			continue
		var along_x := int(railed.call(c + Vector2i(1, 0))) + int(railed.call(c + Vector2i(-1, 0)))
		var along_z := int(railed.call(c + Vector2i(0, 1))) + int(railed.call(c + Vector2i(0, -1)))
		if along_x > 0 and along_z > 0:
			continue  # a corner where the bridge runs slantwise: left open (fences there would zigzag)
		cols[c]["rail"] = BlockLibrary.FENCE if along_x >= along_z else BlockLibrary.FENCE + 1
