class_name SkiffMotion
extends SledMotion
## S27-2, HOST: how a sand skiff goes: as a sled does, but its sail pulls it, over sand as well as snow. Off a crest it flies, and it always lands softly.

const SAIL := 6.5
const SAIL_SPEED := 13.0
static var SANDS: Array[int] = [TerrainGenerator.SAND, TerrainGenerator.SHELL_SAND]


func _init(p_block_at: Callable) -> void:
	super(p_block_at)
	push = SAIL
	push_speed = SAIL_SPEED


func _slides(cell: Vector3i) -> bool:
	return int(block_at.call(cell)) in SANDS or super(cell)
