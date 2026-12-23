class_name WeatherEvents
extends RefCounted
## S6-24: rarer things in the sky, as pure functions of the seed and the shared day and hour like Weather, so that all
## see the same and nothing is sent or saved: some showers are storms (lightning far off, thunder; it never strikes
## anything), a rainbow stands when a shower clears by day, and on some clear nights stars fall. On such a night one
## lands not far from the first meadow and lies there, shining, until the next noon: everyone may take from it once.

## How many showers in a hundred are storms, and clear nights with falling stars.
const STORMS := 0.4
const STAR_NIGHTS := 0.22
## Lightning: a chance of one in each stretch of this many hours.
const STRIKE_EVERY := 0.22
const STRIKE_CHANCE := 0.6
## A rainbow: how long it stands (hours), and the last hour a shower may end for one.
const BOW_HOURS := 1.6
const BOW_LATEST := 17.0
## Stars fall between these hours.
const STARS_FROM := 20.5
const STARS_UNTIL := 24.0
## The one that lands lies until this hour of the next day, this far from the middle of the world (blocks).
const STAR_GONE := 12.0
const STAR_NEAR := 60.0
const STAR_FAR := 150.0


static func _roll(world_seed: int, day: int, n: int) -> float:
	return TerrainGenerator.roll(world_seed ^ 0x57a2fa11, day, n)


## The shower of `day` as Weather has it, or {}.
static func shower(world_seed: int, day: int) -> Dictionary:
	for w: Dictionary in Weather.of_day(world_seed, day):
		if w.kind == Weather.RAIN:
			return w
	return {}


## True if the shower of `day` is a storm.
static func is_storm(world_seed: int, day: int) -> bool:
	return _roll(world_seed, day, 0) < STORMS and not shower(world_seed, day).is_empty()


## The hour of the strike in stretch `slot` of `day`, how near it is (0 far .. 1 near) and where in the sky (radians);
## or {} if there is none.
static func strike(world_seed: int, day: int, slot: int) -> Dictionary:
	if _roll(world_seed, day, 100 + slot * 3) >= STRIKE_CHANCE:
		return {}
	return {"hour": (slot + 0.2 + 0.6 * _roll(world_seed, day, 101 + slot * 3)) * STRIKE_EVERY, "near": _roll(world_seed, day, 102 + slot * 3)}


## The strike between hours `from` and `to` of `day`, or {}.
static func strike_between(world_seed: int, day: int, from: float, to: float) -> Dictionary:
	for slot in range(floori(from / STRIKE_EVERY), floori(to / STRIKE_EVERY) + 1):
		var s := strike(world_seed, day, slot)
		if not s.is_empty() and s.hour > from and s.hour <= to:
			return s
	return {}


## How clearly a rainbow stands at `hour` of `day` (0..1).
static func rainbow(world_seed: int, day: int, hour: float) -> float:
	var w := shower(world_seed, day)
	if w.is_empty() or float(w.until) > BOW_LATEST:
		return 0.0
	var since := hour - float(w.until) + 0.3
	return smoothstep(0.0, 0.4, since) * (1.0 - smoothstep(BOW_HOURS - 0.6, BOW_HOURS, since))


## True if stars fall in the evening of `day` (never the first; not when it rains late).
static func is_star_night(world_seed: int, day: int) -> bool:
	return day > 0 and _roll(world_seed, day, 1) < STAR_NIGHTS and float(shower(world_seed, day).get("until", 0.0)) < STARS_FROM - 0.5


static func stars_fall(world_seed: int, day: int, hour: float) -> bool:
	return hour >= STARS_FROM and hour < STARS_UNTIL and is_star_night(world_seed, day)


## The hour the star of `day` lands.
static func lands(world_seed: int, day: int) -> float:
	return STARS_FROM + 0.5 + _roll(world_seed, day, 2)


## The day whose star lies on the ground now, or -1.
static func star_now(world_seed: int, day: int, hour: float) -> int:
	if is_star_night(world_seed, day) and hour >= lands(world_seed, day):
		return day
	return day - 1 if hour < STAR_GONE and is_star_night(world_seed, day - 1) else -1


## Where the star of `day` lies: the cell on dry open ground. `block`: Callable(Vector3i) -> int, the generated block.
static func star_cell(world_seed: int, day: int, block: Callable) -> Vector3i:
	var cell := Vector3i.ZERO
	for i in 24:
		var way := Vector2.from_angle(TAU * _roll(world_seed, day, 10 + i * 2)) * lerpf(STAR_NEAR, STAR_FAR, _roll(world_seed, day, 11 + i * 2))
		var x := roundi(way.x)
		var z := roundi(way.y)
		cell = Vector3i(x, TerrainGenerator.height_at(world_seed, x, z) + 1, z)
		if cell.y > TerrainGenerator.SEA_LEVEL + 1 and BuildingController.is_solid(int(block.call(cell + Vector3i.DOWN))) \
				and range(4).all(func(up: int) -> bool: return not BuildingController.is_solid(int(block.call(cell + Vector3i(0, up, 0))))):
			break
	return cell


## An hour's look (DayClock.sample) in a storm of strength `a`, on top of Weather.with_rain.
static func with_storm(look: Dictionary, a: float) -> Dictionary:
	if a <= 0.0:
		return look
	var out := look.duplicate()
	for part: String in ["sky_top", "sky_horizon", "fog_color"]:
		out[part] = (look[part] as Color).lerp((look[part] as Color).darkened(0.45), a)
	out.sun_energy = float(look.sun_energy) * (1.0 - 0.35 * a)
	out.ambient = float(look.ambient) * (1.0 - 0.12 * a)
	out.clouds = lerpf(float(look.get("clouds", 0.45)), 0.95, a)
	return out


## The look while lightning far off lights the clouds (`a` 1 .. 0): soft, never a white screen.
static func with_flash(look: Dictionary, a: float) -> Dictionary:
	if a <= 0.0:
		return look
	var out := look.duplicate()
	var pale := Color(0.78, 0.82, 0.95)
	out.sky_top = (look.sky_top as Color).lerp(pale, 0.3 * a)
	out.sky_horizon = (look.sky_horizon as Color).lerp(pale, 0.5 * a)
	out.ambient = float(look.ambient) + 0.18 * a
	return out
