class_name BlockLibrary
extends RefCounted
## Builds the VoxelBlockyLibrary used to mesh the world. A model's index in the library IS its block
## id, so the ids below must match TerrainGenerator's ids and the block_id values in
## data/items.json. Blocks are textured from BlockTextures (generated atlas) through block.gdshader;
## the mesher's ambient occlusion arrives as vertex colour.

const PLANKS := 4
const GLASS := 5
const SAND := 8
const WORKBENCH := 10
const SAPLING := 11
const STONE_BRICKS := 12
const LANTERN := 13
const CAT_BED := 14
## Version 4 saplings (the trees themselves come from TerrainGenerator: BIRCH_LOG .. GLOWCAP).
const BIRCH_SAPLING := 24
const PINE_SAPLING := 25
const ELDER_SAPLING := 26
## A bed for players (S3-11): two blocks long, the foot (BED, the "bed" item places it) and the
## head with its pillow (BED_HEAD), placed and broken together (BuildingController). Lie down in it
## at night (SleepSync).
const BED := 27
const BED_HEAD := 28
## A rose-gold lantern earned only when a parent approves a real-world task (S3-15; RewardSync).
const SUNRISE_LANTERN := 29
## Sapling block -> the tree kind it grows into (SaplingGrower).
const SAPLING_KINDS := {SAPLING: "oak", BIRCH_SAPLING: "birch", PINE_SAPLING: "pine", ELDER_SAPLING: "elder"}

## Average colour (sRGB) per block id, in id order: used for particles and anything that needs one
## colour for a block. Index 0 (air) has no mesh.
const COLORS := {
	TerrainGenerator.GRASS: Color(0.36, 0.62, 0.28),
	TerrainGenerator.DIRT: Color(0.47, 0.33, 0.21),
	TerrainGenerator.STONE: Color(0.5, 0.5, 0.52),
	PLANKS: Color(0.72, 0.55, 0.33),
	GLASS: Color(0.75, 0.9, 0.95, 0.35),
	TerrainGenerator.LOG: Color(0.42, 0.31, 0.19),
	TerrainGenerator.LEAVES: Color(0.24, 0.46, 0.2),
	SAND: Color(0.84, 0.77, 0.56),
	TerrainGenerator.FLOWER: Color(0.9, 0.8, 0.4),
	WORKBENCH: Color(0.6, 0.45, 0.27),
	SAPLING: Color(0.32, 0.55, 0.25),
	STONE_BRICKS: Color(0.54, 0.52, 0.48),
	LANTERN: Color(0.95, 0.75, 0.4),
	CAT_BED: Color(0.7, 0.5, 0.35),
	TerrainGenerator.BIRCH_LOG: Color(0.86, 0.84, 0.78),
	TerrainGenerator.BIRCH_LEAVES: Color(0.45, 0.62, 0.27),
	TerrainGenerator.PINE_LOG: Color(0.42, 0.27, 0.18),
	TerrainGenerator.PINE_NEEDLES: Color(0.16, 0.34, 0.24),
	TerrainGenerator.ELDER_LOG: Color(0.33, 0.31, 0.25),
	TerrainGenerator.ELDER_LEAVES: Color(0.17, 0.38, 0.2),
	TerrainGenerator.MOSS: Color(0.27, 0.45, 0.2),
	TerrainGenerator.FERN: Color(0.3, 0.52, 0.24),
	TerrainGenerator.GLOWCAP: Color(0.75, 0.9, 0.85),
	BIRCH_SAPLING: Color(0.45, 0.62, 0.27),
	PINE_SAPLING: Color(0.18, 0.38, 0.26),
	ELDER_SAPLING: Color(0.2, 0.42, 0.22),
	BED: Color(0.55, 0.62, 0.78),
	BED_HEAD: Color(0.85, 0.83, 0.78),
	SUNRISE_LANTERN: Color(0.98, 0.62, 0.55),
}
## Blocks drawn see-through. They do not hide the faces of neighbouring blocks.
const TRANSPARENT := [GLASS]
## Small plants drawn as two crossed pictures. You walk through them; you can still break them.
const PLANTS := [TerrainGenerator.FLOWER, SAPLING, TerrainGenerator.FERN, TerrainGenerator.GLOWCAP,
	BIRCH_SAPLING, PINE_SAPLING, ELDER_SAPLING]
## Plants that glow softly (drawn with the GLOW material: bright pixels give off light).
const GLOWING := [TerrainGenerator.GLOWCAP]
## Blocks smaller than their cell: id -> the box they fill (also their collision box).
const SMALL := {
	LANTERN: AABB(Vector3(0.28, 0.0, 0.28), Vector3(0.44, 0.62, 0.44)),
	CAT_BED: AABB(Vector3(0.06, 0.0, 0.06), Vector3(0.88, 0.3, 0.88)),
	BED: AABB(Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.5, 1.0)),
	BED_HEAD: AABB(Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.5, 1.0)),
	SUNRISE_LANTERN: AABB(Vector3(0.28, 0.0, 0.28), Vector3(0.44, 0.62, 0.44)),
}
## Blocks a plant can be placed on.
const SOIL := [TerrainGenerator.GRASS, TerrainGenerator.DIRT, TerrainGenerator.MOSS]
const SHADER_PATH := "res://scripts/systems/building/block.gdshader"

## Material kinds for material().
enum Kind { OPAQUE, GLASS, CUTOUT, GLOW }


## Every block id the library can draw, air included. Use it as WorldEditLog.allowed_block_ids so
## nobody can place an id the mesher has no model for.
static func block_ids() -> Array:
	var ids := [TerrainGenerator.AIR]
	ids.append_array(COLORS.keys())
	return ids


## Returns a baked library: air at 0, then one model per entry in COLORS (cubes, or crossed quads for
## PLANTS).
static func build() -> VoxelBlockyLibrary:
	var opaque := material(Kind.OPAQUE)
	var see_through := material(Kind.GLASS)
	var cutout := material(Kind.CUTOUT)
	var glow := material(Kind.GLOW)

	var library := VoxelBlockyLibrary.new()
	var air := VoxelBlockyModelEmpty.new()
	air.resource_name = "air"
	library.add_model(air)
	for id: int in COLORS:
		var model: VoxelBlockyModel
		if id in PLANTS:
			model = plant_model(tiles_for(id)[0], glow if id in GLOWING else cutout)
		elif SMALL.has(id):
			model = small_model(SMALL[id], tiles_for(id), opaque)
		else:
			var cube := VoxelBlockyModelCube.new()
			cube.color = Color.WHITE  # the texture gives the colour; vertex colour only carries occlusion
			cube.atlas_size_in_tiles = BlockTextures.atlas_size()
			var faces := tiles_for(id)
			for side in range(VoxelBlockyModel.SIDE_COUNT):
				cube.set_tile(side, Vector2i(0, faces[side]))
			if id in TRANSPARENT:
				cube.transparency_index = 1
				cube.set_material_override(0, see_through)
			else:
				cube.set_material_override(0, opaque)
			model = cube
		var index := library.add_model(model)
		assert(index == id, "BlockLibrary model order must match block ids")
	library.bake()
	return library


## A plant: two crossed quads showing atlas row `tile`. No physical collision (players walk through),
## but a small box so the block outline can target it and it can be broken.
static func plant_model(tile: int, mat: Material) -> VoxelBlockyModelMesh:
	var m := VoxelBlockyModelMesh.new()
	m.mesh = cross_mesh(tile)
	m.set_material_override(0, mat)
	m.set_mesh_collision_enabled(0, false)
	m.collision_aabbs = [AABB(Vector3(0.2, 0.0, 0.2), Vector3(0.6, 0.7, 0.6))]
	m.culls_neighbors = false
	m.transparency_index = 2
	return m


## A block that fills only `box` of its cell (a lantern, a cat bed), textured per side with `tiles`
## (by VoxelBlockyModel.SIDE_*). It does not hide its neighbours' faces.
static func small_model(box: AABB, tiles: Array[int], mat: Material) -> VoxelBlockyModelMesh:
	var m := VoxelBlockyModelMesh.new()
	m.mesh = box_mesh(box, tiles)
	m.set_material_override(0, mat)
	m.collision_aabbs = [box]
	m.culls_neighbors = false
	return m


## The six faces of `box`, each showing column 0 of its atlas row from `tiles` (by SIDE_*).
static func box_mesh(box: AABB, tiles: Array[int]) -> ArrayMesh:
	var a := box.position
	var b := box.end
	# Each face: side, outward normal, four corners going round (bottom-left first, seen from outside).
	var faces := [
		[VoxelBlockyModel.SIDE_NEGATIVE_X, Vector3.LEFT, [Vector3(a.x, a.y, a.z), Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), Vector3(a.x, b.y, a.z)]],
		[VoxelBlockyModel.SIDE_POSITIVE_X, Vector3.RIGHT, [Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z)]],
		[VoxelBlockyModel.SIDE_NEGATIVE_Z, Vector3.FORWARD, [Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z), Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z)]],
		[VoxelBlockyModel.SIDE_POSITIVE_Z, Vector3.BACK, [Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]],
		[VoxelBlockyModel.SIDE_POSITIVE_Y, Vector3.UP, [Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z)]],
		[VoxelBlockyModel.SIDE_NEGATIVE_Y, Vector3.DOWN, [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z)]],
	]
	var size := BlockTextures.atlas_size()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for f: Array in faces:
		var row: int = tiles[int(f[0])]
		var v0 := float(row) / size.y
		var v1 := float(row + 1) / size.y
		var u1 := 1.0 / size.x
		var start := verts.size()
		verts.append_array(f[2])
		uvs.append_array([Vector2(0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(0, v0)])
		for i in range(4):
			normals.append(f[1])
			colors.append(Color.WHITE)
		# Both windings: the face shows whichever way round the renderer counts as front.
		indices.append_array([start, start + 1, start + 2, start, start + 2, start + 3])
		indices.append_array([start, start + 2, start + 1, start, start + 3, start + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Two quads crossing diagonally through a block cell, textured with column 0 of atlas row `tile`.
static func cross_mesh(tile: int) -> ArrayMesh:
	var size := BlockTextures.atlas_size()
	var u0 := 0.0
	var u1 := 1.0 / size.x
	var v0 := float(tile) / size.y
	var v1 := float(tile + 1) / size.y
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var inset := 0.15
	for diag in [[Vector3(inset, 0, inset), Vector3(1 - inset, 0, 1 - inset)], [Vector3(1 - inset, 0, inset), Vector3(inset, 0, 1 - inset)]]:
		var a: Vector3 = diag[0]
		var b: Vector3 = diag[1]
		var normal := (b - a).cross(Vector3.UP).normalized()
		# Front and back are separate faces, each with its own normal, so both sides are lit the
		# same and the picture shows from either side under back-face culling.
		for face_normal in [normal, -normal]:
			var start := verts.size()
			verts.append_array([a, b, b + Vector3.UP, a + Vector3.UP])
			uvs.append_array([Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0)])
			for i in range(4):
				normals.append(face_normal)
				colors.append(Color.WHITE)
			if face_normal == normal:
				indices.append_array([start, start + 1, start + 2, start, start + 2, start + 3])
			else:
				indices.append_array([start, start + 2, start + 1, start, start + 3, start + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Atlas row (a BlockTextures.Tile) for each side of block `id`, indexed by VoxelBlockyModel.SIDE_*.
static func tiles_for(id: int) -> Array[int]:
	var all := func(t: int) -> Array[int]:
		var out: Array[int] = []
		out.resize(VoxelBlockyModel.SIDE_COUNT)
		out.fill(t)
		return out
	match id:
		TerrainGenerator.GRASS:
			var g: Array[int] = all.call(BlockTextures.Tile.GRASS_SIDE)
			g[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.GRASS_TOP
			g[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.DIRT
			return g
		TerrainGenerator.DIRT:
			return all.call(BlockTextures.Tile.DIRT)
		TerrainGenerator.STONE:
			return all.call(BlockTextures.Tile.STONE)
		PLANKS:
			return all.call(BlockTextures.Tile.PLANKS)
		GLASS:
			return all.call(BlockTextures.Tile.GLASS)
		TerrainGenerator.LOG:
			var l: Array[int] = all.call(BlockTextures.Tile.LOG_SIDE)
			l[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.LOG_TOP
			l[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.LOG_TOP
			return l
		TerrainGenerator.LEAVES:
			return all.call(BlockTextures.Tile.LEAVES)
		SAND:
			return all.call(BlockTextures.Tile.SAND)
		TerrainGenerator.FLOWER:
			return all.call(BlockTextures.Tile.FLOWER)
		WORKBENCH:
			var w: Array[int] = all.call(BlockTextures.Tile.WORKBENCH_SIDE)
			w[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.WORKBENCH_TOP
			w[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			return w
		SAPLING:
			return all.call(BlockTextures.Tile.SAPLING)
		STONE_BRICKS:
			return all.call(BlockTextures.Tile.STONE_BRICKS)
		SUNRISE_LANTERN:
			var s: Array[int] = all.call(BlockTextures.Tile.SUNRISE_LANTERN)
			s[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.BIRCH_TOP  # a pale wooden cap
			s[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.BIRCH_TOP
			return s
		LANTERN:
			var n: Array[int] = all.call(BlockTextures.Tile.LANTERN)
			n[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.LOG_TOP  # a dark wooden cap
			n[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.LOG_TOP
			return n
		CAT_BED:
			var c: Array[int] = all.call(BlockTextures.Tile.CAT_BED_SIDE)
			c[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.CAT_BED_TOP
			return c
		BED:
			var b: Array[int] = all.call(BlockTextures.Tile.BED_SIDE)
			b[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.BED_TOP
			b[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			return b
		BED_HEAD:
			var h: Array[int] = all.call(BlockTextures.Tile.BED_SIDE)
			h[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.BED_HEAD_TOP
			h[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			return h
		TerrainGenerator.BIRCH_LOG:
			return _log_tiles(all.call(BlockTextures.Tile.BIRCH_SIDE), BlockTextures.Tile.BIRCH_TOP)
		TerrainGenerator.PINE_LOG:
			return _log_tiles(all.call(BlockTextures.Tile.PINE_SIDE), BlockTextures.Tile.LOG_TOP)
		TerrainGenerator.ELDER_LOG:
			return _log_tiles(all.call(BlockTextures.Tile.ELDER_SIDE), BlockTextures.Tile.ELDER_TOP)
		TerrainGenerator.BIRCH_LEAVES:
			return all.call(BlockTextures.Tile.BIRCH_LEAVES)
		TerrainGenerator.PINE_NEEDLES:
			return all.call(BlockTextures.Tile.PINE_NEEDLES)
		TerrainGenerator.ELDER_LEAVES:
			return all.call(BlockTextures.Tile.ELDER_LEAVES)
		TerrainGenerator.MOSS:
			var m: Array[int] = all.call(BlockTextures.Tile.MOSS_SIDE)
			m[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.MOSS_TOP
			m[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.DIRT
			return m
		TerrainGenerator.FERN:
			return all.call(BlockTextures.Tile.FERN)
		TerrainGenerator.GLOWCAP:
			return all.call(BlockTextures.Tile.GLOWCAP)
		BIRCH_SAPLING:
			return all.call(BlockTextures.Tile.BIRCH_SAPLING)
		PINE_SAPLING:
			return all.call(BlockTextures.Tile.PINE_SAPLING)
		ELDER_SAPLING:
			return all.call(BlockTextures.Tile.ELDER_SAPLING)
	return all.call(BlockTextures.Tile.STONE)


## `sides` with `top` on the top and bottom faces (a log: bark around, rings at the ends).
static func _log_tiles(sides: Array[int], top: int) -> Array[int]:
	sides[VoxelBlockyModel.SIDE_POSITIVE_Y] = top
	sides[VoxelBlockyModel.SIDE_NEGATIVE_Y] = top
	return sides


## The block material: the shared atlas through block.gdshader, compiled for `kind` (a Kind):
## OPAQUE for solid blocks, GLASS (see-through, defines SEE_THROUGH), CUTOUT for plants (defines
## CUTOUT, drawn from both sides).
static func material(kind: int) -> ShaderMaterial:
	var code := (load(SHADER_PATH) as Shader).code
	match kind:
		Kind.GLASS:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define SEE_THROUGH")
		Kind.CUTOUT:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define CUTOUT")
		Kind.GLOW:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define CUTOUT\n#define GLOW")
	var shader := Shader.new()
	shader.code = code
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("atlas", BlockTextures.atlas())
	mat.set_shader_parameter("variants", BlockTextures.VARIANTS)
	return mat
