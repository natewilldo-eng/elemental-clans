class_name DeepLife
extends Node3D
## S28-2: what lives in peace in Underhaven, and how its crystals sound. Lanternfloats: bells of light as big as a cow, that drift through the great halls and
## draw themselves together with every stroke. Where they are comes from the seed (never sent); they keep high enough to be walked under. And the crystal
## of the crystal halls, which rings when the player here walks by. Only looks: every peer its own.

const CELL := 46.0
const AROUND := 2
const MOST := 48
const RINGS := 3.2
const STRIDE := 1.5

var world_seed := 0
var me: Callable
var building: BuildingController
var _many: MultiMeshInstance3D
var _homes: Dictionary = {}  # Vector2i -> {at, size, turn, color} or {}
var _t := 0.0
var _from := Vector3.INF


func setup(p_seed: int, p_building: BuildingController) -> void:
	world_seed = p_seed
	building = p_building
	_many = MultiMeshInstance3D.new()
	_many.multimesh = MultiMesh.new()
	_many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_many.multimesh.use_colors = true
	_many.multimesh.mesh = _bell()
	_many.multimesh.instance_count = MOST
	_many.multimesh.visible_instance_count = 0
	_many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_many.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	_many.visible = false
	add_child(_many)
	set_process(Underhaven.exists())


static func _bell() -> ArrayMesh:
	var rim := Color(0.95, 1.0, 1.0)
	var shapes: Array = [SoftShape.shape(Vector3(1.5, 1.05, 1.5), Vector3(0, 0.2, 0), Color(0.5, 0.72, 0.85), Vector3.ZERO, SoftShape.BALL), SoftShape.shape(Vector3(1.62, 0.26, 1.62), Vector3(0, -0.12, 0), rim, Vector3.ZERO, SoftShape.DISC),
		SoftShape.shape(Vector3(0.6, 0.5, 0.6), Vector3(0, 0.35, 0), rim, Vector3.ZERO, SoftShape.BALL)]
	for i in 7:
		var a := TAU * i / 7.0
		var long := 1.3 + 0.5 * (i % 3)
		shapes.append(SoftShape.shape(Vector3(0.07, long, 0.07), Vector3(cos(a) * 0.5, -0.2 - long * 0.5, sin(a) * 0.5), Color(0.62, 0.82, 0.95), Vector3.ZERO, SoftShape.BALL, 1.0, 0.3))
	var mesh := SoftShape.mesh(shapes)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh


## The lanternfloat of cell `c`: {at: where it drifts round, size, turn, color}, or {} if there is none.
static func home(p_seed: int, c: Vector2i) -> Dictionary:
	var salt := p_seed ^ 0xf10a
	if TerrainGenerator.roll(salt, c.x, c.y) > 0.62:
		return {}
	var x := (c.x + 0.2 + 0.6 * TerrainGenerator.roll(salt ^ 1, c.x, c.y)) * CELL
	var z := (c.y + 0.2 + 0.6 * TerrainGenerator.roll(salt ^ 2, c.x, c.y)) * CELL
	var h := Underhaven.hollow(p_seed, floori(x), floori(z))
	var low := maxi(h.x, Underhaven.LAKE) + 9
	if h.y - 6 < low:
		return {}
	var tints: Array[Color] = [Color(0.45, 0.8, 1.0), Color(0.75, 0.55, 1.0), Color(0.5, 1.0, 0.8)]
	return {"at": Vector3(x, lerpf(low, h.y - 6, TerrainGenerator.roll(salt ^ 3, c.x, c.y) * 0.7), z), "size": 0.8 + 0.9 * TerrainGenerator.roll(salt ^ 4, c.x, c.y),
		"turn": TAU * TerrainGenerator.roll(salt ^ 5, c.x, c.y), "color": tints[int(TerrainGenerator.roll(salt ^ 6, c.x, c.y) * 2.99)]}


func _process(delta: float) -> void:
	var p: Node3D = me.call() if me.is_valid() else null
	_many.visible = p != null and p.global_position.y < Underhaven.FROM - 8.0
	if not _many.visible:
		_from = Vector3.INF
		return
	_t += delta
	var at := p.global_position
	_ring(at)
	var c := Vector2i((Vector2(at.x, at.z) / CELL).floor())
	var n := 0
	var asked := false
	for dx in range(-AROUND, AROUND + 1):
		for dz in range(-AROUND, AROUND + 1):
			var q := c + Vector2i(dx, dz)
			if not _homes.has(q):
				if asked:
					continue  # (one a frame)
				asked = true
				if _homes.size() > 400:
					_homes.clear()
				_homes[q] = home(world_seed, q)
			var one: Dictionary = _homes[q]
			if one.is_empty() or n >= MOST:
				continue
			var turn := float(one.turn)
			var beat := 0.5 + 0.5 * sin(_t * 1.5 + turn * 3.0)
			var where: Vector3 = one.at + Vector3(2.4 * sin(_t * 0.07 + turn), 0.9 * sin(_t * 0.21 + turn) + 0.25 * beat, 2.4 * cos(_t * 0.09 + turn))
			var size := float(one.size)
			_many.multimesh.set_instance_transform(n, Transform3D(Basis.from_euler(Vector3(0.12 * sin(_t * 0.4 + turn), turn + _t * 0.06, 0.12 * cos(_t * 0.5 + turn))).scaled(Vector3(size * (1.08 - 0.16 * beat), size * (0.92 + 0.16 * beat), size * (1.08 - 0.16 * beat))), where))
			var far := 1.0 - smoothstep(60.0, CELL * AROUND, Vector2(where.x - at.x, where.z - at.z).length())
			_many.multimesh.set_instance_color(n, (one.color as Color) * (0.42 + 0.3 * beat) * far)
			n += 1
	_many.multimesh.visible_instance_count = n


## With every step beside crystal one of them sounds: which note is its own.
func _ring(at: Vector3) -> void:
	if _from == Vector3.INF:
		_from = at
	if _from.distance_to(at) < STRIDE:
		return
	_from = at
	var cell: Variant = crystal_near(at)
	if cell != null:
		var c: Vector3i = cell
		var sound := BlockEffects.sound(self, Vector3(c) + Vector3.ONE * 0.5, WindChimes.tone(posmod(c.x * 3 + c.z * 5 + c.y, WindChimes.NOTES.size())), -15.0)
		if sound != null:
			sound.pitch_scale = 0.5 if building.block_at(c) == TerrainGenerator.ROSE_CRYSTAL else 1.0


## The crystal nearest to somebody at `at`, near enough to ring, or null.
func crystal_near(at: Vector3) -> Variant:
	var best: Variant = null
	var least := RINGS
	var mid := Vector3i(at.floor())
	for dy in range(0, 3):
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				var c := mid + Vector3i(dx, dy, dz)
				var d := (Vector3(c) + Vector3.ONE * 0.5).distance_to(at + Vector3(0, 1, 0))
				if d < least and building.block_at(c) in [TerrainGenerator.RING_CRYSTAL, TerrainGenerator.ROSE_CRYSTAL]:
					least = d
					best = c
	return best
