class_name SalvorSync
extends Node
## S24-3: the Salvor over Bellhaven (docs/BELLHAVEN.md). Once its great bell has been heard, the light of the harbour can call him: his ship
## comes over the city and puts grapnels into the dome, and when they are off he comes down himself, in his iron crab. The rules are Salvor's;
## CombatSync runs them as waves (SALVAGE). The HOST begins it, thanks everybody at the end, and keeps that he is beaten (saved as `salvor`).
## He can be called back for another round. If everybody has gone he goes back to his ship; the light calls him again, and it goes on
## from there. In a Peaceful world he sees that somebody lives there, and leaves.
##
##   C -> H   req_salvor()             a guest who is ready asks how things stand
##   H -> C   salvor_now(beaten)
##   H -> C   salvor_told(what)        "salvor.he.<what>": what he calls out ("left", "beaten", "peace"; the rest follows the waves)
##   H -> C   salvor_prize(helm, full) you were there: something to wear (helm), and what waits until there is room (full)
##
## Debug: /deep salvor calls him, /deep crab begins with the crab, /deep free: he is beaten already (host).

signal told(what: String)
signal prize(helm: bool, full: bool)
signal changed
## HOST. `peer` has something new to wear.
signal keepsake_given(peer: int)

const KEEPSAKE := "salvor_helm"
const THANKS := {"pearl_lamp": 4, "light_shard": 18, "storm_glass": 3, "iron_ingot": 6}
const SEEN := 130.0
const SAYS: Array[String] = ["come", "crab", "half", "last"]

var is_host := true
var local_peer := 1
var world_seed := 0
var combat: CombatSync
var building: BuildingController
var accessories: AccessoryStore
var bodies: Callable
var id_for: Callable
var transport: Callable

var beaten := false:
	set(v):
		beaten = v
		Bellhaven.freed = v

var _wave := -1
var _since := 0.0
var _thanks := Thanks.new()


func _init() -> void:
	beaten = false


func setup(p_building: BuildingController, p_seed: int, host_mode: int) -> void:
	building = p_building
	world_seed = p_seed
	is_host = host_mode == 1
	_thanks.building = building
	combat.waves_changed.connect(_on_waves)
	if not is_host:
		_send(1, &"req_salvor", [])


func to_save() -> Dictionary:
	return {"beaten": beaten}


func load_saved(d: Variant) -> void:
	beaten = d is Dictionary and d.get("beaten") is bool and d.beaten
	changed.emit()


## Is he here now?
func is_on() -> bool:
	return combat != null and combat.waves.get("spire") == CombatSync.SALVAGE


## How the water goes at `at` because of him.
func pull_at(at: Vector3) -> Vector3:
	return Salvor.pull(combat.shown, at) if is_on() else Vector3.ZERO


func has_air(head: Vector3) -> bool:
	return is_on() and Salvor.has_air(combat.shown, head)


# --- Host -------------------------------------------------------------------------------------------

## HOST. The harbour's light has called him. "" or why not.
func begin() -> String:
	if not is_host or is_on() or not combat.waves.is_empty():
		return "busy"
	if combat.peaceful():
		_beaten()
		_tell_all(&"salvor_told", ["peace"])
		told.emit("peace")
		return ""
	return "" if combat.begin_waves(CombatSync.SALVAGE) else "busy"


func _beaten() -> void:
	beaten = true
	_tell_all(&"salvor_now", [true])
	changed.emit()


## HOST. The fight is over (CombatSync).
func fought(won: bool) -> void:
	var what := "beaten" if won else "left"
	_tell_all(&"salvor_told", [what])
	told.emit(what)
	if not won:
		return
	_beaten()
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in all:
		if not is_instance_valid(all[peer]) or (all[peer] as Node3D).global_position.distance_to(combat.heart_of(CombatSync.SALVAGE)) > SEEN:
			continue
		var g := _thanks.give(peer, THANKS, "")
		if not g.ok:
			continue
		var id: String = id_for.call(peer) if id_for.is_valid() else ""
		var helm := id != "" and accessories != null and accessories.give(id, KEEPSAKE)
		if helm:
			keepsake_given.emit(peer)
		if peer == local_peer:
			prize.emit(helm, g.full)
		else:
			_send(peer, &"salvor_prize", [helm, g.full])


func _process(delta: float) -> void:
	_since += delta
	if is_host and building != null and _since > 1.0:  # (what did not fit into somebody's pack)
		_since = 0.0
		_thanks.tick()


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


## For the card of what is to do here, while he is.
func goals_at(at: Vector3) -> Dictionary:
	if not is_on() or at.distance_to(combat.heart_of(CombatSync.SALVAGE)) > SEEN:
		return {}
	var wave := int(combat.waves.wave)
	var title := Strings.t("salvor.goal.title")
	if wave == 0:
		var n := combat.shown.values().filter(func(f: Dictionary) -> bool: return f.kind == Salvor.CLAMP).size()
		return {"title": title, "lines": [{"text": Strings.t("salvor.goal.clamps", {"n": n}), "done": false}, {"text": Strings.t("salvor.goal.heave"), "done": false}]}
	var it: Array = combat.shown.values().filter(func(f: Dictionary) -> bool: return f.kind == Salvor.KIND)
	var act: String = it[0].act if not it.is_empty() else ""
	var how := "open" if act in ["rest", "reel"] else act if act in ["whirl", "swallow"] else "firm"
	return {"title": title, "lines": [
		{"text": Strings.t("combat.goal.stage", {"n": mini(wave, Salvor.STAGES), "all": Salvor.STAGES}), "done": false},
		{"text": Strings.t("salvor.goal.crab", {"n": ceili(float(it[0].whole) * 100.0) if not it.is_empty() else 100}), "done": false},
		{"text": Strings.t("salvor.goal.%s" % how), "done": false}]}


@rpc("any_peer", "call_remote", "reliable")
func req_salvor() -> void:
	if is_host and building != null:
		_send(multiplayer.get_remote_sender_id(), &"salvor_now", [beaten])


@rpc("authority", "call_remote", "reliable")
func salvor_now(p_beaten: Variant) -> void:
	if p_beaten is bool:
		beaten = p_beaten
		changed.emit()


@rpc("authority", "call_remote", "reliable")
func salvor_told(what: Variant) -> void:
	if what is String and Strings.has("salvor.he.%s" % what):
		told.emit(what)


@rpc("authority", "call_remote", "reliable")
func salvor_prize(helm: Variant, full: Variant) -> void:
	if helm is bool and full is bool:
		prize.emit(helm, full)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
