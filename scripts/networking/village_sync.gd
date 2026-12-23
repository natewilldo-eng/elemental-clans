class_name VillageSync
extends Node
## S6-9: villages that take notice. Their people speak of places players have mended, ask small favors (Favors), give
## something back, remember who helped, and their square grows prettier: a sign of thanks, flowers, a stall, lamps.
## Nothing has to be done: a village nobody helps is as it always was, and no favor runs out.
##
## The HOST keeps how many favors each village has had, who helped, and which news has gone round (saved as "villages").
## Everything else is worked out from the seed (Favors).
##
##   C -> H   req_villages()              a guest who is ready asks
##   C -> H   req_give(key, n)            hand over what favor `n` asks for, to resident `key` (NpcSync)
##   H -> C   villages_now({id: [n, open]})   the favor each village is at, and whether it is being asked now
##   H -> C   give_refused(why)           REFUSED

## On the peer that tried to give.
signal refused(why: String)
## HOST. `peer` did favor `id` ("<village>/<number>") for a village, which gave `gift` {item, count}.
signal helped(peer: int, id: String, gift: Dictionary)

const CHECK_SECONDS := 1.0
## The next favor is asked this long after the last (in days).
const REST_DAYS := 0.4
## News of a mended place travels this far (blocks), and this many count towards how a village looks.
const NEWS_REACH := 900.0
const NEWS_COUNT := 2
const MAX_TOWNS := 256
const MAX_NEWS := 256
const MAX_HELPERS := 32
const MAX_NAME := 24
const REFUSED := {"not_enough": "village.not_enough", "no_space": "village.no_space", "gone": "village.gone", "too_far": "village.too_far"}

var is_host := true
var building: BuildingController
var npcs: NpcSync
var signs: SignSync
## HOST, optional (S6-10): Callable(rng) -> String: what people say of the season, or "".
var season_line: Callable
## HOST. Callable(peer) -> Node3D: that player's body, or null.
var player_for: Callable
## HOST. Callable(peer) -> String: that player's ID, and their name.
var id_for: Callable
var name_for: Callable
## HOST. Callable() -> float: the time now, in days.
var now: Callable
## HOST. Callable() -> Dictionary: the places that can be mended (Homecoming.places).
var places: Callable
## HOST. Callable(peer) -> bool: may they ask for something again already? Optional.
var allow: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable
var rng := RandomNumberGenerator.new()

## The villages awake here: id -> {place (Regions), people, origin (its middle, on the ground)}.
var awake: Dictionary = {}
## HOST. id -> {done: int, since: float (when the last was done, in days), helpers: {player ID: name}, built: int (stages),
## sign: String (what the sign of thanks said when it was last written)}.
var towns: Dictionary = {}
## HOST. Mended places people have heard of: key -> {kind, at: Vector2i}.
var news: Dictionary = {}
## Every peer: id -> [favor number, asked now].
var asked: Dictionary = {}

var _world_seed := 0
var _since := 0.0


func setup(world_seed: int, p_building: BuildingController, p_npcs: NpcSync, host_mode: int, saved: Variant = null) -> void:
	_world_seed = world_seed
	building = p_building
	npcs = p_npcs
	is_host = host_mode == 1
	if is_host:
		load_saved(saved)
		npcs.say_instead = line_for
		npcs.news_for = heard_at
	else:
		_send(1, &"req_villages", [])


## Village `p` (a Regions place, with its structure) has come near a player: on every peer.
func wake(p: Dictionary, people: Array[Dictionary]) -> void:
	awake[p.id] = {"home": (p.structures[0] as StructurePlacer.Placement).id, "place": p, "people": people, "origin": Vector3i(p.center.x, p.floor, p.center.y)}
	if is_host:
		_look(p.id)
	_mark()


func _process(delta: float) -> void:
	_since += delta
	if _since < CHECK_SECONDS or building == null or not is_host:
		return
	_since = 0.0
	tick()


## HOST. Hears of what has been mended, opens favors whose time has come, and brings each village up to date.
func tick() -> void:
	var known: Dictionary = places.call() if places.is_valid() else {}
	for key: String in known:
		if known[key].mended and not news.has(key) and news.size() < MAX_NEWS and Favors.data().news.has(Booklet.kind_of(known[key].kind)):
			news[key] = {"kind": Booklet.kind_of(known[key].kind), "at": Vector2i(known[key].at.x, known[key].at.z)}
	for id: String in awake:
		_look(id)


## HOST. Village `id`: is something asked, and does its square look as it should?
func _look(id: String) -> void:
	var t := _town(id)
	var open: bool = t.done == 0 or _now() >= t.since + REST_DAYS or _now() < t.since
	var state := [t.done, open]
	if asked.get(id) != state:
		asked[id] = state
		_mark()
		for other: int in building.inventories:
			if other != BuildingController.LOCAL_PLAYER_ID:
				_send(other, &"villages_now", [{id: state}])
	var reached := Favors.stage(points(id))
	while t.built < reached:
		_build(id, t.built)
		t.built += 1
	if t.built > 0:
		_write_sign(id)


## HOST. How much has been done for village `id` and around it.
func points(id: String) -> int:
	return int(_town(id).done) + mini(heard(id).size(), NEWS_COUNT)


## HOST. The mended places the people of village `id` have heard of (news entries), the nearest first.
func heard(id: String) -> Array:
	if not awake.has(id):
		return []
	var c := Vector2(awake[id].place.center)
	var near: Array = news.values().filter(func(o: Dictionary) -> bool: return c.distance_to(Vector2(o.at)) <= NEWS_REACH)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return c.distance_squared_to(a.at) < c.distance_squared_to(b.at))
	return near


## The id of the village resident `key` (NpcSync) lives in, or "" if none awake here.
func village_of(key: String) -> String:
	for id: String in awake:
		if key.begins_with(str(awake[id].home) + ":"):
			return id
	return ""


func _town(id: String) -> Dictionary:
	if not towns.has(id):
		var fresh := {"done": 0, "since": 0.0, "helpers": {}, "built": 0, "sign": ""}
		if towns.size() >= MAX_TOWNS:
			return fresh
		towns[id] = fresh
	return towns[id]


func _now() -> float:
	return now.call() if now.is_valid() else 0.0


# --- Favors -----------------------------------------------------------------------------------------

## What resident `key` is asking for now, as Favors.favor plus "n" and "village" (its id), or {}.
func favor_at(key: String) -> Dictionary:
	var id := village_of(key)
	if not awake.has(id) or not asked.has(id) or not asked[id][1]:
		return {}
	var f := Favors.favor(_world_seed, awake[id].place, asked[id][0])
	return f.merged({"n": asked[id][0], "village": id}) if key == "%s:person%d" % [awake[id].home, f.who] else {}


## The player here hands resident `key` what they asked for.
func request_give(key: String) -> void:
	var f := favor_at(key)
	if f.is_empty():
		return
	if is_host:
		handle_give(BuildingController.LOCAL_PLAYER_ID, key, f.n)
	else:
		_send(1, &"req_give", [key, f.n])


## HOST. Returns "" or why not (REFUSED, "malformed"). All or nothing: either everything changes hands, or nothing does.
func handle_give(peer: int, key: Variant, n: Variant) -> String:
	if not key is String or not n is int:
		return "malformed"
	var f := favor_at(key)
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	var inv: Inventory = building.inventories.get(peer)
	var why := ""
	if f.is_empty() or f.n != n or not npcs.residents.has(key):
		why = "gone"
	elif not body is Node3D or not is_instance_valid(body) or inv == null \
			or (body as Node3D).global_position.distance_to(npcs.where(key).pos) > NpcSync.TALK_REACH + NpcSync.HOST_REACH_SLACK:
		why = "too_far"
	elif inv.count(f.item) < f.count:
		why = "not_enough"
	else:
		var after := inv.duplicate_inventory()
		after.remove(f.item, f.count)
		if not after.can_add(f.gift.item, f.gift.count):
			why = "no_space"
	if why != "":
		if peer == BuildingController.LOCAL_PLAYER_ID:
			refused.emit(why)
		else:
			_send(peer, &"give_refused", [why])
		return why
	inv.remove(f.item, f.count)
	inv.add(f.gift.item, f.gift.count)
	var id: String = f.village
	var t := _town(id)
	t.done += 1
	t.since = _now()
	var pid: String = id_for.call(peer) if id_for.is_valid() else ""
	var called := _name(peer)
	if pid != "" and (t.helpers.has(pid) or t.helpers.size() < MAX_HELPERS):
		t.helpers[pid] = called
	npcs.say(peer, key, "%s %s" % [_filled(f.thanks, id, called, f), Strings.t("village.gift", {"count": f.gift.count, "item": building.registry.display_name(f.gift.item)})])
	helped.emit(peer, "%s/%d" % [id, n], f.gift)
	_look(id)
	return ""


func _name(peer: int) -> String:
	var called := SignSync.tidy(str(name_for.call(peer))).left(MAX_NAME) if name_for.is_valid() else ""
	return called if called != "" and not PetNames.is_unkind(called) else Strings.t("village.friend")


## "6 Berries"
func items_text(f: Dictionary) -> String:
	return Strings.t("village.items", {"count": f.count, "item": building.registry.display_name(f.item)})


func _filled(line: String, id: String, called: String, f: Dictionary = {}) -> String:
	var p: Dictionary = awake[id].place
	return line.format({"name": called, "village": VillagePeople.village_name(_world_seed, p.center, p.biome), "items": f.get("words", "")})


## HOST (NpcSync.say_instead). What resident `key` says to `peer` of the village's own business, or "" (then they speak
## as they always do, from their lines or the AI).
func line_for(peer: int, key: String, situation: String) -> String:
	var id := village_of(key)
	if not awake.has(id):
		return ""
	var d := Favors.data()
	var greeting := situation == "greet"
	var f := favor_at(key)
	if not f.is_empty() and (greeting or rng.randf() < 0.35):
		return _filled(f.ask if greeting else _one_of(d.waiting), id, "", f)
	var pid: String = id_for.call(peer) if id_for.is_valid() else ""
	if greeting:
		return _filled(_one_of(d.friend), id, _name(peer)) if _town(id).helpers.has(pid) and rng.randf() < 0.6 else ""
	var of_season: String = season_line.call(rng) if season_line.is_valid() else ""
	if of_season != "":
		return of_season
	var told := heard(id)
	if not told.is_empty() and rng.randf() < 0.4:
		return _one_of(d.news[told[rng.randi_range(0, mini(told.size(), 4) - 1)].kind].lines)
	if asked.has(id) and asked[id][1] and f.is_empty() and rng.randf() < 0.35:
		var other: Dictionary = awake[id].people[Favors.favor(_world_seed, awake[id].place, asked[id][0]).who]
		return _one_of(d.point).format({"who": other.display_name, "role": other.role})
	return ""


func _one_of(list: Array) -> String:
	return list[rng.randi_range(0, list.size() - 1)]


## HOST (NpcSync.news_for). What the AI is told people here have heard, for resident `key`. Never a player's name.
func heard_at(key: String) -> Array[String]:
	var out: Array[String] = []
	for o: Dictionary in heard(village_of(key)):
		var told: String = Favors.data().news[o.kind].told
		if not told in out:
			out.append(told)
	return out


## Whoever is asking for something has a mark over their head.
func _mark() -> void:
	if npcs == null:
		return
	for key: String in npcs.residents:
		if awake.has(village_of(key)):
			(npcs.residents[key].body as NpcBody).asking = not favor_at(key).is_empty()


# --- The square -------------------------------------------------------------------------------------

## HOST. Adds stage `i` to village `id`: only where nobody has built or dug, and never twice.
func _build(id: String, i: int) -> void:
	var o: Vector3i = awake[id].origin
	var parts := Favors.decorations(i)
	for at: Vector3i in parts:
		var made: int = TerrainGenerator.block_at(_world_seed, o.x + at.x, o.y + at.y, o.z + at.z)
		if building.block_at(o + at) != made:
			continue  # (a player changed it: theirs)
		var above := at + Vector3i.UP
		if at.y == 0:  # (soil for a flower: only if the flower has room)
			if building.block_at(o + above) == TerrainGenerator.AIR and BuildingController.is_solid(made):
				building.world_edit(o + at, parts[at])
		elif made == TerrainGenerator.AIR or made == TerrainGenerator.FLOWER:
			if parts[at] == TerrainGenerator.FLOWER and building.block_at(o + at + Vector3i.DOWN) != TerrainGenerator.GRASS:
				continue
			if made != TerrainGenerator.AIR:
				building.world_edit(o + at, TerrainGenerator.AIR)
			building.world_edit(o + at, parts[at])


## HOST. Keeps the sign of thanks up to date, unless a player has written something else on it.
func _write_sign(id: String) -> void:
	var cell: Vector3i = awake[id].origin + Favors.SIGN_AT
	if signs == null or not BlockLibrary.is_sign(building.block_at(cell)):
		return
	var t := _town(id)
	var text := thanks_text(id)
	if t.sign == text or (t.sign != "" and signs.words.get(cell, "") != t.sign) or (t.sign == "" and signs.words.has(cell)):
		return
	t.sign = text
	signs.write(cell, text)


## What the sign of thanks says: who helped, or what was mended.
func thanks_text(id: String) -> String:
	var names: Array = []
	for one: String in _town(id).helpers.values():
		if not one in names:
			names.append(one)
	if not names.is_empty():
		var all := Strings.t("village.sign_two", {"name": names[0], "other": names[1]}) if names.size() == 2 else Strings.t("village.sign", {"name": names[0]})
		return all if names.size() <= 2 and all.length() <= SignSync.MAX_LENGTH else Strings.t("village.sign_all")
	var told := heard(id)
	return Strings.t("village.sign_news", {"place": Favors.data().news[told[0].kind].place}) if not told.is_empty() else Strings.t("village.sign_all")


# --- Saving -----------------------------------------------------------------------------------------

func to_save() -> Dictionary:
	var heard_of := {}
	for key: String in news:
		heard_of[key] = {"kind": news[key].kind, "at": [news[key].at.x, news[key].at.y]}
	var helped_ones := {}
	for id: String in towns:
		if towns[id].done > 0 or towns[id].built > 0:
			helped_ones[id] = (towns[id] as Dictionary).duplicate(true)
	return {"news": heard_of, "towns": helped_ones}


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	towns = {}
	news = {}
	if not d is Dictionary:
		return
	if d.get("news") is Dictionary:
		for key: Variant in d.news:
			var o: Variant = d.news[key]
			if news.size() >= MAX_NEWS or not key is String or not o is Dictionary or not o.get("kind") is String or not Favors.data().news.has(o.kind):
				continue
			var at: Variant = o.get("at")
			if at is Array and at.size() == 2 and (at as Array).all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v))):
				news[key] = {"kind": o.kind, "at": Vector2i(int(at[0]), int(at[1]))}
	if d.get("towns") is Dictionary:
		for id: Variant in d.towns:
			var t: Variant = d.towns[id]
			if towns.size() >= MAX_TOWNS or not id is String or (id as String).length() > 64 or not t is Dictionary:
				continue
			var since: Variant = t.get("since")
			var helpers := {}
			if t.get("helpers") is Dictionary:
				for pid: Variant in t.helpers:
					if pid is String and t.helpers[pid] is String and helpers.size() < MAX_HELPERS:
						helpers[pid] = SignSync.tidy(t.helpers[pid]).left(MAX_NAME)
			towns[id] = {"done": clampi(JsonUtil.int_or(t.get("done"), 0), 0, 1000000), "since": float(since) if (since is float or since is int) and is_finite(float(since)) else 0.0,
				"helpers": helpers, "built": clampi(JsonUtil.int_or(t.get("built"), 0), 0, (Favors.data().stages as Array).size()),
				"sign": SignSync.tidy(t.sign) if t.get("sign") is String else ""}


# --- RPCs -------------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_villages() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"villages_now", [asked])


@rpc("any_peer", "call_remote", "reliable")
func req_give(key: Variant, n: Variant) -> void:
	var sender := _sender()
	if sender != 0:
		handle_give(sender, key, n)


@rpc("authority", "call_remote", "reliable")
func villages_now(states: Variant) -> void:
	if not states is Dictionary:
		return
	for id: Variant in states:
		var s: Variant = states[id]
		if id is String and s is Array and s.size() == 2 and s[0] is int and s[0] >= 0 and s[1] is bool and (asked.has(id) or asked.size() < MAX_TOWNS):
			asked[id] = [s[0], s[1]]
	_mark()


@rpc("authority", "call_remote", "reliable")
func give_refused(why: Variant) -> void:
	if why is String and REFUSED.has(why):
		refused.emit(why)


## HOST. The player who sent this, or 0 if they are not in the game or ask too often.
func _sender() -> int:
	if not is_host or building == null:
		return 0
	var sender := multiplayer.get_remote_sender_id()
	return sender if building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)) else 0


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
