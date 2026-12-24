class_name Weather
extends RefCounted
## S5-10: when it rains and when fog banks drift by. Pure functions of the seed and the shared day and
## hour, so every peer has the same weather and it is never saved. Gentle: most days are clear, a shower
## lasts a few minutes, and weather never hurts, slows or changes anything.

const RAIN := "rain"
const FOG := "fog"
const CLEAR := "clear"
## S6-24: some showers are storms (WeatherEvents): as much of one as it rains.
const STORM := "storm"
## How many days in a hundred have a shower, and fog banks (a day may have both, never at once).
const RAIN_DAYS := 0.38
const FOG_DAYS := 0.3
## Hours it takes to come on and to clear.
const RAMP := 0.6
## The wind that carries the banks (blocks per second) and how big they are.
const DRIFT := Vector2(1.1, 0.45)
const BANK_FREQUENCY := 0.016
## Fog lies low: whole up to here, gone at the second height.
const FOG_LOW := 48.0
const FOG_HIGH := 72.0
## Where the ground is this high it snows instead.
const SNOW_HEIGHT := 78

static var _noises: Dictionary = {}


static func _roll(world_seed: int, day: int, n: int) -> float:
	return TerrainGenerator.roll(world_seed ^ 0x5eed0a1e, day, n)


## The weather of day `day`: [{kind, from, until}] in hours, all within the day. The first day is clear.
static func of_day(world_seed: int, day: int) -> Array:
	var out: Array = []
	if day <= 0:
		return out
	if _roll(world_seed, day, 0) < RAIN_DAYS:
		var from := 9.5 + _roll(world_seed, day, 1) * 9.5
		out.append({"kind": RAIN, "from": from, "until": from + 2.5 + _roll(world_seed, day, 2) * 2.0})
	if _roll(world_seed, day, 3) < FOG_DAYS:  # early, so it is gone before any rain
		var from := 4.0 + _roll(world_seed, day, 4) * 2.0
		out.append({"kind": FOG, "from": from, "until": from + 2.5 + _roll(world_seed, day, 5)})
	return out


## How much of `kind` there is on `day` at `hour`: 0 to 1, coming on and clearing gently.
static func amount(world_seed: int, kind: String, day: int, hour: float) -> float:
	if kind == STORM:
		return amount(world_seed, RAIN, day, hour) if WeatherEvents.is_storm(world_seed, day) else 0.0
	for w: Dictionary in of_day(world_seed, day):
		if w.kind == kind:
			return smoothstep(0.0, RAMP, minf(hour - float(w.from), float(w.until) - hour))
	return 0.0


## The next weather of `kind` from `day` and `hour` on, as {day, from, until} (looks 60 days ahead), or {}.
static func next(world_seed: int, kind: String, day: int, hour: float) -> Dictionary:
	for d in range(day, day + 60):
		for w: Dictionary in of_day(world_seed, d):
			if w.kind == kind and (d > day or float(w.until) > hour):
				return {"day": d, "from": w.from, "until": w.until}
	return {}


## How far the banks have drifted at `hour` (a day of `day_seconds`).
static func drift(hour: float, day_seconds: float) -> Vector2:
	return DRIFT * hour / 24.0 * day_seconds


## How thick a bank lies over x, z (0..1) when they have drifted by `moved`, before amount().
static func bank_at(world_seed: int, x: float, z: float, moved: Vector2) -> float:
	var n: FastNoiseLite = _noises.get(world_seed)
	if n == null:
		n = FastNoiseLite.new()
		n.seed = hash(Vector2i(world_seed, 510))
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = BANK_FREQUENCY
		n.fractal_octaves = 2
		_noises[world_seed] = n
	return smoothstep(-0.05, 0.4, n.get_noise_2d(x - moved.x, z - moved.y))


## How much fog lies at height `y`: it keeps to the low ground.
static func low(y: float) -> float:
	return 1.0 - smoothstep(FOG_LOW, FOG_HIGH, y)


## An hour's look (DayClock.sample) in rain: a soft grey sky, dimmer light, hazy distance.
static func with_rain(look: Dictionary, a: float) -> Dictionary:
	if a <= 0.0:
		return look
	var out := look.duplicate()
	var light := clampf(DayClock.daylight(float(look.ambient)), 0.12, 1.0)
	var grey := Color(0.62, 0.68, 0.74) * light
	grey.a = 1.0
	out.sky_top = (look.sky_top as Color).lerp(grey.darkened(0.22), a * 0.8)
	out.sky_horizon = (look.sky_horizon as Color).lerp(grey, a * 0.75)
	out.fog_color = (look.fog_color as Color).lerp(grey, a * 0.75)
	out.fog_density = lerpf(float(look.fog_density), maxf(float(look.fog_density), 0.011), a)
	out.sun_energy = float(look.sun_energy) * (1.0 - 0.6 * a)
	out.moon_energy = float(look.moon_energy) * (1.0 - 0.4 * a)
	out.ambient = float(look.ambient) * (1.0 - 0.08 * a)
	out.stars = float(look.stars) * (1.0 - a)
	out.clouds = 0.45 + 0.4 * a
	return out


## An hour's look inside a fog bank of thickness `a`: close, pale and soft.
static func with_fog(look: Dictionary, a: float) -> Dictionary:
	if a <= 0.0:
		return look
	var out := look.duplicate()
	var pale := Color(0.88, 0.9, 0.92) * clampf(DayClock.daylight(float(look.ambient)) * 1.05, 0.14, 1.0)
	pale.a = 1.0
	out.fog_color = (look.fog_color as Color).lerp(pale, a * 0.85)
	out.fog_density = lerpf(float(look.fog_density), maxf(float(look.fog_density), 0.032), a)
	return out
