class_name Homecoming
extends Node
## S5-32: people come back to places that players mend. When a lighthouse's lamp is lit, the old bridge is whole
## again or the library is repaired, somebody hears of it, and one of the next mornings they are there to look after it
## (data/npcs/returning/people.json). Whoever has come stays for good: if the lamp goes dark or the bridge
## breaks, they wait there and say what is needed, so nobody can undo what others have done.
##
## The HOST decides who has come and saves it ("folk"). Names, looks and lines follow from the seed, where they
## stand from the shared clock (NpcRoute), and whether the place is mended from the world's own blocks
## (StructureSync), so only the keys are sent:
##
##   H -> C   folk_here(keys, came)     every place somebody has come back to; `came`: the one just now, or ""
##
## Keys are StructureSync's ("lighthouse/lamp", "bridge_ruin/deck"). The world adds this node (named
## "Homecoming") from its first frame and calls setup() later.

## Emitted on every peer when somebody has just come back, with the text to show.
signal came_back(text: String)

const PATH := "res://data/npcs/returning/people.json"
const CHECK_SECONDS := 1.0
## They come at this hour, on the first morning at least this many days after the place was mended.
const ARRIVE_HOUR := 8.0
const TRAVEL_DAYS := 0.4
## Two arrivals on one morning are this many checks (seconds) apart, so that both messages can be read.
const CHECKS_APART := 8
const MAX_PLACES := 256
const MAX_KEY := 64

static var _data: Dictionary = {}

var is_host := true
## HOST. key -> {since: float (when it was mended, in days), here: bool, lanterns: bool (hung already)}.
var folk: Dictionary = {}
## Every peer: the places somebody has come back to (key -> true).
var here: Dictionary = {}
## Callable() -> Dictionary: more such places, in the same form (SpringSync). Optional.
var more: Callable
## Callable() -> float: the time now, in days (DayClock.day + hour / 24).
var now: Callable
## Optional (tests), as in HealthSync.
var transport: Callable

var _world_seed := 0
var _structures: StructureSync
var _npcs: NpcSync
var _building: BuildingController
var _shown: Dictionary = {}  # key -> [mended, changes] of the place when its people were last placed
var _books: Dictionary = {}  # key -> the books they brought (MultiMeshInstance3D)
var _since_check := 0.0
var _wait_checks := 0


## People are put into the world one a frame (the game: one takes some milliseconds to make), or at once (tests).
var in_background := false
var _to_show: Array[Callable] = []


## `saved`: to_save()'s data (host).
func setup(world_seed: int, structures: StructureSync, npcs: NpcSync, building: BuildingController, host_mode: int, saved: Variant = null) -> void:
	_world_seed = world_seed
	_structures = structures
	_npcs = npcs
	_building = building
	is_host = host_mode == 1
	if is_host:
		load_saved(saved)
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			mm.peer_joined.connect(func(id: int, _n: String) -> void: _send(id, &"folk_here", [here.keys(), ""]))
	refresh()


func _process(delta: float) -> void:
	if not _to_show.is_empty():
		(_to_show.pop_front() as Callable).call()
	_since_check += delta
	if _since_check < CHECK_SECONDS or _structures == null:
		return
	_since_check = 0.0
	if is_host:
		tick()
	refresh()


## When people come to a place mended at `since` (both in days).
static func arrival(since: float) -> float:
	return ceilf(since + TRAVEL_DAYS - ARRIVE_HOUR / 24.0) + ARRIVE_HOUR / 24.0


## The places here that can be mended: key -> {kind (structure id), at: Vector3i, along_x, mended, changes (goes up
## when a building is built at, so its people look again where they can walk)}.
func places() -> Dictionary:
	var out := {}
	for key: String in _structures.lamps:
		var l: Dictionary = _structures.lamps[key]
		if l.has("small"):
			continue
		out[key] = {"kind": l.kind, "at": l.cell, "along_x": l.along_x, "mended": l.lit, "changes": 0}
	for key: String in _structures.rebuilds:
		var r: Dictionary = _structures.rebuilds[key]
		out[key] = {"kind": r.kind, "at": r.note_cell, "along_x": r.along_x, "mended": r.done, "changes": 0}
	for key: String in _structures.repairs:
		var b: Dictionary = _structures.repairs[key]
		out[key] = {"kind": b.kind, "at": b.cell, "along_x": b.along_x, "mended": b.done, "changes": b.changes}
	if more.is_valid():
		out.merge(more.call())
	return out


## HOST. Notices what has been mended, and brings the people whose morning has come.
func tick() -> void:
	var t: float = now.call() if now.is_valid() else 0.0
	var known := places()
	_wait_checks = maxi(_wait_checks - 1, 0)
	for key: String in known:
		if known[key].mended and not folk.has(key) and folk.size() < MAX_PLACES and not template(known[key].kind).is_empty():
			folk[key] = {"since": t, "here": false, "lanterns": false}
	for key: String in folk:
		var f: Dictionary = folk[key]
		if not known.has(key):
			continue  # (nobody has been near it since the world was opened: they come once somebody is)
		if not f.here and known[key].mended and t >= arrival(f.since) and _wait_checks == 0:
			_wait_checks = CHECKS_APART
			f.here = true
			here[key] = true
			for id in _clients():
				_send(id, &"folk_here", [here.keys(), key])
			came_back.emit(came_text(key))
		if f.here and not f.lanterns:
			f.lanterns = true
			_hang_lanterns(known[key])


## Puts the people of every place somebody has come back to where they belong, as far as it is known here.
func refresh() -> void:
	if _structures == null or _npcs == null:
		return
	var known := places()
	_room.clear()
	for key: String in here:
		if not known.has(key) or _shown.get(key) == [known[key].mended, known[key].changes]:
			continue
		var p: Dictionary = known[key]
		_shown[key] = [p.mended, p.changes]
		var t := template(p.kind)
		var who := people(_world_seed, p.at, t, p.mended)
		for i in who.size():
			var put := func() -> void: _npcs.settle("%s:%d" % [key, i], who[i], _way(t.people[i], p))
			if in_background:
				_to_show.append(put)
			else:
				put.call()
		_show_books(key, p, t.get("books", []), str(t.get("tales", "")))


## What everyone is told when somebody comes back to `key`.
func came_text(key: String) -> String:
	var p: Dictionary = places().get(key, {})
	if p.is_empty():
		return Strings.t("homecoming.somewhere")
	var t := template(p.kind)
	var who := people(_world_seed, p.at, t, true)
	return Strings.t(str(t.came), {"name": who[0].display_name, "other": who[-1].display_name})


# --- Who they are ---

static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary:
			_data = d
		else:
			push_error("Homecoming: cannot read %s" % PATH)
	return _data


## The people.json entry for structure `kind`, or {}.
static func template(kind: String) -> Dictionary:
	for name: String in data():
		var t: Variant = data()[name]
		if t is Dictionary and kind in t.places:
			return t
	return {}


## The people for the place at `at`, as NPC dictionaries (like VillagePeople.people): the same on every PC.
static func people(world_seed: int, at: Vector3i, t: Dictionary, mended: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := VillagePeople.data()
	var c := Vector2i(at.x, at.z)
	var taken: Array[String] = []
	var names: Array[String] = []
	for i in (t.people as Array).size():
		names.append("%s %s" % [VillagePeople._untaken(d.given, taken, world_seed, c, 900 + i * 20), VillagePeople._pick(d.family, world_seed, c, 901 + i * 20)])
	for i in names.size():
		var one: Dictionary = t.people[i]
		var k := 902 + i * 20
		var words := {"name": names[i], "role": one.role, "other": names[(i + 1) % names.size()].get_slice(" ", 0),
			"trait": VillagePeople._pick(d.traits, world_seed, c, k)}
		var lines := {}
		var from: Dictionary = one.mended if mended else one.broken
		for situation: String in ["greet", "chat", "farewell"]:
			lines[situation] = (from[situation] as Array).map(func(l: String) -> String: return l.format(words))
		var knowledge: Array = (one.knowledge as Array).map(func(l: String) -> String: return l.format(words))
		knowledge.append(str(from.chat[0]).format(words))
		knowledge.append("Right now the place you look after is whole and working." if mended else "Right now the place you look after needs mending again. You are patient about it.")
		out.append({
			"id": "returning_%d_%d_%d" % [c.x, c.y, i],
			"display_name": names[i],
			"role": one.role,
			"default_emotion": one.emotion,
			"persona_prompt": str(one.persona).format(words),
			"knowledge": knowledge,
			"fallback_lines": lines,
			"location": t.location,
			"look": VillagePeople.with_figure({"skin": VillagePeople._pick(VillagePeople.SKINS, world_seed, c, k + 1), "hair": VillagePeople._pick(VillagePeople.HAIRS, world_seed, c, k + 2),
				"tunic": VillagePeople._pick(VillagePeople.CLOTHS, world_seed, c, k + 3), "cloak": (VillagePeople._pick(VillagePeople.CLOTHS, world_seed, c, k + 4) as Color).darkened(0.3),
				"trousers": VillagePeople._pick(VillagePeople.DARKS, world_seed, c, k + 5), "boots": Color(0.24, 0.17, 0.12)}, names[i].get_slice(" ", 0), world_seed, c, 5000 + i * 10),
		})
	return out


## The daily walk of `person` (from people.json) at place `p` (places()): where they wait while it is broken.
static func route(person: Dictionary, p: Dictionary) -> NpcRoute:
	var legs: Array = person.route
	if not p.mended and person.has("wait"):
		legs = [{"leave": 0.0, "path": [person.wait, person.wait]}]
	var turned := legs.map(func(leg: Dictionary) -> Dictionary:
		return {"leave": leg.leave, "path": (leg.path as Array).map(func(at: Array) -> Array: return at if p.along_x else [at[2], at[1], at[0]])})
	return NpcRoute.from_marker({"route": turned}, Vector3(p.at) + Vector3(0.5, 0, 0.5))


## Their route, or, where players have built in its way, their "short" one, or the first of their "spots" with room to stand.
func _way(person: Dictionary, p: Dictionary) -> NpcRoute:
	var usual := route(person, p)
	if not person.has("spots") or _building == null or _is_clear(usual):
		return usual
	if person.has("short"):
		var short := route({"route": person.short}, p)
		if _is_clear(short):
			return short
	var last: NpcRoute = usual
	for at: Array in person.spots:
		var still: Array = at if p.along_x else [at[2], at[1], at[0]]
		last = NpcRoute.from_marker({"route": [{"leave": 0.0, "path": [still, still]}]}, Vector3(p.at) + Vector3(0.5, 0, 0.5))
		if _is_clear(last):
			break
	return last


## Cells already looked at in this refresh (cell -> true if there is room): rounds share their stairs.
var _room := {}

## True if there is room for a person all along `r` (they open doors), and a floor, or a step just below it.
func _is_clear(r: NpcRoute) -> bool:
	for leg: Dictionary in r.legs:
		var path: Array[Vector3] = leg.path
		for i in range(1, path.size()):
			var steps := maxi(1, ceili(path[i].distance_to(path[i - 1]) * 2.0))
			for k in steps + 1:
				var cell := Vector3i(path[i - 1].lerp(path[i], float(k) / steps).floor())
				if not _room.has(cell):
					_room[cell] = _has_room(cell)
				if not _room[cell]:
					return false
	return true


func _has_room(cell: Vector3i) -> bool:
	for up in 2:
		var id := _building.block_at(cell + Vector3i(0, up, 0))
		if not BlockLibrary.walk_through(id) and not BlockLibrary.is_door(id):
			return false
	return BuildingController.is_solid(_building.block_at(cell + Vector3i.DOWN)) \
			or BuildingController.is_solid(_building.block_at(cell + Vector3i(0, -2, 0)))


## The books they brought, standing on the old shelves wherever those are still there and empty. Two in each cell
## can be read (strings <tales>.1.title, .text and so on: the same book always on the same shelf).
func _show_books(key: String, p: Dictionary, cells: Array, tales: String) -> void:
	if _books.has(key):
		(_books[key] as Node).queue_free()
		_books.erase(key)
	var books: Array[Array] = []  # [Transform3D, Color]
	var readable: Array[Dictionary] = []
	for n in cells.size():
		var c: Array = cells[n]
		var cell: Vector3i = p.at + (Vector3i(int(c[0]), int(c[1]), int(c[2])) if p.along_x else Vector3i(int(c[2]), int(c[1]), int(c[0])))
		if _building == null or _building.block_at(cell) != TerrainGenerator.AIR or _building.block_at(cell + Vector3i.DOWN) != BlockLibrary.PLANKS:
			continue
		for half in 2:
			var tale := "%s.%d" % [tales, n * 2 + half + 1]
			readable.append({"id": tale, "center": Vector3(cell) + Vector3(0.25 + 0.5 * half, 0.3, 0.5), "title": tale + ".title", "text": tale + ".text"})
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([_world_seed, cell])
		var x := 0.04
		while x < 0.86:
			var size := Vector3(rng.randf_range(0.08, 0.15), rng.randf_range(0.45, 0.75), rng.randf_range(0.5, 0.65))
			var cloth: Color = VillagePeople.CLOTHS[rng.randi_range(0, VillagePeople.CLOTHS.size() - 1)]
			if rng.randf() > 0.12:  # (a gap here and there)
				books.append([Transform3D(Basis.from_scale(size), Vector3(cell) + Vector3(x + size.x * 0.5, size.y * 0.5, 0.5)), cloth.darkened(rng.randf_range(0.0, 0.35))])
			x += size.x + 0.012
	if tales != "":
		_structures.set_books(key, readable)
	if books.is_empty():
		return
	var mesh := BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = books.size()
	for i in books.size():
		mm.set_instance_transform(i, books[i][0])
		mm.set_instance_color(i, books[i][1])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.visibility_range_end = 60.0
	_books[key] = node
	add_child(node)


## HOST. The lanterns they bring: only into empty air, on something solid.
func _hang_lanterns(p: Dictionary) -> void:
	if _building == null:
		return
	for at: Array in template(p.kind).get("lanterns", []):
		var cell: Vector3i = p.at + (Vector3i(int(at[0]), int(at[1]), int(at[2])) if p.along_x else Vector3i(int(at[2]), int(at[1]), int(at[0])))
		if _building.block_at(cell) == TerrainGenerator.AIR and BuildingController.is_solid(_building.block_at(cell + Vector3i.DOWN)):
			_building.world_edit(cell, BlockLibrary.LANTERN)


# --- Saving ---

func to_save() -> Dictionary:
	return folk.duplicate(true)


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	folk = {}
	here = {}
	if not d is Dictionary:
		return
	for key: Variant in d:
		var f: Variant = d[key]
		if not key is String or (key as String).length() > MAX_KEY or not f is Dictionary or folk.size() >= MAX_PLACES:
			continue
		var since: Variant = f.get("since")
		if not (since is float or since is int) or not is_finite(float(since)):
			continue
		folk[key] = {"since": float(since), "here": f.get("here") == true, "lanterns": f.get("lanterns") == true}
		if folk[key].here:
			here[key] = true


# --- RPCs ---

## H -> C.
@rpc("authority", "call_remote", "reliable")
func folk_here(keys: Variant, came: Variant) -> void:
	if is_host and _structures != null or not keys is Array or not came is String:
		return
	for key: Variant in (keys as Array).slice(0, MAX_PLACES):
		if key is String and (key as String).length() <= MAX_KEY:
			here[key] = true
	refresh()
	if came != "" and _structures != null:
		came_back.emit(came_text(came))


func _clients() -> Array:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return mm.players.keys().filter(func(id: int) -> bool: return id != BuildingController.LOCAL_PLAYER_ID) if mm != null else []


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
