class_name Cloudbells
extends Node
## HOST ONLY (S8-13). Cloudbells: pale glowing flowers that grow on the sky islands (SkyIslands) and nowhere else, one to
## an island. The first is there when somebody first comes near; once it is picked another grows, DAYS days later, so
## nobody can use them up. Each is an ordinary world edit: saved, sent to everyone, and the terrain itself knows nothing
## of them, so worlds of any age have them. They grow on free grass only, never into what players built.
##
## No chest, prize or trade gives one (tests/test_cloudbells.gd).

const DAYS := 3.0
## How near an island's middle somebody has to be (blocks, over the ground).
const REACH := 56.0
const CHECK_SECONDS := 2.0
## In `due`: this island has its flower.
const GROWN := -1.0
const MAX_SAVED := 4096

## The player at `peer` took the flower of island `id`.
signal picked(peer: int, id: String)

var building: BuildingController
## Callable() -> float: days gone by, with the hour as a fraction.
var now: Callable
## Callable() -> Array of Vector3: where the players are.
var players: Callable
## Island id -> the day its next flower grows, or GROWN. An island nobody has been near is not in it.
var due: Dictionary = {}

var _since := 0.0
var _by := 0


func setup(p_building: BuildingController, saved: Variant = null) -> void:
	building = p_building
	load_saved(saved)
	building.edit_applied.connect(func(delta: Dictionary) -> void: _by = int(delta.get("by", 0)))
	building.block_changed.connect(_on_changed)


func _process(delta: float) -> void:
	_since += delta
	if _since >= CHECK_SECONDS:
		_since = 0.0
		check()


## Grows what is due on the islands near players. Returns how many flowers grew.
func check() -> int:
	var count := 0
	for at: Vector3 in players.call() if players.is_valid() else []:
		for one: Dictionary in SkyIslands.near(building.edit_log.world_seed, Vector2(at.x, at.z), REACH):
			if tend(one):
				count += 1
	return count


## Sees to island `one`. True if a flower grew.
func tend(one: Dictionary) -> bool:
	var today: float = now.call() if now.is_valid() else 0.0
	var day := float(due.get(one.id, 0.0))
	if day == GROWN:
		return false
	if today < day:
		due[one.id] = minf(day, today + DAYS)  # (never longer than that, whatever became of the clock)
		return false
	if _has_one(one):  # (a second one, planted by somebody)
		due[one.id] = GROWN
		return false
	var at: Variant = spot(one)
	if at == null or not building.world_edit(at, TerrainGenerator.CLOUDBELL).ok:
		due[one.id] = today + 0.05  # no free grass: look again in a while
		return false
	due[one.id] = GROWN
	return true


## Where a flower can grow on island `one`: open air over soil, always tried in the same order. A Vector3i, or null.
func spot(one: Dictionary) -> Variant:
	var world_seed := building.edit_log.world_seed
	var places: Array = []
	var c: Vector2i = one.center
	for z in range(c.y - SkyIslands.REACH, c.y + SkyIslands.REACH + 1):
		for x in range(c.x - SkyIslands.REACH, c.x + SkyIslands.REACH + 1):
			if SkyIslands._out(world_seed, one, x, z) < 0.8:
				places.append([TerrainGenerator.roll(world_seed ^ 0xc10d, x, z), Vector3i(x, SkyIslands._surface(world_seed, one, x, z) + 1, z)])
	places.sort()
	for p: Array in places:
		var at: Vector3i = p[1]
		if building.block_at(at) == TerrainGenerator.AIR and BlockLibrary.can_grow(TerrainGenerator.CLOUDBELL, building.block_at(at + Vector3i.DOWN)):
			return at
	return null


## Whether a Cloudbell stands on island `one` already. They are always edits, so only those are looked at.
func _has_one(one: Dictionary) -> bool:
	var c: Vector2i = one.center
	for z in range(c.y - SkyIslands.REACH, c.y + SkyIslands.REACH + 1):
		for x in range(c.x - SkyIslands.REACH, c.x + SkyIslands.REACH + 1):
			for y in range(int(one.top) - 3, int(one.top) + 8):
				if building.edit_log.get_block(Vector3i(x, y, z)) == TerrainGenerator.CLOUDBELL:
					return true
	return false


func _on_changed(pos: Vector3i, old_id: int, new_id: int) -> void:
	if old_id != TerrainGenerator.CLOUDBELL or new_id == TerrainGenerator.CLOUDBELL:
		return
	var one := SkyIslands.at(building.edit_log.world_seed, pos.x, pos.z)
	if one.is_empty() or pos.y < int(one.top) - 3 or pos.y >= int(one.top) + 8:
		return
	var was_grown := float(due.get(one.id, 0.0)) == GROWN
	due[one.id] = (float(now.call()) if now.is_valid() else 0.0) + DAYS
	if was_grown and _by > 0:
		picked.emit(_by, str(one.id))


func to_save() -> Dictionary:
	return due.duplicate()


func load_saved(d: Variant) -> void:
	due.clear()
	if d is Dictionary:
		for id: Variant in d:
			var day: Variant = d[id]
			if id is String and (day is float or day is int) and is_finite(float(day)) and due.size() < MAX_SAVED:
				due[id] = maxf(float(day), GROWN)
