class_name PlayerSpawner
extends MultiplayerSpawner
## Spawns one Player per peer under `spawn_path`, named after the peer id. Only the host spawns
## and despawns; MultiplayerSpawner copies that to every client, including players that were
## already there when a client joins.

const PLAYER_SCENE := "res://scenes/player/player.tscn"

## Seed for spawn heights. The world sets it before adding the spawner to the tree.
var world_seed: int = 0


func _ready() -> void:
	add_spawnable_scene(PLAYER_SCENE)
	if not multiplayer.is_server():
		return
	if not MultiplayerManager.keeping:
		spawn_player(multiplayer.get_unique_id())  # the host (or the single player) itself
	for id: int in MultiplayerManager.players:  # guests who were quicker than this world
		if id != multiplayer.get_unique_id():
			spawn_player(id)
	MultiplayerManager.peer_joined.connect(func(id: int, _n: String) -> void: spawn_player(id))
	MultiplayerManager.peer_left.connect(despawn_player)


## Host only. Adds the player for `peer_id` at its spawn point; does nothing if it already exists.
func spawn_player(peer_id: int) -> void:
	var parent := get_node(spawn_path)
	if parent.has_node(str(peer_id)):
		return
	var p: Node3D = load(PLAYER_SCENE).instantiate()
	p.name = str(peer_id)
	p.position = spawn_point_for(world_seed, peer_id)
	parent.add_child(p)


## Host only. Removes the player for `peer_id` (on every peer, via replication).
func despawn_player(peer_id: int) -> void:
	var parent := get_node(spawn_path)
	if parent.has_node(str(peer_id)):
		parent.get_node(str(peer_id)).queue_free()


## Where `peer_id` appears: one of nine columns around the world origin (so players rarely start
## inside each other), two blocks above the ground. Same answer on every peer.
static func spawn_point_for(p_seed: int, peer_id: int) -> Vector3:
	var slot := absi(hash(peer_id)) % 9
	var x := (slot % 3 - 1) * 3
	var z := (slot / 3 - 1) * 3
	return Vector3(x + 0.5, TerrainGenerator.height_at(p_seed, x, z) + 2.0, z + 0.5)


## The yaw (radians about Y) that makes a player at `point` face the world's first structure (the
## watchtower): the first thing a new player sees is the ruin on the horizon. 0 if there is none.
static func spawn_yaw_for(p_seed: int, point: Vector3) -> float:
	var places := StructurePlacer.placements(p_seed)
	if places.is_empty():
		return 0.0
	var to: Vector3 = (places[0] as StructurePlacer.Placement).center() - point
	return atan2(-to.x, -to.z)
