class_name ColdWatch
extends Node
## S25-1: how warm everybody still is on Hoarfell (Cold). As with the breath (BreathWatch) every peer counts for the player there, for the flames on the
## screen (ColdBar); the HOST counts for everybody, takes the hearts, and remembers which camp each of them warmed themselves at last (saved as `cold`).

## On this peer, to be said to the player: "first" (the mountain is cold), "low", "hurts", "fire" (a camp to wake at).
signal told(what: String)

const CHECK_SECONDS := 0.25
const MAX_SAVED := 256

var health: HealthSync
var building: BuildingController
var world_seed := 0
var bodies: Callable
## Callable(peer) -> bool: do they carry a warm coat; have they eaten something hot; are they sheltered (a submarine)? Optional.
var has_coat: Callable
var ate_hot: Callable
var sheltered: Callable
## HOST. Callable(peer) -> String: their player ID.
var id_for: Callable
var is_host := true
var local_peer := 1

var left: Dictionary = {}  # peer -> 0..1
var without: Dictionary = {}  # peer -> seconds without any warmth
## HOST. Player ID -> which camp they were at last.
var camps: Dictionary = {}
## The hearths and beacon lamps (S25-5) that players have put up on the mountain -> how far they warm.
var hearths: Dictionary = {}
var _since := 0.0
var _said_first := false
var _camp_here := -1


func setup(p_building: BuildingController, p_health: HealthSync, p_seed: int, host_mode: int) -> void:
	building = p_building
	health = p_health
	world_seed = p_seed
	is_host = host_mode == 1
	set_process(Hoarfell.exists())
	if not Hoarfell.exists():
		return
	for key: Variant in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			_note(pos, int(edits[pos]))
	building.block_changed.connect(func(cell: Vector3i, _old: int, new: int) -> void: _note(cell, new))
	health.hearts_changed.connect(func(_points: int, cause: String) -> void:
		if cause == "cold":
			told.emit("hurts"))


func _note(cell: Vector3i, id: int) -> void:
	if id in [BlockLibrary.HEARTH, BlockLibrary.BEACON_LAMP] and Hoarfell.near(world_seed, Vector3(cell)):
		hearths[cell] = Cold.FIRE if id == BlockLibrary.HEARTH else BeaconLamps.WARM
	else:
		hearths.erase(cell)


func _ready() -> void:
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()


func mine() -> float:
	return left.get(local_peer, 1.0)


func _process(delta: float) -> void:
	_since += delta
	if _since >= CHECK_SECONDS:
		check(_since)
		_since = 0.0


## The camp whose fire is near `at`, or -1.
func camp_near(at: Vector3) -> int:
	var fires := Hoarfell.fires(world_seed)
	for i in fires.size():
		if at.distance_to(Vector3(fires[i]) + Vector3(0.5, 0, 0.5)) < Cold.FIRE:
			return i
	return -1


## How it is at `at` (feet): see Cold.after.
func where(at: Vector3) -> String:
	if Hoarfell.calm or not Hoarfell.near(world_seed, at) or at.y > Hoarfell.TOP + 45.0 or at.y < TerrainGenerator.SEA_LEVEL - 4.0:
		return ""
	if camp_near(at) >= 0 or hearths.keys().any(func(c: Vector3i) -> bool: return at.distance_to(Vector3(c) + Vector3(0.5, 0, 0.5)) < float(hearths[c])):
		return "fire"
	return "wet" if BlockLibrary.is_water(building.block_at(Vector3i((at + Vector3(0, 0.4, 0)).floor()))) else "out"


func _is(which: Callable, peer: int) -> bool:
	return which.is_valid() and bool(which.call(peer))


## `elapsed` seconds have passed since the last look.
func check(elapsed: float) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in left.keys():
		if not all.has(peer):
			left.erase(peer)
			without.erase(peer)
	for peer: int in all:
		if (not is_host and peer != local_peer) or not is_instance_valid(all[peer]):
			continue
		var at := (all[peer] as Node3D).global_position
		var how := where(at)
		if how != "" and (health.peaceful or health.daze_left.has(peer) or health.is_resting(peer) or _is(sheltered, peer)):
			how = "fire"
		var camp := camp_near(at) if how == "fire" else -1
		if is_host and camp >= 0:
			_remember(peer, camp)
		var was: float = left.get(peer, 1.0)
		left[peer] = Cold.after(was, how, elapsed, (Cold.COAT_TIMES if _is(has_coat, peer) else 1.0) * (Cold.MEAL_TIMES if _is(ate_hot, peer) else 1.0))
		if peer == local_peer:
			_tell(how, camp, was)
		if not is_host or left[peer] > 0.0 or how in ["", "fire"]:
			without[peer] = 0.0
			continue
		without[peer] = float(without.get(peer, 0.0)) + elapsed
		if without[peer] >= Difficulty.cold_seconds(health.level):
			without[peer] = 0.0
			health.hurt(peer, 1, "cold")


func _tell(how: String, camp: int, was: float) -> void:
	if how == "":
		_camp_here = -1
		return
	if camp >= 0 and camp != _camp_here:
		_camp_here = camp
		told.emit("fire")
	if how == "out" and not _said_first and was < 0.97:
		_said_first = true
		told.emit("first")
	if was >= Cold.LOW and mine() < Cold.LOW:
		told.emit("low")


func _remember(peer: int, camp: int) -> void:
	var pid := str(id_for.call(peer)) if id_for.is_valid() else ""
	if pid != "" and (camps.has(pid) or camps.size() < MAX_SAVED):
		camps[pid] = camp


## HOST. Where `peer`, who fainted at `at`, wakes: by the last fire they warmed themselves at, or null if they are not on the mountain.
func camp_for(peer: int, at: Vector3) -> Variant:
	if not Hoarfell.near(world_seed, at, Hoarfell.REACH + 10.0):
		return null
	left[peer] = 1.0
	return Hoarfell.camp_spot(world_seed, int(camps.get(str(id_for.call(peer)) if id_for.is_valid() else "", 0)))


## HOST. {"camps": {player ID: which}}, saved as "cold".
func to_save() -> Dictionary:
	return {"camps": camps.duplicate()}


func load_saved(d: Variant) -> void:
	camps = {}
	if not d is Dictionary or not d.get("camps") is Dictionary:
		return
	for pid: Variant in d.camps:
		var i: Variant = d.camps[pid]
		if GameSettings.is_valid_id(pid) and (i is int or i is float) and int(i) >= 0 and int(i) < Hoarfell.STEPS and camps.size() < MAX_SAVED:
			camps[pid] = int(i)
