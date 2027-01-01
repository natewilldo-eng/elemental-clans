class_name SeaThings
extends Node3D
## S24-4: what is built with things from Bellhaven, as blocks: aquariums, whose little fish swim (only looks); the harbour bell, which rings for
## everybody near when it is used; and the air stone, which under water sends up a stream of bubbles with good air in it. Every peer finds
## them in the world's edits; only the ringing is sent, by the HOST. S27-5: and the fountain from Sandhallow, whose water is drawn and heard here.
##
##   C -> H   req_ring(cell)
##   H -> C   rang(cell)

const REACH := 6.5
const HEARD := 90.0
const AGAIN_MSEC := 700
## How far round an air stone's stream, and how high over it, there is air.
const AIR_WIDE := 1.7
const AIR_HIGH := 14
const DRAWN := 40.0
const LOOK := 0.5
const FISH := 4
const BUBBLES := 18
const DROPS := 44

var building: BuildingController
var is_host := true
var player_for: Callable
## Optional: Callable(peer) -> bool: may they ask for something again already?
var allow: Callable
var transport: Callable
## Every peer. Cell -> which block.
var cells: Dictionary = {}

var _rung: Dictionary = {}  # cell -> when (msec)
var _swing: Dictionary = {}  # cell -> seconds since it was rung (every peer)
var _left := 0.0
var _near: Array = []
var _bells: Dictionary = {}
var _fish: MultiMesh
var _inside: MultiMesh
var _bubbles: MultiMesh
var _drops: MultiMesh
var _pools: MultiMesh
var _splash: AudioStreamPlayer3D  # the nearest fountain's

static var _bell_mesh: ArrayMesh


static func is_one(id: int) -> bool:
	return id in [BlockLibrary.AQUARIUM, BlockLibrary.HARBOUR_BELL, BlockLibrary.AIR_STONE, BlockLibrary.FOUNTAIN]


func setup(p_building: BuildingController, host_mode: int) -> void:
	building = p_building
	is_host = host_mode == 1
	for key: Variant in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if is_one(int(edits[pos])):
				cells[pos] = int(edits[pos])
	building.block_changed.connect(func(cell: Vector3i, _old: int, new: int) -> void:
		if is_one(new):
			cells[cell] = new
		else:
			cells.erase(cell)
		_left = 0.0)


## Whether somebody whose head is at `head` is in the stream of an air stone: it rises as long as there is water over it.
func has_air(head: Vector3) -> bool:
	for c: Vector3i in cells:
		if cells[c] != BlockLibrary.AIR_STONE or head.y < c.y or head.y > c.y + AIR_HIGH or Vector2(head.x - c.x - 0.5, head.z - c.z - 0.5).length() > AIR_WIDE:
			continue
		if head.y <= rises(c) + 0.6:
			return true
	return false


## How high the stream over the stone in `cell` goes (world).
func rises(cell: Vector3i) -> float:
	for i in range(1, AIR_HIGH + 1):
		if not BlockLibrary.is_water(building.block_at(cell + Vector3i(0, i, 0))):
			return cell.y + float(i)
	return cell.y + AIR_HIGH + 1.0


func request_ring(cell: Vector3i) -> void:
	if is_host:
		handle_ring(BuildingController.LOCAL_PLAYER_ID, cell)
	else:
		_send(1, &"req_ring", [cell])


## HOST. Returns "" or why not.
func handle_ring(peer: int, cell: Variant, now_msec: int = -1) -> String:
	if not cell is Vector3i:
		return "malformed"
	var now := now_msec if now_msec >= 0 else Time.get_ticks_msec()
	var body: Variant = player_for.call(peer) if player_for.is_valid() else null
	if not body is Node3D or ((body as Node3D).global_position + Vector3(0, 1.6, 0)).distance_to(Vector3(cell) + Vector3.ONE * 0.5) > REACH:
		return "too_far"
	if building.block_at(cell) != BlockLibrary.HARBOUR_BELL:
		return "gone"
	if _rung.has(cell) and now - int(_rung[cell]) < AGAIN_MSEC:
		return "too_fast"
	_rung[cell] = now
	receive_ring(cell)
	_send(0, &"rang", [cell])
	return ""


func receive_ring(cell: Vector3i) -> void:
	_swing[cell] = 0.0
	if not is_inside_tree():
		return
	var p := BlockEffects.sound(self, Vector3(cell) + Vector3.ONE * 0.5, ThiefView.bell_sound(), 8.0)
	if p != null:
		p.pitch_scale = 0.62
		p.max_distance = HEARD


func _process(delta: float) -> void:
	for c: Vector3i in _swing.keys():
		_swing[c] += delta
		if _swing[c] > 5.0:
			_swing.erase(c)
	if DisplayServer.get_name() == "headless":
		return
	_left -= delta
	if _left <= 0.0:
		_left = LOOK
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var now := cells.keys().filter(func(c: Vector3i) -> bool: return Vector3(c).distance_to(cam.global_position) < DRAWN).map(func(c: Vector3i) -> Array: return [c, cells[c], rises(c) if cells[c] == BlockLibrary.AIR_STONE else 0.0])
			if now != _near:
				_near = now
				_draw()
	for c: Vector3i in _bells:
		var t := float(_swing.get(c, 9.0))
		(_bells[c] as Node3D).rotation.x = sin(t * 6.5) * 0.6 * exp(-t * 0.9)


## Fish, bubbles and bells for those in `_near`.
func _draw() -> void:
	if _fish == null:
		_fish = _field(DeepView._fish(1.0), "res://scripts/world/deep_fish.gdshader")
		_inside = _field(_garden(), "")
		_bubbles = _field(QuadMesh.new(), "res://scripts/world/deep_bubbles.gdshader")
	var tanks := _near.filter(func(o: Array) -> bool: return o[1] == BlockLibrary.AQUARIUM)
	var stones := _near.filter(func(o: Array) -> bool: return o[1] == BlockLibrary.AIR_STONE and float(o[2]) > o[0].y + 1.0)
	_draw_fountains()
	_fish.instance_count = tanks.size() * FISH
	_inside.instance_count = tanks.size()
	_bubbles.instance_count = stones.size() * BUBBLES
	var tints: Array[Color] = [Color(0.98, 0.6, 0.25), Color(0.45, 0.75, 0.98), Color(0.98, 0.85, 0.4), Color(0.9, 0.45, 0.6), Color(0.6, 0.9, 0.75)]
	for t in tanks.size():
		var c: Vector3i = tanks[t][0]
		_inside.set_instance_transform(t, Transform3D(Basis(Vector3.UP, (c.x * 7 + c.z * 13) % 4 * PI / 2.0), Vector3(c) + Vector3(0.5, 0.0, 0.5)))
		_inside.set_instance_color(t, Color.WHITE)
		for i in FISH:
			var r := TerrainGenerator.roll(c.y * 31 + i, c.x, c.z)
			var k := t * FISH + i
			_fish.set_instance_transform(k, Transform3D(Basis(Vector3.UP, r * TAU).scaled(Vector3.ONE * (0.15 + 0.04 * r)), Vector3(c) + Vector3(0.5, 0.36 + 0.12 * i, 0.5)))
			_fish.set_instance_color(k, tints[(c.x * 3 + c.z * 5 + i * (1 + absi(c.y) % 3)) % tints.size() if c.x * 3 + c.z * 5 >= 0 else absi(c.x * 3 + c.z * 5 - i) % tints.size()])
			_fish.set_instance_custom_data(k, Color(r, 1.1, 0.0, r * 3.7 - floorf(r * 3.7)))
	for s in stones.size():
		var c: Vector3i = stones[s][0]
		var high := float(stones[s][2]) - c.y - 1.0
		for i in BUBBLES:
			var r := TerrainGenerator.roll(i * 17 + 3, c.x, c.z)
			var q := TerrainGenerator.roll(i * 29 + 5, c.z, c.x)
			var off := Vector2.from_angle(q * TAU * 5.0) * 0.5 * r
			_bubbles.set_instance_transform(s * BUBBLES + i, Transform3D(Basis.IDENTITY, Vector3(c.x + 0.5 + off.x, c.y + 1.0, c.z + 0.5 + off.y)))
			_bubbles.set_instance_custom_data(s * BUBBLES + i, Color(r, (2.0 + q) / high, high, 0.1 + 0.26 * q * q))
	for c: Vector3i in _bells.keys():
		if not _near.any(func(o: Array) -> bool: return o[0] == c and o[1] == BlockLibrary.HARBOUR_BELL):
			(_bells[c] as Node3D).queue_free()
			_bells.erase(c)
	for o: Array in _near:
		if o[1] == BlockLibrary.HARBOUR_BELL and not _bells.has(o[0]):
			if _bell_mesh == null:
				_bell_mesh = DeepPlacesView._cast_bell()
				WorkerThreadPool.add_task(func() -> void: ThiefView.bell_sound(), false, "harbour bell")
			var bell := MeshInstance3D.new()
			bell.mesh = _bell_mesh
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = true
			mat.metallic = 0.5
			mat.roughness = 0.4
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			bell.material_override = mat
			bell.scale = Vector3.ONE * 0.27
			bell.position.y = 0.06
			var hinge := Node3D.new()
			hinge.add_child(bell)
			hinge.position = Vector3(o[0]) + Vector3(0.5, 0.86, 0.5)
			add_child(hinge)
			_bells[o[0]] = hinge


func _draw_fountains() -> void:
	var all := _near.filter(func(o: Array) -> bool: return o[1] == BlockLibrary.FOUNTAIN)
	if all.is_empty() and _drops == null:
		return
	if _drops == null:
		_drops = _field(QuadMesh.new(), "res://scripts/world/fountain.gdshader")
		var flat := PlaneMesh.new()
		flat.size = Vector2(0.76, 0.76)
		_pools = _field(flat, "")
		var water := StandardMaterial3D.new()
		water.albedo_color = Color(0.36, 0.66, 0.86, 0.82)
		water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		water.roughness = 0.12
		(get_child(get_child_count() - 1) as MultiMeshInstance3D).material_override = water
		_splash = AudioStreamPlayer3D.new()
		_splash.stream = WaterfallEffects.make_stream()
		_splash.pitch_scale = 1.9
		_splash.volume_db = -17.0
		_splash.max_distance = 16.0
		_splash.unit_size = 3.0
		add_child(_splash)
	_drops.instance_count = all.size() * DROPS
	_pools.instance_count = all.size()
	var cam := get_viewport().get_camera_3d()
	var best := INF
	for f in all.size():
		var c: Vector3i = all[f][0]
		var middle := Vector3(c) + Vector3(0.5, 0.0, 0.5)
		_pools.set_instance_transform(f, Transform3D(Basis.IDENTITY, middle + Vector3(0, 0.4, 0)))
		for i in DROPS:
			var r := TerrainGenerator.roll(i * 13 + 1, c.x, c.z)
			_drops.set_instance_transform(f * DROPS + i, Transform3D(Basis.IDENTITY, middle))
			_drops.set_instance_custom_data(f * DROPS + i, Color(r, i / 8.0 + r * 0.04, 0.27 + 0.08 * TerrainGenerator.roll(i, c.z, c.x), 0.05 + 0.05 * TerrainGenerator.roll(i * 7, c.x, c.y)))
		var far := cam.global_position.distance_to(middle) if cam != null else 0.0
		if far < best:
			best = far
			_splash.position = middle + Vector3(0, 0.6, 0)
	if all.is_empty():
		_splash.stop()
	elif not _splash.playing:
		_splash.play()


func _field(m: Mesh, shader: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = m
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	if shader != "":
		var mat := ShaderMaterial.new()
		mat.shader = load(shader)
		if shader.contains("fish"):
			mat.set_shader_parameter("speed", 0.09)
			mat.set_shader_parameter("glow", 0.25)
		else:
			mat.render_priority = 1
		node.material_override = mat
	else:
		var plain := StandardMaterial3D.new()
		plain.vertex_color_use_as_albedo = true
		plain.vertex_color_is_srgb = true
		plain.roughness = 0.9
		node.material_override = plain
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 16.0
	add_child(node)
	return mm


## What stands in an aquarium: sand, a stone, two water plants and a bit of coral.
static func _garden() -> ArrayMesh:
	var out := [PetShape.box(Vector3(0.86, 0.1, 0.86), Vector3(0, 0.12, 0), Color(0.9, 0.82, 0.62)), PetShape.box(Vector3(0.2, 0.13, 0.16), Vector3(-0.2, 0.2, 0.18), Color(0.55, 0.57, 0.6), Vector3(0, 0.6, 0))]
	for i in 5:
		out.append(PetShape.box(Vector3(0.05, 0.24 + 0.07 * (i % 3), 0.02), Vector3(0.18 + 0.05 * (i % 2), 0.27, -0.26 + 0.09 * i), Color(0.32, 0.62, 0.34).lightened(0.08 * (i % 2)), Vector3(0.1 * (i - 2), 0.8 * i, 0.08 * (i - 2))))
	for i in 3:
		out.append(PetShape.box(Vector3(0.05, 0.16 + 0.05 * i, 0.05), Vector3(-0.24 + 0.07 * i, 0.24, -0.2), Color(0.92, 0.45, 0.45), Vector3(0, 0, 0.35 * (1 - i))))
	return PetShape.mesh(out)


func _send(peer: int, method: StringName, args: Array) -> void:
	if transport.is_valid():
		transport.call(peer, method, args)
	elif is_inside_tree() and multiplayer.has_multiplayer_peer():
		if peer == 0:
			callv(&"rpc", [method] + args)
		elif multiplayer.get_peers().has(peer):
			callv(&"rpc_id", [peer, method] + args)


@rpc("any_peer", "call_remote", "reliable")
func req_ring(cell: Variant) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_host and (not allow.is_valid() or bool(allow.call(peer))):
		handle_ring(peer, cell)


@rpc("authority", "call_remote", "reliable")
func rang(cell: Variant) -> void:
	if cell is Vector3i:
		receive_ring(cell)
