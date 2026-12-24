class_name Hunger
extends RefCounted
## S7-20: hunger, as pure functions; HungerSync (host) keeps the numbers, data/hunger.json has them.
##
## How someone is: {food: 0..FULL, empty: seconds since it ran out, taken: half hearts it has cost since they last ate}.
## Food runs down while they play. Empty, they are slow and their hearts do not come back; after a while it costs half a
## heart at a time, up to a limit and never the last one: hunger alone knocks nobody out. Any food ends it.

const PATH := "res://data/hunger.json"
const FULL := 100.0
## What the player sees: half pictures, 0 only when there is nothing left.
const HALVES := 10
## From this many halves down they are told they are getting hungry.
const LOW := 2

static var _data: Dictionary = {}


static func _number(key: String, other: float, least: float, most: float) -> float:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		_data = d if d is Dictionary else {"lasts_seconds": {}}
	var v: Variant = _data.get(key)
	return clampf(float(v), least, most) if v is float or v is int else other


static func fresh() -> Dictionary:
	return {"food": FULL, "empty": 0.0, "taken": 0}


## Seconds that someone full lasts in a world as hard as `level`; 0: nobody is ever hungry there.
static func lasts(level: String) -> float:
	_number("", 0.0, 0.0, 0.0)  # (reads the file)
	var all: Variant = _data.get("lasts_seconds")
	var v: Variant = (all as Dictionary).get(level) if all is Dictionary else null
	return maxf(float(v), 60.0) if v is float or v is int else 0.0


static func most_points() -> int:
	return int(_number("most_points", 6.0, 0.0, Hearts.MAX - 1))


## `state` after `seconds` more of playing in a world as hard as `level`.
static func after(state: Dictionary, seconds: float, level: String) -> Dictionary:
	var out := state.duplicate()
	var whole := lasts(level)
	if whole <= 0.0 or seconds <= 0.0:
		return out
	var uses := FULL / whole * seconds
	if float(out.food) > uses:
		out.food = float(out.food) - uses
		return out
	out.empty = float(out.empty) + seconds - float(out.food) / FULL * whole
	out.food = 0.0
	return out


## Half hearts that `state` has cost by now in all, whether or not they were taken yet.
static func due(state: Dictionary) -> int:
	var first := _number("first_seconds", 120.0, 1.0, 3600.0)
	if float(state.food) > 0.0 or float(state.empty) < first:
		return 0
	return mini(1 + floori((float(state.empty) - first) / _number("next_seconds", 60.0, 1.0, 3600.0)), most_points())


## `state` after eating something that fills `fill`.
static func fed(state: Dictionary, fill: float) -> Dictionary:
	return state if fill <= 0.0 else {"food": minf(float(state.food) + fill, FULL), "empty": 0.0, "taken": 0}


## True if at least half of `fill` would go in.
static func has_room(state: Dictionary, fill: float) -> bool:
	return fill > 0.0 and float(state.food) + fill * 0.5 <= FULL


## Hearts come back this many times as fast.
static func refill(state: Dictionary) -> float:
	if float(state.food) <= 0.0:
		return 0.0
	return _number("well_fed", 1.25, 1.0, 5.0) if float(state.food) >= _number("well_fed_from", 80.0, 0.0, FULL) else 1.0


## What the player sees of `food`.
static func halves(food: float) -> int:
	return clampi(ceili(food / FULL * HALVES), 0, HALVES)


## Walking and running go this many times as fast with `shown` halves left.
static func speed(shown: int) -> float:
	return 1.0 if shown > 0 else _number("empty_speed", 0.7, 0.3, 1.0)


## `v` (from a save) as how someone is; anything odd in it is as if they had just eaten.
static func clean(v: Variant) -> Dictionary:
	var out := fresh()
	if not v is Array or (v as Array).size() != 3 or not (v as Array).all(func(n: Variant) -> bool: return (n is float or n is int) and is_finite(float(n))):
		return out
	out.food = clampf(float(v[0]), 0.0, FULL)
	if out.food == 0.0:
		out.empty = clampf(float(v[1]), 0.0, 86400.0)
		out.taken = clampi(int(v[2]), 0, most_points())
	return out
