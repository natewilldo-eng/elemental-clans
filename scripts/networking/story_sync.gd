class_name StorySync
extends Node3D
## S10-1: The Last Small Light (docs/FIRST_REGION.md), as far as it is built: a letter with a red ribbon by home, the silent
## valley it leads to (SilentValley), Orsa, and the first two lamps. Nothing depends on it: a letter nobody reads waits.
##
## The HOST chooses the valley (once, on the morning the letter comes), adds Orsa's cottage and the lamps as world edits, and
## keeps how far the story has got (saved as "story"). Everything else each peer works out from the seed and the city's id.
##
##   C -> H   req_story()                 my world is ready
##   C -> H   req_story_read()            I have opened the letter (the host checks they stand by it)
##   H -> C   story_state(state, what)    as state(); `what` has just happened: "", "letter", "read" or a lamp's id
##
## A lamp that has been lit once has healed its piece of land for good, also if somebody takes the light away again.

## On every peer: the story has moved on (`what` as in story_state).
signal changed(what: String)
## Something to tell the player here.
signal told(text: String)
## The same, small and without a sound.
signal whispered(text: String)

const CHECK_SECONDS := 1.0
const LETTER := "story/letter"
const ORSA := "story:orsa"
const LAMPS: Array[String] = [SilentValley.DOORSTEP, SilentValley.LANE]
## A lamp's id -> the stage of Orsa's words it begins (data/story/valley.json).
const STAGES := {SilentValley.DOORSTEP: "doorstep", SilentValley.LANE: "lane"}
## The letter stands this far from the host's bed (or the start), at least and at most.
const LETTER_NEAR := 5
const LETTER_FAR := 22
## How far round the letter the ground is level and untouched, so that it is seen.
const LETTER_ROOM := 2
const READ_REACH := StructureSync.REACH + StructureSync.HOST_REACH_SLACK
## S11-4: whoever a lamp beyond the lane belongs to comes home once nobody is this near to see where they come from.
const HOME_UNSEEN := 40.0
const GOAL_NEAR := 13.0
## Orsa speaks up to whoever is this near when a lamp is lit, this many seconds after.
const EARSHOT := 60.0
const TELL_AFTER := 7.0
const RIBBON := Color(0.86, 0.1, 0.1)
## How many different scraps of paper hang on the posts (data/strings.json, story.post.0 and on).
const POST_NOTES := 5

var is_host := true
var world_seed := 0
var building: BuildingController
var structures: StructureSync
var npcs: NpcSync
## Callable() -> Dictionary: peer -> Node3D.
var bodies: Callable
## Callable() -> float: the time now in days (DayClock.day + hour / 24).
var now: Callable
## HOST. Callable() -> Vector3 or null: where the host wakes; and Callable() -> Dictionary: the landmarks anybody has found (id -> _).
var home: Callable
var found: Callable
## Optional (tests), as in HealthSync; and whether slow work goes to a worker thread.
var transport: Callable
var in_background := false

## What is shared and saved: the city, where the letter is, whether it has been read, and the lamps that have been lit.
var city := ""
var letter: Variant = null
var read := false
var lit: Array[String] = []
## S11-4: the lamps beyond the lane: id -> true (it stands there), false (there was something in the way); and those whose
## people have come home.
var sites: Dictionary = {}
var homes: Array[String] = []
## Callable() -> Vector3: where the player here stands. Optional.
var me: Callable
## HOST. When the letter comes (in days), or -1.
var due := -1.0
## SilentValley.plan() of the city, once it is known here.
var valley: Dictionary = {}

var _task := -1
var _stop := {"now": false}
var _result: Dictionary = {}
var _asked := ""  # what the task is for: "choose" or "plan"
var _none := false  # (this world has no room for it: do not look again)
var _since := 0.0
var _heard: Dictionary = {}  # HOST. "peer/stage" -> how many of her first lines that player has heard
var _tell: Array = []  # HOST. [seconds left, line]
var _post: Node3D


## `saved`: to_save()'s data (host).
func setup(p_seed: int, p_building: BuildingController, p_structures: StructureSync, p_npcs: NpcSync, host_mode: int, saved: Variant = null) -> void:
	world_seed = p_seed
	building = p_building
	structures = p_structures
	npcs = p_npcs
	is_host = host_mode == 1
	structures.lamp_changed.connect(_on_lamp)
	building.block_changed.connect(func(cell: Vector3i, _old: int, _new: int) -> void:
		if letter is Vector3i and cell.x == letter.x and cell.z == letter.z and _post != null:
			_settle())
	if is_host:
		var before := npcs.say_instead
		npcs.say_instead = func(peer: int, key: String, situation: String) -> String:
			return line_for(peer) if key == ORSA else site_line(peer, key) if SilentValley.SITES.has(key.trim_suffix(":home")) else (str(before.call(peer, key, situation)) if before.is_valid() else "")
		load_saved(saved)
	else:
		_send(1, &"req_story", [])


func _process(delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_done()
	for t: Array in _tell.duplicate():
		t[0] -= delta
		if t[0] <= 0.0:
			_tell.erase(t)
			_speak(str(t[1]))
	_since += delta
	if _since >= CHECK_SECONDS:
		_since = 0.0
		tick()


func _exit_tree() -> void:
	_stop.now = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# --- Host -----------------------------------------------------------------------------------------

## When the letter comes to a world whose story begins at `t` (both in days): the next morning, and never on the first days.
static func letter_time(t: float) -> float:
	var d := SilentValley.data()
	var morning := float(d.letter_hour) / 24.0
	return maxf(ceilf(t - morning) + morning, float(d.first_day) + morning)


## HOST. Once a second: brings the letter when its morning has come.
func tick() -> void:
	if is_host and not valley.is_empty():
		_look_after_sites()
	if not is_host or city != "" or _none or _task >= 0 or not now.is_valid():
		return
	if due < 0.0:
		due = letter_time(now.call())
	elif float(now.call()) >= due:
		begin()


## HOST. Chooses the valley (and then the letter is there).
func begin() -> void:
	if city != "" or _task >= 0:
		return
	var cells: Array = []
	for key: Variant in building.edit_log.chunk_keys():
		cells.append_array(building.edit_log.chunk_edits(key).keys())
	var known: Dictionary = (found.call() as Dictionary).duplicate() if found.is_valid() else {}
	_work("choose", func(s: int, stop: Dictionary, out: Dictionary) -> void:
		out["city"] = SilentValley.choose(s, cells, known, stop)
		out["plan"] = _with_sites(s, SilentValley.plan(s, out.city), stop) if out.city != "" else {})


static func _with_sites(s: int, p: Dictionary, stop: Dictionary) -> Dictionary:
	if not p.is_empty():
		p["sites"] = SilentValley.sites(s, p, stop)
	return p


func _work(what: String, job: Callable) -> void:
	_asked = what
	_result = {}
	var out := _result
	var s := world_seed
	var stop := _stop
	if in_background:
		_task = WorkerThreadPool.add_task(func() -> void: job.call(s, stop, out), false, "the silent valley")
	else:
		job.call(s, stop, out)
		_done()


func _done() -> void:
	if _asked == "choose":
		if _result.city == "":
			_none = true
			return
		city = _result.city
		_take_plan(_result.plan, true)
		letter = letter_spot()
		_tell_all("letter")
	else:
		_take_plan(_result.plan, false)
	refresh()


## HOST. Adds what stands in the valley to the world (once).
func _build() -> void:
	for p: StructurePlacer.Placement in [valley.doorstep, valley.lane]:
		_raise(p)


func _raise(p: StructurePlacer.Placement) -> void:
	for step: Array in VillageGrowth.clearing(p.structure, p.origin, building.made_at) + VillageGrowth.raising(p.structure, p.origin, building.made_at):
		if building.block_at(step[0]) != step[1]:
			building.world_edit(step[0], step[1])


## HOST. S11-4, once a second: adds one of the lamps beyond the lane that is not there yet (also to a world whose story began
## before there were any), but never where somebody has built; sees which of them are done, and who comes home.
func _look_after_sites() -> void:
	for id: String in valley.sites:
		if sites.has(id):
			continue
		var p: StructurePlacer.Placement = valley.sites[id]
		sites[id] = not _is_changed(p)
		if sites[id]:
			_raise(p)
			structures.add_placement(p)
		_tell_all("")
		return
	for id: String in valley.sites:
		if sites.get(id) != true:
			continue
		if not lit.has(id):
			if structures.lamps.get(id + "/lamp", {}).get("lit", false) and SilentValley.task_left(valley.sites[id], building.block_at) == 0:
				_light(id)
		elif not homes.has(id) and _nobody_near(SilentValley.lamp_of(valley.sites[id])):
			homes.append(id)
			_tell_all(id + ":home")
			refresh()


func _is_changed(p: StructurePlacer.Placement) -> bool:
	var box := AABB(Vector3(p.origin) - Vector3(3, 6, 3), Vector3(p.structure.size) + Vector3(6, 14, 6))
	for key: Variant in building.edit_log.chunk_keys():
		if not AABB(Vector3(key as Vector3i) * WorldEditLog.CHUNK_SIZE, Vector3.ONE * WorldEditLog.CHUNK_SIZE).intersects(box):
			continue
		for cell: Vector3i in building.edit_log.chunk_edits(key):
			if box.has_point(cell):
				return true
	return false


func _nobody_near(at: Vector3i) -> bool:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	return not all.values().any(func(b: Variant) -> bool: return is_instance_valid(b) and (b as Node3D).global_position.distance_to(Vector3(at)) < HOME_UNSEEN)


## HOST. A spot under the open sky for the letter, near where the host wakes: on natural ground nobody has changed.
func letter_spot() -> Vector3i:
	var from: Variant = home.call() if home.is_valid() else null
	var c := Vector3i((from as Vector3).floor()) if from is Vector3 else Vector3i(0, 0, 0)
	for r in range(LETTER_NEAR, LETTER_FAR + 1):
		for k in r * 6:
			var a := TAU * k / (r * 6.0)
			var x := c.x + roundi(cos(a) * r)
			var z := c.z + roundi(sin(a) * r)
			var g := TerrainGenerator.height_at(world_seed, x, z)
			if g > TerrainGenerator.SEA_LEVEL and not TerrainGenerator.is_wet(world_seed, x, z) and _has_room(Vector3i(x, g, z)):
				return Vector3i(x, g + 1, z)
	var y := TerrainGenerator.height_at(world_seed, c.x + LETTER_NEAR, c.z)
	return Vector3i(c.x + LETTER_NEAR, y + 1, c.z)


func _has_room(ground: Vector3i) -> bool:
	for dz in range(-LETTER_ROOM, LETTER_ROOM + 1):
		for dx in range(-LETTER_ROOM, LETTER_ROOM + 1):
			if TerrainGenerator.height_at(world_seed, ground.x + dx, ground.z + dz) != ground.y or not _is_open(ground + Vector3i(dx, 0, dz)):
				return false
	return true


func _is_open(ground: Vector3i) -> bool:
	for y in range(0, 24):
		var cell := ground + Vector3i(0, y, 0)
		if building.edit_log.get_block(cell) != WorldEditLog.NO_EDIT:
			return false
		if BuildingController.is_solid(building.block_at(cell)) != (y == 0):
			return false
	return true


## HOST. `sender` has opened the letter. "" or why that does not count.
func handle_read(sender: int) -> String:
	if not letter is Vector3i:
		return "unknown"
	var body: Variant = (bodies.call() as Dictionary).get(sender) if bodies.is_valid() else null
	if not body is Node3D:
		return "no_player"
	if ((body as Node3D).global_position + Vector3(0, 1, 0)).distance_to(structures.spots[LETTER].center) > READ_REACH:
		return "far"
	if not read:
		read = true
		_tell_all("read")
		refresh()
	return ""


func _on_lamp(key: String, is_lit: bool, _live: bool) -> void:
	var id := key.get_base_dir()
	if not is_host or not is_lit or not LAMPS.has(id) or lit.has(id):
		return
	_light(id)


func _light(id: String) -> void:
	lit.append(id)
	read = true  # (somebody found the way without it)
	_tell.append([TELL_AFTER, SilentValley.data().orsa[stage()].told])
	_tell_all(id)
	refresh()


## Which of Orsa's stages it is.
func stage() -> String:
	var s := "dark"
	for id in LAMPS:
		if lit.has(id) and (id != SilentValley.LANE or lit.has(SilentValley.DOORSTEP)):
			s = STAGES[id]
	var more := standing_sites().filter(func(id: String) -> bool: return lit.has(id)).size()
	if s == "lane" and more > 0:
		s = "all" if more == standing_sites().size() else "some"
	return s


## The lamps beyond the lane that stand in this world.
func standing_sites() -> Array:
	return SilentValley.SITES.filter(func(id: String) -> bool: return sites.get(id) == true)


## HOST. S11-4: what whoever has come home (`key`: a site's id and ":home") says to `peer`.
func site_line(peer: int, key: String) -> String:
	var id := key.trim_suffix(":home")
	return _next_line("%d/%s" % [peer, id], SilentValley.data().sites[id])


## HOST. What Orsa says to `peer`: the lines of this stage in order, once, and then any of the others.
func line_for(peer: int) -> String:
	var words: Dictionary = SilentValley.data().orsa[stage()]
	return _next_line("%d/%s" % [peer, stage()], words)


func _next_line(key: String, words: Dictionary) -> String:
	var n := int(_heard.get(key, 0))
	_heard[key] = n + 1
	return str(words.first[n]) if n < (words.first as Array).size() else str(words.then[(n - (words.first as Array).size()) % (words.then as Array).size()])


## HOST. Orsa says `line` to everybody within earshot.
func _speak(line: String) -> void:
	if valley.is_empty() or not bodies.is_valid() or not npcs.residents.has(ORSA):
		return
	var at: Vector3 = npcs.where(ORSA).pos
	var all: Dictionary = bodies.call()
	for peer: int in all:
		if is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(at) <= EARSHOT:
			npcs.say(peer, ORSA, line)


# --- Every peer ----------------------------------------------------------------------------------

## The player here has opened note `key` (InteractPrompt.note_opened: any note).
func opened(key: String) -> void:
	if key != LETTER or read:
		return
	if is_host:
		handle_read(BuildingController.LOCAL_PLAYER_ID)
	else:
		_send(1, &"req_story_read", [])


## Where the compass leads: the letter until somebody has read it, then Orsa's gate until her lamp burns, then the lane's lamp,
## and then whichever dark one is nearest to the player here (S11-4). Or null.
func goal() -> Variant:
	if not read and structures != null and structures.spots.has(LETTER):
		return structures.spots[LETTER].center
	if not read or valley.is_empty():
		return null
	var half := Vector3(0.5, 0.5, 0.5)
	if not lit.has(SilentValley.DOORSTEP):
		return Vector3(SilentValley.lamp_of(valley.doorstep)) + half
	if not lit.has(SilentValley.LANE):
		return Vector3(SilentValley.lamp_of(valley.lane)) + half
	var from: Vector3 = me.call() if me.is_valid() else Vector3(SilentValley.lamp_of(valley.doorstep))
	var best: Variant = null
	for id: String in standing_sites():
		var at := Vector3(SilentValley.lamp_of(valley.sites[id])) + half if valley.sites.has(id) else Vector3.INF
		if not lit.has(id) and at != Vector3.INF and (best == null or from.distance_to(at) < from.distance_to(best)):
			best = at
	return best


## What the compass calls it.
func goal_words() -> String:
	return "story.compass_lamp" if lit.has(SilentValley.DOORSTEP) else "compass.story"


## S11-4: what is left to do at `at` in the valley, as PlaceGoals.at has it: a lamp's own task beside it, and how many burn elsewhere
## (from the first on). {}: not there, or all is done.
func goals_at(at: Vector3) -> Dictionary:
	if valley.is_empty() or lit.is_empty() or SilentValley.inside(Vector2(at.x, at.z), valley.center) < 0.5:
		return {}
	var lines: Array[Dictionary] = []
	for id: String in standing_sites():
		if lit.has(id) or not valley.sites.has(id):
			continue
		var p: StructurePlacer.Placement = valley.sites[id]
		var lamp := SilentValley.lamp_of(p)
		if Vector2(at.x - lamp.x, at.z - lamp.z).length() > GOAL_NEAR:
			continue
		var name := id.get_file()
		if not p.structure.markers_of("task").is_empty():
			var left := SilentValley.task_left(p, building.block_at)
			var what := Strings.t("goal.task.%s" % name)
			lines.append({"text": Strings.t("goal.task_left", {"what": what, "left": left}) if left > 0 else what, "done": left == 0})
		lines.append({"text": Strings.t("goal.lamp_high" if name == "pillar" else "goal.lamp"), "done": bool(structures.lamps.get(id + "/lamp", {}).get("lit", false))})
		return {"title": Strings.t("goal.title.%s" % ("bridge_small" if name == "bridge" else name)), "lines": lines}
	var all := LAMPS.size() + standing_sites().size()
	if lit.size() >= all:
		return {}
	lines.append({"text": Strings.t("goal.valley", {"lit": lit.size(), "all": all}), "done": false})
	return {"title": Strings.t("goal.title.valley"), "lines": lines}


## The cells of the lamps that have been lit: id -> Vector3i.
func healed() -> Dictionary:
	var out := {}
	if not valley.is_empty():
		for id in lit:
			var p: StructurePlacer.Placement = valley.doorstep if id == SilentValley.DOORSTEP else valley.lane if id == SilentValley.LANE else valley.sites.get(id)
			if p != null:
				out[id] = SilentValley.lamp_of(p)
	return out


## Puts the letter, the ribbons, the lamps and Orsa where they belong, as far as they are known here.
func refresh() -> void:
	if structures == null:
		return
	if letter is Vector3i and _post == null:
		_post = TrailSync._make_post(RIBBON)
		add_child(_post)
		structures.spots[LETTER] = {"key": LETTER, "type": "note", "center": Vector3.ZERO, "marker": {"title": "story.letter.title", "text": "story.letter.text"}}
		_settle()
	if not valley.is_empty():
		for id: String in standing_sites():
			if valley.sites.has(id):
				structures.add_placement(valley.sites[id])  # (once: again does nothing)
				if homes.has(id) and not npcs.residents.has(id + ":home"):
					_settle_home(id)
	if city != "" and valley.is_empty() and _task < 0 and not _none:
		var id := city
		_work("plan", func(s: int, stop: Dictionary, out: Dictionary) -> void: out["plan"] = _with_sites(s, SilentValley.plan(s, id), stop))


func _take_plan(p: Dictionary, build: bool) -> void:
	valley = p
	if valley.is_empty():
		_none = true  # (no such place in this world)
		return
	if build:
		_build()
	for i in (valley.posts as Array).size():
		var cell: Vector3i = valley.posts[i]
		var post := TrailSync._make_post(RIBBON)
		post.position = Vector3(cell) + Vector3(0.5, 0, 0.5)
		add_child(post)
		var key := "story/post/%d" % i
		structures.spots[key] = {"key": key, "type": "note", "center": post.position + Vector3(0, 0.95, 0),
			"marker": {"title": "story.post.title", "text": "story.post.%d" % (i % POST_NOTES)}}
	structures.add_placement(valley.doorstep)
	structures.add_placement(valley.lane)
	_settle_orsa()
	refresh()


## S11-4: whoever the lamp of site `id` belongs to, home again: between two spots beside it.
func _settle_home(id: String) -> void:
	var who: Dictionary = SilentValley.data().sites[id]
	var p: StructurePlacer.Placement = valley.sites[id]
	var spots: Array = []
	for m in p.structure.markers_of("stand"):
		var cell := p.to_world(m.pos)
		spots.append([cell.x, cell.y, cell.z])
	var route := NpcRoute.from_marker({"route": [{"leave": 8.0, "path": [spots[0], spots[1]]}, {"leave": 13.0, "path": [spots[1], spots[0]]}]}, Vector3(0.5, 0, 0.5))
	npcs.settle(id + ":home", {"id": id.replace("/", "_"), "display_name": who.name, "role": who.role, "default_emotion": "warm", "look": _colors(who.look),
		"persona_prompt": "", "knowledge": [], "fallback_lines": {"greet": who.first, "chat": who.then, "farewell": who.then}}, route)


static func _colors(words: Dictionary) -> Dictionary:
	var look := {}
	for part: String in words:
		var v: String = words[part]
		look[part] = Color(v) if v.begins_with("#") else v
	return look


func _settle_orsa() -> void:
	var o: Dictionary = SilentValley.data().orsa
	var look := _colors(o.look)
	var p: StructurePlacer.Placement = valley.doorstep
	var at := {}
	for m in p.structure.markers_of("stand"):
		var cell := p.to_world(m.pos)
		at[m.id] = [cell.x, cell.y, cell.z]
	var route := NpcRoute.from_marker({"route": [
		{"leave": 9.0, "path": [at.porch, at.door, at.gate]},
		{"leave": 11.0, "path": [at.gate, at.door, at.porch]}]}, Vector3(0.5, 0, 0.5))
	npcs.settle(ORSA, {"id": "orsa_wick", "display_name": o.name, "role": o.role, "default_emotion": "warm", "look": look,
		"persona_prompt": "", "knowledge": [], "fallback_lines": {"greet": o.dark.first, "chat": o.dark.then, "farewell": o.dark.then}}, route)


## Stands the letter's post on the ground as it is now.
func _settle() -> void:
	var cell: Vector3i = letter
	for n in TrailSync.SETTLE:
		if BuildingController.is_solid(building.block_at(cell)):
			cell.y += 1
		elif not BuildingController.is_solid(building.block_at(cell + Vector3i.DOWN)):
			cell.y -= 1
		else:
			break
	_post.position = Vector3(cell) + Vector3(0.5, 0, 0.5)
	structures.spots[LETTER].center = Vector3(cell) + Vector3(0.5, 0.95, 0.5)


# --- Saving and sending --------------------------------------------------------------------------

func state() -> Dictionary:
	return {"city": city, "letter": [letter.x, letter.y, letter.z] if letter is Vector3i else [], "read": read, "lit": lit.duplicate(), "sites": sites.duplicate(), "homes": homes.duplicate()}


func to_save() -> Dictionary:
	return state().merged({"due": due})


## HOST. Takes to_save()'s data, skipping anything malformed.
func load_saved(d: Variant) -> void:
	if d is Dictionary:
		var t: Variant = d.get("due")
		if (t is float or t is int) and is_finite(float(t)):
			due = float(t)
		_take(d)
	refresh()


func _take(d: Dictionary) -> void:
	if not d.get("city") is String or (d.city as String).length() > 24 or d.city == "":
		return
	city = d.city
	read = d.get("read") == true
	var l: Variant = d.get("letter")
	if l is Array and (l as Array).size() == 3 and (l as Array).all(func(v: Variant) -> bool: return (v is int or v is float) and is_finite(float(v)) and absf(float(v)) < 1.0e6):
		letter = Vector3i(int(l[0]), int(l[1]), int(l[2]))
	if d.get("lit") is Array:
		for id: Variant in d.lit:
			if id is String and (LAMPS.has(id) or SilentValley.SITES.has(id)) and not lit.has(id):
				lit.append(id)
	if d.get("sites") is Dictionary:
		for id: Variant in d.sites:
			if id is String and SilentValley.SITES.has(id) and d.sites[id] is bool:
				sites[id] = d.sites[id]
	if d.get("homes") is Array:
		for id: Variant in d.homes:
			if id is String and SilentValley.SITES.has(id) and not homes.has(id):
				homes.append(id)


func _tell_all(what: String) -> void:
	for peer in _others():
		_send(peer, &"story_state", [state(), what])
	_happened(what)


func _happened(what: String) -> void:
	changed.emit(what)
	if what.ends_with(":home"):
		var who: Dictionary = SilentValley.data().sites[what.trim_suffix(":home")]
		told.emit(Strings.t("story.told.home", {"name": who.name, "role": who.role}))
	elif what != "":
		told.emit(Strings.t("story.told.%s" % what.get_file()))


func _others() -> Array:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return (mm.players.keys() if mm != null and not transport.is_valid() else (bodies.call() as Dictionary).keys()).filter(func(p: int) -> bool: return p != BuildingController.LOCAL_PLAYER_ID)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)


## CLIENT. How far the story has got.
func receive_state(d: Variant, what: Variant) -> void:
	if not d is Dictionary or not what is String or not (what in ["", "letter", "read"] + LAMPS or SilentValley.SITES.has((what as String).trim_suffix(":home"))):
		return
	_take(d)
	refresh()
	_happened(what)


@rpc("any_peer", "call_remote", "reliable")
func req_story() -> void:
	if is_host and building != null and city != "":
		_send(multiplayer.get_remote_sender_id(), &"story_state", [state(), ""])


@rpc("any_peer", "call_remote", "reliable")
func req_story_read() -> void:
	if is_host and building != null:
		handle_read(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func story_state(d: Variant, what: Variant) -> void:
	if not is_host:
		receive_state(d, what)
