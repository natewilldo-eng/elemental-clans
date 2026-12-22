class_name JeepMotion
extends RefCounted
## S5-14, HOST: how the jeep drives. It works on the blocks themselves (`block_at`), not on physics
## shapes, so it drives the same wherever a guest takes it, also where the host has no land loaded.
##
## Every step it feels the ground under a grid of points (POINTS). A rise of one block it climbs, a bigger
## one stops it, deep water stops it at the edge, and off a ledge it falls and lands softly. It slows and
## stops for anyone ahead of it (clear_speed), so it never touches a player or a creature.

## Half its width and length, and how far it is between its axles.
const HALF := Vector2(0.85, 1.4)
const AXLES := 2.2
## The most it climbs, the room it needs above the ground, and how far down it looks for ground.
const CLIMB := 1.05
const TALL := 1.8
const LOOK_DOWN := 8
## Water this deep (blocks) it will not go into.
const TOO_DEEP := 2
## People and creatures: how far off it stays, and how much room beside it is enough.
const KEEP_OFF := 1.0
const BESIDE := 0.55
const GRAVITY := 20.0
const RISE := 7.0
const MOST_CELLS := 20000
## Blocks that make a road.
const ROAD := [TerrainGenerator.PATH, TerrainGenerator.ROAD, TerrainGenerator.CITY_STONE, TerrainGenerator.MOSSY_CITY_STONE]

var rules: JeepRules
## Callable(cell: Vector3i) -> int: the block there, loaded or not.
var block_at: Callable
## The ground under its middle, which way it faces (radians about y, 0 along -z) and how fast it goes.
var pos := Vector3.ZERO
var yaw := 0.0
var speed := 0.0
## How it leans: nose up, and right side up (radians).
var pitch := 0.0
var roll := 0.0
## What the last step ran into: "", "blocked" (a wall, a tree), "water" or "someone".
var stopped_by := ""
var falling := 0.0
## In water: how deep where it stands.
var depth := 0

var _slope := Vector2.ZERO  # rise per block forwards and to the right, as the ground lies
var _cells: Dictionary = {}
var _road_cell := Vector3i(0, -100000, 0)  # the cell _road is about
var _road := false


func _init(p_rules: JeepRules, p_block_at: Callable) -> void:
	rules = p_rules
	block_at = p_block_at


## The land changed (an edit): look at it afresh.
func forget() -> void:
	_cells.clear()
	_road_cell = Vector3i(0, -100000, 0)


static func forward_of(angle: float) -> Vector3:
	return Vector3(-sin(angle), 0.0, -cos(angle))


static func right_of(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, -sin(angle))


## How high block `id` fills its cell (0 to 1), and negative for water.
func _fill(cell: Vector3i) -> float:
	var known: Variant = _cells.get(cell)
	if known != null:
		return known
	var id := int(block_at.call(cell))
	var out := 1.0
	if BlockLibrary.is_water(id):
		out = -1.0
	elif BlockLibrary.walk_through(id):
		out = 0.0
	else:
		var boxes := BlockLibrary.boxes(id)
		if not boxes.is_empty():
			out = 0.0
			for b in boxes:
				out = maxf(out, b.end.y)
	if _cells.size() >= MOST_CELLS:
		_cells.clear()
	_cells[cell] = out
	return out


## The ground at column (x, z) for a wheel now at height `y`: {ok: false if something too high stands
## there or there is no room above, y, depth: of water over it}.
func surface(x: float, z: float, y: float) -> Dictionary:
	var cx := floori(x)
	var cz := floori(z)
	var top := floori(y + CLIMB + 0.001)
	var water := 0
	for c in range(top, top - LOOK_DOWN, -1):
		var f := _fill(Vector3i(cx, c, cz))
		if f < 0.0:
			water += 1
			continue
		if f == 0.0:
			continue
		var h := c + f
		if h > y + CLIMB + 0.001:
			return {"ok": false, "y": h, "depth": 0}
		for above in range(floori(h + 0.01), floori(h + TALL) + 1):
			if above > c and _fill(Vector3i(cx, above, cz)) > 0.0:
				return {"ok": false, "y": h, "depth": water}
		return {"ok": true, "y": h, "depth": water}
	return {"ok": true, "y": float(top - LOOK_DOWN), "depth": water}


## The ground under all of it at `at` facing `angle`: {ok, y (where its middle rides), slope: Vector2,
## depth, level: every point at one height, why: "" | "blocked" | "water"}.
func ground(at: Vector3, angle: float) -> Dictionary:
	var f := forward_of(angle)
	var r := right_of(angle)
	var highest := -INF
	var lowest := INF
	var middle := -INF
	var deep := 0
	var ends := [[0.0, 0.0], [0.0, 0.0]]  # [front, back][left, right]
	for row in 4:
		var along := HALF.y * (1.0 - row * 2.0 / 3.0)
		for col in 3:
			var across := HALF.x * (col - 1)
			var p := at + f * along + r * across
			var s := surface(p.x, p.z, at.y + _slope.x * along + _slope.y * across)
			if not s.ok:
				return {"ok": false, "y": at.y, "slope": _slope, "depth": 0, "level": false, "why": "blocked"}
			var y: float = s.y
			highest = maxf(highest, y)
			lowest = minf(lowest, y)
			deep = maxi(deep, s.depth)
			if row == 0 or row == 3:
				if col != 1:
					ends[0 if row == 0 else 1][0 if col == 0 else 1] = y
			else:
				middle = maxf(middle, y)
	# A wheel over a hole hangs; it does not pull the rest down.
	for e: Array in ends:
		for i in 2:
			e[i] = maxf(e[i], highest - CLIMB)
	var front: float = (ends[0][0] + ends[0][1]) / 2.0
	var back: float = (ends[1][0] + ends[1][1]) / 2.0
	var left: float = (ends[0][0] + ends[1][0]) / 2.0
	var right: float = (ends[0][1] + ends[1][1]) / 2.0
	var slope := Vector2(clampf((front - back) / (HALF.y * 2.0), -1.0, 1.0), clampf((right - left) / (HALF.x * 2.0), -0.7, 0.7))
	return {"ok": deep < TOO_DEEP, "y": maxf((front + back) / 2.0, middle - 0.35), "slope": slope, "depth": deep,
		"level": highest - lowest < 0.01, "why": "water" if deep >= TOO_DEEP else ""}


## The fastest it may go (forwards, or backwards if `back`) without reaching any of `others` (the feet of
## players and creatures who are not in it): it can always stop KEEP_OFF short of them.
func clear_speed(others: Array, back: bool) -> float:
	var f := forward_of(yaw) * (-1.0 if back else 1.0)
	var r := right_of(yaw)
	var most := INF
	for o: Vector3 in others:
		var to := o - pos
		if absf(to.y) > 2.5 or absf(to.dot(r)) > HALF.x + BESIDE:
			continue
		var gap := to.dot(f) - HALF.y
		if gap < 0.0:
			continue  # beside it or behind
		most = minf(most, sqrt(2.0 * rules.num("brake") * 0.7 * maxf(gap - KEEP_OFF, 0.0)))
	return most


## True if it stands still on the ground.
func at_rest() -> bool:
	return speed == 0.0 and falling == 0.0


## Drives on by `delta` seconds. `throttle` -1..1 (backwards, forwards), `steer` -1..1 (left, right).
## `others`: see clear_speed.
func step(delta: float, throttle: float, steer: float, brake: bool, others: Array) -> void:
	stopped_by = ""
	throttle = clampf(throttle, -1.0, 1.0)
	steer = clampf(steer, -1.0, 1.0)
	var here := ground(pos, yaw)
	if here.why == "blocked":  # built in, or land that came later: up and out
		pos.y += 1.0
		speed = 0.0
		return
	depth = here.depth
	var flying: bool = pos.y > here.y + 0.3
	var goal := 0.0
	if throttle > 0.0 and not brake:
		goal = throttle * (rules.num("road_speed") if _on_road() else rules.num("speed")) * (1.0 - 0.45 * clampf(_slope.x, 0.0, 1.0))
	elif throttle < 0.0 and not brake:
		goal = throttle * rules.num("reverse_speed")
	if depth > 0:
		goal *= rules.num("wade")
	var rate := rules.num("accelerate")
	if brake or goal * speed < 0.0:
		rate = rules.num("brake")
	elif absf(goal) < absf(speed):
		rate = rules.num("coast")
	if not flying:
		speed = move_toward(speed, goal, rate * delta)
	if speed != 0.0 or goal != 0.0:
		var most := clear_speed(others, speed < 0.0 or (speed == 0.0 and goal < 0.0))
		if absf(speed) > most or (most < 0.05 and goal != 0.0):
			speed = signf(speed) * minf(absf(speed), most)
			stopped_by = "someone"
	var turn := 0.0
	if not flying:
		var s := absf(speed)
		turn = -steer * rules.num("turn") * minf(s / 3.5, 1.0) * (1.0 - 0.45 * minf(s / rules.num("road_speed"), 1.0)) * signf(speed) * delta
	var to := pos + forward_of(yaw + turn) * speed * delta
	var next := ground(to, yaw + turn)
	if next.ok or (here.why == "water" and next.why != "blocked"):  # (already in deep water: any way out)
		pos = Vector3(to.x, pos.y, to.z)
		yaw = wrapf(yaw + turn, -PI, PI)
	else:
		var straight := pos + forward_of(yaw) * speed * delta
		var on := ground(straight, yaw)
		if turn != 0.0 and on.ok:  # its tail would catch: no room to turn here, but on it goes
			pos = Vector3(straight.x, pos.y, straight.z)
			next = on
		else:
			stopped_by = next.why
			speed = 0.0
			next = here
	_settle(next, delta)


func _settle(g: Dictionary, delta: float) -> void:
	depth = g.depth
	if pos.y < g.y:
		falling = 0.0
		pos.y = minf(g.y, pos.y + maxf(RISE, absf(speed) * 1.2) * delta)
	elif pos.y > g.y:
		falling += GRAVITY * delta
		pos.y = maxf(g.y, pos.y - falling * delta)
		if pos.y == g.y:
			falling = 0.0
	else:
		falling = 0.0
	_slope = _slope.lerp(g.slope, clampf(12.0 * delta, 0.0, 1.0)) if pos.y <= g.y + 0.5 else _slope
	pitch = atan(_slope.x) * 0.85
	roll = atan(_slope.y) * 0.85


func _on_road() -> bool:
	var cell := Vector3i(floori(pos.x), floori(pos.y - 0.5), floori(pos.z))
	if cell != _road_cell:
		_road_cell = cell
		_road = int(block_at.call(cell)) in ROAD
	return _road


## Stands it at `at` facing `angle`, still.
func place(at: Vector3, angle: float) -> void:
	pos = at
	yaw = wrapf(angle, -PI, PI)
	speed = 0.0
	falling = 0.0
	_slope = Vector2.ZERO
	pitch = 0.0
	roll = 0.0


## Where someone getting out can stand: to the left, the right, behind, in front, or on top of it.
func way_out(first_side: float = -1.0) -> Vector3:
	var f := forward_of(yaw)
	var r := right_of(yaw)
	for d: Vector3 in [r * first_side * (HALF.x + 0.75), r * -first_side * (HALF.x + 0.75), f * -(HALF.y + 0.8), f * (HALF.y + 0.8)]:
		var p := pos + d
		var s := surface(p.x, p.z, pos.y)
		if s.ok and s.depth < TOO_DEEP and s.y > pos.y - 3.0:
			return Vector3(p.x, float(s.y) + 0.05, p.z)
	return pos + Vector3(0, 2.0, 0)
