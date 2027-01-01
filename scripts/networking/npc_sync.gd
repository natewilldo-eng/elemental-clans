class_name NpcSync
extends Node
## NPCs who live at structures (an npc_spot marker naming one of data/npcs/*.json) and talking to
## them (docs/EDIT_PROTOCOL.md).
##
## Where an NPC is follows from the time of day alone (NpcRoute over the shared DayNight clock), so
## every peer draws it in the same place without position messages.
##
## Talking: the HOST asks DialogueService for every line (the AI if a key is configured, otherwise,
## or if the AI fails, the NPC's scripted lines) and sends it only to the player who asked. Lines are
## flavor text: nothing here changes the world, inventories, pets or quests.
##
##   C -> H   req_talk(key)                     E on an NPC; the host checks the player is close
##   H -> C   npc_line(key, line, emotion)      the answer, to that player only
##
## The world adds this node (named "NpcSync") from its first frame and calls setup() later.

## Emitted on the peer that talked, with the NPC's key and display name and the line.
signal line_received(key: String, display_name: String, line: String)
## Emitted on the peer that asked, as soon as it asks (the UI shows the NPC thinking).
signal talk_started(key: String, display_name: String)

## Walking pace along a route (blocks per real second).
const WALK_SPEED := 1.4
## Those who are called somewhere hurry.
const CALLED_SPEED := 3.2
const TALK_REACH := 4.5
const HOST_REACH_SLACK := 1.5
## A player waits this long between questions (the host drops faster ones).
const TALK_COOLDOWN_MSEC := 1000
## Talking again within this long carries on the chat; after it, the NPC greets you afresh.
const GREET_AFTER_MSEC := 60000
## S15-2: those who sleep (their NPC has "sleepy" lines) do so between these hours, once they are home: in their bed if they have one,
## or on their feet. Talking wakes them.
const BEDTIME := 21.0
const UP_AGAIN := 6.3
## Nobody lies down in a bed that is further from them than this.
const BED_NEAR := 3.5
## S15-7: two of them never stand in one spot: they step aside (at most ASIDE each) until there is this much room between them.
const ROOM := 0.8
const ASIDE := 0.45
const ASIDE_SECONDS := 0.2
## What the NPC is told about where it is (DialogueContext "location").
const LOCATION_TEXT := "the old watchtower at the edge of the meadow"

## key ("<structure id>:<marker id>") -> {npc: Dictionary, route: NpcRoute, body: NpcBody, bed: [where they lie, towards their feet] or []}
var residents: Dictionary = {}
var day_night: DayNight
## HOST: where lines come from. Null on clients.
var dialogue: DialogueService
var is_host := true
## HOST: Callable(peer_id) -> Node3D (that player's body, or null).
var player_for: Callable
## HOST, optional: Callable(peer) -> Dictionary {name, state} of that player's own pet ({}: none), for the NPC to mention.
var pet_info: Callable
## HOST, optional (S6-9): Callable(peer, key, situation) -> String: a line of the village's own instead of the usual ("": none).
var say_instead: Callable
## HOST, optional (S6-9): Callable(key) -> Array[String]: what players have mended, as far as that NPC has heard.
var news_for: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable
## Optional Callable(pos: Vector3) -> bool: whether somebody can stand there. Not set: anywhere.
var stands_at: Callable
## Where the last line the host made came from ("ai" or "scripted") and why it fell back (debug).
var last_source := ""
var last_fallback_reason := ""

var _hour_override := -1.0  # tests: a fixed hour instead of day_night
var _busy: Dictionary = {}  # peer -> true while their line is being made
var _last_ask: Dictionary = {}  # peer -> msec of their last accepted question
var _last_talk: Dictionary = {}  # "peer/key" -> msec, for greet vs chat
var _called: Dictionary = {}  # key -> {pos, facing, walking, way: Array[Vector3] still to go, face: where to look, there, home: on their way back}
var _aside: Dictionary = {}  # key -> how far they step aside (Vector3); those that do not are left out
var _aside_now: Dictionary = {}  # the same, on the way there
var _aside_left := 0.0
var _face_left := 0.0
var _face_key := ""
var _face_at := Vector3.ZERO


## Where every resident stands now.
func positions() -> Array:
	return residents.values().map(func(r: Dictionary) -> Vector3: return (r.body as Node3D).global_position)


## Places the residents of every structure in the world made from `world_seed`. `host_mode`: 1 host,
## 0 client, -1 from the peer. `npcs`: NPC definitions by id (default: data/npcs).
func setup(world_seed: int, p_day_night: DayNight, p_dialogue: DialogueService, host_mode: int = -1, npcs: Dictionary = {}) -> void:
	day_night = p_day_night
	dialogue = p_dialogue
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1
	var defs: Dictionary = npcs if not npcs.is_empty() else NPCLoader.load_all()
	for p: StructurePlacer.Placement in StructurePlacer.placements(world_seed):
		for m: Dictionary in p.structure.markers_of("npc_spot"):
			_add(p, m, defs.get(str(m.get("npc", "")), {}))
	_place_all(0.0)


## S5-12: the people of a village (VillagePeople) move into it, as someone comes near (on every peer).
func add_village(p: StructurePlacer.Placement, people: Array[Dictionary]) -> void:
	for step in village_steps(p, people):
		step.call()


## S7-7: what add_village does, one person a step.
func village_steps(p: StructurePlacer.Placement, people: Array[Dictionary]) -> Array[Callable]:
	var out: Array[Callable] = []
	for m: Dictionary in p.structure.markers_of("npc_spot"):
		var i: int = m.get("villager", -1)
		if i >= 0 and i < people.size():
			out.append(_move_in.bind(p, m, people[i]))
	return out


func _move_in(p: StructurePlacer.Placement, m: Dictionary, npc: Dictionary) -> void:
	if not residents.has("%s:%s" % [p.id, str(m.id)]):
		_add(p, m, npc)
		_place_all(0.0)


## S5-32: `npc` lives at `key` and walks `route` from now on (Homecoming); one already there changes to this.
## `bed`: [where they lie at night, which way their feet are], or [].
func settle(key: String, npc: Dictionary, route: NpcRoute, bed: Array = []) -> void:
	if route == null:
		return
	if residents.has(key):
		residents[key].npc = npc
		residents[key].route = route
	else:
		_add_body(key, npc, route)
	residents[key].bed = bed
	_place_all(0.0)


func _add(p: StructurePlacer.Placement, m: Dictionary, npc: Dictionary) -> void:
	var route := NpcRoute.from_marker(m, Vector3(p.origin) + Vector3(0.5, 0, 0.5))
	if npc.is_empty() or route == null:
		return
	_add_body("%s:%s" % [p.id, str(m.id)], npc, route)


func _add_body(key: String, npc: Dictionary, route: NpcRoute) -> void:
	var body := NpcBody.new()
	body.name = str(npc.id).to_pascal_case()
	body.setup(str(npc.id), str(npc.display_name), npc.get("look", {}), str(npc.role) if npc.has("look") else "")
	add_child(body)
	residents[key] = {"npc": npc, "route": route, "body": body, "bed": []}


func _process(delta: float) -> void:
	_place_all(delta, true)


## The hour NPCs go by (the shared clock).
func hour() -> float:
	if _hour_override >= 0.0:
		return _hour_override
	return day_night.clock.hour if day_night != null else 12.0


static func is_bedtime(at_hour: float) -> bool:
	return at_hour >= BEDTIME or at_hour < UP_AGAIN


## Whether resident `key` is asleep at this hour.
func asleep(key: String) -> bool:
	return residents.has(key) and not _called.has(key) and is_bedtime(hour()) and not (residents[key].npc.get("sleepy", []) as Array).is_empty() and _by_day(key).home


## Whether somebody is asleep in the bed whose middle is at `at` (SleepSync.lie_point).
func sleeps_at(at: Vector3) -> bool:
	return residents.keys().any(func(key: String) -> bool: return not _bed_of(key).is_empty() and (_bed_of(key)[0] as Vector3).distance_to(at) < 0.6 and asleep(key))


## The bed of resident `key`, if it is where they are at night, or [].
func _bed_of(key: String) -> Array:
	var bed: Array = residents[key].bed
	return bed if not bed.is_empty() and (bed[0] as Vector3).distance_to(((residents[key].route as NpcRoute).legs.back().path as Array).back()) < BED_NEAR else []


## Blocks walked per game hour at WALK_SPEED.
func blocks_per_hour() -> float:
	var day := day_night.clock.day_length_seconds if day_night != null else 1200.0
	return WALK_SPEED * day / 24.0


## Where resident `key` is now: as NpcRoute.at().
func where(key: String) -> Dictionary:
	return _called[key] if _called.has(key) else _by_day(key)


func _by_day(key: String) -> Dictionary:
	return (residents[key].route as NpcRoute).at(hour(), blocks_per_hour())


## S8-5: calls resident `key` away from their day (on every peer): they walk `way`, then stand there looking at `look_at` until
## send_back(). `there`: they have been there for a while already.
func call_to(key: String, way: Array[Vector3], look_at: Vector3, there: bool = false) -> void:
	if not residents.has(key) or way.is_empty():
		return
	var now := where(key)
	_called[key] = {"pos": way.back() if there else now.pos, "facing": now.facing, "walking": not there, "way": [] if there else way.duplicate(), "face": look_at, "home": false}


## They walk back along `way`, and to where they would be at this hour.
func send_back(key: String, way: Array[Vector3]) -> void:
	if _called.has(key):
		_called[key].way = way.duplicate()
		_called[key].home = true


## True if resident `key` has been called away and has come to where they were called.
func has_come(key: String) -> bool:
	return _called.has(key) and not _called[key].home and (_called[key].way as Array).is_empty()


## S17-1: whether resident `key` has been called away; and they are back in their day at once (nobody is there to see it).
func is_called(key: String) -> bool:
	return _called.has(key)


func dismiss(key: String) -> void:
	_called.erase(key)


func _walk_called(delta: float) -> void:
	for key: String in _called.keys():
		var c: Dictionary = _called[key]
		var left := CALLED_SPEED * delta
		while left > 0.0:
			if (c.way as Array).is_empty():
				if not c.home:
					break
				c.way.append(_by_day(key).pos)
			var to: Vector3 = c.way[0]
			var step := to - (c.pos as Vector3)
			if Vector2(step.x, step.z).length() > 0.01:
				c.facing = Vector3(step.x, 0, step.z).normalized()
			if step.length() > left:
				c.pos += step.normalized() * left
				break
			left -= step.length()
			c.pos = to
			c.way.pop_front()
			if c.home and c.way.is_empty() and (c.pos as Vector3).distance_to(_by_day(key).pos) < 0.05:
				_called.erase(key)
				break
		c.walking = not (c.way as Array).is_empty()
		if not c.walking and not c.home:
			c.facing = Vector3(c.face.x - c.pos.x, 0, c.face.z - c.pos.z).normalized()


## The NPC the camera points at within TALK_REACH, as {type: "npc", key, name, distance}, or {}.
func spot_in_view(from: Vector3, forward: Vector3, blocked: Callable = Callable()) -> Dictionary:
	var best := {}
	var best_d := INF
	for key: String in residents:
		var center: Vector3 = (residents[key].body as NpcBody).chest()
		var v := center - from
		var d := v.dot(forward)
		if d < 0.0 or d > TALK_REACH or (v - forward * d).length() > 0.6 or d >= best_d:
			continue
		if blocked.is_valid() and blocked.call(from, center):
			continue
		best = {"type": "npc", "key": key, "name": display_name(key), "distance": d}
		best_d = d
	return best


func display_name(key: String) -> String:
	return str(residents[key].npc.get("display_name", "")) if residents.has(key) else ""


## The local player at `player_pos` talks to resident `key`. The answer arrives as line_received.
func request_talk(key: String, player_pos: Vector3) -> void:
	if not residents.has(key):
		return
	face(key, player_pos)
	talk_started.emit(key, display_name(key))
	if is_host:
		handle_talk(BuildingController.LOCAL_PLAYER_ID, key)
	else:
		_send(1, &"req_talk", [key])


## Resident `key` turns to a player at `player_pos` while they talk (drawn on this peer only).
func face(key: String, player_pos: Vector3) -> void:
	_face_key = key
	_face_at = player_pos
	_face_left = 6.0


## HOST. `sender` talks to resident `key`. Returns {ok, error ("" or "unknown_npc", "no_player",
## "too_far", "busy", "too_fast"), line, emotion, source}. Sends the line to the sender (the host
## itself: line_received).
func handle_talk(sender: int, key: Variant) -> Dictionary:
	var out := {"ok": false, "error": "", "line": "", "emotion": "", "source": ""}
	if not key is String or not residents.has(key):
		out.error = "unknown_npc"
		return out
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null:
		out.error = "no_player"
		return out
	var at: Vector3 = where(key).pos
	if (body.global_position + Vector3(0, 1, 0)).distance_to(at + Vector3(0, 1, 0)) > TALK_REACH + HOST_REACH_SLACK:
		out.error = "too_far"
		return out
	if _busy.has(sender):
		out.error = "busy"
		return out
	var now := Time.get_ticks_msec()
	if now - int(_last_ask.get(sender, -TALK_COOLDOWN_MSEC)) < TALK_COOLDOWN_MSEC:
		out.error = "too_fast"
		return out
	_last_ask[sender] = now
	var talk_key := "%d/%s" % [sender, key]
	var situation := "chat" if now - int(_last_talk.get(talk_key, -GREET_AFTER_MSEC)) < GREET_AFTER_MSEC else "greet"
	_last_talk[talk_key] = now
	var own := ""
	if asleep(key) and situation == "greet":  # (asked again, they are awake enough to talk as always)
		own = (residents[key].npc.sleepy as Array).pick_random()
	elif say_instead.is_valid():
		own = say_instead.call(sender, key, situation)
	var r := {"line": own, "emotion": str(residents[key].npc.get("default_emotion", "warm")), "source": "village", "fallback_reason": ""}
	if own == "":
		var ctx := context_for(sender, situation, str(residents[key].npc.get("location", LOCATION_TEXT)))
		if news_for.is_valid():
			var news: Array[String] = news_for.call(key)
			if not news.is_empty():
				ctx["recent_builds"] = news
		_busy[sender] = true
		r = await dialogue.request_line(residents[key].npc, ctx)
		_busy.erase(sender)
	last_source = str(r.source)
	last_fallback_reason = str(r.fallback_reason)
	if not residents.has(key):
		out.error = "unknown_npc"  # the world closed meanwhile
		return out
	say(sender, key, str(r.line), str(r.emotion))
	out.ok = true
	out.line = r.line
	out.emotion = r.emotion
	out.source = r.source
	return out


## HOST. Resident `key` says `line` to the player at `peer`.
func say(peer: int, key: String, line: String, emotion: String = "warm") -> void:
	if peer == BuildingController.LOCAL_PLAYER_ID:
		_hear(key, line, emotion)
	else:
		_send(peer, &"npc_line", [key, line, emotion])


## HOST. What an NPC is told (DialogueContext trims it again): where it is, the time, and the pet of
## the player at `peer`, who it talks to (never somebody else's).
func context_for(peer: int, situation: String, location: String = LOCATION_TEXT) -> Dictionary:
	var ctx := {"situation": situation, "location": location, "time_of_day": DayNight.format_hour(hour())}
	if pet_info.is_valid():
		var pet: Variant = pet_info.call(peer)
		if pet is Dictionary and not (pet as Dictionary).is_empty():
			ctx["pet"] = pet
	return ctx


# --- RPCs ---

## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_talk(key: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(sender):
		handle_talk(sender, key)


## H -> C.
@rpc("authority", "call_remote", "reliable")
func npc_line(key: String, line: String, emotion: String) -> void:
	if residents.has(key):
		_hear(key, line, emotion)


# --- Internals ---

## The line for the player here: shown, and said with a face that fits it (S26-1).
func _hear(key: String, line: String, emotion: String) -> void:
	if residents.has(key) and is_instance_valid(residents[key].body):
		(residents[key].body as NpcBody).speak(emotion, FaceFeelings.seconds(line))
	line_received.emit(key, display_name(key), line)


const FAR_OFF := 48.0
const FAR_TURNS := 6


## Where this player looks from, or null (no picture: a server, a test).
func _eye() -> Variant:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else null


## `thin`: those far off are left for another time (every frame does that).
func _place_all(delta: float, thin := false) -> void:
	_face_left -= delta
	_walk_called(delta)
	_aside_left -= delta
	if _aside_left <= 0.0:
		_aside_left = ASIDE_SECONDS
		_aside = make_room()
	var eye: Variant = _eye() if thin else null
	var turn := Engine.get_process_frames()
	for key: String in residents:
		var body: NpcBody = residents[key].body
		turn += 1
		if eye != null and turn % FAR_TURNS != 0 and body.position.distance_squared_to(eye) > FAR_OFF * FAR_OFF and body.position != Vector3.ZERO:
			continue  # S26-1: far off, a few times a second will do
		var w := where(key)
		var aside: Vector3 = (_aside_now.get(key, Vector3.ZERO) as Vector3).lerp(_aside.get(key, Vector3.ZERO), 1.0 - exp(-delta * 5.0))
		_aside_now[key] = aside
		body.position = w.pos + aside
		body.walking = w.walking
		body.facing = w.facing
		var sleeps := asleep(key)
		var woken := key == _face_key and _face_left > 0.0
		body.rest(sleeps and not woken, _bed_of(key) if sleeps else [])
		if key == _face_key and _face_left > 0.0 and not w.walking:
			var to := _face_at - body.position
			body.facing = Vector3(to.x, 0, to.z)


## S15-7: who has to step aside, and how far: {key: Vector3}. From where their day has them alone, so it is the same on every
## peer. Those who stand move straight apart; those who walk keep to a side of their way.
func make_room() -> Dictionary:
	var out := {}
	var up: Array = []  # [key, where] of all who are on their feet
	for key: String in residents:
		if not (asleep(key) and not _bed_of(key).is_empty()):
			up.append([key, where(key)])
	for i in up.size():
		var a: Dictionary = up[i][1]
		for j in range(i + 1, up.size()):
			var b: Dictionary = up[j][1]
			var gap: Vector3 = a.pos - b.pos
			if absf(gap.x) >= ROOM or absf(gap.z) >= ROOM or absf(gap.y) > 1.2:
				continue
			gap.y = 0.0
			if gap.length() >= ROOM:
				continue
			var first: bool = up[i][0] < up[j][0]
			var way := gap.normalized() if gap.length() > 0.05 else Vector3.RIGHT if first else Vector3.LEFT
			var far := (ROOM - gap.length()) * 0.5
			var same: bool = (a.facing as Vector3).dot(b.facing) > 0.0
			out[up[i][0]] = (out.get(up[i][0], Vector3.ZERO) as Vector3) + _way_aside(a, way, first or not same) * far
			out[up[j][0]] = (out.get(up[j][0], Vector3.ZERO) as Vector3) + _way_aside(b, -way, not first or not same) * far
	for key: String in out.keys():
		var by := (out[key] as Vector3).limit_length(ASIDE)
		var at: Vector3 = where(key).pos
		out.erase(key)
		for to: Vector3 in [by, by.rotated(Vector3.UP, PI * 0.5), by.rotated(Vector3.UP, -PI * 0.5)]:
			if not stands_at.is_valid() or stands_at.call(at + to * 1.6):  # (with room for the shoulders)
				out[key] = to
				break
	return out


## `w`: where() of somebody. Which way they make room: `apart` if they stand, else to the right of their way (or the left).
static func _way_aside(w: Dictionary, apart: Vector3, right: bool) -> Vector3:
	if not w.walking or (w.facing as Vector3).length() < 0.01:
		return apart
	var side := (w.facing as Vector3).normalized().cross(Vector3.UP)
	return side if right else -side


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
