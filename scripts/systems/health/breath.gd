class_name Breath
extends RefCounted
## S12-2: holding your breath under water: the rules, as pure functions. BreathWatch keeps count.
##
## A full breath lasts SECONDS. Then it costs half a heart every so often (data/difficulty.json, "air_seconds"), until you come up or
## your hearts run out: then the usual daze, and waking at your bed with everything you had. Never in a Peaceful world.

const SECONDS := 30.0
## Seconds with your head out until you have a full breath again, from none.
const REFILL := 5.0
## Below this part of a breath the player is told.
const LOW := 0.3
## Bubbles on the bar.
const BUBBLES := 10
## The eyes, above the feet.
const EYES := 1.6
const HURT_SECONDS := 2.0
## S24-1: a breath in a diving helmet lasts this many times as long. It only has to be carried.
const HELMET := "diving_helmet"
const HELMET_TIMES := 4.0


## What is left (0..1) of the breath `left` after `seconds`.
static func after(left: float, under: bool, seconds: float, times := 1.0) -> float:
	return clampf(left + (-seconds / (SECONDS * times) if under else seconds / REFILL), 0.0, 1.0)


## True if somebody whose feet are at `at` has their head under water. A waterfall coming down on it does not count.
static func is_under(at: Vector3, block_at: Callable) -> bool:
	var id := int(block_at.call(Vector3i((at + Vector3(0, EYES, 0)).floor())))
	return BlockLibrary.is_water(id) and id != TerrainGenerator.WATERFALL


## How many bubbles are left of `left`.
static func bubbles(left: float) -> int:
	return ceili(clampf(left, 0.0, 1.0) * BUBBLES)
