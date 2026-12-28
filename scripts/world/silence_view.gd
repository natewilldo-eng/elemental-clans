class_name SilenceView
extends Node3D
## S10-1: how the silent valley (StorySync, SilentValley) looks and sounds, on every peer: grey land and close, pale mist by
## day too, no birds, wind, rain or music; and round each lamp that burns again the colour, one bird and a quiet tune. Only
## looks and sounds: what the dark mist costs at night is DarkMist's (which keeps out of what is healed).

## S17-1: how fast it runs out from the city's middle once the Snuffer has been beaten; and how far off the whole tune is heard then.
const SWEEP := 26.0
const HEARD := 260.0
## How fast the colour spreads from a lamp just lit (blocks a second), and how fast the view follows (per second).
const SPREAD := 4.5
const FOLLOW := 0.7
## The pale banks round the camera.
const BANKS := 150
const REACH := 46.0
const STEP := 7.0
const BANK_SIZE := Vector2(13.0, 6.0)
const BANK_SECONDS := 0.5
## How many new places' ground may be worked out at once (about 0.2 ms each), and how many are remembered.
const NEW_GROUNDS := 12
const GROUNDS_KEPT := 3000
## Most healed places the block shader knows of.
const MOST := 8
## The tune, fuller as more lamps burn (S11-4): from how many on, and which.
static var TUNES: Array[Array] = [[7, "valley_tune_4"], [5, "valley_tune_3"], [3, "valley_tune_2"], [0, "valley_tune"]]
const TUNE_LOUD := 0.5
## Seconds after a lamp is lit: the bird, and the tune.
const BIRD_AFTER := 2.4
const TUNE_AFTER := 5.0
const TUNE_GAP := 9.0
## How much of the usual birdsong there is where the colour has come back.
const FEW_BIRDS := 0.22

var story: StorySync
var day_night: DayNight
var lights: LightChooser
var place_sounds: PlaceSounds
var wind: WindSound
var weather: WeatherView
var music: MusicPlayer
var wildlife: WildlifeView
## Optional: the land in the distance, which is grey there too.
var far_land: FarLand
var camera: Callable
## S17-1. Optional; and Callable() -> bool: the player here is in the Snuffer's hall and will see it when they come up.
var ending: EndingSync
var away: Callable

## How far the colour has come back round each lit lamp: id -> blocks.
var spread: Dictionary = {}
## At the camera: how grey, and how far inside the valley (0..1).
var grey := 0.0
var inside := 0.0

## How far from the city's middle the whole valley is healed (blocks).
var sweep := 0.0

var _was_won := false
var _finale := 0.0
var _mm: MultiMesh
var _since := BANK_SECONDS
var _tune := AudioStreamPlayer.new()
var _tune_in := 1.0
var _birds: Array = []  # [seconds left, where]
var _sent: Array = []
var _was_inside := false
var _grounds: Dictionary = {}  # Vector2i -> how high the ground is

static var _bird: AudioStreamWAV


func setup(p_story: StorySync, p_day_night: DayNight) -> void:
	story = p_story
	day_night = p_day_night
	for id in story.lit:
		spread[id] = SilentValley.heal(story.lit.size())
	story.changed.connect(_on_changed)
	add_child(_tune)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = BANK_SIZE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = MistBanks._soft()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 2.5
	quad.material = mat
	_mm.mesh = quad
	_mm.instance_count = BANKS
	_mm.visible_instance_count = 0
	var banks := MultiMeshInstance3D.new()
	banks.multimesh = _mm
	banks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(banks)


## A lamp was lit just now (`what`: its id), or how things stand has arrived ("": nothing moves).
func _on_changed(what: String) -> void:
	for id in story.lit:
		if not spread.has(id):
			spread[id] = 0.0 if id == what else SilentValley.heal(story.lit.size())
	var lamps := story.healed()
	if lamps.has(what):
		_birds.append([BIRD_AFTER, Vector3(lamps[what]) + Vector3(0.5, 4.5, 0.5)])
		_birds.append([BIRD_AFTER + 2.6, Vector3(lamps[what]) + Vector3(2.5, 5.0, 0.5)])
		_tune.stop()
		_tune_in = TUNE_AFTER


## [Vector3(x, z, blocks)] for SilentValley.grey_at.
func circles() -> Array:
	var out: Array = []
	for id: String in spread:  # (also one that has just been put out: the grey closes in again)
		var cell: Variant = story.cell_of(id)
		if cell != null:
			out.append(Vector3(cell.x + 0.5, cell.z + 0.5, float(spread[id])))
	if sweep > 0.0 and not story.valley.is_empty():
		out.push_front(Vector3(story.valley.center.x, story.valley.center.y, sweep))
	return out


## S17-1: the whole valley wakes: at once if it did so long ago, or before the eyes of whoever is here.
func _wake(delta: float) -> void:
	var won: bool = story.over
	if won and not _was_won and (ending == null or not ending.gathered):
		sweep = SilentValley.RADIUS * 2.0
	elif won and sweep < SilentValley.RADIUS * 2.0 and not (away.is_valid() and away.call()):
		if sweep <= 0.0:
			_finale = 1.0
		sweep += SWEEP * delta
	_was_won = won


## How grey it is at `at`, and how far inside the valley that is.
func here(at: Vector3) -> Vector2:
	if story.valley.is_empty() or day_night.underground > 0.5:
		return Vector2.ZERO
	var p := Vector2(at.x, at.z)
	return Vector2(SilentValley.grey_at(p, story.valley.center, circles()), 0.0 if p.distance_to(story.valley.center) < sweep else SilentValley.inside(p, story.valley.center))


func _process(delta: float) -> void:
	for id: String in spread.keys():
		var burns := story.lit.has(id)
		spread[id] = move_toward(spread[id], SilentValley.heal(story.lit.size()) if burns else 0.0, SPREAD * delta)
		if not burns and spread[id] <= 0.0:
			spread.erase(id)
			if lights != null and story.cell_of(id) != null:
				lights.beacons.erase(story.cell_of(id) + Vector3i.UP)
	_wake(delta)
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam == null or story == null:
		return
	var at := cam.global_position
	var to := here(at)
	grey = move_toward(grey, to.x, FOLLOW * delta)
	inside = move_toward(inside, to.y, FOLLOW * delta)
	day_night.grey_amount = grey
	day_night.silence_amount = inside
	_color_blocks()
	_keep_mist_out()
	_quieten()
	_sing(delta)
	_since += delta
	if _since >= BANK_SECONDS:
		_since = 0.0
		place(at)
	if to.y > 0.6 and not _was_inside:
		_was_inside = true
		if not story.lit.has(SilentValley.DOORSTEP):
			story.whispered.emit(Strings.t("story.told.silence"))
	elif to.y < 0.1:
		_was_inside = false


func _color_blocks() -> void:
	if story.valley.is_empty():
		return
	var c: Vector2 = story.valley.center
	var round_lamps := PackedVector3Array()
	for v: Vector3 in circles().slice(0, MOST):
		round_lamps.append(v)
	var is_silent := 0.0 if sweep >= SilentValley.RADIUS * 2.0 else 1.0
	var now := [BlockLibrary.last_materials.size(), round_lamps, is_silent]
	if now == _sent:
		return
	_sent = now
	if far_land != null:
		far_land._mat.set_shader_parameter("silent", Vector4(c.x, c.y, SilentValley.RADIUS, is_silent if sweep < SilentValley.RADIUS else 0.0))
	for m in BlockLibrary.last_materials:
		m.set_shader_parameter("silent", Vector4(c.x, c.y, SilentValley.RADIUS, is_silent))
		m.set_shader_parameter("healed_count", round_lamps.size())
		if not round_lamps.is_empty():
			var all := round_lamps.duplicate()
			all.resize(MOST)
			m.set_shader_parameter("healed", all)


func _keep_mist_out() -> void:
	if lights == null:
		return
	for id: String in spread:
		if story.cell_of(id) != null:
			lights.beacons[story.cell_of(id) + Vector3i.UP] = float(spread[id])


func _quieten() -> void:
	var heard := lerpf(1.0, FEW_BIRDS * (1.0 - grey), inside)
	if place_sounds != null:
		place_sounds.quiet = heard
	if wind != null:
		wind.quiet = 1.0 - inside
	if weather != null:
		weather.quiet = 1.0 - inside
	if music != null:
		music.silenced = inside > 0.3 or _finale > 0.0
	if wildlife != null:
		wildlife.visible = inside < 0.5


func _sing(delta: float) -> void:
	for b: Array in _birds.duplicate():
		b[0] -= delta
		if b[0] <= 0.0:
			_birds.erase(b)
			BlockEffects.sound(self, b[1], bird(), 2.0)
	if _finale > 0.0:
		_sing_out()
		return
	var loud := inside * (1.0 - grey) * (music.volume if music != null else 0.0) if not story.lit.is_empty() else 0.0
	if _tune.playing:
		_tune.volume_db = linear_to_db(maxf(loud * TUNE_LOUD, 0.0001))
		_tune_in = TUNE_GAP
		if loud <= 0.0:
			_tune.stop()
	elif loud > 0.4 * (music.volume if music != null else 0.0) and (music == null or not music.hushed):
		_tune_in -= delta
		if _tune_in <= 0.0:
			_tune.stream = load("res://data/music/%s.res" % tune_for(story.lit.size()))
			_tune.volume_db = -60.0
			_tune.play()


## S17-1: the whole tune, once through, for everybody anywhere near the valley.
func _sing_out() -> void:
	var c: Vector2 = story.valley.center
	var cam: Camera3D = camera.call()
	var near := Vector2(cam.global_position.x, cam.global_position.z).distance_to(c) < HEARD
	if _finale >= 1.0 and near:
		_finale = 0.5
		_tune.stream = load("res://data/music/%s.res" % TUNES[0][1])
		_tune.play()
		for i in 5:
			_birds.append([3.0 + i * 1.7, cam.global_position + Vector3(6.0 * cos(i * 2.4), 6.0, 6.0 * sin(i * 2.4))])
	elif not _tune.playing or not near:
		_tune.stop()
		_finale = 0.0
	_tune.volume_db = linear_to_db(maxf(music.volume if music != null else 0.0, 0.0001))


## Puts pale mist round `center`, thickest where the colour ends. Returns how many banks show.
func place(center: Vector3) -> int:
	var n := 0
	var new_ones := 0
	if _grounds.size() > GROUNDS_KEPT:
		_grounds.clear()
	if inside > 0.02 and not story.valley.is_empty():
		var light := clampf(DayClock.daylight(day_night.brightness), 0.06, 1.0)
		var cells := int(REACH / STEP)
		var ox := floorf(center.x / STEP) * STEP
		var oz := floorf(center.z / STEP) * STEP
		for iz in range(-cells, cells + 1):
			for ix in range(-cells, cells + 1):
				var x := ox + ix * STEP
				var z := oz + iz * STEP
				var j := MistBanks._jitter(int(x), int(z)) * (STEP / MistBanks.STEP)
				var p := Vector2(x + j.x, z + j.y)
				var off := p.distance_to(Vector2(center.x, center.z))
				if off > REACH or n >= BANKS:
					continue
				var g := SilentValley.grey_at(p, story.valley.center, circles())
				if g < 0.1:
					continue
				var cell := Vector2i(p.floor())
				if not _grounds.has(cell):
					new_ones += 1
					if new_ones > NEW_GROUNDS:
						continue
					_grounds[cell] = float(TerrainGenerator.height_at(story.world_seed, cell.x, cell.y))
				var ground: float = _grounds[cell]
				var near := smoothstep(7.0, 18.0, off) * (1.0 - smoothstep(REACH * 0.75, REACH, off))
				_mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, Vector3(p.x, ground + 1.0 + BANK_SIZE.y * 0.32, p.y)))
				_mm.set_instance_color(n, Color(0.72 * light, 0.75 * light, 0.78 * light, g * near * 0.36))
				n += 1
	if new_ones > NEW_GROUNDS:
		_since = BANK_SECONDS - 0.05  # the rest in a moment
	_mm.visible_instance_count = n
	return n


## Which form of the tune plays when `lamps` burn.
static func tune_for(lamps: int) -> String:
	for t in TUNES:
		if lamps >= int(t[0]):
			return t[1]
	return str(TUNES.back()[1])


## One small bird: three falling notes and a question.
static func bird() -> AudioStreamWAV:
	if _bird == null:
		var raw := PackedFloat32Array()
		raw.resize(int(1.9 * PlaceSounds.MIX_RATE))
		PlaceSounds._whistle(raw, 0.05, 0.2, 3300.0, 2750.0, 0.9)
		PlaceSounds._whistle(raw, 0.33, 0.2, 2950.0, 2480.0, 0.9)
		PlaceSounds._whistle(raw, 0.61, 0.24, 2620.0, 2300.0, 0.8)
		PlaceSounds._whistle(raw, 1.08, 0.34, 2350.0, 3350.0, 1.0)
		_bird = PlaceSounds._loop(raw, raw.size(), 0)
		_bird.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return _bird
