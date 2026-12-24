class_name TreeFallView
extends Node3D
## S7-19: a cut tree tipping over, as every player sees it: the blocks TreeFaller takes away, as one shape that turns about the
## edge of the cut, faster and faster, and comes down with a thud, dust and flying leaves. The logs that then lie there are
## blocks (TreeFaller puts them). Only looks: made on each peer from what the host says fell.

## The blocks, relative to `cut` (the lowest block of the trunk that falls): offset -> id.
var cells: Dictionary = {}
var cut := Vector3i.ZERO
var way := Vector3i(1, 0, 0)
## How far down from the cut the trunk ends up lying.
var down := 0.0
var age := 0.0

var _shape: MeshInstance3D
## How long the fallen shape stays after it is down.
const SETTLE_SECONDS := 0.4


func setup(p_cells: Dictionary, p_cut: Vector3i, p_way: Vector3i, wide: int, p_down: float) -> void:
	cells = p_cells
	cut = p_cut
	way = p_way
	down = p_down
	top_level = true
	# The hinge: the edge of the trunk on the side it falls to.
	var hinge := Vector3(0.5, 0.0, 0.5) + Vector3(way) * 0.5
	if way.x + way.z > 0:
		hinge += Vector3(way) * (wide - 1)
	position = Vector3(cut) + hinge
	_shape = MeshInstance3D.new()
	_shape.mesh = shape_of(cells, hinge)
	_shape.material_override = _material(position)
	add_child(_shape)
	_creak()


func _process(delta: float) -> void:
	if age >= TreeFaller.FALL_SECONDS:
		return
	age += delta
	transform = Transform3D(Basis(axis_of(way), PI / 2.0 * fallen(age)), position)
	_shape.global_position = global_position - Vector3(0, down * fallen(age), 0)
	if age >= TreeFaller.FALL_SECONDS:
		_land()


## How far over it is after `seconds`, 0..1: slowly at first, then faster and faster.
static func fallen(seconds: float) -> float:
	return pow(clampf(seconds / TreeFaller.FALL_SECONDS, 0.0, 1.0), 2.6)


## The axis that turns up towards `p_way`.
static func axis_of(p_way: Vector3i) -> Vector3:
	return Vector3.UP.cross(Vector3(p_way))


func _land() -> void:
	get_tree().create_timer(SETTLE_SECONDS).timeout.connect(_scatter)  # (until the logs are drawn: no moment with nothing there)
	var trunk := 0
	for c: Vector3i in cells:
		if TreeFaller.is_trunk(cells[c]):
			trunk = maxi(trunk, c.y + 1)
	var ground := position - Vector3(0, down, 0)
	for i in mini(trunk, 8):
		BlockEffects.burst(self, ground + Vector3(way) * (i * float(trunk) / mini(trunk, 8) + 0.5) + Vector3(0, 0.2, 0), Color(0.62, 0.54, 0.42), 5, 1.6, 0.1, 0.6)
	var thud := BlockEffects.sound(self, ground + Vector3(way) * trunk * 0.5, BlockSfx.stream("land"), 5.0)
	thud.pitch_scale = clampf(0.95 - trunk * 0.03, 0.55, 0.9)
	thud.max_distance = 60.0
	get_tree().create_timer(2.0).timeout.connect(queue_free)


## The crown bursts into leaves, and only the logs are left.
func _scatter() -> void:
	_shape.hide()
	var leaves := cells.keys().filter(func(c: Vector3i) -> bool: return BlockLibrary.is_leaves(cells[c]))
	for i in mini(leaves.size(), 12):
		var c: Vector3i = leaves[i * leaves.size() / mini(leaves.size(), 12)]
		BlockEffects.burst(self, transform * _from_hinge(c) - Vector3(0, down, 0), BlockLibrary.COLORS[cells[c]], 12, 3.2, 0.11, 0.9)


func _from_hinge(c: Vector3i) -> Vector3:
	return Vector3(c) + Vector3(0.5, 0.5, 0.5) - (position - Vector3(cut))


func _creak() -> void:
	var s := AudioStreamPlayer3D.new()
	s.stream = creak()
	s.max_distance = 45.0
	s.unit_size = 6.0
	s.autoplay = true
	add_child(s)


## The outer faces of `p_cells`, with `hinge` at the origin.
static func shape_of(p_cells: Dictionary, hinge: Vector3) -> ArrayMesh:
	var size := BlockTextures.atlas_size()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var faces := BlockLibrary._faces(AABB(Vector3.ZERO, Vector3.ONE))
	var tiles := {}
	for c: Vector3i in p_cells:
		var id: int = p_cells[c]
		if not tiles.has(id):
			tiles[id] = BlockLibrary.tiles_for(id)
		for f: Array in faces:
			if p_cells.has(c + Vector3i(f[1])):
				continue
			var row: int = tiles[id][int(f[0])]
			var start := verts.size()
			for corner: Vector3 in f[2]:
				verts.append(corner + Vector3(c) - hinge)
				normals.append(f[1])
				colors.append(Color.WHITE)
			var v0 := float(row) / size.y
			var v1 := float(row + 1) / size.y
			uvs.append_array([Vector2(0, v1), Vector2(1.0 / size.x, v1), Vector2(1.0 / size.x, v0), Vector2(0, v0)])
			indices.append_array([start, start + 2, start + 1, start, start + 3, start + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	if not verts.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The blocks' own material, told (loose_at) to go by where each block stood: it keeps its picture and colour as it turns.
static func _material(at: Vector3) -> Material:
	if BlockLibrary.last_materials.is_empty():
		return null
	var from := BlockLibrary.last_materials[0]
	var out: ShaderMaterial = from.duplicate()
	for u: Dictionary in from.shader.get_shader_uniform_list():
		out.set_shader_parameter(u.name, from.get_shader_parameter(u.name))
	out.set_shader_parameter("loose_at", Vector4(at.x, at.y, at.z, 1.0))
	return out


static var _creaking: AudioStreamWAV


## Wood giving way: a groan that breaks into cracks. Made in code: nothing to license.
static func creak() -> AudioStreamWAV:
	if _creaking != null:
		return _creaking
	var rate := 22050
	var n := int(rate * TreeFaller.FALL_SECONDS)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var low := 0.0
	var phase := 0.0
	var crack := 0.0
	for i in n:
		var t := float(i) / n
		phase += lerpf(70.0, 130.0, t) * (1.0 + 0.25 * sin(t * 40.0)) / rate
		if rng.randf() < lerpf(0.0004, 0.003, t):
			crack = 1.0
		crack *= 0.993
		low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.35)
		var groan := (fposmod(phase, 1.0) - 0.5) * 0.22 * sin(PI * minf(t * 1.4, 1.0))
		var s := groan + low * (crack * 0.8 + 0.12 * t * t)
		data.encode_s16(i * 2, int(clampf(s * minf(t * 12.0, 1.0) * minf((1.0 - t) * 12.0, 1.0) * 0.7, -1.0, 1.0) * 32767.0))
	_creaking = AudioStreamWAV.new()
	_creaking.format = AudioStreamWAV.FORMAT_16_BITS
	_creaking.mix_rate = rate
	_creaking.data = data
	return _creaking
