class_name EndingSync
extends Node
## S17-1: the end of The Last Small Light (docs/FIRST_REGION.md, 4, 7 and 8): the black iron door in the halls under the silent valley's city
## (IronDoor), which opens for good once enough of the valley's lamps burn; the way through it to the Snuffer (HeartSync); and the morning after
## he is beaten: the valley is healed all at once, whoever has come home stands on the square with Orsa, and the names of those who were there
## are in the lamp book. After some days he has crept back behind his door, and can be driven out again; the valley stays as it is.
##
## HOST decides everything. Saved ("ending"): as state(), and when he was last beaten.
##
##   C -> H   req_ending()              my world is ready
##   C -> H   req_iron_door()           I should like to go through the door (E)
##   H -> C   ending_state(state, what) as state(); `what` has just happened: one of WHATS
##   H -> C   ending_no(why)            why the door does not let you through (a key in data/strings.json)
##   H -> C   ending_prize(first, full) you were there: the thanks are yours (first: his belt of lanterns too; full: some of it waits for room)

signal told(text: String)
## On every peer: as in ending_state.
signal changed(what: String)
signal prize(first: bool, full: bool)
## HOST. `peer` has been given the belt.
signal keepsake_given(peer: int)

## "door": it stands there; "open"; "won": for the first time; "again": once more; "home": those on the square go back to their day.
const WHATS: Array[String] = ["", "door", "open", "won", "again", "home"]
## So many of the valley's lamps must burn at once (or all of them, where fewer found room).
const NEEDED := 5
## It opens while somebody is this near to see it, and lets those through who are this near.
const SEES := 16.0
const REACH := 4.5
## He is back after so many days (Difficulty.king_days; this many in a Peaceful world, where nothing comes to anybody by itself).
const BACK := 3.0
const KEEPSAKE := "lantern_belt"
const THANKS := {"sunrise_lantern": 1, "skystone": 4}
const THANKS_AGAIN := {"skystone": 3, "honey_cake": 1}
const MOST_NAMES := 24
const NAME_LENGTH := 24
## Those on the square stay so long (seconds), and until nobody is this near.
const STAY := 480.0
const NEAR := 60.0
const GREETS := 14.0
const BOOK := "story/book"

var is_host := true
var local_peer := 1
var world_seed := 0
var story: StorySync
var heart: HeartSync
var building: BuildingController
var structures: StructureSync
var npcs: NpcSync
## Callable() -> {peer: Node3D}; Callable() -> float: the time in days.
var bodies: Callable
var now: Callable
## HOST. Callable() -> float; Callable(peer) -> String (their name; their player ID); Callable(): it becomes morning.
var back_days: Callable
var name_for: Callable
var id_for: Callable
var to_morning: Callable
var accessories: AccessoryStore
var transport: Callable

## Shared. On which side the door is (IronDoor.SIDES; 0: not there), whether it is open, whether he has been beaten, whether he is behind it
## now, where the lamp book stands (or null), whose names are in it, and whether everybody is on the square.
var side := 0
var open := false
var won := false
var home := true
var book: Variant = null
var names: Array[String] = []
var gathered := false
## HOST. When he was last beaten, in days.
var last := -INF
## IronDoor.plan() of the door, once it is known.
var plan: Dictionary = {}

var _tick := 0.0
var _asked := false
var _stay := 0.0
var _greeted: Dictionary = {}
## The passage is worked out on a worker thread (the game), or at once (tests).
var in_background := false
var _task := -1
var _found: Array = []
var _plans: Array = []
var _no_room := false
var _thanks := Thanks.new()


## Call when all that it uses is set; `saved`: to_save()'s data (host).
func setup(saved: Variant = null) -> void:
	heart.beaten.connect(_beaten)
	story.beyond = goal
	if is_host:
		_take(saved)
		if saved is Dictionary and (saved.get("last") is float or saved.get("last") is int) and is_finite(float(saved.last)) and float(saved.last) >= 0.0:
			last = float(saved.last)
		gathered = false
		_settle()


func _physics_process(delta: float) -> void:
	if not bodies.is_valid() or story == null:
		return
	_tick += delta
	if _tick >= 0.5:
		_tick = 0.0
		if is_host:
			tick(0.5)
		elif not _asked and story.city != "":
			_asked = true
			_send(1, &"req_ending", [])
	if gathered:
		_gather()


func _people() -> Dictionary:
	var out := {}
	var all: Dictionary = bodies.call()
	for peer: int in all:
		if is_instance_valid(all[peer]):
			out[peer] = (all[peer] as Node3D).global_position
	return out


func _nobody_near(at: Vector3, far: float) -> bool:
	return not _people().values().any(func(p: Vector3) -> bool: return p.distance_to(at) < far)


# --- Host -----------------------------------------------------------------------------------------

## HOST. Twice a second.
func tick(seconds: float) -> void:
	_thanks.building = building
	_thanks.tick()
	if story.valley.is_empty():
		return
	if side == 0:
		_build()
		return
	if plan.is_empty():
		return
	if not open and story.enough() and not _nobody_near(plan.door, SEES):
		open = true
		_tell_all("open")
	var t := float(now.call()) if now.is_valid() else 0.0
	if is_finite(last) and last > t:
		last = t  # (somebody has set the clock back)
	var is_home := not is_finite(last) or t - last >= _days() - 0.4
	if is_home != home:
		home = is_home
		_tell_all("")
	if gathered:
		_stay += seconds
		if _stay > STAY and _nobody_near(Vector3(book), NEAR):
			gathered = false
			_tell_all("home")
		else:
			_greet()


func _days() -> float:
	var d := float(back_days.call()) if back_days.is_valid() else 0.0
	return d if d > 0.0 else BACK


## HOST. Once Orsa's lamp burns and nobody is about, the passage is there (never through something somebody has put there).
func _build() -> void:
	if _no_room or not story.was_lit(SilentValley.DOORSTEP):
		return
	if _plans.is_empty():
		_work_out()
	if _task >= 0:
		return
	for one: Dictionary in _plans:
		var p: Dictionary = one.plan
		var made := func(cell: Vector3i) -> int: return one.made[cell]
		if p.is_empty() or not IronDoor.has_room(p, building.edit_log.get_block, made):
			continue
		if not _nobody_near(p.door, SEES):
			return
		for cell: Vector3i in p.cells:
			if one.made[cell] != p.cells[cell]:
				building.world_edit(cell, p.cells[cell])
		side = p.side
		plan = p
		_plans = []
		_settle()
		_tell_all("door")
		return
	_no_room = true


## HOST. Both ways the passage could go, with what the seed has there: on a worker thread if `in_background` (it takes half a second, S18-1).
func _work_out() -> void:
	var out := _found
	var job := _ask_seed.bind(world_seed, story.city, out)
	if in_background:
		if _task < 0:
			_task = WorkerThreadPool.add_task(job, false, "the iron door")
			return
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	else:
		job.call()
	_plans = out


## Any thread.
static func _ask_seed(s: int, city: String, out: Array) -> void:
	for way in IronDoor.SIDES:
		var p := IronDoor.plan(s, city, way)
		var made := {}
		for cell: Vector3i in p.get("cells", {}):
			made[cell] = TerrainGenerator.block_at(s, cell.x, cell.y, cell.z)
		out.append({"plan": p, "made": made})


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## HOST. `peer` goes through the door. "" or why not (a key in data/strings.json).
func handle(peer: int) -> String:
	var at: Variant = _people().get(peer)
	if at == null or plan.is_empty() or (at as Vector3).distance_to(plan.door) > REACH:
		return "heart.no"
	if not open:
		return "ending.sealed"
	if not home:
		return "ending.empty"
	return heart.handle(peer, true, true)


## HOST. He has been beaten (HeartSync.beaten): `peers` were there.
func _beaten(peers: Array) -> void:
	if not is_host or plan.is_empty():
		return
	var first := not won
	won = true
	home = false
	last = float(now.call()) if now.is_valid() else 0.0
	for peer: int in peers:
		var who := clean_name(name_for.call(peer)) if name_for.is_valid() else ""
		if who != "" and not names.has(who) and names.size() < MOST_NAMES:
			names.append(who)
	if book == null:
		var spot := IronDoor.book_spot(plan, building.block_at)
		if spot != Vector3i.MIN:
			book = spot
	if first and book != null:
		gathered = true
		_stay = 0.0
		_greeted.clear()
		var all := _people()
		if to_morning.is_valid() and all.keys().all(func(p: int) -> bool: return peers.has(p)):
			to_morning.call()  # (nobody up in the world has a day taken from them)
			last = float(now.call()) if now.is_valid() else 0.0
	_settle()
	if first:
		heart.come_back_at(morning_spot())
	_tell_all("won" if first else "again")
	_thanks.building = building
	for peer: int in peers:
		var g := _thanks.give(peer, THANKS if first else THANKS_AGAIN, "")
		if not g.ok:
			continue
		var id: String = id_for.call(peer) if id_for.is_valid() else ""
		var belt := id != "" and accessories != null and accessories.give(id, KEEPSAKE)
		if belt:
			keepsake_given.emit(peer)
		if peer == local_peer:
			prize.emit(belt, g.full)
		else:
			_send(peer, &"ending_prize", [belt, g.full])


## Where people come up into the morning, or null (they go back to where they stood).
func morning_spot() -> Variant:
	return Vector3(book) + Vector3(0.5, 0.1, -1.6) if book != null else null


## HOST. Orsa has a word for everybody who comes up to the book that morning.
func _greet() -> void:
	if not npcs.residents.has(StorySync.ORSA):
		return
	var all := _people()
	for peer: int in all:
		if not _greeted.has(peer) and (all[peer] as Vector3).distance_to(Vector3(book)) < GREETS:
			_greeted[peer] = true
			npcs.say(peer, StorySync.ORSA, str(SilentValley.data().orsa.won.told))


static func clean_name(v: Variant) -> String:
	return v.replace("\n", " ").strip_edges().left(NAME_LENGTH) if v is String else ""


# --- Every peer -----------------------------------------------------------------------------------

## The door and the book stand where they belong.
func _settle() -> void:
	story.over = won
	if side != 0 and plan.is_empty() and story.city != "":
		plan = IronDoor.plan(world_seed, story.city, side)
	if book is Vector3i:
		structures.spots[BOOK] = {"key": BOOK, "type": "book", "center": Vector3(book) + Vector3(0.5, 1.05, 0.5),
			"marker": {"title": "ending.book.title", "body": Strings.t("ending.book.text", {"names": "\n".join(names)})}}


## That morning everybody who has come home stands on the square (called again and again: some move in a little later).
func _gather() -> void:
	if book == null:
		return
	var who: Array[String] = [StorySync.ORSA]
	for id in story.homes:
		who.append(id + ":home")
	if who.all(func(key: String) -> bool: return not npcs.residents.has(key) or npcs.is_called(key)):
		return
	var spots := IronDoor.ring(book, who.size(), building.block_at)
	for i in mini(who.size(), spots.size()):
		if npcs.residents.has(who[i]) and not npcs.is_called(who[i]):
			npcs.call_to(who[i], [spots[i]] as Array[Vector3], Vector3(book) + Vector3(0.5, 0, 0.5), true)


func _part() -> void:
	for key: String in [StorySync.ORSA] + story.homes.map(func(id: String) -> String: return id + ":home"):
		npcs.dismiss(key)


## What E does at the door for the player here: {type: "iron_door", key, text}, or {}.
func spot_in_view(eye: Vector3, forward: Vector3) -> Dictionary:
	if plan.is_empty() or not HeartSync._looks_at(eye, forward, (plan.door as Vector3) + Vector3(0, 1.6, 0), 1.5):
		return {}
	return {"type": "iron_door", "key": "iron_door", "text": "ending.use.go" if open and home else "ending.use.empty" if open else "ending.use.sealed"}


## The player here pulls at the door.
func request() -> void:
	if is_host:
		_refused(handle(local_peer))
	else:
		_send(1, &"req_iron_door", [])


func _refused(why: String) -> void:
	if why != "":
		told.emit(Strings.t(why))


## Where the compass leads somebody at `at` once the way is open: to the stair in the square, through the halls, to the door. Or null.
func goal() -> Variant:
	if plan.is_empty() or won or not story.enough() and not open:
		return null
	var at: Vector3 = story.me.call() if story.me.is_valid() else plan.stair
	if (plan.box as AABB).grow(1.0).has_point(at):
		return (plan.door as Vector3) + Vector3(0, 1.5, 0)
	return plan.mouth if at.y < (plan.stair as Vector3).y - 5.0 and not Catacombs.at(world_seed, at).is_empty() else plan.stair


## For the card of what is to do here: at the door.
func goals_at(at: Vector3) -> Dictionary:
	if plan.is_empty() or open or not (plan.box as AABB).grow(2.0).has_point(at):
		return {}
	return {"title": Strings.t("ending.goal.title"), "lines": [{"text": Strings.t("ending.goal.lamps", {"lit": mini(story.lit.size(), story.needed()), "all": story.needed()}), "done": story.enough()}]}


func state() -> Dictionary:
	return {"side": side, "open": open, "won": won, "home": home, "book": [book.x, book.y, book.z] if book is Vector3i else [], "names": names.duplicate(), "gathered": gathered}


func to_save() -> Dictionary:
	return state().merged({"last": last if is_finite(last) else -1.0})


## Takes state()'s data, skipping anything malformed.
func _take(d: Variant) -> void:
	if not d is Dictionary:
		return
	if (d.get("side") is int or d.get("side") is float) and (int(d.side) == 0 or IronDoor.SIDES.has(int(d.side))):
		if int(d.side) != side:
			plan = {}
		side = int(d.side)
	open = d.get("open") == true
	won = d.get("won") == true
	home = d.get("home") != false
	gathered = d.get("gathered") == true
	var b: Variant = d.get("book")
	if b is Array and (b as Array).size() == 3 and (b as Array).all(func(v: Variant) -> bool: return (v is int or v is float) and is_finite(float(v)) and absf(float(v)) < 1.0e6):
		book = Vector3i(int(b[0]), int(b[1]), int(b[2]))
	if d.get("names") is Array:
		names.clear()
		for n: Variant in d.names:
			var who := clean_name(n)
			if who != "" and not names.has(who) and names.size() < MOST_NAMES:
				names.append(who)


func _tell_all(what: String) -> void:
	for peer: int in _people():
		if peer != local_peer:
			_send(peer, &"ending_state", [state(), what])
	_happened(what)


func _happened(what: String) -> void:
	if not gathered:
		_part()
	changed.emit(what)
	if what in ["open", "won", "again"]:
		told.emit(Strings.t("ending.told.%s" % what))


## CLIENT.
func receive_state(d: Variant, what: Variant) -> void:
	if not d is Dictionary or not what is String or not WHATS.has(what):
		return
	_take(d)
	_settle()
	_happened(what)


@rpc("any_peer", "call_remote", "reliable")
func req_ending() -> void:
	if is_host and story != null:
		_send(multiplayer.get_remote_sender_id(), &"ending_state", [state(), ""])


@rpc("any_peer", "call_remote", "reliable")
func req_iron_door() -> void:
	if is_host and story != null:
		var peer := multiplayer.get_remote_sender_id()
		var why := handle(peer)
		if why != "":
			_send(peer, &"ending_no", [why])


@rpc("authority", "call_remote", "reliable")
func ending_state(d: Variant, what: Variant) -> void:
	if not is_host and story != null:
		receive_state(d, what)


@rpc("authority", "call_remote", "reliable")
func ending_no(why: Variant) -> void:
	if why is String and why in ["heart.no", "heart.no_room", "ending.sealed", "ending.empty"]:
		_refused(why)


@rpc("authority", "call_remote", "reliable")
func ending_prize(first: Variant, full: Variant) -> void:
	if first is bool and full is bool:
		prize.emit(first, full)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
