class_name DeepGround
extends Node
## S28-2: what the ground of Underhaven does to whoever stands on it. HOST only: the fire that runs in the ember fields burns feet (HealthSync, so not in
## Peaceful), and CRACKED_CRUST creaks under somebody and then gives way, all of the patch at once (world edits). Everybody hears both (`creaked`: each peer
## sees for itself who stands on it, so nothing is sent).

signal creaked(at: Vector3)
## To be said to the player here: "fire".
signal told(what: String)

const CHECK := 0.1
const BURNS_EVERY := 0.9
const GIVES_AFTER := 0.55
const PATCH := 64
## So near to a light somebody has put down, and to the middle of a way up, nothing hunts.
const LIT := 9
const NEAR_WAY := 30.0

var building: BuildingController
var health: HealthSync
## Callable() -> Dictionary: peer -> its body (Node3D).
var bodies: Callable
## Callable(peer) -> bool: nothing of this touches them (in a seat, in a fight's hold). Optional.
var safe: Callable
## Callable(block id) -> bool.
var gives_light: Callable
var is_host := true
var local_peer := 1

var _since := 0.0
var _burn: Dictionary = {}  # peer -> seconds on fire since it last hurt
var _load: Dictionary = {}  # cell of cracked crust -> seconds somebody has stood on its patch
var _said := false
## The lights that players have put down in Underhaven: cell / LIT -> [cells].
var lamps: Dictionary = {}


## HOST, S28-5. Callable(at) -> bool: somebody's lanternewt is near there. Optional.
var warded: Callable
## How far from it nothing hunts.
const WARD := 11.0


func setup(p_building: BuildingController, p_health: HealthSync, host_mode: int) -> void:
	building = p_building
	health = p_health
	is_host = host_mode == 1
	set_process(DeepLands.exists())
	if not DeepLands.exists():
		return
	for key: Variant in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if pos.y >= Underhaven.FROM:
				break
			_note(pos, int(edits[pos]))
	building.block_changed.connect(func(cell: Vector3i, _old: int, new: int) -> void: _note(cell, new))


func _note(cell: Vector3i, id: int) -> void:
	if cell.y >= Underhaven.FROM:
		return
	var key := Vector3i((Vector3(cell) / LIT).floor())
	if id != TerrainGenerator.AIR and not id in [TerrainGenerator.EMBER_FLOW, TerrainGenerator.LIGHT_THREAD] and gives_light.is_valid() and bool(gives_light.call(id)):
		if not lamps.has(key):
			lamps[key] = []
		if not cell in lamps[key]:
			lamps[key].append(cell)
	elif lamps.has(key):
		lamps[key].erase(cell)


## Whether something may hunt at `at` (DeepFoes): down in Underhaven, away from the ways up and from every light that has been put down.
func is_wild(at: Vector3) -> bool:
	if not DeepLands.exists() or at.y > Underhaven.TUNNEL_TOP or not is_finite(at.y):
		return false
	if warded.is_valid() and bool(warded.call(at)):
		return false
	var key := Vector3i((at / LIT).floor())
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for dz in range(-1, 2):
				for c: Vector3i in lamps.get(key + Vector3i(dx, dy, dz), []):
					if (Vector3(c) + Vector3.ONE * 0.5).distance_to(at) < LIT:
						return false
	return DeepWays.near(building.edit_log.world_seed, Vector2(at.x, at.z), NEAR_WAY).is_empty()


func _process(delta: float) -> void:
	_since += delta
	if _since >= CHECK:
		check(_since)
		_since = 0.0


## The block under the feet of somebody at `at`, or what they are standing in the edge of.
func under(at: Vector3) -> Vector3i:
	return Vector3i(floori(at.x), floori(at.y - 0.2), floori(at.z))


func check(delta: float) -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var trodden := {}
	for peer: int in all:
		var body: Node3D = all[peer]
		if not is_instance_valid(body) or safe.is_valid() and bool(safe.call(peer)):
			continue
		var cell := under(body.global_position)
		if cell.y > Underhaven.FROM + 64 and cell.y > 64:
			continue
		var id := building.block_at(cell)
		if id == TerrainGenerator.EMBER_FLOW:
			var t: float = _burn.get(peer, BURNS_EVERY) + delta
			if t >= BURNS_EVERY:
				t = 0.0
				if is_host:
					health.hurt(peer, 1, "ember")
				if peer == local_peer and not _said:
					_said = true
					told.emit("fire")
			_burn[peer] = t
		else:
			_burn.erase(peer)
		if id == TerrainGenerator.CRACKED_CRUST:
			trodden[cell] = body.global_position
	var still := {}
	for cell: Vector3i in trodden:
		var patch := patch_of(cell)
		var t := delta
		var fresh := true
		for c in patch:
			if _load.has(c):
				fresh = false
				t = maxf(t, float(_load[c]) + delta)
		if fresh:
			creaked.emit(trodden[cell])
		if t >= GIVES_AFTER and is_host:
			for c in patch:
				building.world_edit(c, TerrainGenerator.AIR)
		else:
			still[cell] = t
	_load = still


## All the cracked crust that hangs together with the block at `cell`, level with it.
func patch_of(cell: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = [cell]
	var seen := {cell: true}
	var i := 0
	while i < out.size() and out.size() < PATCH:
		for d: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
			for up: int in [0, 1, -1]:
				var c := out[i] + d + Vector3i(0, up, 0)
				if not seen.has(c) and building.block_at(c) == TerrainGenerator.CRACKED_CRUST:
					seen[c] = true
					out.append(c)
		i += 1
	return out
