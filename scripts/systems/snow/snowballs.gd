class_name Snowballs
extends RefCounted
## S18-2: snowballs: where there is snow to scoop, how one flies and whom it hits. Pure rules; SnowSync runs them on the host,
## and every peer flies the same arc for what it draws (SnowballView). They hurt nobody.

const ITEM := "snowball"
const SCOOP := 4
const SPEED := 17.0
const FALL := 13.0
## Seconds until one is given up, and how far it moves at once (blocks).
const LIFE := 5.0
const STRIDE := 0.25
## A person: how wide to a snowball, and how tall.
const WIDE := 0.55
const TALL := 1.9
## A gloomwisp.
const WISP := 0.95
const PATH := "res://data/snow.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary:
			_data = d
		else:
			push_error("Snowballs: cannot read %s" % PATH)
	return _data


## Whether snow lies on the block at `cell`: a block of snow, or (`lying`: after a snowfall) anything open to the sky that is not
## kept clear. `block_at`: Callable(cell) -> int.
static func snowy(block_at: Callable, cell: Vector3i, lying: bool) -> bool:
	var id := int(block_at.call(cell))
	if id == TerrainGenerator.SNOW or id == TerrainGenerator.SOFT_SNOW:
		return true
	if not lying or not SnowCover.kind_of(id) in [SnowCover.ROOF, SnowCover.LOW_ROOF]:
		return false
	for up in range(1, 24):
		if SnowCover.kind_of(int(block_at.call(cell + Vector3i(0, up, 0)))) in [SnowCover.ROOF, SnowCover.LOW_ROOF]:
			return false
	return true


## The snow somebody means who clicks on `cell`: itself, or what is under the grass there. Null: none.
static func scooped(block_at: Callable, cell: Vector3i, lying: bool) -> Variant:
	for down in 2:
		var at := cell - Vector3i(0, down, 0)
		if snowy(block_at, at, lying):
			return at
		if SnowCover.kind_of(int(block_at.call(at))) != SnowCover.THROUGH:
			break
	return null


## Where a snowball is after `t` seconds.
static func at_time(from: Vector3, speed: Vector3, t: float) -> Vector3:
	return from + speed * t - Vector3(0, FALL * 0.5 * t * t, 0)


## The speed that takes one from `from` to `to` in a gentle arc.
static func aimed(from: Vector3, to: Vector3) -> Vector3:
	var t := maxf(from.distance_to(to) / SPEED, 0.15)
	return (to - from) / t + Vector3(0, FALL * 0.5 * t, 0)


## Flies `ball` ({from, speed, age, by}) on by `delta`. Returns {} while it flies; else {at, who}: `who` it hit, one of the keys of
## `people` (key -> feet) or of `wisps` (key -> middle), or null for a wall, the ground, or nothing at all.
static func step(ball: Dictionary, delta: float, block_at: Callable, people: Dictionary, wisps: Dictionary = {}) -> Dictionary:
	var parts := clampi(ceili((ball.speed as Vector3).length() * delta * 1.3 / STRIDE), 1, 40)
	for i in parts:
		ball.age = float(ball.age) + delta / parts
		var at := at_time(ball.from, ball.speed, ball.age)
		for who: Variant in people:
			var off: Vector3 = at - (people[who] as Vector3)
			if not is_same(who, ball.by) and off.y > -0.1 and off.y < TALL and Vector2(off.x, off.z).length() < WIDE:
				return {"at": at, "who": who}
		for who: Variant in wisps:
			if at.distance_to(wisps[who]) < WISP:
				return {"at": at, "who": who}
		var id := int(block_at.call(Vector3i(at.floor())))
		if BlockLibrary.is_water(id) or _stops(id, at):
			return {"at": at, "who": null}
		if float(ball.age) >= LIFE:
			return {"at": at, "who": null}
	return {}


## Whether block `id` stops it at the point `at`.
static func _stops(id: int, at: Vector3) -> bool:
	if id == TerrainGenerator.AIR or BlockLibrary.walk_through(id):
		return false
	var boxes := BlockLibrary.boxes(id)
	if boxes.is_empty():
		return true
	var inside := at - at.floor()
	return boxes.any(func(b: AABB) -> bool: return b.grow(0.06).has_point(inside))
