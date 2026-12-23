class_name WildlifeView
extends Node3D
## S5-9: draws the wildlife around the camera (Wildlife says who, where and when) and has it scatter from
## players: butterflies flutter off, crabs scuttle away and dig in, fish dart, birds take to the air.
## One MultiMesh for each kind. Only looks: nothing here can be touched, and nothing is sent.

## How near a player comes before each kind minds, and how quickly it is off (blocks per second).
static var SCARE: Dictionary = {Wildlife.BUTTERFLY: 2.6, Wildlife.CRAB: 4.5, Wildlife.FISH: 4.0, Wildlife.BIRD: 8.0}
static var DART: Dictionary = {Wildlife.BUTTERFLY: 2.2, Wildlife.CRAB: 3.0, Wildlife.FISH: 6.0, Wildlife.BIRD: 0.0}
## Furthest one is driven from its place, and how long it stays wary (seconds).
static var FURTHEST: Dictionary = {Wildlife.BUTTERFLY: 4.0, Wildlife.CRAB: 2.5, Wildlife.FISH: 4.0, Wildlife.BIRD: 0.0}
static var WARY: Dictionary = {Wildlife.BUTTERFLY: 2.5, Wildlife.CRAB: 6.0, Wildlife.FISH: 3.0, Wildlife.BIRD: 11.0}
## Wing beats: speed and width (radians) for each kind.
static var BEAT: Dictionary = {Wildlife.BUTTERFLY: Vector2(17.0, 1.05), Wildlife.CRAB: Vector2(22.0, 0.35), Wildlife.FISH: Vector2(9.0, 0.35),
	Wildlife.BIRD: Vector2(20.0, 0.8)}
const MOST := 160
const REFRESH_SECONDS := 0.4
## Cells worked out in one go on a worker thread (one can take 40 ms, too long for a frame).
const BATCH := 10
## How much bigger than life each kind is drawn, so they are easy to spot.
static var SCALE: Dictionary = {Wildlife.BUTTERFLY: 1.1, Wildlife.CRAB: 1.35, Wildlife.FISH: 1.5, Wildlife.BIRD: 1.45}
## Beyond this many blocks they are moved every third frame only.
const CLOSE := 18.0

var world_seed := 0
## Callable() -> DayClock.
var clock: Callable
## Callable() -> Camera3D or null.
var camera: Callable
## Callable() -> Dictionary {peer: Node3D}.
var bodies: Callable
## Callable(cell: Vector3i) -> int: the block there now, with everyone's edits.
var block_at: Callable
## 0..1: how much of it is drawn (GraphicsQuality).
var amount := 1.0

## {kind -> {cell: Vector2i -> Array of creatures}}, each creature with its own state (see _state).
var _cells: Dictionary = {}
var _queue: Array = []  # [kind, cell] still to work out, nearest first
var _mms: Dictionary = {}
var _nodes: Array[MultiMeshInstance3D] = []
var _since := REFRESH_SECONDS
var _frame := 0
var _now := 0.0  # seconds drawn so far
var _task := -1
var _batch: Array = []  # [kind, cell, creatures] of the running task
var _slots: Dictionary = {}  # kind -> who each MultiMesh instance showed last
var _shown: Dictionary = {}

static var _meshes: Dictionary = {}


func setup(p_seed: int) -> void:
	world_seed = p_seed
	for kind in Wildlife.KINDS:
		_cells[kind] = {}
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh_for(kind)
		mm.instance_count = MOST
		var slots: Array = []
		slots.resize(MOST)
		_slots[kind] = slots
		mm.visible_instance_count = 0
		_mms[kind] = mm
		var node := MultiMeshInstance3D.new()
		node.name = kind.capitalize()
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = load("res://scripts/world/wildlife.gdshader")
		mat.set_shader_parameter("swims", kind == Wildlife.FISH)
		node.material_override = mat
		add_child(node)
		_nodes.append(node)


## How many of each kind are showing now: {kind: count}.
func showing() -> Dictionary:
	return _shown.duplicate()


func _process(delta: float) -> void:
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	var time: DayClock = clock.call() if clock.is_valid() else null
	if cam == null or time == null:
		return
	_since += delta
	if _since >= REFRESH_SECONDS:
		_since = 0.0
		look_around(cam.global_position)
	_work()
	var near: Array = []
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for b: Variant in all.values():
		if b is Node3D and is_instance_valid(b):
			near.append((b as Node3D).global_position)
	draw(cam.global_position, near, Wildlife.seconds(time), time.hour, delta)


## Lists the cells within reach of `center` that are not worked out yet, and forgets the far ones.
func look_around(center: Vector3) -> void:
	_queue.clear()
	var here := Vector2(center.x, center.z)
	for kind in Wildlife.KINDS:
		var size: float = Wildlife.CELL[kind]
		var reach: float = Wildlife.RADIUS[kind] + size * 0.7
		var known: Dictionary = _cells[kind]
		for cell: Vector2i in known.keys():
			if ((Vector2(cell) + Vector2(0.5, 0.5)) * size).distance_to(here) > reach + size * 2.0:
				known.erase(cell)
		for cz in range(floori((here.y - reach) / size), floori((here.y + reach) / size) + 1):
			for cx in range(floori((here.x - reach) / size), floori((here.x + reach) / size) + 1):
				var cell := Vector2i(cx, cz)
				var off := ((Vector2(cell) + Vector2(0.5, 0.5)) * size).distance_to(here)
				if off <= reach and not known.has(cell):
					_queue.append([kind, cell, off / reach])
	_queue.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])  # (taken from the end)
	for mm: MultiMesh in _mms.values():  # (else it is worked out again whenever one moves)
		mm.custom_aabb = AABB(center - Vector3.ONE * 140.0, Vector3.ONE * 280.0)


## Keeps a worker thread busy with the nearest cells still waiting, and takes in what it has done.
func _work() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_take()
	if _queue.is_empty():
		return
	_batch = []
	while not _queue.is_empty() and _batch.size() < BATCH:
		var next: Array = _queue.pop_back()
		if not (_cells[next[0]] as Dictionary).has(next[1]):
			_batch.append([next[0], next[1], []])
	if not _batch.is_empty():
		_task = WorkerThreadPool.add_task(_work_out.bind(world_seed, _batch), false, "wildlife")


## Waits for the running task (if any) and takes in its cells.
func _take() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	for done: Array in _batch:
		_cells[done[0]][done[1]] = done[2]


## (On a worker thread: touches nothing but `batch`.)
static func _work_out(p_seed: int, batch: Array) -> void:
	for job: Array in batch:
		var list := Wildlife.in_cell(p_seed, job[0], job[1])
		for c: Dictionary in list:
			c.merge(_state())
		job[2] = list


## Works out everything still waiting, now (tests and pictures).
func finish() -> void:
	_take()
	while not _queue.is_empty():
		_work()
		_take()


func _exit_tree() -> void:
	_take()


## What a creature does because of players, on this peer: how far it has been driven from its place, how
## wary it is (seconds left), how far off its perch or into the sand (0..1), and whether its place still stands.
static func _state() -> Dictionary:
	return {"off": Vector3.ZERO, "wary": 0.0, "up": 0.0, "stands": true, "checked": -100.0, "last": {}}


## Places everyone for time `t` (Wildlife.seconds) and `hour`. `players`: where each player stands.
func draw(center: Vector3, players: Array, t: float, hour: float, delta: float) -> void:
	_frame += 1
	_now += delta
	for kind in Wildlife.KINDS:
		var n := 0
		var mm: MultiMesh = _mms[kind]
		var out := Wildlife.out_at(kind, hour) * amount
		if out > 0.0:
			var radius: float = Wildlife.RADIUS[kind]
			var strays := radius + (60.0 if kind == Wildlife.BIRD else 5.0)  # how far off its home one may be
			for list: Array in (_cells[kind] as Dictionary).values():
				for c: Dictionary in list:
					# They come out one by one as the hour comes (and fewer at Low).
					if n >= MOST or fposmod(c.phase * 7.13 + c.size * 31.7, 1.0) >= out:
						continue
					var home: Vector3 = c.home
					if home.distance_squared_to(center) > strays * strays:
						continue
					# The far ones move every third frame, in turn; a flying bird always does.
					var last: Dictionary = c.last
					var w := last
					if last.is_empty() or last.away < CLOSE or (last.moving > 0.0 and kind == Wildlife.BIRD) or (_frame + n) % 3 == 0:
						w = Wildlife.where(c, t)
						w.away = (w.at as Vector3).distance_to(center)
						if w.away <= radius:
							_look_after(c, w, t)
							_scatter(c, w, players, t, minf(_now - float(last.get("t", _now - delta)), 0.25))
						w.t = _now
						c.last = w
					if w.away > radius or (not c.stands and kind != Wildlife.BIRD):
						continue
					_place(mm, n, c, w, smoothstep(0.0, 0.12, 1.0 - float(w.away) / radius))
					n += 1
		mm.visible_instance_count = n
		_shown[kind] = n


## Now and then: is its flower, water, sand or perch still there?
func _look_after(c: Dictionary, w: Dictionary, t: float) -> void:
	if not block_at.is_valid() or absf(t - float(c.checked)) < 3.0 or c.kind == Wildlife.BIRD and w.moving > 0.0:
		return
	c.checked = t + fposmod(c.phase * 13.0, 1.0)
	c.stands = Wildlife.still_there(c, w.at if c.kind != Wildlife.CRAB else c.home, block_at)


## Moves `c` away from players near it, and back once they have gone. Changes w.at, w.yaw and w.moving.
func _scatter(c: Dictionary, w: Dictionary, players: Array, t: float, delta: float) -> void:
	var kind: String = c.kind
	var off: Vector3 = c.off
	var at: Vector3 = w.at + off
	var reach: float = SCARE[kind]
	var push := Vector3.ZERO
	for p: Vector3 in players:
		var gap := at - p
		if absf(gap.y) < 9.0 and Vector2(gap.x, gap.z).length() < reach:
			gap.y = 0.0
			push += gap.normalized() if gap.length() > 0.05 else Vector3(1, 0, 0)
			c.wary = WARY[kind]
	c.wary = maxf(float(c.wary) - delta, 0.0)
	var wary := float(c.wary) > 0.0
	if kind == Wildlife.BIRD:
		# Off the perch (or its perch is gone): up, and round above it until all is quiet.
		var flee: bool = (wary or not c.stands) and w.moving == 0.0 or wary and float(c.up) > 0.0
		c.up = move_toward(c.up, 1.0 if flee else 0.0, delta * (0.7 if flee else 0.3))
		if c.up > 0.0:
			var a: float = t * 0.75 + float(c.lag) * 60.0
			var high: float = smoothstep(0.0, 1.0, c.up)
			var ring := (w.at as Vector3) + Vector3(cos(a) * 8.0, 9.0 + c.lag * 50.0, sin(a) * 8.0)
			w.at = (w.at as Vector3).lerp(ring, high)
			w.yaw = lerp_angle(w.yaw, -a + PI, high)
			w.moving = 1.0
		return
	if push != Vector3.ZERO:
		var step := push.normalized() * float(DART[kind]) * delta
		if off.length() < float(FURTHEST[kind]) and _can_go(kind, at + step):
			off += step
			w.moving = 1.0
			w.yaw = atan2(-push.x, -push.z) + (PI / 2.0 if kind == Wildlife.CRAB else 0.0)
	elif not wary:
		off = off.move_toward(Vector3.ZERO, delta * 0.6)
	c.off = off
	match kind:
		Wildlife.BUTTERFLY:
			c.up = move_toward(c.up, 1.0 if wary else 0.0, delta * (1.5 if wary else 0.3))
			w.at += off + Vector3(0, 2.2 * smoothstep(0.0, 1.0, c.up), 0)
		Wildlife.CRAB:
			# With someone still close it digs in, and comes up when they have gone.
			c.up = move_toward(c.up, 1.0 if wary and off.length() > 1.2 or push != Vector3.ZERO and float(c.wary) > 0.0 and off.length() > 0.8 else 0.0, delta * 1.6)
			w.at += off - Vector3(0, 0.22 * float(c.up), 0)
		_:
			w.at += off


## Whether one may flee to `at`: a fish only through water, a crab only over level sand.
func _can_go(kind: String, at: Vector3) -> bool:
	if not block_at.is_valid() or kind == Wildlife.BUTTERFLY:
		return true
	if kind == Wildlife.FISH:
		return BlockLibrary.is_water(int(block_at.call(Vector3i(at.floor()))))
	var cell := Vector3i((at + Vector3(0, 0.1, 0)).floor())
	return not BuildingController.is_solid(int(block_at.call(cell))) and not BlockLibrary.is_water(int(block_at.call(cell))) \
		and BuildingController.is_solid(int(block_at.call(cell + Vector3i.DOWN)))


func _place(mm: MultiMesh, n: int, c: Dictionary, w: Dictionary, near: float) -> void:
	var s: float = c.size * near * float(SCALE[c.kind])
	mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, w.yaw).scaled(Vector3(s, s, s)), w.at))
	var moving: float = w.moving
	var slots: Array = _slots[c.kind]
	var shown: Variant = slots[n]
	if shown != null and is_same(shown[0], c) and shown[1] == moving:
		return  # its colour and wing beats are set already
	slots[n] = [c, moving]
	mm.set_instance_color(n, c.tint)
	var beat: Vector2 = BEAT[c.kind]
	# (A bird glides between bursts of wing beats, and folds its wings on its perch.)
	mm.set_instance_custom_data(n, Color(c.phase * 5.0, beat.x, beat.y * moving, 1.0 - moving if c.kind == Wildlife.BIRD else 0.0))


## The body of `kind`, facing -z, made of PetShape's bevelled boxes. White parts take the creature's tint.
static func mesh_for(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var dark := Color("#2c2a30")
	var w := Color.WHITE
	var out: Array = []
	match kind:
		Wildlife.BUTTERFLY:
			out.append(PetShape.box(Vector3(0.03, 0.03, 0.17), Vector3.ZERO, dark))
			for side: float in [-1.0, 1.0]:
				out.append(PetShape.box(Vector3(0.15, 0.012, 0.13), Vector3(side * 0.095, 0, -0.045), w, Vector3(0, side * 0.35, 0)))
				out.append(PetShape.box(Vector3(0.11, 0.012, 0.1), Vector3(side * 0.08, 0, 0.055), Color(0.86, 0.86, 0.86), Vector3(0, side * -0.4, 0)))
				out.append(PetShape.box(Vector3(0.03, 0.014, 0.1), Vector3(side * 0.165, 0, -0.06), Color(0.3, 0.3, 0.3), Vector3(0, side * 0.35, 0)))
		Wildlife.CRAB:
			out.append(PetShape.box(Vector3(0.24, 0.09, 0.17), Vector3(0, 0.09, 0), w))
			out.append(PetShape.box(Vector3(0.17, 0.04, 0.12), Vector3(0, 0.14, 0.01), Color(0.85, 0.85, 0.85)))
			for side: float in [-1.0, 1.0]:
				out.append(PetShape.box(Vector3(0.022, 0.06, 0.022), Vector3(side * 0.04, 0.17, -0.07), dark))
				out.append(PetShape.box(Vector3(0.1, 0.07, 0.09), Vector3(side * 0.17, 0.1, -0.13), w, Vector3(0, side * 0.5, 0)))
				for i in 3:
					out.append(PetShape.box(Vector3(0.13, 0.024, 0.024), Vector3(side * 0.165, 0.05, -0.04 + i * 0.05), Color(0.8, 0.8, 0.8), Vector3(0, 0, side * -0.5)))
		Wildlife.FISH:
			out.append(PetShape.box(Vector3(0.07, 0.12, 0.26), Vector3(0, 0, -0.03), w))
			out.append(PetShape.box(Vector3(0.05, 0.08, 0.1), Vector3(0, 0, -0.17), Color(0.85, 0.85, 0.85)))
			out.append(PetShape.box(Vector3(0.022, 0.13, 0.1), Vector3(0, 0, 0.16), Color(0.75, 0.75, 0.75)))
			out.append(PetShape.box(Vector3(0.018, 0.06, 0.1), Vector3(0, 0.075, -0.02), Color(0.75, 0.75, 0.75)))
			for side: float in [-1.0, 1.0]:
				out.append(PetShape.box(Vector3(0.012, 0.025, 0.025), Vector3(side * 0.032, 0.015, -0.17), dark))
		_:
			out.append(PetShape.box(Vector3(0.09, 0.1, 0.2), Vector3(0, 0.1, 0.0), w))
			out.append(PetShape.box(Vector3(0.07, 0.05, 0.15), Vector3(0, 0.065, -0.02), Color(1.0, 0.97, 0.9)))
			out.append(PetShape.box(Vector3(0.08, 0.085, 0.085), Vector3(0, 0.19, -0.1), w))
			out.append(PetShape.box(Vector3(0.026, 0.024, 0.05), Vector3(0, 0.18, -0.155), Color(1.0, 0.8, 0.35)))
			out.append(PetShape.box(Vector3(0.06, 0.02, 0.13), Vector3(0, 0.12, 0.15), Color(0.75, 0.75, 0.75)))
			for side: float in [-1.0, 1.0]:
				out.append(PetShape.box(Vector3(0.012, 0.02, 0.02), Vector3(side * 0.038, 0.205, -0.115), dark))
				out.append(PetShape.box(Vector3(0.24, 0.02, 0.12), Vector3(side * 0.165, 0.135, 0.0), Color(0.82, 0.82, 0.82)))
				out.append(PetShape.box(Vector3(0.012, 0.055, 0.012), Vector3(side * 0.022, 0.028, 0.0), Color(0.9, 0.65, 0.3)))
	var made := PetShape.mesh(out)
	_meshes[kind] = made
	return made
