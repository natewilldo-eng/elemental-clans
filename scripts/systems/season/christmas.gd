class_name Christmas
extends RefCounted
## S6-10: the Christmas season, by the calendar of the host's PC: from 1 December until it all goes on 6 January.
## Pure functions of a date {month, day} (Time.get_date_dict_from_system). Snow and decorations are there only then.

const NAME := "christmas"
## Trimmings for a tree -> the bit of the tree's block they add (FestiveShapes.TREE + bits).
const TRIMMINGS := {"string_lights": 1, "baubles": 2, "tree_star": 4}

static var _data: Dictionary = {}


## True from 1 December to 5 January.
static func is_season(date: Dictionary) -> bool:
	return int(date.month) == 12 or (int(date.month) == 1 and int(date.day) < 6)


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


## How hard flakes fall (0..1) at `hour` of `day` apart from any shower: soft spells with clear skies between.
static func flakes(world_seed: int, day: int, hour: float) -> float:
	var spell := floori(hour / 3.0)
	if TerrainGenerator.roll(world_seed ^ 0x5a0f1a, day, spell) > 0.6:
		return 0.0
	return 0.45 * smoothstep(0.0, 0.3, minf(hour - spell * 3.0, (spell + 1) * 3.0 - hour))
