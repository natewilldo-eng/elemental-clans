class_name BreathWatch
extends Node
## S12-2: who has their head under water, and for how long (Breath). Every peer counts for the player there, for the bubbles
## (BreathBar); the HOST counts for everybody and takes the hearts (HealthSync). So nothing is sent but the hearts, as ever.

## On this peer: something to tell the player: "swim" (the first time in deep water), "low", "hurts".
signal told(what: String)

const CHECK_SECONDS := 0.25

var health: HealthSync
var block_at: Callable
## Callable() -> Dictionary {peer: Node3D}: the players' bodies.
var bodies: Callable
## S24-1. Callable(head: Vector3) -> bool: there is air to breathe there, though it is under water (Bellhaven.has_air). Optional.
var air_at: Callable
## S24-1. Callable(peer) -> bool: whether they carry a diving helmet (a guest only knows about itself). Optional.
var has_helmet: Callable
var is_host := true
var local_peer := 1
## S24-4. Callable(peer) -> bool: they sit in a submarine or hold on to a bellfin: they have air. Optional.
var dry: Callable

## Peer -> what is left of their breath (0..1); peer -> seconds without any, towards the next half heart.
var left: Dictionary = {}
var without: Dictionary = {}
var _since := 0.0
var _new_here := false


func setup(p_health: HealthSync, p_block_at: Callable, host_mode: int) -> void:
	health = p_health
	block_at = p_block_at
	is_host = host_mode == 1
	_new_here = not GameSettings.get_bool(GameSettings.SWIM_TOLD)
	health.hearts_changed.connect(func(_points: int, cause: String) -> void:
		if cause == "air":
			told.emit("hurts"))


func _ready() -> void:
	if multiplayer.has_multiplayer_peer():
		local_peer = multiplayer.get_unique_id()


## What the player here has left (0..1).
func mine() -> float:
	return left.get(local_peer, 1.0)


func _process(delta: float) -> void:
	_since += delta
	if _since >= CHECK_SECONDS:
		check(_since)
		_since = 0.0


func _helmet(peer: int) -> bool:
	return has_helmet.is_valid() and has_helmet.call(peer)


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
		var in_sub: bool = dry.is_valid() and dry.call(peer)
		var under := not in_sub and not health.peaceful and not health.daze_left.has(peer) and not health.is_resting(peer) and Breath.is_under(at, block_at)
		if peer == local_peer and all[peer] is PlayerController:  # (it is put on when it is needed)
			(all[peer] as PlayerController).helmeted = not in_sub and _helmet(peer) and Breath.is_under(at, block_at)
		if under and air_at.is_valid() and air_at.call(at + Vector3(0, Breath.EYES, 0)):
			under = false
		var was: float = left.get(peer, 1.0)
		left[peer] = Breath.after(was, under, elapsed, Breath.HELMET_TIMES if _helmet(peer) else 1.0)
		if peer == local_peer and _new_here and BlockLibrary.is_water(int(block_at.call(Vector3i((at + Vector3(0, PlayerController.SWIM_HEIGHT, 0)).floor())))):
			_new_here = false
			GameSettings.set_value(GameSettings.SWIM_TOLD, true)
			told.emit("swim")
		if peer == local_peer and was >= Breath.LOW and left[peer] < Breath.LOW and under:
			told.emit("low")
		if not is_host or left[peer] > 0.0 or not under:
			without[peer] = 0.0
			continue
		without[peer] = float(without.get(peer, 0.0)) + elapsed
		if without[peer] >= Difficulty.air_seconds(health.level):
			without[peer] = 0.0
			health.hurt(peer, 1, "air")
