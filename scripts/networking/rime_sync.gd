class_name RimeSync
extends Node
## S25-3: the Rimewarden on the top of Hoarfell (docs/HOARFELL.md). Once the beacon has its pieces (FrostSync.ready_now) a right click on it calls her; the
## rules are Rimewarden's, and CombatSync runs them as waves (RIME). When her giant is broken the beacon can be lit: then the wind drops, the cold is gone
## and nothing in the ice stirs any more (Hoarfell.calm). The HOST begins it, keeps the slabs of ice, thanks everybody at the end, and saves "rime".
## She can be called back for another round. In a Peaceful world she lets herself be talked round.
##
##   C -> H   req_rime()               a guest who is ready asks how things stand
##   C -> H   req_rime_use()           a right click on the beacon
##   H -> C   rime_now(beaten, lit)
##   H -> C   rime_slabs(list)         how each slab is (Rimewarden.WHOLE_NOW, CRACKING, FALLEN); [] for none
##   H -> C   rime_told(what)          "rime.she.<what>": what she calls out; "lit": the beacon burns
##   H -> C   rime_prize(mantle, full) you were there: something to wear (mantle), and what waits until there is room (full)
##
## Every peer works out for its own player what the avalanche and the giant's breath do, and what a hook thrown at a slab or a hand of ice holds in.
##
## Debug: /cold rime [1 to 3] calls her (from that stage on), /cold lit: she is beaten and the beacon burns (host).

signal told(what: String)
signal prize(mantle: bool, full: bool)
signal changed
## HOST. `peer` has something new to wear.
signal keepsake_given(peer: int)
## Every peer: slab `i` begins to crack, falls or is back.
signal slab_changed(i: int, how: int)

const KEEPSAKE := "rime_mantle"
const THANKS := {"light_shard": 22, "skystone": 6, "storm_glass": 3, "iron_ingot": 6}
const SEEN := 130.0
const REACH := 4.6
const SAYS: Array[String] = ["come", "snow", "giant"]
## A hook thrown past a hand of the giant this near still catches it.
const CATCHES := 1.7
## How long after the fight whoever still falls lands softly.
const SOFT_AFTER := 12.0

var is_host := true
var local_peer := 1
var world_seed := 0
var combat: CombatSync
var frost: FrostSync
var building: BuildingController
var accessories: AccessoryStore
var bodies: Callable
var id_for: Callable
var allow: Callable
var transport: Callable
var me: Callable

var beaten := false
var lit := false:
	set(v):
		lit = v
		Hoarfell.calm = v
## Every peer. How each slab is, while she is there.
var slabs: Array[int] = []
var spots: Array[Vector3] = []

var _wave := -1
var _since := 0.0
var _soft := 0.0
var _thanks := Thanks.new()


func _init() -> void:
	lit = false


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	_thanks.building = building
	if Hoarfell.exists():
		spots = Rimewarden.slab_spots(world_seed)
	combat.waves_changed.connect(_on_waves)
	combat.happened.connect(_on_fight)
	if not is_host:
		_send(1, &"req_rime", [])


func to_save() -> Dictionary:
	return {"beaten": beaten, "lit": lit}


func load_saved(d: Variant) -> void:
	beaten = d is Dictionary and d.get("beaten") is bool and d.beaten
	lit = beaten and d.get("lit") is bool and d.lit
	changed.emit()


## Is she here now?
func is_on() -> bool:
	return combat != null and combat.waves.get("spire") == CombatSync.RIME


## The ground at the beacon.
static func middle(p_seed: int) -> Vector3:
	var c := Hoarfell.middle(p_seed)
	return Vector3(c.x + 0.5, Hoarfell.TOP, c.y + 0.5)


## Where the giant and she may go, and what comes down with them.
func on_top(at: Vector3) -> bool:
	return at.y > Hoarfell.TOP - 3.0 and Hoarfell.near(world_seed, at, Hoarfell.EDGES[3] - 1.0)


# --- Host -------------------------------------------------------------------------------------------

func request_use() -> void:
	if is_host:
		handle_use(local_peer)
	else:
		_send(1, &"req_rime_use", [])


## HOST. A right click on the beacon. Returns "" or why not.
func handle_use(peer: int) -> String:
	if not Hoarfell.exists() or frost == null or not frost.ready_now:
		return "not_yet"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) or (body as Node3D).global_position.distance_to(FrostTrials.beacon(world_seed)) > REACH + 1.5:
		return "too_far"
	if beaten and not lit:
		return light()
	return begin()


func begin() -> String:
	if not is_host or is_on() or not combat.waves.is_empty():
		return "busy"
	if combat.peaceful():
		beaten = true
		_tell_state()
		_say("peace")
		return ""
	combat.fight.peak = middle(world_seed) + Vector3(0, 13.0, 0)
	return "" if combat.begin_waves(CombatSync.RIME) else "busy"


## HOST. The beacon burns again.
func light() -> String:
	if not is_host or lit or is_on():
		return "busy"
	beaten = true
	lit = true
	_tell_state()
	_say("lit")
	return ""


## HOST. The fight is over (CombatSync).
func fought(won: bool) -> void:
	combat.fight.slabs.clear()
	_watch_slabs()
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
		var mantle := id != "" and accessories != null and accessories.give(id, KEEPSAKE)
		if mantle:
			keepsake_given.emit(peer)
		if peer == local_peer:
			prize.emit(mantle, g.full)
		else:
			_send(peer, &"rime_prize", [mantle, g.full])


## HOST. Whoever falls up there lands in deep snow: the climb is punishment enough.
func soft(peer: int) -> bool:
	if not is_on() and _soft <= 0.0:
		return false
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	return body is Node3D and is_instance_valid(body) and Hoarfell.near(world_seed, (body as Node3D).global_position)


func _process(delta: float) -> void:
	if not is_host or building == null:
		return
	_soft = SOFT_AFTER if is_on() else maxf(_soft - delta, 0.0)
	if is_on():
		if combat.fight.slabs.is_empty():
			Rimewarden.raise_slabs(combat.fight, world_seed)
		Rimewarden.tend(combat.fight, delta)
	_watch_slabs()
	_since += delta
	if _since > 1.0:  # (what did not fit into somebody's pack)
		_since = 0.0
		_thanks.tick()


## HOST. Tells everybody when a slab has changed.
func _watch_slabs() -> void:
	var now: Array[int] = []
	for s: Dictionary in combat.fight.slabs:
		now.append(int(s.how))
	if now == slabs:
		return
	receive_slabs(now)
	_tell_all(&"rime_slabs", [now])


func _say(what: String) -> void:
	_tell_all(&"rime_told", [what])
	told.emit(what)


func _tell_state() -> void:
	_tell_all(&"rime_now", [beaten, lit])
	changed.emit()


func _tell_all(method: StringName, args: Array) -> void:
	for peer: int in building.inventories:
		if peer != local_peer:
			_send(peer, method, args)


# --- The player here ----------------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not is_on() or not me.is_valid():
		return
	var p: PlayerController = me.call()
	if p == null or p.riding or p.dazed or p.sleeping:
		return
	var by := push_at(p.global_position)
	if by != Vector3.ZERO:
		p.push_velocity = by


## How the snow or the giant's breath pushes somebody at `at` now.
func push_at(at: Vector3) -> Vector3:
	if not is_on():
		return Vector3.ZERO
	var by := Rimewarden.push(combat.shown, middle(world_seed), at)
	if by == Vector3.ZERO:
		return by
	for s: Dictionary in combat.shown.values():
		if s.kind == Rimewarden.GIANT and s.act == "breath" and combat.wall((s.pos as Vector3) + Vector3(0, 5.0, 0), at + Vector3(0, 1.2, 0)) != null:
			return Vector3.ZERO  # (something stands between them)
	return by


## The giant has shaken somebody off: their hook comes loose.
func _on_fight(list: Array) -> void:
	for e: Array in list:
		if e[0] == "fling" and e[1] == local_peer and me.is_valid() and me.call() != null:
			(me.call() as PlayerController).let_go(false)


## What a hook thrown from `eye` along `way` holds in up here: {key, point, normal}, the nearest; or {} (PlayerController.more_holds).
func hold_for(eye: Vector3, way: Vector3) -> Dictionary:
	if not is_on():
		return {}
	var out := {}
	var least := Grapple.REACH
	for i in mini(slabs.size(), spots.size()):
		if slabs[i] == Rimewarden.FALLEN:
			continue
		var far := Rimewarden.meets(spots[i], eye, way)
		if far < least:
			least = far
			out = {"key": ["slab", i, rim(eye + way * far - spots[i])]}
	for id: int in combat.shown:
		var s: Dictionary = combat.shown[id]
		if s.kind != Rimewarden.GIANT or s.act in ["rise", "reel"]:
			continue
		for side in 2:
			var to := Rimewarden.hand(s.pos, s.yaw, s.act, s.t, side) - eye
			var along := to.dot(way)
			if along > 0.5 and along < least and (to - way * along).length() < CATCHES:
				least = along
				out = {"key": ["hand", id, side]}
	if not out.is_empty():
		out["point"] = holds_at(out.key)
		out["normal"] = Vector3.ZERO
	return out


## Where on its upper rim a hook ends up that has hit a slab at `off` from the middle of its top: it slides there.
static func rim(off: Vector3) -> Vector3:
	var h := Rimewarden.SLAB / 2.0
	var x := clampf(off.x, -h.x + 0.6, h.x - 0.6)
	var z := clampf(off.z, -h.z + 0.6, h.z - 0.6)
	if h.x - absf(off.x) < h.z - absf(off.z):
		return Vector3((h.x + 0.35) * (1.0 if off.x >= 0.0 else -1.0), 0, z)
	return Vector3(x, 0, (h.z + 0.35) * (1.0 if off.z >= 0.0 else -1.0))


## Where the hold `key` is now, or null: it is gone (PlayerController.hold_at).
func holds_at(key: Array) -> Variant:
	if not is_on():
		return null
	if key[0] == "slab":
		return spots[key[1]] + (key[2] as Vector3) if int(key[1]) < slabs.size() and slabs[key[1]] != Rimewarden.FALLEN else null
	var s: Variant = combat.shown.get(key[1])
	if not s is Dictionary or s.act in ["reel", "sink"]:
		return null
	return Rimewarden.hand(s.pos, s.yaw, s.act, s.t, key[2])


## Where somebody who has pulled themselves up to the hold `key` climbs onto, or null (PlayerController.hold_onto).
func ledge_of(key: Array, hands: Vector3) -> Variant:
	if key[0] != "slab" or hands.distance_to(spots[key[1]] + (key[2] as Vector3)) > Grapple.EDGE_NEAR:
		return null
	var in_from := (key[2] as Vector3)
	var h := Rimewarden.SLAB / 2.0
	return spots[key[1]] + Vector3(clampf(in_from.x, -h.x + 0.6, h.x - 0.6), 0.03, clampf(in_from.z, -h.z + 0.6, h.z - 0.6))


# --- Every peer -------------------------------------------------------------------------------------

func _on_waves() -> void:
	var now := int(combat.waves.wave) if is_on() else -1
	if now != _wave and now >= 0 and now < SAYS.size():
		told.emit(SAYS[now])
	_wave = now


## What a right click on the beacon would do now: "call", "light", "again" or "".
func use_now() -> String:
	if frost == null or not frost.ready_now or combat == null or not combat.waves.is_empty():
		return ""
	return "again" if lit else "light" if beaten else "call"


## For the card of what is to do here.
func goals_at(at: Vector3) -> Dictionary:
	if not Hoarfell.exists() or frost == null or not frost.ready_now or at.distance_to(middle(world_seed)) > SEEN or at.y < Hoarfell.LEVELS[2]:
		return {}
	var title := Strings.t("rime.goal.title")
	if not is_on():
		if lit:
			return {}
		if beaten:
			return {"title": title, "lines": [{"text": Strings.t("rime.goal.light"), "done": false}]}
		return {"title": title, "lines": [{"text": Strings.t("rime.goal.call"), "done": false}, {"text": Strings.t("rime.goal.ready"), "done": false}]}
	var wave := int(combat.waves.wave)
	var it: Array = combat.shown.values().filter(func(f: Dictionary) -> bool: return f.kind in [Rimewarden.KIND, Rimewarden.GIANT])
	var act: String = it[0].act if not it.is_empty() else ""
	var how := "snow" if act == "surge" or act == "hop" and wave == 1 else ("lies" if wave >= 2 else "open") if act in ["rest", "reel"] else "do_%d" % clampi(wave, 0, 2)
	return {"title": title, "lines": [
		{"text": Strings.t("combat.goal.stage", {"n": mini(wave + 1, Rimewarden.WAVES), "all": Rimewarden.WAVES}), "done": false},
		{"text": Strings.t("rime.goal.giant" if wave >= 2 else "rime.goal.she", {"n": ceili(float(it[0].whole) * 100.0) if not it.is_empty() else 100}), "done": false},
		{"text": Strings.t("rime.goal.%s" % how), "done": false}]}


func receive_slabs(d: Variant) -> void:
	if not d is Array or not (d as Array).size() in [0, spots.size()]:
		return
	var now: Array[int] = []
	for v: Variant in d:
		if not v is int or v < 0 or v > Rimewarden.FALLEN:
			return
		now.append(v)
	var was := slabs
	slabs = now
	for i in now.size():
		if i >= was.size() or was[i] != now[i]:
			slab_changed.emit(i, now[i])


# --- Messages -----------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_rime() -> void:
	if is_host and building != null:
		var sender := multiplayer.get_remote_sender_id()
		_send(sender, &"rime_now", [beaten, lit])
		_send(sender, &"rime_slabs", [slabs])


@rpc("any_peer", "call_remote", "reliable")
func req_rime_use() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_use(sender)


@rpc("authority", "call_remote", "reliable")
func rime_now(p_beaten: Variant, p_lit: Variant) -> void:
	if p_beaten is bool and p_lit is bool:
		beaten = p_beaten
		lit = p_beaten and p_lit
		changed.emit()


@rpc("authority", "call_remote", "reliable")
func rime_slabs(d: Variant) -> void:
	receive_slabs(d)


@rpc("authority", "call_remote", "reliable")
func rime_told(what: Variant) -> void:
	if what is String and (what == "lit" or Strings.has("rime.she.%s" % what)):
		told.emit(what)


@rpc("authority", "call_remote", "reliable")
func rime_prize(mantle: Variant, full: Variant) -> void:
	if mantle is bool and full is bool:
		prize.emit(mantle, full)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
