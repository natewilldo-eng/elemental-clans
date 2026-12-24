class_name GrottoEffects
extends Node3D
## S5-11: the light inside a hidden grotto (Grottoes): glow-worms all over its ceiling, like stars, a soft
## blue-green glow over the pool, and drops falling into the water. By day and by night: the sun never
## reaches in. Every peer makes its own from the seed.

const WORMS := 150
const DRAW_DISTANCE := 60.0


static func make(world_seed: int, g: Dictionary) -> GrottoEffects:
	var e := GrottoEffects.new()
	e.name = "Grotto_" + str(g.id)
	var sea := TerrainGenerator.SEA_LEVEL
	var hall: Vector2 = g.hall
	e.position = Vector3(hall.x + 0.5, sea + 1.0, hall.y + 0.5)
	for at: Vector3 in [Vector3(0, 2.6, 0), Vector3((g.dir as Vector2).x, 0.4, (g.dir as Vector2).y) * 5.0]:
		var glow := OmniLight3D.new()
		glow.position = at
		glow.light_color = Color(0.35, 0.85, 0.8)
		glow.omni_range = 11.0 if at.x == 0.0 else 7.0
		glow.light_energy = 1.1
		glow.shadow_enabled = false
		glow.distance_fade_enabled = true
		glow.distance_fade_begin = DRAW_DISTANCE - 15.0
		glow.distance_fade_length = 15.0
		e.add_child(glow)
	e.add_child(_worms(world_seed, g))
	e.add_child(_drops())
	return e


## S8-2: the same over the pool in the great hall of cave `c` (Caves).
static func for_cave(world_seed: int, c: Dictionary) -> GrottoEffects:
	var e := GrottoEffects.new()
	e.name = "Cave_" + str(c.id)
	e.position = c.hall.at
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, float(c.hall.height) * 0.6, 0)
	glow.light_color = Color(0.4, 0.8, 0.85)
	glow.omni_range = 15.0
	glow.light_energy = 0.9
	glow.shadow_enabled = false
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = DRAW_DISTANCE - 15.0
	glow.distance_fade_length = 15.0
	e.add_child(glow)
	var spots: Array[Vector3] = []
	for i in WORMS * 2:
		if spots.size() >= WORMS:
			break
		var r := sqrt(TerrainGenerator.roll(world_seed ^ 0xca7e5, i, 2)) * float(c.hall.radius)
		var p := Vector2.from_angle(TerrainGenerator.roll(world_seed ^ 0xca7e5, i, 1) * TAU) * r + Vector2(c.hall.at.x, c.hall.at.z)
		var column: Dictionary = (c.columns as Dictionary).get(Vector2i(p.floor()), {})
		var y := int(c.hall.at.y) + 2
		if column.get(y) != TerrainGenerator.AIR or sin(p.x * 0.9) + cos(p.y * 1.1) < -0.9:
			continue
		while column.get(y + 1) == TerrainGenerator.AIR:
			y += 1
		spots.append(Vector3(p.x, y + 0.94 - TerrainGenerator.roll(world_seed ^ 0xca7e5, i, 3) * 0.3, p.y) - e.position)
	e.add_child(_lights_at(world_seed, spots))
	var drops := _drops()
	drops.position.y = float(c.hall.height) - 1.0
	e.add_child(drops)
	return e


## Points of light under the ceiling, thicker in some places than others.
static func _worms(world_seed: int, g: Dictionary) -> MultiMeshInstance3D:
	var hall: Vector2 = g.hall
	var spots: Array[Vector3] = []
	for i in WORMS * 2:
		if spots.size() >= WORMS:
			break
		var a := TerrainGenerator.roll(world_seed ^ 0x61077, i, 1) * TAU
		var r := sqrt(TerrainGenerator.roll(world_seed ^ 0x61077, i, 2)) * (Grottoes.HALL - 0.6)
		var p := hall + Vector2.from_angle(a) * r + Vector2(0.5, 0.5)
		var c := Grottoes.cut(world_seed, floori(p.x), floori(p.y))
		if c == Grottoes.NO_CUT or sin(p.x * 0.9) + cos(p.y * 1.1) < -0.9:
			continue
		var drop := 0.06 + TerrainGenerator.roll(world_seed ^ 0x61077, i, 3) * 0.3
		spots.append(Vector3(p.x - hall.x - 0.5, c.y + 1.0 - drop - (TerrainGenerator.SEA_LEVEL + 1.0), p.y - hall.y - 0.5))
	return _lights_at(world_seed, spots)


static func _lights_at(world_seed: int, spots: Array[Vector3]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	quad.size = Vector2(0.17, 0.17)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_color = Color(0.45, 1.0, 0.92)
	mat.albedo_texture = GladeEffects._dot_texture()
	quad.material = mat
	mm.mesh = quad
	mm.instance_count = spots.size()
	for i in spots.size():
		var size := 0.6 + TerrainGenerator.roll(world_seed ^ 0x61077, i, 4) * 0.8
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), spots[i]))
	var out := MultiMeshInstance3D.new()
	out.name = "Worms"
	out.multimesh = mm
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.visibility_range_end = DRAW_DISTANCE
	return out


static func _drops() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 5
	p.lifetime = 1.0
	p.position = Vector3(0, 5.2, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(3.0, 0.1, 3.0)
	p.direction = Vector3.DOWN
	p.spread = 0.0
	p.gravity = Vector3(0, -9.0, 0)
	p.visibility_range_end = 30.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.03, 0.16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_color = Color(0.6, 0.95, 0.95)
	mesh.material = mat
	p.mesh = mesh
	return p
