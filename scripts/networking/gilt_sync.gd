class_name GiltSync
extends Node
## S27-3: Madam Gilt in the Sink of Sandhallow (docs/SANDHALLOW.md). Once the three keys are in the lid of the spring (DuneSync.ready_now) somebody can strike the gong
## at her camp: then she comes with her digging machine, the Borer. The rules are Borer's, and CombatSync runs them as waves (GILT). When the machine is broken the spring
## can be set free. The HOST begins it, keeps the old columns, thanks everybody at the end, and saves "gilt". She can be called again. In a Peaceful world
## she lets herself be talked round.
##
##   C -> H   req_gilt()                a guest who is ready asks how things stand
##   C -> H   req_gilt_use()            a right click on the gong
##   H -> C   gilt_now(beaten)
##   H -> C   gilt_columns(list)        which of the columns stand; [] for none
##   H -> C   gilt_told(what)           "gilt.she.<what>": what she calls out
##   H -> C   gilt_prize(goggles, full) you were there: something to wear, and what waits until there is room
##
## Every peer works out for its own player how the sliding sand draws them, and what a hook thrown at a column holds in.
##
## Debug: /sand gilt [1 to 3] calls her (from that stage on), /sand beaten (host).

signal told(what: String)
signal prize(goggles: bool, full: bool)
signal changed
## HOST. `peer` has something new to wear.
signal keepsake_given(peer: int)
## Every peer: column `i` falls, or stands again.
signal column_changed(i: int, up: bool)

const KEEPSAKE := "digger_goggles"
const THANKS := {"light_shard": 24, "skystone": 6, "iron_ingot": 8, "sun_lamp": 2}
const SEEN := 130.0
const REACH := 4.6
const SAYS: Array[String] = ["come", "below", "hole"]
const SOFT_AFTER := 12.0
## A keg or the machine this near throws a skiff into the air, and how fast.
const SKIFF_NEAR := 4.5
const SKIFF_UP := 8.5

var is_host := true
var local_peer := 1
var world_seed := 0
var combat: CombatSync
var dunes: DuneSync
var skiffs: SkiffSync
var building: BuildingController
var accessories: AccessoryStore
var bodies: Callable
var id_for: Callable
var allow: Callable
var transport: Callable
var me: Callable

var beaten := false
## Every peer. Which columns stand, while she is there; and where they belong.
var up: Array[bool] = []
var spots: Array[Vector3] = []

var _wave := -1
var _since := 0.0
var _soft := 0.0
var _thanks := Thanks.new()


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	_thanks.building = building
	if not Sandhallow.exists():
		return
	spots = Borer.columns(world_seed)
	combat.waves_changed.connect(_on_waves)
	combat.happened.connect(_on_fight)
	if not is_host:
		_send(1, &"req_gilt", [])


func to_save() -> Dictionary:
	return {"beaten": beaten}


func load_saved(d: Variant) -> void:
	beaten = d is Dictionary and d.get("beaten") is bool and d.beaten
	changed.emit()


## Is she here now?
func is_on() -> bool:
	return combat != null and combat.waves.get("spire") == CombatSync.GILT


## The gong at her camp, beside the bowl towards the avenue; where one stands before it.
static func gong(p_seed: int) -> Vector3:
	var c := Sandhallow.sink(p_seed) + Vector2(Sandhallow.face(p_seed)) * 30.0
	return Vector3(c.x + 0.5, Sandhallow._high(p_seed, Vector2i(c)) + 1.0, c.y + 0.5)


## Where the machine, the kegs and what lives in the sand may go.
func on_sink(at: Vector3) -> bool:
	var c := Sandhallow.sink(world_seed)
	return at.y > Sandhallow.SINK_LOW - 3.0 and at.y < Sandhallow.SINK_RIM + 9.0 and Vector2(at.x, at.z).distance_to(c) < Sandhallow.SINK_CLEAR + 1.0


# --- Host -------------------------------------------------------------------------------------------

func request_use() -> void:
	if is_host:
		handle_use(local_peer)
	else:
		_send(1, &"req_gilt_use", [])


## HOST. A right click on the gong. Returns "" or why not.
func handle_use(peer: int) -> String:
	if not Sandhallow.exists() or dunes == null or not dunes.ready_now:
		return "not_yet"
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	if not body is Node3D or not is_instance_valid(body) or (body as Node3D).global_position.distance_to(gong(world_seed)) > REACH + 1.5:
		return "too_far"
	return begin()


func begin() -> String:
	if not is_host or is_on() or not combat.waves.is_empty():
		return "busy"
	if combat.peaceful():
		beaten = true
		_tell_state()
		_say("peace")
		return ""
	combat.fight.peak = Borer.middle(world_seed)
	combat.fight.column_at = spots
	combat.fight.pillars.clear()
	combat.fight.noise.clear()
	combat.fight.heard.clear()
	for f: CrystalFight.Foe in combat.fight.foes.values():  # (what lives in the sand runs from it)
		combat.fight.sink(f)
	return "" if combat.begin_waves(CombatSync.GILT) else "busy"


## HOST. The fight is over (CombatSync).
func fought(won: bool) -> void:
	combat.fight.pillars.clear()
	_watch_columns()
	_say("beaten" if won else "left")
	if not won:
		return
	beaten = true
	_tell_state()
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if not is_instance_valid(all[peer]) or (all[peer] as Node3D).global_position.distance_to(Borer.middle(world_seed)) > SEEN:
			continue
		var g := _thanks.give(peer, THANKS, "")
		if not g.ok:
			continue
		var id: String = id_for.call(peer) if id_for.is_valid() else ""
		var goggles := id != "" and accessories != null and accessories.give(id, KEEPSAKE)
		if goggles:
			keepsake_given.emit(peer)
		if peer == local_peer:
			prize.emit(goggles, g.full)
		else:
			_send(peer, &"gilt_prize", [goggles, g.full])


## HOST. Whoever is thrown there lands in deep sand.
func soft(peer: int) -> bool:
	if not is_on() and _soft <= 0.0:
		return false
	var body: Variant = (bodies.call() as Dictionary).get(peer) if bodies.is_valid() else null
	return body is Node3D and is_instance_valid(body) and Sandhallow.near(world_seed, (body as Node3D).global_position)


func _process(delta: float) -> void:
	if not is_host or building == null or not Sandhallow.exists():
		return
	_soft = SOFT_AFTER if is_on() else maxf(_soft - delta, 0.0)
	_watch_columns()
	_since += delta
	if _since > 1.0:  # (what did not fit into somebody's pack)
		_since = 0.0
		_thanks.tick()


## HOST. Tells everybody when a column has changed.
func _watch_columns() -> void:
	var now: Array[bool] = []
	for p: Dictionary in combat.fight.pillars:
		now.append(not p.down)
	if now == up:
		return
	receive_columns(now)
	_tell_all(&"gilt_columns", [now])


func _say(what: String) -> void:
	_tell_all(&"gilt_told", [what])
	told.emit(what)


func _tell_state() -> void:
	_tell_all(&"gilt_now", [beaten])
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
	if p == null or p.riding or p.dazed or p.sleeping or p.waiting_for_ground:
		return
	var by := pull_at(p.global_position)
	if by != Vector3.ZERO and p.push_velocity.length() < 9.0:  # (whoever is being thrown flies on)
		p.push_velocity = by


## How the sand draws somebody at `at` now.
func pull_at(at: Vector3) -> Vector3:
	if not is_on() or int(combat.waves.wave) < 2:
		return Vector3.ZERO
	for s: Dictionary in combat.shown.values():
		if s.kind == Borer.KIND:
			return Borer.pull(Borer.middle(world_seed), s.act, s.t, at)
	return Vector3.ZERO


## HOST. What goes off beside a skiff throws it up.
func _on_fight(list: Array) -> void:
	if not is_host or skiffs == null or not is_on():
		return
	for e: Array in list:
		if not e[0] in ["keg", "bursts"]:
			continue
		for b: BoatSync.Boat in skiffs.boats.values():
			if b.motion.pos.distance_to(e[2]) < SKIFF_NEAR:
				var m := b.motion as SledMotion
				m.speed *= 0.5
				m.falling = -SKIFF_UP
				m.flying = true


## What a hook thrown from `eye` along `way` holds in here: {key, point, normal}, or {} (PlayerController.more_holds).
func hold_for(eye: Vector3, way: Vector3) -> Dictionary:
	if not is_on():
		return {}
	var out := {}
	var least := Grapple.REACH
	for i in up.size():
		var far := Borer.meets(spots[i], eye, way) if up[i] else INF
		if far < least:
			least = far
			out = {"key": ["column", i, clampf(eye.y + way.y * far - spots[i].y, 0.6, Borer.TALL)], "normal": Vector3.ZERO}
	if not out.is_empty():
		out["point"] = holds_at(out.key)
	return out


## Where the hold `key` is now, or null: it has fallen.
func holds_at(key: Array) -> Variant:
	return spots[key[1]] + Vector3(0, key[2], 0) if int(key[1]) < up.size() and up[key[1]] else null


# --- Every peer -------------------------------------------------------------------------------------

func _on_waves() -> void:
	var now := int(combat.waves.wave) if is_on() else -1
	if now != _wave and now >= 0 and now < SAYS.size():
		told.emit(SAYS[now])
	_wave = now


## What a right click on the gong would do now: "call", "again" or "".
func use_now() -> String:
	if dunes == null or not dunes.ready_now or combat == null or not combat.waves.is_empty():
		return ""
	return "again" if beaten else "call"


## For the card of what is to do here.
func goals_at(at: Vector3) -> Dictionary:
	if not Sandhallow.exists() or dunes == null or not dunes.ready_now or not Sandhallow.near(world_seed, at):
		return {}
	var title := Strings.t("gilt.goal.title")
	if not is_on():
		if beaten:
			return {}
		return {"title": title, "lines": [{"text": Strings.t("gilt.goal.call"), "done": false}, {"text": Strings.t("gilt.goal.ready"), "done": false}]}
	if at.distance_to(Borer.middle(world_seed)) > CombatSync.holds_of(CombatSync.GILT):
		return {}
	var wave := clampi(int(combat.waves.wave), 0, Borer.WAVES - 1)
	var lines := [{"text": Strings.t("combat.goal.stage", {"n": wave + 1, "all": Borer.WAVES}), "done": false}]
	var it: Array = combat.shown.values().filter(func(f: Dictionary) -> bool: return f.kind == Borer.KIND)
	var act: String = it[0].act if not it.is_empty() else ""
	if wave == 0:
		var left: int = combat.shown.values().filter(func(f: Dictionary) -> bool: return f.kind == Borer.LAMP).size()
		lines.append({"text": Strings.t("gilt.goal.lamps", {"n": left, "all": Borer.LAMPS}), "done": false})
	else:
		lines.append({"text": Strings.t("gilt.goal.whole", {"n": ceili(float(it[0].whole) * 100.0) if not it.is_empty() else 100}), "done": false})
	var how := "open" if act == "reel" else "surge" if act == "surge" else "do_%d" % wave
	lines.append({"text": Strings.t("gilt.goal.%s" % how), "done": false})
	return {"title": title, "lines": lines}


func receive_columns(d: Variant) -> void:
	if not d is Array or not (d as Array).size() in [0, spots.size()] or not (d as Array).all(func(v: Variant) -> bool: return v is bool):
		return
	var was := up
	up = []
	up.assign(d)
	for i in up.size():
		if i >= was.size() or was[i] != up[i]:
			column_changed.emit(i, up[i])


# --- Messages -----------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func req_gilt() -> void:
	if is_host and building != null:
		var sender := multiplayer.get_remote_sender_id()
		_send(sender, &"gilt_now", [beaten])
		_send(sender, &"gilt_columns", [up])


@rpc("any_peer", "call_remote", "reliable")
func req_gilt_use() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host and building != null and building.inventories.has(sender) and (not allow.is_valid() or allow.call(sender)):
		handle_use(sender)


@rpc("authority", "call_remote", "reliable")
func gilt_now(p_beaten: Variant) -> void:
	if p_beaten is bool:
		beaten = p_beaten
		changed.emit()


@rpc("authority", "call_remote", "reliable")
func gilt_columns(d: Variant) -> void:
	receive_columns(d)


@rpc("authority", "call_remote", "reliable")
func gilt_told(what: Variant) -> void:
	if what is String and Strings.has("gilt.she.%s" % what):
		told.emit(what)


@rpc("authority", "call_remote", "reliable")
func gilt_prize(goggles: Variant, full: Variant) -> void:
	if goggles is bool and full is bool:
		prize.emit(goggles, full)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
