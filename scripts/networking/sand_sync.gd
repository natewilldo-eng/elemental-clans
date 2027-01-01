class_name SandSync
extends Node
## S27-1: what the sandstorms do in Sandhallow (Sandstorm). Every peer works out the push on its own player, and says what there is to say. The HOST puts
## sand back where it lay, and lays a roof bare: a few blocks at a time while the storm blows, as world edits, and only while somebody is there to
## see it. Nothing that anybody built is touched, nor the sand close round anybody. Nothing is saved.
##
##   H -> C   sand_clock(s)   how late it is by the clock of the storms; every so often, and when a storm is called
##   C -> H   req_sand()      a guest who is ready asks for that
##
## Debug: /sand storm calls a storm (host).

signal told(what: String)

const STEP := 0.1
const EACH := 5
## The sand stays as it is this near to somebody.
const ROOM := 7.0
const SEEN := 60.0
const TELLS := 15.0

var building: BuildingController
var world_seed := 0
var is_host := true
## Callable() -> Dictionary: every player's body by peer.
var bodies: Callable
## Callable() -> PlayerController: the player here, or null.
var me: Callable
var level: Callable
## Callable() -> float: 0 in the night, 1 by day.
var daylight: Callable
var transport: Callable
## HOST. Callable() -> Array[Vector3]: where no storm covers anything any more (S27-2). Optional.
var kept: Callable

## The clock of the storms (seconds). Not the hour of the day: that one jumps when somebody sleeps.
var clock := 0.0
## HOST. Work out on another thread what a storm does (tests: not).
var in_background := true
## How much storm there is round the player here, and whether they are out of its way (SandView).
var amount := 0.0
var in_lee := false
var _since := 0.0
var _told := 0.0
var _task := -1
var _made: Array = []
var _storm := -1            # HOST. which one the work below is for
var _work: Array = []       # HOST. [[cell, id], ...], the next one last
var _said: Dictionary = {}  # which storm each word was last said in
var _was_in := false


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	set_process(Sandhallow.exists())
	set_physics_process(Sandhallow.exists())
	if is_host:
		clock = Sandstorm.EVERY * (randi() % 500) + Sandstorm.lasts() + 30.0  # (the first one comes some minutes after the world is opened)
	elif Sandhallow.exists():
		_send(1, &"req_sand", [])


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func now() -> float:
	return clock


func _solid(c: Vector3i) -> bool:
	return BuildingController.is_solid(building.block_at(c))


## How the storm pushes somebody at `at` now: not at all in the lee of something.
func wind_at(at: Vector3) -> Vector3:
	var blows := Sandstorm.push(world_seed, at, now())
	if blows == Vector3.ZERO or Sandstorm.sheltered(at, blows.normalized(), _solid):
		return Vector3.ZERO
	return blows * (0.5 if level.is_valid() and level.call() == Difficulty.PEACEFUL else 1.0)


# --- The player here ----------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or building == null:
		return
	var at := p.global_position
	if not Sandhallow.near(world_seed, at, Sandhallow.REACH + 40.0):
		amount = 0.0
		return
	amount = Sandstorm.amount(world_seed, at, now()) * (1.0 - smoothstep(Sandhallow.OVER + 40.0, Sandhallow.OVER + 70.0, at.y))
	var blows := wind_at(at) if amount > 0.02 else Vector3.ZERO
	in_lee = blows == Vector3.ZERO
	if blows != Vector3.ZERO and not p.riding and not p.sleeping and not p.dazed and not p.waiting_for_ground:
		p.push_velocity = blows
	_tell(at)


func _tell(at: Vector3) -> void:
	if not Sandhallow.near(world_seed, at):
		return
	_say("first", 0)
	var n := Sandstorm.number(now())
	var left := Sandstorm.until(world_seed, at, now())
	if left > 3.0 and left < 16.0:
		_say("coming", n)
	if daylight.is_valid() and float(daylight.call()) > 0.5 and not Sandhallow.green:
		for q in Sandhallow.pools(world_seed):
			if Vector2(at.x - q.x, at.z - q.z).length() < 9.0:
				_say("mirage", 0)
	if amount > 0.5 and not in_lee:
		_say("in_it", 0)
	if amount > 0.5:
		_was_in = true
	elif amount < 0.02 and _was_in:
		_was_in = false
		_say("over", 0)


func _say(what: String, n: int) -> void:
	if int(_said.get(what, -1)) != n:
		_said[what] = n
		told.emit(what)


# --- The host's part ----------------------------------------------------------------------------

func _process(delta: float) -> void:
	clock += delta
	if not is_host or building == null:
		return
	_told += delta
	if _told >= TELLS:
		_told = 0.0
		_tell_clock()
	_since += delta
	if _since >= STEP:
		_since = 0.0
		work()


## HOST. A few more blocks covered or laid bare, if a storm is over the land.
func work() -> void:
	var t := fposmod(now(), Sandstorm.EVERY)
	if Sandstorm.calm or t < (Sandstorm.AHEAD + Sandhallow.REACH) / Sandstorm.SPEED or t > Sandstorm.lasts() + 20.0:
		_work = []
		return
	var who: Array[Vector3] = []
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and Sandhallow.near(world_seed, (all[peer] as Node3D).global_position, Sandhallow.REACH + SEEN):
			who.append((all[peer] as Node3D).global_position)
	if who.is_empty():
		return
	var n := Sandstorm.number(now())
	if n != _storm:
		_storm = n
		_plan(n)
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_work = _made
	var left := EACH
	while left > 0 and not _work.is_empty():
		var w: Array = _work.pop_back()
		var at := Vector3(w[0]) + Vector3.ONE * 0.5
		if who.any(func(p: Vector3) -> bool: return p.distance_to(at) < ROOM) or building.somebody_in.is_valid() and building.somebody_in.call(w[0]):
			continue
		var is_now := building.block_at(w[0])
		var fill := int(w[1]) == TerrainGenerator.SAND
		if fill and (is_now != TerrainGenerator.AIR or building.block_at(w[0] + Vector3i.DOWN) == TerrainGenerator.AIR) or not fill and is_now != TerrainGenerator.SAND:
			continue
		building.world_edit(w[0], int(w[1]))
		left -= 1


func _plan(n: int) -> void:
	var edits := {}
	var c := Sandhallow.center(world_seed)
	for key: Vector3i in building.edit_log.chunk_keys():
		var some: Dictionary = building.edit_log.chunk_edits(key)
		for cell: Vector3i in some:
			if Vector2(cell.x, cell.z).distance_squared_to(c) < Sandhallow.REACH * Sandhallow.REACH:
				edits[cell] = some[cell]
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_work = []
	var keep: Array[Vector3] = []
	if kept.is_valid():
		keep.assign(kept.call())
	if in_background:
		_task = WorkerThreadPool.add_task(func() -> void: _made = plan(world_seed, n, edits, keep), false, "sandstorm")
	else:
		_work = plan(world_seed, n, edits, keep)


## What storm `n` does where `edits` have been made: [[cell, id], ...], the last one first.
static func plan(world_seed: int, n: int, edits: Dictionary, keep: Array[Vector3] = []) -> Array:
	var columns := {}
	var was := func(cell: Vector3i) -> int:
		var at := Vector2i(cell.x, cell.z)
		if not columns.has(at):
			columns[at] = TerrainGenerator.column_at(world_seed, cell.x, cell.z)
		return TerrainGenerator.block_in_column(columns[at], cell.x, cell.y, cell.z)
	var bare := Sandstorm.bares(world_seed, n)
	var built := edits.keys().any(func(e: Vector3i) -> bool: return not bare.is_empty() and int(edits[e]) != TerrainGenerator.AIR and int(edits[e]) != TerrainGenerator.SAND and Vector3(e).distance_to(Vector3(bare[0])) < 16.0)
	var out: Array = []
	if not built:
		for cell in bare:
			out.append([cell, TerrainGenerator.AIR])
	for cell in Sandstorm.covers(edits, was, keep):
		if built or not bare.has(cell):
			out.append([cell, TerrainGenerator.SAND])
	out.reverse()
	return out


## HOST, debug. The next storm sets out now.
func bring_storm() -> void:
	clock += Sandstorm.EVERY - fposmod(clock, Sandstorm.EVERY) + 0.01
	_tell_clock()


func _tell_clock() -> void:
	if is_inside_tree() and multiplayer.has_multiplayer_peer() and Sandhallow.exists():
		for id in multiplayer.get_peers():
			_send(id, &"sand_clock", [clock])


# --- Messages -----------------------------------------------------------------------------------

func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)


@rpc("any_peer", "call_remote", "reliable")
func req_sand() -> void:
	if is_host:
		_send(multiplayer.get_remote_sender_id(), &"sand_clock", [clock])


@rpc("authority", "call_remote", "reliable")
func sand_clock(s: Variant) -> void:
	if not is_host and s is float and is_finite(s) and absf(float(s)) < 1e9:
		clock = s
