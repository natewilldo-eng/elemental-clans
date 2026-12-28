class_name ShipSync
extends Node
## S14-2: the Mist Captain's nights (MistShip). Every few nights (Difficulty.ship_days; never in Peaceful) his ship of fog comes to a
## lighthouse whose lamp burns, if somebody is near it. Nights when nobody is there cost nothing. If he puts the lamp out, the block that
## burned in it is given back to somebody there: they can light it again whenever they like. HOST decides everything. Saved: when he was
## last out, and where his wreck lies ("ship").
##
##   H -> C   ship_told(what)          "dusk": he may come tonight; "out": he is here; and how it ended (MistShip.OVERS)
##   H -> C   ship_state(state)        MistShip.state(), ten times a second to everybody near
##   H -> C   ship_prize(glass, full)  you helped: the thanks are yours (glass: his spyglass too; full: some of it waits for room)
##   H -> C   wreck_now(origin, turned, fresh)   S18-5: his wreck lies there (Shipwreck; fresh: since just now)
##   C -> H   req_wreck()              a guest who is ready asks whether there is one
##   C -> H   req_ship_steer(dir)      I hold the great lamp, and turn it that way (while the button is down)
##   C -> H   req_ship_swat(i)         I swing at a hand of mist or a ball of fog (MistShip.aimed_at)

## `what` as in ship_told (every peer).
signal told(what: String)
signal prize(glass: bool, full: bool)

const EVERY := 0.1
const SEEN := 200.0
## He comes while somebody is this near a lamp that burns; is told of at dusk this far off; and goes on while anybody is this near.
const COMES := 45.0
const HEARD_OF := 90.0
const NEAR := 110.0
const GLASS := "spyglass"
const THANKS := {"sea_glass": 6, "skystone": 2}
const SOONER := 1.0
const WRECK_SEEN := 160.0

var is_host := true
var local_peer := 1
var building: BuildingController
var structures: StructureSync
## Callable() -> {peer: Node3D}; Callable() -> float: the time in days.
var bodies: Callable
var now: Callable
## HOST. As ThiefSync's.
var hardness: Callable
var ship_days: Callable
var busy: Callable
var transport: Callable

var fight: MistShip = null
## S18-5. Every peer: his wreck, or null. HOST: where it could go, being worked out; lighthouses that have no room for it.
var wreck: StructurePlacer.Placement = null
var _wreck_raised := false
var _asked := false
var _places: Array = []
var _places_job := -1
var _places_for := ""
var _no_shore: Dictionary = {}
## HOST. Somebody called him (/ship): the hour does not matter.
var called := false
## HOST. When he was last out, in days.
var last := -INF

var _since := 0.0
var _tick := 0.0
var _said_on := -1000.0
var _thanks := Thanks.new()
var _silent := 0.0
## HOST. Lamp key -> [open_side()]: worked out on a worker thread as soon as somebody comes near, for it takes a while.
var _sides: Dictionary = {}
var _job := -1


func _physics_process(delta: float) -> void:
	if not is_host and not _asked and structures != null and structures.building != null:
		_asked = true  # (not in _ready: whose world this is, is only known later)
		_send(1, &"req_wreck", [])
	if wreck != null and not _wreck_raised and structures != null and structures.building != null:
		_wreck_raised = true
		structures.add_placement(wreck)
	if is_host and structures != null:  # (a guest's world is not set up before it has arrived)
		_tick += delta
		if _tick >= 1.0:
			_tick = 0.0
			tick()
		if fight != null:
			step(delta)
	elif fight != null:
		_silent += delta
		if _silent > 3.0:
			fight = null


func _people() -> Dictionary:
	var out := {}
	var all: Dictionary = bodies.call()
	for peer: int in all:
		if is_instance_valid(all[peer]):
			out[peer] = (all[peer] as Node3D).global_position
	return out


static func _middle(cell: Vector3i) -> Vector3:
	return Vector3(cell) + Vector3(0.5, 0.6, 0.5)


## The lighthouse whose lamp burns that is nearest to somebody, no more than `reach` away, or "".
func _lamp_near(reach: float) -> String:
	var best := ""
	var least := reach
	for key: String in structures.lamps:
		var l: Dictionary = structures.lamps[key]
		if l.has("small") or not l.lit:
			continue
		for at: Vector3 in _people().values():
			var far := at.distance_to(_middle(l.cell))
			if far < least:
				least = far
				best = key
	return best


## Which way from a lamp the land lies lowest and widest: that is where the ship sails. `ground`: Callable(x, z) -> int.
static func open_side(cell: Vector3i, ground: Callable) -> float:
	const WAYS := 16
	var high: Array[float] = []
	for i in WAYS:
		var a := TAU * i / WAYS
		var h := 0.0
		for r: float in [26.0, 40.0, 56.0]:
			h += maxf(float(ground.call(cell.x + roundi(sin(a) * r), cell.z + roundi(cos(a) * r))), float(TerrainGenerator.SEA_LEVEL))
		high.append(h)
	var best := 0
	var least := INF
	for i in WAYS:
		var sum := 0.0
		for k in range(-3, 4):
			sum += high[posmod(i + k, WAYS)] * (4.0 - absf(k))
		if sum < least:
			least = sum
			best = i
	return TAU * best / WAYS


# --- Host -----------------------------------------------------------------------------------------

func _look_out(key: String) -> void:
	var cell: Vector3i = structures.lamps[key].cell
	var world_seed := building.edit_log.world_seed
	var into: Array = []
	_sides[key] = into
	_job = WorkerThreadPool.add_task(func() -> void: into.append(ShipSync.open_side(cell, func(x: int, z: int) -> int: return TerrainGenerator.height_at(world_seed, x, z))), false, "the ship's side")


func _wait() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


func _exit_tree() -> void:
	_wait()
	if _places_job >= 0:
		WorkerThreadPool.wait_for_task_completion(_places_job)
		_places_job = -1


## HOST. S18-5: he has been beaten (or somebody has his spyglass from before there were wrecks): what is left of his ship comes ashore
## near the lighthouse `key`, once in a world, where nobody has built and nobody stands.
func _look_after_wreck() -> void:
	if wreck != null:
		return
	if _places_job >= 0:
		if WorkerThreadPool.is_task_completed(_places_job):
			WorkerThreadPool.wait_for_task_completion(_places_job)
			_places_job = -1
			for place: Array in _places:
				var p := Shipwreck.placement(place[0], place[1])
				if not _touched(p):
					_strand(p)
					return
			_no_shore[_places_for] = true
		return
	if fight != null or not _beaten():
		return
	var key := _lamp_near(HEARD_OF)
	if key == "" or _no_shore.has(key):
		return
	var lamp: Vector3i = structures.lamps[key].cell
	var world_seed := building.edit_log.world_seed
	var into: Array = []
	_places = into
	_places_for = key
	_places_job = WorkerThreadPool.add_task(func() -> void: into.append_array(Shipwreck.where(world_seed, lamp)), false, "the wreck's shore")


func _beaten() -> bool:
	return building.inventories.values().any(func(inv: Inventory) -> bool: return inv != null and inv.count(GLASS) > 0)


## True if somebody has built where `p` would lie, or stands there now.
func _touched(p: StructurePlacer.Placement) -> bool:
	var box := AABB(Vector3(p.origin) - Vector3(2, 6, 2), Vector3(p.structure.size) + Vector3(4, 14, 4))
	if _people().values().any(func(at: Vector3) -> bool: return box.has_point(at)):
		return true
	for key: Variant in building.edit_log.chunk_keys():
		if AABB(Vector3(key as Vector3i) * WorldEditLog.CHUNK_SIZE, Vector3.ONE * WorldEditLog.CHUNK_SIZE).intersects(box):
			for cell: Vector3i in building.edit_log.chunk_edits(key):
				if box.has_point(cell):
					return true
	return false


func _strand(p: StructurePlacer.Placement) -> void:
	for step: Array in Shipwreck.steps(p, building.made_at):
		if building.block_at(step[0]) != step[1]:
			building.world_edit(step[0], step[1])
	wreck = p
	for peer: int in _people():
		if peer != local_peer:
			_send(peer, &"wreck_now", _wreck_args(true))
	told.emit("wreck")


func _wreck_args(fresh: bool) -> Array:
	return [wreck.origin, wreck.structure.size.x > wreck.structure.size.z, fresh]


## Where his wreck is, for a player at `at` who has not been in its cabin, or null.
func wreck_goal(at: Vector3) -> Variant:
	if wreck == null or not _wreck_raised or structures.opened.has(Shipwreck.ID + "/cabin") or at.distance_to(wreck.center()) > WRECK_SEEN:
		return null
	return wreck.center() + Vector3(0, 4, 0)


@rpc("any_peer", "call_remote", "reliable")
func req_wreck() -> void:
	if is_host and wreck != null:
		_send(multiplayer.get_remote_sender_id(), &"wreck_now", _wreck_args(false))


@rpc("authority", "call_remote", "reliable")
func wreck_now(origin: Variant, turned: Variant, fresh: Variant) -> void:
	if origin is Vector3i and turned is bool and fresh is bool and wreck == null:
		wreck = Shipwreck.placement(origin, turned)
		if fresh:
			told.emit("wreck")


## HOST. Once a second: is it his night, and is anybody there?
func tick() -> void:
	_thanks.building = building
	_thanks.tick()
	_look_after_wreck()
	if _job < 0 or WorkerThreadPool.is_task_completed(_job):
		_wait()
		var by := _lamp_near(HEARD_OF)
		if by != "" and not _sides.has(by):
			_look_out(by)
	if not now.is_valid():
		return
	var t := float(now.call())
	var hour := fposmod(t, 1.0) * 24.0
	var night := hour >= StorySync.NIGHT_FROM or hour < StorySync.NIGHT_TO
	if fight != null:
		if fight.over == "" and not night and not called:
			fight.leave("dawn")
		return
	var days := float(ship_days.call()) if ship_days.is_valid() else 0.0
	if days <= 0.0:
		return
	if not is_finite(last):
		last = t - days + 2.0  # (a world he has not been to: the night after the Bell Thief's first)
	if last > t:
		last = t  # (somebody has set the clock back)
	var due := t - last >= days - 0.4
	if due and hour >= RaidSync.DUSK and hour < StorySync.NIGHT_FROM and t - _said_on >= 0.5 and _lamp_near(HEARD_OF) != "":
		_said_on = t
		_tell_all("dusk")
	if due and night and not (busy.is_valid() and busy.call()):
		begin()


## HOST. His ship comes out of the fog. `p_called`: /ship, so he stays whatever the hour.
func begin(p_called := false) -> bool:
	var key := _lamp_near(COMES)
	if fight != null or key == "":
		return false
	_wait()
	if not _sides.has(key):
		_look_out(key)
		_wait()
	var cell: Vector3i = structures.lamps[key].cell
	var f := MistShip.new()
	f.hard = hardness.call() if hardness.is_valid() else 1.0
	f.begin(key, _middle(cell), _sides[key][0],
		_people().values().filter(func(at: Vector3) -> bool: return at.distance_to(_middle(cell)) < NEAR).size())
	fight = f
	called = p_called
	last = float(now.call()) if now.is_valid() else 0.0
	_tell_all("out")
	return true


## HOST.
func step(delta: float) -> void:
	var all := _people()
	var was := fight.over
	if was == "" and not structures.lamps.get(fight.key, {}).get("lit", false):
		fight.leave("gone")  # (somebody has taken the light out of it themselves)
	elif was == "" and not all.values().any(func(at: Vector3) -> bool: return at.distance_to(fight.lamp) < NEAR):
		fight.leave("dawn")  # (nobody left to play with: the lamp burns on)
	fight.step(delta)
	if fight.over != was:
		_ended(all)
	_since += delta
	if _since >= EVERY or fight.gone:
		_since = 0.0
		for peer: int in all:
			if peer != local_peer and (all[peer] as Vector3).distance_to(fight.lamp) < SEEN:
				_send(peer, &"ship_state", [fight.state()])
	if fight.gone:
		fight = null


func _ended(all: Dictionary) -> void:
	_thanks.building = building
	if fight.over == "driven":
		for peer: int in fight.helped:
			var g := _thanks.give(peer, THANKS, GLASS)
			if not g.ok:
				continue
			if peer == local_peer:
				prize.emit(g.keepsake, g.full)
			else:
				_send(peer, &"ship_prize", [g.keepsake, g.full])
	elif fight.over == "gone":
		_put_out(all)
		if ship_days.is_valid():
			last -= maxf(float(ship_days.call()) - SOONER, 0.0)
	_tell_all(fight.over)


## The lamp goes out; what burned in it is somebody's again.
func _put_out(all: Dictionary) -> void:
	var lamp: Dictionary = structures.lamps.get(fight.key, {})
	if not lamp.get("lit", false):
		return
	var item := building.registry.item_for_block(building.block_at(lamp.cell))
	building.world_edit(lamp.cell, TerrainGenerator.AIR)
	var peers := all.keys()
	peers.sort_custom(func(a: int, b: int) -> bool: return (all[a] as Vector3).distance_to(fight.lamp) < (all[b] as Vector3).distance_to(fight.lamp))
	if item != "" and not peers.is_empty():
		_thanks.give(peers[0], {item: 1}, "")


## HOST.
func handle_steer(peer: int, dir: Vector3) -> bool:
	var at: Variant = _people().get(peer)
	return fight != null and at != null and fight.steer(peer, at, dir)


## HOST.
func handle_swat(peer: int, i: int) -> bool:
	var at: Variant = _people().get(peer)
	return fight != null and at != null and fight.swat(peer, i, at)


func to_save() -> Dictionary:
	var out := {"last": last} if is_finite(last) else {}
	if wreck != null:
		out["wreck"] = [wreck.origin.x, wreck.origin.y, wreck.origin.z, wreck.structure.size.x > wreck.structure.size.z]
	return out


func load_saved(d: Variant) -> void:
	if d is Dictionary and (d.get("last") is float or d.get("last") is int) and is_finite(float(d.last)):
		last = float(d.last)
	if d is Dictionary and d.get("wreck") is Array and (d.wreck as Array).size() == 4 and d.wreck[3] is bool \
			and (d.wreck as Array).slice(0, 3).all(func(n: Variant) -> bool: return (n is float or n is int) and is_finite(float(n))):
		wreck = Shipwreck.placement(Vector3i(int(d.wreck[0]), int(d.wreck[1]), int(d.wreck[2])), d.wreck[3])


# --- Every peer -----------------------------------------------------------------------------------

func request_steer(dir: Vector3) -> void:
	if is_host:
		handle_steer(local_peer, dir)
	else:
		_send(1, &"req_ship_steer", [dir])


func request_swat(i: int) -> void:
	if is_host:
		handle_swat(local_peer, i)
	else:
		_send(1, &"req_ship_swat", [i])


func _about(at: Vector3) -> bool:
	return fight != null and fight.over == "" and at.distance_to(fight.lamp) < SEEN


## Where the compass leads while he is about, for a player at `at`, or null: up to the lamp; and once there, to his ship.
func goal(at: Vector3) -> Variant:
	return null if not _about(at) else fight.ship() if fight.is_up(at) else fight.lamp


## For the card of what is to do here.
func goals_at(at: Vector3) -> Dictionary:
	if not _about(at):
		return {}
	var lines: Array = [] if fight.is_up(at) else [{"text": Strings.t("ship.goal.up"), "done": false}]
	lines.append({"text": Strings.t("ship.goal.hull", {"n": ceili(fight.hull * 100.0)}), "done": false})
	lines.append({"text": Strings.t("ship.goal.flame", {"n": ceili(fight.flame * 100.0)}), "done": false})
	return {"title": Strings.t("ship.goal.title"), "lines": lines}


func _tell_all(what: String) -> void:
	for peer: int in _people():
		if peer != local_peer:
			_send(peer, &"ship_told", [what])
	told.emit(what)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func req_ship_steer(dir: Variant) -> void:
	if is_host and dir is Vector3:
		handle_steer(multiplayer.get_remote_sender_id(), dir)


@rpc("any_peer", "call_remote", "reliable")
func req_ship_swat(i: Variant) -> void:
	if is_host and i is int:
		handle_swat(multiplayer.get_remote_sender_id(), i)


@rpc("authority", "call_remote", "reliable")
func ship_told(what: Variant) -> void:
	if what is String and what != "" and (what in ["dusk", "out"] or MistShip.OVERS.has(what)):
		told.emit(what)


@rpc("authority", "call_remote", "reliable")
func ship_prize(glass: Variant, full: Variant) -> void:
	if glass is bool and full is bool:
		prize.emit(glass, full)


@rpc("authority", "call_remote", "unreliable_ordered")
func ship_state(d: Variant) -> void:
	receive_state(d)


func receive_state(d: Variant) -> void:
	var f := fight if fight != null else MistShip.new()
	if f.take(d):
		fight = null if f.gone else f
		_silent = 0.0


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
