class_name Fishing
extends RefCounted
## S8-9: fishing: where there is water enough, how long a bite takes and what it is (data/fishing.json). Pure functions;
## FishingSync is the host doing it.

const PATH := "res://data/fishing.json"
const ROD := "fishing_rod"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary:
			_data = d
		else:
			push_error("Fishing: cannot read %s" % PATH)
	return _data


static func reach() -> float:
	return float(data().reach)


## Seconds a bite lasts.
static func open_for() -> float:
	return float(data().open)


## Seconds until the next bite; `roll` 0..1.
static func wait(roll: float, raining: bool) -> float:
	return lerpf(float(data().wait[0]), float(data().wait[1]), roll) * (float(data().rain) if raining else 1.0)


## Whether fish live in the water under the open cell `top`. `block_at`: Callable(Vector3i) -> int.
static func enough_water(block_at: Callable, top: Vector3i) -> bool:
	if int(block_at.call(top)) != TerrainGenerator.AIR:
		return false
	var wet := 0
	for x in range(-3, 4):
		for z in range(-3, 4):
			if BlockLibrary.is_water(block_at.call(top + Vector3i(x, -1, z))):
				wet += 1
	return wet >= int(data().water)


## True out at sea, false in ponds and rivers.
static func is_sea(world_seed: int, x: int, z: int) -> bool:
	var deep := 0
	for i in 8:
		var to := Vector2.from_angle(TAU * i / 8.0) * 26.0
		if TerrainGenerator.height_at(world_seed, x + roundi(to.x), z + roundi(to.y)) < TerrainGenerator.SEA_LEVEL - 1:
			deep += 1
	return deep >= 4


## What bites; `roll` 0..1.
static func pick(sea: bool, night: bool, roll: float) -> String:
	var all: Array = (data()["catch"]["sea" if sea else "fresh"] as Array) + (data()["catch"].night if night else [])
	var sum := 0.0
	for one: Array in all:
		sum += float(one[1])
	var at := clampf(roll, 0.0, 0.9999) * sum
	for one: Array in all:
		at -= float(one[1])
		if at < 0.0:
			return one[0]
	return all[0][0]


## Everything that can be caught.
static func things() -> Array[String]:
	var out: Array[String] = []
	for where: String in data()["catch"]:
		for one: Array in data()["catch"][where]:
			if not out.has(one[0]):
				out.append(one[0])
	return out
