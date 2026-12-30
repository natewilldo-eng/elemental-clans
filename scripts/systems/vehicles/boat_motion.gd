class_name BoatMotion
extends RefCounted
## S7-18, HOST: how a rowboat moves. Like JeepMotion it works on the blocks themselves (`block_at`), so it goes wherever a
## guest rows it. It keeps to water that is level under all of it and open above it, slides along a shore it meets at a
## slant, stops for swimmers and other boats, and settles on the ground if its water is taken away.

## Half its width and length.
const HALF := Vector2(0.6, 1.25)
const SPEED := 7.0
## S23-5: how many times faster a wind sail makes it.
const SAILS := 1.6
const BACK_SPEED := 2.5
const ACCELERATE := 4.0
const DRAG := 2.6
## Radians a second; it turns on the spot too, but slower.
const TURN := 1.5
## Middle to middle: how near it comes to another boat, and to a swimmer.
const KEEP_OFF_BOATS := 2.4
const KEEP_OFF_PEOPLE := 1.9
const NONE := -INF
const MOST_CELLS := 20000

enum {OPEN, WATER, SOLID}

## Callable(cell: Vector3i) -> int: the block there, loaded or not.
var block_at: Callable
## The water's surface under its middle, which way it faces (radians about y, 0 along -z), and how fast it goes.
var pos := Vector3.ZERO
var yaw := 0.0
var speed := 0.0
var boost := 1.0
var afloat := true
## What the last step ran into: "", "shore" or "someone".
var stopped_by := ""

var _cells: Dictionary = {}
var _moved := false


func _init(p_block_at: Callable) -> void:
	block_at = p_block_at


## The land changed (an edit): look at it afresh.
func forget() -> void:
	_cells.clear()


func _kind(cell: Vector3i) -> int:
	var known: Variant = _cells.get(cell)
	if known != null:
		return known
	var id := int(block_at.call(cell))
	var out := SOLID
	if BlockLibrary.is_water(id):
		out = WATER if id != TerrainGenerator.WATERFALL else SOLID  # (nobody rows up or down a waterfall)
	elif BlockLibrary.walk_through(id):
		out = OPEN
	if _cells.size() >= MOST_CELLS:
		_cells.clear()
	_cells[cell] = out
	return out


## The surface of the water in column (x, z), at most a block above or below `y`, with room over it for people sitting
## in a boat, or NONE.
func surface(x: float, z: float, y: float) -> float:
	var at := Vector3i(floori(x), roundi(y) + 1, floori(z))
	for i in 4:
		var kind := _kind(at)
		if kind == WATER:
			if i == 0 or _kind(at + Vector3i(0, 2, 0)) != OPEN or _kind(at + Vector3i(0, 1, 0)) != OPEN:
				return NONE
			return at.y + 1.0
		if kind == SOLID:
			return NONE
		at.y -= 1
	return NONE


## The surface a boat at `at` facing `angle` floats on, or NONE where it does not fit.
func floats(at: Vector3, angle: float) -> float:
	var middle := surface(at.x, at.z, at.y)
	if middle == NONE:
		return NONE
	var f := JeepMotion.forward_of(angle) * HALF.y
	var r := JeepMotion.right_of(angle) * HALF.x
	for d: Vector3 in [f, -f, f * 0.7 + r, f * 0.7 - r, -f * 0.7 + r, -f * 0.7 - r]:
		var s := surface(at.x + d.x, at.z + d.z, at.y)
		if s == NONE or absf(s - middle) > 1.0:
			return NONE
	return middle


func at_rest() -> bool:
	return speed == 0.0 and not _moved


## Rows on by `delta` seconds. `throttle` -1..1 (backwards, forwards), `steer` -1..1 (left, right). `boats` and `people`:
## where others are that it must not reach.
func step(delta: float, throttle: float, steer: float, boats: Array = [], people: Array = []) -> void:
	var was := pos
	var faced := yaw
	stopped_by = ""
	var here := surface(pos.x, pos.z, pos.y)
	afloat = here != NONE
	if not afloat:
		speed = 0.0
		_settle(delta)
		_moved = pos != was
		return
	throttle = clampf(throttle, -1.0, 1.0)
	var goal := throttle * (SPEED * boost if throttle > 0.0 else BACK_SPEED)
	speed = move_toward(speed, goal, (ACCELERATE if absf(goal) > absf(speed) or goal * speed < 0.0 else DRAG) * delta)
	var turned := wrapf(yaw - clampf(steer, -1.0, 1.0) * TURN * (0.55 + 0.45 * minf(absf(speed) / 3.0, 1.0)) * delta, -PI, PI)
	var go := JeepMotion.forward_of(turned) * speed * delta
	if speed != 0.0 and (_too_near(pos + go, boats, KEEP_OFF_BOATS) or _too_near(pos + go, people, KEEP_OFF_PEOPLE)):
		speed = 0.0
		go = Vector3.ZERO
		stopped_by = "someone"
	var fits_here := floats(pos, yaw) != NONE  # (if not, any way out is a good one)
	var done := false
	for way: Array in [[go, turned], [go, yaw], [Vector3(go.x, 0, 0), yaw], [Vector3(0, 0, go.z), yaw]]:
		var to: Vector3 = pos + way[0]
		if floats(to, way[1]) != NONE or (not fits_here and surface(to.x, to.z, to.y) != NONE):
			pos.x = to.x
			pos.z = to.z
			yaw = way[1]
			if way[0] != go:  # along the shore: slower
				speed = move_toward(speed, 0.0, 8.0 * delta)
			done = true
			break
	if not done:
		speed = 0.0
		stopped_by = "shore"
		if floats(pos, turned) != NONE:
			yaw = turned
	elif goal != 0.0 and speed != 0.0 and Vector2(pos.x - was.x, pos.z - was.z).length() < absf(speed) * delta * 0.2:
		speed = 0.0
		stopped_by = "shore"
	var level := surface(pos.x, pos.z, pos.y)
	if level != NONE:
		pos.y = move_toward(pos.y, level, 3.0 * delta)
	_moved = pos != was or yaw != faced


## True if `to` is nearer than `keep` to one of `others`, and nearer than where it is now (away is always allowed).
func _too_near(to: Vector3, others: Array, keep: float) -> bool:
	for o: Vector3 in others:
		if absf(o.y - to.y) > 3.0:
			continue
		var d := Vector2(o.x - to.x, o.z - to.z).length()
		if d < keep and d < Vector2(o.x - pos.x, o.z - pos.z).length():
			return true
	return false


## Without water: down to the ground, or up out of what was put on top of it, or up through deep water.
func _settle(delta: float) -> void:
	var cell := Vector3i(floori(pos.x), floori(pos.y + 0.01), floori(pos.z))
	var kind := _kind(cell)
	if kind == SOLID:
		pos.y = cell.y + 1.0
	elif kind == WATER:
		pos.y += 2.0 * delta
	elif _kind(cell + Vector3i.DOWN) != SOLID:
		pos.y = maxf(pos.y - 7.0 * delta, cell.y - 1.0) if _kind(cell + Vector3i.DOWN) == OPEN else maxf(pos.y - 7.0 * delta, float(cell.y))
	else:
		pos.y = maxf(pos.y - 7.0 * delta, float(cell.y))


func place(at: Vector3, angle: float) -> void:
	pos = at
	yaw = wrapf(angle, -PI, PI)
	speed = 0.0
	_moved = false


## Where someone getting out stands: the nearest dry ground beside it, or in the water next to it.
func way_out() -> Vector3:
	var land := JeepMotion.new(null, block_at)
	var r := JeepMotion.right_of(yaw)
	for far: float in [1.3, 1.9, 2.6, 3.3]:
		for i in 16:
			var turn := (i + 1) / 2 * (1 if i % 2 == 0 else -1) * TAU / 16.0
			var at := pos + r.rotated(Vector3.UP, turn) * far
			var s := land.surface(at.x, at.z, pos.y + 0.3)
			if s.ok and s.depth == 0 and absf(float(s.y) - pos.y) <= 1.4:
				return Vector3(at.x, float(s.y) + 0.05, at.z)
	return pos + r * 1.3 + Vector3(0, -0.6, 0)
