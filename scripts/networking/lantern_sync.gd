class_name LanternSync
extends Node
## S7-10: the Lantern Walk. In the Christmas season a light stands on every village's square. After dark somebody can
## carry it to the next village, on foot: running, falling and gloomwisps dim it, a lamp or a friend's lantern brings it
## back. When it goes out (or its carrier is gone) it burns in the village it came from again: nothing is ever lost.
## When three villages share one light, a star stands over the first meadow until the season ends, and there is a star
## lantern for everybody who comes to one of their lights. The HOST decides everything.
##
## S8-5: when the last village is joined, its people come out and sing by the light (VillageChoir), and again whenever
## somebody presses E at a light that is shared.
##
##   C -> H   req_lantern()              how does it stand?
##   C -> H   req_lantern_use(id)        E at the light of village `id`: carry it, or take one's keepsake
##   C -> H   req_lantern_hand()         E at whoever carries it: take it over
##   H -> C   lantern_state(state)       as state()
##   H -> C   lantern_told(what, params) a message (TOLD)

signal told(text: String)
## Every peer: something about it changed.
signal changed
## HOST. `peer` was given the keepsake (it is in `accessories` already).
signal keepsake_given(peer: int)

const REACH := 6.0
const HAND := 4.0
const TICK := 0.5
## This near the middle of a village's square it has arrived.
const ARRIVED := 14.0
## A friend this near helps it.
const FRIEND := 6.0
const LOW := 0.35
## S8-5: a player is told of the walk this many seconds after they came in (once a season), and what to do at a light when
## they come this near to one (once each time they play, for each thing there is to do).
const TELL_AFTER := 40.0
const HINT_NEAR := 16.0
const TOLD := {"take": "lantern.take", "take_far": "lantern.take_far", "day": "lantern.day", "busy": "lantern.busy", "low": "lantern.low", "out": "lantern.out",
	"gone": "lantern.gone", "hand": "lantern.hand", "arrive": "lantern.arrive", "again": "lantern.again", "done": "lantern.done", "gift": "lantern.gift", "had": "lantern.had"}

var building: BuildingController
var is_host := true
var local_peer := 1
## Every peer. The villages awake here (VillageSync.awake: id -> {origin, ...}).
var awake: Callable
## HOST. Callable() -> int: the year of the season it is, 0 while it is not Christmas.
var season: Callable
## Every peer. Callable() -> {peer: Node3D}.
var bodies: Callable
## Every peer. Callable() -> float: the hour.
var hour: Callable
## Every peer. Callable(peer) -> String: what they are called.
var name_for: Callable
## HOST. Callable(peer) -> String: their player ID.
var id_for: Callable
## HOST. Callable(position) -> int: gloomwisps near it. Optional.
var wisps_near: Callable
## HOST. Callable(position) -> bool: is it in the light of a lamp? Optional.
var by_lamp: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already? Optional.
var allow: Callable
var accessories: AccessoryStore
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable

## HOST. The season it belongs to; 0: none.
var year := 0
## HOST. Player IDs that have had their keepsake this season.
var given: Array[String] = []
## Every peer.
var on := false
var joined: Array[String] = []
## Who carries a light (0: nobody), from which village, how much of it is left, and where the next village is (or null).
var carrier := 0
var from := ""
var light := 1.0
var goal: Variant = null

## Which village's people are singing ("": none), and since when (ticks, ms; the walk to the square is part of it).
var song := ""
var song_from := 0

var _from_at := Vector2.ZERO
var _was: Variant = null
var _here_for := 0.0
var _hinted: Dictionary = {}
var _low_told := false
var _again_told := ""
var _since := 0.0
var _job := -1
var _job_out: Dictionary = {}
var _job_for := ""


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	is_host = host_mode == 1
	if is_host:
		load_saved(saved)
		changed.emit()
	else:
		_send(1, &"req_lantern", [])


func _exit_tree() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


func is_done() -> bool:
	return on and joined.size() >= LanternWalk.villages()


## Where the light of village `id` stands, if that village is awake here (else null).
func stands_at(id: String) -> Variant:
	var all := _awake()
	return Vector3(all[id].origin) + LanternWalk.STANDS if all.has(id) else null


## Seconds since the people of village `song` were called together, -1 if nobody sings.
func song_seconds() -> float:
	return (Time.get_ticks_msec() - song_from) / 1000.0 if song != "" else -1.0


## HOST. The people of village `id` come together and sing, unless some are singing.
func sing(id: String) -> bool:
	if song != "" or not _awake().has(id):
		return false
	song = id
	song_from = Time.get_ticks_msec()
	_tell_all()
	return true


func _process(delta: float) -> void:
	if song != "" and song_seconds() > LanternWalk.song_length():
		song = ""
		changed.emit()
	_hint(delta)
	if building == null or not is_host:
		return
	if _job >= 0 and WorkerThreadPool.is_task_completed(_job):
		take_way()
	_since += delta
	if _since >= TICK:
		tick(_since)
		_since = 0.0


## Tells this player what there is to do, for nobody finds it by themselves.
func _hint(delta: float) -> void:
	var body := _body(local_peer)
	if not on or body == null or carrier == local_peer:
		return
	_here_for += delta
	if _here_for < TELL_AFTER * 0.25:
		return
	for id: String in _awake():
		if id == from or (stands_at(id) as Vector3).distance_to(body.global_position) > HINT_NEAR:
			continue
		var what := "near_day" if hour.is_valid() and not LanternWalk.is_dark(hour.call()) else "near"
		if is_done():
			what = "near_done"
			if not joined.has(id):
				continue
		elif carrier != 0:
			continue
		if not _hinted.has(what):
			_hinted[what] = true
			told.emit(Strings.t("lantern.%s" % what))
			return
	if _here_for >= TELL_AFTER and not _hinted.has("about"):
		_hinted["about"] = true
		var this_year := float(Christmas.year_of(Time.get_date_dict_from_system()))
		if not is_done() and GameSettings.get_float(GameSettings.LANTERN_TOLD) != this_year:
			GameSettings.set_value(GameSettings.LANTERN_TOLD, this_year)
			told.emit(Strings.t("lantern.about"))


## HOST. The calendar, and how the light that is being carried fares.
func tick(seconds: float) -> void:
	var now: int = season.call() if season.is_valid() else 0
	if now != year:
		year = now
		joined.clear()
		given.clear()
		_put_down()
		song = ""
		on = year != 0
		_tell_all()
	if carrier == 0:
		return
	var body := _body(carrier)
	if body == null:
		_home("gone")
		return
	var at := body.global_position
	var way: Vector3 = at - (_was as Vector3) if _was is Vector3 else Vector3.ZERO
	_was = at
	if way.length() > LanternWalk.LEAP:
		_home("gone")
		return
	light = LanternWalk.burn(light, way, seconds, wisps_near.call(at) if wisps_near.is_valid() else 0, _kept(at))
	if light <= 0.0:
		_home("out")
		return
	if light < LOW and not _low_told:
		_say(carrier, "low", {})
	_low_told = light < LOW or (_low_told and light < LOW + 0.2)
	var all := _awake()
	for id: String in all:
		var o := Vector3(all[id].origin)
		if id != from and Vector2(at.x - o.x, at.z - o.z).length() <= ARRIVED and absf(at.y - o.y) < 12.0:
			_arrive(id)
			return
	_tell_all()


func _kept(at: Vector3) -> bool:
	if by_lamp.is_valid() and by_lamp.call(at):
		return true
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		var inv: Inventory = building.inventories.get(peer)
		if peer != carrier and inv != null and (all[peer] as Node3D).global_position.distance_to(at) <= FRIEND \
				and (LanternWalk.data().get("friend_lights", []) as Array).any(func(item: Variant) -> bool: return item is String and inv.count(item) > 0):
			return true
	return false


func _arrive(id: String) -> void:
	var who := carrier
	if not LanternWalk.joins(joined, from, id):
		if _again_told != id:
			_again_told = id
			_say(who, "again", {})
		_tell_all()
		return
	for one: String in [from, id]:
		if not joined.has(one):
			joined.append(one)
	_put_down()
	_tell_all()
	if is_done():
		_say_all("done", {"name": _name(who)})
		sing(id)
	else:
		_say_all("arrive", {"name": _name(who), "left": LanternWalk.villages() - joined.size()})


## HOST. The light is back in the village it came from.
func _home(why: String) -> void:
	var who := carrier
	_put_down()
	_tell_all()
	_say(who, why, {})


func _put_down() -> void:
	carrier = 0
	from = ""
	light = 1.0
	goal = null
	_was = null
	_low_told = false
	_again_told = ""


# --- Asking -----------------------------------------------------------------------------------------

func request_use(id: String) -> void:
	if is_host:
		handle_use(local_peer, id)
	else:
		_send(1, &"req_lantern_use", [id])


## HOST. Returns what came of it (a key of TOLD), or why not.
func handle_use(peer: int, id: Variant) -> String:
	var body := _body(peer)
	if not on or not id is String or body == null:
		return "malformed"
	var at: Variant = stands_at(id)
	if not at is Vector3 or body.global_position.distance_to(at) > REACH:
		return "too_far"
	if is_done():
		if not joined.has(id):
			return "not_joined"
		sing(id)
		return _give(peer)
	if carrier != 0:
		_say(peer, "busy", {"name": _name(carrier)})
		return "busy"
	if hour.is_valid() and not LanternWalk.is_dark(hour.call()):
		_say(peer, "day", {})
		return "day"
	carrier = peer
	from = id
	light = 1.0
	_was = body.global_position
	_low_told = false
	var o: Vector3i = _awake()[id].origin
	_from_at = Vector2(o.x, o.z)
	_tell_all()
	_say(peer, "take", {})
	_look()
	return "take"


## HOST. Looks for the next village on a worker thread: far land takes a while the first time.
func _look() -> void:
	if _job >= 0:
		return  # (take_way() looks again if it was for another village)
	var world_seed := building.edit_log.world_seed
	var at := _from_at
	var out := {}
	_job_out = out
	_job_for = from
	_job = WorkerThreadPool.add_task(func() -> void: out["places"] = Villages.near(world_seed, at, LanternWalk.LOOK), false, "lantern walk")


## HOST. The villages about are known: tells the carrier the way.
func take_way() -> void:
	if _job < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	if carrier == 0:
		return
	if _job_for != from:
		_look()
		return
	var next := LanternWalk.next_of(_job_out.get("places", []), joined, from, _from_at)
	if next.is_empty():
		return
	goal = Vector3(next.center.x, float(next.floor), next.center.y)
	_tell_all()
	var body := _body(carrier)
	if body != null:
		_say(carrier, "take_far", {"way": Sleigh.way(body.global_position, goal), "far": roundi(body.global_position.distance_to(goal) / 10.0) * 10})


func _give(peer: int) -> String:
	var id: String = id_for.call(peer) if id_for.is_valid() else ""
	if id == "" or given.has(id):
		_say(peer, "had", {})
		return "had"
	given.append(id)
	if accessories != null and accessories.give(id, str(LanternWalk.data().get("keepsake", ""))):
		keepsake_given.emit(peer)
		_say(peer, "gift", {})
		return "gift"
	_say(peer, "had", {})
	return "had"


func request_hand() -> void:
	if is_host:
		handle_hand(local_peer)
	else:
		_send(1, &"req_lantern_hand", [])


## HOST. `peer` takes the light over from whoever carries it. Returns "" or why not.
func handle_hand(peer: int) -> String:
	var body := _body(peer)
	var other := _body(carrier)
	if carrier == 0 or carrier == peer or body == null or other == null or body.global_position.distance_to(other.global_position) > REACH:
		return "too_far"
	var before := carrier
	carrier = peer
	_was = body.global_position
	_tell_all()
	for one: int in [before, peer]:
		_say(one, "hand", {"name": _name(peer)})
	return ""


# --- What the player looks at -----------------------------------------------------------------------

## What the camera points at within reach: {type "lantern", key, id, state} or {type "lantern_hand", name}, or {}.
func spot_in_view(eye: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	if not on:
		return {}
	if carrier != 0 and carrier != local_peer:
		var body := _body(carrier)
		if body != null and _looks_at(eye, forward, body.global_position + Vector3(0, 1.0, 0), 0.7, blocked):
			return {"type": "lantern_hand", "key": "lantern_hand", "name": _name(carrier)}
	for id: String in _awake():
		if id == from or not _looks_at(eye, forward, (stands_at(id) as Vector3) + Vector3(0, 0.3, 0), 0.45, blocked):
			continue
		var what := "day" if hour.is_valid() and not LanternWalk.is_dark(hour.call()) else "take"
		if is_done():
			if not joined.has(id):
				continue
			what = "gift"
		elif carrier != 0:
			what = "busy"
		return {"type": "lantern", "key": "lantern_" + id, "id": id, "state": what, "shared": joined.has(id)}
	return {}


static func _looks_at(eye: Vector3, forward: Vector3, at: Vector3, near: float, blocked: Callable) -> bool:
	var to := at - eye
	var along := to.dot(forward)
	return along > 0.0 and along < HAND and (to - forward * along).length() < near and not (blocked.is_valid() and blocked.call(eye, at))


# --- Saving and telling -----------------------------------------------------------------------------

func state() -> Dictionary:
	return {"on": on, "joined": joined.duplicate(), "carrier": carrier, "from": from, "light": light, "goal": goal, "song": [song, song_seconds()]}


## (A light on its way is not saved: it burns in its village again.)
func to_save() -> Dictionary:
	return {"year": year, "joined": joined.duplicate(), "given": given.duplicate()} if on else {}


func load_saved(d: Variant) -> void:
	_put_down()
	year = 0
	joined.clear()
	given.clear()
	if d is Dictionary:
		year = JsonUtil.int_or(d.get("year"), 0)
		joined = _ids(d.get("joined"))
		given = _ids(d.get("given"))
	on = year != 0


static func _ids(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for id: Variant in v:
			if id is String and not out.has(id) and out.size() < ChristmasSync.MAX_PEOPLE:
				out.append(id)
	return out


func receive_state(s: Variant) -> void:
	_put_down()
	on = false
	joined.clear()
	if not s is Dictionary:
		song = ""
	if s is Dictionary:
		on = s.get("on") is bool and s.on
		joined = _ids(s.get("joined"))
		carrier = JsonUtil.int_or(s.get("carrier"), 0)
		from = s.from if s.get("from") is String else ""
		light = clampf(s.light, 0.0, 1.0) if s.get("light") is float and is_finite(s.light) else 1.0
		_take_song(s.get("song"))
		goal = s.goal if s.get("goal") is Vector3 and (s.goal as Vector3).is_finite() else null
	changed.emit()


func _take_song(v: Variant) -> void:
	if not v is Array or (v as Array).size() != 2 or not v[0] is String or not v[1] is float or not is_finite(v[1]) or v[1] < 0.0 or v[1] > LanternWalk.song_length():
		song = ""
		return
	# (A message takes a moment: the same song is not begun anew.)
	if song != v[0] or absf(song_seconds() - v[1]) > 2.0:
		song = v[0]
		song_from = Time.get_ticks_msec() - int(v[1] * 1000.0)


func _tell_all() -> void:
	changed.emit()
	for peer: int in building.inventories:
		if peer != BuildingController.LOCAL_PLAYER_ID:
			_send(peer, &"lantern_state", [state()])


func _say_all(what: String, params: Dictionary) -> void:
	for peer: int in building.inventories:
		_say(peer, what, params)


func _say(peer: int, what: String, params: Dictionary) -> void:
	if peer == BuildingController.LOCAL_PLAYER_ID and not transport.is_valid():
		show_told(what, params)
	else:
		_send(peer, &"lantern_told", [what, params])


func show_told(what: Variant, params: Variant) -> void:
	if not what is String or not TOLD.has(what) or not params is Dictionary:
		return
	var p := {}
	for k: Variant in params:
		if k is String and (params[k] is String or params[k] is int):
			p[k] = params[k]
	told.emit(Strings.t(TOLD[what], p))


func _awake() -> Dictionary:
	return awake.call() if awake.is_valid() else {}


func _body(peer: int) -> Node3D:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	return all.get(peer)


func _name(peer: int) -> String:
	var called: String = str(name_for.call(peer)) if name_for.is_valid() else ""
	return called if called != "" else Strings.t("village.friend")


@rpc("any_peer", "call_remote", "reliable")
func req_lantern() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"lantern_state", [state()])


@rpc("any_peer", "call_remote", "reliable")
func req_lantern_use(id: Variant) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_host and building != null and (not allow.is_valid() or allow.call(peer)):
		handle_use(peer, id)


@rpc("any_peer", "call_remote", "reliable")
func req_lantern_hand() -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_host and building != null and (not allow.is_valid() or allow.call(peer)):
		handle_hand(peer)


@rpc("authority", "call_remote", "reliable")
func lantern_state(s: Variant) -> void:
	receive_state(s)


@rpc("authority", "call_remote", "reliable")
func lantern_told(what: Variant, params: Variant) -> void:
	show_told(what, params)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
