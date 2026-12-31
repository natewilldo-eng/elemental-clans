class_name Cold
extends RefCounted
## S25-1: getting cold on Hoarfell: the rules, as pure functions. ColdWatch keeps count.
##
## Warmth lasts SECONDS out in the open there. Then the cold costs half a heart every so often (data/difficulty.json, "cold_seconds"), until one is by a
## fire again or the hearts run out: then the usual daze, and waking at the last fire one warmed oneself at. Never in a Peaceful world.

const SECONDS := 150.0
## Seconds by a fire until one is warm through, from nothing.
const REFILL := 7.0
## Away from the mountain it comes back by itself, in so many.
const THAW := 20.0
const LOW := 0.3
const HURT_SECONDS := 6.0
## A warm coat makes it last this many times as long. It only has to be carried.
const COAT := "warm_coat"
const COAT_TIMES := 4.0
## So does a hot meal (Meals: "warm"), while it lasts.
const MEAL_TIMES := 2.0
## Icy water takes it this many times as fast.
const WET := 4.0
## How near a fire warms.
const FIRE := 5.5
const FLAMES := 8


## What is left (0..1) of the warmth `left` after `seconds`. `where`: "fire", "out" (in the cold), "wet", or "" (away from there).
static func after(left: float, where: String, seconds: float, times := 1.0) -> float:
	match where:
		"fire":
			left += seconds / REFILL
		"out":
			left -= seconds / (SECONDS * maxf(times, 0.1))
		"wet":
			left -= seconds * WET / SECONDS
		_:
			left += seconds / THAW
	return clampf(left, 0.0, 1.0)


static func flames(left: float) -> int:
	return ceili(clampf(left, 0.0, 1.0) * FLAMES)
