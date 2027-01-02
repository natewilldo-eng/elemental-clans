class_name GledeSync
extends Node
## S28-4: Corvin Glede, the Lampeater, in the hall of the six stones under Underhaven's woods (DeepHolds.great, docs/UNDERWORLD.md). Once one great lamp of each kind
## burns (GreatLamps.ready_now) somebody can pull the cloth from his false sun: then he comes. The rules are Lampeater's, and CombatSync runs them as waves (GLEDE).
## The HOST begins it, keeps the six lamps, thanks everybody at the end, and saves "glede". He can be called again. In a Peaceful world he lets himself be talked round.
##
##   C -> H   req_glede()               a guest who is ready asks how things stand
##   C -> H   req_glede_use(i)          a right click: -1 on the cloth, or on the stone of lamp i
##   H -> C   glede_now(beaten)
##   H -> C   glede_lamps(list)         which of the six burn; [] for none of it
##   H -> C   glede_told(what)          "glede.he.<what>": what he calls out
##   H -> C   glede_prize(cap, full)    you were there: something to wear, and what waits until there is room
##
## Debug: /under glede [1 to 3] calls him (from that stage on), /under beaten (host).

signal told(what: String)
signal prize(cap: bool, full: bool)
signal changed
## HOST. `peer` has something new to wear.
signal keepsake_given(peer: int)
## Every peer: lamp `i` is lit, or goes out.
signal lamp_changed(i: int, burns: bool)

const KEEPSAKE := "lampwright_cap"
const THANKS := {"light_shard": 24, "moonsilver": 8, "sunstone": 8, "deep_lamp": 4}
const SEEN := 110.0
const REACH := 4.8
const SAYS: Array[String] = ["come", "sun", "dark"]
const SOFT_AFTER := 12.0

var is_host := true
var local_peer := 1
var world_seed := 0
var combat: CombatSync
var lamps: GreatLamps
var building: BuildingController
var accessories: AccessoryStore
var bodies: Callable
var id_for: Callable
var allow: Callable
var transport: Callable

var beaten := false
## Every peer. Which of the six burn, while he is there; and where their stones stand.
var burn: Array[bool] = []
var stones: Array[Vector3] = []

var _wave := -1
var _since := 0.0
var _soft := 0.0
var _thanks := Thanks.new()


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	_thanks.building = building
	if not exists():
		return
	stones = DeepHolds.stones(DeepHolds.great(world_seed))
	combat.waves_changed.connect(_on_waves)
	if not is_host:
		_send(1, &"req_glede", [])


func exists() -> bool:
	return not DeepHolds.great(world_seed).is_empty()


func to_save() -> Dictionary:
	return {"beaten": beaten}


func load_saved(d: Variant) -> void:
	beaten = d is Dictionary and d.get("beaten") is bool and d.beaten
	changed.emit()


## Is he here now?
func is_on() -> bool:
	return combat != null and combat.waves.get("spire") == CombatSync.GLEDE


## The middle of the hall, on its floor.
static func middle(p_seed: int) -> Vector3:
	var h := DeepHolds.great(p_seed)
	return Vector3(h.center.x + 0.5, h.floor + 1.0, h.center.y + 0.5) if not h.is_empty() else Vector3.INF


## Where he and his sun may go.
func in_hall(at: Vector3) -> bool:
	var m := middle(world_seed)
	return m.is_finite() and absf(at.y - m.y) < 12.0 and Vector2(at.x - m.x, at.z - m.z).length() < Lampeater.OUT + 2.0


# --- Host -------------------------------------------------------------------------------------------

func request_use(i: int) -> void:
	if is_host:
		handle_use(local_peer, i)
	else:
		_send(1, &"req_glede_use", [i])


## HOST. A right click on the cloth over his sun (-1) or on the stone of lamp `i`. Returns "" or why not.
func handle_use(peer: int, i: Variant) -> String:
	if not i is int or not exists() or lamps == null or not lamps.ready_now() and not is_on():
		return "not_yet"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	if not body is Node3D or not is_instance_valid(body):
		return "malformed"
	var at := (body as Node3D).global_position
	if i >= 0:
		return "" if is_on() and Lampeater.relight(combat.fight, i, at) else "no"
	return begin() if at.distance_to(middle(world_seed)) < REACH + 1.5 else "too_far"


func begin() -> String:
	if not is_host or is_on() or not combat.waves.is_empty():
		return "busy"
	if combat.peaceful():
		beaten = true
		_tell_state()
		_say("peace")
		return ""
	combat.fight.peak = middle(world_seed)
	combat.fight.lamp_at = stones
	Lampeater.set_lamps(combat.fight, true)
	for f: CrystalFight.Foe in combat.fight.foes.values():  # (what hunts down here runs from him)
		combat.fight.sink(f)
	return "" if combat.begin_waves(CombatSync.GLEDE) else "busy"


## HOST. The fight is over (CombatSync).
func fought(won: bool) -> void:
	combat.fight.lamps.clear()
	_watch_lamps()
	_say("beaten" if won else "left")
	if not won:
		return
	beaten = true
	_tell_state()
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if not is_instance_valid(all[peer]) or (all[peer] as Node3D).global_position.distance_to(middle(world_seed)) > SEEN:
			continue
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
			_send(peer, &"glede_prize", [cap, g.full])


## HOST. Whoever is thrown there does not break a leg as well.
func soft(peer: int) -> bool:
	if not is_on() and _soft <= 0.0:
		return false
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	return body is Node3D and is_instance_valid(body) and (body as Node3D).global_position.distance_to(middle(world_seed)) < 60.0


func _process(delta: float) -> void:
	if not is_host or building == null or not exists():
		return
	_soft = SOFT_AFTER if is_on() else maxf(_soft - delta, 0.0)
	_watch_lamps()
	_since += delta
	if _since > 1.0:  # (what did not fit into somebody's pack)
		_since = 0.0
		_thanks.tick()


## HOST. Tells everybody when a lamp has changed.
func _watch_lamps() -> void:
	if combat.fight.lamps == burn:
		return
	var now: Array[bool] = combat.fight.lamps.duplicate()
	receive_lamps(now)
	_tell_all(&"glede_lamps", [now])


func _say(what: String) -> void:
	_tell_all(&"glede_told", [what])
	told.emit(what)


func _tell_state() -> void:
	_tell_all(&"glede_now", [beaten])
	changed.emit()


func _tell_all(method: StringName, args: Array) -> void:
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, method, args)


# --- Every peer -------------------------------------------------------------------------------------

func _on_waves() -> void:
	var now := int(combat.waves.wave) if is_on() else -1
	if now != _wave and now >= 0 and now < SAYS.size():
		told.emit(SAYS[now])
	_wave = now


## What a right click on the cloth would do now: "call", "again" or "".
func use_now() -> String:
	if lamps == null or not lamps.ready_now() or combat == null or not combat.waves.is_empty():
		return ""
	return "again" if beaten else "call"


## For the card of what is to do here.
func goals_at(at: Vector3) -> Dictionary:
	if not exists() or lamps == null or at.distance_to(middle(world_seed)) > 48.0:
		return {}
	var title := Strings.t("glede.goal.title")
	if not is_on():
		if beaten:
			return {}
		if not lamps.ready_now():
			return {"title": title, "lines": [{"text": Strings.t("glede.goal.lamps", {"n": lamps.kinds().size(), "all": LampTrials.KINDS.size()}), "done": false}]}
		return {"title": title, "lines": [{"text": Strings.t("glede.goal.call"), "done": false}, {"text": Strings.t("glede.goal.ready"), "done": false}]}
	var wave := clampi(int(combat.waves.wave), 0, Lampeater.WAVES - 1)
	var it: Array = combat.shown.values().filter(func(f: Dictionary) -> bool: return f.kind in Lampeater.KINDS)
	var act: String = it[0].act if not it.is_empty() else ""
	var lines := [{"text": Strings.t("combat.goal.stage", {"n": wave + 1, "all": Lampeater.WAVES}), "done": false},
		{"text": Strings.t("glede.goal.whole", {"n": ceili(float(it[0].whole) * 100.0) if not it.is_empty() else 100}), "done": false}]
	var how := "open" if act in ["reel", "drink"] else "gather" if act == "gather" else "do_%d" % wave
	lines.append({"text": Strings.t("glede.goal.%s" % how, {"n": burn.count(true), "all": Lampeater.needed(people_near())}), "done": false})
	return {"title": title, "lines": lines}


func people_near() -> int:
	var n := 0
	for b: Variant in (bodies.call() as Dictionary).values() if bodies.is_valid() else []:
		n += int(is_instance_valid(b) and (b as Node3D).global_position.distance_to(middle(world_seed)) < 40.0)
	return maxi(n, 1)


func receive_lamps(d: Variant) -> void:
	if not d is Array or not (d as Array).size() in [0, stones.size()] or not (d as Array).all(func(v: Variant) -> bool: return v is bool):
		return
	var was := burn
	burn = []
	burn.assign(d)
	for i in burn.size():
		if i >= was.size() or was[i] != burn[i]:
			lamp_changed.emit(i, burn[i])


# --- Messages -----------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_glede() -> void:
	if is_host and building != null:
		var sender := multiplayer.get_remote_sender_id()
		_send(sender, &"glede_now", [beaten])
		_send(sender, &"glede_lamps", [burn])


@rpc("any_peer", "call_remote", "reliable")
func req_glede_use(i: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_use(sender, i)


@rpc("authority", "call_remote", "reliable")
func glede_now(p_beaten: Variant) -> void:
	if p_beaten is bool:
		beaten = p_beaten
		changed.emit()


@rpc("authority", "call_remote", "reliable")
func glede_lamps(d: Variant) -> void:
	receive_lamps(d)


@rpc("authority", "call_remote", "reliable")
func glede_told(what: Variant) -> void:
	if what is String and Strings.has("glede.he.%s" % what):
		told.emit(what)


@rpc("authority", "call_remote", "reliable")
func glede_prize(cap: Variant, full: Variant) -> void:
	if cap is bool and full is bool:
		prize.emit(cap, full)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
