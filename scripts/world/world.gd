extends Node3D
## Root of the playable world: a Voxel Tools blocky terrain generated from `world_seed` through
## TerrainGenerator, the local player, and block building. The same seed always produces the same
## terrain; player edits live in the BuildingController's WorldEditLog on top of it.

## Seed shared by every peer. Later tickets set it from the host / save file before _ready().
@export var world_seed: int = 12345

const STARTER_KIT_PATH := "res://data/starter_kit.json"

var registry: ItemRegistry
## The host's inventory (single player for now).
var inventory: Inventory
var building: BuildingController

@onready var terrain: VoxelTerrain = $VoxelTerrain
@onready var player: CharacterBody3D = $Player


func _ready() -> void:
	registry = ItemRegistry.load_file()
	inventory = Inventory.new(registry)
	_give_starter_kit()

	building = BuildingController.new()
	building.name = "BuildingController"
	building.setup(world_seed, registry, inventory, terrain)
	building.edit_applied.connect(func(d: Dictionary) -> void:
		print("edit #%d (%d,%d,%d) -> %d, edit_count=%d" % [d.seq, d.x, d.y, d.z, d.id, building.edit_log.edit_count()]))
	add_child(building)

	var mesher := VoxelMesherBlocky.new()
	mesher.library = BlockLibrary.build()
	terrain.mesher = mesher
	terrain.generator = SeedVoxelGenerator.new(world_seed, building.overlay)
	# Same world limits the host's WorldEditLog enforces for edits.
	var limits := building.edit_log
	var r := limits.max_horizontal
	terrain.bounds = AABB(
		Vector3(-r, limits.min_y, -r),
		Vector3(2 * r + 1, limits.max_y - limits.min_y + 1, 2 * r + 1))

	var interactor := BlockInteractor.new()
	interactor.name = "BlockInteractor"
	interactor.setup(building, terrain, player.get_node("Head/Camera3D"), player)
	player.add_child(interactor)
	var hotbar := Hotbar.new()
	hotbar.setup(interactor, inventory, registry)
	add_child(hotbar)

	# Spawn above the centre of block (0, 0); the player waits in the air until ground exists.
	var ground := TerrainGenerator.height_at(world_seed, 0, 0)
	player.spawn_point = Vector3(0.5, ground + 2.0, 0.5)
	player.void_y = limits.min_y - 16.0  # well below the lowest block anyone can edit
	player.respawn()


func _give_starter_kit() -> void:
	var data: Variant = JsonUtil.read_file(STARTER_KIT_PATH)
	if data is Dictionary and data.get("items") is Dictionary:
		for item in data["items"]:
			inventory.add(str(item), JsonUtil.int_or(data["items"][item], 0))
