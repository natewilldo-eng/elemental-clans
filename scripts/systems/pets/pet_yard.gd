class_name PetYard
extends RefCounted
## S23-1: where the pets live that a player does not take along: round a pet post (BlockLibrary.PET_POST) that somebody put up,
## or where pets go home if there is none. Pure functions; PetSync does the rest (Pet.at_home), and PetBrain says what they
## do there all day (PetBrain.yard).

## How far from the post they wander.
const ROAM := 9.0
## Further off than this they find their own way back.
const LEASH := 26.0
## Beds this near the post are theirs for the night.
const BEDS := 24.0
## A post this near is the one that is meant, when a player sends a pet home.
const NEAR := 48.0


## Which of `posts` (Vector3i -> true) a pet sent home by somebody at `at` goes to: the one they stand near, else the one their
## other pets live at (`others`, Vector3i or null), else the one nearest `home`. Null: there is none.
static func choose(posts: Dictionary, at: Variant, others: Variant, home: Vector3) -> Variant:
	if at is Vector3:
		var here: Variant = nearest(posts, at, NEAR)
		if here != null:
			return here
	if others is Vector3i and posts.has(others):
		return others
	return nearest(posts, home, INF)


static func nearest(posts: Dictionary, at: Vector3, reach: float) -> Variant:
	var best: Variant = null
	for cell: Vector3i in posts:
		var d := (Vector3(cell) + Vector3(0.5, 0.0, 0.5)).distance_to(at)
		if d < reach:
			reach = d
			best = cell
	return best


## Somewhere to stand by the post at `cell`: the `n`th pet's place, so that they do not all come home to the same one. `block_at`:
## Callable(Vector3i) -> int. If nothing round it will do, on top of it.
static func place(cell: Vector3i, n: int, block_at: Callable) -> Vector3:
	for k in 16:
		var a := (n + k) * 2.399
		var r := 2.0 + 0.5 * ((n + k) % 6)
		var c := cell + Vector3i(roundi(cos(a) * r), 0, roundi(sin(a) * r))
		for up: int in [0, 1, -1, -2]:
			var at := c + Vector3i(0, up, 0)
			if at != cell and _open(block_at.call(at)) and _open(block_at.call(at + Vector3i.UP)) and BuildingController.is_solid(block_at.call(at + Vector3i.DOWN)):
				return Vector3(at) + Vector3(0.5, 0.05, 0.5)
	return Vector3(cell) + Vector3(0.5, 1.05, 0.5)


static func _open(id: int) -> bool:
	return BlockLibrary.walk_through(id) and not BlockLibrary.is_water(id)
