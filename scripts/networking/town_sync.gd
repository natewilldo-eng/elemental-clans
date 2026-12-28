class_name TownSync
extends Node
## S15-1 (docs/TOWNS.md): an old city whose square is mended comes alive. The HOST has a look at what players have built around it
## (TownLook, on a worker thread, a while after the last change), and brings somebody for it: a shopkeeper for the shop, a gardener for the
## garden, a neighbour for every spare bed in a proper house (TownFolk). One comes each morning, and whoever has come stays. What players
## built is never changed; the gardener only waters what is dry.
##
##   H -> C   town_now(id, {name, middle, folk: [[number, work, legs]], sees: what stands there}, who came just now or -1)
##
## Names, faces and lines follow from the seed; where they walk is found by the host, and sent.
## Saved as "towns": id -> [people].

## On every peer: somebody has come to live in a town.
signal came(text: String)

const CHECK_SECONDS := 1.0
## Looked at again so long after the last change, and no more often than that.
const CALM := 12.0
const APART := 30.0
const CHUNKS_AT_ONCE := 8
const CHECKS_APART := 8
const MAX_TOWNS := 32
const WATERS := 3.0
const HEART := "ruinwood/heart"
const CARD_NEAR := 9.0
const HOUSE_NEAR := 5.0

var is_host := true
var building: BuildingController
var npcs: NpcSync
var waystones: WaystoneSync
## Callable() -> float: the time now, in days.
var now: Callable
## HOST. Callable() -> Dictionary: the places that can be mended (Homecoming.places).
var places: Callable
## HOST. Callable() -> Array of Vector3i: the beds players sleep in.
var beds: Callable
var gives_light: Callable
## Optional (tests): Callable(peer, method, args) instead of RPCs.
var transport: Callable
## Every peer: id -> {name, middle: Vector3i, folk: [[n, work, legs]] (who is here), sees: {bridge, garden, shop: bool, homes: int, players: int,
## empty: [Vector3i], unready: [[Vector3i, what is missing]], bells: as TownLook.bells() has them}}.
var towns: Dictionary = {}
## HOST. id -> [TownFolk people], also those still on their way.
var folk: Dictionary = {}

var _world_seed := 0
var _since := 0.0
var _watering := 0.0
var _wait_checks := 0
var _clock := 0.0
## HOST. id -> {changed: when something last changed there (_clock), looked: when it was last looked at, soil: [cells]}.
var _watch: Dictionary = {}
## HOST. The look being taken: {id, look: TownLook, left: [chunk keys], task: int, out: Array}.
## People are put into the world one a frame (the game), or at once (tests).
var in_background := false
var _to_show: Dictionary = {}  # who -> Callable()
var _job: Dictionary = {}
var _kinds: PackedInt32Array


func setup(world_seed: int, p_building: BuildingController, p_npcs: NpcSync, host_mode: int, saved: Variant = null) -> void:
	_world_seed = world_seed
	building = p_building
	npcs = p_npcs
	is_host = host_mode == 1
	if not is_host:
		return
	load_saved(saved)
	if in_background:  # (every block there is, once: better while the world opens)
		_kinds = TownLook.kinds(gives_light)
	building.block_changed.connect(_on_block_changed)
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null:
		mm.peer_joined.connect(func(peer: int, _n: String) -> void:
			for id: String in towns:
				_send(peer, &"town_now", [id, towns[id], -1]))


func _process(delta: float) -> void:
	for key: String in _to_show:
		var next: Callable = _to_show[key]
		_to_show.erase(key)
		next.call()
		break
	if building == null or not is_host:
		return
	_clock += delta
	_gather()
	_since += delta
	_watering += delta
	if _watering >= WATERS:
		_watering = 0.0
		water()
	if _since >= CHECK_SECONDS:
		_since = 0.0
		tick()


func _exit_tree() -> void:
	if int(_job.get("task", -1)) >= 0:
		WorkerThreadPool.wait_for_task_completion(_job.task)
		_job = {}


# --- Host: having a look ----------------------------------------------------------------------------

## HOST. Which towns there are, whose turn it is to be looked at, and whether somebody's morning has come.
func tick() -> void:
	var known: Dictionary = places.call() if places.is_valid() else {}
	for key: String in known:
		if known[key].kind == HEART and known[key].mended:
			var id := key.get_slice("/", 0)
			if not _watch.has(id) and _watch.size() < MAX_TOWNS:
				_watch[id] = {"changed": -INF, "looked": -INF, "soil": [], "taken": [], "middle": Vector3i(known[key].at) + Vector3i.UP}
	var taken: Array = beds.call() if beds.is_valid() else []
	if _job.is_empty():
		for id: String in _watch:
			var w: Dictionary = _watch[id]
			if w.looked != -INF and w.taken != taken:  # (a player has made one of the beds their own)
				w.changed = _clock
			w.taken = taken
			if w.looked == -INF or w.changed >= w.looked and _clock - w.changed >= CALM and _clock - w.looked >= APART:
				_begin(id)
				break
	_wait_checks = maxi(_wait_checks - 1, 0)
	var t := _now()
	for id: String in folk:
		if not towns.has(id):
			continue  # (not looked at yet since the world was opened)
		for p: Dictionary in folk[id]:
			if not p.here and _wait_checks == 0 and t >= Homecoming.arrival(p.since):
				_arrive(id, p)
		var called := name_of(id)
		if called != towns[id].name:
			towns[id].name = called
			_tell(id, -1)


func _arrive(id: String, p: Dictionary) -> void:
	_wait_checks = CHECKS_APART
	p.here = true
	towns[id].folk.append([p.n, p.work, p.get("legs", []), p.get("lie", [])])
	_tell(id, p.n)


func _begin(id: String) -> void:
	if _kinds.is_empty():
		_kinds = TownLook.kinds(gives_light)
	var look := TownLook.new()
	look.world_seed = _world_seed
	look.kind = _kinds
	look.middle = _watch[id].middle
	_watch[id].looked = _clock
	var from := look.middle - Vector3i.ONE * TownLook.REACH
	var to := look.middle + Vector3i.ONE * TownLook.REACH
	var low := WorldEditLog.chunk_of(from)
	var high := WorldEditLog.chunk_of(to)
	var left := building.edit_log.chunk_keys().filter(func(k: Vector3i) -> bool:
		return k.x >= low.x and k.x <= high.x and k.y >= low.y and k.y <= high.y and k.z >= low.z and k.z <= high.z)
	_job = {"id": id, "look": look, "left": left, "task": -1, "out": []}


## HOST. Copies what has been changed there, some of it a frame; then has it looked over; then takes what was found.
func _gather() -> void:
	if _job.is_empty():
		return
	if _job.task < 0:
		var look: TownLook = _job.look
		for i in mini(CHUNKS_AT_ONCE, (_job.left as Array).size()):
			look.edits.merge(building.edit_log.chunk_edits(_job.left.pop_back()))
		if (_job.left as Array).is_empty():
			var taken: Array = beds.call() if beds.is_valid() else []
			var people: Array = folk.get(_job.id, [])
			_job.task = WorkerThreadPool.add_task(look_over.bind(look, taken, people.duplicate(true), _now(), TownFolk.data().neighbours, _job.out), false, "a town")
	elif WorkerThreadPool.is_task_completed(_job.task):
		finish()


## HOST. Waits for the look being taken, if there is one, and takes what it found.
func finish() -> void:
	while not _job.is_empty() and _job.task < 0:
		_gather()
	if _job.is_empty():
		return
	WorkerThreadPool.wait_for_task_completion(_job.task)
	var id: String = _job.id
	var found: Array = _job.out
	_job = {}
	if found.size() == 2:
		_take(id, found[0], found[1])


## Any thread. `out` gets what TownLook has seen, and the people, each with the "legs" of their day.
static func look_over(look: TownLook, taken: Array, people: Array, at: float, trades: Array, out: Array) -> void:
	var seen := look.survey(taken)
	var all := TownFolk.settle(people, seen, at, trades)
	for p: Dictionary in all:
		p["legs"] = TownFolk.ways(look, seen, p)
		p["lie"] = look.lie(p.bed) if p.bed != null else []
	out.append(seen)
	out.append(all)


func _take(id: String, seen: Dictionary, people: Array) -> void:
	# (Somebody may have arrived while it was looked over.)
	for p: Dictionary in people:
		for old: Dictionary in folk.get(id, []):
			if old.n == p.n:
				p.here = old.here
	folk[id] = people
	_watch[id].soil = seen.soil
	var sees := {"bridge": not (seen.bridge as Dictionary).is_empty(), "garden": not (seen.garden as Dictionary).is_empty(), "shop": not (seen.shop as Dictionary).is_empty(),
		"homes": (seen.homes as Array).size(), "players": seen.players, "empty": seen.vacant, "bells": seen.bells,
		"unready": (seen.unready as Array).slice(0, 12).map(func(u: Dictionary) -> Array: return [u.at, u.missing[0]])}
	var state := {"name": name_of(id), "middle": _watch[id].middle, "sees": sees,
		"folk": people.filter(func(p: Dictionary) -> bool: return p.here).map(func(p: Dictionary) -> Array: return [p.n, p.work, p.legs, p.lie])}
	if towns.get(id) != state:
		towns[id] = state
		_tell(id, -1)


func _on_block_changed(pos: Vector3i, old_id: int, new_id: int) -> void:
	for id: String in _watch:
		var off: Vector3i = pos - _watch[id].middle
		if maxi(absi(off.x), absi(off.z)) <= TownLook.REACH and not (_grows(old_id) and _grows(new_id)) and not (BlockLibrary.is_door(old_id) and BlockLibrary.is_door(new_id)):
			_watch[id].changed = _clock


## What changes by itself: no reason to look again.
static func _grows(id: int) -> bool:
	return Farming.is_crop(id) or Farming.is_farmland(id) or id in [TerrainGenerator.BERRY_BUSH, TerrainGenerator.RIPE_BERRY_BUSH, TerrainGenerator.DIRT, TerrainGenerator.GRASS]


## HOST. The gardener sees to one dry field in which something grows.
func water() -> void:
	for id: String in towns:
		if not towns[id].folk.any(func(p: Array) -> bool: return p[1] == "garden"):
			continue
		for cell: Vector3i in _watch.get(id, {}).get("soil", []):
			var above := building.block_at(cell + Vector3i.UP)
			if building.block_at(cell) == Farming.FARMLAND and Farming.is_crop(above) and not Farming.is_ripe(above):
				building.world_edit(cell, Farming.FARMLAND_WET)
				return


## HOST. /town: everybody who is on their way to a town is there now. How many came.
func hurry() -> int:
	var n := 0
	for id: String in folk:
		for p: Dictionary in folk[id]:
			if not p.here and towns.has(id):
				_arrive(id, p)
				n += 1
	return n


# --- Everybody --------------------------------------------------------------------------------------

## What town `id` is called: as the nearest waystone in it that has a name, or "".
func name_of(id: String) -> String:
	var best := ""
	var least := float(TownLook.REACH)
	if waystones != null and _watch.has(id):
		for cell: Vector3i in waystones.names:
			var far := Vector3(cell).distance_to(Vector3(_watch[id].middle))
			if far < least and waystones.names[cell] != "":
				least = far
				best = waystones.names[cell]
	return best


## What the town at the old square `id` (a landmark's id) is called now, or "" (then it is an old city like any other).
func title_of(id: String) -> String:
	return str(towns[id].name) if towns.has(id) else ""


signal changed

## S18-7: the page of town `id` in the booklet: {title, people: [[name, what they are and what they are like]], has: [[what, words, bool: done]]}.
func page(id: String) -> Dictionary:
	var t: Dictionary = towns[id]
	var people: Array = []
	for p: Array in t.folk:
		var them := TownFolk.person(_world_seed, id, Vector2i(t.middle.x, t.middle.z), p[0], p[1], "", [])
		var words := str(them.role).left(1).to_upper() + str(them.role).substr(1)
		if Strings.has("town.is_%s" % them.get("manner", "")):
			words += ". " + Strings.t("town.is_%s" % them.manner)
		if (p[3] as Array).is_empty():
			words += " " + Strings.t("town.no_bed")
		people.append([them.display_name, words])
	var has: Array = [[Strings.t("town.page.homes"), Strings.t("town.page.homes_words", {"n": t.sees.homes, "players": t.sees.players}), t.sees.homes > 0]]
	for what: String in ["shop", "garden", "bridge"]:
		has.append([Strings.t("town.%s_done" % what), Strings.t(("town.page.%s_yes" if t.sees[what] else "town.page.%s_no") % what), t.sees[what]])
	has.append([Strings.t("town.page.bells"), Strings.t("town.page.bells_yes" if not t.sees.bells.is_empty() else "town.page.bells_no"), not t.sees.bells.is_empty()])
	if not t.sees.empty.is_empty():
		has.append([Strings.t("town.page.empty"), Strings.t("town.page.empty_words", {"n": t.sees.empty.size()}), false])
	var wants := {}
	for u: Array in t.sees.unready:
		wants[u[1]] = int(wants.get(u[1], 0)) + 1
	for what: String in wants:
		has.append([Strings.t("town.page.unready"), Strings.t("town.page.unready_%s" % what, {"n": wants[what]}), false])
	return {"title": t.name if t.name != "" else Strings.t("goal.title.town"), "people": people, "has": has}


## Whoever `key` (NpcSync) is, if they live in a town: {id, n, work, place (for Trades)}, or {}.
func who(key: String) -> Dictionary:
	if not key.begins_with("town_"):
		return {}
	var id := key.trim_prefix("town_").get_slice(":", 0)
	if not towns.has(id):
		return {}
	for p: Array in towns[id].folk:
		if key == _key(id, p[0]):
			var m: Vector3i = towns[id].middle
			return {"id": "town_" + id, "n": p[0], "work": p[1], "place": {"id": "town_" + id, "center": Vector2i(m.x, m.z), "biome": "ruinwood"}}
	return {}


static func _key(id: String, n: int) -> String:
	return "town_%s:person%d" % [id, n]


## Puts the people of town `id` where they belong.
func _show(id: String) -> void:
	changed.emit()
	if npcs == null:
		return
	var t: Dictionary = towns[id]
	var stands: Array = ["square"] + ["bridge", "garden", "shop"].filter(func(w: String) -> bool: return t.sees[w])
	for p: Array in t.folk:
		var r := TownFolk.route(p[2])
		if r != null and in_background:  # one a frame: a person takes some milliseconds to make (S18-1)
			_to_show[_key(id, p[0])] = _settle.bind(id, p, stands)
		elif r != null:
			_settle(id, p, stands)


func _settle(id: String, p: Array, stands: Array) -> void:
	var t: Dictionary = towns[id]
	npcs.settle(_key(id, p[0]), TownFolk.person(_world_seed, id, Vector2i(t.middle.x, t.middle.z), p[0], p[1], t.name if t.name != "" else Strings.t("town.unnamed"), stands), TownFolk.route(p[2]), p[3])


func _tell(id: String, newest: int) -> void:
	for peer: int in building.inventories:
		if peer != BuildingController.LOCAL_PLAYER_ID:
			_send(peer, &"town_now", [id, towns[id], newest])
	_show(id)
	_greet(id, newest)


func _greet(id: String, newest: int) -> void:
	if newest < 0:
		return
	for p: Array in towns[id].folk:
		if p[0] == newest:
			var them := TownFolk.person(_world_seed, id, Vector2i(towns[id].middle.x, towns[id].middle.z), newest, p[1], "", [])
			came.emit(Strings.t("town.came_%s" % (p[1] if p[1] in ["shop", "garden"] else "home"),
				{"name": them.display_name, "role": them.role, "town": towns[id].name if towns[id].name != "" else Strings.t("town.unnamed")}))


## What is to do in a town where `at` is (GoalCard), or {}: at the house that wants something, or in the square.
func goals_at(at: Vector3) -> Dictionary:
	for id: String in towns:
		var t: Dictionary = towns[id]
		var title: String = t.name if t.name != "" else Strings.t("goal.title.town")
		for u: Array in t.sees.unready:
			if at.distance_to(Vector3(u[0])) < HOUSE_NEAR:
				return {"title": title, "lines": [{"text": Strings.t("town.unready_%s" % u[1]), "done": false}]}
		for cell: Vector3i in t.sees.empty:
			if at.distance_to(Vector3(cell)) < HOUSE_NEAR:
				return {"title": title, "lines": [{"text": Strings.t("town.empty"), "done": false}]}
		if at.distance_to(Vector3(t.middle)) < CARD_NEAR:
			var lines: Array = [{"text": Strings.t("town.homes" if t.sees.homes < 3 else "town.homes_done", {"n": t.sees.homes}), "done": t.sees.homes >= 3}]
			for what: String in ["shop", "garden", "bridge"]:
				lines.append({"text": Strings.t(("town.%s_done" if t.sees[what] else "town.%s") % what), "done": t.sees[what]})
			return {"title": title, "lines": lines}
	return {}


# --- Saving -----------------------------------------------------------------------------------------

func to_save() -> Dictionary:
	var out := {}
	for id: String in folk:
		out[id] = (folk[id] as Array).map(func(p: Dictionary) -> Dictionary:
			return {"n": p.n, "work": p.work, "bed": [p.bed.x, p.bed.y, p.bed.z] if p.bed is Vector3i else [], "since": p.since, "here": p.here})
	return out


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	folk = {}
	if not d is Dictionary:
		return
	for id: Variant in d:
		if not id is String or (id as String).length() > 24 or not d[id] is Array or folk.size() >= MAX_TOWNS:
			continue
		var people: Array = []
		var numbers := {}
		for p: Variant in d[id]:
			if not p is Dictionary or not p.get("work") is String or people.size() >= TownFolk.MOST:
				continue
			var n := JsonUtil.int_or(p.get("n"), -1)
			var since: Variant = p.get("since")
			var bed: Variant = p.get("bed")
			if n < 0 or n > 99 or numbers.has(n) or not (since is float or since is int) or not is_finite(float(since)) or not is_work(p.work):
				continue
			numbers[n] = true
			people.append({"n": n, "work": p.work, "since": float(since), "here": p.get("here") == true,
				"bed": Vector3i(JsonUtil.int_or(bed[0], 0), JsonUtil.int_or(bed[1], 0), JsonUtil.int_or(bed[2], 0)) if bed is Array and bed.size() == 3 else null})
		folk[id] = people


static func is_work(work: String) -> bool:
	return work in ["shop", "garden"] or work in (TownFolk.data().neighbours as Array)


# --- RPCs -------------------------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func town_now(id: Variant, state: Variant, newest: Variant) -> void:
	if is_host and building != null or not id is String or (id as String).length() > 24 or not newest is int or not _is_state(state):
		return
	if not towns.has(id) and towns.size() >= MAX_TOWNS:
		return
	towns[id] = state
	if building != null:
		_show(id)
		_greet(id, newest)


static func _is_bed(b: Variant) -> bool:
	return b is Array and (b.is_empty() or b.size() == 2 and b.all(func(v: Variant) -> bool: return v is Vector3 and v.is_finite()))


static func _is_bells(b: Variant) -> bool:
	return b is Array and (b.is_empty() or b.size() == 1 + BellChase.BELLS and b[0] is Vector3i and b.slice(1).all(func(e: Variant) -> bool:
		return e is Array and e.size() == 4 and e.all(func(v: Variant) -> bool: return v is Vector3 and v.is_finite())))


## S18-6: the towns in which bells hang, as ThiefSync.awake has the villages: id -> {origin, layout}.
func with_bells() -> Dictionary:
	var out := {}
	for id: String in towns:
		var b: Array = towns[id].sees.bells
		if b.is_empty():
			continue
		var roofs: Array[Vector3] = []
		var spots: Array[Vector3] = []
		var hooks: Array = []
		for e: Array in b.slice(1):
			roofs.append(e[0])
			spots.append(e[1])
			hooks.append([e[2], e[3]])
		out["town_" + id] = {"origin": b[0], "layout": {"roofs": roofs, "spots": spots, "hooks": hooks}}
	return out


static func _is_state(d: Variant) -> bool:
	if not d is Dictionary or not d.get("name") is String or not d.get("middle") is Vector3i or not d.get("folk") is Array or not d.get("sees") is Dictionary:
		return false
	var s: Dictionary = d.sees
	if not s.get("bridge") is bool or not s.get("garden") is bool or not s.get("shop") is bool or not s.get("homes") is int or not s.get("players") is int \
			or not s.get("empty") is Array or not s.get("unready") is Array or not _is_bells(s.get("bells")):
		return false
	for p: Variant in d.folk:
		if not p is Array or p.size() != 4 or not _is_bed(p[3]) or not p[0] is int or p[0] < 0 or p[0] > 99 or not p[1] is String or not is_work(p[1]) or not p[2] is Array:
			return false
	return s.empty.all(func(c: Variant) -> bool: return c is Vector3i) and s.unready.all(func(u: Variant) -> bool:
		return u is Array and u.size() == 2 and u[0] is Vector3i and u[1] in ["roof", "walls", "light"])


func _now() -> float:
	return now.call() if now.is_valid() else 0.0


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
