class_name DuneSync
extends Node
## S27-2: what there is to do in Sandhallow (SandTrials). The HOST decides: how the stone watchers stand, how high the sand in the filling hall is and which
## bars have been pulled, how far the skiff has come and how near the storm is behind it, and whether the lid of the spring has its keys. Saved as "sand".
## Every peer lifts its own player with the sand, and lets the spouts sweep them along. The creatures are CombatSync's (SandFoes), the skiffs SkiffSync's.
##
##   C -> H   req_dunes()             a guest who is ready asks how things stand
##   C -> H   req_dune_use(what)      a right click (SandTrials.thing)
##   H -> C   dunes_now(state)        {"won": [...], "faces": [six steps], "parts": [found], "mended": bool, "ready": bool}
##   H -> C   dunes_live(d)           [how high the sand is, how fast it goes, bars, gate that comes next (-1: no run), how far the storm has come]; near, six a second
##   H -> C   dune_note(what, n)      NOTES
##   H -> C   dune_told(what)         "ui.dune.<what>" for this player alone
##
## Debug: /sand win gives you the key of the place you are at, /sand keys all three (host).

signal won_trial(i: int)
signal changed
signal told(what: String)
signal noted(what: String, n: int)

const REACH := 4.4
## A guest's own sand runs this much ahead of the host's at most (blocks): a bar pulled the moment it can be is not refused.
const SLACK := 0.5
const SHARE := 90.0
const EVERY := 0.16
const THANKS := {"light_shard": 6, "sun_tile": 8, "iron_ingot": 2}
const THANKS_LID := {"light_shard": 16, "skystone": 4, "sun_lamp": 2}
const NOTES: Array[String] = ["turn", "met", "pour", "bar", "late", "part", "mended", "start", "gate", "caught", "fell", "ready"]
## Nobody in the hall for so long: the sand runs out.
const EMPTY := 4.0
## A skiff that hangs in a canyon this long is pulled out, at the start.
const STUCK := 0.9

var building: BuildingController
var combat: CombatSync
var skiffs: SkiffSync
var world_seed := 0
var is_host := true
var local_peer := 1
var bodies: Callable
var allow: Callable
var transport: Callable
var me: Callable
## Callable() -> float: the clock of the storms, the same for everybody (SandSync.now).
var seconds: Callable
var level: Callable

var won: Dictionary = {}    # trial -> true
var faces: Array[int] = [0, 0, 0, 0, 0, 0]
var parts: Dictionary = {}  # part -> true
var mended := false
var ready_now := false      # the lid has all its keys
# How things are going, on every peer near them.
var sand := 0.0             # how high the sand in the hall is
var flow := 0.0             # and how fast it goes (blocks a second)
var bars := 0
var next_gate := -1
var storm := 0.0            # how far along the run the storm is

var _since := 0.0
var _hold := 0.0            # HOST. a bar holds the sand back this much longer
var _empty := 0.0
var _runs := 0              # HOST. the id of the skiff that runs
var _stuck := 0.0
var _swept := 0.0
var _heard := false
var _thanks := Thanks.new()
var _floor: AnimatableBody3D  # the top of the sand in the hall: one stands on it


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	_thanks.building = building
	if not Sandhallow.exists():
		return
	faces = SandTrials.first(world_seed)
	_floor = AnimatableBody3D.new()
	_floor.sync_to_physics = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(Sandhallow.HALL_HALF * 2 - 1, 1.0, Sandhallow.HALL_HALF * 2 - 1)
	shape.shape = box
	shape.position.y = -0.5
	_floor.add_child(shape)
	_floor.position = SandTrials.hall(world_seed) - Vector3(0, 3.0, 0)
	add_child(_floor)
	if not is_host:
		_send(1, &"req_dunes", [])


func now() -> float:
	return float(seconds.call()) if seconds.is_valid() else 0.0


func _level() -> String:
	return str(level.call()) if level.is_valid() else Difficulty.NORMAL


func state() -> Dictionary:
	return {"won": won.keys(), "faces": faces.duplicate(), "parts": parts.keys(), "mended": mended, "ready": ready_now}


func to_save() -> Dictionary:
	return state() if Sandhallow.exists() else {}


func is_free(i: int) -> bool:
	return SandTrials.is_free(world_seed, i, building.block_at)


## HOST. Where no storm covers anything any more: round the watchers that have found each other (SandSync.kept).
func kept() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var all := Sandhallow.watchers(world_seed)
	for i in SandTrials.WATCHERS:
		if won.has(SandTrials.WATCH) or SandTrials.met(world_seed, faces, i):
			out.append(all[i])
	return out


## Whether the creatures of the sand may be at `at`: anywhere up on the dunes but near the camps, the hall, and the run while somebody is on it.
func is_wild(at: Vector3) -> bool:
	if Sandstorm.calm or not Sandhallow.near(world_seed, at, Sandhallow.LAND + 6.0) or at.y < TerrainGenerator.SEA_LEVEL + 1.0 or at.y > Sandhallow.OVER + 26.0:
		return false
	var c := Sandhallow.center(world_seed)
	if Vector2(at.x, at.z).distance_to(c) < Sandhallow.CITY and at.y < Sandhallow.OVER - 2.5:  # (down in the city)
		return false
	for i in Sandhallow.CAMPS:
		if Sandhallow.camp_spot(world_seed, i).distance_to(at) < Sandhallow.CAMP + 9.0:
			return false
	var h := SandTrials.hall(world_seed)
	if maxf(absf(at.x - h.x), absf(at.z - h.z)) < Sandhallow.HALL_HALF + 2.0:
		return false
	return next_gate < 0 or not Sandhallow.on_run(world_seed, Vector2i(Vector2(at.x, at.z).floor()), 4.0)


# --- The player here ----------------------------------------------------------------------------

## How high the sand in the hall is under `at`, or -INF.
func sand_under(at: Vector3) -> float:
	return SandTrials.hall(world_seed).y + sand if sand > 0.02 and SandTrials.in_hall(world_seed, at) else -INF


func _physics_process(delta: float) -> void:
	if building == null or not Sandhallow.exists():
		return
	if not is_host:
		sand = clampf(sand + flow * delta, 0.0, SandTrials.TOP)
	_floor.position.y = SandTrials.hall(world_seed).y + (sand if sand > 0.02 else -3.0)
	_swept = maxf(_swept - delta, 0.0)
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or p.riding or p.sleeping or p.dazed or p.waiting_for_ground or p.updraft_on or p.floating_down:
		return
	var at := p.global_position
	var y := sand_under(at)
	if y == -INF:
		return
	if at.y < y - 0.04:  # (it carries them)
		p.global_position.y = minf(y, at.y + 6.0 * delta) if y - at.y > 0.5 else y
		p.velocity.y = maxf(p.velocity.y, 0.0)
	if flow > 0.0 and at.y < y + 1.5:
		var m := SandTrials.hall(world_seed)
		for s in SandTrials.spouts(now(), bars):
			var off := Vector3(at.x - m.x - s.x, 0, at.z - m.z - s.z)
			if off.length() < SandTrials.SPOUT and _swept <= 0.0:
				_swept = 0.7
				var way := off.normalized() if off.length() > 0.1 else Vector3.RIGHT
				p.push(way * SandTrials.SWEEPS + Vector3(0, 4.0, 0))
				told.emit("swept")


# --- Host ---------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if building == null or not is_host or not Sandhallow.exists():
		return
	_since += delta
	if _since >= EVERY:
		step(_since)
		_thanks.tick()
		_since = 0.0


## HOST. One step of everything.
func step(delta: float) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var people := {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and Sandhallow.near(world_seed, (all[peer] as Node3D).global_position, Sandhallow.REACH + 20.0):
			people[peer] = (all[peer] as Node3D).global_position
	var had := sand > 0.0 or next_gate >= 0
	_fill(delta, people)
	_race(delta)
	if people.is_empty() or not (had or sand > 0.0 or next_gate >= 0):
		return
	var live := [snappedf(sand, 0.01), flow, bars, next_gate, snappedf(storm, 0.1)]
	for peer: int in people:
		if peer != local_peer:
			_send(peer, &"dunes_live", [live])


func _hard() -> float:
	return float({Difficulty.PEACEFUL: 0.65, "gentle": 0.8, "bold": 1.2}.get(_level(), 1.0))


func _fill(delta: float, people: Dictionary) -> void:
	if flow == 0.0 and sand <= 0.0:
		return
	_empty += delta
	for at: Vector3 in people.values():
		if SandTrials.in_hall(world_seed, at) or SandTrials.in_niche(world_seed, at):
			_empty = 0.0
	_hold = maxf(_hold - delta, 0.0)
	if flow >= 0.0:
		if _empty > EMPTY or SandTrials.too_late(bars, sand):
			if _empty <= EMPTY:
				_note("late", bars)
				_say_near(SandTrials.hall(world_seed), "late")
			bars = 0
			flow = -SandTrials.DRAINS
		elif _hold > 0.0:
			flow = 0.001  # (it waits)
		else:
			flow = SandTrials.rises(bars, _hard())
	sand = clampf(sand + flow * delta, 0.0, SandTrials.TOP)
	if flow > 0.0 and sand >= SandTrials.TOP - 0.3:
		flow = -SandTrials.DRAINS * 0.5
		bars = 0
		win(SandTrials.HALL)
	elif flow < 0.0 and sand <= 0.0:
		flow = 0.0
		bars = 0
		_tell_live()


func storm_speed() -> float:
	return float({Difficulty.PEACEFUL: 7.5, "gentle": 8.8, "bold": 11.2}.get(_level(), 10.2))


func _race(delta: float) -> void:
	if skiffs == null or not mended and next_gate < 0 and skiffs.boats.is_empty():
		return
	if next_gate < 0:
		if won.has(SandTrials.RUN) and Sandstorm.calm:
			return
		for b: BoatSync.Boat in skiffs.boats.values():
			if b.seats[0] != 0 and b.motion.speed > 1.0 and _passes(b, 0) and SandTrials.along(world_seed, Sandhallow.RUN_FROM).dot(JeepMotion.forward_of(b.motion.yaw)) > 0.3:
				_runs = b.id
				next_gate = 1
				storm = -SandTrials.BEHIND
				_stuck = 0.0
				_note("start", 0)
				_say_to(b, "run")
				return
		return
	var b: BoatSync.Boat = skiffs.boats.get(_runs)
	if b == null or b.is_empty():
		_end_run()
		return
	storm += storm_speed() * delta
	if _passes(b, next_gate):
		_note("gate", next_gate)
		next_gate += 1
		if next_gate >= SandTrials.gates():
			_end_run()
			win(SandTrials.RUN)
			return
	_stuck = _stuck + delta if SandTrials.fallen(b.motion.pos) and absf(b.motion.speed) < 3.0 else 0.0
	if _stuck > STUCK:
		_back(b, "fell")
	elif SandTrials.along_run(world_seed, b.motion.pos) < storm - 1.5:
		_back(b, "caught")


func _passes(b: BoatSync.Boat, i: int) -> bool:
	var g := SandTrials.gate(world_seed, i)
	return Vector2(b.motion.pos.x - g.x, b.motion.pos.z - g.z).length() < SandTrials.GATE


func _end_run() -> void:
	next_gate = -1
	_runs = 0
	_tell_live()


## HOST. The storm has them, or a canyon: the skiff stands at the start again, and so do they.
func _back(b: BoatSync.Boat, what: String) -> void:
	_note(what, 0)
	_say_to(b, what)
	skiffs.put(b, SandTrials.stand(world_seed), SandTrials.stand_yaw(world_seed))
	_end_run()


func _say_to(b: BoatSync.Boat, what: String) -> void:
	for peer in b.seats:
		if peer != 0:
			_tell(peer, what)


func request_use(what: String) -> void:
	if is_host:
		handle_use(local_peer, what)
	else:
		_send(1, &"req_dune_use", [what])


## HOST. Returns "" or why not.
func handle_use(peer: int, what: Variant) -> String:
	var at: Variant = SandTrials.thing(world_seed, what) if what is String and Sandhallow.exists() and (what as String).length() < 12 else null
	if at == null:
		return "malformed"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) or ((body as Node3D).global_position + Vector3(0, 1, 0)).distance_to(at) > REACH + 1.5:
		return "too_far"
	if not in_use(what):
		return "done"
	var n := (what as String).right(1).to_int()
	if (what as String).begins_with("watcher"):
		if not is_free(n):
			_tell(peer, "buried")
			return "buried"
		faces[n] = (faces[n] + 1) % SandTrials.WAYS
		_note("turn", n)
		if SandTrials.met(world_seed, faces, n):
			_note("met", n)
		_tell_state()
		if range(3).all(func(i: int) -> bool: return SandTrials.met(world_seed, faces, i)):
			win(SandTrials.WATCH)
		return ""
	if what == "sand":
		bars = 0
		_empty = 0.0
		_hold = 0.0
		flow = SandTrials.rises(0, _hard())
		_note("pour", 0)
		_say_near(at, "pour")
		_tell_live()
		return ""
	if (what as String).begins_with("bar"):
		if n != bars or not (SandTrials.can_pull(n, sand) or SandTrials.can_pull(n, sand + SLACK)) or flow < 0.0:
			return "not_now"
		bars += 1
		_hold = SandTrials.HOLDS
		_note("bar", n)
		_tell_live()
		return ""
	if (what as String).begins_with("part"):
		parts[n] = true
		_note("part", n)
		_say_near(at, "part_%d" % n)
		_tell_state()
		return ""
	if what == "wreck":
		if not mended and parts.size() < SandTrials.PARTS:
			_tell(peer, "no_parts")
			return "no_parts"
		var stand := SandTrials.stand(world_seed)
		if mended and skiffs != null and skiffs.boats.values().any(func(b: BoatSync.Boat) -> bool: return b.motion.pos.distance_to(stand) < 40.0):
			_tell(peer, "stands")
			return "stands"
		if skiffs == null or skiffs.bring(stand, SandTrials.stand_yaw(world_seed)) == null:
			_tell(peer, "no_room")
			return "no_room"
		if not mended:
			mended = true
			_note("mended", 0)
			_say_near(at, "mended")
			_tell_state()
		return ""
	if won.size() < SandTrials.COUNT:
		_tell(peer, "no_keys")
		return "no_keys"
	ready_now = true
	_tell_state()
	_note("ready", 0)
	_say_near(at, "ready")
	_thank(at, THANKS_LID)
	return ""


## HOST. The key of trial `i` is won, with thanks for everybody there.
func win(i: int) -> void:
	if not is_host or won.has(i) or i < 0 or i >= SandTrials.COUNT:
		return
	_win(i)
	_tell_state()
	_thank(SandTrials.spot(world_seed, i), THANKS)


func _thank(at: Vector3, things: Dictionary) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(at) < SHARE:
			var g := _thanks.give(peer, things, "")
			if g.ok and g.full:
				_tell(peer, "full")


func _note(what: String, n: int) -> void:
	_tell_all(&"dune_note", [what, n])
	noted.emit(what, n)


func _say_near(at: Vector3, what: String) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(at) < SHARE * 0.5:
			_tell(peer, what)


func _tell(peer: int, what: String) -> void:
	if peer == local_peer:
		told.emit(what)
	else:
		_send(peer, &"dune_told", [what])


func _tell_live() -> void:
	_tell_all(&"dunes_live_now", [[sand, flow, bars, next_gate, storm]])


func _tell_state() -> void:
	_tell_all(&"dunes_now", [state()])
	changed.emit()


func _tell_all(method: StringName, args: Array) -> void:
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, method, args)


# --- Every peer ---------------------------------------------------------------------------------

func _win(i: int, aloud := true) -> void:
	if won.has(i):
		return
	won[i] = true
	if i == SandTrials.WATCH:
		for k in SandTrials.WATCHERS:
			faces[k] = SandTrials.goal(world_seed, k)
	elif i == SandTrials.RUN:
		mended = true
		for k in SandTrials.PARTS:
			parts[k] = true
	if aloud:
		won_trial.emit(i)


## Whether there is anything left to do with `what` (SandTrials.thing).
func in_use(what: String) -> bool:
	var n := what.right(1).to_int()
	if what.begins_with("watcher"):
		return not won.has(SandTrials.WATCH) and not SandTrials.met(world_seed, faces, n)
	if what == "sand":
		return sand <= 0.0 and flow == 0.0 and not won.has(SandTrials.HALL)
	if what.begins_with("bar"):
		return n == bars and flow > 0.0
	if what.begins_with("part"):
		return not parts.has(n)
	if what == "lid":
		return not ready_now
	return what == "wreck"


## What the goal card says at `at`.
func goals_at(at: Vector3) -> Dictionary:
	if not Sandhallow.exists() or ready_now or not Sandhallow.near(world_seed, at) or at.y < TerrainGenerator.SEA_LEVEL - 1.0:
		return {}
	var i := SandTrials.at_trial(world_seed, at)
	if i >= 0 and not won.has(i):
		var lines: Array = [{"text": Strings.t("dune.goal.do_%d" % i), "done": false}]
		match i:
			SandTrials.WATCH:
				var met := range(3).filter(func(k: int) -> bool: return SandTrials.met(world_seed, faces, k)).size()
				lines.append({"text": Strings.t("dune.goal.pairs", {"n": met, "all": 3}), "done": false})
			SandTrials.HALL:
				if flow > 0.0:
					lines = [{"text": Strings.t("dune.goal.bar" if bars < SandTrials.BARS else "dune.goal.top"), "done": false}, {"text": Strings.t("dune.goal.bars", {"n": bars, "all": SandTrials.BARS}), "done": false}]
			SandTrials.RUN:
				if next_gate > 0:
					lines = [{"text": Strings.t("dune.goal.race"), "done": false}, {"text": Strings.t("dune.goal.gates", {"n": next_gate, "all": SandTrials.gates()}), "done": false}]
				elif mended:
					lines = [{"text": Strings.t("dune.goal.start"), "done": false}]
				else:
					for k in SandTrials.PARTS:
						lines.append({"text": Strings.t("dune.goal.part_%d" % k), "done": parts.has(k)})
		return {"title": Strings.t("dune.goal.title_%d" % i), "lines": lines}
	var lines: Array = []
	for k in SandTrials.COUNT:
		lines.append({"text": Strings.t("dune.goal.key_%d" % k), "done": won.has(k)})
	if won.size() == SandTrials.COUNT:
		lines = [{"text": Strings.t("dune.goal.lid"), "done": false}]
	return {"title": Strings.t("dune.goal.title"), "lines": lines}


## How things stand, from the host or from the save. Anything odd in it is left out.
func receive(d: Variant, aloud := true) -> void:
	if not d is Dictionary or not Sandhallow.exists():
		return
	var to: Variant = d.get("faces")
	if to is Array and (to as Array).size() == SandTrials.WATCHERS and (to as Array).all(func(v: Variant) -> bool: return (v is int or v is float and is_finite(v)) and v >= 0 and v < SandTrials.WAYS):
		for i in SandTrials.WATCHERS:
			faces[i] = int(to[i])
	for i: int in StormSync._numbers(d.get("parts"), 0, SandTrials.PARTS):
		parts[i] = true
	mended = mended or d.get("mended") is bool and d.mended and parts.size() == SandTrials.PARTS
	for i: int in StormSync._numbers(d.get("won"), 0, SandTrials.COUNT):
		_win(i, aloud)
	ready_now = d.get("ready") is bool and d.ready and won.size() == SandTrials.COUNT
	changed.emit()


## How things are going, from the host. Anything odd: nothing of it.
func receive_live(d: Variant) -> bool:
	if not d is Array or (d as Array).size() != 5 or not d[2] is int or not d[3] is int:
		return false
	for k: int in [0, 1, 4]:
		if not d[k] is float or not is_finite(d[k]):
			return false
	if int(d[2]) < 0 or int(d[2]) > SandTrials.BARS or int(d[3]) < -1 or int(d[3]) >= SandTrials.gates():
		return false
	var to := clampf(d[0], 0.0, SandTrials.TOP)
	flow = clampf(d[1], -10.0, 10.0)
	sand = to if absf(to - sand) > 0.6 or to == 0.0 else lerpf(sand, to, 0.3)
	bars = d[2]
	next_gate = d[3]
	storm = clampf(d[4], -200.0, 1000.0)
	return true


# --- Messages -----------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_dunes() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"dunes_now", [state()])
		_send(multiplayer.get_remote_sender_id(), &"dunes_live_now", [[sand, flow, bars, next_gate, storm]])


@rpc("any_peer", "call_remote", "reliable")
func req_dune_use(what: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_use(sender, what)


@rpc("authority", "call_remote", "reliable")
func dunes_now(d: Variant) -> void:
	receive(d, _heard)  # (what was won before they came is no news)
	_heard = true


@rpc("authority", "call_remote", "unreliable_ordered")
func dunes_live(d: Variant) -> void:
	receive_live(d)


## The same, when something begins or ends: that one must arrive.
@rpc("authority", "call_remote", "reliable")
func dunes_live_now(d: Variant) -> void:
	receive_live(d)


@rpc("authority", "call_remote", "reliable")
func dune_note(what: Variant, n: Variant) -> void:
	if what is String and what in NOTES and n is int and n >= 0 and n < 8:
		noted.emit(what, n)


@rpc("authority", "call_remote", "reliable")
func dune_told(what: Variant) -> void:
	if what is String and Strings.has("ui.dune.%s" % what):
		told.emit(what)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
