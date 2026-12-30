class_name CharmSync
extends Node3D
## S5-33: what the memory stones' keepsakes do, just by being carried in the pack:
##   Sprout Charm  saplings its carrier plants grow in half the time (SaplingGrower.quick).
##                 S15-6: a right click with one spends it, and things grow at once (Sprouting)
##   Lamp Charm    a soft glow round its carrier at night, which keeps the dark mist back from them and from
##                 whoever walks beside them (DarkMist.lamps). Gloomwisps do not mind it.
##                 A glowing tool (S6-3) does the same.
##   Star Charm    wild creatures trust its carrier as easily as in an enchanted grove (PetSync.taming_needs)
##   Cloudbell Charm  no fall costs its carrier hearts (S8-13: HealthSync.soft). Made from the sky islands' flowers.
## Carrying more than one changes nothing. The HOST looks in the packs; only who carries a lamp has to be known by
## everyone, since each peer works out the mist and the glow for itself:
##
##   H -> C   lamps_now(peers)   when it changes, and when somebody joins
##   H -> all sprouted(cell)     a Sprout Charm was spent there: sparkles and a chime (what grew comes as edits)
##
## The world adds this node (named "CharmSync") from its first frame and calls setup() later.

const SPROUT := Sprouting.CHARM
const LAMP := "lamp_charm"
const STAR := "star_charm"
const CLOUD := "cloudbell_charm"
const CHECK_SECONDS := 0.5
const MAX_PEERS := 64
## The glow: how far it reaches (blocks; a little more than the mist is kept back) and how bright.
const GLOW_RANGE := 6.5
const GLOW_ENERGY := 0.8
const GLOW_COLOR := Color(1.0, 0.8, 0.52)
const GLOW_HEIGHT := 1.2
const SPARKLE := Color(0.72, 0.95, 0.45)

var is_host := true
var building: BuildingController
var mist: DarkMist
## Callable() -> Dictionary {peer: Node3D}: the players' bodies.
var bodies: Callable
## Callable() -> float: how strong lights are now (0 by day, 1 at night).
var night: Callable
## The players carrying a lamp charm.
var lamps: Array[int] = []
## Optional (tests), as in HealthSync.
var transport: Callable

## HOST. Callable(peer) -> bool: something that shines is with them (a glintfawn, S22-5). Optional.
var companion: Callable
var _glows: Dictionary = {}  # peer -> OmniLight3D
var _since := 0.0


func setup(p_building: BuildingController, p_mist: DarkMist, host_mode: int) -> void:
	building = p_building
	mist = p_mist
	is_host = host_mode == 1
	if is_host:
		var mm := get_node_or_null("/root/MultiplayerManager")
		if mm != null:
			mm.peer_joined.connect(func(id: int, _n: String) -> void: _send(id, &"lamps_now", [lamps]))
		building.sprouted.connect(func(cell: Vector3i) -> void:
			for id in _clients():
				_send(id, &"sprouted", [cell])
			_sparkle(cell))
		check()


## HOST. Whether the player at `peer` has charm `item` in their pack.
func carries(peer: int, item: String) -> bool:
	var inv: Inventory = building.inventories.get(peer) if building != null else null
	return inv != null and inv.count(item) > 0


## HOST. Whether a glowing tool (S6-3) is in `inv`.
static func glows(inv: Inventory) -> bool:
	if inv != null:
		for i in inv.slot_count():
			if inv.enchantments(i).has("glowing"):
				return true
	return false


## HOST. Looks who carries a lamp now, and tells everyone if that has changed.
func check() -> void:
	var now: Array[int] = []
	if building != null:
		for peer: int in building.inventories:
			if carries(peer, LAMP) or glows(building.inventories[peer]) or companion.is_valid() and bool(companion.call(peer)):
				now.append(peer)
	now.sort()
	if now == lamps:
		return
	lamps = now
	for id in _clients():
		_send(id, &"lamps_now", [lamps])


func _process(delta: float) -> void:
	_since += delta
	if is_host and _since >= CHECK_SECONDS:
		_since = 0.0
		check()
	place()


## Puts the glows, and the clear air round them, where their carriers are.
func place() -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var at: Array[Vector3] = []
	var strength: float = night.call() if night.is_valid() else 0.0
	for peer: int in _glows.keys():
		if not peer in lamps or not all.has(peer):
			(_glows[peer] as Node).queue_free()
			_glows.erase(peer)
	for peer in lamps:
		var body: Node3D = all.get(peer)
		if body == null or not is_instance_valid(body) or not body.is_inside_tree():
			continue
		at.append(body.global_position)
		if not _glows.has(peer):
			var l := OmniLight3D.new()
			l.omni_range = GLOW_RANGE
			l.light_color = GLOW_COLOR
			l.shadow_enabled = false
			add_child(l)
			_glows[peer] = l
		var glow: OmniLight3D = _glows[peer]
		glow.global_position = body.global_position + Vector3(0, GLOW_HEIGHT, 0)
		glow.light_energy = GLOW_ENERGY * strength
		glow.visible = strength > 0.01
	if mist != null:
		mist.lamps = at


## H -> C.
@rpc("authority", "call_remote", "reliable")
func lamps_now(peers: Variant) -> void:
	if is_host and building != null or not peers is Array:
		return
	lamps.clear()
	for p: Variant in (peers as Array).slice(0, MAX_PEERS):
		if p is int:
			lamps.append(p)


## H -> C.
@rpc("authority", "call_remote", "reliable")
func sprouted(cell: Variant) -> void:
	if cell is Vector3i:
		_sparkle(cell)


func _sparkle(cell: Vector3i) -> void:
	var at := Vector3(cell) + Vector3(0.5, 1.0, 0.5)
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or camera.global_position.distance_to(at) > BlockEffects.MAX_DISTANCE:
		return
	var p := BlockEffects.burst(self, at, SPARKLE, 48, 2.2, 0.06, 1.6, true)
	p.lifetime = 1.6
	p.gravity = Vector3(0, 0.4, 0)
	BlockEffects.sound(self, at, BlockSfx.chime(), -6.0)


func _clients() -> Array:
	var mm := get_node_or_null("/root/MultiplayerManager")
	return mm.players.keys().filter(func(id: int) -> bool: return id != BuildingController.LOCAL_PLAYER_ID) if mm != null else []


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer):
		callv(&"rpc_id", [peer, method] + args)
