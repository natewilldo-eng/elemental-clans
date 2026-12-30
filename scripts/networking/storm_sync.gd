class_name StormSync
extends Node
## S23-3: waking the four wind towers of the Storm Isles (StormTowers). The HOST decides and keeps which turn, and how far each of the others
## has come (saved as "storm"). It lets the lightning strike on the Anvil; the gusts of the Bellows everybody works out alone (StormWinds), and
## the fights are CombatSync's, which asks here where the storm's creatures may be. On an isle whose tower turns it is calm for good.
##
##   C -> H   req_storm()                     a guest who is ready asks how things stand
##   C -> H   req_storm_use(what)             a right click on a sail, a wheel or the brake (StormTowers.thing)
##   H -> C   storm_now(state)                {"turning": [], "rods": [], "sails": [], "wheels": [seconds left, ...], "calm": the storm is over}
##   H -> C   storm_mark(at)                  lightning will strike there in StormTowers.GLOWS seconds
##   H -> C   storm_told(what)                "ui.storm.<what>" for this player alone
##
## Debug: /storm 1 to 4 goes to an isle; /storm wake wakes the tower of the isle you are on (host).

## Every peer. Tower `i` turns now.
signal woke(i: int)
signal changed
signal told(what: String)
## Every peer: the ground at `at` begins to glow.
signal marked(at: Vector3)

const REACH := 4.2
const SHARE := 90.0
const THANKS := {"light_shard": 6, "skystone": 3, "iron_ingot": 2}
const CHECK := 0.5

var building: BuildingController
var combat: CombatSync
## S23-4: whoever built the storm.
var wright: WrightSync
var world_seed := 0
var is_host := true
var local_peer := 1
var bodies: Callable
var allow: Callable
var transport: Callable

var turning: Dictionary = {}  # isle -> true
var rods: Dictionary = {}     # those that have been struck
var sails: Dictionary = {}    # those that are back
var wheels: Array[float] = [0.0, 0.0, 0.0]

## S23-4: the Stormwright has been beaten, and the storm is over. (While he is back for another round: `stirred`.)
var calm := false
var stirred := false

var _strikes: Array = []  # HOST. [where, seconds left]
var _next := 3.0
var _thanks := Thanks.new()
var _since := 0.0
var rng := RandomNumberGenerator.new()


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	StormIsles.eye_open = false
	StormIsles.calm_on = {}
	rng.randomize()
	_thanks.building = building
	if not is_host:
		_send(1, &"req_storm", [])


## Whether the storm's creatures may be at `at`: on an isle whose tower stands still.
func is_wild(at: Vector3) -> bool:
	var i := StormTowers.isle_of(world_seed, at)
	return i > 0 and not turning.has(i)


func state() -> Dictionary:
	return {"turning": turning.keys(), "rods": rods.keys(), "sails": sails.keys(), "wheels": wheels.duplicate(), "calm": calm and not stirred}


func to_save() -> Dictionary:
	return {"turning": turning.keys(), "rods": rods.keys(), "sails": sails.keys(), "calm": calm}


# --- Host -------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if building == null or not StormIsles.exists():
		return
	for i in wheels.size():
		wheels[i] = maxf(wheels[i] - delta, 0.0)
	if not is_host:
		return
	_since += delta
	if _since >= CHECK:
		_since = 0.0
		_thanks.tick()
		if wright != null:
			wright.tick()
	lighten(delta)


func _people() -> Dictionary:
	return combat._people(bodies.call()) if combat != null and bodies.is_valid() else {}


## HOST. The lightning over the Anvil, as long as its tower sleeps and somebody is there; and on the Eye while he is out.
func lighten(delta: float) -> void:
	var on_anvil := not turning.has(StormTowers.ANVIL)
	var on_eye := wright != null and wright.is_on()
	if not on_anvil and not on_eye:
		_strikes.clear()
		return
	var people := _people()
	var there := people.values().filter(func(p: Vector3) -> bool:
		return on_anvil and StormTowers.isle_of(world_seed, p) == StormTowers.ANVIL or on_eye and StormIsles.on_eye(world_seed, p))
	for s: Array in _strikes.duplicate():
		s[1] -= delta
		if s[1] <= 0.0:
			_strikes.erase(s)
			strike(s[0], people)
	if there.is_empty():
		_next = 3.0
		return
	_next -= delta
	if _next > 0.0:
		return
	_next = rng.randf_range(StormTowers.STRIKE_EVERY.x, StormTowers.STRIKE_EVERY.y)
	if on_eye:  # (seldom, but again and again while he holds up his rod)
		_next = 1.5 if combat.fight.foes.values().any(func(f: CrystalFight.Foe) -> bool: return f.act == "rod") else _next * 1.8
	var at: Vector3 = there[rng.randi() % there.size()]
	var y := RaidSync.ground(building, at + Vector3(0, 0.2, 0), 5)
	if not is_nan(y):
		mark(Vector3(at.x, y, at.z))


## HOST. The ground glows at `at`.
func mark(at: Vector3) -> void:
	_strikes.append([at, StormTowers.GLOWS])
	_tell_all(&"storm_mark", [at])
	marked.emit(at)


## HOST. It strikes at `at`: into a rod that is near, and whoever has not stepped away.
func strike(at: Vector3, people: Dictionary) -> void:
	var fight := combat.fight
	if not combat.peaceful():
		var looks := {}
		fight.blast(null, at, StormTowers.STRIKES, StormTowers.STRIKE_HURTS, people, looks)
	for f: CrystalFight.Foe in fight.foes.values():
		if GaleWalker.struck(fight, f, at) or f.kind == GaleWalker.KIND:
			continue
		if f.pos.distance_to(at) < StormTowers.STRIKES:
			fight.hurt(f, StormTowers.STRIKE_BREAKS, 0)
	var all := StormTowers.rods(world_seed)
	for i in all.size():
		if not rods.has(i) and Vector2(all[i].x - at.x, all[i].z - at.z).length() < StormTowers.DRAWS:
			rods[i] = true
			if rods.size() == all.size():
				wake(StormTowers.ANVIL)
			else:
				_tell_state()
				_say_near(at, "rod")
			return


func request_use(what: String) -> void:
	if is_host:
		handle_use(local_peer, what)
	else:
		_send(1, &"req_storm_use", [what])


## HOST. Returns "" or why not.
func handle_use(peer: int, what: Variant) -> String:
	var at: Variant = StormTowers.thing(world_seed, what) if what is String and StormIsles.exists() else null
	if at == null:
		return "malformed"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) or (body as Node3D).global_position.distance_to(at) > REACH:
		return "too_far"
	var kind: String = (what as String).get_slice("_", 0)
	var n := (what as String).right(1).to_int()
	match kind:
		"sail":
			if turning.has(StormTowers.ORCHARD) or sails.has(n):
				return "done"
			sails[n] = true
			if sails.size() == StormTowers.SAILS:
				wake(StormTowers.ORCHARD)
			else:
				_say_near(at, "sail")
		"wheel":
			if turning.has(StormTowers.BELLOWS):
				return "done"
			wheels[n] = StormTowers.RUNS
			if wheels.all(func(left: float) -> bool: return left > 0.0):
				wake(StormTowers.BELLOWS)
			else:
				_say_near(at, "wheel")
		"engine":
			return wright.begin() if wright != null and StormIsles.eye_open else "shut"
		"brake":
			if turning.has(StormTowers.WRECK):
				return "done"
			if not combat.waves.is_empty():
				return "busy"
			if not combat.begin_waves(CombatSync.STORM):
				wake(StormTowers.WRECK)  # (Peaceful)
			else:
				_say_near(at, "brake")
	_tell_state()
	return ""


## HOST. S23-4: the engine stands still: the storm is over, for good.
func quiet() -> void:
	calm = true
	stirred = false
	_settle()
	_tell_state()


## HOST. He is at it again (WrightSync).
func stir() -> void:
	stirred = calm
	_settle()
	_tell_state()


## HOST. He has gone back to his work, or away: as calm as it was before.
func let_be() -> void:
	if stirred:
		stirred = false
		_settle()
		_tell_state()


## Every peer. What the isles go by (StormIsles).
func _settle() -> void:
	StormIsles.eye_open = turning.size() == StormTowers.TOWERS.size()
	StormIsles.calm_on = turning.duplicate()
	if calm and not stirred:
		StormIsles.calm_on[StormIsles.EYE] = true


## HOST. The fight at the Wreck is over.
func fought(won: bool) -> void:
	if won:
		wake(StormTowers.WRECK)
	else:
		_say_near(StormTowers.brake(world_seed), "stuck")


## HOST. Tower `i` turns, and everybody who is there has thanks.
func wake(i: int) -> void:
	if not is_host or turning.has(i) or not i in StormTowers.TOWERS:
		return
	_turn(i)
	_tell_state()
	var at := StormTowers.hub(world_seed, i)
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(at) < SHARE:
			var g := _thanks.give(peer, THANKS, "")
			if g.ok and g.full:
				_tell(peer, "full")


func _say_near(at: Vector3, what: String) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(at) < SHARE:
			_tell(peer, what)


func _tell(peer: int, what: String) -> void:
	if peer == local_peer:
		told.emit(what)
	else:
		_send(peer, &"storm_told", [what])


func _tell_state() -> void:
	_tell_all(&"storm_now", [state()])
	changed.emit()


func _tell_all(method: StringName, args: Array) -> void:
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, method, args)


# --- Every peer -------------------------------------------------------------------------------------

func _turn(i: int, aloud := true) -> void:
	if turning.has(i):
		return
	turning[i] = true
	_settle()
	if aloud:
		woke.emit(i)


## Can `what` be used now?
func in_use(what: String) -> bool:
	if what.begins_with("sail"):
		return not turning.has(StormTowers.ORCHARD) and not sails.has(what.right(1).to_int())
	if what.begins_with("wheel"):
		return not turning.has(StormTowers.BELLOWS)
	if what == "engine":
		return StormIsles.eye_open and wright != null and not wright.is_on()
	return not turning.has(StormTowers.WRECK) and combat.waves.is_empty()


## What the goal card says at `at`.
func goals_at(at: Vector3) -> Dictionary:
	if not StormIsles.here(world_seed, at):
		return {}
	var i := int(StormIsles.at(world_seed, floori(at.x), floori(at.z)).get("id", -1))
	if i == StormIsles.LANDING:
		return {"title": Strings.t("storm.goal.landing"), "lines": [
			{"text": Strings.t("storm.goal.towers", {"n": turning.size()}), "done": turning.size() == StormTowers.TOWERS.size()}]
			+ ([{"text": Strings.t("storm.goal.to_eye"), "done": calm}] if StormIsles.eye_open else [])}
	if i == StormIsles.EYE and not calm:
		return {"title": Strings.t("storm.goal.title_5"), "lines": [{"text": Strings.t("storm.goal.lever"), "done": false}]}
	if not i in StormTowers.TOWERS or turning.has(i):
		return {}
	var lines: Array = [{"text": Strings.t("storm.goal.do_%d" % i), "done": false}]
	match i:
		StormTowers.ANVIL:
			lines.append({"text": Strings.t("storm.goal.rods", {"n": rods.size(), "all": StormTowers.rods(world_seed).size()}), "done": false})
		StormTowers.ORCHARD:
			lines.append({"text": Strings.t("storm.goal.sails", {"n": sails.size(), "all": StormTowers.SAILS}), "done": false})
		StormTowers.BELLOWS:
			var on := wheels.filter(func(left: float) -> bool: return left > 0.0)
			lines.append({"text": Strings.t("storm.goal.wheels", {"n": on.size(), "all": StormTowers.WHEELS}), "done": false})
			if not on.is_empty():
				lines.append({"text": Strings.t("storm.goal.runs", {"n": ceili(on.min())}), "done": false})
	return {"title": Strings.t("storm.goal.title_%d" % i), "lines": lines}


## How things stand, from the host or from the save. Anything odd in it is left out.
func receive(d: Variant, aloud := true) -> void:
	if not d is Dictionary:
		return
	rods = _numbers(d.get("rods"), 0, 5)
	sails = _numbers(d.get("sails"), 0, StormTowers.SAILS)
	var left: Variant = d.get("wheels")
	if left is Array and left.size() == wheels.size() and left.all(func(v: Variant) -> bool: return v is float and is_finite(v)):
		for i in wheels.size():
			wheels[i] = clampf(left[i], 0.0, StormTowers.RUNS)
	for i: int in _numbers(d.get("turning"), 1, 5):
		_turn(i, aloud)
	calm = d.get("calm") is bool and d.calm
	_settle()
	changed.emit()


static func _numbers(v: Variant, from: int, to: int) -> Dictionary:
	var out := {}
	if v is Array:
		for e: Variant in v:
			if (e is int or e is float and is_finite(e)) and int(e) >= from and int(e) < to:
				out[int(e)] = true
	return out


# --- Messages ---------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_storm() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"storm_now", [state()])


@rpc("any_peer", "call_remote", "reliable")
func req_storm_use(what: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_use(sender, what)


var _heard := false

@rpc("authority", "call_remote", "reliable")
func storm_now(d: Variant) -> void:
	receive(d, _heard)  # (what turned before they came is no news)
	_heard = true


@rpc("authority", "call_remote", "reliable")
func storm_mark(at: Variant) -> void:
	if at is Vector3 and (at as Vector3).is_finite():
		marked.emit(at)


@rpc("authority", "call_remote", "reliable")
func storm_told(what: Variant) -> void:
	if what is String and Strings.has("ui.storm.%s" % what):
		told.emit(what)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
