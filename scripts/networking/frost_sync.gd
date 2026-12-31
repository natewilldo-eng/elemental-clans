class_name FrostSync
extends Node
## S25-2: what there is to do on the way up Hoarfell (FrostTrials). The HOST decides: whose flame still burns and what it has melted, which bells rang in
## time, how far the winches are, and whether the beacon has its pieces. Saved as "frost". The gusts and the cracking ice everybody works out for their own
## player. The creatures are CombatSync's (FrostFoes).
##
##   C -> H   req_frost()             a guest who is ready asks how things stand
##   C -> H   req_frost_use(what)     a right click (FrostTrials.thing): "fire", "beacon"
##   H -> C   frost_now(state)        {"won": [...], "free": [bundles], "shut": [winches], "ready": bool}
##   H -> C   frost_live(d)           [flames {peer: 0..1}, bundles, bells rung, seconds left for them, winches]; to those near, six a second
##   H -> C   frost_note(what, n)     "free", "bell", "hush", "shut", "ready", "lit", "out"
##   H -> C   frost_told(what)        "ui.frost.<what>" for this player alone
##
## Debug: /cold win gives you the piece of the step you are on, /cold beacon all three (host).

signal won_trial(i: int)
signal changed
signal told(what: String)
signal noted(what: String, n: int)
## Every peer: the hook of the player here is about to come loose.
signal cracking(at: Vector3)

const REACH := 4.2
const SHARE := 90.0
const EVERY := 0.16
const SEEN := 130.0
const THANKS := {"light_shard": 6, "coal": 6, "iron_ingot": 2}
const THANKS_BEACON := {"light_shard": 16, "skystone": 4, "storm_glass": 2}

var building: BuildingController
var combat: CombatSync
var world_seed := 0
var is_host := true
var local_peer := 1
var bodies: Callable
var allow: Callable
var transport: Callable
var me: Callable
var seconds: Callable
## Callable() -> String: the world's difficulty.
var level: Callable

var won: Dictionary = {}    # trial -> true
var free: Dictionary = {}   # bundle -> true
var shut: Dictionary = {}   # winch -> true
var ready_now := false      # the beacon has all its pieces
# How things are going, on every peer near them.
var flames: Dictionary = {}
var melted: Array[float] = [0.0, 0.0, 0.0, 0.0]
var rung: Dictionary = {}
var bells_left := 0.0
var turned: Array[float] = [0.0, 0.0, 0.0]

var _since := 0.0
var _was: Dictionary = {}  # HOST. peer -> where they were
var _held := 0.0           # how long the hook of the player here holds in ice that cracks
var _held_at := Vector3.ZERO
var _said_crack := false
var _warned := false
var _taught: Dictionary = {}
var _heard := false
var _thanks := Thanks.new()


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	_thanks.building = building
	if combat != null:
		combat.happened.connect(_on_fight)
	if not is_host:
		_send(1, &"req_frost", [])


func now() -> float:
	return float(seconds.call()) if seconds.is_valid() else 0.0


func state() -> Dictionary:
	return {"won": won.keys(), "free": free.keys(), "shut": shut.keys(), "ready": ready_now}


func to_save() -> Dictionary:
	return state()


func _solid(c: Vector3i) -> bool:
	return BuildingController.is_solid(building.block_at(c))


func in_lee(at: Vector3) -> bool:
	return FrostTrials.in_lee(world_seed, at, _solid)


## How the wind pushes somebody at `at` now.
func wind_at(at: Vector3) -> Vector3:
	if Hoarfell.calm or won.has(FrostTrials.WINCHES) or not FrostTrials.is_windy(world_seed, at):
		return Vector3.ZERO
	var g := FrostTrials.gust(now())
	if g < 0.05 or in_lee(at):
		return Vector3.ZERO
	return FrostTrials.wind_way(world_seed, at) * g * FrostTrials.GUST * (0.5 if level.is_valid() and level.call() == Difficulty.PEACEFUL else 1.0)


## Whether the creatures of the ice may be at `at`: anywhere on the mountain but near the camps, and while they have somebody's flame or bells to disturb
## they do it from a little way off.
func is_wild(at: Vector3) -> bool:
	if not Hoarfell.exists() or Hoarfell.calm or at.y < TerrainGenerator.SEA_LEVEL + 1.0 or at.y > Hoarfell.TOP - 2.0 or not Hoarfell.near(world_seed, at, Hoarfell.EDGES[0]):
		return false
	for f: Vector3i in Hoarfell.fires(world_seed):
		if Vector3(f).distance_to(at) < 12.0:
			return false
	return true


## Which step `at` is on, for who lives there.
static func step_of(at: Vector3) -> int:
	return 0 if at.y < Hoarfell.LEVELS[0] + 8.0 else 1 if at.y < Hoarfell.LEVELS[2] - 6.0 else 2


# --- The player here -----------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if building == null or not Hoarfell.exists():
		return
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null:
		return
	p.gust = Vector3.ZERO
	if not p.riding and not p.sleeping and not p.dazed and not p.waiting_for_ground:
		var blows := wind_at(p.global_position)
		p.gust = blows
		if blows != Vector3.ZERO:
			p.push_velocity = blows
			if not _warned:
				_warned = true
				told.emit("wind")
	_strain(p, delta)


## The ice their hook holds in cracks, and gives way.
func _strain(p: PlayerController, delta: float) -> void:
	var holds := p.hook != Vector3.ZERO and p.is_holding() and p.hook_key().is_empty() and not won.has(FrostTrials.BELLS) \
			and FrostTrials.cracks(world_seed, p.hook_cell(), building.block_at(p.hook_cell()))
	if not holds or _held_at.distance_to(p.hook) > 0.05:
		_held = 0.0
		_held_at = p.hook
		_said_crack = false
		return
	_held += delta
	if _held > FrostTrials.CRACKS_AT and not _said_crack:
		_said_crack = true
		cracking.emit(p.hook)
	if _held > FrostTrials.HOLDS:
		_held = 0.0
		cracking.emit(p.hook)
		p.let_go()
		told.emit("cracked")


## A shearwing is through somebody's rope: whose hook is there falls.
func _on_fight(list: Array) -> void:
	var p: PlayerController = me.call() if me.is_valid() else null
	for e: Array in list:
		if e[0] == "snip" and p != null and e[1] == local_peer and p.hook != Vector3.ZERO:
			p.let_go(false)
			told.emit("snipped")
		elif e[0] in ["cutting", "spring"] and p != null and not _taught.has(e[0]) and (e[2] as Vector3).distance_to(p.global_position) < 20.0:
			_taught[e[0]] = true
			told.emit(e[0])


# --- Host -----------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if building == null or not Hoarfell.exists():
		return
	bells_left = maxf(bells_left - delta, 0.0)
	if not is_host:
		return
	_since += delta
	if _since >= EVERY:
		step(_since)
		_thanks.tick()
		_since = 0.0


## HOST. One step of everything.
func step(delta: float) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var people := {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and Hoarfell.near(world_seed, (all[peer] as Node3D).global_position, Hoarfell.REACH + 20.0):
			people[peer] = (all[peer] as Node3D).global_position
	var had := not flames.is_empty()
	_carry(delta, people, all)
	_ring(people)
	_wind(delta, people)
	_was = people
	if people.is_empty() and not had:
		return
	var live := [flames, melted, rung.keys(), bells_left, turned]
	for peer: int in people:
		if peer != local_peer:
			_send(peer, &"frost_live", [live])


func _carry(delta: float, people: Dictionary, all: Dictionary) -> void:
	var gust := FrostTrials.gust(now())
	for peer: int in flames.keys():
		if not people.has(peer) or won.has(FrostTrials.THAW):
			flames.erase(peer)
			continue
		var at: Vector3 = people[peer]
		var ran := (at - (_was.get(peer, at) as Vector3)).length() / maxf(delta, 0.01) > 5.2
		var blows := gust
		if blows > 0.05:
			var look := CrystalFight._flat(-(all[peer] as Node3D).global_basis.z).normalized()
			if look.dot(FrostTrials.wind_way(world_seed, at)) > FrostTrials.SHIELDS or in_lee(at):
				blows = 0.0
		var wet := BlockLibrary.is_water(building.block_at(Vector3i((at + Vector3(0, 0.6, 0)).floor())))
		flames[peer] = 0.0 if wet else FrostTrials.burn(flames[peer], delta, ran, blows)
		if flames[peer] <= 0.0:
			flames.erase(peer)
			_note("out", peer)
			_tell(peer, "out")
	if won.has(FrostTrials.THAW) or flames.is_empty():
		return
	for peer: int in people:  # (one flame lights another)
		for other: int in flames.keys():
			if other != peer and float(flames[other]) > float(flames.get(peer, 0.0)) + 0.1 and (people[other] as Vector3).distance_to(people[peer]) < FrostTrials.LIGHTS:
				if not flames.has(peer):
					_note("lit", peer)
				flames[peer] = float(flames[other])
	var spots := FrostTrials.bundles(world_seed)
	for i in spots.size():
		if free.has(i):
			continue
		for peer: int in flames:
			if (people[peer] as Vector3).distance_to(spots[i]) < FrostTrials.MELTS:
				melted[i] = minf(melted[i] + delta / FrostTrials.MELT_SECONDS, 1.0)
		if melted[i] >= 1.0:
			free[i] = true
			_note("free", i)
			_tell_state()
	if free.size() >= FrostTrials.BUNDLES:
		win(FrostTrials.THAW)


func bell_seconds() -> float:
	return float({Difficulty.PEACEFUL: 200.0, "gentle": 150.0, "bold": 80.0}.get(level.call() if level.is_valid() else "", 110.0))


func _ring(people: Dictionary) -> void:
	if won.has(FrostTrials.BELLS):
		return
	if not rung.is_empty() and bells_left <= 0.0:
		rung.clear()
		_note("hush", 0)
		_say_near(FrostTrials.spot(world_seed, FrostTrials.BELLS), "hush")
	var spots := FrostTrials.bells(world_seed)
	for peer: int in people:
		var to: Vector3 = (people[peer] as Vector3) + Vector3(0, 1.0, 0)
		var from: Vector3 = (_was.get(peer, people[peer]) as Vector3) + Vector3(0, 1.0, 0)
		if from.distance_to(to) > 8.0:
			from = to  # (they were put somewhere else)
		for i in spots.size():
			if rung.has(i) or Geometry3D.get_closest_point_to_segment(spots[i], from, to).distance_to(spots[i]) > FrostTrials.RINGS:
				continue
			if rung.is_empty():
				bells_left = bell_seconds()
				_say_near(spots[i], "first_bell")
			rung[i] = true
			_note("bell", i)
	if rung.size() >= FrostTrials.BELL_COUNT:
		win(FrostTrials.BELLS)


func _wind(delta: float, people: Dictionary) -> void:
	if won.has(FrostTrials.WINCHES):
		return
	var spots := FrostTrials.winches(world_seed)
	for i in spots.size():
		if shut.has(i):
			turned[i] = 1.0
			continue
		var hands := 0
		for at: Vector3 in people.values():
			hands += 1 if at.distance_to(spots[i]) < FrostTrials.TURNS else 0
		turned[i] = FrostTrials.wind_up(turned[i], delta, hands, FrostTrials.gust(now()))
		if turned[i] >= 1.0:
			shut[i] = true
			_note("shut", i)
			_tell_state()
	if shut.size() >= FrostTrials.WINCH_COUNT:
		win(FrostTrials.WINCHES)


func request_use(what: String) -> void:
	if is_host:
		handle_use(local_peer, what)
	else:
		_send(1, &"req_frost_use", [what])


## HOST. Returns "" or why not.
func handle_use(peer: int, what: Variant) -> String:
	var at: Variant = FrostTrials.thing(world_seed, what) if what is String and Hoarfell.exists() else null
	if at == null:
		return "malformed"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) or (body as Node3D).global_position.distance_to(at) > REACH + 1.5:
		return "too_far"
	if what == "fire":
		if won.has(FrostTrials.THAW):
			return "done"
		if not flames.has(peer):
			_tell(peer, "flame")
		flames[peer] = 1.0
		_note("lit", peer)
		return ""
	if ready_now:
		return "done"
	if won.size() < FrostTrials.COUNT:
		_tell(peer, "no_pieces")
		return "no_pieces"
	ready_now = true
	_tell_state()
	_note("ready", 0)
	_say_near(at, "ready")
	_thank(at, THANKS_BEACON)
	return ""


## HOST. The piece of trial `i` is won, with thanks for everybody there.
func win(i: int) -> void:
	if not is_host or won.has(i) or i < 0 or i >= FrostTrials.COUNT:
		return
	_win(i)
	_tell_state()
	_thank(FrostTrials.spot(world_seed, i), THANKS)


func _thank(at: Vector3, things: Dictionary) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(at) < SHARE:
			var g := _thanks.give(peer, things, "")
			if g.ok and g.full:
				_tell(peer, "full")


func _note(what: String, n: int) -> void:
	_tell_all(&"frost_note", [what, n])
	noted.emit(what, n)


func _say_near(at: Vector3, what: String) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(at) < SHARE:
			_tell(peer, what)


func _tell(peer: int, what: String) -> void:
	if peer == local_peer:
		told.emit(what)
	else:
		_send(peer, &"frost_told", [what])


func _tell_state() -> void:
	_tell_all(&"frost_now", [state()])
	changed.emit()


func _tell_all(method: StringName, args: Array) -> void:
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, method, args)


# --- Every peer -------------------------------------------------------------------------------------------------

func _win(i: int, aloud := true) -> void:
	if won.has(i):
		return
	won[i] = true
	if i == FrostTrials.THAW:
		flames.clear()
		for k in FrostTrials.BUNDLES:
			free[k] = true
	elif i == FrostTrials.WINCHES:
		for k in FrostTrials.WINCH_COUNT:
			shut[k] = true
	if aloud:
		won_trial.emit(i)


func in_use(what: String) -> bool:
	return not won.has(FrostTrials.THAW) if what == "fire" else not ready_now


## What the goal card says at `at`.
func goals_at(at: Vector3) -> Dictionary:
	if not Hoarfell.exists() or ready_now or not Hoarfell.near(world_seed, at) or at.y < TerrainGenerator.SEA_LEVEL - 1.0:
		return {}
	var i := FrostTrials.at_trial(world_seed, at)
	if i >= 0 and not won.has(i):
		var lines: Array = [{"text": Strings.t("frost.goal.do_%d" % i), "done": false}]
		match i:
			FrostTrials.THAW:
				lines.append({"text": Strings.t("frost.goal.free", {"n": free.size(), "all": FrostTrials.BUNDLES}), "done": false})
				if flames.has(local_peer):
					lines.append({"text": Strings.t("frost.goal.flame", {"n": ceili(float(flames[local_peer]) * 100.0)}), "done": false})
			FrostTrials.BELLS:
				lines.append({"text": Strings.t("frost.goal.bells", {"n": rung.size(), "all": FrostTrials.BELL_COUNT}), "done": false})
				if not rung.is_empty():
					lines.append({"text": Strings.t("frost.goal.time", {"n": ceili(bells_left)}), "done": false})
			FrostTrials.WINCHES:
				lines.append({"text": Strings.t("frost.goal.winches", {"n": shut.size(), "all": FrostTrials.WINCH_COUNT}), "done": false})
		return {"title": Strings.t("frost.goal.title_%d" % i), "lines": lines}
	var lines: Array = []
	for k in FrostTrials.COUNT:
		lines.append({"text": Strings.t("frost.goal.piece_%d" % k), "done": won.has(k)})
	if won.size() == FrostTrials.COUNT:
		lines = [{"text": Strings.t("frost.goal.set"), "done": false}]
	return {"title": Strings.t("frost.goal.title"), "lines": lines}


## How things stand, from the host or from the save. Anything odd in it is left out.
func receive(d: Variant, aloud := true) -> void:
	if not d is Dictionary:
		return
	for i: int in StormSync._numbers(d.get("free"), 0, FrostTrials.BUNDLES):
		free[i] = true
	for i: int in StormSync._numbers(d.get("shut"), 0, FrostTrials.WINCH_COUNT):
		shut[i] = true
	for i: int in StormSync._numbers(d.get("won"), 0, FrostTrials.COUNT):
		_win(i, aloud)
	ready_now = d.get("ready") is bool and d.ready and won.size() == FrostTrials.COUNT
	changed.emit()


## How things are going, from the host. Anything odd: nothing of it.
func receive_live(d: Variant) -> bool:
	if not d is Array or (d as Array).size() != 5 or not d[0] is Dictionary or (d[0] as Dictionary).size() > 32 or not d[2] is Array or not d[3] is float or not is_finite(d[3]):
		return false
	var lit := {}
	for peer: Variant in d[0]:
		var v: Variant = d[0][peer]
		if not peer is int or not v is float or not is_finite(v):
			return false
		lit[peer] = clampf(v, 0.0, 1.0)
	var lists: Array = []
	for part: Array in [[d[1], FrostTrials.BUNDLES], [d[4], FrostTrials.WINCH_COUNT]]:
		if not part[0] is Array or (part[0] as Array).size() != int(part[1]):
			return false
		var out: Array[float] = []
		for v: Variant in part[0]:
			if not v is float or not is_finite(v):
				return false
			out.append(clampf(v, 0.0, 1.0))
		lists.append(out)
	flames = lit
	melted = lists[0]
	turned = lists[1]
	rung = {}
	for i: int in StormSync._numbers(d[2], 0, FrostTrials.BELL_COUNT):
		rung[i] = true
	bells_left = clampf(d[3], 0.0, 600.0)
	return true


# --- Messages -----------------------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_frost() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"frost_now", [state()])


@rpc("any_peer", "call_remote", "reliable")
func req_frost_use(what: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_use(sender, what)


@rpc("authority", "call_remote", "reliable")
func frost_now(d: Variant) -> void:
	receive(d, _heard)  # (what was won before they came is no news)
	_heard = true


@rpc("authority", "call_remote", "unreliable_ordered")
func frost_live(d: Variant) -> void:
	receive_live(d)


@rpc("authority", "call_remote", "reliable")
func frost_note(what: Variant, n: Variant) -> void:
	if what is String and what in ["free", "bell", "hush", "shut", "ready", "lit", "out"] and n is int and n >= 0 and (n < 5 or what in ["lit", "out"]):
		noted.emit(what, n)


@rpc("authority", "call_remote", "reliable")
func frost_told(what: Variant) -> void:
	if what is String and Strings.has("ui.frost.%s" % what):
		told.emit(what)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
