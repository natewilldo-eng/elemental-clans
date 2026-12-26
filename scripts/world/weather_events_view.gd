class_name WeatherEventsView
extends Node3D
## S6-24: WeatherEvents as you see and hear them: lightning and thunder in a storm (no flash in comfort view), the
## rainbow and the falling stars (drawn by sky.gdshader), and the star that lies on the ground, with its light to be
## seen from far off. Taking from it goes through StructureSync as a chest does: the host decides, once for each player.

signal message(text: String)

const KEY := "fallen_star/%d/star"
const LOOT := {"skystone": 4, "glowcap": 1}
## Seconds a flash takes to fade, and sound takes from the furthest and the nearest strike.
const FLASH_SECONDS := 0.9
const THUNDER_AFTER := Vector2(5.0, 1.2)
## Streaks: seconds between them, how long one takes.
const STREAK_EVERY := Vector2(1.5, 7.0)
const STREAK_SECONDS := 0.9
## How near (blocks) someone must be to be told that a star has landed.
const TOLD_WITHIN := 500.0
const MIX_RATE := 22050

var world_seed := 0
var day_night: DayNight
var structures: StructureSync
var building: BuildingController
## Callable() -> Camera3D or null.
var camera: Callable
## No flashes (comfort view).
var comfort := false
## S6-10: it snows instead of raining: no storms and no rainbows.
var christmas := false
var flash := 0.0
var streak := 0.0  # how far the streak has got (0..1); 0: none
var star_day := -1

var _star: Node3D
var _hour := -1.0
var _day := -1
var _thunder_in := -1.0
var _thunder_near := 0.0
var _next_streak := 2.0
var _from := Vector3.UP
var _to := Vector3.UP
var _sound: AudioStreamPlayer
var _started := false
var _wind := 1.0  # (what the shader starts with)

static var _thunder: AudioStreamWAV


func _ready() -> void:
	_sound = AudioStreamPlayer.new()
	_sound.stream = make_thunder()
	add_child(_sound)


## How much of a storm there is now (0..1).
func storm() -> float:
	return 0.0 if christmas else day_night.weather_amount(Weather.STORM)


## S7-15: how hard the wind blows on what grows: a light breeze, more in rain, most in a storm.
static func wind_strength(storm_now: float, rain_now: float) -> float:
	return 1.0 + 0.4 * rain_now + 1.2 * storm_now


func _process(delta: float) -> void:
	if day_night == null:
		return
	var clock := day_night.clock
	var a := storm()
	day_night.storm_amount = move_toward(day_night.storm_amount, a, delta / 5.0)
	var wind := wind_strength(day_night.storm_amount, day_night.rain_amount)
	if not is_equal_approx(wind, _wind):
		_wind = wind
		BlockLibrary.set_wind(wind)
	if a > 0.4 and clock.day == _day and clock.hour > _hour and clock.hour - _hour < 0.1:
		var s := WeatherEvents.strike_between(world_seed, clock.day, _hour, clock.hour)
		if not s.is_empty():
			strike(s.near)
	_hour = clock.hour
	_day = clock.day
	flash = maxf(flash - delta / FLASH_SECONDS, 0.0)
	day_night.flash = flash * flash
	if _thunder_in >= 0.0:
		_thunder_in -= delta
		if _thunder_in < 0.0:
			_sound.pitch_scale = lerpf(0.7, 1.05, _thunder_near)
			_sound.volume_db = lerpf(-20.0, -7.0, _thunder_near) - 14.0 * day_night.underground
			_sound.play()
	day_night.rainbow = 0.0 if christmas or day_night.weather_set != "" else WeatherEvents.rainbow(world_seed, clock.day, clock.hour)
	_fall(delta, WeatherEvents.stars_fall(world_seed, clock.day, clock.hour))
	var lying := WeatherEvents.star_now(world_seed, clock.day, clock.hour)
	if lying != star_day:
		_lay(lying)
	if _star != null:
		_star.visible = not structures.opened.has(KEY % star_day)
	_started = true


## Lightning, `near` (0..1): light now, thunder a little later.
func strike(near: float) -> void:
	if not comfort:
		flash = lerpf(0.5, 1.0, near)
	if _thunder_in < 0.0:
		_thunder_in = lerpf(THUNDER_AFTER.x, THUNDER_AFTER.y, near)
		_thunder_near = near


func _fall(delta: float, on: bool) -> void:
	if streak > 0.0:
		streak += delta / STREAK_SECONDS
		if streak >= 1.0:
			streak = 0.0
	elif on:
		_next_streak -= delta
		if _next_streak <= 0.0:
			_next_streak = randf_range(STREAK_EVERY.x, STREAK_EVERY.y)
			var way := randf() * TAU
			_from = Vector3(cos(way), randf_range(0.6, 1.3), sin(way)).normalized()
			_to = (_from + Vector3(cos(way + 1.6) * 0.5, -0.35, sin(way + 1.6) * 0.5)).normalized()
			streak = 0.001
	var head := _from.slerp(_to, streak)
	var tail := _from.slerp(_to, maxf(streak - 0.35, 0.0))
	day_night.show_streak(tail, head, sin(streak * PI) if streak > 0.0 else 0.0)


## The star of `day` lies on the ground now (-1: none does).
func _lay(day: int) -> void:
	if _star != null:
		_star.queue_free()
		_star = null
		structures.spots.erase(KEY % star_day)
	star_day = day
	if day < 0:
		return
	var cell := WeatherEvents.star_cell(world_seed, day, building.edit_log.terrain_getter)
	for i in 24:  # on what has been built there, or down where it was dug away
		if BuildingController.is_solid(building.block_at(cell)):
			cell.y += 1
		elif not BuildingController.is_solid(building.block_at(cell + Vector3i.DOWN)):
			cell.y -= 1
	var key := KEY % day
	structures.spots[key] = {"key": key, "type": "chest", "center": Vector3(cell) + Vector3(0.5, 0.3, 0.5), "marker": {"type": "chest", "id": "star", "star": true, "loot": LOOT}}
	_star = make_star()
	_star.position = Vector3(cell) + Vector3(0.5, 0.0, 0.5)
	add_child(_star)
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if not _started or cam == null or structures.opened.has(key):
		return
	var way := _star.position - cam.global_position
	if way.length() <= TOLD_WITHIN:
		message.emit(Strings.t("weather.star_fell", {"way": Strings.t("dir.%s" % direction(way))}))


## "n", "ne", ...: which way `v` points (north is -z).
static func direction(v: Vector3) -> String:
	return ["n", "ne", "e", "se", "s", "sw", "w", "nw"][posmod(roundi(atan2(v.x, -v.z) / (TAU / 8.0)), 8)]


## A little star, half sunk in the ground, and a thin column of light over it.
static func make_star() -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.9, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.8, 1.0)
	mat.emission_energy_multiplier = 1.6
	for i in 3:
		var part := StructureSync._box(Vector3(0.42, 0.42, 0.42), mat)
		part.position.y = 0.26
		part.rotation = Vector3(0.6, 0.0, 0.6) * i + Vector3(0, 0.5 * i, 0.2)
		root.add_child(part)
	var beam := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.5
	tube.bottom_radius = 0.16
	tube.height = 90.0
	tube.radial_segments = 10
	tube.cap_top = false
	tube.cap_bottom = false
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	light.cull_mode = BaseMaterial3D.CULL_DISABLED
	light.disable_fog = true
	light.albedo_color = Color(0.5, 0.75, 1.0, 0.22)
	tube.material = light
	beam.mesh = tube
	beam.position.y = 45.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.6, 0.82, 1.0)
	glow.omni_range = 7.0
	glow.light_energy = 1.4
	glow.position.y = 0.9
	root.add_child(glow)
	return root


## Far thunder: deep noise that rolls and dies away. Made in code.
static func make_thunder() -> AudioStreamWAV:
	if _thunder != null:
		return _thunder
	var rng := RandomNumberGenerator.new()
	rng.seed = 624
	var n := int(4.5 * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var low := 0.0
	var deep := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		low = lerpf(rng.randf_range(-1.0, 1.0), low, 0.965)
		deep = lerpf(low, deep, 0.9)
		var rolls := 0.55 + 0.45 * sin(t * 5.3 + 1.7 * sin(t * 2.1))
		var loud := minf(t / 0.12, 1.0) * exp(-t * 0.85) * rolls * clampf((4.5 - t) / 0.5, 0.0, 1.0)
		data.encode_s16(i * 2, int(clampf(deep * loud * 5.4, -1.0, 1.0) * 32767.0))
	_thunder = AudioStreamWAV.new()
	_thunder.format = AudioStreamWAV.FORMAT_16_BITS
	_thunder.mix_rate = MIX_RATE
	_thunder.data = data
	return _thunder
