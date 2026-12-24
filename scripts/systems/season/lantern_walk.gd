class_name LanternWalk
extends RefCounted
## S7-10: the rules of the Lantern Walk (Christmas): how a village's light burns while it is carried, and which villages
## it joins. Pure functions; LanternSync does it, data/lantern_walk.json has the numbers.

const PATH := "res://data/lantern_walk.json"
## Where a village's light stands, from the middle of its square: before the stable.
const STANDS := Vector3(4.4, 1.0, 3.5)
## The hours it is carried in.
const FROM_HOUR := 18.0
const TO_HOUR := 6.0
## Falling faster than this (blocks a second) shakes it.
const FALLING := 9.0
## Further than this in one step is no walking: somebody was taken elsewhere.
const LEAP := 30.0
## A gloomwisp this near dims it.
const WISP_NEAR := 7.0
## How far villages are looked for.
const LOOK := 1100.0

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JsonUtil.read_file(PATH)
	return _data


static func num(key: String, fallback: float) -> float:
	var v: Variant = data().get(key)
	return float(v) if (v is float or v is int) and float(v) >= 0.0 else fallback


static func villages() -> int:
	return maxi(2, int(num("villages", 3.0)))


## S8-5: how long the villagers' song takes from their being called: coming together, singing, and a breath after it.
static func song_length() -> float:
	return num("gather", 10.0) + num("song_seconds", 60.0) + 1.5


static func is_dark(hour: float) -> bool:
	var h := fposmod(hour, 24.0)
	return h >= FROM_HOUR or h < TO_HOUR


## How much light (0..1) is left of `light` after `seconds` in which its carrier went `way`, with `wisps` gloomwisps near.
## `kept`: by a lamp, or near a friend with one.
static func burn(light: float, way: Vector3, seconds: float, wisps: int, kept: bool) -> float:
	if seconds <= 0.0:
		return light
	var left := light
	if Vector2(way.x, way.z).length() / seconds > num("too_fast", 7.2):
		left -= num("run", 0.05) * seconds
	elif kept:
		left += num("kept", 0.12) * seconds
	if -way.y / seconds > FALLING:
		left -= num("fall", 0.3) * seconds
	left -= num("wisp", 0.06) * wisps * seconds
	return clampf(left, 0.0, 1.0)


## True if a light brought from village `from` to `to` joins them: they are two, and not both joined already.
static func joins(joined: Array[String], from: String, to: String) -> bool:
	return from != to and not (joined.has(from) and joined.has(to))


## The nearest of `places` ([{id, center}]) that a light from village `from`, which stands at `at`, would join; {} if none.
static func next_of(places: Array, joined: Array[String], from: String, at: Vector2) -> Dictionary:
	var best := {}
	var far := INF
	for p: Dictionary in places:
		var d := Vector2(p.center).distance_to(at)
		if joins(joined, from, p.id) and d < far:
			far = d
			best = p
	return best
