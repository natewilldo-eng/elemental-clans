class_name MistBanks
extends Node3D
## The dark mist you see (S4-15): soft dark banks low over the ground around the camera, where
## DarkMist says it is, thinning near lights; inside it the fog closes in (DayNight.dark_mist_amount)
## and, unless the world is Peaceful, the local player walks slower (PlayerController.mist_slow).

## How far around the camera banks are drawn (blocks) and the spacing of the grid they sit on.
const RADIUS := 60.0
const STEP := 4.0
## Most banks drawn at once.
const MAX_BANKS := 420
## How often (seconds) the banks are placed again.
const REFRESH_SECONDS := 0.4
## A bank's size (width, height) in blocks.
const BANK_SIZE := Vector2(9.0, 3.2)
const COLOR := Color(0.05, 0.035, 0.08)

var mist: DarkMist
var day_night: DayNight
var health: HealthSync
var lights: LightChooser
var ranges: Dictionary = {}
## Callable() -> Camera3D or null.
var camera: Callable
## Callable() -> PlayerController or null: the local player (slowed in the mist).
var player: Callable
var world_seed := 0

var _mm: MultiMesh
var _grounds: Dictionary = {}  # Vector2i of a bank's column -> its ground (S6-7: asking again took up to 20 ms)
var _since := REFRESH_SECONDS
var _here := 0.0


func setup(p_seed: int, p_mist: DarkMist, p_day_night: DayNight, p_health: HealthSync) -> void:
	world_seed = p_seed
	mist = p_mist
	day_night = p_day_night
	health = p_health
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
	mat.albedo_texture = _soft()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 1.5
	mat.disable_receive_shadows = true
	quad.material = mat
	_mm.mesh = quad
	_mm.instance_count = MAX_BANKS
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Banks"
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _process(delta: float) -> void:
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if mist == null or cam == null or day_night == null:
		return
	var h := day_night.clock.hour
	var at := mist.density(cam.global_position, h, lights, ranges)
	_here = move_toward(_here, at, delta * 0.8)
	day_night.dark_mist_amount = _here
	var me: PlayerController = player.call() if player.is_valid() else null
	if me != null:
		var feet := mist.density(me.global_position + Vector3(0, 0.5, 0), h, lights, ranges)
		me.mist_slow = 1.0 if health == null or health.peaceful else DarkMist.speed_scale(feet)
	_since += delta
	if _since >= REFRESH_SECONDS:
		_since = 0.0
		place(cam.global_position, h)


## Puts the banks around `center` for hour `h`. Returns how many are showing.
func place(center: Vector3, h: float) -> int:
	var n := 0
	if _grounds.size() > 4000:
		_grounds.clear()
	if DarkMist.night_amount(h) > 0.0:
		var cells := int(RADIUS / STEP)
		var ox := floorf(center.x / STEP) * STEP
		var oz := floorf(center.z / STEP) * STEP
		for iz in range(-cells, cells + 1):
			for ix in range(-cells, cells + 1):
				if n >= MAX_BANKS:
					break
				var x := ox + ix * STEP
				var z := oz + iz * STEP
				var off := Vector2(x - center.x, z - center.z).length()
				if off > RADIUS:
					continue
				# A little jitter (the same every time) so the grid does not show.
				var j := _jitter(int(x), int(z))
				var px := x + j.x
				var pz := z + j.y
				var column := Vector2i(floori(px), floori(pz))
				if not _grounds.has(column):
					_grounds[column] = float(TerrainGenerator.height_at(world_seed, column.x, column.y))
				var ground: float = _grounds[column]
				var pos := Vector3(px, ground + 1.0 + BANK_SIZE.y * 0.35, pz)
				var d := mist.density(pos, h, lights, ranges)
				if d < 0.08:
					continue
				var fade := 1.0 - smoothstep(RADIUS * 0.7, RADIUS, off)  # no hard edge far out
				var c := COLOR
				c.a = clampf(d * 0.75 * fade, 0.0, 0.7)
				var s := 0.8 + 0.4 * absf(j.x) / STEP
				_mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3(s, s, s)), pos))
				_mm.set_instance_color(n, c)
				n += 1
	_mm.visible_instance_count = n
	return n


static func _jitter(x: int, z: int) -> Vector2:
	var hsh := hash(Vector2i(x, z))
	return Vector2(float(hsh & 255) / 255.0 - 0.5, float((hsh >> 8) & 255) / 255.0 - 0.5) * STEP


## A soft round puff: opaque in the middle, clear at the edge.
static func _soft() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.4, Color(1, 1, 1, 0.75))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t
