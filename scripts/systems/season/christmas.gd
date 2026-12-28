class_name Christmas
extends RefCounted
## S6-10: the Christmas season, by the calendar of the host's PC: from 1 December until it all goes on 6 January.
## Pure functions of a date {month, day} (Time.get_date_dict_from_system). Decorations are there only then; snow stays until the end of February.

const NAME := "christmas"
## Trimmings for a tree -> the bit of the tree's block they add (FestiveShapes.TREE + bits).
const TRIMMINGS := {"string_lights": 1, "baubles": 2, "tree_star": 4}

## Hours of falling until the ground is white, and between which hours of the next morning it melts.
const GATHERS := 1.5
const MELTS := Vector2(8.0, 11.0)

static var _data: Dictionary = {}


## True from 1 December to 5 January.
static func is_season(date: Dictionary) -> bool:
	return int(date.month) == 12 or (int(date.month) == 1 and int(date.day) < 6)


## S18-4: true from December to the end of February: snow falls instead of rain everywhere, not only on the peaks.
static func is_winter(date: Dictionary) -> bool:
	return int(date.month) in [12, 1, 2]


## True from Christmas Eve on: presents may be unwrapped.
static func may_unwrap(date: Dictionary) -> bool:
	return is_season(date) and (int(date.month) == 1 or int(date.day) >= 24)


## The name of this season's year: that of its December.
static func year_of(date: Dictionary) -> int:
	return int(date.year) - (1 if int(date.month) == 1 else 0)


## data/christmas.json: what people say.
static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file("res://data/christmas.json")
		if d is Dictionary:
			_data = d
		else:
			push_error("Christmas: cannot read data/christmas.json")
	return _data


## How much snow lies (0..1) at `hour` of `day`. It snows when it would have rained (Weather); the snow gathers while
## it falls, lies through the night and melts the next morning, so there is bare ground between one fall and the next.
static func lying(world_seed: int, day: int, hour: float) -> float:
	var out := 0.0
	for w: Dictionary in Weather.of_day(world_seed, day):
		if w.kind == Weather.RAIN:
			out = smoothstep(0.0, GATHERS, hour - float(w.from))
	for w: Dictionary in Weather.of_day(world_seed, day - 1):
		if w.kind == Weather.RAIN:
			out = maxf(out, 1.0 - smoothstep(MELTS.x, MELTS.y, hour))
	return out
