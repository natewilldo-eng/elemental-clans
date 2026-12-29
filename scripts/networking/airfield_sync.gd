class_name AirfieldSync
extends Node3D
## S20-3: Larkfield (docs/AIRFIELD.md): a paper plane by home, the abandoned airfield it leads to (Airfield), its people, and the three jobs
## that open its hangars. Nothing depends on it: a paper plane nobody reads waits.
##
## The HOST chooses the place (once, on the morning the paper plane comes), adds the buildings as world edits, and keeps how far it has got
## (saved as "airfield"). Everything else each peer works out from the seed and the place.
##
##   C -> H   req_field()                    my world is ready
##   C -> H   req_field_read()               I have opened the paper plane
##   C -> H   req_field_hold(what)           I hold this (DEVICES: a winch or a brake); a few times a second for as long as I do
##   C -> H   req_field_use(what)            one turn of a drum, one blow at a pin
##   H -> C   field_state(state, what)       as state(); `what` has just happened (EVENTS), "" for nothing
##   H -> C   field_post(village, line, mine)   a letter has come down in that village (S20-6); mine: from the plane you sit in
##   H -> C   field_work(work)               how the winches, drums, brakes and pins stand, while somebody is at them

signal changed(what: String)
signal told(text: String)
## S20-6: letters have come down at `at` (the player here may see them fall).
signal posted(at: Vector3)

const LETTER := "airfield/letter"
const EVENTS: Array[String] = ["", "letter", "read", "door", "mast", "wires", "anchor", "home:door", "home:mast", "home:wires", "won"]
const DEVICES: Array[String] = ["winch_left", "winch_right", "drum_0", "drum_1", "drum_2", "drum_3", "brake_0", "brake_1", "brake_2", "pin_0", "pin_1", "pin_2"]
## In `raised`: the trees have been felled.
const TREES := "trees"
const HATTIE := "airfield:hattie"
const HELD_FOR := 0.45
const REACH := 4.2
## Whoever is this near counts as there to help.
const HELPERS := 40.0
const WORK_SECONDS := 0.12
const CHECK_SECONDS := 1.0
const HOME_UNSEEN := 18.0
## S20-6: a plane this near a village's middle, and no higher than this over its ground, drops its letters; and after so many days it has more.
const POST_NEAR := 46.0
const POST_LOW := 48.0
const POST_DAYS := 4.0
const POST_FAR := 1400.0
const POST_THANKS := {"iron_ingot": 1, "berries": 3}
const LETTERS_KEPT := 400
const GOAL_NEAR := 16.0
## So many edits in one step while it is being built.
const EDITS := 120
## It comes this many days into a world where the first story has not begun either.
const LATEST_DAY := 10.0

var is_host := true
var world_seed := 0
var building: BuildingController
var structures: StructureSync
var npcs: NpcSync
var story: StorySync
var planes: PlaneFleet
## Callable() -> Dictionary: peer -> Node3D; Callable() -> float: the time now in days; Callable() -> Vector3: where the player here stands.
var bodies: Callable
var now: Callable
var me: Callable
## HOST. Callable() -> Array of Vector3 (x, z, radius): what it must keep away from.
var avoid: Callable
## Optional (tests).
var transport: Callable
var in_background := false

# What is shared and saved.
var at: Variant = null  # Vector2i
var turn := 0
var letter: Variant = null  # Vector3i
var read := false
var jobs: Array[String] = []
var freed: Array[int] = []  # anchors
var homes: Array[String] = []
var won := false
## S20-6: village id -> the day (Callable `now`) of its last letter.
var letters: Dictionary = {}
## HOST. S20-5: when the Sky Baron was last here (days).
var vane_last := -1000.0
## HOST. Pieces that stand; when the paper plane comes.
var raised: Array[String] = []
var due := -1.0

## Airfield.plan(), once it is known here.
var field: Dictionary = {}

# How the jobs stand (every peer; the host decides).
var wound: Array[float] = [0.0, 0.0]
var drums: Array[int] = [0, 0, 0, 0]
var brakes: Array[float] = [0.0, 0.0, 0.0]  # seconds each still holds
var blows: Array[int] = [0, 0, 0]
## Which are held just now (device -> true): only for how they look.
var held: Dictionary = {}

var _holds: Dictionary = {}  # HOST. device -> {peer: seconds left}
var _edits: Array = []
var _task := -1
var _stop := {"now": false}
var _result: Dictionary = {}
var _asked := ""
var _none := false
var _since := 0.0
var _since_work := 0.0
var _busy := false
var _heard: Dictionary = {}
var _post: Node3D
var _thanks := Thanks.new()
var _next_village: Variant = null
var _next_at := -10.0


func setup(p_seed: int, p_building: BuildingController, p_structures: StructureSync, p_npcs: NpcSync, host_mode: int, saved: Variant = null) -> void:
	world_seed = p_seed
	building = p_building
	_thanks.building = p_building
	structures = p_structures
	npcs = p_npcs
	is_host = host_mode == 1
	if is_host:
		var before := npcs.say_instead
		npcs.say_instead = func(peer: int, key: String, situation: String) -> String:
			return line_for(peer, key) if key.begins_with("airfield:") else (str(before.call(peer, key, situation)) if before.is_valid() else "")
		load_saved(saved)
	else:
		_send(1, &"req_field", [])


func _exit_tree() -> void:
	_stop.now = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _process(delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_done()
	if is_host and building != null:
		_build_on()
		_since += delta
		if _since >= CHECK_SECONDS:
			_since = 0.0
			tick()
		work(delta)


# --- Host: choosing and building --------------------------------------------------------------------

## HOST. Once a second.
func tick() -> void:
	if at == null:
		if _none or _task >= 0 or not now.is_valid():
			return
		var t := float(now.call())
		var begun: bool = story == null or story.lit.has(SilentValley.DOORSTEP)
		if due < 0.0 and (begun or t >= LATEST_DAY):
			due = StorySync.letter_time(t)
		elif due >= 0.0 and t >= due:
			begin()
		return
	if field.is_empty() or not _edits.is_empty():
		return
	if won and planes != null:
		_drop_letters()
	_thanks.building = building
	_thanks.tick()
	for job in jobs:
		if not homes.has(job) and _nobody_near(Airfield.spot(field, _home_of(job)[0], _home_of(job)[1]), HOME_UNSEEN):
			homes.append(job)
			_tell_all("home:" + job)
			refresh()


## HOST. Chooses the place (and then the paper plane is there).
func begin() -> void:
	if at != null or _task >= 0:
		return
	var cells: Array = []
	for key: Variant in building.edit_log.chunk_keys():
		cells.append_array(building.edit_log.chunk_edits(key).keys())
	var near: Array = avoid.call() if avoid.is_valid() else []
	var from: Variant = story.home.call() if story != null and story.home.is_valid() else null
	var home := Vector2i(roundi(from.x), roundi(from.z)) if from is Vector3 else Vector2i.ZERO
	_work_on("choose", func(s: int, stop: Dictionary, out: Dictionary) -> void:
		out["place"] = Airfield.choose(s, cells, near, stop, home)
		if not (out.place as Dictionary).is_empty():
			out["plan"] = Airfield.plan(s, out.place.at, out.place.turn)
			out["trees"] = Airfield.trees(s, out.place.at, out.place.turn))


func _work_on(what: String, job: Callable) -> void:
	_asked = what
	_result = {}
	var out := _result
	var s := world_seed
	var stop := _stop
	if in_background:
		_task = WorkerThreadPool.add_task(func() -> void: job.call(s, stop, out), false, "the airfield")
	else:
		job.call(s, stop, out)
		_done()


func _done() -> void:
	if _asked == "choose":
		if (_result.get("place", {}) as Dictionary).is_empty():
			_none = true
			return
		at = _result.place.at
		turn = _result.place.turn
		letter = story.letter_spot(3) if story != null else Vector3i(at.x, int(_result.plan.y) + 1, at.y)
		_take_plan(_result.plan)
		_tell_all("letter")
	else:
		_take_plan(_result.plan)


func _take_plan(p: Dictionary) -> void:
	field = p
	if is_host:
		if not raised.has(TREES):
			for cell: Vector3i in _result.get("trees", []):
				_edits.append([cell, TerrainGenerator.AIR])
			_edits.append(TREES)
		for key: String in field.pieces:
			if not raised.has(key):
				_raise(key)
		_place_planes()
	for key: String in field.pieces:
		structures.add_placement(field.pieces[key])
	refresh()
	changed.emit("")


## HOST. Queues what piece `key` is made of.
func _raise(key: String) -> void:
	var p: StructurePlacer.Placement = field.pieces[key]
	for step: Array in VillageGrowth.clearing(p.structure, p.origin, building.made_at) + VillageGrowth.raising(p.structure, p.origin, building.made_at):
		_edits.append(step)
	_edits.append(key)


## HOST. Builds on: some of what is queued.
func _build_on(most := EDITS) -> void:
	var n := 0
	while n < most and not _edits.is_empty():
		var step: Variant = _edits.pop_front()
		if step is String:
			raised.append(step)
			if jobs.has((step as String).trim_prefix("hangar_")):
				_open(step.trim_prefix("hangar_"))
		elif building.block_at(step[0]) != step[1]:
			building.world_edit(step[0], step[1])
			n += 1


func _place_planes() -> void:
	if planes == null:
		return
	for i in Airfield.PLANES.size():
		var p := planes.plane(i)
		var job: String = Airfield.PLANES[i][2]
		var spot := Airfield.plane_spot(field, i)
		p.locked = func() -> bool: return job != "" and not jobs.has(job) and p.motion.pos.distance_to(spot.pos) < 3.0
		p.place_at(spot.pos, spot.yaw)
		p.flight().ceiling = _ceiling


## Nobody flies through the kites.
func _ceiling(pos: Vector3) -> float:
	if jobs.has("wires") or field.is_empty() or Vector2(pos.x, pos.z).distance_to(field.center) > 120.0:
		return INF
	return float(field.y) + Airfield.UNDER_KITES


func _nobody_near(spot: Vector3, far: float) -> bool:
	return people_near(spot, far) == 0


func people_near(spot: Vector3, far: float) -> int:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	return all.values().filter(func(b: Variant) -> bool: return is_instance_valid(b) and (b as Node3D).global_position.distance_to(spot) < far).size()


# --- Host: the three jobs -----------------------------------------------------------------------------

## The middle of device `what`, or null.
func device(what: String) -> Variant:
	if field.is_empty() or not DEVICES.has(what):
		return null
	var n := int(what.right(1))
	if what.begins_with("winch"):
		return Airfield.spot(field, "hangar_door", what.trim_prefix("winch_")) + _front() * 1.0 + Vector3(0, 1.0, 0)
	if what.begins_with("drum"):
		return Airfield.spot(field, "hut", str(n)) + Vector3(0, 0.9, 0)
	return Airfield.spot(field, "anchor_%d" % n, what.left(-2)) + Vector3(0, 0.7, 0)


## Which way the hangars look.
func _front() -> Vector3:
	var f := Airfield.out(Vector2i.ZERO, turn, 0, 1)
	return Vector3(f.x, 0, f.y)


## Whether `what` still has something to do.
func in_use(what: String) -> bool:
	if what.begins_with("winch"):
		return not jobs.has("door")
	if what.begins_with("drum"):
		return not jobs.has("mast")
	return not freed.has(int(what.right(1)))


func _may(peer: int, what: Variant) -> bool:
	if not is_host or not what is String or not DEVICES.has(what) or field.is_empty() or not in_use(what):
		return false
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	return body is Node3D and is_instance_valid(body) and ((body as Node3D).global_position + Vector3(0, 1, 0)).distance_to(device(what)) <= REACH + 1.0


## HOST. `peer` holds device `what`, for a moment more. One thing at a time.
func handle_hold(peer: int, what: Variant) -> bool:
	if not _may(peer, what) or not ((what as String).begins_with("winch") or (what as String).begins_with("brake")):
		return false
	for other: String in _holds:
		(_holds[other] as Dictionary).erase(peer)
	if not _holds.has(what):
		_holds[what] = {}
	_holds[what][peer] = HELD_FOR
	return true


## HOST. `peer` turns a drum, or strikes a pin.
func handle_use(peer: int, what: Variant) -> bool:
	if not _may(peer, what):
		return false
	var n := int((what as String).right(1))
	if (what as String).begins_with("drum"):
		drums[n] = (drums[n] + 1) % Airfield.SIGNS
		_busy = true
		if drums == Airfield.flags(world_seed):
			_finish("mast")
		return true
	if (what as String).begins_with("pin") and brakes[n] > 0.0:
		blows[n] += 1
		_busy = true
		if blows[n] >= Airfield.BLOWS:
			freed.append(n)
			_tell_all("anchor")
			if freed.size() >= Airfield.ANCHORS:
				_finish("wires")
		return true
	return false


## HOST. Winds, slips and lets go.
func work(delta: float) -> void:
	if field.is_empty():
		return
	var was := held.duplicate()
	held = {}
	for what: String in _holds:
		var by: Dictionary = _holds[what]
		for peer: int in by.keys():
			by[peer] = float(by[peer]) - delta
			if by[peer] <= 0.0:
				by.erase(peer)
		if not by.is_empty():
			held[what] = true
	var stirring := not held.is_empty() or held != was
	if not jobs.has("door"):
		var many := people_near(device("winch_left").lerp(device("winch_right"), 0.5), HELPERS) >= 2
		for i in 2:
			var up: bool = held.has(["winch_left", "winch_right"][i])
			if up or wound[i] > 0.0:
				stirring = true
			wound[i] = clampf(wound[i] + (Airfield.WIND if up else -(Airfield.SLIP if many else Airfield.SLIP_ALONE)) * delta, 0.0, 1.0)
		if minf(wound[0], wound[1]) >= (Airfield.WOUND if many else Airfield.WOUND_ALONE):
			_finish("door")
	for n in Airfield.ANCHORS:
		if held.has("brake_%d" % n):
			brakes[n] = Airfield.BRAKE if people_near(device("brake_%d" % n), HELPERS) >= 2 else Airfield.BRAKE_ALONE
		elif brakes[n] > 0.0:
			brakes[n] = maxf(0.0, brakes[n] - delta)
			stirring = true
	_since_work += delta
	if (stirring or _busy) and _since_work >= WORK_SECONDS:
		_since_work = 0.0
		_busy = stirring  # (once more after all has come to rest)
		for peer in _others():
			_send(peer, &"field_work", [_work()])


func _work() -> Array:
	return [wound.duplicate(), drums.duplicate(), brakes.duplicate(), blows.duplicate(), held.keys()]


## HOST. Job `job` is done.
func _finish(job: String) -> void:
	if jobs.has(job):
		return
	jobs.append(job)
	_busy = true
	if raised.has("hangar_" + job):
		_open(job)
	_tell_all(job)
	refresh()


## HOST. Takes the door of its hangar away.
func _open(job: String) -> void:
	for cell in Airfield.door_cells(field, job):
		if building.block_at(cell) == TerrainGenerator.BIRCH_LOG:
			building.world_edit(cell, TerrainGenerator.AIR)


func is_ready() -> bool:
	return jobs.size() >= Airfield.JOBS.size()


## HOST. S20-5: the Sky Baron is beaten: the sky is everybody's again.
func beaten() -> void:
	if not won:
		won = true
		_tell_all("won")


# --- The letters (S20-6) --------------------------------------------------------------------------------

func _is_due(id: String) -> bool:
	return not letters.has(id) or not now.is_valid() or float(now.call()) - float(letters[id]) >= POST_DAYS


## HOST. Whoever flies low over a village drops its letters there.
func _drop_letters() -> void:
	for j in planes.jeeps:
		var p := j as PlaneSync
		if not p.placed or p.seats[0] == 0 or not p.flight().in_air:
			continue
		for v: Dictionary in Regions.places_near(world_seed, Vector2(p.motion.pos.x, p.motion.pos.z), POST_NEAR):
			if v.get("kind", "") != Regions.VILLAGE or not v.built or not _is_due(v.id) or p.motion.pos.y > float(v.floor) + POST_LOW:
				continue
			if letters.size() >= LETTERS_KEPT:
				letters.erase(letters.keys()[0])
			letters[v.id] = float(now.call()) if now.is_valid() else 0.0
			var line := randi() % (Airfield.data().post as Array).size()
			for peer: int in p.seats:
				if peer != 0:
					_thanks.give(peer, POST_THANKS, "")
			for peer in _others():
				_send(peer, &"field_post", [v.id, line, peer in p.seats, letters[v.id]])
			receive_post(v.id, line, BuildingController.LOCAL_PLAYER_ID in p.seats, letters[v.id])


func receive_post(id: Variant, line: Variant, mine: Variant, day: Variant) -> void:
	if not (id is String and line is int and mine is bool and (day is float or day is int) and is_finite(float(day))):
		return
	var v := Regions.by_id(world_seed, id)
	var lines: Array = Airfield.data().post
	if v.get("kind", "") != Regions.VILLAGE or not v.built or line < 0 or line >= lines.size():
		return
	letters[id] = float(day)
	_next_at = -10.0
	posted.emit(Vector3(v.center.x + 0.5, float(v.floor) + 14.0, v.center.y + 0.5))
	if mine:
		told.emit(Strings.t("airfield.told.post", {"village": VillagePeople.village_name(world_seed, v.center, v.biome), "line": lines[line]}))


## The nearest village that is waiting for letters, for a player at `here`: its middle, or null. (Looked for every few seconds.)
func next_village(here: Vector3) -> Variant:
	var t := Time.get_ticks_msec() / 1000.0
	if t - _next_at < 3.0:
		return _next_village
	_next_at = t
	_next_village = null
	var least := POST_FAR
	for v: Dictionary in Regions.places_near(world_seed, Vector2(here.x, here.z), POST_FAR):
		if v.get("kind", "") == Regions.VILLAGE and v.built and _is_due(v.id):
			var far := Vector2(v.center).distance_to(Vector2(here.x, here.z))
			if far < least:
				least = far
				_next_village = Vector3(v.center.x + 0.5, float(v.floor) + 4.0, v.center.y + 0.5)
	return _next_village


func _flies_here() -> bool:
	return planes != null and planes.mine() != null


# --- People -------------------------------------------------------------------------------------------

func _home_of(job: String) -> Array:
	return Airfield.data().people[job].home


## HOST. What `key` says to `peer`: the lines for how things stand, in order, once, and then any of the others.
func line_for(peer: int, key: String) -> String:
	var who := key.trim_prefix("airfield:")
	var words: Dictionary
	if who == "hattie":
		words = Airfield.data().hattie[stage()]
		who += "/" + stage()
	else:
		var p: Dictionary = Airfield.data().people.get(who, {})
		words = p.get("won", p) if won else p
		who += "/won" if won else ""
	if words.is_empty():
		return ""
	var k := "%d/%s" % [peer, who]
	var n := int(_heard.get(k, 0))
	_heard[k] = n + 1
	var first: Array = words.first
	return str(first[n]) if n < first.size() else str(words.then[(n - first.size()) % (words.then as Array).size()])


## Which of Hattie's stages it is.
func stage() -> String:
	if won:
		return "won"
	if is_ready():
		return "ready"
	if planes != null and planes.jeeps.any(func(p: JeepSync) -> bool: return p.known and p.is_mended()):
		return "jobs" if jobs.is_empty() else "some"
	return "start"


static func _npc(id: String, who: Dictionary, words: Dictionary) -> Dictionary:
	return {"id": id, "display_name": who.name, "role": who.role, "default_emotion": "warm", "look": StorySync._colors(who.look),
		"persona_prompt": "", "knowledge": [], "fallback_lines": {"greet": words.first, "chat": words.then, "farewell": words.then}}


func _settle(key: String, npc: Dictionary, home: Array) -> void:
	if npcs.residents.has(key):
		return
	var a := Vector3i(Airfield.spot(field, home[0], home[1]).floor())
	var b := Vector3i(Airfield.spot(field, home[0], home[2]).floor())
	npcs.settle(key, npc, NpcRoute.from_marker({"route": [{"leave": 9.0, "path": [[a.x, a.y, a.z], [b.x, b.y, b.z]]}, {"leave": 14.0, "path": [[b.x, b.y, b.z], [a.x, a.y, a.z]]}]}, Vector3(0.5, 0, 0.5)))


# --- Every peer ---------------------------------------------------------------------------------------

## Puts the paper plane and the people where they belong, as far as they are known here.
func refresh() -> void:
	if structures == null:
		return
	if letter is Vector3i and _post == null:
		_post = _paper_plane()
		_post.position = Vector3(letter) + Vector3(0.5, 0, 0.5)
		add_child(_post)
		structures.spots[LETTER] = {"key": LETTER, "type": "note", "center": _post.position + Vector3(0, 0.45, 0), "marker": {"title": "airfield.letter.title", "text": "airfield.letter.text"}}
	if field.is_empty():
		if at is Vector2i and _task < 0:
			var c: Vector2i = at
			var t := turn
			var fell := is_host and not raised.has(TREES)
			_work_on("plan", func(s: int, _stopping: Dictionary, out: Dictionary) -> void:
				out["plan"] = Airfield.plan(s, c, t)
				if fell:
					out["trees"] = Airfield.trees(s, c, t))
		return
	var h: Dictionary = Airfield.data().hattie
	_settle(HATTIE, _npc("hattie_quill", h, h.start), h.home)
	for job in homes:
		var who: Dictionary = Airfield.data().people[job]
		_settle("airfield:" + job, _npc("airfield_" + job, who, who), who.home)


static func _paper_plane() -> Node3D:
	var out := Node3D.new()
	var paper := Color("#f7f1e0")
	out.add_child(JeepBody._mesh(PetShape.mesh([PetShape.box(Vector3(0.34, 0.03, 0.8), Vector3(-0.17, 0.4, 0), paper, Vector3(0, 0.2, 0.3)), PetShape.box(Vector3(0.34, 0.03, 0.8), Vector3(0.17, 0.4, 0), paper, Vector3(0, -0.2, -0.3)),
		PetShape.box(Vector3(0.04, 0.16, 0.8), Vector3(0, 0.33, 0), paper.darkened(0.08)), PetShape.box(Vector3(0.12, 0.3, 0.12), Vector3(0, 0.12, 0.1), Color("#8a6a45")), PetShape.box(Vector3(0.5, 0.04, 0.05), Vector3(0, 0.45, 0.2), Color("#c8402f"))]), JeepBody._paint(), true))
	return out


## The player here has opened note `key`.
func opened(key: String) -> void:
	if key != LETTER or read:
		return
	if is_host:
		handle_read(BuildingController.LOCAL_PLAYER_ID)
	else:
		_send(1, &"req_field_read", [])


## HOST. "" or why that does not count.
func handle_read(peer: int) -> String:
	if not letter is Vector3i or not structures.spots.has(LETTER):
		return "unknown"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	if not body is Node3D:
		return "no_player"
	if ((body as Node3D).global_position + Vector3(0, 1, 0)).distance_to(structures.spots[LETTER].center) > StorySync.READ_REACH:
		return "far"
	if not read:
		read = true
		_tell_all("read")
	return ""


func hold(what: String) -> void:
	if is_host:
		handle_hold(BuildingController.LOCAL_PLAYER_ID, what)
	else:
		_send(1, &"req_field_hold", [what])


func use(what: String) -> void:
	if is_host:
		handle_use(BuildingController.LOCAL_PLAYER_ID, what)
	else:
		_send(1, &"req_field_use", [what])


## Where the compass leads: the paper plane until somebody has read it, then the field, for whoever is far from it and while there is
## something left to do. Or null.
func goal() -> Variant:
	if letter is Vector3i and not read and structures != null and structures.spots.has(LETTER):
		return structures.spots[LETTER].center
	if won and _flies_here() and me.is_valid():
		return next_village(me.call())
	if not read or won or not at is Vector2i:
		return null
	var c := Vector3(at.x, float(field.get("y", 30)) + 1.0, at.y)
	if me.is_valid() and Vector2(me.call().x - c.x, me.call().z - c.z).length() < 50.0:
		return null
	return c


func goal_words() -> String:
	return "airfield.compass_post" if won else "airfield.compass" if read else "airfield.compass_letter"


## What is left to do at `here`, as PlaceGoals.at has it, or {}.
func goals_at(here: Vector3) -> Dictionary:
	if field.is_empty() or won or Airfield.inside(Vector2(here.x, here.z), field.center) < 0.4:
		return {}
	var lines: Array[Dictionary] = []
	var flies: bool = planes != null and planes.jeeps.any(func(p: JeepSync) -> bool: return p.known and p.is_mended())
	lines.append({"text": Strings.t("goal.field.plane"), "done": flies})
	for job in Airfield.JOBS:
		var words := Strings.t("goal.field.%s" % job)
		if job == "wires" and not jobs.has(job):
			words = Strings.t("goal.field.wires_left", {"n": Airfield.ANCHORS - freed.size()})
		lines.append({"text": words, "done": jobs.has(job)})
	return {"title": Strings.t("landmark.airfield_name"), "lines": lines}


# --- Saving and sending -------------------------------------------------------------------------------

func state() -> Dictionary:
	return {"at": [at.x, at.y] if at is Vector2i else [], "turn": turn, "letter": [letter.x, letter.y, letter.z] if letter is Vector3i else [], "read": read, "jobs": jobs.duplicate(),
		"freed": freed.duplicate(), "homes": homes.duplicate(), "won": won, "letters": letters.duplicate()}


func to_save() -> Dictionary:
	return state().merged({"due": due, "vane_last": vane_last, "raised": raised.duplicate()})


func load_saved(d: Variant) -> void:
	if not d is Dictionary:
		return
	var t: Variant = d.get("due")
	if (t is float or t is int) and is_finite(float(t)):
		due = float(t)
	t = d.get("vane_last")
	if (t is float or t is int) and is_finite(float(t)):
		vane_last = float(t)
	if d.get("raised") is Array:
		for key: Variant in d.raised:
			if key is String and (Airfield.PIECES.has(key) or key == TREES) and not raised.has(key):
				raised.append(key)
	_take(d)
	refresh()


func _take(d: Dictionary) -> void:
	var c := _whole(d.get("at"), 2)
	if c.is_empty():
		return
	at = Vector2i(c[0], c[1])
	turn = clampi(JsonUtil.int_or(d.get("turn"), 0), 0, 1)
	var l := _whole(d.get("letter"), 3)
	if not l.is_empty():
		letter = Vector3i(l[0], l[1], l[2])
	read = d.get("read") == true
	won = d.get("won") == true
	if d.get("letters") is Dictionary and (d.letters as Dictionary).size() <= LETTERS_KEPT:
		for id: Variant in d.letters:
			var day: Variant = d.letters[id]
			if id is String and (id as String).length() < 25 and (day is float or day is int) and is_finite(float(day)):
				letters[id] = float(day)
	for key: String in ["jobs", "homes"]:
		if d.get(key) is Array:
			for job: Variant in d[key]:
				var list: Array[String] = jobs if key == "jobs" else homes
				if job is String and Airfield.JOBS.has(job) and not list.has(job):
					list.append(job)
	if d.get("freed") is Array:
		for n: Variant in d.freed:
			var i := JsonUtil.int_or(n, -1)
			if i >= 0 and i < Airfield.ANCHORS and not freed.has(i):
				freed.append(i)


static func _whole(v: Variant, n: int) -> Array[int]:
	var out: Array[int] = []
	if v is Array and (v as Array).size() == n and (v as Array).all(func(e: Variant) -> bool: return (e is int or e is float) and is_finite(float(e)) and absf(float(e)) < 1.0e6):
		for e: Variant in v:
			out.append(int(e))
	return out


func _tell_all(what: String) -> void:
	for peer in _others():
		_send(peer, &"field_state", [state(), what])
	_happened(what)


func _happened(what: String) -> void:
	changed.emit(what)
	if what.begins_with("home:"):
		var who: Dictionary = Airfield.data().people[what.trim_prefix("home:")]
		told.emit(Strings.t("airfield.told.home", {"name": who.name, "role": who.role}))
	elif what == "anchor":
		if not jobs.has("wires"):
			told.emit(Strings.t("airfield.told.anchor", {"n": Airfield.ANCHORS - freed.size()}))
	elif what != "":
		told.emit(Strings.t("airfield.told.%s" % what))


func receive_state(d: Variant, what: Variant) -> void:
	if d is Dictionary and what is String and EVENTS.has(what):
		_take(d)
		refresh()
		_happened(what)


func receive_work(w: Variant) -> void:
	if not (w is Array and (w as Array).size() == 5 and (w as Array).all(func(v: Variant) -> bool: return v is Array)):
		return
	for i in 2:
		if (w[0] as Array).size() == 2 and w[0][i] is float:
			wound[i] = clampf(w[0][i], 0.0, 1.0)
	for i in Airfield.DRUMS:
		if (w[1] as Array).size() == Airfield.DRUMS and w[1][i] is int:
			drums[i] = posmod(w[1][i], Airfield.SIGNS)
	for i in Airfield.ANCHORS:
		if (w[2] as Array).size() == Airfield.ANCHORS and w[2][i] is float:
			brakes[i] = w[2][i]
		if (w[3] as Array).size() == Airfield.ANCHORS and w[3][i] is int:
			blows[i] = w[3][i]
	held = {}
	for what: Variant in w[4]:
		if what is String and DEVICES.has(what):
			held[what] = true


func _others() -> Array:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return (mm.players.keys() if mm != null and not transport.is_valid() else (bodies.call() as Dictionary).keys() if bodies.is_valid() else []).filter(func(p: int) -> bool: return p != BuildingController.LOCAL_PLAYER_ID)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)


@rpc("any_peer", "call_remote", "reliable")
func req_field() -> void:
	if is_host and building != null and at != null:
		var sender := multiplayer.get_remote_sender_id()
		_send(sender, &"field_state", [state(), ""])
		_send(sender, &"field_work", [_work()])


@rpc("any_peer", "call_remote", "reliable")
func req_field_read() -> void:
	if is_host and building != null:
		handle_read(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "unreliable")
func req_field_hold(what: Variant) -> void:
	if building != null:
		handle_hold(multiplayer.get_remote_sender_id(), what)


@rpc("any_peer", "call_remote", "reliable")
func req_field_use(what: Variant) -> void:
	if building != null:
		handle_use(multiplayer.get_remote_sender_id(), what)


@rpc("authority", "call_remote", "reliable")
func field_state(d: Variant, what: Variant) -> void:
	if not is_host:
		receive_state(d, what)


@rpc("authority", "call_remote", "reliable")
func field_post(id: Variant, line: Variant, mine: Variant, day: Variant) -> void:
	if not is_host:
		receive_post(id, line, mine, day)


@rpc("authority", "call_remote", "reliable")
func field_work(w: Variant) -> void:
	if not is_host:
		receive_work(w)
