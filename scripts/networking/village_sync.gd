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
##   C -> H   req_bring(id, item, count)  bring something for the building village `id` wants (S9-5)
##   C -> H   req_give(key, n)            hand over what favor `n` asks for, to resident `key` (NpcSync)
##   H -> C   villages_now({id: [n, open, growth]})   the favor each village is at, whether it is being asked now, and how it grows:
##            {n: the building asked for or being raised, given: {item: count}, open: asked for now, site: where it is being raised or -1,
##             sites: [where the ones before it stand], board: where the board is, or null}
##
## S9-5: villages also grow (VillageGrowth): a board in the square says what they would like to build; whoever likes brings some of what
## it takes; then the villagers raise it, block by block, and somebody new moves in.
##   H -> C   give_refused(why)           REFUSED

## On the peer that tried to give.
signal refused(why: String)
## HOST. `peer` did favor `id` ("<village>/<number>") for a village, which gave `gift` {item, count}.
signal helped(peer: int, id: String, gift: Dictionary)
## S9-5: on every peer: how village `id` grows is different now (what was brought, or who lives there).
signal growth_changed(id: String)
## On every peer: something to tell everybody: a building was begun, or is finished.
signal news_told(text: String)
## On the peer that brought something: how it went, "" or REFUSED.
signal brought(why: String)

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
## Seconds between the blocks the builders lay while somebody is near, how near that is, and how many at once otherwise.
const LAY_SECONDS := 0.45
const WATCHED := 60.0
const UNWATCHED_AT_ONCE := 12
const CLEAR_AT_ONCE := 4
const BOARD_REACH := 7.0
const REFUSED := {"no_need": "growth.no_need", "not_enough": "village.not_enough", "no_space": "village.no_space", "gone": "village.gone", "too_far": "village.too_far"}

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
## HOST, optional: Callable() -> Array of Vector3: where people, pets and jeeps stand (nothing is built into them).
var in_the_way: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable
var rng := RandomNumberGenerator.new()
## HOST, optional (S12-4): who has heard of what; unset, nobody tells of far places.
var compass: CompassSync
## HOST. id of a village -> what its people tell of (Rumors.around), once worked out; and the tasks at it.
var rumors: Dictionary = {}
var _digging: Dictionary = {}

## The villages awake here: id -> {place (Regions), people, origin (its middle, on the ground)}.
var awake: Dictionary = {}
## HOST. id -> {done: int, since: float (when the last was done, in days), helpers: {player ID: name}, built: int (stages),
## sign: String (what the sign of thanks said when it was last written), grown: int (buildings finished), given: {item: count},
## site: int (where one is being raised, or -1), sites: Array (where the finished ones stand), ready: float (when the next is asked for, in
## days), board: Vector3i or null, makers: Array of {player ID: true} (who brought something, by building)}.
var towns: Dictionary = {}
## HOST. Mended places people have heard of: key -> {kind, at: Vector2i}.
var news: Dictionary = {}
## Every peer: id -> [favor number, asked now, how it grows].
var asked: Dictionary = {}

var _world_seed := 0
var _since := 0.0
var _since_laid := 0.0
## HOST. id -> what is still to do there: [[cell, block], ...], the next one last.
var _work: Dictionary = {}


func setup(world_seed: int, p_building: BuildingController, p_npcs: NpcSync, host_mode: int, saved: Variant = null) -> void:
	_world_seed = world_seed
	building = p_building
	npcs = p_npcs
	is_host = host_mode == 1
	if is_host:
		load_saved(saved)
		npcs.say_instead = line_for
		npcs.news_for = heard_at
		var before := building.keep_block
		building.keep_block = func(cell: Vector3i) -> String:
			return "village_board" if board_at(cell) != "" else (str(before.call(cell)) if before.is_valid() else "")
	else:
		_send(1, &"req_villages", [])


## Village `p` (a Regions place, with its structure) has come near a player: on every peer.
func wake(p: Dictionary, people: Array[Dictionary]) -> void:
	awake[p.id] = {"home": (p.structures[0] as StructurePlacer.Placement).id, "place": p, "people": people, "origin": Vector3i(p.center.x, p.floor, p.center.y)}
	if is_host:
		_look(p.id)
		_listen_round(p.id)
	_settle(p.id)
	_mark()


func _process(delta: float) -> void:
	if is_host and building != null:
		_since_laid += delta
		if _since_laid >= LAY_SECONDS:
			_since_laid = 0.0
			lay()
	_since += delta
	if _since < CHECK_SECONDS or building == null or not is_host:
		return
	_since = 0.0
	_collect_rumors()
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
	_grow(id)
	var state := [t.done, open, growth_of(id)]
	if asked.get(id) != state:
		_take(id, state)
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


## HOST. S12-4: finds out, on a worker thread, what the people of village `id` can tell of.
func _listen_round(id: String) -> void:
	if compass == null or rumors.has(id) or _digging.has(id):
		return
	var center := Vector2(awake[id].place.center)
	var s := _world_seed
	var out: Array = []
	_digging[id] = [WorkerThreadPool.add_task(func() -> void: out.append_array(Rumors.around(s, center)), false, "rumors"), out]


func _collect_rumors(wait: bool = false) -> void:
	for id: String in _digging.keys():
		if wait or WorkerThreadPool.is_task_completed(_digging[id][0]):
			WorkerThreadPool.wait_for_task_completion(_digging[id][0])
			rumors[id] = _digging[id][1]
			_digging.erase(id)


func _exit_tree() -> void:
	_collect_rumors(true)


## HOST. Something the people of village `id` have heard that `peer` has not, or ""; from then on it is on their compass.
func rumor_for(peer: int, id: String) -> String:
	if compass == null or compass.open_rumors(peer) >= CompassSync.MOST_RUMORS:
		return ""
	for r: Dictionary in rumors.get(id, []):
		if compass.add_rumor(peer, r.id):
			return Rumors.line(r, Vector2(awake[id].place.center), rng.randf())
	return ""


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
		var fresh := {"done": 0, "since": 0.0, "helpers": {}, "built": 0, "sign": "", "grown": 0, "given": {}, "site": -1, "sites": [], "ready": 0.0, "board": null, "makers": []}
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
	npcs.say(peer, key, "%s %s %s" % [_filled(f.thanks, id, called, f), _in_character(key, "thanks"), Strings.t("village.gift", {"count": f.gift.count, "item": building.registry.display_name(f.gift.item)})])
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
		return "%s %s" % [_in_character(key, "asks"), _filled(f.ask, id, "", f)] if greeting else _filled(_one_of(d.waiting), id, "", f)
	var pid: String = id_for.call(peer) if id_for.is_valid() else ""
	if greeting:
		return _filled(_one_of(d.friend), id, _name(peer)) if _town(id).helpers.has(pid) and rng.randf() < 0.6 else ""
	var of_season: String = season_line.call(rng) if season_line.is_valid() else ""
	if of_season != "":
		return of_season
	if compass != null and rng.randf() < 0.5:
		var rumor := rumor_for(peer, id)
		if rumor != "":
			return rumor
	var told := heard(id)
	if not told.is_empty() and rng.randf() < 0.4:
		return _one_of(d.news[told[rng.randi_range(0, mini(told.size(), 4) - 1)].kind].lines)
	if asked.has(id) and asked[id][1] and f.is_empty() and rng.randf() < 0.35:
		var other: Dictionary = awake[id].people[Favors.favor(_world_seed, awake[id].place, asked[id][0]).who]
		return _one_of(d.point).format({"who": other.display_name, "role": other.role})
	return ""


## S16-1: something of resident `key`'s own to go with a favor ("asks", "thanks"), as their manner is.
func _in_character(key: String, what: String) -> String:
	return _one_of(VillagePeople.manners()[npcs.residents[key].npc.manner][what])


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


# --- Growing (S9-5) ---------------------------------------------------------------------------------

## HOST. What everybody is told of how village `id` grows.
func growth_of(id: String) -> Dictionary:
	var t := _town(id)
	return {"n": t.grown, "given": (t.given as Dictionary).duplicate(), "open": t.site < 0 and t.grown < VillageGrowth.steps().size() and (_now() >= t.ready or _now() < t.ready - 10.0),
		"site": t.site, "sites": (t.sites as Array).duplicate(), "board": t.board}


## How village `id` grows, on every peer (growth_of, or {} as long as it is not known here).
func growth(id: String) -> Dictionary:
	return asked[id][2] if asked.has(id) else {}


## The village whose board stands at `cell`, or "".
func board_at(cell: Vector3i) -> String:
	for id: String in awake:
		if growth(id).get("board") == cell:
			return id
	return ""


func name_of(id: String) -> String:
	var p: Dictionary = awake[id].place
	return VillagePeople.village_name(_world_seed, p.center, p.biome)


## What person `who` of village `id` does, for those who came to live there later; "" for the others.
func work_of(_id: String, who: int) -> String:
	var n := who - VillageGrowth.FIRST
	return str(VillageGrowth.steps()[n].work) if n >= 0 and n < VillageGrowth.steps().size() else ""


## Takes what the host says of village `id`, and tells the player here what that means.
func _take(id: String, state: Array) -> void:
	var before := growth(id)
	asked[id] = state
	var g: Dictionary = state[2]
	if not awake.has(id):
		return
	if not before.is_empty():
		if g.site >= 0 and before.site < 0:
			news_told.emit(Strings.t("growth.begun", {"village": name_of(id), "what": Strings.t("growth.%s.name" % VillageGrowth.steps()[g.n].id)}))
		if g.n > before.n:
			var one := VillageGrowth.newcomer(_world_seed, awake[id].place, g.n - 1, awake[id].people)
			news_told.emit(Strings.t("growth.finished", {"village": name_of(id), "what": Strings.t("growth.%s.name" % VillageGrowth.steps()[g.n - 1].id), "name": one.display_name, "role": one.role}))
	if before != g:
		_settle(id)
		growth_changed.emit(id)


## Every peer: those who have come to live in village `id` are there.
func _settle(id: String) -> void:
	var g := growth(id)
	if npcs == null or g.is_empty() or not awake.has(id):
		return
	for n in mini(g.n, (g.sites as Array).size()):
		var key := "%s:person%d" % [awake[id].home, VillageGrowth.FIRST + n]
		if not npcs.residents.has(key):
			npcs.settle(key, VillageGrowth.newcomer(_world_seed, awake[id].place, n, awake[id].people), VillageGrowth.route(_world_seed, awake[id].place, n, g.sites[n]))


## HOST. Sees to the board, and begins to build once all is there.
func _grow(id: String) -> void:
	var t := _town(id)
	if VillageGrowth.steps().is_empty() or not towns.has(id):
		return
	var o: Vector3i = awake[id].origin
	if t.board == null:
		for at in VillageGrowth.BOARD_SPOTS:
			if building.edit_log.get_block(o + at) == WorldEditLog.NO_EDIT and building.block_at(o + at) in [TerrainGenerator.AIR, TerrainGenerator.FLOWER] \
					and BuildingController.is_solid(building.block_at(o + at + Vector3i.DOWN)) and building.world_edit(o + at, VillageGrowth.BOARD).ok:
				t.board = o + at
				break
	elif signs != null and signs.words.get(t.board, "") != Strings.t("growth.board"):
		signs.write(t.board, Strings.t("growth.board"))
	if t.site < 0 and VillageGrowth.is_paid(t.grown, t.given):
		t.site = _find_site(id)
		_work.erase(id)
	if t.site >= 0 and not _work.has(id):
		_work[id] = _to_do(id)


## HOST. The first place with room for the next building. (With none that is quite right, the first not used yet: what players built there
## stays, the villagers build round it.)
func _find_site(id: String) -> int:
	var t := _town(id)
	var free: Array = range(VillageGrowth.SITES).filter(func(s: int) -> bool: return not s in t.sites)
	for s: int in free:
		if VillageGrowth.has_room(_world_seed, awake[id].place, t.grown, s, _made, _is_edited):
			return s
	return free[0]


func _made(cell: Vector3i) -> int:
	return building.made_at(cell)


func _is_edited(cell: Vector3i) -> bool:
	return building.edit_log.get_block(cell) != WorldEditLog.NO_EDIT


## HOST. What is left to do for the building of village `id`: only where nobody has built or dug.
func _to_do(id: String) -> Array:
	var t := _town(id)
	var out := VillageGrowth.plan(_world_seed, awake[id].place, t.grown, t.site, _made).filter(func(e: Array) -> bool:
		return building.block_at(e[0]) != e[1] and (not _is_edited(e[0]) or building.edit_log.get_block(e[0]) == TerrainGenerator.AIR and e[1] != TerrainGenerator.AIR and _made(e[0]) == TerrainGenerator.FLOWER))
	out.reverse()
	return out


## HOST. The builders of every village that is building lay the next blocks.
func lay() -> void:
	for id: String in _work.keys():
		if not awake.has(id):
			continue
		var t := _town(id)
		var left: Array = _work[id]
		var bodies: Array = in_the_way.call() if in_the_way.is_valid() else []
		var middle: Vector3 = Vector3(awake[id].origin) + Vector3(VillageGrowth.side_of(t.site).x, 0, VillageGrowth.side_of(t.site).y) * 27.0
		var seen := building.inventories.keys().any(func(peer: int) -> bool:
			var b: Variant = player_for.call(peer) if player_for.is_valid() else null
			return b is Node3D and is_instance_valid(b) and (b as Node3D).global_position.distance_to(middle) < WATCHED)
		var count := UNWATCHED_AT_ONCE if not seen else (CLEAR_AT_ONCE if not left.is_empty() and left.back()[1] == TerrainGenerator.AIR else 1)
		var put_off: Array = []
		building.clearing = true
		while count > 0 and not left.is_empty():
			var e: Array = left.pop_back()
			if e[1] != TerrainGenerator.AIR and not BlockLibrary.walk_through(e[1]) and bodies.any(func(at: Vector3) -> bool: return _is_in(at, e[0])):
				put_off.append(e)  # (somebody stands there: later)
				if put_off.size() > 40:
					break
				continue
			building.world_edit(e[0], e[1])
			count -= 1
		building.clearing = false
		for e: Array in put_off:
			left.push_front(e)
		if left.is_empty():
			_finish(id)


static func _is_in(at: Vector3, cell: Vector3i) -> bool:
	return AABB(Vector3(cell), Vector3.ONE).intersects(AABB(at + Vector3(-0.35, 0.05, -0.35), Vector3(0.7, 1.7, 0.7)))


## HOST. The building of village `id` stands: somebody moves in, and the village rests before it wants another.
func _finish(id: String) -> void:
	var t := _town(id)
	_work.erase(id)
	(t.sites as Array).append(t.site)
	t.site = -1
	t.grown += 1
	t.given = {}
	t.ready = _now() + float(VillageGrowth.data().rest)
	_look(id)


## The player here brings `count` of `item` for what village `id` wants to build (as much as is still wanted).
func request_bring(id: String, item: String, count: int) -> void:
	if is_host:
		handle_bring(BuildingController.LOCAL_PLAYER_ID, id, item, count)
	else:
		_send(1, &"req_bring", [id, item, count])


## HOST. Returns "" or why not (REFUSED, "malformed").
func handle_bring(peer: int, id: Variant, item: Variant, count: Variant) -> String:
	if not id is String or not item is String or not count is int or count < 1:
		return "malformed"
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	var inv: Inventory = building.inventories.get(peer)
	var g: Dictionary = growth_of(id) if awake.has(id) else {}
	var why := ""
	var n := 0
	if g.is_empty() or not g.open or g.board == null:
		why = "no_need"
	elif not body is Node3D or not is_instance_valid(body) or inv == null or (body as Node3D).global_position.distance_to(Vector3(g.board) + Vector3(0.5, 0.5, 0.5)) > BOARD_REACH:
		why = "too_far"
	else:
		n = mini(mini(count, inv.count(item)), int(VillageGrowth.needs(g.n).get(item, 0)) - int(g.given.get(item, 0)))
		if int(VillageGrowth.needs(g.n).get(item, 0)) <= int(g.given.get(item, 0)):
			why = "no_need"
		elif n < 1:
			why = "not_enough"
	if why == "":
		var t := _town(id)
		inv.remove(item, n)
		t.given[item] = int(t.given.get(item, 0)) + n
		while (t.makers as Array).size() <= t.grown:
			t.makers.append({})
		var pid: String = id_for.call(peer) if id_for.is_valid() else ""
		if pid != "" and (t.makers[t.grown] as Dictionary).size() < MAX_HELPERS:
			t.makers[t.grown][pid] = true
		if pid != "" and (t.helpers.has(pid) or t.helpers.size() < MAX_HELPERS):
			t.helpers[pid] = _name(peer)
		_look(id)
	if peer == BuildingController.LOCAL_PLAYER_ID:
		brought.emit(why)
	else:
		_send(peer, &"bring_done", [why])
	return why


## HOST. The finished buildings that player `pid` helped with ("<village>/<building>"), for their booklet.
func grown_by(pid: String) -> Array:
	var out: Array = []
	for id: String in towns:
		for n in mini(towns[id].grown, (towns[id].makers as Array).size()):
			if towns[id].makers[n].has(pid):
				out.append("%s/%d" % [id, n])
	return out


# --- Saving -----------------------------------------------------------------------------------------

func to_save() -> Dictionary:
	var heard_of := {}
	for key: String in news:
		heard_of[key] = {"kind": news[key].kind, "at": [news[key].at.x, news[key].at.y]}
	var helped_ones := {}
	for id: String in towns:
		if towns[id].done > 0 or towns[id].built > 0 or towns[id].board != null:
			helped_ones[id] = (towns[id] as Dictionary).duplicate(true)
			var b: Variant = towns[id].board
			helped_ones[id].board = [b.x, b.y, b.z] if b is Vector3i else []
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
			towns[id].merge(_growth_from(t))


## The part of a saved town that says how it grew (S9-5); nothing yet for anything missing or malformed.
static func _growth_from(t: Dictionary) -> Dictionary:
	var out := {"grown": clampi(JsonUtil.int_or(t.get("grown"), 0), 0, VillageGrowth.steps().size()), "given": {}, "site": clampi(JsonUtil.int_or(t.get("site"), -1), -1, VillageGrowth.SITES - 1),
		"sites": [], "ready": 0.0, "board": null, "makers": []}
	if t.get("sites") is Array:
		for s: Variant in t.sites:
			var at := JsonUtil.int_or(s, -1)
			if at >= 0 and at < VillageGrowth.SITES and not at in out.sites:
				out.sites.append(at)
	out.grown = mini(out.grown, (out.sites as Array).size())
	(out.sites as Array).resize(out.grown)
	if out.site in out.sites or out.grown >= VillageGrowth.steps().size():
		out.site = -1
	if t.get("given") is Dictionary:
		var all := VillageGrowth.needs(out.grown)
		for item: String in all:
			var n := clampi(JsonUtil.int_or(t.given.get(item), 0), 0, all[item])
			if n > 0:
				out.given[item] = n
	var ready: Variant = t.get("ready")
	if (ready is float or ready is int) and is_finite(float(ready)):
		out.ready = float(ready)
	var b: Variant = t.get("board")
	if b is Array and b.size() == 3 and (b as Array).all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v))):
		out.board = Vector3i(int(b[0]), int(b[1]), int(b[2]))
	if t.get("makers") is Array:
		for m: Variant in (t.makers as Array).slice(0, VillageGrowth.steps().size()):
			var who := {}
			if m is Dictionary:
				for pid: Variant in m:
					if pid is String and who.size() < MAX_HELPERS:
						who[pid] = true
			out.makers.append(who)
	return out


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


@rpc("any_peer", "call_remote", "reliable")
func req_bring(id: Variant, item: Variant, count: Variant) -> void:
	var sender := _sender()
	if sender != 0:
		handle_bring(sender, id, item, count)


@rpc("authority", "call_remote", "reliable")
func bring_done(why: Variant) -> void:
	if why is String and (why == "" or REFUSED.has(why)):
		brought.emit(why)


@rpc("authority", "call_remote", "reliable")
func villages_now(states: Variant) -> void:
	if not states is Dictionary:
		return
	for id: Variant in states:
		var s: Variant = states[id]
		if id is String and s is Array and s.size() == 3 and s[0] is int and s[0] >= 0 and s[1] is bool and _is_growth(s[2]) and (asked.has(id) or asked.size() < MAX_TOWNS):
			_take(id, [s[0], s[1], s[2]])
	_mark()


static func _is_growth(g: Variant) -> bool:
	return g is Dictionary and g.get("n") is int and g.n >= 0 and g.n <= VillageGrowth.steps().size() and g.get("given") is Dictionary and g.get("open") is bool \
		and g.get("site") is int and g.site < VillageGrowth.SITES and (g.site < 0 or g.n < VillageGrowth.steps().size()) and g.get("sites") is Array \
		and (g.sites as Array).all(func(s: Variant) -> bool: return s is int and s >= 0 and s < VillageGrowth.SITES) and g.has("board") and (g.board == null or g.board is Vector3i)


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
