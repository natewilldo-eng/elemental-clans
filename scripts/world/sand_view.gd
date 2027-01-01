class_name SandView
extends Node3D
## S27-1: Sandhallow as one sees and hears it: sand that drifts along the ground, the wall of a storm and the thick air in it, pools that are not there,
## old lamps that glow up through the sand at night, and the warm winds there and back. Only looks, on each peer.

const WALL := preload("res://scripts/world/storm_wall.gdshader")
const LANE := preload("res://scripts/world/wind_lane.gdshader")
const MIRAGE := preload("res://scripts/world/mirage.gdshader")
const GRAINS := 900
const FAR := 420.0
## How wide and how high the wall of a storm is, and how much it bends.
const WIDE := 340.0
const HIGH := 62.0
const BEND := 46.0
## How much sand may lie over a lamp for its glow to show, and how often that is looked up.
const DEEPEST := 12
const LOOKS := 2.5

var world_seed := 0
var camera: Callable
var daylight: Callable
var sync: SandSync
## How much hot air there is where the camera is, and how much storm (DayNight.sand).
var amounts := Vector2.ZERO
var _dust := GPUParticles3D.new()
var _dust_mat := ParticleProcessMaterial.new()
var _wind := AudioStreamPlayer.new()
var _walls: Array[MeshInstance3D] = []
var _wall_mats: Array[ShaderMaterial] = []
var _lanes: Array[MeshInstance3D] = []
var _lane_mat := ShaderMaterial.new()
var _pool_mat := ShaderMaterial.new()
var _pools := Node3D.new()
var _glows: Array[MeshInstance3D] = []
var _glow_mat := StandardMaterial3D.new()
var _since := LOOKS


func setup(p_seed: int) -> void:
	world_seed = p_seed
	_dust.amount = GRAINS
	_dust.lifetime = 2.2
	_dust.preprocess = 1.5
	_dust.local_coords = false
	_dust.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	_dust_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_dust_mat.emission_box_extents = Vector3(18, 6, 18)
	_dust_mat.spread = 9.0
	_dust_mat.gravity = Vector3.ZERO
	_dust_mat.turbulence_enabled = true
	_dust_mat.turbulence_noise_strength = 1.6
	_dust_mat.turbulence_noise_scale = 3.0
	_dust_mat.scale_min = 0.5
	_dust_mat.scale_max = 1.6
	_dust.process_material = _dust_mat
	var grain := QuadMesh.new()
	grain.size = Vector2(0.05, 0.05)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.93, 0.78, 0.52, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	grain.material = mat
	_dust.draw_pass_1 = grain
	_dust.emitting = false
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)
	_wind.stream = WindSound.make_stream()
	_wind.volume_db = -60.0
	add_child(_wind)
	for k in 3:
		var w := ShaderMaterial.new()
		w.shader = WALL
		w.set_shader_parameter("cloud", Color(0.86, 0.64, 0.38).darkened(0.1 * k))
		w.set_shader_parameter("haze", Color(0.93, 0.82, 0.62))
		w.set_shader_parameter("turn", 0.22 - 0.08 * k)
		w.set_shader_parameter("thick", 1.5)
		w.render_priority = -1 - k
		var m := MeshInstance3D.new()
		m.mesh = make_wall(1.0 + 0.12 * k)
		m.material_override = w
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_walls.append(m)
		_wall_mats.append(w)
	_lane_mat.shader = LANE
	for l: Dictionary in Sandhallow.lanes(world_seed):
		var way := MeshInstance3D.new()
		way.mesh = StormView.make_lane(l.points)
		way.material_override = _lane_mat
		way.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(way)
		_lanes.append(way)
	_pool_mat.shader = MIRAGE
	add_child(_pools)
	for at in Sandhallow.pools(world_seed):
		var pool := MeshInstance3D.new()
		var flat := PlaneMesh.new()
		flat.size = Vector2(13, 11)
		pool.mesh = flat
		pool.material_override = _pool_mat
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pool.position = at
		_pools.add_child(pool)
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_mat.disable_fog = true
	_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glow_mat.albedo_texture = _round()
	for l: Vector3i in Sandhallow.lamps(world_seed):
		var g := MeshInstance3D.new()
		var disc := PlaneMesh.new()
		disc.size = Vector2(6.5, 6.5)
		g.mesh = disc
		g.material_override = _glow_mat
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visibility_range_end = 90.0
		g.visible = false
		g.set_meta("lamp", l)
		add_child(g)
		_glows.append(g)


static func _round() -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = ramp
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


## The front of a storm: a wall that bends back at its ends and leans over at the top. It goes along +Z.
static func make_wall(times: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 28
	var rows := 6
	var at := func(i: int, j: int) -> Vector3:
		var u := float(i) / n * 2.0 - 1.0
		var v := float(j) / rows
		return Vector3(u * WIDE * 0.5 * times, v * HIGH * times * (1.0 - pow(absf(u), 3.0)), -BEND * u * u + 9.0 * sin(v * PI * 0.75) - 4.0 * sin(u * 9.0 + v * 2.0))
	for i in n:
		for j in rows:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				st.set_uv(Vector2(float(i + c.x) / n, 0.14 + 0.86 * float(j + c.y) / rows))  # (it stands on the ground: no soft edge there)
				st.add_vertex(at.call(i + c.x, j + c.y))
	st.generate_normals()
	return st.commit()


func _process(delta: float) -> void:
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam == null:
		return
	var at := cam.global_position
	var c := Sandhallow.center(world_seed)
	var far := Vector2(at.x, at.z).distance_to(c)
	var day: float = daylight.call() if daylight.is_valid() else 1.0
	for l in _lanes:
		l.visible = Hoarfell.calm and far < 520.0
	_lane_mat.set_shader_parameter("day", day)
	visible = far < FAR + 200.0
	if far > FAR + 200.0:
		amounts = Vector2.ZERO
		_dust.emitting = false
		_wind.stop()
		_show_walls(false)
		return
	var here := (1.0 - smoothstep(Sandhallow.REACH - 15.0, Sandhallow.REACH + 30.0, far)) * (1.0 - smoothstep(Sandhallow.OVER + 40.0, Sandhallow.OVER + 70.0, at.y))
	var inside := at.y < Sandhallow.STREET + 9.0 and BuildingController.is_solid(sync.building.block_at(Vector3i(at.floor()) + Vector3i(0, 4, 0))) if here > 0.0 else false
	var storm := Sandstorm.amount(world_seed, at, sync.now()) * here * (0.12 if inside else 1.0)
	amounts = Vector2(move_toward(amounts.x, here, delta * 0.5), move_toward(amounts.y, storm, delta * 0.8))
	_blow(at, delta)
	_show_walls(Sandstorm.front(sync.now()) != INF, at, day)
	_pools.visible = day > 0.3 and amounts.y < 0.3 and not Sandhallow.green
	_pool_mat.set_shader_parameter("day", day * (1.0 - amounts.y))
	_shine(far, day, delta)


func _blow(at: Vector3, delta: float) -> void:
	var way := Sandstorm.way(world_seed, Sandstorm.number(sync.now()))
	_dust.emitting = amounts.x > 0.2 and at.y > TerrainGenerator.SEA_LEVEL
	_dust.amount_ratio = lerpf(0.12, 1.0, amounts.y)
	var fast := lerpf(3.0, 19.0, amounts.y)
	_dust_mat.direction = way + Vector3(0, 0.04, 0)
	_dust_mat.initial_velocity_min = fast * 0.7
	_dust_mat.initial_velocity_max = fast * 1.2
	_dust.global_position = at - way * fast * 0.8 + Vector3(0, lerpf(-1.5, 0.5, amounts.y), 0)
	_wind.volume_db = lerpf(_wind.volume_db, lerpf(lerpf(-60.0, -26.0, amounts.x), -7.0, amounts.y), 1.0 - exp(-delta * 2.0))
	_wind.pitch_scale = lerpf(0.9, 1.25, amounts.y)
	if amounts.x > 0.05 and not _wind.playing:
		_wind.play()
	elif amounts.x <= 0.0 and _wind.playing:
		_wind.stop()


func _show_walls(there: bool, at := Vector3.ZERO, day := 1.0) -> void:
	if not there:
		for w in _walls:
			w.visible = false
		return
	var n := Sandstorm.number(sync.now())
	var way := Sandstorm.way(world_seed, n)
	var f := Sandstorm.front(sync.now())
	var c := Sandhallow.center(world_seed)
	var gone := smoothstep(0.0, 60.0, f + Sandstorm.AHEAD + Sandhallow.REACH) * (1.0 - smoothstep(Sandhallow.REACH + 30.0, Sandhallow.REACH + 110.0, f))
	for k in _walls.size():
		var w := _walls[k]
		w.visible = gone > 0.01
		w.global_position = Vector3(c.x, TerrainGenerator.SEA_LEVEL - 2.0, c.y) + way * (f - 7.0 * k)
		w.rotation.y = atan2(way.x, way.z)
		var m := _wall_mats[k]
		m.set_shader_parameter("day", day)
		m.set_shader_parameter("thick", 1.7 * gone)
		m.set_shader_parameter("hazy", clampf(w.global_position.distance_to(at) / 700.0, 0.0, 0.55))


## The lamps under the sand: where sand lies over one, its light comes up through it at night.
func _shine(far: float, day: float, delta: float) -> void:
	var night := clampf(1.0 - day * 1.6, 0.0, 1.0) * (1.0 - amounts.y)
	_glow_mat.albedo_color = Color(1.0, 0.66, 0.28) * (0.65 + 0.13 * sin(Time.get_ticks_msec() * 0.0011)) * night
	_since += delta
	if _since < LOOKS or far > Sandhallow.REACH + 100.0:
		return
	_since = 0.0
	for g in _glows:
		var top: Variant = surface(g.get_meta("lamp"), sync.building.block_at) if night > 0.02 else null
		g.visible = top != null
		if top != null:
			g.position = top


## Where the light of the lamp in `cell` comes out of the sand, or null: there is nothing over it, or too much, or it is gone.
static func surface(cell: Vector3i, block_at: Callable) -> Variant:
	if int(block_at.call(cell)) != TerrainGenerator.SUN_LAMP:
		return null
	var sand := 0
	for y in range(1, DEEPEST + 6):
		var id := int(block_at.call(cell + Vector3i(0, y, 0)))
		if id == TerrainGenerator.SAND:
			sand += 1
		elif sand > 0 and id == TerrainGenerator.AIR:
			return Vector3(cell) + Vector3(0.5, y + 0.06, 0.5)
	return null
