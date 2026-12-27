class_name SledMotion
extends BoatMotion
## S15-4, HOST: how a sled slides. Like JeepMotion it works on the blocks themselves, wherever a guest takes it. Downhill
## it gathers speed, uphill it loses it, and it runs far on snow and hardly at all on anything else. A rise of one block
## it goes up (which costs it speed), a higher one stops it. Where the ground falls away faster than it does itself (a ledge
## of two blocks, the top of a rise) it flies, and it always lands softly. Water holds
## it up, so nobody is ever dragged under; it stops for whoever is in the way.

const WIDE := 0.4
const LONG := 0.85
const CLIMB := 1.05
const LOOK_DOWN := 8
## How far ahead and behind it feels how the hill lies: steps of a block are a slope to it.
const FEEL := 3.0
const PULL := 13.0
const PULL_BACK := 9.0  # (uphill it is milder: feet must be able to push it up)
const MAX_SPEED := 20.0
## Pushing off with the feet: how hard, and up to what speed on snow and elsewhere.
const PUSH := 4.0
const PUSH_SPEED := 3.5
const PUSH_BARE := 1.4
const BACK := 1.2
const BRAKE := 9.0
## What slows it: always a little, on snow; the faster, the more; and off the snow a lot.
const GLIDE := 0.4
const AIR := 0.01
const BARE := 5.0
const SWING := 1.9
const FALL := 15.0
## S15-8: from this speed on it takes off; how far over the ground it would be NEAR and FAR ahead, and the little hop it makes.
const LIFT_SPEED := 4.0
const NEAR := 1.2
const FAR := 2.0
const NEAR_DROP := 0.6
const FAR_DROP := 1.02
const HOP := 1.3
## It moves no further than this at once (blocks), however slow the game is.
const STRIDE := 0.4
## How far it may be turned (radians) by what it glances off; anything blunter stops it.
const GLANCE := [0.1, 0.25, 0.45, 0.7, 1.0]
## Turned a quarter by a wall it met head on, it has hardly any speed left.
const GLANCE_COSTS := 1.3
## So much it can be turned in a short while (it wears off by so much a second): it does not spin round in a dead end.
const MOST_BENT := 1.8
const BENT_WEARS := 2.0
const KEEP_OFF_SLEDS := 2.0
const KEEP_OFF_FEET := 1.3

## Somebody sits on it (or it stays where it is).
var ridden := false
## Snow lies on whatever is open to the sky (else only on blocks of snow).
var snow_lies := false:
	set(v):
		if v != snow_lies:
			snow_lies = v
			_snow_cell = Vector3i(0, -100000, 0)
var falling := 0.0
var flying := false
var _bent := 0.0

var _snow_cell := Vector3i(0, -100000, 0)
var _snow := false


func forget() -> void:
	super()
	_snow_cell = Vector3i(0, -100000, 0)


## How high what is in `cell` holds a sled: 0 to 1.
func _fill(cell: Vector3i) -> float:
	var known: Variant = _cells.get(cell)
	if known != null:
		return known
	var id := int(block_at.call(cell))
	var out := 1.0
	if not BlockLibrary.is_water(id):
		if BlockLibrary.walk_through(id):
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


## The ground in column (x, z) for a runner at height `y`, or NONE if something too high stands there or there is no room
## for people over it. Nothing within LOOK_DOWN: as deep as it looked.
func surface(x: float, z: float, y: float) -> float:
	var cx := floori(x)
	var cz := floori(z)
	var top := floori(y + CLIMB + 0.001)
	for c in range(top, top - LOOK_DOWN, -1):
		var f := _fill(Vector3i(cx, c, cz))
		if f == 0.0:
			continue
		var h := c + f
		if h > y + CLIMB + 0.001:
			return NONE
		for above in range(c + 1, floori(h + 1.4) + 1):
			if _fill(Vector3i(cx, above, cz)) > 0.0:
				return NONE
		return h
	return float(top - LOOK_DOWN)


## How high its middle rides at `at` facing `angle`, or NONE where it does not fit. The end that trails may hang from a ledge it
## has just come over: that never holds it back (S15-8). In the air only what is ahead and under it counts.
func floats(at: Vector3, angle: float) -> float:
	var f := JeepMotion.forward_of(angle) * LONG
	var r := JeepMotion.right_of(angle) * WIDE
	var ends := [-INF, -INF]
	var middle := surface(at.x, at.z, at.y)
	if middle == NONE:
		return NONE
	var trails := 1 if speed >= 0.0 else 0
	for i in 2:
		if flying and i == trails:
			continue
		for side: float in [-1.0, 1.0]:
			var d := f * (1.0 if i == 0 else -1.0) + r * side
			var s := surface(at.x + d.x, at.z + d.z, at.y)
			if s == NONE:
				if i != trails:
					return NONE
				s = middle
			ends[i] = maxf(ends[i], s)
	if flying:
		return maxf(middle, ends[1 - trails])
	return maxf((ends[0] + ends[1]) / 2.0, middle - 0.35)


## How steeply it goes down ahead (blocks per block; negative: up).
func downhill() -> float:
	var f := JeepMotion.forward_of(yaw)
	return clampf((_feel(-f) - _feel(f)) / (FEEL * 2.0), -1.0, 1.0)


## The height of the ground FEEL blocks off towards `f`.
func _feel(f: Vector3) -> float:
	var y := pos.y
	for far in int(FEEL):  # a block at a time: it follows the steps, and stops feeling at a wall
		var p := pos + f * (far + 1.0)
		var s := surface(p.x, p.z, y)
		if s == NONE:
			break
		y = s
	return y


## Takes off, if the ground ahead falls away faster than it would itself.
func _lift() -> void:
	var fast := absf(speed)
	if flying or fast < LIFT_SPEED:
		return
	var f := JeepMotion.forward_of(yaw) * signf(speed)
	var near := surface(pos.x + f.x * NEAR, pos.z + f.z * NEAR, pos.y)
	if near == NONE or pos.y - near < NEAR_DROP:
		return
	var up := clampf((pos.y - _feel(-f)) / FEEL, -1.0, 0.7) * fast  # (as the ground behind it had it going)
	var far := surface(pos.x + f.x * FAR, pos.z + f.z * FAR, pos.y)
	var t := FAR / fast
	if far == NONE or pos.y + up * t - FALL * t * t * 0.5 - far < FAR_DROP:
		return
	flying = true
	falling = -up - HOP


## True if there is snow under it.
func on_snow() -> bool:
	var cell := Vector3i(floori(pos.x), floori(pos.y - 0.3), floori(pos.z))
	if cell != _snow_cell:
		_snow_cell = cell
		if _fill(cell) == 0.0:  # (between two steps of the hill)
			cell.y -= 1
		var id := int(block_at.call(cell))
		_snow = id == TerrainGenerator.SNOW or (snow_lies and SnowCover.kind_of(id) != SnowCover.WATER and _open_sky(cell))
	return _snow


func _open_sky(cell: Vector3i) -> bool:
	for up in range(1, 24):
		if SnowCover.kind_of(int(block_at.call(cell + Vector3i(0, up, 0)))) in [SnowCover.ROOF, SnowCover.LOW_ROOF]:
			return false
	return true


func at_rest() -> bool:
	return speed == 0.0 and not _moved and not flying


## Slides on by `delta` seconds. `throttle`: 1 pushes off, -1 brakes (and then pushes back a little).
func step(delta: float, throttle: float, steer: float, sleds: Array = [], people: Array = []) -> void:
	var parts := clampi(ceili(absf(speed) * delta / STRIDE), 1, 12)
	var moved := false
	var met := ""
	for i in parts:
		_step(delta / parts, throttle, steer, sleds, people)
		moved = moved or _moved
		met = stopped_by if stopped_by != "" else met
	_moved = moved
	stopped_by = met


func _step(delta: float, throttle: float, steer: float, sleds: Array, people: Array) -> void:
	var was := pos
	var was_yaw := yaw
	stopped_by = ""
	throttle = clampf(throttle, -1.0, 1.0)
	var here := floats(pos, yaw)
	var turned := yaw
	if not flying:
		_gather(delta, throttle)
		var quick := absf(speed) / MAX_SPEED
		var grip := 0.45 + 0.55 * minf(absf(speed) / 3.0, 1.0)
		if ridden:
			turned = wrapf(yaw - clampf(steer, -1.0, 1.0) * SWING * grip * (1.0 - 0.5 * quick) * delta, -PI, PI)
	elif ridden:  # (leaning in the air helps a little)
		turned = wrapf(yaw - clampf(steer, -1.0, 1.0) * SWING * 0.35 * delta, -PI, PI)
	var go := JeepMotion.forward_of(turned) * speed * delta
	if speed != 0.0 and (_too_near(pos + go, sleds, KEEP_OFF_SLEDS) or _too_near(pos + go, people, KEEP_OFF_FEET + absf(speed) * 0.05)):
		speed = 0.0
		go = Vector3.ZERO
		stopped_by = "someone"
	var level := here
	var done := false
	_bent = maxf(_bent - BENT_WEARS * delta, 0.0)
	var ways := [[go, turned], [go, yaw]]
	if speed != 0.0:  # it glances off a tree or the corner of a step, to the side the rider leans to first
		var lean := -1.0 if steer > 0.0 else 1.0
		for angle: float in GLANCE:
			if _bent + angle > MOST_BENT:
				break
			for side: float in [lean, -lean]:
				var off := wrapf(yaw + angle * side, -PI, PI)
				ways.append([JeepMotion.forward_of(off) * speed * delta, off])
	for way: Array in ways:
		var to: Vector3 = pos + way[0]
		var y := floats(to, way[1])
		if y == NONE:
			continue
		pos.x = to.x
		pos.z = to.z
		yaw = way[1]
		level = y
		if way[0] != go:
			var bent := absf(angle_difference(was_yaw, yaw))
			_bent += bent
			speed *= exp(-GLANCE_COSTS * bent)
		done = true
		break
	if not done:
		speed = 0.0
		stopped_by = "shore"
	elif speed != 0.0 and Vector2(pos.x - was.x, pos.z - was.z).length() < absf(speed) * delta * 0.2:
		speed = 0.0
		stopped_by = "shore"
	if level == NONE:  # built in, or land that came later: up and out
		pos.y += 4.0 * delta
	else:
		_ride(level, delta)
		_lift()
	_moved = not pos.is_equal_approx(was) or yaw != was_yaw


## What the hill, the snow and the feet do to its speed.
func _gather(delta: float, throttle: float) -> void:
	var snow := on_snow()
	if ridden:
		if throttle > 0.0:
			var most := PUSH_SPEED if snow else PUSH_BARE
			if speed < most:
				speed = minf(most, speed + PUSH * delta)
		elif throttle < 0.0:
			speed = move_toward(speed, -BACK if speed <= 0.0 else 0.0, (PUSH if speed <= 0.0 else BRAKE) * delta)
	if speed != 0.0 and throttle >= 0.0 and ridden:
		var slope := downhill() * signf(speed)
		speed += slope * (PULL if slope > 0.0 else PULL_BACK) * signf(speed) * delta
	var drag := (GLIDE if snow else BARE) + AIR * speed * speed
	if not ridden:
		drag = BRAKE
	elif throttle > 0.0 and absf(speed) <= PUSH_BARE:
		drag = 0.0  # (one always gets somewhere, also uphill)
		speed = maxf(speed, minf(PUSH_BARE, PUSH * delta))
	elif throttle < 0.0 and speed < 0.0:
		drag = 0.0
	speed = clampf(move_toward(speed, 0.0, drag * delta), -MAX_SPEED * 0.5, MAX_SPEED)


## Keeps it on the ground at `level`: up with the steps, down with the hill, and off a ledge through the air.
func _ride(level: float, delta: float) -> void:
	if flying and falling < 0.0:  # on its way up
		falling += FALL * delta
		pos.y -= falling * delta
		if pos.y < level:
			pos.y = minf(level, pos.y + maxf(5.0, absf(speed) * 1.3) * delta)
	elif pos.y <= level:
		pos.y = minf(level, pos.y + maxf(5.0, absf(speed) * 1.3) * delta)
		falling = 0.0
		flying = false
	elif flying or pos.y - level > 1.3:
		flying = true
		falling += FALL * delta
		if ridden:  # (what the hill would have given it on the way down)
			speed = minf(MAX_SPEED, absf(speed) + PULL * falling * delta / maxf(absf(speed), 5.0)) * (signf(speed) if speed != 0.0 else 1.0)
		pos.y = maxf(level, pos.y - falling * delta)
		if pos.y == level:
			var hard := falling - maxf(downhill(), 0.0) * absf(speed)  # (going down with the hill it hardly feels it)
			speed *= clampf(1.3 - hard * 0.03, 0.6, 1.0)
			falling = 0.0
			flying = false
	else:
		pos.y = maxf(level, pos.y - maxf(3.0, absf(speed) * 1.3) * delta)


func place(at: Vector3, angle: float) -> void:
	super(at, angle)
	falling = 0.0
	flying = false


## Where someone getting off stands: beside it, or on top of it.
func way_out() -> Vector3:
	var r := JeepMotion.right_of(yaw)
	var f := JeepMotion.forward_of(yaw)
	for d: Vector3 in [r * -1.0, r, f * -1.5, f * 1.5]:
		var s := surface(pos.x + d.x, pos.z + d.z, pos.y)
		if s != NONE and s > pos.y - 2.5:
			return Vector3(pos.x + d.x, s + 0.05, pos.z + d.z)
	return pos + Vector3(0, 0.5, 0)
