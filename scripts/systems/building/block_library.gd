class_name BlockLibrary
extends RefCounted
## Builds the VoxelBlockyLibrary used to mesh the world. A model's index in the library IS its block
## id, so the ids below must match TerrainGenerator's ids and the block_id values in
## data/items.json. Blocks are textured from BlockTextures (generated atlas) through block.gdshader;
## the mesher's ambient occlusion arrives as vertex colour.

const PLANKS := 4
const GLASS := 5

## Average colour (sRGB) per block id, in id order: used for particles and anything that needs one
## colour for a block. Index 0 (air) has no mesh.
const COLORS := {
	TerrainGenerator.GRASS: Color(0.36, 0.62, 0.28),
	TerrainGenerator.DIRT: Color(0.47, 0.33, 0.21),
	TerrainGenerator.STONE: Color(0.5, 0.5, 0.52),
	PLANKS: Color(0.72, 0.55, 0.33),
	GLASS: Color(0.75, 0.9, 0.95, 0.35),
}
## Blocks drawn see-through. They do not hide the faces of neighbouring blocks.
const TRANSPARENT := [GLASS]
const SHADER_PATH := "res://scripts/systems/building/block.gdshader"


## Every block id the library can draw, air included. Use it as WorldEditLog.allowed_block_ids so
## nobody can place an id the mesher has no model for.
static func block_ids() -> Array:
	var ids := [TerrainGenerator.AIR]
	ids.append_array(COLORS.keys())
	return ids


## Returns a baked library: air at 0, then one cube model per entry in COLORS.
static func build() -> VoxelBlockyLibrary:
	var opaque := material(false)
	var see_through := material(true)

	var library := VoxelBlockyLibrary.new()
	var air := VoxelBlockyModelEmpty.new()
	air.resource_name = "air"
	library.add_model(air)
	for id in COLORS:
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
		var index := library.add_model(cube)
		assert(index == id, "BlockLibrary model order must match block ids")
	library.bake()
	return library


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
	return all.call(BlockTextures.Tile.STONE)


## The block material: the shared atlas through block.gdshader. `see_through` compiles the glass copy.
static func material(see_through: bool) -> ShaderMaterial:
	var code := (load(SHADER_PATH) as Shader).code
	if see_through:
		code = code.replace("shader_type spatial;", "shader_type spatial;\n#define SEE_THROUGH")
	var shader := Shader.new()
	shader.code = code
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("atlas", BlockTextures.atlas())
	mat.set_shader_parameter("variants", BlockTextures.VARIANTS)
	return mat
