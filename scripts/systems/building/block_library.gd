class_name BlockLibrary
extends RefCounted
## Builds the VoxelBlockyLibrary used to mesh the world. A model's index in the library IS its block
## id, so the order below must match TerrainGenerator's ids and the block_id values in
## data/items.json. Blocks are flat-coloured for now (no texture assets yet).

## Display colour per block id. Index 0 (air) has no model mesh.
const COLORS := {
	TerrainGenerator.GRASS: Color(0.36, 0.62, 0.28),
	TerrainGenerator.DIRT: Color(0.47, 0.33, 0.21),
	TerrainGenerator.STONE: Color(0.5, 0.5, 0.52),
}


## Returns a baked library: air at 0, then one cube model per entry in COLORS.
static func build() -> VoxelBlockyLibrary:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true  # COLORS are written as sRGB, like any colour picker
	material.roughness = 1.0

	var library := VoxelBlockyLibrary.new()
	var air := VoxelBlockyModelEmpty.new()
	air.resource_name = "air"
	library.add_model(air)
	for id in [TerrainGenerator.GRASS, TerrainGenerator.DIRT, TerrainGenerator.STONE]:
		var cube := VoxelBlockyModelCube.new()
		cube.color = COLORS[id]
		cube.set_material_override(0, material)
		var index := library.add_model(cube)
		assert(index == id, "BlockLibrary model order must match block ids")
	library.bake()
	return library
