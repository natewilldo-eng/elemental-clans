class_name LightChooser
extends RefCounted
## Which light blocks get one of the few real lights (S4-12): the ones nearest the camera, counting a
## light's reach (a lantern 10 blocks away lights more of what you see than a glowcap 8 blocks away).
## A block that has a light keeps it unless another is clearly nearer (KEEP blocks), so lights do not
## flicker between two lanterns as you walk. Pure: the same answer for the same inputs.
##
## Light blocks are kept in squares of TILE columns so only the squares near the camera are looked at.

const TILE := 16
## How much nearer (blocks) a newcomer must be to take a light from a block that has one.
const KEEP := 1.5


## The light blocks: square -> {cell: Vector3i -> block id}.
var tiles: Dictionary = {}
var count := 0
## Great lights that keep the dark mist far off (S5-11, a lit lighthouse): cell -> how far (blocks).
var beacons: Dictionary = {}


## Adds (or changes) the light block at `cell`.
func put(cell: Vector3i, id: int) -> void:
	var t: Dictionary = tiles.get_or_add(tile_of(cell), {})
	if not t.has(cell):
		count += 1
	t[cell] = id


## Takes away the light block at `cell` (if there is one).
func remove(cell: Vector3i) -> void:
	var key := tile_of(cell)
	var t: Dictionary = tiles.get(key, {})
	if t.erase(cell):
		count -= 1
		if t.is_empty():
			tiles.erase(key)


## The block id at `cell`, or -1 if it is not a light block.
func get_id(cell: Vector3i) -> int:
	return int((tiles.get(tile_of(cell), {}) as Dictionary).get(cell, -1))


static func tile_of(cell: Vector3i) -> Vector2i:
	return Vector2i(floori(cell.x / float(TILE)), floori(cell.z / float(TILE)))


## Up to `n` light blocks within `reach` of `eye`, best first. `ranges`: block id -> how far its light
## reaches. `lit`: the cells that have a light now (they keep it unless one is KEEP blocks nearer).
func choose(eye: Vector3, n: int, reach: float, ranges: Dictionary, lit: Array = []) -> Array[Vector3i]:
	var scored: Array = []  # [score, cell]
	if n <= 0:
		return []
	var keep := {}
	for c: Vector3i in lit:
		keep[c] = true
	var lo := tile_of(Vector3i(floori(eye.x - reach), 0, floori(eye.z - reach)))
	var hi := tile_of(Vector3i(floori(eye.x + reach), 0, floori(eye.z + reach)))
	for tz in range(lo.y, hi.y + 1):
		for tx in range(lo.x, hi.x + 1):
			var t: Dictionary = tiles.get(Vector2i(tx, tz), {})
			for cell: Vector3i in t:
				var d := eye.distance_to(Vector3(cell) + Vector3(0.5, 0.5, 0.5))
				if d > reach:
					continue
				var score := d - float(ranges.get(t[cell], 0.0))
				if keep.has(cell):
					score -= KEEP
				scored.append([score, cell])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] < b[0]
		var p: Vector3i = a[1]
		var q: Vector3i = b[1]
		return p.x < q.x or (p.x == q.x and (p.y < q.y or (p.y == q.y and p.z < q.z))))
	var out: Array[Vector3i] = []
	for i in mini(n, scored.size()):
		out.append(scored[i][1])
	return out
