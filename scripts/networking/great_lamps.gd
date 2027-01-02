class_name GreatLamps
extends Node
## S28-4: the great lamps of Underhaven: the HOST runs what it takes to light each (LampTrials) and keeps which burn (saved as `great_lamps`). One lamp of each of the
## three kinds, and the hall of the six stones can be found (`ready_now`): there the Lampeater waits (GledeSync). Whoever has been in one lamphold hears where the next is.
##
##   C -> H   req_lamps()                         how do things stand?
##   C -> H   req_lamp_use(hold id, i)            a right click: on crystal or wheel i, on the bowl of fire (0), or on the lamp itself (-1)
##   H -> C   lamps_now(lit, spark, wheels, flames)
##   H -> C   lamps_told(what)                    "ui.lamps.<what>"
##
## Debug: /under lamps lights one of each kind (host).

signal told(what: String)
signal changed
signal was_lit(hold: Dictionary)

const SEEN := 60.0
const MOST := 512
const THANKS := {"light_shard": 8, "moonsilver": 2, "sunstone": 2}

var building: BuildingController
var world_seed := 0
var is_host := true
var local_peer := 1
var bodies: Callable
var allow: Callable
var transport: Callable
## HOST. Callable(Vector3) -> bool: does a light burn near? Optional.
var bright: Callable
var compass: CompassSync

## Every peer. Hold id -> its kind, for the lamps that burn.
var lit: Dictionary = {}
## Every peer. {hold, at: which crystal, n: caught so far, left: seconds}, or {}.
var spark: Dictionary = {}
## Every peer. Hold id -> [seconds each wheel stays open].
var wheels: Dictionary = {}
## Every peer. peer -> seconds their flame burns.
var flames: Dictionary = {}
var rng := RandomNumberGenerator.new()

var _since := 0.0
var _slow := 0.0
var _lighting := false
var _missed := 0
var _thanks := Thanks.new()


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	_thanks.building = building
	rng.randomize()
	if not DeepLands.exists():
		return
	if is_host:
		var before := building.keep_block
		building.keep_block = func(cell: Vector3i) -> String:
			var why: String = str(before.call(cell)) if before.is_valid() else ""
			return why if why != "" or cell.y >= Underhaven.FROM else "lamp" if is_kept(cell) else ""
	else:
		_send(1, &"req_lamps", [])


## Nobody takes away a great lamp, what it stands on, or a stone of the great hall.
func is_kept(cell: Vector3i) -> bool:
	if _lighting:
		return false
	var h := DeepHolds.by_square(world_seed, cell.x & ~15, cell.z & ~15)
	if h.is_empty():
		return false
	var off := Vector2(cell.x - int(h.center.x), cell.z - int(h.center.y))
	if h.kind == DeepHolds.SUN:
		return off.length() < DeepHolds.SUN_HALL + 1.0 and cell.y >= int(h.floor) - 1 and Underhaven.block_at(world_seed, cell.x, cell.y, cell.z) != TerrainGenerator.AIR
	return cell == h.lamp or off.length() < 2.1 and cell.y >= int(h.floor) and cell.y < h.lamp.y


func to_save() -> Dictionary:
	return {"lit": lit.duplicate()}


func load_saved(d: Variant) -> void:
	lit = _read_lit(d.get("lit")) if d is Dictionary else {}
	changed.emit()


static func _read_lit(d: Variant) -> Dictionary:
	var out := {}
	if d is Dictionary:
		for id: Variant in d:
			if id is String and (id as String).length() <= 24 and d[id] is String and d[id] in LampTrials.KINDS and out.size() < MOST:
				out[id] = d[id]
	return out


## Which kinds burn already.
func kinds() -> Array[String]:
	var out: Array[String] = []
	for k: String in lit.values():
		if not k in out:
			out.append(k)
	return out


func ready_now() -> bool:
	return kinds().size() == LampTrials.KINDS.size()


## The lamphold somebody at `at` is in or near, or {}.
func hold_at(at: Vector3, reach := 75.0) -> Dictionary:
	if at.y >= Underhaven.FROM:
		return {}
	var best := {}
	for h in DeepHolds.near(world_seed, Vector2(at.x, at.z), reach):
		if h.kind != DeepHolds.SUN and (best.is_empty() or Vector2(h.center).distance_squared_to(Vector2(at.x, at.z)) < Vector2(best.center).distance_squared_to(Vector2(at.x, at.z))):
			best = h
	return best


# --- Host -------------------------------------------------------------------------------------------

func request(id: String, i: int) -> void:
	if is_host:
		handle(local_peer, id, i)
	else:
		_send(1, &"req_lamp_use", [id, i])


## HOST. A right click of `peer` on thing `i` of lamphold `id` (-1: the lamp). Returns "" or why not.
func handle(peer: int, id: Variant, i: Variant) -> String:
	if not id is String or not i is int:
		return "malformed"
	var h := DeepHolds.by_id(world_seed, id)
	if h.is_empty() or h.kind == DeepHolds.SUN:
		return "malformed"
	if lit.has(h.id):
		return "burns"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	var spots := LampTrials.spots(world_seed, h)
	if not body is Node3D or not is_instance_valid(body) or int(i) < -1 or int(i) >= spots.size():
		return "malformed"
	var at := Vector3(h.lamp) + Vector3(0.5, -2.0, 0.5) if i == -1 else spots[i]
	if (body as Node3D).global_position.distance_to(at) > LampTrials.REACH + 1.5:
		return "too_far"
	match h.kind as String:
		"crystal":
			return _strike(peer, h, i)
		"ember":
			if i == -1:
				return _say(peer, "how_ember")
			if not wheels.has(h.id):
				wheels[h.id] = [0.0, 0.0, 0.0]
			wheels[h.id][i] = LampTrials.OPEN_FOR
			if (wheels[h.id] as Array).all(func(t: float) -> bool: return t > 0.0):
				wheels.erase(h.id)
				_light(h)
			else:
				_tell_state()
		"sea":
			if i == 0:
				flames[peer] = LampTrials.BURNS_FOR
				_say(peer, "carry")
				_tell_state()
			elif not flames.has(peer):
				return _say(peer, "how_sea")
			else:
				flames.erase(peer)
				_light(h)
	return ""


func _strike(peer: int, h: Dictionary, i: int) -> String:
	if i == -1:
		return _say(peer, "how_crystal")
	if spark.get("hold") != h.id:
		if not spark.is_empty():
			return "busy"
		if i != 0:
			return "dark"
		spark = {"hold": h.id, "at": 0, "n": 0, "left": 1.0}
		_missed = 0
	elif int(spark.at) != i:
		return "dark"
	_missed = 0
	spark.n += 1
	if int(spark.n) >= LampTrials.CATCHES:
		spark = {}
		_light(h)
	else:
		_jump(h)
	return ""


## The spark jumps on: to a crystal beside it if only one person is there, else to any.
func _jump(h: Dictionary) -> void:
	var people := 0
	for b: Variant in (bodies.call() as Dictionary).values() if bodies.is_valid() else []:
		people += int(is_instance_valid(b) and (b as Node3D).global_position.distance_to(Vector3(h.lamp)) < 30.0)
	var by := ([1, -1] if people < 2 else [1, 2, 3, 4, 5]) as Array
	spark.at = posmod(int(spark.at) + int(by[rng.randi() % by.size()]), LampTrials.POSTS)
	spark.left = LampTrials.sits(spark.n)
	_tell_state()


## HOST. The lamp of `h` burns again.
func _light(h: Dictionary) -> void:
	lit[h.id] = h.kind
	_lighting = true  # (nobody else may change it)
	building.world_edit(h.lamp, TerrainGenerator.DEEP_LAMP_LIT)
	_lighting = false
	var n := kinds().size()
	_tell_state()
	_say_all("all" if ready_now() and lit.values().count(h.kind) == 1 else "lit_%d" % n if lit.values().count(h.kind) == 1 else "another", h)
	was_lit.emit(h)
	for peer: int in _around(h, SEEN):
		_thanks.give(peer, THANKS, "")
	_rumors()


func _around(h: Dictionary, reach: float) -> Array:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	return all.keys().filter(func(p: int) -> bool: return is_instance_valid(all[p]) and (all[p] as Node3D).global_position.distance_to(Vector3(h.center.x, h.floor, h.center.y)) < reach)


func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if building == null or not DeepLands.exists():
		return
	if not spark.is_empty():
		spark.left = float(spark.left) - delta
	for id: String in wheels:
		for i in 3:
			wheels[id][i] = maxf(float(wheels[id][i]) - delta, 0.0)
	for peer: int in flames:
		flames[peer] = float(flames[peer]) - delta
	if not is_host:
		return
	if not spark.is_empty() and float(spark.left) <= 0.0:
		_missed += 1
		spark.n = maxi(int(spark.n) - 1, 0)
		var h := DeepHolds.by_id(world_seed, spark.hold)
		if _missed >= 3 or h.is_empty():
			spark = {}
			_tell_state()
		else:
			_jump(h)
	for id: String in wheels.keys():
		if (wheels[id] as Array).all(func(t: float) -> bool: return t <= 0.0):
			wheels.erase(id)
			_tell_state()
	_since += delta
	if _since >= 0.25:
		_check_flames()
		_slow += _since
		_since = 0.0
		if _slow >= 3.0:
			_slow = 0.0
			_rumors()
			_thanks.tick()


func _check_flames() -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in flames.keys():
		var b: Variant = all.get(peer)
		var why := ""
		if not is_instance_valid(b) or not b is Node3D:
			flames.erase(peer)
			_tell_state()
			continue
		var at := (b as Node3D).global_position
		if BlockLibrary.is_water(building.block_at(Vector3i((at + Vector3(0, 0.7, 0)).floor()))):
			why = "wet"
		elif float(flames[peer]) <= 0.0:
			why = "burnt"
		elif at.y >= Underhaven.FROM:
			why = "far"
		elif float(flames[peer]) < LampTrials.BURNS_FOR - 8.0 and bright.is_valid() and bool(bright.call(at)):
			flames[peer] = LampTrials.BURNS_FOR
			_tell_state()
		if why != "":
			flames.erase(peer)
			_say(peer, why)
			_tell_state()


## HOST. Where to go next: whoever stands in a lamphold hears of the nearest one of each kind that is still dark, and once all three burn of the great hall.
func _rumors() -> void:
	if compass == null or not bodies.is_valid():
		return
	var all: Dictionary = bodies.call()
	for peer: int in all:
		if not is_instance_valid(all[peer]) or (all[peer] as Node3D).global_position.y >= Underhaven.FROM:
			continue
		var at := (all[peer] as Node3D).global_position
		if ready_now():
			if not DeepHolds.great(world_seed).is_empty():
				compass.add_rumor(peer, "k_sun")
			continue
		if hold_at(at, 14.0).is_empty():
			continue
		for next: Dictionary in next_ones(at):
			if compass.add_rumor(peer, next.id):
				_say(peer, "heard")


## The nearest lamphold of each kind whose lamp is still dark everywhere.
func next_ones(at: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var burn := kinds()
	for kind in LampTrials.KINDS:
		if kind in burn:
			continue
		var best := {}
		for h in DeepHolds.near(world_seed, Vector2(at.x, at.z), 900.0):
			if h.kind == kind and (best.is_empty() or Vector2(h.center).distance_squared_to(Vector2(at.x, at.z)) < Vector2(best.center).distance_squared_to(Vector2(at.x, at.z))):
				best = h
		if not best.is_empty():
			out.append(best)
	return out


func _say(peer: int, what: String) -> String:
	if peer == local_peer:
		told.emit(what)
	else:
		_send(peer, &"lamps_told", [what])
	return what


func _say_all(what: String, h: Dictionary) -> void:
	for peer: int in _around(h, 220.0):
		_say(peer, what)


func _tell_state() -> void:
	changed.emit()
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, &"lamps_now", [lit, spark, wheels, flames])


# --- Every peer -------------------------------------------------------------------------------------

## For the card of what is to do here.
func goals_at(at: Vector3) -> Dictionary:
	var h := hold_at(at)
	if h.is_empty() or Vector3(h.lamp).distance_to(at) > 62.0 or lit.has(h.id):
		return {}
	var lines := [{"text": Strings.t("ui.lamps.goal_%s" % h.kind), "done": false}]
	if h.kind == "crystal" and spark.get("hold") == h.id:
		lines.append({"text": Strings.t("ui.lamps.goal_sparks", {"n": spark.n, "all": LampTrials.CATCHES}), "done": false})
	if h.kind == "sea" and flames.has(local_peer):
		lines.append({"text": Strings.t("ui.lamps.goal_flame", {"n": ceili(maxf(flames[local_peer], 0.0))}), "done": false})
	lines.append({"text": Strings.t("ui.lamps.goal_all", {"n": kinds().size(), "all": LampTrials.KINDS.size()}), "done": false})
	return {"title": Strings.t("ui.lamps.goal"), "lines": lines}


func receive(p_lit: Variant, p_spark: Variant, p_wheels: Variant, p_flames: Variant) -> void:
	if not (p_lit is Dictionary and p_spark is Dictionary and p_wheels is Dictionary and p_flames is Dictionary):
		return
	lit = _read_lit(p_lit)
	spark = p_spark if p_spark.get("hold") is String and p_spark.get("at") is int and p_spark.get("n") is int and p_spark.get("left") is float else {}
	wheels = {}
	for id: Variant in p_wheels:
		if id is String and p_wheels[id] is Array and (p_wheels[id] as Array).size() == 3 and (p_wheels[id] as Array).all(func(v: Variant) -> bool: return v is float) and wheels.size() < 64:
			wheels[id] = p_wheels[id]
	flames = {}
	for peer: Variant in p_flames:
		if peer is int and p_flames[peer] is float and flames.size() < 64:
			flames[peer] = p_flames[peer]
	changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func req_lamps() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"lamps_now", [lit, spark, wheels, flames])


@rpc("any_peer", "call_remote", "reliable")
func req_lamp_use(id: Variant, i: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle(sender, id, i)


@rpc("authority", "call_remote", "reliable")
func lamps_now(p_lit: Variant, p_spark: Variant, p_wheels: Variant, p_flames: Variant) -> void:
	receive(p_lit, p_spark, p_wheels, p_flames)


@rpc("authority", "call_remote", "reliable")
func lamps_told(what: Variant) -> void:
	if what is String and Strings.has("ui.lamps.%s" % what):
		told.emit(what)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
