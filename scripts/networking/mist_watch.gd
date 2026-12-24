class_name MistWatch
extends Node
## HOST (S4-15): standing in the dark mist slowly wears hearts down, half a heart every
## DarkMist.HURT_SECONDS (or as Difficulty has it). Nothing in a Peaceful world. Hearts go through HealthSync, so the usual
## messages tell the player; the mist itself is worked out on every peer (DarkMist) and never sent.

## How often (seconds) the host looks where everyone stands.
const CHECK_SECONDS := 0.5

var mist: DarkMist
var health: HealthSync
## Callable() -> float: the shared hour.
var hour: Callable
## Callable() -> Dictionary {peer: Node3D}: the players' bodies.
var bodies: Callable
## The light blocks and their ranges (BlockLights), or null.
var lights: LightChooser
var ranges: Dictionary = {}
## Callable(peer) -> bool: warm from what they ate (S7-5): the mist wears them down slower.
var warm: Callable

## Seconds each peer has stood in the mist towards the next half heart.
var exposure: Dictionary = {}
var _since := 0.0


func _process(delta: float) -> void:
	_since += delta
	if _since >= CHECK_SECONDS:
		check(_since)
		_since = 0.0


## Looks where everyone stands, `elapsed` seconds after the last look. Returns the peers who lost a
## half heart.
func check(elapsed: float) -> Array:
	var hurt: Array = []
	if mist == null or health == null or health.peaceful or not bodies.is_valid():
		exposure.clear()
		return hurt
	var h: float = hour.call() if hour.is_valid() else 12.0
	var all: Dictionary = bodies.call()
	for peer: int in exposure.keys():
		if not all.has(peer):
			exposure.erase(peer)
	for peer: int in all:
		var body: Node3D = all[peer]
		if body == null or not is_instance_valid(body):
			continue
		var d := mist.density(body.global_position + Vector3(0, 0.5, 0), h, lights, ranges)
		if d < DarkMist.IN_MIST:
			exposure[peer] = maxf(float(exposure.get(peer, 0.0)) - elapsed, 0.0)
			continue
		var t := float(exposure.get(peer, 0.0)) + elapsed * (Meals.warm_mist() if warm.is_valid() and warm.call(peer) else 1.0)
		if t >= Difficulty.mist_seconds(health.level):
			t -= Difficulty.mist_seconds(health.level)
			if health.hurt(peer, 1, "mist") > 0:
				hurt.append(peer)
		exposure[peer] = t
	return hurt
