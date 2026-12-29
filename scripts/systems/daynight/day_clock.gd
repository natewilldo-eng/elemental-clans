class_name DayClock
extends RefCounted
## The time of day and what the world looks like at each hour. Pure logic: no nodes, no network.
## Settings come from data/day_night.json (see its _comment); bad or missing data falls back to
## DEFAULTS so the game always has a day.
##
## hour runs 0..24: 0 midnight, 6 sunrise, 12 noon, 18 sunset.

const DATA_PATH := "res://data/day_night.json"
const NUMBER_FIELDS := ["sun_energy", "moon_energy", "ambient", "fog_density", "stars"]
const COLOR_FIELDS := ["sky_top", "sky_horizon", "sun_color", "fog_color"]
const GROVE_DEFAULTS := {"fog_color": "#6f9a66", "light_tint": "#f4dc9a", "fog_density": 0.014, "mix": 0.45,
	"fade_seconds": 3.0}
## S4-13: the Highlands look (crisp, clear air) and the meadow's morning mist.
const HIGHLANDS_DEFAULTS := {"fog_color": "#d4e2f2", "light_tint": "#f2f6ff", "fog_density": 0.0016, "mix": 0.3,
	"fade_seconds": 4.0}
## S5-10: the coast (bright, salt-blue) and Ruinwood (green-gold, hazy).
const COAST_DEFAULTS := {"fog_color": "#cde8f4", "sky": "#2f8fe0", "light_tint": "#fffdf4", "fog_density": 0.0028, "mix": 0.45,
	"fade_seconds": 4.0}
const RUINWOOD_DEFAULTS := {"fog_color": "#b4bd7c", "sky": "#7fae9c", "light_tint": "#f6e6a0", "fog_density": 0.011, "mix": 0.5,
	"fade_seconds": 4.0}
## S22-1: Lightspire where its spires burn, and where they are dark.
const BRIGHT_DEFAULTS := {"fog_color": "#ffe6bd", "sky": "#6d9ae4", "light_tint": "#fff2d8", "fog_density": 0.003, "mix": 0.4, "fade_seconds": 4.0}
const GLOOM_DEFAULTS := {"fog_color": "#6d5a96", "sky": "#40356e", "light_tint": "#a596d2", "fog_density": 0.009, "mix": 0.8, "fade_seconds": 4.0}
const MIST_DEFAULTS := {"fog_color": "#e2e6ea", "fog_density": 0.02, "from": 4.8, "peak": 6.4, "gone": 9.0}
const DEFAULTS := {
	"day_length_seconds": 1200.0,
	"start_hour": 8.0,
	"sync_seconds": 10.0,
	"night_speed": 1.0,
	"dusk_hour": 19.0,
	"dawn_hour": 5.5,
	"sleep_from_hour": 18.5,
	"wake_hour": 6.5,
	"keys": [
		{"hour": 0.0, "sky_top": "#060a1c", "sky_horizon": "#141c36", "sun_color": "#ffffff", "sun_energy": 0.0,
			"moon_energy": 0.2, "ambient": 0.2, "fog_color": "#0d1428", "fog_density": 0.006, "stars": 1.0},
		{"hour": 12.0, "sky_top": "#3f7fd4", "sky_horizon": "#bcd8ee", "sun_color": "#fffaf0", "sun_energy": 1.1,
			"moon_energy": 0.0, "ambient": 1.0, "fog_color": "#b8d0e6", "fog_density": 0.0035, "stars": 0.0},
	],
}

## Real seconds for one full day if the night ran at day speed. Nights run night_speed times faster.
var day_length_seconds: float
## How much faster the clock runs between dusk_hour and dawn_hour (1 = as fast as the day).
var night_speed := 1.0
## Night, for night_speed: from dusk_hour until dawn_hour (past midnight).
var dusk_hour := 19.0
var dawn_hour := 5.5
## Players may sleep from sleep_from_hour until dawn_hour; sleeping wakes everyone at wake_hour.
var sleep_from_hour := 18.5
var wake_hour := 6.5
## How often the host re-sends the time (seconds).
var sync_seconds: float
## Look keyframes sorted by hour: numbers as floats, colours as Color.
var keys: Array[Dictionary] = []
## The Ancient Grove look (version 4 terrain): {fog_color, light_tint: Color, fog_density, mix,
## fade_seconds: float}. Always complete (GROVE_DEFAULTS fill any gap).
var grove: Dictionary = {}
## S4-13: the Highlands look, as grove (fog_density is how clear the air gets there).
var highlands: Dictionary = {}
## S5-10: the looks of the coast and of Ruinwood: as highlands, and sky: Color (high up).
var coast: Dictionary = {}
## S22-1: as coast: Lightspire's bright and dark districts.
var bright: Dictionary = {}
var gloom: Dictionary = {}
var ruinwood: Dictionary = {}
## S4-13: morning mist in the open meadow: {fog_color: Color, fog_density, from, peak, gone: float}.
## It thickens from `from` to `peak` and is gone by `gone` (hours).
var morning_mist: Dictionary = {}
var hour := 8.0
## Days gone by since the world began (counted each time the clock passes midnight).
var day := 0


## Builds a clock from a settings dictionary (as in data/day_night.json). Invalid parts use DEFAULTS.
static func from_settings(settings: Variant) -> DayClock:
	var s: Dictionary = settings if settings is Dictionary else {}
	var c := DayClock.new()
	c.day_length_seconds = _positive(s.get("day_length_seconds"), DEFAULTS.day_length_seconds)
	c.sync_seconds = _positive(s.get("sync_seconds"), DEFAULTS.sync_seconds)
	c.night_speed = clampf(_positive(s.get("night_speed"), DEFAULTS.night_speed), 1.0, 10.0)
	for field: String in ["dusk_hour", "dawn_hour", "sleep_from_hour", "wake_hour"]:
		var v: Variant = s.get(field)
		c.set(field, wrap_hour(float(v)) if (v is float or v is int) else float(DEFAULTS[field]))
	c.keys = _parse_keys(s.get("keys"))
	if c.keys.size() < 2:
		c.keys = _parse_keys(DEFAULTS.keys)
	c.grove = _parse_grove(s.get("grove"))
	c.highlands = _parse_block(s.get("highlands"), HIGHLANDS_DEFAULTS, ["fog_color", "light_tint"], ["fog_density", "mix", "fade_seconds"])
	c.highlands.mix = clampf(c.highlands.mix, 0.0, 1.0)
	c.coast = _parse_block(s.get("coast"), COAST_DEFAULTS, ["fog_color", "sky", "light_tint"], ["fog_density", "mix", "fade_seconds"])
	c.coast.mix = clampf(c.coast.mix, 0.0, 1.0)
	c.ruinwood = _parse_block(s.get("ruinwood"), RUINWOOD_DEFAULTS, ["fog_color", "sky", "light_tint"], ["fog_density", "mix", "fade_seconds"])
	c.ruinwood.mix = clampf(c.ruinwood.mix, 0.0, 1.0)
	c.bright = _parse_block(s.get("lightspire_bright"), BRIGHT_DEFAULTS, ["fog_color", "sky", "light_tint"], ["fog_density", "mix", "fade_seconds"])
	c.bright.mix = clampf(c.bright.mix, 0.0, 1.0)
	c.gloom = _parse_block(s.get("lightspire_dark"), GLOOM_DEFAULTS, ["fog_color", "sky", "light_tint"], ["fog_density", "mix", "fade_seconds"])
	c.gloom.mix = clampf(c.gloom.mix, 0.0, 1.0)
	c.morning_mist = _parse_block(s.get("morning_mist"), MIST_DEFAULTS, ["fog_color"], ["fog_density", "from", "peak", "gone"])
	if not (c.morning_mist.from < c.morning_mist.peak and c.morning_mist.peak < c.morning_mist.gone):
		c.morning_mist = _parse_block({}, MIST_DEFAULTS, ["fog_color"], ["fog_density", "from", "peak", "gone"])
	var start: Variant = s.get("start_hour")
	c.hour = wrap_hour(float(start)) if (start is float or start is int) else DEFAULTS.start_hour
	return c


## The clock described by data/day_night.json.
static func load_default() -> DayClock:
	return from_settings(JsonUtil.read_file(DATA_PATH))


## `h` folded into 0..24.
static func wrap_hour(h: float) -> float:
	return fposmod(h, 24.0)


## Reads a "grove" settings block; anything missing or invalid comes from GROVE_DEFAULTS.
static func _parse_grove(raw: Variant) -> Dictionary:
	var g: Dictionary = raw if raw is Dictionary else {}
	var out := {}
	for field: String in ["fog_color", "light_tint"]:
		var v: Variant = g.get(field)
		out[field] = Color.from_string(v, Color(GROVE_DEFAULTS[field])) if v is String else Color(GROVE_DEFAULTS[field])
	for field: String in ["fog_density", "mix", "fade_seconds"]:
		out[field] = _positive(g.get(field), GROVE_DEFAULTS[field])
	out.mix = clampf(out.mix, 0.0, 1.0)
	return out


## Reads a settings block: `colors` fields as Color, `numbers` as positive floats; anything missing or
## invalid comes from `defaults`.
static func _parse_block(raw: Variant, defaults: Dictionary, colors: Array, numbers: Array) -> Dictionary:
	var g: Dictionary = raw if raw is Dictionary else {}
	var out := {}
	for field: String in colors:
		var v: Variant = g.get(field)
		out[field] = Color.from_string(v, Color(defaults[field])) if v is String else Color(defaults[field])
	for field: String in numbers:
		out[field] = _positive(g.get(field), defaults[field])
	return out


## True between dusk_hour and dawn_hour.
func is_night(at_hour: float) -> bool:
	return _between(at_hour, dusk_hour, dawn_hour)


## True when players may go to bed: from sleep_from_hour until dawn_hour.
func is_sleep_time(at_hour: float) -> bool:
	return _between(at_hour, sleep_from_hour, dawn_hour)


## Real seconds the night (dusk to dawn) lasts, and the day (dawn to dusk).
func night_seconds() -> float:
	return wrap_hour(dawn_hour - dusk_hour) * day_length_seconds / 24.0 / night_speed


func day_seconds() -> float:
	return wrap_hour(dusk_hour - dawn_hour) * day_length_seconds / 24.0


static func _between(h: float, from: float, to: float) -> bool:
	h = wrap_hour(h)
	return (h >= from and h < to) if from <= to else (h >= from or h < to)


## Moves the clock on by `seconds` of real time (night_speed times faster at night).
func advance(seconds: float) -> void:
	var h := wrap_hour(hour + seconds * 24.0 / day_length_seconds * (night_speed if is_night(hour) else 1.0))
	if h < hour:
		day += 1
	hour = h


## How much it is day (0..1) with this much ambient light: what fog, clouds and rain are lit by. By day the ambient light
## is kept low so that shade shows (S7-16), which must not dim those.
static func daylight(ambient: float) -> float:
	return clampf(ambient + 0.3 * smoothstep(0.45, 0.68, ambient), 0.0, 1.0)


## The look at `at_hour`, blended between the two keys around it (wrapping past midnight).
## Returns the same fields as a key: numbers as floats, colours as Color.
func sample(at_hour: float) -> Dictionary:
	var h := wrap_hour(at_hour)
	var after := 0
	while after < keys.size() and float(keys[after].hour) <= h:
		after += 1
	var a: Dictionary = keys[(after - 1 + keys.size()) % keys.size()]
	var b: Dictionary = keys[after % keys.size()]
	var span := wrap_hour(float(b.hour) - float(a.hour))
	var t := 0.0 if span == 0.0 else wrap_hour(h - float(a.hour)) / span
	t = smoothstep(0.0, 1.0, t)
	var out := {"hour": h}
	for f in NUMBER_FIELDS:
		out[f] = lerpf(a[f], b[f], t)
	for f in COLOR_FIELDS:
		out[f] = (a[f] as Color).lerp(b[f], t)
	return out


## Unit vector pointing TOWARDS the sun: rises in the east (+x) at 6, highest at 12, sets in the
## west (-x) at 18, below the ground at night. Tilted a little south so noon is not straight overhead.
static func sun_direction(at_hour: float) -> Vector3:
	var a := (wrap_hour(at_hour) - 6.0) / 12.0 * PI
	return Vector3(cos(a), sin(a), 0.35).normalized()


static func _positive(v: Variant, fallback: float) -> float:
	if (v is float or v is int) and float(v) > 0.0:
		return float(v)
	return fallback


static func _parse_keys(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Array:
		return out
	for k: Variant in raw:
		if not k is Dictionary or not (k.get("hour") is float or k.get("hour") is int):
			continue
		var key := {"hour": wrap_hour(float(k.hour))}
		var ok := true
		for f in NUMBER_FIELDS:
			var v: Variant = k.get(f)
			ok = ok and (v is float or v is int)
			key[f] = float(v) if ok else 0.0
		for f in COLOR_FIELDS:
			var v: Variant = k.get(f)
			ok = ok and v is String and Color.html_is_valid(v)
			key[f] = Color.html(v) if ok else Color.BLACK
		if ok:
			out.append(key)
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.hour) < float(y.hour))
	return out
