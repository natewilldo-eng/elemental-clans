class_name BlockLibrary
extends RefCounted
## Builds the VoxelBlockyLibrary used to mesh the world. A model's index in the library IS its block
## id, so the ids below must match TerrainGenerator's ids and the block_id values in
## data/items.json. Blocks are flat-coloured for now (no texture assets yet).

const PLANKS := 4
const GLASS := 5

## Display colour (sRGB) per block id, in id order. Index 0 (air) has no mesh.
const COLORS := {
	TerrainGenerator.GRASS: Color(0.36, 0.62, 0.28),
	TerrainGenerator.DIRT: Color(0.47, 0.33, 0.21),
	TerrainGenerator.STONE: Color(0.5, 0.5, 0.52),
	PLANKS: Color(0.72, 0.55, 0.33),
	GLASS: Color(0.75, 0.9, 0.95, 0.35),
}
## Blocks drawn see-through. They do not hide the faces of neighbouring blocks.
const TRANSPARENT := [GLASS]


## Every block id the library can draw, air included. Use it as WorldEditLog.allowed_block_ids so
## nobody can place an id the mesher has no model for.
static func block_ids() -> Array:
	var ids := [TerrainGenerator.AIR]
	ids.append_array(COLORS.keys())
	return ids


## Returns a baked library: air at 0, then one cube model per entry in COLORS.
static func build() -> VoxelBlockyLibrary:
	var opaque := StandardMaterial3D.new()
	opaque.vertex_color_use_as_albedo = true
	opaque.vertex_color_is_srgb = true  # COLORS are written as sRGB, like any colour picker
	opaque.roughness = 1.0
	var see_through: StandardMaterial3D = opaque.duplicate()
	see_through.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var library := VoxelBlockyLibrary.new()
	var air := VoxelBlockyModelEmpty.new()
	air.resource_name = "air"
	library.add_model(air)
	for id in COLORS:
		var cube := VoxelBlockyModelCube.new()
		cube.color = COLORS[id]
		if id in TRANSPARENT:
			cube.transparency_index = 1
			cube.set_material_override(0, see_through)
		else:
			cube.set_material_override(0, opaque)
		var index := library.add_model(cube)
		assert(index == id, "BlockLibrary model order must match block ids")
	library.bake()
	return library
