class_name WrightSync
extends Node
## S23-4: the last fight on the Storm Isles, on the Eye, once its four towers turn: the Stormwright, who built the storm. Somebody pulls the
## lever of his engine (StormTowers.thing "engine"), and he comes. The HOST decides everything: first he is in the air with his iron kites
## (StormKites), then on foot in his machine (GaleWalker: waves of CombatSync), with lightning all the while (StormSync). When the machine
## breaks he runs, the engine stands still and the storm is over (StormSync.calm, saved). He can be called back for another round.
## If everybody has gone he goes back to his work; the lever begins it again. In a Peaceful world the lever simply stops the engine.
##
##   H -> C   wright_state(state)     StormKites.state(), ten times a second to everybody near
##   H -> C   wright_told(what)       "storm.he.<what>": what he calls out
##   H -> C   wright_prize(cloak, full)  you were there: something to wear (cloak), and what waits until there is room (full)
##   C -> H   req_wright_fire(from, dir)  I fire a flare
##
## Debug: /storm eye opens the way there; /storm wright begins the fight, /storm walker its second half (host).

signal told(what: String)
signal prize(cloak: bool, full: bool)
## HOST. `peer` has something new to wear.
signal keepsake_given(peer: int)

const EVERY := 0.1
const SEEN := 260.0
## Whoever is this near the middle of the Eye is in the fight; and after so long with nobody there it is over.
const NEAR := 120.0
const GIVEN_UP := 25.0
const KEEPSAKE := "storm_cloak"
const THANKS := {"storm_glass": 5, "light_shard": 16, "skystone": 4, "iron_ingot": 4}
const ARM := 6.0
const IRON_HURTS := 2.0

var is_host := true
var local_peer := 1
var storm: StormSync
var combat: CombatSync
var planes: PlaneFleet
var building: BuildingController
var accessories: AccessoryStore
var bodies: Callable
var id_for: Callable
var transport: Callable

## The first half, while it goes on.
var fight: StormKites = null
var _since := 0.0
var _silent := 0.0
var _nobody := 0.0
var _thanks := Thanks.new()


## The middle of the Eye, on its ground.
func center() -> Vector3:
	return StormTowers.eye_ground(storm.world_seed)


## Is he out there now, in the air or on foot?
func is_on() -> bool:
	return fight != null or combat.waves.get("spire") == CombatSync.EYE


func _physics_process(delta: float) -> void:
	if storm == null or not StormIsles.exists():
		return
	if is_host:
		if fight != null:
			step(delta)
	elif fight != null:
		_silent += delta
		if _silent > 3.0:
			fight = null


# --- Host -------------------------------------------------------------------------------------------

## HOST. The lever has been pulled. "" or why not.
func begin() -> String:
	if is_on():
		return "busy"
	if combat.peaceful():
		storm.quiet()
		return ""
	if not combat.waves.is_empty():
		return "busy"
	storm.stir()
	if int(combat._reached.get(CombatSync.EYE, 0)) > 0:  # (they have had him down before: on from there)
		return "" if combat.begin_waves(CombatSync.EYE) else "busy"
	fight = StormKites.new()
	fight.gather(_there().size(), Difficulty.crystal(combat._level()).fast)
	_nobody = 0.0
	_tell_all("come")
	return ""


func _there() -> Dictionary:
	var out := {}
	var all := combat._people(bodies.call()) if bodies.is_valid() else {}
	var c := center()
	for peer: int in all:
		if (all[peer] as Vector3).distance_to(c) < NEAR:
			out[peer] = {"pos": all[peer] - c, "up": planes != null and planes.is_flying(peer)}
	return out


## HOST.
func step(delta: float) -> void:
	var there := _there()
	_nobody = 0.0 if not there.is_empty() else _nobody + delta
	var was := [fight.act, fight.over]
	if _nobody > GIVEN_UP:
		fight.leave("left")
	for peer: int in fight.step(delta, there):
		var p := planes.of(peer) if planes != null else null
		if there[peer].up and p != null:
			p.flight().shaken = SkyBaron.SHAKES
		else:
			var at: Vector3 = there[peer].pos + center()
			var body: Node3D = (bodies.call() as Dictionary)[peer]
			combat.fight.blast(null, at, 0.5, IRON_HURTS, {peer: at}, {peer: -body.global_basis.z}, "iron_kite")
	if fight.act != was[0] and fight.act in ["chase", "sink"]:
		_tell_all(fight.act)
	if fight.over != was[1] and fight.over == "left":
		storm.let_be()
		_tell_all("left")
	_since += delta
	if _since >= EVERY or fight.gone:
		_since = 0.0
		var c := center()
		var all: Dictionary = bodies.call() if bodies.is_valid() else {}
		for peer: int in all:
			if peer != local_peer and is_instance_valid(all[peer]) and (all[peer] as Node3D).global_position.distance_to(c) < SEEN:
				_send(peer, &"wright_state", [fight.state()])
	if fight.gone:
		var beaten := fight.over == "beaten"
		fight = null
		if beaten and combat.begin_waves(CombatSync.EYE):
			_tell_all("walker")


## HOST. The second half is over (CombatSync).
func fought(won: bool) -> void:
	if not won:
		storm.let_be()
		_tell_all("left")
		return
	_tell_all("beaten")
	storm.quiet()
	_thanks.building = building
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if not is_instance_valid(all[peer]) or (all[peer] as Node3D).global_position.distance_to(center()) > SEEN:
			continue
		var g := _thanks.give(peer, THANKS, "")
		if not g.ok:
			continue
		var id: String = id_for.call(peer) if id_for.is_valid() else ""
		var cloak := id != "" and accessories != null and accessories.give(id, KEEPSAKE)
		if cloak:
			keepsake_given.emit(peer)
		if peer == local_peer:
			prize.emit(cloak, g.full)
		else:
			_send(peer, &"wright_prize", [cloak, g.full])


## HOST. Once a second or so (StormSync): what did not fit into somebody's pack.
func tick() -> void:
	_thanks.building = building
	_thanks.tick()


## HOST. `from` and `dir` in the world.
func handle_fire(peer: int, from: Variant, dir: Variant) -> bool:
	if fight == null or not from is Vector3 or not dir is Vector3 or not (from as Vector3).is_finite() or not bodies.is_valid():
		return false
	var at: Variant = combat._people(bodies.call()).get(peer)
	return at != null and (from as Vector3).distance_to((at as Vector3) + Vector3(0, 1.5, 0)) <= ARM and fight.fire(peer, from - center(), dir)


# --- Every peer -------------------------------------------------------------------------------------

func request_fire(from: Vector3, dir: Vector3) -> void:
	if is_host:
		handle_fire(local_peer, from, dir)
	else:
		_send(1, &"req_wright_fire", [from, dir])


## For the card of what is to do here.
func goals_at(at: Vector3) -> Dictionary:
	if fight == null or fight.over != "" or at.distance_to(center()) > SEEN:
		return {}
	var alone := fight.act == "chase"
	return {"title": Strings.t("storm.goal.title_5"), "lines": [
		{"text": Strings.t("storm.goal.him", {"n": ceili(fight.nerve * 100.0)}) if alone else Strings.t("storm.goal.irons", {"n": fight.irons.size()}), "done": false},
		{"text": Strings.t("storm.goal.flares"), "done": false}]}


func receive_state(d: Variant) -> void:
	var f := fight if fight != null else StormKites.new()
	if f.take(d):
		fight = null if f.gone else f
		_silent = 0.0


func _tell_all(what: String) -> void:
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, &"wright_told", [what])
	told.emit(what)


@rpc("any_peer", "call_remote", "reliable")
func req_wright_fire(from: Variant, dir: Variant) -> void:
	if is_host and storm != null:
		handle_fire(multiplayer.get_remote_sender_id(), from, dir)


@rpc("authority", "call_remote", "unreliable_ordered")
func wright_state(d: Variant) -> void:
	receive_state(d)


@rpc("authority", "call_remote", "reliable")
func wright_told(what: Variant) -> void:
	if what is String and Strings.has("storm.he.%s" % what):
		told.emit(what)


@rpc("authority", "call_remote", "reliable")
func wright_prize(cloak: Variant, full: Variant) -> void:
	if cloak is bool and full is bool:
		prize.emit(cloak, full)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
