class_name DayNight
extends Node
## Runs the day/night cycle: moves the sun and moon, and blends the sky, fog, ambient light and stars
## between the looks in data/day_night.json (via DayClock).
##
## The HOST owns the time. A client asks for it once its world is ready (request_hour); the host
## answers and then re-sends it every sync_seconds to every client that asked, so every player,
## late joiners included, sees the same time of day. Between syncs each peer just runs the clock.
##
## Debug: /time [hour] (host only) shows or sets the time for everyone.

## Emitted when the time is set from outside the normal flow (host /time, or a sync from the host).
signal hour_set(hour: float)

## Host: peers that asked for the time and get every sync.
var listeners: Dictionary = {}
## Tests: Callable(peer_id: int, method: StringName, args: Array) used instead of the network.
var test_transport: Callable
var clock: DayClock
var is_host := true
## Optional: Callable() -> float, how much the local player stands in the Ancient Grove (0..1, as
## TerrainGenerator.grove_weight). The look fades towards the grove look (DayClock.grove) by it.
var grove_weight: Callable
## How much of the grove look is showing now (follows grove_weight over grove.fade_seconds).
var grove_amount := 0.0
## S4-13: Optional: Callable() -> float, how much the local player stands in the Highlands (0..1, as
## TerrainGenerator.highland_weight). The look fades towards the crisp Highlands look by it.
var highland_weight: Callable
var highland_amount := 0.0
## S4-15: how much the camera is inside the dark mist (0..1), set by MistBanks: darker, thicker fog.
var dark_mist_amount := 0.0
var _highland_target := 0.0
## S5-10: Optional: Callable() -> Vector2, how much the local player stands on the coast (x) and in
## Ruinwood (y), 0..1 (TerrainGenerator.coast_weight, ruinwood_weight).
var place_weights: Callable
var coast_amount := 0.0
var ruinwood_amount := 0.0
var _place_target := Vector2.ZERO
## S22-1: Callable() -> Vector2: how much the player stands in Lightspire's light (x) and in its dark (y), 0..1 (LightspireView.amounts).
var spire_weights: Callable
var spire_amounts := Vector2.ZERO
## S24-1: Callable() -> Vector2: how far down in Bellhaven's sea the camera is (x), and in the dry air of the city (y), 0..1 (DeepView.amounts).
var deep_weights: Callable
## S25-1. Callable() -> float: how much of Hoarfell's cold light there is (0..1). Optional.
var frost: Callable
## S27-1. Callable() -> Vector2: how much of Sandhallow's hot air there is (x), and of a sandstorm (y), 0..1. Optional.
var sand: Callable
## S5-10: how hard it rains and how thick the fog bank round the camera is (0..1), set by WeatherView.
var rain_amount := 0.0
var fog_amount := 0.0
## S6-24, set by WeatherEventsView: how much of a storm it is, the light of lightning, and the rainbow (0..1 each).
var storm_amount := 0.0
var flash := 0.0
var rainbow := 0.0
## S5-10: the weather comes from the seed, unless the host has set it for everyone with /weather
## (Weather.RAIN, FOG or CLEAR; "": as it comes; not saved).
var world_seed := 0
var weather_set := ""
## S23-5: Callable() -> String: what a small wind tower makes of the weather where the player here stands (WindTowers.weather_at; "": nothing).
var local_weather: Callable

var _env: Environment
var _sky: ProceduralSkyMaterial
var _sky_shader: ShaderMaterial  # S4-13: Haven's own sky (scripts/world/sky.gdshader)
## How fast the clouds drift (sky texture widths per second).
const CLOUD_DRIFT := Vector2(0.0022, 0.0009)
var _cloud_drift := Vector2.ZERO
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _since_sync := 0.0
var _since_grove_check := 0.0
var _grove_target := 0.0

static var _stars: ImageTexture
## S5-36: optional Callable() -> bool: the camera is down in the catacombs; and how far that has faded in (0..1).
var in_halls: Callable
## S28-1: Callable() -> float: how far down in Underhaven the camera is, 0..1 (UnderView.amount).
var under: Callable
## Callable() -> Color: the air there, far off (S28-2). Optional.
var under_tint: Callable
var underground := 0.0
## The sky's colour at the horizon just now (FarLand fades into it).
var horizon := Color(0.7, 0.8, 0.9)
static var _clouds: NoiseTexture2D
## S10-1: how grey it is where the camera is, and how far inside the silent valley (0..1, SilenceView); and the hour's ambient light.
var grey_amount := 0.0
var silence_amount := 0.0
var brightness := 0.7
const NIGHT_AMBIENT := Color(0.36, 0.42, 0.6)
const SKY_SHADER := "res://scripts/world/sky.gdshader"


## Call before adding to the tree. `sun` is the scene's DirectionalLight3D; a moon light is added.
func setup(p_clock: DayClock, env: Environment, sun: DirectionalLight3D, host_mode: bool) -> void:
	clock = p_clock
	_env = env
	_sun = sun
	is_host = host_mode
	if env != null:
		# Fog fades distant land into the air colour, but must not paint over the sky itself (it
		# would hide the sky gradient, the sun and the stars).
		env.fog_sky_affect = 0.15
		env.adjustment_enabled = true  # S7-16: a little richer
		env.adjustment_saturation = 1.1
	if env != null and env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		_sky = env.sky.sky_material
		_sky.sky_cover = star_texture()
		_sky.ground_bottom_color = Color(0.08, 0.07, 0.06)
	if env != null and env.sky != null and env.sky.sky_material is ShaderMaterial:
		_sky_shader = env.sky.sky_material
		_sky_shader.set_shader_parameter("stars", star_texture())


func _ready() -> void:
	if _sun != null:
		_moon = DirectionalLight3D.new()
		_moon.name = "Moon"
		_moon.light_color = Color(0.62, 0.7, 0.95)
		_moon.shadow_enabled = false
		add_child(_moon)  # a 3D node under a plain Node sits in world space
	if is_host:
		multiplayer.peer_disconnected.connect(func(id: int) -> void: listeners.erase(id))
	else:
		_send(1, &"request_hour", [])
	apply()


func _process(delta: float) -> void:
	clock.advance(delta)
	_cloud_drift += CLOUD_DRIFT * delta
	_follow_grove(delta)
	underground = move_toward(underground, 1.0 if in_halls.is_valid() and in_halls.call() else 0.0, delta / 1.2)
	apply()
	if is_host and not listeners.is_empty():
		_since_sync += delta
		if _since_sync >= clock.sync_seconds:
			_since_sync = 0.0
			for id: int in listeners:
				_send(id, &"sync_hour", _now())


## S5-10: how much of `kind` (Weather.RAIN or FOG) there is now, everywhere alike.
func weather_amount(kind: String) -> float:
	var near: String = local_weather.call() if local_weather.is_valid() else ""
	if near != "":
		return 1.0 if near == kind else 0.0
	if weather_set != "":
		return 1.0 if weather_set == kind or (weather_set == Weather.STORM and kind == Weather.RAIN) else 0.0
	return Weather.amount(world_seed, kind, clock.day, clock.hour)


## How much snow lies in the Christmas season (0..1); weather the host has set goes first.
func snow_lying() -> float:
	if weather_set != "" or (local_weather.is_valid() and local_weather.call() != ""):
		return weather_amount(Weather.RAIN)
	return Christmas.lying(world_seed, clock.day, clock.hour)


## HOST. Sets the weather for everyone ("": as it comes).
func set_weather(kind: String) -> void:
	weather_set = kind
	for id: int in listeners:
		_send(id, &"sync_hour", _now())


## What sync_hour sends: the hour, the day (the weather needs it) and the weather if the host set it.
func _now() -> Array:
	return [clock.hour, clock.day, weather_set]


## Moves grove_amount towards where the player stands (checked a few times a second).
func _follow_grove(delta: float) -> void:
	if not grove_weight.is_valid():
		return
	_since_grove_check += delta
	if _since_grove_check >= 0.25:
		_since_grove_check = 0.0
		_grove_target = clampf(grove_weight.call(), 0.0, 1.0)
		if highland_weight.is_valid():
			_highland_target = clampf(highland_weight.call(), 0.0, 1.0)
		if place_weights.is_valid():
			_place_target = (place_weights.call() as Vector2).clamp(Vector2.ZERO, Vector2.ONE)
	var fade: float = clock.grove.get("fade_seconds", 3.0)
	grove_amount = move_toward(grove_amount, _grove_target, delta / fade)
	highland_amount = move_toward(highland_amount, _highland_target, delta / float(clock.highlands.get("fade_seconds", 4.0)))
	coast_amount = move_toward(coast_amount, _place_target.x, delta / float(clock.coast.get("fade_seconds", 4.0)))
	if spire_weights.is_valid():
		var to: Vector2 = spire_weights.call()
		spire_amounts = Vector2(move_toward(spire_amounts.x, to.x, delta / float(clock.bright.get("fade_seconds", 4.0))),
			move_toward(spire_amounts.y, to.y, delta / float(clock.gloom.get("fade_seconds", 4.0))))
	ruinwood_amount = move_toward(ruinwood_amount, _place_target.y, delta / float(clock.ruinwood.get("fade_seconds", 4.0)))


## The hour's look with the grove look blended in by `amount` (0..1): green, misty light. The
## grove fog is scaled by the hour's ambient light, so grove nights stay dark.
static func with_grove(look: Dictionary, grove: Dictionary, amount: float) -> Dictionary:
	if amount <= 0.0 or grove.is_empty():
		return look
	var out := look.duplicate()
	var a := clampf(amount, 0.0, 1.0)
	var tint: Color = grove.light_tint
	var m: float = grove.mix * a
	var fog: Color = (grove.fog_color as Color) * clampf(DayClock.daylight(float(look.ambient)), 0.15, 1.0)
	fog.a = 1.0
	out.fog_color = (look.fog_color as Color).lerp(fog, a)
	out.fog_density = lerpf(float(look.fog_density), maxf(float(look.fog_density), float(grove.fog_density)), a)
	out.sun_color = (look.sun_color as Color).lerp((look.sun_color as Color) * tint, m)
	out.sky_horizon = (look.sky_horizon as Color).lerp(out.fog_color, m)
	return out


## The look with the dark mist (S4-15) blended in by `amount`: close, dark fog and dimmer light.
static func with_dark_mist(look: Dictionary, amount: float) -> Dictionary:
	if amount <= 0.0:
		return look
	var a := clampf(amount, 0.0, 1.0)
	var out := look.duplicate()
	out.fog_color = (look.fog_color as Color).lerp(Color(0.035, 0.03, 0.055), a * 0.9)
	out.fog_density = lerpf(float(look.fog_density), maxf(float(look.fog_density), 0.07), a)
	out.ambient = float(look.ambient) * (1.0 - 0.35 * a)
	return out


## S10-1: the look in the silent valley: `inside` it, pale, close air and a blank sky; where it is `grey`, hardly twenty steps to
## see and the sun only a paleness. In the colour round a lit lamp it is brighter, with the mist standing round about.
static func with_silence(look: Dictionary, grey: float, inside: float) -> Dictionary:
	if inside <= 0.0:
		return look
	var out := look.duplicate()
	var light := clampf(DayClock.daylight(float(look.ambient)), 0.05, 1.0)
	var pale := Color(0.66, 0.69, 0.72) * light
	pale.a = 1.0
	var veil := inside * lerpf(0.55, 1.0, grey)
	out.fog_color = (look.fog_color as Color).lerp(pale, veil)
	out.fog_density = lerpf(float(look.fog_density), lerpf(0.018, 0.05, grey), inside)
	out.sun_energy = float(look.sun_energy) * (1.0 - 0.75 * grey * inside)
	out.moon_energy = float(look.moon_energy) * (1.0 - 0.6 * grey * inside)
	out.sky_top = (look.sky_top as Color).lerp(pale, veil)
	out.sky_horizon = (look.sky_horizon as Color).lerp(pale, veil)
	out.stars = float(look.stars) * (1.0 - veil)
	out.clouds = lerpf(float(look.get("clouds", 0.45)), 0.0, veil)
	return out


## S5-36: the look down in the catacombs, blended in by `amount`: no sun or moon, close dark air, and just enough
## light to find the way.
static func with_halls(look: Dictionary, amount: float) -> Dictionary:
	if amount <= 0.0:
		return look
	var a := clampf(amount, 0.0, 1.0)
	var out := look.duplicate()
	out.sun_energy = float(look.sun_energy) * (1.0 - a)
	out.moon_energy = float(look.moon_energy) * (1.0 - a)
	out.ambient = lerpf(float(look.ambient), 0.16, a)
	out.fog_color = (look.fog_color as Color).lerp(Color(0.03, 0.035, 0.045), a)
	out.fog_density = lerpf(float(look.fog_density), 0.045, a)
	return out


## S24-1: the look down in the sea at Bellhaven, blended in by `amount`; `dry`: in the clear air under the dome. Blue-green by day and
## nearly black by night, and little is left of the sun.
static func with_frost(look: Dictionary, amount: float) -> Dictionary:
	if amount <= 0.0:
		return look
	var light := clampf(DayClock.daylight(float(look.ambient)), 0.0, 1.0)
	var haze := Color(0.1, 0.13, 0.21).lerp(Color(0.72, 0.83, 0.93), light)
	var out := look.duplicate()
	out.sun_color = (look.sun_color as Color).lerp(Color(0.86, 0.93, 1.0), 0.55 * amount)
	out.fog_color = (look.fog_color as Color).lerp(haze, 0.8 * amount)
	out.fog_density = float(look.fog_density) + 0.0045 * amount
	out.sky_horizon = (look.sky_horizon as Color).lerp(haze, 0.6 * amount)
	return out


static func with_sand(look: Dictionary, hot: float, storm: float) -> Dictionary:
	if hot <= 0.0 and storm <= 0.0:
		return look
	var light := clampf(DayClock.daylight(float(look.ambient)), 0.0, 1.0)
	var haze := Color(0.13, 0.11, 0.14).lerp(Color(0.96, 0.84, 0.62), light)
	var dust := Color(0.1, 0.07, 0.05).lerp(Color(0.8, 0.58, 0.33), light)
	var out := look.duplicate()
	out.sun_color = (look.sun_color as Color).lerp(Color(1.0, 0.9, 0.7), 0.5 * hot)
	out.fog_color = (look.fog_color as Color).lerp(haze, 0.55 * hot).lerp(dust, storm)
	out.fog_density = lerpf(float(look.fog_density) + 0.0008 * hot, 0.11, storm * storm)
	out.sky_horizon = (look.sky_horizon as Color).lerp(haze, 0.55 * hot).lerp(dust, storm)
	out.sky_top = (look.sky_top as Color).lerp(dust, 0.9 * storm)
	out.sun_energy = float(look.sun_energy) * (1.0 - 0.7 * storm)
	out.stars = float(look.stars) * (1.0 - storm)
	out.clouds = float(look.get("clouds", 0.45)) * (1.0 - 0.7 * hot)
	return out


const UNDER_AIR := Color(0.07, 0.15, 0.19)
const UNDER_AMBIENT := Color(0.56, 0.64, 0.7)


## S28-1: the look of Underhaven, blended in by `amount`: no sun, no stars, the same at every hour. What light there is comes off the mushrooms: a faint teal from
## below and violet from above, and a mist that lets one see a good way.
static func with_under(look: Dictionary, amount: float, air := UNDER_AIR) -> Dictionary:
	if amount <= 0.0:
		return look
	var a := clampf(amount, 0.0, 1.0)
	var out := look.duplicate()
	out.sun_energy = float(look.sun_energy) * (1.0 - a)
	out.moon_energy = float(look.moon_energy) * (1.0 - a)
	out.ambient = lerpf(float(look.ambient), 1.0, a)
	out.fog_color = (look.fog_color as Color).lerp(air, a)
	out.fog_density = lerpf(float(look.fog_density), 0.012, a)
	out.sky_top = (look.sky_top as Color).lerp(Color(0.12, 0.13, 0.26), a)
	out.sky_horizon = (look.sky_horizon as Color).lerp(Color(air.r * 1.7, air.g * 1.75, air.b * 1.65), a)
	out.stars = float(look.stars) * (1.0 - a)
	out.clouds = float(look.get("clouds", 0.45)) * (1.0 - a)
	return out


static func with_deep(look: Dictionary, amount: float, dry: float) -> Dictionary:
	if amount <= 0.0:
		return look
	var a := clampf(amount, 0.0, 1.0)
	var light := clampf(DayClock.daylight(float(look.ambient)), 0.0, 1.0)
	var sea := Color(0.012, 0.05, 0.085).lerp(Color(0.06, 0.3, 0.37), light)
	var out := look.duplicate()
	out.sun_energy = float(look.sun_energy) * (1.0 - lerpf(0.72, 0.45, dry) * a)
	out.sun_color = (look.sun_color as Color).lerp(Color(0.6, 0.92, 0.95), a * lerpf(0.8, 0.25, dry))
	out.moon_energy = float(look.moon_energy) * (1.0 - 0.6 * a)
	out.ambient = lerpf(float(look.ambient), lerpf(0.26, 0.46, light), a)
	out.fog_color = (look.fog_color as Color).lerp(sea, a)
	out.fog_density = lerpf(float(look.fog_density), lerpf(0.026, 0.009, dry), a)
	var gloom := clampf(amount - 1.0, 0.0, 1.0)  # (S24-2: the kelp forest)
	if gloom > 0.0:
		sea = sea.darkened(0.75 * gloom)
		out.sun_energy *= 1.0 - 0.85 * gloom
		out.moon_energy *= 1.0 - 0.85 * gloom
		out.ambient *= 1.0 - 0.6 * gloom
		out.fog_color = sea
		out.fog_density += 0.016 * gloom
	out.sky_top = (look.sky_top as Color).lerp(sea.lightened(0.12), a)
	out.sky_horizon = (look.sky_horizon as Color).lerp(sea, a)
	out.stars = float(look.stars) * (1.0 - a)
	out["clouds"] = float(look.get("clouds", 0.45)) * (1.0 - a)
	return out


## The look at hour `h`, with the morning mist (open ground only), the Highlands and the grove
## blended in by how much the player stands in each.
static func look_at(c: DayClock, h: float, grove: float, highland: float, coast: float = 0.0, ruinwood: float = 0.0) -> Dictionary:
	var look := c.sample(h)
	look = with_place(look, c.coast, coast)
	look = with_place(look, c.ruinwood, ruinwood)
	look = with_mist(look, c.morning_mist, h, clampf(1.0 - grove - highland - 0.6 * coast - 0.5 * ruinwood, 0.0, 1.0))
	look = with_highlands(look, c.highlands, highland)
	return with_grove(look, c.grove, grove * (1.0 - ruinwood))


## S5-10: the look with a place (DayClock.coast or ruinwood) blended in by `amount`: its fog, the tint of
## its light and its sky. The sky keeps the hour's own colours at sunrise, sunset and night.
static func with_place(look: Dictionary, place: Dictionary, amount: float) -> Dictionary:
	if amount <= 0.0 or place.is_empty():
		return look
	var out := look.duplicate()
	var a := clampf(amount, 0.0, 1.0)
	var light := clampf(DayClock.daylight(float(look.ambient)), 0.15, 1.0)
	var m: float = place.mix * a
	var by_day := m * smoothstep(0.45, 0.95, light)
	var fog: Color = (place.fog_color as Color) * light
	fog.a = 1.0
	out.fog_color = (look.fog_color as Color).lerp(fog, a * (0.45 + 0.45 * smoothstep(0.45, 0.95, light)))
	out.fog_density = lerpf(float(look.fog_density), float(place.fog_density), a)
	out.sun_color = (look.sun_color as Color).lerp((look.sun_color as Color) * (place.light_tint as Color), m)
	out.sky_top = (look.sky_top as Color).lerp(place.sky, by_day)
	out.sky_horizon = (look.sky_horizon as Color).lerp(fog, by_day)
	return out


## How thick the morning mist is at hour `h` (0..1): rising from mist.from to mist.peak, gone by
## mist.gone.
static func mist_at(mist: Dictionary, h: float) -> float:
	if mist.is_empty() or h <= float(mist.from) or h >= float(mist.gone):
		return 0.0
	if h < float(mist.peak):
		return smoothstep(float(mist.from), float(mist.peak), h)
	return 1.0 - smoothstep(float(mist.peak), float(mist.gone), h)


## The look with the morning mist at hour `h` blended in by `amount` (how open the ground is): thicker
## fog the colour of the mist, scaled by the light so it is never brighter than the morning.
static func with_mist(look: Dictionary, mist: Dictionary, h: float, amount: float) -> Dictionary:
	var a := mist_at(mist, h) * clampf(amount, 0.0, 1.0)
	if a <= 0.0:
		return look
	var out := look.duplicate()
	var fog: Color = (mist.fog_color as Color) * clampf(DayClock.daylight(float(look.ambient)) * 1.15, 0.2, 1.0)
	fog.a = 1.0
	out.fog_color = (look.fog_color as Color).lerp(fog, a)
	out.fog_density = lerpf(float(look.fog_density), maxf(float(look.fog_density), float(mist.fog_density)), a)
	return out


## The look with the Highlands blended in by `amount`: thinner fog (clear, crisp air), a cooler light
## and a clearer horizon.
static func with_highlands(look: Dictionary, hl: Dictionary, amount: float) -> Dictionary:
	if amount <= 0.0 or hl.is_empty():
		return look
	var out := look.duplicate()
	var a := clampf(amount, 0.0, 1.0)
	var m: float = hl.mix * a
	var fog: Color = (hl.fog_color as Color) * clampf(DayClock.daylight(float(look.ambient)), 0.15, 1.0)
	fog.a = 1.0
	out.fog_color = (look.fog_color as Color).lerp(fog, m)
	out.fog_density = lerpf(float(look.fog_density), minf(float(look.fog_density), float(hl.fog_density)), a)
	out.sun_color = (look.sun_color as Color).lerp((look.sun_color as Color) * (hl.light_tint as Color), m)
	return out

## Draws the current hour: sun and moon direction and strength, sky colours, stars, fog, ambient.
func apply() -> void:
	PetBody.night = PetBody.night_from_hour(clock.hour)  # night-glowing creatures shine with it
	var look := look_at(clock, clock.hour, grove_amount, highland_amount, coast_amount, ruinwood_amount)
	look = with_place(with_place(look, clock.bright, spire_amounts.x), clock.gloom, spire_amounts.y)
	look = Weather.with_rain(look, rain_amount)
	look = WeatherEvents.with_storm(look, storm_amount)
	look = Weather.with_fog(look, fog_amount)
	look = WeatherEvents.with_flash(look, flash)
	brightness = float(look.ambient)
	look = with_silence(look, grey_amount, silence_amount)
	look = with_dark_mist(look, dark_mist_amount)
	look = with_halls(look, underground)
	look = with_frost(look, frost.call() if frost.is_valid() else 0.0)
	if sand.is_valid():
		var hot: Vector2 = sand.call()
		look = with_sand(look, hot.x, hot.y)
	var deep: Vector2 = deep_weights.call() if deep_weights.is_valid() else Vector2.ZERO
	look = with_deep(look, deep.x, deep.y)
	var below: float = under.call() if under.is_valid() else 0.0
	look = with_under(look, below, under_tint.call() if under_tint.is_valid() else UNDER_AIR)
	horizon = look.sky_horizon
	var to_sun := DayClock.sun_direction(clock.hour)
	if _sun != null:
		_sun.light_color = look.sun_color
		_sun.light_energy = look.sun_energy
		_sun.visible = look.sun_energy > 0.01
		_aim(_sun, to_sun)
	if _moon != null and _moon.is_inside_tree():
		_moon.light_energy = look.moon_energy
		_moon.visible = look.moon_energy > 0.01
		_aim(_moon, -to_sun)
	if _sky != null:
		_sky.sky_top_color = look.sky_top
		_sky.sky_horizon_color = look.sky_horizon
		_sky.ground_horizon_color = (look.sky_horizon as Color).darkened(0.35)
		_sky.sky_cover_modulate = Color(1, 1, 1, look.stars)
	if _sky_shader != null:
		sky_shader_look(_sky_shader, look, to_sun, _cloud_drift)
		_sky_shader.set_shader_parameter("bow_amount", rainbow)
		_sky_shader.set_shader_parameter("bow_dir", Vector3(-to_sun.x, -0.12, -to_sun.z).normalized())
	if _env != null:
		_env.fog_light_color = look.fog_color
		_env.fog_density = look.fog_density
		_env.fog_sky_affect = lerpf(0.15, 1.0, minf(maxf(deep.x, below), 1.0))
		_env.adjustment_saturation = lerpf(1.1, 0.8, grey_amount)
		_env.ambient_light_energy = look.ambient
		_env.ambient_light_color = NIGHT_AMBIENT
		_env.tonemap_white = white_for(float(look.ambient))
		_env.glow_intensity = glow_for(float(look.ambient))
		_env.ambient_light_sky_contribution = 1.0 - night_floor(float(look.ambient), maxf(underground, dark_mist_amount))
		if below > 0.0:
			_env.ambient_light_color = NIGHT_AMBIENT.lerp(UNDER_AMBIENT, below)
			_env.ambient_light_sky_contribution = lerpf(_env.ambient_light_sky_contribution, 0.35, below)


## How much of the ambient light is NIGHT_AMBIENT rather than the sky's own: at night the sky gives next to nothing, and
## the unlit side of a room was pure black. `closed` 0..1: down in the catacombs or in the dark mist, which stay dark.
static func night_floor(ambient: float, closed: float) -> float:
	return 0.5 * (1.0 - smoothstep(0.2, 0.6, ambient)) * (1.0 - clampf(closed, 0.0, 1.0))


## S7-16: how bright something must be to show as white: by day there is so much light that sunlit grass was washed out.
static func white_for(ambient: float) -> float:
	return lerpf(1.0, 1.7, smoothstep(0.45, 0.68, ambient))


## S7-16: how strong the glow round bright things is: soft halos in the dark, next to nothing by day.
static func glow_for(ambient: float) -> float:
	return lerpf(1.3, 0.1, smoothstep(0.2, 0.7, ambient))


## S6-24: a falling star, from `tail` to `head` (directions), this bright (0: none).
func show_streak(tail: Vector3, head: Vector3, bright: float) -> void:
	if _sky_shader != null:
		_sky_shader.set_shader_parameter("streak_tail", tail)
		_sky_shader.set_shader_parameter("streak_head", head)
		_sky_shader.set_shader_parameter("streak_amount", bright)


## Sets Haven's sky shader (S4-13) for `look` (an hour's look), the sun's direction and how far the
## clouds have drifted.
static func sky_shader_look(mat: ShaderMaterial, look: Dictionary, to_sun: Vector3, drift: Vector2) -> void:
	var day := clampf(DayClock.daylight(float(look.ambient)), 0.0, 1.0)
	var sun: Color = look.sun_color
	var horizon: Color = look.sky_horizon
	mat.set_shader_parameter("sky_top", look.sky_top)
	mat.set_shader_parameter("sky_horizon", horizon)
	mat.set_shader_parameter("below", look.fog_color)
	mat.set_shader_parameter("stars_amount", float(look.stars))
	mat.set_shader_parameter("cloud_drift", drift)
	mat.set_shader_parameter("cloud_cover", float(look.get("clouds", 0.45)))  # S5-10: rain clouds
	var lit := Color.WHITE.lerp(sun, 0.45) if float(look.sun_energy) > 0.01 else Color.WHITE
	var cloud := horizon.lerp(lit, smoothstep(0.2, 0.9, day))
	mat.set_shader_parameter("cloud_color", cloud)
	mat.set_shader_parameter("cloud_shade", cloud.darkened(0.22).lerp(horizon, 0.25))
	# The warm glow round the sun: only while it is up, strongest when it is low.
	var glow := 0.0
	if float(look.sun_energy) > 0.01:
		glow = clampf(1.0 - to_sun.y * 2.2, 0.0, 1.0)
	mat.set_shader_parameter("glow_color", sun)
	mat.set_shader_parameter("glow_amount", glow)


## A new material for Haven's sky (sky.gdshader), with its cloud texture.
static func make_sky_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SKY_SHADER)
	mat.set_shader_parameter("stars", star_texture())
	mat.set_shader_parameter("cloud_noise", cloud_texture())
	return mat


## A 256x256 tiling noise picture the clouds are drawn from (made once, in code).
static func cloud_texture() -> NoiseTexture2D:
	if _clouds != null:
		return _clouds
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 11
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	_clouds = NoiseTexture2D.new()
	_clouds.width = 256
	_clouds.height = 256
	_clouds.seamless = true
	_clouds.generate_mipmaps = true
	_clouds.noise = noise
	return _clouds

## HOST. Sets the time for everyone (the /time command). Time only goes forward: an earlier hour is
## that hour tomorrow.
func set_hour(h: float) -> void:
	var wrapped := DayClock.wrap_hour(h)
	if wrapped < clock.hour:
		clock.day += 1
	clock.hour = wrapped
	apply()
	hour_set.emit(clock.hour)
	for id: int in listeners:
		_send(id, &"sync_hour", _now())


## HOST. A client asked for the time: remember it and answer. Returns the hour sent.
func handle_request(sender: int) -> float:
	listeners[sender] = true
	_send(sender, &"sync_hour", _now())
	return clock.hour


## CLIENT. Takes the host's time, day and weather.
func receive_hour(h: Variant, day: Variant = 0, weather: Variant = "") -> void:
	if not (h is float or h is int):
		return
	if day is int and int(day) >= 0:
		clock.day = day
	if weather is String and weather in ["", Weather.RAIN, Weather.FOG, Weather.CLEAR, Weather.STORM]:
		weather_set = weather
	clock.hour = DayClock.wrap_hour(float(h))
	apply()
	hour_set.emit(clock.hour)


@rpc("any_peer", "call_remote", "reliable")
func request_hour() -> void:
	if is_host:
		handle_request(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func sync_hour(h: Variant, day: Variant, weather: Variant) -> void:
	if not is_host:
		receive_hour(h, day, weather)


## "HH:MM" for an hour of the day, e.g. 18.5 -> "18:30".
static func format_hour(h: float) -> String:
	var minutes := int(floorf(DayClock.wrap_hour(h) * 60.0 + 0.5)) % (24 * 60)
	return "%02d:%02d" % [floori(minutes / 60.0), minutes % 60]


## A 2048x1024 night-sky panorama of small stars, made once in code (no image asset).
static func star_texture() -> ImageTexture:
	if _stars != null:
		return _stars
	var img := Image.create(2048, 1024, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(3600):
		var x := rng.randi_range(0, 2047)
		var y := rng.randi_range(0, 500)  # upper sky only (the horizon is at 512)
		# S4-13: brighter overall, a few much brighter, a few a little warm.
		var b := pow(rng.randf(), 2.2) * 0.75 + 0.25
		b *= 1.0 - float(y) / 800.0
		var tint := Color(b, b, b * 1.06, 1.0) if i % 7 else Color(b, b * 0.94, b * 0.82, 1.0)
		img.set_pixel(x, y, tint)
	_stars = ImageTexture.create_from_image(img)
	return _stars


func _aim(light: DirectionalLight3D, towards: Vector3) -> void:
	# A DirectionalLight3D shines along its -Z axis, i.e. away from where the light comes from.
	light.basis = Basis.looking_at(-towards, Vector3.UP)


func _send(peer: int, method: StringName, args: Array) -> void:
	if test_transport.is_valid():
		test_transport.call(peer, method, args)
		return
	var mp := multiplayer.multiplayer_peer
	if mp == null or mp is OfflineMultiplayerPeer:
		return  # offline (e.g. world.tscn opened from the editor): nobody to tell
	callv("rpc_id", [peer, method] + args)
