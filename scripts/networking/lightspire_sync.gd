class_name LightspireSync
extends Node
## S22-1: waking the spires of Lightspire (docs/LIGHTSPIRE.md). A right click on a dark heartstone gives it COST light shards; it gathers
## light for WAKE_SECONDS, and then its spire burns for good and its district with it. The HOST decides and keeps which burn (saved as
## "lightspire"); every peer then works out for itself what that changes and lays it over the land it has loaded, spreading outwards from
## the heart. What players have built or dug stays.
##
##   C -> H   req_lightspire()             a guest who is ready asks which burn (they know from `welcome`, but one may have woken since)
##   C -> H   req_kindle(i)                give the heartstone of spire i its shards
##   H -> C   lightspire_now(words, i, s)  which burn (Lightspire.words), and which is gathering light (-1: none) and for how much longer (-1.0: it is fought for, S22-2)
##   H -> C   lightspire_told(what)        "ui.lightspire.<what>" for this player alone
##
## Debug: /lightspire takes you there; /lightspire wake wakes the spire of the district you are in (host).

## Every peer. Spire `i` has begun to gather light; and it burns.
signal gathering(i: int)
signal woke(i: int)
## This peer: something to say to the player here (a part of a string key).
signal told(what: String)
## Every peer: the land at `cell` is drawn as `id` now.
signal repainted(cell: Vector3i, id: int)

const COST := 8
const SHARD := "light_shard"
const WAKE_SECONDS := 6.0
const REACH := 6.5
## Cells laid over the land in one frame.
const PER_FRAME := 260
## The land made while a spire woke may still be the old one: it is gone over again after this long.
const AGAIN_AFTER := 9.0
## Somebody dazed this near the shore wakes in the nearest camp.
const NEAR_SHORE := 6.0

var building: BuildingController
var world_seed := 0
var is_host := true
var local_peer := 1
## HOST. Callable(peer) -> Node3D: that player's body, or null.
var player_for: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already? Optional.
var allow: Callable
## Every peer. Callable(): land made from now on is made anew (SeedVoxelGenerator.forget). Optional.
var forget: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable
## Every peer. The spire that is gathering light (-1: none) and for how much longer.
var waking := -1
var left := 0.0
## S22-2. HOST: Callable(i) -> bool: is spire `i` fought for first (CombatSync)? Then it waits until release() or fall_asleep(). Optional.
var hold: Callable
## Every peer: the spire that is waking waits.
var held := false
var _giver := 0
var _owed: Dictionary = {}  # HOST. peer -> shards that are theirs and had no room yet

var _task := -1
var _task_for := -1  # the spire whose changes are being worked out, or lie ready in _made
var _made: Array = []
var _paint: Array = []  # [[cells, next, wait], ...]


## True in a world that has the island.
static func exists() -> bool:
	return TerrainGenerator.version >= 14


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	if is_host:
		var before := building.keep_block
		building.keep_block = func(cell: Vector3i) -> String:
			var why: String = str(before.call(cell)) if before.is_valid() else ""
			return why if why != "" else why_kept(cell)
	else:
		_send(1, &"req_lightspire", [])


## Why the block at `cell` cannot be moved: dark crystal and the heartstones.
func why_kept(cell: Vector3i) -> String:
	if not exists() or Lightspire.shore(world_seed, cell.x, cell.z) > 0.0:
		return ""
	var id := building.block_at(cell)
	return "heartstone" if id in [TerrainGenerator.HEARTSTONE, TerrainGenerator.HEARTSTONE_LIT] else "dark_crystal" if id == TerrainGenerator.DARK_CRYSTAL else ""


## The spire whose heartstone is at `cell`, or -1.
func spire_at(cell: Vector3i) -> int:
	if exists():
		for s: Dictionary in Lightspire.sites(world_seed):
			if s.heart == cell:
				return s.i
	return -1


# --- Host -------------------------------------------------------------------------------------------

func request_kindle(cell: Vector3i) -> void:
	var i := spire_at(cell)
	if i < 0:
		return
	if is_host:
		handle_kindle(local_peer, i)
	else:
		_send(1, &"req_kindle", [i])


## HOST. Returns "" or why not.
func handle_kindle(peer: int, i: Variant) -> String:
	if not i is int or i < 0 or i > Lightspire.GREAT or not exists():
		return "malformed"
	var s: Dictionary = Lightspire.sites(world_seed)[i]
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	var why := ""
	if not body is Node3D or not is_instance_valid(body) or ((body as Node3D).global_position + Vector3(0, 1.6, 0)).distance_to(Vector3(s.heart) + Vector3.ONE * 0.5) > REACH:
		why = "too_far"
	elif Lightspire.lit.has(i):
		why = "burns"
	elif i == Lightspire.GREAT and rim_lit() < Lightspire.RIM:
		why = "great"
	elif waking >= 0:
		why = "waking"
	else:
		var inv: Inventory = building.inventories.get(peer)
		if inv == null or inv.count(SHARD) < COST:
			why = "shards"
		else:
			inv.remove(SHARD, COST)
	if why != "":
		_tell(peer, why)
		return why
	_giver = peer
	begin(i)
	return ""


## HOST. Spire `i` gathers light.
func begin(i: int) -> void:
	waking = i
	left = WAKE_SECONDS
	held = hold.is_valid() and bool(hold.call(i))
	_tell_state()
	_work_out(i)
	if not held:
		gathering.emit(i)


## HOST. The fight for it is won: it gathers its light.
func release() -> void:
	if waking >= 0 and held:
		held = false
		left = WAKE_SECONDS
		_tell_state()
		gathering.emit(waking)


## HOST. Nobody has stood by it: it falls asleep again, and whoever gave the shards has them back.
func fall_asleep() -> void:
	if waking < 0:
		return
	waking = -1
	held = false
	_owed[_giver] = int(_owed.get(_giver, 0)) + COST
	_give_back()
	_tell_state()
	for peer: int in building.inventories:
		_tell(peer, "asleep")


## HOST. Shards that are owed, as far as there is room.
func _give_back() -> void:
	for peer: int in _owed.keys():
		var inv: Inventory = building.inventories.get(peer)
		if inv != null:
			_owed[peer] = inv.add(SHARD, _owed[peer])
			if _owed[peer] <= 0:
				_owed.erase(peer)


## HOST. Where `peer` wakes if they lie dazed on the island: the nearest camp; or null.
func camp_for(peer: int) -> Variant:
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	if not exists() or not body is Node3D or not is_instance_valid(body):
		return null
	var at := (body as Node3D).global_position
	if Lightspire.shore(world_seed, floori(at.x), floori(at.z)) > NEAR_SHORE:
		return null
	var best: Variant = null
	for i: int in Lightspire.lit:
		if i == Lightspire.GREAT:
			continue
		var spot := Lightspire.camp_spot(world_seed, i)
		if best == null or at.distance_to(spot) < at.distance_to(best):
			best = spot
	return best


func _tell(peer: int, what: String) -> void:
	if peer == local_peer:
		told.emit(what)
	else:
		_send(peer, &"lightspire_told", [what])


func _tell_state() -> void:
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, &"lightspire_now", [Lightspire.words(), waking, -1.0 if held else left])


## HOST. {"lit": ["l0", ...]}, saved as "lightspire".
func to_save() -> Dictionary:
	return {"lit": Lightspire.words()}


# --- Every peer -------------------------------------------------------------------------------------

## How many of the spires round the great one burn.
static func rim_lit() -> int:
	var n := 0
	for k in Lightspire.RIM:
		n += 1 if Lightspire.lit.has(k) else 0
	return n


## What the goal card says at `at`.
func goals_at(at: Vector3) -> Dictionary:
	if not exists() or Lightspire.shore(world_seed, floori(at.x), floori(at.z)) > 0.0:
		return {}
	var i := Lightspire.district(world_seed, floori(at.x), floori(at.z))
	if Lightspire.lit.has(i):
		return {}
	if i == Lightspire.GREAT:
		var lines: Array = [{"text": Strings.t("lightspire.goal.rim", {"n": rim_lit()}), "done": rim_lit() == Lightspire.RIM}]
		if rim_lit() == Lightspire.RIM:
			lines.append({"text": Strings.t("lightspire.goal.shards", {"n": COST}), "done": false})
			lines.append({"text": Strings.t("lightspire.goal.nightglass"), "done": false})
		return {"title": Strings.t("lightspire.goal.great"), "lines": lines}
	return {"title": Strings.t("lightspire.goal.title"), "lines": [
		{"text": Strings.t("lightspire.goal.shards", {"n": COST}), "done": false},
		{"text": Strings.t("lightspire.goal.heart"), "done": false}]}


## Spire `i` burns from now on.
func wake(i: int) -> void:
	if Lightspire.lit.has(i):
		return
	Lightspire.light(Lightspire.words() + ["l%d" % i])
	_forget()
	_work_out(i)
	woke.emit(i)


## Begins to work out what spire `i` changes: while it gathers light, so that the land is ready to answer.
func _work_out(i: int) -> void:
	if _task_for == i:
		return
	_take_made(true)
	_task_for = i
	_task = WorkerThreadPool.add_task(func() -> void: _made = Lightspire.changes(world_seed, i), false, "lightspire")


## What has been worked out goes over the land, if its spire burns. `now`: waits for it.
func _take_made(now: bool = false) -> void:
	if _task >= 0:
		if not now and not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _task_for >= 0 and (now or Lightspire.lit.has(_task_for)):
		if Lightspire.lit.has(_task_for):
			_paint.append([_made, 0, 0.0])
			_paint.append([_made, 0, AGAIN_AFTER])
		_task_for = -1
		_made = []


func _forget() -> void:
	building.forget_columns()
	if forget.is_valid():
		forget.call()


func _process(delta: float) -> void:
	if building == null:
		return
	if not _owed.is_empty():
		_give_back()
	if waking >= 0 and not held:
		left -= delta
		if left <= 0.0:
			var i := waking
			if is_host:
				waking = -1
				wake(i)
				_tell_state()
			elif left < -10.0:
				waking = -1  # (the host has gone quiet)
	_take_made()
	paint(delta)


## Lays some more of what has changed over the loaded land.
func paint(delta: float) -> void:
	for job: Array in _paint.duplicate():
		if job[2] > 0.0:
			job[2] -= delta
			if job[2] <= 0.0:
				_forget()
			continue
		var cells: Array = job[0]
		var to := mini(int(job[1]) + PER_FRAME, cells.size())
		for k in range(job[1], to):
			if building.repaint(cells[k][0], cells[k][1]):
				repainted.emit(cells[k][0], cells[k][1])
		job[1] = to
		if to >= cells.size():
			_paint.erase(job)


func receive_state(words: Variant, i: Variant, seconds: Variant) -> void:
	if not words is Array or not i is int or not (seconds is float and is_finite(seconds)):
		return
	var before := waking
	var was_held := held
	waking = i if i >= 0 and i < Lightspire.GREAT + 1 else -1
	held = waking >= 0 and seconds < 0.0
	left = clampf(seconds, 0.0, WAKE_SECONDS) if not held else WAKE_SECONDS
	if waking >= 0 and (waking != before or was_held and not held):
		_work_out(waking)
		if not held:
			gathering.emit(waking)
	for w: Variant in words:
		if w is String and (w as String).length() == 2 and (w as String).substr(1).is_valid_int():
			var k := (w as String).substr(1).to_int()
			if k >= 0 and k <= Lightspire.GREAT:
				wake(k)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# --- Messages ---------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_lightspire() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"lightspire_now", [Lightspire.words(), waking, -1.0 if held else left])


@rpc("any_peer", "call_remote", "reliable")
func req_kindle(i: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_kindle(sender, i)


@rpc("authority", "call_remote", "reliable")
func lightspire_now(words: Variant, i: Variant, seconds: Variant) -> void:
	receive_state(words, i, seconds)


@rpc("authority", "call_remote", "reliable")
func lightspire_told(what: Variant) -> void:
	if what is String and Strings.has("ui.lightspire.%s" % what):
		told.emit(what)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
