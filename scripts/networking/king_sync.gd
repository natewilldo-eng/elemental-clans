class_name KingSync
extends Node
## S14-3: the Hollow King in his halls under the old cities (ThroneHalls, HollowKing). His gate opens, for good, once every old lamp in the
## halls over it burns. Whoever walks up his carpet while he is at home has the fight on their hands. Driven off, he is back on his throne some
## days later (Difficulty.king_days; never in Peaceful). If he wins, everybody in the hall is shown out, and nothing is lost.
## HOST decides everything. Saved: when he was last driven off ("king"); the open gate is in the world's edits.
##
##   H -> C   king_told(what)          "gate": it has opened; "out": he rises; and how it ended (HollowKing.OVERS)
##   H -> C   king_state(id, state)    HollowKing.state(), ten times a second to everybody near
##   H -> C   king_home(home)          whether he sits on his throne, once a second to everybody near
##   H -> C   king_knock(impulse)      his mace, the ring or a guard has reached you
##   H -> C   king_out(at)             he has won: you stand outside his gate again
##   H -> C   king_prize(crown, full)  you helped: the thanks are yours (crown: his crown too; full: some of it waits for room)
##   C -> H   req_king_steer(dir)      I hold the mirror I stand at, and throw its light that way
##   C -> H   req_king_swat(g)         I swing at guard g (HollowKing.aimed_at)

signal told(what: String)
signal prize(crown: bool, full: bool)
signal knocked(impulse: Vector3)
## The player here goes to `at`.
signal go(at: Vector3, yaw: float)
## HOST. `peer` has been given his crown.
signal keepsake_given(peer: int)

const EVERY := 0.1
const NEAR := 48.0
## The gate opens while somebody is this near it.
const GATE_NEAR := 40.0
## So far into the hall (blocks from its middle, to the door) he lets anybody come before he rises.
const WAKES := -6.5
const KNOCK := {"mace": 10.0, "wave": 7.0, "guard": 5.5}
const HURTS := {"mace": 1, "wave": 1, "guard": 0}
const LEAST_LEFT := 2
const KEEPSAKE := "hollow_crown"
const THANKS := {"skystone": 4, "carved_stone": 8}
const OUT_AFTER := 2.2

var is_host := true
var local_peer := 1
var world_seed := 0
var building: BuildingController
var structures: StructureSync
## Callable() -> {peer: Node3D}; Callable() -> float: the time in days.
var bodies: Callable
var now: Callable
## HOST. As ShipSync's; and as RaidSync's.
var hardness: Callable
var king_days: Callable
var hurt: Callable
var id_for: Callable
var accessories: AccessoryStore
var transport: Callable

var fight: HollowKing = null
## The plan of the hall the fight is in.
var hall: Dictionary = {}
## He sits on his throne.
var home := false
## HOST. When he was last driven off, in days.
var last := -INF

var _since := 0.0
var _tick := 0.0
var _silent := 0.0
var _shown_out := false
var _thanks := Thanks.new()


func _physics_process(delta: float) -> void:
	if is_host and bodies.is_valid():  # (a guest's world is not set up before it has arrived)
		_tick += delta
		if _tick >= 0.5:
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


## The hall somebody at `at` is in or near (down there, not up in the city), or {}. Never waits for one that is not worked out yet.
func hall_near(at: Vector3) -> Dictionary:
	for p: Dictionary in ThroneHalls.near(world_seed, Vector2(at.x, at.z), NEAR + 16.0, false):
		if at.distance_to(p.middle) < NEAR and at.y < (p.before as Vector3).y + 6.0:
			return p
	return {}


## Whether the gate of hall `p` stands open.
func is_open(p: Dictionary) -> bool:
	return BlockLibrary.walk_through(building.block_at((p.gate as Array)[1])) and BlockLibrary.walk_through(building.block_at((p.gate as Array)[4]))


## The old lamps over hall `p`: x burn, of y.
func lamps_of(p: Dictionary) -> Vector2i:
	var prefix := "%s/catacomb/" % p.heart
	var all := structures.lamps.keys().filter(func(k: String) -> bool: return k.begins_with(prefix)).size()
	return Vector2i(all - structures.lamps_dark(prefix), all)


static func _inside(p: Dictionary, at: Vector3) -> bool:
	return (p.box as AABB).grow(0.6).has_point(at)


# --- Host -----------------------------------------------------------------------------------------

## HOST. Twice a second: does the gate open, is he at home, has anybody come too near?
func tick() -> void:
	_thanks.building = building
	_thanks.tick()
	var t := float(now.call()) if now.is_valid() else 0.0
	var days := float(king_days.call()) if king_days.is_valid() else 0.0
	if last > t:
		last = t  # (somebody has set the clock back)
	home = days > 0.0 and fight == null and (not is_finite(last) or t - last >= days - 0.4)
	var all := _people()
	for peer: int in all:
		var at: Vector3 = all[peer]
		var p := hall_near(at)
		if p.is_empty():
			continue
		if peer != local_peer:
			_send(peer, &"king_home", [home])
		if not is_open(p):
			var l := lamps_of(p)
			if l.y > 0 and l.x == l.y and at.distance_to(p.before) < GATE_NEAR:
				open(p)
		elif home and fight == null and _inside(p, at) and at.z - (p.middle as Vector3).z > WAKES:
			begin(p)


## HOST. The gate of hall `p` opens.
func open(p: Dictionary) -> void:
	for cell: Vector3i in p.gate:
		if building.block_at(cell) != TerrainGenerator.AIR:
			building.world_edit(cell, TerrainGenerator.AIR)
	_tell_all("gate", p)


## HOST. He gets up from his throne in hall `p`.
func begin(p: Dictionary) -> bool:
	if fight != null or p.is_empty():
		return false
	hall = p
	fight = HollowKing.new()
	fight.hard = hardness.call() if hardness.is_valid() else 1.0
	fight.begin(_there().size())
	home = false
	_shown_out = false
	_tell_all("out", p)
	return true


## HOST. /king: whoever types it is in the halls: the gate opens and he is at home, whatever the day; in his hall, he rises.
func call_him(at: Vector3) -> bool:
	var p := hall_near(at)
	if p.is_empty() or fight != null:
		return false
	last = -INF
	if not is_open(p):
		open(p)
	return begin(p) if _inside(p, at) else true


## Who is in the hall: {peer: where, from the middle of its floor}.
func _there() -> Dictionary:
	var out := {}
	var all := _people()
	for peer: int in all:
		if _inside(hall, all[peer]):
			out[peer] = (all[peer] as Vector3) - (hall.middle as Vector3)
	return out


## HOST.
func step(delta: float) -> void:
	var was := fight.over
	var inside := _there()
	fight.step(delta, inside)
	for hit: Array in fight.hits:
		_knock(hit)
	fight.hits.clear()
	if fight.over != was:
		_ended()
	if fight.over == "dark" and fight.act_t > OUT_AFTER and not _shown_out:
		_shown_out = true
		for peer: int in inside:
			var at: Vector3 = (hall.before as Vector3) + Vector3((peer % 3) * 0.7 - 0.7, 0.1, 0.4)
			if peer == local_peer:
				go.emit(at, PI)
			else:
				_send(peer, &"king_out", [at])
	_since += delta
	if _since >= EVERY or fight.gone:
		_since = 0.0
		var all := _people()
		for peer: int in all:
			if peer != local_peer and (all[peer] as Vector3).distance_to(hall.middle) < NEAR:
				_send(peer, &"king_state", [hall.id, fight.state()])
	if fight.gone:
		fight = null


func _knock(hit: Array) -> void:
	var peer: int = hit[0]
	var impulse := (hit[1] as Vector3) * float(KNOCK[hit[2]]) + Vector3(0, 2.5, 0)
	if int(HURTS[hit[2]]) > 0 and hurt.is_valid():
		hurt.call(peer, int(HURTS[hit[2]]), LEAST_LEFT)
	if peer == local_peer:
		knocked.emit(impulse)
	else:
		_send(peer, &"king_knock", [impulse])


func _ended() -> void:
	if fight.over == "driven":
		last = float(now.call()) if now.is_valid() else 0.0
		_thanks.building = building
		for peer: int in fight.helped:
			var g := _thanks.give(peer, THANKS, "")
			if not g.ok:
				continue
			var id: String = id_for.call(peer) if id_for.is_valid() else ""
			var crown := id != "" and accessories != null and accessories.give(id, KEEPSAKE)
			if crown:
				keepsake_given.emit(peer)
			if peer == local_peer:
				prize.emit(crown, g.full)
			else:
				_send(peer, &"king_prize", [crown, g.full])
	_tell_all(fight.over, hall)


## HOST.
func handle_steer(peer: int, dir: Vector3) -> bool:
	var at: Variant = _there().get(peer) if fight != null else null
	return at != null and fight.steer(peer, at, dir)


## HOST.
func handle_swat(peer: int, g: int) -> bool:
	var at: Variant = _there().get(peer) if fight != null else null
	return at != null and fight.swat(peer, g, at)


func to_save() -> Dictionary:
	return {"last": last} if is_finite(last) else {}


func load_saved(d: Variant) -> void:
	if d is Dictionary and (d.get("last") is float or d.get("last") is int) and is_finite(float(d.last)):
		last = float(d.last)


# --- Every peer -----------------------------------------------------------------------------------

func request_steer(dir: Vector3) -> void:
	if is_host:
		handle_steer(local_peer, dir)
	else:
		_send(1, &"req_king_steer", [dir])


func request_swat(g: int) -> void:
	if is_host:
		handle_swat(local_peer, g)
	else:
		_send(1, &"req_king_swat", [g])


## Whether somebody at `at` is in the hall while the fight goes on.
func in_fight(at: Vector3) -> bool:
	return fight != null and fight.over == "" and not hall.is_empty() and _inside(hall, at)


## Where the compass leads somebody at `at`, or null: to his gate, once it is open and he is at home; down the stair; and to him.
func goal(at: Vector3) -> Variant:
	if in_fight(at):
		return (hall.middle as Vector3) + fight.middle()
	if fight == null and not home or Catacombs.at(world_seed, at).is_empty() and ThroneHalls.at(world_seed, at).is_empty():
		return null
	var p := hall_near(at)
	if p.is_empty() or not is_open(p):
		return null
	if _inside(p, at):
		return (p.middle as Vector3) + HollowKing.THRONE
	return p.foot if (p.stair as AABB).has_point(at) else p.before


## For the card of what is to do here.
func goals_at(at: Vector3) -> Dictionary:
	if in_fight(at):
		return {"title": Strings.t("king.goal.title"), "lines": [
			{"text": Strings.t("king.goal.armour", {"n": ceili(fight.armour * 100.0)}), "done": false},
			{"text": Strings.t("king.goal.mirrors", {"n": fight.bright.count(true)}), "done": false},
			{"text": Strings.t("king.goal.shield"), "done": false}]}
	if Catacombs.at(world_seed, at).is_empty():
		return {}
	var p := hall_near(at)
	if p.is_empty() or at.distance_to(p.before) > 7.0 or is_open(p):
		return {}
	var l := lamps_of(p)
	return {"title": Strings.t("king.gate.title"), "lines": [{"text": Strings.t("king.gate.lamps", {"lit": l.x, "all": l.y}), "done": false}]}


func _tell_all(what: String, p: Dictionary) -> void:
	var all := _people()
	for peer: int in all:
		if (all[peer] as Vector3).distance_to(p.middle) > NEAR + 14.0:
			continue
		if peer == local_peer:
			told.emit(what)
		else:
			_send(peer, &"king_told", [what])


@rpc("any_peer", "call_remote", "unreliable_ordered")
func req_king_steer(dir: Variant) -> void:
	if is_host and dir is Vector3:
		handle_steer(multiplayer.get_remote_sender_id(), dir)


@rpc("any_peer", "call_remote", "reliable")
func req_king_swat(g: Variant) -> void:
	if is_host and g is int:
		handle_swat(multiplayer.get_remote_sender_id(), g)


@rpc("authority", "call_remote", "reliable")
func king_told(what: Variant) -> void:
	if what is String and what != "" and (what in ["gate", "out"] or HollowKing.OVERS.has(what)):
		told.emit(what)


@rpc("authority", "call_remote", "reliable")
func king_prize(crown: Variant, full: Variant) -> void:
	if crown is bool and full is bool:
		prize.emit(crown, full)


@rpc("authority", "call_remote", "unreliable_ordered")
func king_home(p_home: Variant) -> void:
	if p_home is bool:
		home = p_home


@rpc("authority", "call_remote", "reliable")
func king_knock(impulse: Variant) -> void:
	if impulse is Vector3 and (impulse as Vector3).is_finite():
		knocked.emit((impulse as Vector3).limit_length(14.0))


@rpc("authority", "call_remote", "reliable")
func king_out(at: Variant) -> void:
	if at is Vector3 and (at as Vector3).is_finite():
		go.emit(at, PI)


@rpc("authority", "call_remote", "unreliable_ordered")
func king_state(id: Variant, d: Variant) -> void:
	receive_state(id, d)


func receive_state(id: Variant, d: Variant) -> void:
	if not id is String:
		return
	if hall.get("id") != id:
		var p := ThroneHalls.by_id(world_seed, id)
		if p.is_empty():
			return
		hall = p
	var f := fight if fight != null else HollowKing.new()
	if f.take(d):
		fight = null if f.gone else f
		_silent = 0.0


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
