class_name SpringSync
extends Node
## S27-4: the spring of Sandhallow runs again (docs/SANDHALLOW.md). Once Madam Gilt's machine is scrap (GiltSync.beaten) a right click on the stone lid in the middle of the
## buried city opens it: the ground shakes, the water comes, and the land turns green from the fountain outwards (Sandhallow.green; the seed's own blocks, no edits).
## From then on no storm comes (Sandstorm.calm), people live there (Homecoming) and dunestilts (WildSpawner). The HOST opens it and saves "spring". In the
## middle of the Sink lies a stone over the way down; somebody knocks on it from below. S28-1: whoever knocks back opens it ("below": DeepWays.opened): the stone sinks away, and under it a
## shaft goes down into Underhaven. While Madam Gilt is there again the stone lies over it (DeepWays.covered: every peer for itself).
##
##   C -> H   req_spring()           a guest who is ready asks how things stand
##   C -> H   req_spring_use()       a right click on the lid
##   C -> H   req_spring_knock()     a right click on the stone over the way down
##   H -> C   spring_now(runs, rising, below)
##
## Debug: /sand spring: the spring runs at once (host).

signal told(what: String)
signal changed
## Every peer: the ground begins to shake; and the water comes.
signal rising_now
signal opened
## The stone over the way down sinks away.
signal went_down

const REACH := 4.6
## From the click to the water, and how fast the green goes over the land (blocks a second).
const RISE := 6.0
const SPREADS := 11.0
const PER_FRAME := 160
## The land that was being made just then is looked over once more after so long.
const AGAIN_AFTER := 9.0

var is_host := true
var local_peer := 1
var world_seed := 0
var gilt: GiltSync
var building: BuildingController
## SeedVoxelGenerator.forget.
var forget: Callable
var bodies: Callable
var allow: Callable
var transport: Callable

var runs := false:
	set(v):
		runs = v
		Sandstorm.calm = v
		Sandhallow.green = v
## The way down into Underhaven is open.
var below := false:
	set(v):
		below = v
		DeepWays.opened = v
## Seconds until the water comes, or -1.
var rising := -1.0

var _task := -1
var _made: Array = []
## What is still to be laid over the loaded land: [cells, how far, seconds since (below 0: waits), all at once].
var _paint: Array = []


func _init() -> void:
	below = DeepWays.opened
	runs = Sandhallow.green  # (the save or the host's welcome said so before the land was made)


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	if not is_host and Sandhallow.exists():
		_send(1, &"req_spring", [])


func to_save() -> Dictionary:
	return {"runs": runs, "below": below}


func load_saved(d: Variant) -> void:
	runs = d is Dictionary and d.get("runs") is bool and d.runs and Sandhallow.exists()
	below = runs and d.get("below") is bool and d.below and Underhaven.exists()
	changed.emit()


# --- Host -------------------------------------------------------------------------------------------

func request_use() -> void:
	if is_host:
		handle_use(local_peer)
	else:
		_send(1, &"req_spring_use", [])


## HOST. A right click on the lid. Returns "" or why not.
func handle_use(peer: int) -> String:
	if not Sandhallow.exists() or gilt == null or not gilt.beaten or runs or rising >= 0.0:
		return "no"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) or (body as Node3D).global_position.distance_to(SandTrials.lid(world_seed)) > REACH + 1.5:
		return "too_far"
	begin()
	return ""


func request_knock() -> void:
	if is_host:
		handle_knock(local_peer)
	else:
		_send(1, &"req_spring_knock", [])


## HOST. A knock on the stone. Returns "" if it opens, or why not.
func handle_knock(peer: int) -> String:
	if not Underhaven.exists() or not runs or below or gilt != null and gilt.is_on():
		return "no"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) or (body as Node3D).global_position.distance_to(Sandhallow.seal(world_seed)) > 8.0:
		return "too_far"
	go_down()
	_tell_all()
	return ""


## The stone is gone.
func go_down() -> void:
	if below:
		return
	below = true
	_lay()
	went_down.emit()
	told.emit("down")
	changed.emit()


## Lays what is in the door of Underhaven now over the loaded land.
func _lay() -> void:
	building.forget_columns()
	if forget.is_valid():
		forget.call()
	for c: Array in DeepWays.opening(world_seed):
		building.repaint(c[0], c[1])


func begin() -> void:
	if runs or rising >= 0.0:
		return
	_rise(RISE)
	_tell_all()


func _tell_all() -> void:
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, &"spring_now", [runs, rising, below])
	changed.emit()


# --- Every peer ---------------------------------------------------------------------------------------

func _rise(seconds: float) -> void:
	rising = seconds
	_work_out()
	rising_now.emit()
	told.emit("rising")


## The water comes.
func open() -> void:
	rising = -1.0
	if runs:
		return
	_work_out()
	runs = true
	building.forget_columns()
	if forget.is_valid():
		forget.call()
	opened.emit()
	changed.emit()
	told.emit("runs")


func _work_out() -> void:
	if _task < 0 and _made.is_empty():
		_task = WorkerThreadPool.add_task(func() -> void: _made = Sandhallow.changes(world_seed), false, "spring")


func _process(delta: float) -> void:
	if building == null or not Sandhallow.exists():
		return
	if below and gilt != null and gilt.is_on() != DeepWays.covered:
		DeepWays.covered = gilt.is_on()
		_lay()
	if rising >= 0.0:
		rising -= delta
		if rising <= 0.0:
			if is_host:
				open()
				_tell_all()
			else:
				rising = -1.0  # (the host says when it is there)
	if not runs and gilt != null and gilt.beaten:  # (it takes some seconds: so that the land is ready to answer)
		_work_out()
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _task < 0 and runs and not _made.is_empty():
		_paint = [[_made, 0, 0.0, false], [_made, 0, -AGAIN_AFTER - Sandhallow.LAND / SPREADS, true]]
		_made = []
	paint(delta)


## Lays some more of it over the loaded land.
func paint(delta: float) -> void:
	for job: Array in _paint.duplicate():
		var waited: bool = job[2] < 0.0
		job[2] += delta
		if job[2] < 0.0:
			continue
		if waited:
			building.forget_columns()
			if forget.is_valid():
				forget.call()
		var cells: Array = job[0]
		var far := INF if job[3] else float(job[2]) * SPREADS
		var from := Vector3(Sandhallow.middle(world_seed).x, Sandhallow.STREET, Sandhallow.middle(world_seed).y)
		var k: int = job[1]
		var to := mini(k + PER_FRAME, cells.size())
		while k < to and Vector3(cells[k][0]).distance_to(from) <= far:
			building.repaint(cells[k][0], cells[k][1])
			k += 1
		job[1] = k
		if k >= cells.size():
			_paint.erase(job)


## What a right click on the lid would do now: "open" or "".
func use_now() -> String:
	return "open" if gilt != null and gilt.beaten and not gilt.is_on() and not runs and rising < 0.0 else ""


## For the card of what is to do here.
func goals_at(at: Vector3) -> Dictionary:
	if use_now() == "" or not Sandhallow.exists() or not Sandhallow.near(world_seed, at):
		return {}
	return {"title": Strings.t("spring.goal.title"), "lines": [{"text": Strings.t("spring.goal.open"), "done": false}]}


## For Homecoming.places: where people come back to once the water runs.
func places() -> Dictionary:
	if not runs or not Sandhallow.exists():
		return {}
	var m := Sandhallow.middle(world_seed)
	return {"sandhallow/spring": {"kind": "sandhallow_spring", "at": Vector3i(m.x, Sandhallow.STREET + 1, m.y), "along_x": true, "mended": true, "changes": 0}}


func receive(p_runs: Variant, p_rising: Variant, p_below: Variant = false) -> void:
	if not p_runs is bool or not p_below is bool or not p_rising is float or not is_finite(p_rising):
		return
	if p_runs:
		open()
		if p_below and Underhaven.exists():
			go_down()
	elif p_rising > 0.0 and rising < 0.0 and not runs:
		_rise(minf(p_rising, RISE))


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# --- Messages -----------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_spring() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"spring_now", [runs, rising, below])


@rpc("any_peer", "call_remote", "reliable")
func req_spring_use() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_use(sender)


@rpc("any_peer", "call_remote", "reliable")
func req_spring_knock() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_knock(sender)


@rpc("authority", "call_remote", "reliable")
func spring_now(p_runs: Variant, p_rising: Variant, p_below: Variant) -> void:
	receive(p_runs, p_rising, p_below)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
