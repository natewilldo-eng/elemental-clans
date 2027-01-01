class_name ElementSync
extends Node3D
## The elemental tools (S2-9): gentle helpers for moving and finding things, never weapons.
##   Air (Breeze Fan):  right click sends a gust that nudges the player or the cat in front of you
##                      a few blocks; holding Space while falling glides (PlayerController).
##   Light (Dawn Lens): right click shines a light that makes nearby carvings glow for everyone
##                      (StructureSync.reveal_near). Carvings can still be read up close without it.
##   Updraft (Updraft Charm, a memory stone keepsake, S3-10): right click calls an updraft for
##                      UPDRAFT_SECONDS: holding the Breeze Fan and Space then lifts you, so you can
##                      fly. When it ends you drift gently down. The HOST times it and the charm
##                      rests UPDRAFT_REST_SECONDS before it can be used again.
##   Bell (Hand Bell, the thanks of a village that has kept its bells, S14-1): right click rings it: everybody near hears it, and the
##                      ringer's own pets within BELL_CALLS that were sitting come along.
## Tools are items with "tool" in data/items.json, crafted at the workbench. The HOST checks every
## use: the player has the tool, is in the game, and is not using it faster than its cooldown.
##
##   C -> H     req_use_tool(item, forward)   a right click with a tool (forward: where they look)
##   H -> C     air_push(impulse, player)     to the player the gust caught: their own peer moves them
##   H -> all   air_gust(origin, forward)     the gust, drawn on every peer
##   H -> all   light_shone(origin)           a flash of light; every peer reveals carvings near it
##   H -> all   bell_rung(origin)             a hand bell; every peer hears it
##   H -> all   updraft(peer, seconds)      that player's updraft began (seconds left) or ended (0)
##
## Pushes and light change no saved state. Gliding is movement, so each player's own peer does it
## (like walking) and its synced `gliding` flag shows the glide to everyone.

## On the pushed player's peer: someone's gust moved them.
signal pushed(player: String)
## On the asking peer: the host refused a use (error is one of the codes below; `seconds`: how long
## until an updraft charm has rested, for "resting").
signal use_refused(error: String, seconds: float)
## On every peer: player `peer`'s updraft began with `seconds` left, or ended (0).
signal updraft_changed(peer: int, seconds: float)
## HOST (S4-15): the Dawn Lens shone from `eye` (gloomwisps near it fade).
signal light_used(eye: Vector3)
## On every peer: somebody has rung a hand bell at `at`.
signal rang(at: Vector3)

const PUSH_RANGE := 6.0
## How far off the look direction a target may be (cosine of the angle).
const PUSH_CONE := 0.85
## The gust's speed (m/s): it fades as the target slides, carrying it about three blocks.
const PUSH_SPEED := 9.0
const PUSH_LIFT := 3.5
## How fast a push fades (m/s per second); PlayerController and PetBody use it too.
const PUSH_DECAY := 12.0
const LIGHT_RANGE := 8.0
const COOLDOWN_MSEC := {"air": 700, "light": 2000, "updraft": 1000, "bell": 1200}
const BELL_CALLS := 48.0
const UPDRAFT_SECONDS := 180.0
const UPDRAFT_REST_SECONDS := 300.0
const EYE := Vector3(0, 1.6, 0)

var building: BuildingController
var structures: StructureSync
var pet: PetSync
var is_host := true
## Callable(peer_id) -> Node3D: that player's body, or null (HOST).
var player_for: Callable
## Callable() -> Node3D: the player this peer controls, or null (every peer: pushes land on it).
var local_player: Callable
## Optional Callable(peer_id, method: StringName, args: Array) used instead of RPCs (tests).
var transport: Callable

var _last_use: Dictionary = {}  # "peer:kind" -> msec
var _flights: Dictionary = {}  # HOST: peer -> {ends: msec (0 = not flying), rest_until: msec}


## Call once the world has started. `host_mode`: 1 host, 0 client, -1 decide from the peer.
func setup(p_building: BuildingController, p_structures: StructureSync, p_pet: PetSync, host_mode: int = -1) -> void:
	building = p_building
	structures = p_structures
	pet = p_pet
	is_host = multiplayer.is_server() if host_mode < 0 else host_mode == 1


## The push a gust along `forward` gives: mostly along the ground, with a little lift.
static func push_impulse(forward: Vector3) -> Vector3:
	var flat := Vector3(forward.x, 0, forward.z)
	if flat.length() < 0.01:
		return Vector3.UP * PUSH_LIFT
	return flat.normalized() * PUSH_SPEED + Vector3.UP * PUSH_LIFT


## The local player uses `item` looking along `forward`.
func request_use(item: String, forward: Vector3) -> void:
	if is_host:
		var r := handle_use(BuildingController.LOCAL_PLAYER_ID, item, forward)
		if not r.ok:
			use_refused.emit(str(r.error), float(r.get("wait", 0.0)))
	else:
		_send(1, &"req_use_tool", [item, forward])


## HOST. `sender` uses `item` looking along `forward`. Returns {ok, error, kind, target}: target is
## the peer id pushed, "cat", or "" (a gust that caught nothing, or light). Errors: malformed |
## not_a_tool | no_tool | no_player | too_fast | flying (an updraft is already on) | resting (the
## charm rests: `wait` says how many seconds more).
func handle_use(sender: int, item: Variant, forward: Variant, now_msec: int = -1) -> Dictionary:
	var out := {"ok": false, "error": "", "kind": "", "target": ""}
	if building == null or not item is String or not forward is Vector3 or not (forward as Vector3).is_finite() \
			or (forward as Vector3).length() < 0.01:
		out.error = "malformed"
		return out
	var kind := building.registry.tool_kind(item)
	if kind == "":
		out.error = "not_a_tool"
		return out
	var inv: Inventory = building.inventories.get(sender)
	if inv == null or inv.count(item) < 1:
		out.error = "no_tool"
		return out
	var body: Node3D = player_for.call(sender) if player_for.is_valid() else null
	if body == null:
		out.error = "no_player"
		return out
	var now := Time.get_ticks_msec() if now_msec < 0 else now_msec
	var stamp := "%d:%s" % [sender, kind]
	if _last_use.has(stamp) and now - int(_last_use[stamp]) < int(COOLDOWN_MSEC[kind]):
		out.error = "too_fast"
		return out
	_last_use[stamp] = now
	out.ok = true
	out.kind = kind
	var dir := (forward as Vector3).normalized()
	var eye := body.global_position + EYE
	if kind == "air":
		out.target = _push_target(sender, eye, dir)
		var impulse := push_impulse(dir)
		if item == PalmFan.ITEM:
			impulse.y = PUSH_LIFT * PalmFan.LIFT  # (S27-1: up onto a ledge)
		var who := _player_name(sender)
		if out.target is int:
			var id: int = out.target
			if id == multiplayer.get_unique_id():
				_push_local(impulse, who)
			else:
				_send(id, &"air_push", [impulse, who])
		elif out.target is String and (out.target as String).begins_with("pet:"):
			var p: PetSync.Pet = pet.pet((out.target as String).substr(4))
			if p != null:
				p.body.nudge(impulse)
		air_gust(eye, dir)
		for id in _clients():
			_send(id, &"air_gust", [eye, dir])
	elif kind == "updraft":
		var flight: Dictionary = _flights.get(sender, {"ends": 0, "rest_until": 0})
		if int(flight.ends) > 0:
			return {"ok": false, "error": "flying", "kind": kind, "target": ""}
		if now < int(flight.rest_until):
			return {"ok": false, "error": "resting", "kind": kind, "target": "",
				"wait": ceilf((int(flight.rest_until) - now) / 1000.0)}
		_flights[sender] = {"ends": now + int(UPDRAFT_SECONDS * 1000.0), "rest_until": 0}
		_tell_updraft(sender, UPDRAFT_SECONDS)
	elif kind == "bell":
		_call_pets(sender, body.global_position)
		rang.emit(eye)
		for id in _clients():
			_send(id, &"bell_rung", [eye])
	else:
		light_used.emit(eye)
		light_shone(eye)
		for id in _clients():
			_send(id, &"light_shone", [eye])
	return out


## HOST. The pets of `peer` near `at` that sit or sleep get up and follow.
func _call_pets(peer: int, at: Vector3) -> void:
	if pet == null:
		return
	for p: PetSync.Pet in pet.pets_of(peer):
		if p.brain != null and p.brain.sitting and p.body.global_position.distance_to(at) < BELL_CALLS:
			pet.handle_command(peer, p.id, "follow")


## HOST. Ends updrafts whose time is up (the charm then rests) and forgets players who left. Called
## every frame; `now_msec` for tests.
func tick(now_msec: int = -1) -> void:
	var now := Time.get_ticks_msec() if now_msec < 0 else now_msec
	for peer: int in _flights.keys():
		var f: Dictionary = _flights[peer]
		if player_for.is_valid() and player_for.call(peer) == null:
			_flights.erase(peer)
		elif int(f.ends) > 0 and now >= int(f.ends):
			_flights[peer] = {"ends": 0, "rest_until": now + int(UPDRAFT_REST_SECONDS * 1000.0)}
			_tell_updraft(peer, 0.0)


## HOST. True while player `peer` has an updraft.
func is_flying(peer: int) -> bool:
	return int(_flights.get(peer, {}).get("ends", 0)) > 0


## HOST. Tells every peer (this one too) that `peer`'s updraft began (`seconds` left) or ended (0).
func _tell_updraft(peer: int, seconds: float) -> void:
	updraft(peer, seconds)
	for id in _clients():
		_send(id, &"updraft", [peer, seconds])


## HOST. Who a gust from `eye` along `dir` catches: the nearest player (peer id) or pet ("pet:" + its ID)
## within PUSH_RANGE and PUSH_CONE, or "" if nobody.
func _push_target(sender: int, eye: Vector3, dir: Vector3) -> Variant:
	var best: Variant = ""
	var best_d := INF
	var candidates: Dictionary = {}
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and player_for.is_valid():
		for id: int in mm.players:
			var b: Node3D = player_for.call(id)
			if id != sender and b != null:
				candidates[id] = b.global_position + Vector3(0, 0.9, 0)
	if pet != null:
		for p: PetSync.Pet in pet.pets.values():
			if p.body.visible:
				candidates["pet:" + p.id] = p.body.global_position + Vector3(0, 0.3, 0)
	for who: Variant in candidates:
		var to: Vector3 = candidates[who] - eye
		var d := to.length()
		if d <= PUSH_RANGE and d < best_d and (d < 0.5 or to.normalized().dot(dir) >= PUSH_CONE):
			best = who
			best_d = d
	return best


# --- RPCs ---

## C -> H.
@rpc("any_peer", "call_remote", "reliable")
func req_use_tool(item: Variant, forward: Variant) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm == null or not mm.players.has(sender):
		return
	var r := handle_use(sender, item, forward)
	if not r.ok:
		_send(sender, &"use_failed", [str(r.error), float(r.get("wait", 0.0))])


## H -> C: the asking player's use was refused.
@rpc("authority", "call_remote", "reliable")
func use_failed(error: String, seconds: float) -> void:
	use_refused.emit(error, seconds)


## H -> all (and the host itself): player `peer`'s updraft began (`seconds` left) or ended (0).
@rpc("authority", "call_remote", "reliable")
func updraft(peer: int, seconds: float) -> void:
	if is_finite(seconds) and seconds >= 0.0 and seconds <= UPDRAFT_SECONDS + 1.0:
		updraft_changed.emit(peer, seconds)


func _process(_delta: float) -> void:
	if is_host and not _flights.is_empty():
		tick()


## H -> the pushed player's peer.
@rpc("authority", "call_remote", "reliable")
func air_push(impulse: Vector3, player: String) -> void:
	if impulse.is_finite() and impulse.length() <= PUSH_SPEED + PUSH_LIFT + 0.01:
		_push_local(impulse, player)


## H -> all (and the host itself): streaks of wind from `origin` along `forward`.
@rpc("authority", "call_remote", "unreliable")
func air_gust(origin: Vector3, forward: Vector3) -> void:
	if not is_inside_tree() or not origin.is_finite() or not forward.is_finite():
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 24
	p.lifetime = 0.7
	p.explosiveness = 0.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.4
	p.direction = forward
	p.spread = 12.0
	p.initial_velocity_min = 7.0
	p.initial_velocity_max = 10.0
	p.gravity = Vector3.ZERO
	p.damping_min = 6.0
	p.damping_max = 8.0
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.25, 0.03)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(1, 1, 1, 0.55)
	mesh.material = mat
	p.mesh = mesh
	p.position = origin + forward * 0.8 - Vector3(0, 0.3, 0)  # before it is added: that is when the particles start
	add_child(p)
	p.global_position = origin + forward * 0.8 - Vector3(0, 0.3, 0)
	p.emitting = true
	p.finished.connect(p.queue_free)


## H -> all.
@rpc("authority", "call_remote", "unreliable")
func bell_rung(origin: Vector3) -> void:
	if origin.is_finite():
		rang.emit(origin)


## H -> all (and the host itself): a warm flash at `origin`; carvings near it glow.
@rpc("authority", "call_remote", "reliable")
func light_shone(origin: Vector3) -> void:
	if not origin.is_finite():
		return
	if structures != null:
		structures.reveal_near(origin, LIGHT_RANGE)
	if not is_inside_tree():
		return
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.9, 0.65)
	flash.omni_range = LIGHT_RANGE
	flash.light_energy = 3.0
	add_child(flash)
	flash.global_position = origin + Vector3(0, 0.3, 0)
	var t := create_tween()
	t.tween_property(flash, "light_energy", 0.0, 1.5)
	t.tween_callback(flash.queue_free)


# --- Internals ---

func _push_local(impulse: Vector3, player: String) -> void:
	var body: Node3D = local_player.call() if local_player.is_valid() else null
	if body != null and body.has_method("push"):
		body.push(impulse)
	pushed.emit(player)


func _player_name(id: int) -> String:
	var mm := get_node_or_null("/root/MultiplayerManager")
	if mm != null and mm.players.has(id):
		return str(mm.players[id].get("name", ""))
	return ""


func _clients() -> Array:
	var mm := get_node_or_null("/root/MultiplayerManager")
	var out: Array = []
	if mm != null:
		for id: int in mm.players:
			if id != multiplayer.get_unique_id():
				out.append(id)
	return out


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
