extends Node3D
## Root of the playable world: a Voxel Tools blocky terrain generated from `world_seed` through
## TerrainGenerator, plus the local player. The same seed always produces the same terrain.

## Seed shared by every peer. Later tickets set it from the host / save file before _ready().
@export var world_seed: int = 12345

@onready var terrain: VoxelTerrain = $VoxelTerrain
@onready var player: CharacterBody3D = $Player


func _ready() -> void:
	var mesher := VoxelMesherBlocky.new()
	mesher.library = BlockLibrary.build()
	terrain.mesher = mesher
	terrain.generator = SeedVoxelGenerator.new(world_seed)
	# Same world limits the host's WorldEditLog enforces for edits.
	var limits := WorldEditLog.new()
	var r := limits.max_horizontal
	terrain.bounds = AABB(
		Vector3(-r, limits.min_y, -r),
		Vector3(2 * r + 1, limits.max_y - limits.min_y + 1, 2 * r + 1))

	# Spawn above the centre of block (0, 0); the player waits in the air until ground exists.
	var ground := TerrainGenerator.height_at(world_seed, 0, 0)
	player.global_position = Vector3(0.5, ground + 2.0, 0.5)
