class_name FestiveShapes
extends RefCounted
## S6-10: how the Christmas blocks look: boxes in plain colours, some of them glowing (the block atlas is not used).
## A tree is taller than its cell and drawn whole. BlockLibrary builds their models; ItemIcons draws the same boxes.

const TREE := 173           # 173-180: + the bits of Christmas.TRIMMINGS
const WREATH := 181         # 181-184: on a wall, by the way it hangs (BlockLibrary.DIRS), as the next three
const GARLAND := 185        # 185-188
const STRING_LIGHTS := 189  # 189-192
const STOCKING := 193       # 193-196
const CANDLE := 197
const SNOWMAN := 198
const PRESENT_RED := 199
const PRESENT_GREEN := 200
const PRESENT_BLUE := 201
const STAR := 202           # stands on anything solid; on a tree it is a trimming
const LAST := 202
## S18-2: the same snowman in other hats: 239-246, in the order of HATS. A snowman stands all year, wherever there is snow to roll one.
const DRESSED := 239
## Which hat each wears. "": anybody's; else one that is won (Accessories): only who has it can put it on a snowman.
static var HATS: Array[String] = ["", "", "", "", "bunny_hat", "antlers", "hollow_crown", "snuffer_hat"]

const GREEN := Color(0.13, 0.36, 0.2)
const LEAF := Color(0.2, 0.46, 0.25)
const RED := Color(0.78, 0.14, 0.15)
const GOLD := Color(0.95, 0.75, 0.27)
const BLUE := Color(0.2, 0.42, 0.78)
const WHITE := Color(0.95, 0.96, 0.99)
const BARK := Color(0.38, 0.25, 0.15)
const COAL := Color(0.12, 0.12, 0.14)
const CARROT := Color(0.93, 0.5, 0.16)
const WARM := Color(1.0, 0.76, 0.3)
const PINK := Color(1.0, 0.25, 0.22)
const MINT := Color(0.2, 0.85, 0.35)
const SKY := Color(0.25, 0.5, 1.0)
# (Not const: read by index.)
static var PALETTE: Array[Color] = [GREEN, LEAF, RED, GOLD, BLUE, WHITE, BARK, COAL, CARROT, WARM, PINK, MINT, SKY]
static var _materials: Array[StandardMaterial3D] = []


static func has(id: int) -> bool:
	return (id >= TREE and id <= LAST) or all_year(id)


## S18-3: the flags of a sled run (SledRuns), which stand all year too.
const RUN_START := 247
const RUN_FINISH := 248


static func is_flag(id: int) -> bool:
	return id == RUN_START or id == RUN_FINISH


## Built as these are, but not for Christmas only.
static func all_year(id: int) -> bool:
	return is_snowman(id) or is_flag(id)


static func is_snowman(id: int) -> bool:
	return id == SNOWMAN or (id >= DRESSED and id < DRESSED + 8)


## The snowman `id` in its next hat, for somebody who has won `won`; the last one gives way to the first, the tall black one.
static func next_hat(id: int, won: Array) -> int:
	var i := 0 if id == SNOWMAN else id - DRESSED + 1
	while i < HATS.size():
		if HATS[i] == "" or HATS[i] in won:
			return DRESSED + i
		i += 1
	return SNOWMAN


static func is_tree(id: int) -> bool:
	return id >= TREE and id < WREATH


static func is_present(id: int) -> bool:
	return id >= PRESENT_RED and id <= PRESENT_BLUE


## True for what hangs on a wall.
static func hangs(id: int) -> bool:
	return id >= WREATH and id < CANDLE


## What block `id` takes up of its own cell: what you aim at and bump into.
static func box(id: int) -> AABB:
	if is_tree(id):
		return AABB(Vector3(0.15, 0, 0.15), Vector3(0.7, 1, 0.7))
	if hangs(id):
		return BlockLibrary.edge_box(BlockLibrary.DIRS[(id - WREATH) % 4], 0.14)
	if is_flag(id):
		return AABB(Vector3(0.4, 0, 0.4), Vector3(0.2, 1, 0.2))
	if id == CANDLE:
		return AABB(Vector3(0.34, 0, 0.34), Vector3(0.32, 0.62, 0.32))
	if is_snowman(id):
		return AABB(Vector3(0.16, 0, 0.16), Vector3(0.68, 1, 0.68))
	if id == STAR:
		return AABB(Vector3(0.25, 0, 0.25), Vector3(0.5, 0.7, 0.5))
	return AABB(Vector3(0.14, 0, 0.14), Vector3(0.72, 0.62, 0.72))


## The parts of block `id`: [[AABB, Color, glows], ...].
static func parts(id: int) -> Array:
	if is_tree(id):
		return _tree(id - TREE)
	if is_flag(id):
		return _flag(id == RUN_FINISH)
	if is_snowman(id) and id != SNOWMAN:
		return _snowman(id - DRESSED)
	if hangs(id):
		var way := (id - WREATH) % 4
		var flat: Array = [_wreath, _garland, _lights, _stocking][(id - WREATH) / 4].call()
		return flat.map(func(p: Array) -> Array: return [_turned(p[0], way), p[1], p[2]])
	match id:
		CANDLE:
			return [[_mid(0.5, 0.0, 0.5, 0.32, 0.06, 0.32), GOLD, false], [_mid(0.5, 0.06, 0.5, 0.14, 0.4, 0.14), RED, false],
				[_mid(0.5, 0.46, 0.5, 0.03, 0.04, 0.03), COAL, false], [_mid(0.5, 0.49, 0.5, 0.07, 0.13, 0.07), WARM, true]]
		SNOWMAN:
			return _snowman()
		STAR:
			return [[_mid(0.5, 0.0, 0.5, 0.05, 0.12, 0.05), BARK, false], [_mid(0.5, 0.1, 0.5, 0.1, 0.6, 0.1), GOLD, true],
				[_mid(0.5, 0.35, 0.5, 0.6, 0.1, 0.1), GOLD, true], [_mid(0.5, 0.35, 0.5, 0.1, 0.1, 0.6), GOLD, true],
				[_mid(0.5, 0.27, 0.5, 0.26, 0.26, 0.26), GOLD, true]]
	return _present([RED, LEAF, BLUE][id - PRESENT_RED], WHITE if id == PRESENT_GREEN else GOLD)


## A box standing on `y`, its middle at `x`, `z`.
static func _mid(x: float, y: float, z: float, w: float, h: float, d: float) -> AABB:
	return AABB(Vector3(x - w * 0.5, y, z - d * 0.5), Vector3(w, h, d))


static func _tree(bits: int) -> Array:
	var out: Array = [[_mid(0.5, 0.0, 0.5, 0.22, 0.35, 0.22), BARK, false]]
	var y := 0.3
	for i in 6:  # skirts of branches, each smaller than the one below
		var w := 1.4 - i * 0.22
		out.append([_mid(0.5, y, 0.5, w, 0.2, w), GREEN if i % 2 == 0 else LEAF, false])
		out.append([_mid(0.5, y + 0.2, 0.5, w * 0.72, 0.12, w * 0.72), LEAF if i % 2 == 0 else GREEN, false])
		if bits & 1:
			var glow: Array[Color] = [WARM, PINK, MINT, SKY]
			for k in 8:
				var a := TAU * (k + i * 0.5) / 8.0
				out.append([_on_edge(a, w, y + 0.14, 0.055), glow[(k + i) % 4], true])
		if bits & 2:
			var balls: Array[Color] = [RED, GOLD, BLUE]
			for k in 4:
				var a := TAU * (k + 0.25 + i * 0.37) / 4.0
				out.append([_on_edge(a, w, y - 0.07, 0.12), balls[(k + i) % 3], false])
		y += 0.32
	if bits & 4:
		out.append([_mid(0.5, y, 0.5, 0.09, 0.34, 0.09), GOLD, true])
		out.append([_mid(0.5, y + 0.13, 0.5, 0.34, 0.09, 0.09), GOLD, true])
		out.append([_mid(0.5, y + 0.13, 0.5, 0.09, 0.09, 0.34), GOLD, true])
		out.append([_mid(0.5, y + 0.075, 0.5, 0.2, 0.2, 0.2), GOLD, true])
	return out


## A small cube on the edge of a square of width `w`, in the direction `a` from its middle.
static func _on_edge(a: float, w: float, y: float, size: float) -> AABB:
	var d := Vector2(cos(a), sin(a))
	d *= w * 0.5 / maxf(absf(d.x), absf(d.y))
	return _mid(0.5 + d.x, y, 0.5 + d.y, size, size, size)


## What hangs is made on the wall towards -z (its back at z = 0) and turned.
static func _wreath() -> Array:
	var out: Array = []
	for k in 12:
		var a := TAU * k / 12.0
		var s := 0.2
		out.append([AABB(Vector3(0.5 + cos(a) * 0.31 - s * 0.5, 0.5 + sin(a) * 0.31 - s * 0.5, 0.0), Vector3(s, s, 0.09 + 0.02 * (k % 2))), GREEN if k % 2 == 0 else LEAF, false])
		if k % 3 == 0:
			out.append([AABB(Vector3(0.5 + cos(a + 0.2) * 0.31 - 0.035, 0.5 + sin(a + 0.2) * 0.31 - 0.035, 0.1), Vector3(0.07, 0.07, 0.04)), RED, false])
	out.append([AABB(Vector3(0.36, 0.1, 0.08), Vector3(0.12, 0.14, 0.06)), RED, false])
	out.append([AABB(Vector3(0.52, 0.1, 0.08), Vector3(0.12, 0.14, 0.06)), RED, false])
	out.append([AABB(Vector3(0.46, 0.13, 0.08), Vector3(0.08, 0.08, 0.07)), GOLD, false])
	return out


## How far a string hangs down at `x` across the cell (its ends meet the next one's).
static func _sag(x: float) -> float:
	return 0.2 * (1.0 - pow(2.0 * x - 1.0, 2.0))


static func _garland() -> Array:
	var out: Array = []
	for k in 8:
		var x := k / 8.0
		out.append([AABB(Vector3(x, 0.78 - _sag(x + 0.0625), 0.0), Vector3(0.125, 0.16, 0.1 + 0.02 * (k % 2))), GREEN if k % 2 == 0 else LEAF, false])
		if k % 2 == 1:
			out.append([AABB(Vector3(x + 0.02, 0.8 - _sag(x + 0.0625), 0.1), Vector3(0.07, 0.07, 0.04)), RED if k % 4 == 1 else GOLD, false])
	return out


static func _lights() -> Array:
	var out: Array = []
	var glow: Array[Color] = [WARM, PINK, MINT, SKY]
	for k in 8:
		var x := k / 8.0
		out.append([AABB(Vector3(x, 0.88 - _sag(x + 0.0625), 0.0), Vector3(0.125, 0.03, 0.03)), GREEN, false])
		if k % 2 == 0:
			out.append([AABB(Vector3(x + 0.03, 0.78 - _sag(x + 0.0625), 0.0), Vector3(0.07, 0.1, 0.07)), glow[k / 2], true])
	return out


static func _stocking() -> Array:
	return [[AABB(Vector3(0.36, 0.3, 0.0), Vector3(0.24, 0.45, 0.12)), RED, false], [AABB(Vector3(0.36, 0.14, 0.0), Vector3(0.4, 0.2, 0.12)), RED, false],
		[AABB(Vector3(0.32, 0.72, 0.0), Vector3(0.32, 0.14, 0.14)), WHITE, false], [AABB(Vector3(0.68, 0.14, 0.0), Vector3(0.1, 0.2, 0.125)), WHITE, false]]


## A pole with a big flag: green for the start, black and white squares for the finish. It is seen from every side.
static func _flag(finish: bool) -> Array:
	var out: Array = [[_mid(0.5, 0.0, 0.5, 0.07, 2.1, 0.07), BARK, false], [_mid(0.5, 2.1, 0.5, 0.12, 0.1, 0.12), GOLD, false], [_mid(0.5, 0.0, 0.5, 0.3, 0.08, 0.3), BARK, false]]
	for across: bool in [false, true]:
		for ix in 5:
			for iy in 4:
				var c := (COAL if (ix + iy) % 2 == 0 else WHITE) if finish else (MINT if ix != 2 else WHITE)
				var at := 0.6 + ix * 0.16
				out.append([_mid(at if not across else 0.5, 1.4 + iy * 0.16, 0.5 if not across else at, 0.16 if not across else 0.03, 0.16, 0.03 if not across else 0.16), c, false])
	return out


## `hat`: -1 the tall black one, else an index into HATS.
static func _snowman(hat := -1) -> Array:
	return _hat(hat) + [[_mid(0.5, 0.0, 0.5, 0.68, 0.46, 0.68), WHITE, false], [_mid(0.5, 0.46, 0.5, 0.52, 0.36, 0.52), WHITE, false],
		[_mid(0.5, 0.82, 0.5, 0.56, 0.09, 0.56), RED, false], [_mid(0.64, 0.6, 0.79, 0.12, 0.24, 0.05), RED, false],
		[_mid(0.5, 0.88, 0.5, 0.38, 0.34, 0.38), WHITE, false], [_mid(0.42, 1.07, 0.7, 0.05, 0.05, 0.03), COAL, false],
		[_mid(0.58, 1.07, 0.7, 0.05, 0.05, 0.03), COAL, false], [_mid(0.5, 1.0, 0.76, 0.05, 0.05, 0.16), CARROT, false],
		[_mid(0.5, 0.7, 0.77, 0.05, 0.05, 0.03), COAL, false], [_mid(0.5, 0.56, 0.77, 0.05, 0.05, 0.03), COAL, false],
		[_mid(0.12, 0.64, 0.5, 0.26, 0.04, 0.04), BARK, false], [_mid(0.88, 0.64, 0.5, 0.26, 0.04, 0.04), BARK, false]]


static func _hat(hat: int) -> Array:
	match hat:
		0:  # a woollen cap
			return [[_mid(0.5, 1.17, 0.5, 0.42, 0.09, 0.42), WHITE, false], [_mid(0.5, 1.26, 0.5, 0.37, 0.12, 0.37), RED, false], [_mid(0.5, 1.38, 0.5, 0.26, 0.07, 0.26), RED, false],
				[_mid(0.5, 1.45, 0.5, 0.13, 0.12, 0.13), WHITE, false]]
		1:  # a straw hat
			return [[_mid(0.5, 1.19, 0.5, 0.64, 0.05, 0.64), GOLD, false], [_mid(0.5, 1.24, 0.5, 0.35, 0.05, 0.35), RED, false], [_mid(0.5, 1.29, 0.5, 0.33, 0.1, 0.33), GOLD, false]]
		2:  # a captain's cap
			return [[_mid(0.5, 1.18, 0.5, 0.4, 0.08, 0.4), COAL, false], [_mid(0.5, 1.26, 0.5, 0.46, 0.1, 0.46), BLUE, false], [_mid(0.5, 1.18, 0.74, 0.32, 0.04, 0.12), COAL, false],
				[_mid(0.5, 1.2, 0.72, 0.09, 0.13, 0.05), GOLD, false]]
		3:  # a crown of flowers
			var out: Array = [[_mid(0.5, 1.16, 0.5, 0.42, 0.08, 0.42), LEAF, false], [_mid(0.5, 1.2, 0.5, 0.34, 0.05, 0.34), WHITE, false]]
			var petals: Array[Color] = [PINK, GOLD, SKY]
			for k in 9:
				out.append([_on_edge(TAU * k / 9.0, 0.42, 1.17, 0.11), petals[k % 3], false])
			return out
		4:  # bunny ears
			var ears: Array = [[_mid(0.5, 1.19, 0.5, 0.4, 0.06, 0.4), WHITE, false]]
			for x: float in [0.4, 0.6]:
				ears.append([_mid(x, 1.25, 0.5, 0.11, 0.36, 0.08), WHITE, false])
				ears.append([_mid(x, 1.29, 0.545, 0.05, 0.26, 0.02), PINK, false])
			return ears
		5:  # antlers
			var horns: Array = [[_mid(0.5, 1.2, 0.5, 0.4, 0.05, 0.12), RED, false]]
			for s: float in [-1.0, 1.0]:
				horns.append([_mid(0.5 + s * 0.14, 1.25, 0.5, 0.05, 0.28, 0.05), BARK, false])
				horns.append([_mid(0.5 + s * 0.22, 1.35, 0.5, 0.16, 0.05, 0.05), BARK, false])
				horns.append([_mid(0.5 + s * 0.28, 1.35, 0.5, 0.05, 0.16, 0.05), BARK, false])
			return horns
		6:  # a golden crown
			var crown: Array = [[_mid(0.5, 1.18, 0.5, 0.4, 0.11, 0.4), GOLD, false]]
			for k in 8:
				crown.append([_on_edge(TAU * k / 8.0, 0.36, 1.29 if k % 2 == 0 else 1.27, 0.08 if k % 2 == 0 else 0.05), GOLD if k % 2 == 0 else RED, false])
			return crown
		7:  # the Snuffer's
			return [[_mid(0.5, 1.19, 0.5, 0.66, 0.04, 0.66), COAL, false], [_mid(0.5, 1.23, 0.5, 0.36, 0.06, 0.36), CARROT, false], [_mid(0.5, 1.29, 0.5, 0.33, 0.12, 0.33), COAL, false],
				[_mid(0.5, 1.41, 0.47, 0.22, 0.12, 0.22), COAL, false], [_mid(0.5, 1.53, 0.42, 0.12, 0.09, 0.12), COAL, false]]
	return [[_mid(0.5, 1.2, 0.5, 0.48, 0.05, 0.48), COAL, false], [_mid(0.5, 1.25, 0.5, 0.3, 0.2, 0.3), COAL, false]]


static func _present(paper: Color, ribbon: Color) -> Array:
	return [[_mid(0.5, 0.0, 0.5, 0.66, 0.42, 0.66), paper, false], [_mid(0.5, 0.38, 0.5, 0.72, 0.1, 0.72), paper.lightened(0.0), false],
		[_mid(0.5, 0.0, 0.5, 0.12, 0.49, 0.73), ribbon, false], [_mid(0.5, 0.0, 0.5, 0.73, 0.49, 0.12), ribbon, false],
		[_mid(0.41, 0.48, 0.5, 0.15, 0.12, 0.1), ribbon, false], [_mid(0.59, 0.48, 0.5, 0.15, 0.12, 0.1), ribbon, false]]


## `b`, made on the wall towards -z, on the wall towards DIRS[way] instead.
static func _turned(b: AABB, way: int) -> AABB:
	var p := b.position
	var s := b.size
	match way:
		3:
			return b
		2:
			return AABB(Vector3(1.0 - p.x - s.x, p.y, 1.0 - p.z - s.z), s)
		0:
			return AABB(Vector3(1.0 - p.z - s.z, p.y, p.x), Vector3(s.z, s.y, s.x))
	return AABB(Vector3(p.z, p.y, 1.0 - p.x - s.x), Vector3(s.z, s.y, s.x))


## The model of block `id` for the block library.
static func model(id: int) -> VoxelBlockyModelMesh:
	var m := VoxelBlockyModelMesh.new()
	m.mesh = mesh(id)
	for i in m.mesh.get_surface_count():
		m.set_material_override(i, _material(i == 1))
		if hangs(id) or i == 1 or is_flag(id):
			m.set_mesh_collision_enabled(i, false)  # (nobody trips over a wreath)
	m.collision_aabbs = [box(id)]
	m.culls_neighbors = false
	return m


## Its boxes: the plain ones, and as a second surface those that glow.
static func mesh(id: int) -> ArrayMesh:
	var out := ArrayMesh.new()
	for glows: bool in [false, true]:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for p: Array in parts(id):
			if p[2] != glows:
				continue
			var uv := Vector2((maxi(PALETTE.find(p[1]), 0) + 0.5) / PALETTE.size(), 0.5)
			for f: Array in BlockLibrary._faces(p[0]):
				var start := verts.size()
				for corner: Vector3 in f[2]:
					verts.append(corner)
					normals.append(f[1])
					uvs.append(uv)
					colors.append(Color.WHITE)
				indices.append_array([start, start + 2, start + 1, start, start + 3, start + 2])
		if verts.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


static func _material(glows: bool) -> StandardMaterial3D:
	if _materials.is_empty():
		var img := Image.create(PALETTE.size(), 1, false, Image.FORMAT_RGB8)
		for i in PALETTE.size():
			img.set_pixel(i, 0, PALETTE[i])
		var tex := ImageTexture.create_from_image(img)
		for g: bool in [false, true]:
			var mat := StandardMaterial3D.new()
			mat.albedo_texture = tex
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mat.roughness = 0.85
			mat.vertex_color_use_as_albedo = true  # (the soft dark corners)
			if g:
				mat.emission_enabled = true
				mat.emission_texture = tex
				mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				mat.emission = Color.WHITE
				mat.emission_energy_multiplier = 0.8
			_materials.append(mat)
	return _materials[1 if glows else 0]
