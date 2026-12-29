class_name Bucket
extends RefCounted
## S21-1: carrying water. A right click with an empty bucket on any water fills it; a right click with a full one pours it out: on a field it
## waters the plants, anywhere else it becomes one block of water. One bucket is always one block: it lies where it was poured and does not
## run about (WaterFlow: flowing water without a level only falls), so nobody floods a town with it, and an empty bucket takes it up again.
## Lakes, rivers and the sea never get less. Pure functions; BuildingController (host_work) does it.

const EMPTY := "bucket"
const FULL := "water_bucket"
## Poured over an edge it falls this far at most.
const FALLS := 48


static func is_bucket(item: String) -> bool:
	return item == EMPTY or item == FULL


## True if taking water from block `id` takes the block away: only what ran or was poured there.
static func takes(id: int) -> bool:
	return id == BlockLibrary.FLOWING_WATER


## Where water poured into the open cell `at` comes to rest: `at` itself, or below it if there is nothing under it. null: nowhere
## (something is in the way, or it would come down on a plant or a torch). On other poured water it lies on top, so that a well fills up;
## a lake or river swallows it: then that cell of the lake.
static func rest(at: Vector3i, block_at: Callable) -> Variant:
	if BlockLibrary.is_water(int(block_at.call(at))) and not takes(int(block_at.call(at))):
		return at
	if int(block_at.call(at)) != TerrainGenerator.AIR:
		return null
	for i in FALLS:
		var under: int = block_at.call(at + Vector3i.DOWN)
		if BlockLibrary.is_water(under):
			return at if takes(under) else at + Vector3i.DOWN
		if under != TerrainGenerator.AIR:
			return null if BlockLibrary.walk_through(under) else at
		at += Vector3i.DOWN
	return null


## The first water met looking from `eye` along `forward` within `reach`, or null (none, or something solid before it).
## `before`: the open cell the look came from into that water, if it is water that was poured (a lake takes it itself).
static func water_in_view(block_at: Callable, eye: Vector3, forward: Vector3, reach: float, before := false) -> Variant:
	var last := Vector3i(eye.floor()) + Vector3i(0, 1000, 0)
	var open: Variant = null
	for i in ceili(reach / 0.05) + 1:
		var cell := Vector3i((eye + forward * (i * 0.05)).floor())
		if cell == last:
			continue
		last = cell
		var id: int = block_at.call(cell)
		if BlockLibrary.is_water(id):
			return open if before and takes(id) else cell
		if not BlockLibrary.walk_through(id):
			return null
		open = cell
	return null
