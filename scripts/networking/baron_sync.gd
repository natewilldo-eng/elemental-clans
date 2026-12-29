class_name BaronSync
extends Node
## S20-5: the evenings when Cassius Vane, the Sky Baron, comes to Larkfield (SkyBaron): once its three jobs are done, on the next evening that
## somebody is there; and again every Difficulty.baron_days days after he was beaten or had his way. In a Peaceful world he never fights: he
## throws the letters down and is gone.
##
## HOST decides everything: when he comes, who fires, what is hit, whom the hawks shake, and what those who beat him are given. Saved with the
## airfield: when he was last there (AirfieldSync.vane_last), and that he has been beaten (`won`).
##
##   H -> C   baron_told(what)        "dusk", "out", and how it ended (SkyBaron.OVERS)
##   H -> C   baron_state(state)      SkyBaron.state(), ten times a second to everybody near
##   H -> C   baron_prize(cap, full)  you helped: something from his hold (cap: his goggles too; full: some of it waits until there is room)
##   C -> H   req_baron_fire(from, dir)   I fire a flare

signal told(what: String)
signal prize(cap: bool, full: bool)
## HOST. `peer` has something new to wear.
signal keepsake_given(peer: int)

const EVERY := 0.1
const SEEN := 420.0
const NEAR := 230.0
const DUSK := 16.5
const FROM := 17.5
const TO := 22.0
const KEEPSAKE := "pilot_goggles"
const THANKS := {"glass": 4, "iron_ingot": 3}
## A flare begins no further than this from whoever fires it.
const ARM := 6.0

var is_host := true
var local_peer := 1
var field: AirfieldSync
var building: BuildingController
var accessories: AccessoryStore
## Callable() -> {peer: Node3D}; Callable(peer) -> String: a player's ID; Callable() -> float: the time now in days.
var bodies: Callable
var id_for: Callable
var now: Callable
## HOST. Callable() -> float: how hard; how many days between two visits (0: he never fights).
var hardness: Callable
var baron_days: Callable
## HOST. Callable() -> bool: another villain is about.
var busy: Callable
var transport: Callable

var fight: SkyBaron = null
var called := false

var _tick := 0.0
var _since := 0.0
var _said_on := -1000.0
var _silent := 0.0
var _thanks := Thanks.new()


func _physics_process(delta: float) -> void:
	if is_host:
		if field == null or field.field.is_empty():
			return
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


## The middle of the strip, at its height: where the fight's places are counted from.
func center() -> Vector3:
	var f := field.field
	return Vector3(f.center.x, float(f.y) + 1.0, f.center.y)


func lamps() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var strip: StructurePlacer.Placement = field.field.pieces.strip
	for m in strip.structure.markers:
		if m.type == "strip_lamp":
			out.append(Vector3(strip.to_world(m.pos)) + Vector3(0.5, 0.6, 0.5) - center())
	return out


func _people() -> Dictionary:
	var out := {}
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if is_instance_valid(all[peer]):
			out[peer] = (all[peer] as Node3D).global_position
	return out


func _near(reach: float) -> int:
	return _people().values().filter(func(at: Vector3) -> bool: return at.distance_to(center()) < reach).size()


# --- Host -----------------------------------------------------------------------------------------

## HOST. Once a second: is it his evening, and is anybody there?
func tick() -> void:
	_thanks.building = building
	_thanks.tick()
	if fight != null or not now.is_valid() or not field.is_ready():
		return
	var t := float(now.call())
	var hour := fposmod(t, 1.0) * 24.0
	var days := float(baron_days.call()) if baron_days.is_valid() else 0.0
	if days <= 0.0:
		if not field.won and _near(NEAR) > 0:
			field.beaten()
			_tell_all("peaceful")
		return
	if field.vane_last > t:
		field.vane_last = t  # (somebody has set the clock back)
	if t - field.vane_last < days - 0.4 or _near(NEAR) == 0:
		return
	if hour >= DUSK and hour < FROM and t - _said_on >= 0.5:
		_said_on = t
		_tell_all("dusk")
	if hour >= FROM and hour < TO and not (busy.is_valid() and busy.call()):
		begin()


## HOST. His airship comes over the hills. `p_called`: /vane.
func begin(p_called := false) -> bool:
	if fight != null or field.field.is_empty() or _near(NEAR) == 0:
		return false
	fight = SkyBaron.new()
	fight.begin(lamps(), _near(NEAR), hardness.call() if hardness.is_valid() else 1.0)
	called = p_called
	field.vane_last = float(now.call()) if now.is_valid() else 0.0
	_tell_all("out")
	return true


## HOST.
func step(delta: float) -> void:
	var all := _people()
	var there := {}
	for peer: int in all:
		if (all[peer] as Vector3).distance_to(center()) < SEEN:
			there[peer] = {"pos": all[peer] - center(), "up": field.planes != null and field.planes.is_flying(peer)}
	var was := fight.over
	if was == "" and there.is_empty():
		fight.leave("left")
	for peer: int in fight.step(delta, there):
		var p := field.planes.of(peer) if field.planes != null else null
		if p != null:
			p.flight().shaken = SkyBaron.SHAKES
	if fight.over != was:
		_ended()
	_since += delta
	if _since >= EVERY or fight.gone:
		_since = 0.0
		for peer: int in there:
			if peer != local_peer:
				_send(peer, &"baron_state", [fight.state()])
	if fight.gone:
		fight = null


func _ended() -> void:
	if fight.over == "beaten":
		field.beaten()
		_thanks.building = building
		for peer: int in fight.helped:
			var g := _thanks.give(peer, THANKS, "")
			if not g.ok:
				continue
			var id: String = id_for.call(peer) if id_for.is_valid() else ""
			var cap := id != "" and accessories != null and accessories.give(id, KEEPSAKE)
			if cap:
				keepsake_given.emit(peer)
			if peer == local_peer:
				prize.emit(cap, g.full)
			else:
				_send(peer, &"baron_prize", [cap, g.full])
	elif fight.over == "dark" and baron_days.is_valid():
		field.vane_last -= maxf(float(baron_days.call()) - 1.0, 0.0)  # (another try the next evening)
	_tell_all(fight.over)


## HOST. `from` and `dir` in the world.
func handle_fire(peer: int, from: Variant, dir: Variant) -> bool:
	if fight == null or not from is Vector3 or not dir is Vector3 or not (from as Vector3).is_finite():
		return false
	var at: Variant = _people().get(peer)
	return at != null and (from as Vector3).distance_to((at as Vector3) + Vector3(0, 1.5, 0)) <= ARM and fight.fire(peer, from - center(), dir)


# --- Every peer -----------------------------------------------------------------------------------

func request_fire(from: Vector3, dir: Vector3) -> void:
	if is_host:
		handle_fire(local_peer, from, dir)
	else:
		_send(1, &"req_baron_fire", [from, dir])


func _about(at: Vector3) -> bool:
	return fight != null and fight.over == "" and not field.field.is_empty() and at.distance_to(center()) < SEEN


## Where the compass leads while he is about, or null.
func goal(at: Vector3) -> Variant:
	return null if not _about(at) else center() + (fight.kite if fight.act == "chase" else fight.ship())


func goals_at(at: Vector3) -> Dictionary:
	if not _about(at):
		return {}
	var lines: Array = []
	if fight.act == "chase":
		lines.append({"text": Strings.t("baron.goal.kite", {"n": ceili(fight.nerve * 100.0)}), "done": false})
	else:
		lines.append({"text": Strings.t("baron.goal.engines", {"n": 4 - fight.engines_out()}), "done": false})
		lines.append({"text": Strings.t("baron.goal.lamps", {"n": fight.lamps_lit(), "all": fight.lit.size()}), "done": false})
	return {"title": Strings.t("baron.goal.title"), "lines": lines}


func _tell_all(what: String) -> void:
	for peer: int in _people():
		if peer != local_peer:
			_send(peer, &"baron_told", [what])
	told.emit(what)


@rpc("any_peer", "call_remote", "reliable")
func req_baron_fire(from: Variant, dir: Variant) -> void:
	if is_host:
		handle_fire(multiplayer.get_remote_sender_id(), from, dir)


@rpc("authority", "call_remote", "reliable")
func baron_told(what: Variant) -> void:
	if what is String and what != "" and (what in ["dusk", "out", "peaceful"] or SkyBaron.OVERS.has(what)):
		told.emit(what)


@rpc("authority", "call_remote", "reliable")
func baron_prize(cap: Variant, full: Variant) -> void:
	if cap is bool and full is bool:
		prize.emit(cap, full)


@rpc("authority", "call_remote", "unreliable_ordered")
func baron_state(d: Variant) -> void:
	receive_state(d)


func receive_state(d: Variant) -> void:
	if field == null or field.field.is_empty():
		return
	var f := fight
	if f == null:
		f = SkyBaron.new()
		f.begin(lamps(), 1)
	if f.take(d):
		fight = null if f.gone else f
		_silent = 0.0


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
