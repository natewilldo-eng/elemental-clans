class_name SleighSync
extends Node
## S7-0: once each Christmas season a broken sleigh comes down in the snow not far from the players. They mend it with
## what they carry, and lead its three reindeer home. Then there is something from it for everybody, and at night it flies.
## The HOST decides everything; it is all gone with the season (what players were given stays theirs).
##
##   C -> H   req_sleigh()                    how does it stand?
##   C -> H   req_sleigh_use()                E at the sleigh: put parts in, ask the way, or take one's present
##   C -> H   req_deer(i)                     E at a reindeer: come along, or wait here
##   H -> C   sleigh_state(state)             {} while there is none; else as state()
##   H -> C   deer_at(i, pos, yaw, speed)     one that is being led (unreliable)
##   H -> C   sleigh_told(what, params)       a message (TOLD)
##
## A reindeer is never lost for good: it waits where it was left, and anybody can lead it on.

signal told(text: String)
## Every peer: something about it changed.
signal changed
## HOST. `peer` was given the keepsake (it is in `accessories` already).
signal keepsake_given(peer: int)

const REACH := 5.5
const FIND_WITHIN := 16.0
const HOME_WITHIN := 8.0
## How far off (blocks) E works.
const HAND := 4.0
const MOVES_PER_SECOND := 10.0
## Seconds in the world before somebody is told that there are bells to hear.
const HINT_AFTER := 25.0
## Seconds until a place for it is looked for again, when there was none about.
const TRY_AGAIN := 20.0
const LOST := 0
const LED := 1
const HOME := 2
const TOLD := {"fell": "sleigh.fell", "hint": "sleigh.hint", "found": "sleigh.found", "parts": "sleigh.parts", "nothing": "sleigh.nothing", "mended": "sleigh.mended",
	"tracks": "sleigh.tracks", "comes": "sleigh.comes", "waits": "sleigh.waits", "home": "sleigh.home", "ready": "sleigh.ready",
	"gift": "sleigh.gift", "gift_again": "sleigh.gift_again", "had": "sleigh.had", "no_space": "christmas.no_space",
	"rest": "sleigh.rest", "full": "sleigh.full", "aboard": "sleigh.aboard", "lifts": "sleigh.lifts", "down": "sleigh.down", "farewell": "sleigh.farewell"}

var building: BuildingController
var is_host := true
## HOST. Callable() -> int: the year of the season it is, 0 while it is not Christmas.
var season: Callable
## HOST. Callable() -> {peer: Node3D}.
var bodies: Callable
## HOST. Callable(peer) -> String.
var id_for: Callable
var name_for: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already? Optional.
var allow: Callable
## HOST. Where the keepsake is kept. Null: only items are given.
var accessories: AccessoryStore
var transport: Callable
var rules: JeepRules
## S8-7: riding in it. Null: there is only the present.
var ride: SleighRide
## The shared clock (Callable() -> float). While it is off over the sky nobody can use it.
var hour: Callable
## HOST. Callable() -> bool: is this the last evening of the season?
var last_evening: Callable
## Every peer: it is, so its flight tonight is its goodbye.
var last := false
## This player had their present.
var had := false
var _said_goodbye := false

## HOST. The season it belongs to; 0: none.
var year := 0
## Every peer.
var here := false
var pos := Vector3.ZERO
var yaw := 0.0
var parts: Dictionary = {}
var found := false
## [{state, pos, yaw, speed}] and at the host {leader: peer, trail}.
var deer: Array[Dictionary] = []
## HOST. Player IDs that have had their present.
var given: Array[String] = []

var _hinted: Dictionary = {}  # peer -> seconds here; INF: told
var _since := 0.0
var _wait := 0.0
var _since_move := 0.0


func setup(p_building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	building = p_building
	is_host = host_mode == 1
	rules = Sleigh.rules(building.registry)
	if is_host:
		load_saved(saved)
		changed.emit()
	else:
		_send(1, &"req_sleigh", [])


func is_mended() -> bool:
	return rules != null and rules.is_mended(parts)


## True while it crosses the sky by itself, or with somebody in it.
func is_away() -> bool:
	if ride != null and ride.is_active():
		return ride.is_flying()
	return is_ready() and hour.is_valid() and Sleigh.flight(hour.call()) >= 0.0 and (last or ride == null or not ride.flew_tonight())


func all_home() -> bool:
	return not deer.is_empty() and deer.all(func(d: Dictionary) -> bool: return d.state == HOME)


## Whole, with its reindeer in front.
func is_ready() -> bool:
	return here and is_mended() and all_home()


## Where reindeer `i` stands in front of it.
func harness(i: int) -> Vector3:
	var p: Vector3 = pos + (Sleigh.HARNESS[i] as Vector3).rotated(Vector3.UP, yaw)
	var y: Variant = Sleigh.stand(building.block_at, floori(p.x), floori(p.z), roundi(pos.y))
	return Vector3(p.x, int(y) if y is int else pos.y, p.z)


func _process(delta: float) -> void:
	if building == null or not is_host:
		return
	_since += delta
	if _since >= 1.0:
		tick(_since)
		_since = 0.0
	lead(delta)


## HOST. Once a second: the calendar, who has come near it, who has not heard of it.
func tick(seconds: float) -> void:
	var now: int = season.call() if season.is_valid() else 0
	if now != year:
		if now == 0 or here:
			_clear()
		year = now
		_tell_all()
	if year == 0:
		return
	var ends: bool = last_evening.is_valid() and last_evening.call()
	if ends != last:
		last = ends
		_tell_all()
	if last and is_away() and not _said_goodbye and not (ride != null and ride.is_active()):
		_said_goodbye = true
		_say_all("farewell", {})
	var people: Dictionary = bodies.call() if bodies.is_valid() else {}
	if people.is_empty():
		return
	if not here:
		_wait -= seconds
		if _wait <= 0.0:
			_come_down((people.values()[0] as Node3D).global_position)
		return
	for peer: int in people:
		var at: Vector3 = (people[peer] as Node3D).global_position
		if not found and at.distance_to(pos) <= FIND_WITHIN:
			found = true
			_tell_all()
			_say_all("found", {"name": _name(peer)})
		_hinted[peer] = float(_hinted.get(peer, 0.0)) + seconds
		if not found and float(_hinted[peer]) >= HINT_AFTER and is_finite(float(_hinted[peer])):
			_hinted[peer] = INF
			_say(peer, "hint", {"way": Sleigh.way(at, pos)})


## HOST. It falls out of the sky, not far from `near`.
func _come_down(near: Vector3) -> void:
	var world_seed := building.edit_log.world_seed
	var spot := Sleigh.place(world_seed, year, Vector2(near.x, near.z), building.block_at)
	if spot.is_empty():
		_wait = TRY_AGAIN
		return
	here = true
	pos = spot.pos
	yaw = spot.yaw
	parts = {}
	found = false
	given = []
	deer = []
	for i in Sleigh.HARNESS.size():
		deer.append(_deer(LOST, Sleigh.strayed(world_seed, year, i, pos, building.block_at), i * 2.0))
	_tell_all()
	var people: Dictionary = bodies.call()
	for peer: int in people:
		_hinted[peer] = INF
		_say(peer, "fell", {"way": Sleigh.way((people[peer] as Node3D).global_position, pos)})


static func _deer(state: int, at: Vector3, turned: float) -> Dictionary:
	return {"state": state, "pos": at, "yaw": turned, "speed": 0.0, "leader": 0, "trail": []}


func _clear() -> void:
	here = false
	found = false
	parts = {}
	deer = []
	given = []


# --- Leading them home ------------------------------------------------------------------------------

## HOST. Those that are led walk on after their leaders.
func lead(delta: float) -> void:
	_since_move += delta
	var send := _since_move >= 1.0 / MOVES_PER_SECOND
	if send:
		_since_move = 0.0
	var people: Dictionary = {}
	var behind := {}
	for i in deer.size():
		var d := deer[i]
		if d.state != LED:
			continue
		if people.is_empty():
			people = bodies.call() if bodies.is_valid() else {}
		if not people.has(d.leader):  # (they left: it waits here)
			_let_go(i)
			continue
		var at: Vector3 = (people[d.leader] as Node3D).global_position
		Sleigh.note_step(d.trail, at, building.block_at)
		var place := int(behind.get(d.leader, 0))
		behind[d.leader] = place + 1
		var next := Sleigh.follow(d.pos, d.trail, Sleigh.BEHIND + place * Sleigh.APART, delta)
		var way: Vector3 = next.pos - d.pos
		if Vector2(way.x, way.z).length() > 0.001:
			d.yaw = atan2(-way.x, -way.z)
		d.pos = next.pos
		d.speed = next.speed
		if Vector2(d.pos.x - pos.x, d.pos.z - pos.z).length() <= HOME_WITHIN and absf(d.pos.y - pos.y) < 6.0:
			_bring_home(i)
		elif send:
			for peer: int in people:
				if peer != BuildingController.LOCAL_PLAYER_ID:
					_send(peer, &"deer_at", [i, d.pos, d.yaw, d.speed])


func _let_go(i: int) -> void:
	deer[i].state = LOST
	deer[i].leader = 0
	deer[i].speed = 0.0
	(deer[i].trail as Array).clear()
	_tell_all()


func _bring_home(i: int) -> void:
	var who := _name(deer[i].leader)
	deer[i] = _deer(HOME, harness(i), yaw)
	_tell_all()
	var left := deer.filter(func(d: Dictionary) -> bool: return d.state != HOME).size()
	if is_ready():
		_say_all("ready", {})
	else:
		_say_all("home", {"name": who, "deer": deer_name(i), "left": left})


static func deer_name(i: int) -> String:
	return Strings.t(str(Sleigh.names()[i]))


func request_deer(i: int) -> void:
	if is_host:
		handle_deer(BuildingController.LOCAL_PLAYER_ID, i)
	else:
		_send(1, &"req_deer", [i])


## HOST. Returns "" or why not.
func handle_deer(peer: int, i: Variant) -> String:
	if not i is int or i < 0 or i >= deer.size():
		return "malformed"
	var body := _body(peer)
	if body == null or body.global_position.distance_to(deer[i].pos) > REACH:
		return "too_far"
	var d := deer[i]
	if d.state == HOME or (d.state == LED and d.leader != peer):
		return "taken"
	if d.state == LED:
		_let_go(i)
		_say(peer, "waits", {"deer": deer_name(i)})
		return ""
	d.state = LED
	d.leader = peer
	d.trail = []
	_tell_all()
	_say(peer, "comes", {"deer": deer_name(i), "way": Sleigh.way(d.pos, pos)})
	return ""


# --- The sleigh -------------------------------------------------------------------------------------

func request_use() -> void:
	if is_host:
		handle_use(BuildingController.LOCAL_PLAYER_ID)
	else:
		_send(1, &"req_sleigh_use", [])


## HOST. Returns what came of it (a key of TOLD), or why not.
func handle_use(peer: int) -> String:
	var body := _body(peer)
	var inv: Inventory = building.inventories.get(peer) if building != null else null
	if not here or inv == null or body == null or body.global_position.distance_to(pos) > REACH:
		return "too_far"
	if not is_mended():
		var put := rules.put_in(parts, inv)
		if put.is_empty():
			_say(peer, "nothing", {"missing": rules.missing(parts)})
			return "nothing"
		_tell_all()
		if not is_mended():
			_say(peer, "parts", {"put": put, "missing": rules.missing(parts)})
			return "parts"
		_say_all("ready" if is_ready() else "mended", {"name": _name(peer)})
		return "mended"
	if not is_ready():
		var ways := PackedStringArray()
		for d in deer:
			if d.state == LOST:
				ways.append(Sleigh.way(pos, d.pos))
		if ways.is_empty():
			return "on_the_way"
		_say(peer, "tracks", {"ways": ", ".join(ways)})
		return "tracks"
	return _give(peer, inv)


func _give(peer: int, inv: Inventory) -> String:
	var id: String = id_for.call(peer) if id_for.is_valid() else ""
	if given.has(id) and ride != null:
		return ride.board(peer)
	if id == "" or given.has(id):
		_say(peer, "had", {})
		return "had"
	var gift: Dictionary = Sleigh.data().get("gift", {})
	var room := inv.duplicate_inventory()
	for item: String in gift:
		if room.add(item, int(gift[item])) != 0:
			_say(peer, "no_space", {})
			return "no_space"
	for item: String in gift:
		inv.add(item, int(gift[item]))
	given.append(id)
	_tell(peer)
	var keepsake := str(Sleigh.data().get("keepsake", ""))
	var is_new := accessories != null and accessories.give(id, keepsake)
	if is_new:
		keepsake_given.emit(peer)
	_say(peer, "gift" if is_new else "gift_again", {"put": gift, "keepsake": keepsake})
	return "gift"


# --- What the player looks at -----------------------------------------------------------------------

## What the camera points at within reach: {type "sleigh", ...} or {type "deer", index, ...}, or {}.
func spot_in_view(eye: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	if ride != null and ride.is_riding(ride.local_peer):
		return {"type": "sleigh_out", "key": "sleigh_out"} if ride.may_leave() else {"type": "sleigh_fly", "key": "sleigh_fly"}
	if not here or is_away():
		return {}
	for i in deer.size():
		var d := deer[i]
		var to: Vector3 = d.pos + Vector3(0, 0.9, 0) - eye
		var along := to.dot(forward)
		if d.state != HOME and along > 0.0 and along < HAND and (to - forward * along).length() < 0.8 and not (blocked.is_valid() and blocked.call(eye, eye + to)):
			return {"type": "deer", "key": "deer%d" % i, "index": i, "name": deer_name(i), "led": d.state == LED}
	var inside := Transform3D(Basis(Vector3.UP, yaw), pos).affine_inverse()
	var hit: Variant = AABB(Vector3(-0.8, 0.0, -1.5), Vector3(1.6, 1.7, 3.0)).intersects_ray(inside * eye, inside.basis * forward)
	if not hit is Vector3 or (inside * eye).distance_to(hit) > HAND or (blocked.is_valid() and blocked.call(eye, inside.affine_inverse() * (hit as Vector3))):
		return {}
	return {"type": "sleigh", "key": "sleigh", "mended": is_mended(), "ready": is_ready(), "had": had and ride != null, "missing_text": list_items(rules.missing(parts))}


func list_items(items: Variant) -> String:
	var out := PackedStringArray()
	if items is Dictionary:
		for item: Variant in items:
			if item is String and building.registry.has_item(item):
				out.append("%d %s" % [JsonUtil.int_or(items[item], 0), building.registry.display_name(item)])
	return ", ".join(out)


# --- Saving and telling -----------------------------------------------------------------------------

func state() -> Dictionary:
	if not here:
		return {}
	return {"pos": pos, "yaw": yaw, "parts": parts.duplicate(), "found": found, "last": last,
		"deer": deer.map(func(d: Dictionary) -> Array: return [d.state, d.pos, d.yaw])}


func to_save() -> Dictionary:
	if not here:
		return {}
	return {"year": year, "pos": _list(pos), "yaw": yaw, "parts": parts.duplicate(), "found": found, "given": given.duplicate(),
		"deer": deer.map(func(d: Dictionary) -> Array: return [HOME if d.state == HOME else LOST, _list(d.pos), d.yaw])}


static func _list(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


## HOST. Takes to_save()'s data; anything malformed and there is none (a new one comes down).
func load_saved(d: Variant) -> void:
	_clear()
	year = 0
	if not d is Dictionary or not _vector(d.get("pos")) is Vector3 or not d.get("deer") is Array or (d.deer as Array).size() != Sleigh.HARNESS.size():
		return
	var list: Array[Dictionary] = []
	for e: Variant in d.deer:
		if not e is Array or (e as Array).size() != 3 or not _vector(e[1]) is Vector3:
			return
		list.append(_deer(HOME if JsonUtil.int_or(e[0], LOST) == HOME else LOST, _vector(e[1]), _number(e[2])))
	here = true
	year = JsonUtil.int_or(d.get("year"), 0)
	pos = _vector(d.pos)
	yaw = _number(d.get("yaw"))
	parts = rules.clean_parts(d.get("parts"))
	found = d.get("found") is bool and d.found
	deer = list
	if d.get("given") is Array:
		for id: Variant in d.given:
			if id is String and not given.has(id) and given.size() < ChristmasSync.MAX_PEOPLE:
				given.append(id)


static func _vector(v: Variant) -> Variant:
	if v is Array and (v as Array).size() == 3 and (v as Array).all(func(n: Variant) -> bool: return (n is float or n is int) and is_finite(float(n))):
		return Vector3(v[0], v[1], v[2])
	return null


static func _number(v: Variant) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else 0.0


func _tell_all() -> void:
	had = _had(BuildingController.LOCAL_PLAYER_ID)
	changed.emit()
	for peer: int in building.inventories:
		_tell(peer)


func _had(peer: int) -> bool:
	return id_for.is_valid() and given.has(id_for.call(peer))


## HOST. How it stands, and whether `peer` had their present.
func _tell(peer: int) -> void:
	if peer == BuildingController.LOCAL_PLAYER_ID:
		had = _had(peer)
	else:
		_send(peer, &"sleigh_state", [state().merged({"had": true} if _had(peer) else {})])


func _say_all(what: String, params: Dictionary) -> void:
	for peer: int in building.inventories:
		_say(peer, what, params)


func _say(peer: int, what: String, params: Dictionary) -> void:
	if peer == BuildingController.LOCAL_PLAYER_ID and not transport.is_valid():
		show_told(what, params)
	else:
		_send(peer, &"sleigh_told", [what, params])


func show_told(what: Variant, params: Variant) -> void:
	if not what is String or not TOLD.has(what) or not params is Dictionary:
		return
	var p := {}
	for k: Variant in params:
		if k is String and (params[k] is String or params[k] is int):
			p[k] = params[k]
	p["put"] = list_items(params.get("put"))
	p["missing"] = list_items(params.get("missing"))
	if p.has("keepsake"):
		p.keepsake = Accessories.name_of(str(p.keepsake))
	told.emit(Strings.t(TOLD[what], p))


func receive_state(s: Variant) -> void:
	_clear()
	if s is Dictionary and s.get("pos") is Vector3 and s.get("deer") is Array and (s.deer as Array).size() == Sleigh.HARNESS.size():
		var list: Array[Dictionary] = []
		for e: Variant in s.deer:
			if e is Array and (e as Array).size() == 3 and e[1] is Vector3:
				list.append(_deer(clampi(JsonUtil.int_or(e[0], LOST), LOST, HOME), e[1], _number(e[2])))
		if list.size() == Sleigh.HARNESS.size():
			here = true
			pos = s.pos
			yaw = _number(s.get("yaw"))
			parts = rules.clean_parts(s.get("parts"))
			found = s.get("found") is bool and s.found
			last = s.get("last") is bool and s.last
			had = s.get("had") is bool and s.had
			deer = list
	changed.emit()


func receive_deer(i: Variant, at: Variant, turned: Variant, speed: Variant) -> void:
	if i is int and i >= 0 and i < deer.size() and at is Vector3 and (at as Vector3).is_finite() and deer[i].state == LED:
		deer[i].pos = at
		deer[i].yaw = _number(turned)
		deer[i].speed = _number(speed)


func _body(peer: int) -> Node3D:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	return all.get(peer)


func _name(peer: int) -> String:
	var called: String = str(name_for.call(peer)) if name_for.is_valid() else ""
	return called if called != "" else Strings.t("village.friend")


@rpc("any_peer", "call_remote", "reliable")
func req_sleigh() -> void:
	if is_host and building != null:
		_tell(multiplayer.get_remote_sender_id())
		if ride != null and ride.is_active():
			ride._send(multiplayer.get_remote_sender_id(), &"ride_state", [ride.state()])


@rpc("any_peer", "call_remote", "reliable")
func req_sleigh_use() -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_host and building != null and (not allow.is_valid() or allow.call(peer)):
		handle_use(peer)


@rpc("any_peer", "call_remote", "reliable")
func req_deer(i: Variant) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_host and building != null and (not allow.is_valid() or allow.call(peer)):
		handle_deer(peer, i)


@rpc("authority", "call_remote", "reliable")
func sleigh_state(s: Variant) -> void:
	receive_state(s)


@rpc("authority", "call_remote", "unreliable_ordered")
func deer_at(i: Variant, at: Variant, turned: Variant, speed: Variant) -> void:
	receive_deer(i, at, turned, speed)


@rpc("authority", "call_remote", "reliable")
func sleigh_told(what: Variant, params: Variant) -> void:
	show_told(what, params)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
