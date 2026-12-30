class_name StormBody
extends CrystalBody
## S23-3: how the storm's own creatures look (CrystalFight's boltling and squall): a spark that stands on jagged legs of light, and a small
## whirlwind with leaves in it. As with the crystal ones, the eye turns gold before they strike.

const SPARK := Color(0.72, 0.9, 1.0)
const CLOUD := Color(0.78, 0.83, 0.9)

static var _spark: StandardMaterial3D
static var _cloud: StandardMaterial3D
static var _leaf: StandardMaterial3D


static func color_of(of_kind: String) -> Color:
	return SPARK if of_kind == CrystalFight.BOLTLING else CLOUD if of_kind == CrystalFight.SQUALL else CrystalBody.EDGE


static func _make_materials() -> void:
	if _spark != null:
		return
	_spark = StandardMaterial3D.new()
	_spark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark.albedo_color = SPARK
	_cloud = StandardMaterial3D.new()
	_cloud.albedo_color = Color(CLOUD, 0.55)
	_cloud.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cloud.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cloud.emission_enabled = true
	_cloud.emission = CLOUD * 0.18
	_leaf = StandardMaterial3D.new()
	_leaf.albedo_color = Color(0.42, 0.56, 0.24)
	_leaf.cull_mode = BaseMaterial3D.CULL_DISABLED


func build(p_kind: String) -> void:
	super(p_kind)  # (its eye; the shards of a shardling give way to its own shape)
	for s in _shards:
		s.queue_free()
	_shards.clear()
	_rest.clear()
	_make_materials()
	if kind == CrystalFight.BOLTLING:
		_put(CrystalBody.shard(0.5, 0.36, 0.5), _spark, Vector3(0, 0.45, 0), Vector3.ZERO)
		for i in 6:
			var a := TAU * i / 6.0
			_put(CrystalBody.shard(0.55, 0.09, 0.3), _spark, Vector3(cos(a) * 0.12, 0.7, sin(a) * 0.12), Vector3(sin(a), 0, -cos(a)) * (0.7 + 0.5 * (i % 2)))
		for i in 3:  # its legs: out, and down again
			var a := TAU * i / 3.0 + 0.4
			var out := Vector3(cos(a), 0, sin(a))
			_put(CrystalBody.shard(0.42, 0.08, 0.5), _spark, out * 0.12 + Vector3(0, 0.55, 0), Vector3(out.z, 0, -out.x) * 1.25)
			_put(CrystalBody.shard(0.6, 0.07, 0.5), _spark, out * 0.5 + Vector3(0, 0.66, 0), Vector3(out.z, 0, -out.x) * 2.9)
		_eye.position = Vector3(0, 0.75, -0.2)
	else:
		for i in 7:
			var u := i / 6.0
			var ring := TorusMesh.new()
			ring.inner_radius = 0.1 + 0.55 * u * u
			ring.outer_radius = ring.inner_radius + 0.16 + 0.2 * u
			ring.rings = 14
			ring.ring_segments = 6
			_put(ring, _cloud, Vector3(0.1 * sin(i * 2.1), 0.12 + 1.9 * u, 0.1 * cos(i * 2.1)), Vector3(0.12 * sin(i * 1.7), 0, 0.12 * cos(i * 1.3)))
		var leaf := QuadMesh.new()
		leaf.size = Vector2(0.16, 0.1)
		for i in 9:
			var a := TAU * i / 9.0
			_put(leaf, _leaf, Vector3(cos(a) * (0.4 + 0.05 * i), 0.3 + 0.18 * i, sin(a) * (0.4 + 0.05 * i)), Vector3(a, a * 2.0, 0.5))
		_eye.position = Vector3(0, 1.35, -0.5)


func _put(m: Mesh, mat: Material, at: Vector3, turn: Vector3) -> void:
	_add(m, at, turn)
	_shards[-1].material_override = mat
	_shards[-1].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func show_state(s: Dictionary, delta: float, first: bool) -> void:
	super(s, delta, first)
	var act: String = s.act
	if kind == CrystalFight.BOLTLING:  # (it crackles)
		for i in _shards.size():
			_shards[i].position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (0.05 if act == "aim" else 0.018)
		return
	var fast := 14.0 if act == "go" else 2.5 if act in ["rest", "reel"] else 5.0 if act == "aim" else 9.0
	_whirl += delta * fast
	for i in _shards.size():  # each ring its own way round
		var to := Transform3D(Basis(Vector3.UP, _whirl * (1.0 + 0.09 * (i % 5))), Vector3.ZERO) * _rest[i]
		var slow := 0.72 if act in ["rest", "reel"] else 1.0
		to.origin.y *= slow
		to.basis = to.basis.scaled(Vector3.ONE * (1.25 if act == "go" else 1.12 if act in ["rest", "reel"] else 1.0))
		_shards[i].transform = to
		_shards[i].visible = i < 7 or float(i - 7) / 9.0 < float(s.whole)


var _whirl := randf() * 9.0
