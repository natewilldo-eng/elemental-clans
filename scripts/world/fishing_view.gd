class_name FishingView
extends Node3D
## S8-9: the lines of everybody who fishes (FishingSync), as each peer sees them: the float flies out, bobs, and dips when
## something bites; the catch flies in. All made in code.

const FLY := 0.55
const DIP := 0.24
const THREAD := Color(0.93, 0.94, 0.96)

var sync: FishingSync
## Callable() -> {peer: Node3D}, and Callable() -> HandView of the local player or null.
var bodies: Callable
var hand: Callable
var _floats: Dictionary = {}  # peer -> {node, line, at, age, bite}
var _flying: Array[Dictionary] = []  # what is on its way in: {node, from, peer, age}


static var _plop: AudioStreamWAV


func setup(p_sync: FishingSync) -> void:
	sync = p_sync
	sync.cast.connect(_on_cast)
	sync.bites.connect(_on_bite)
	sync.reeled.connect(_on_reeled)


func _on_cast(peer: int, at: Vector3) -> void:
	_drop(peer)
	var node := MeshInstance3D.new()
	node.mesh = PetShape.mesh([PetShape.box(Vector3(0.13, 0.09, 0.13), Vector3(0, 0.05, 0), Color("#d8402f")), PetShape.box(Vector3(0.12, 0.08, 0.12), Vector3(0, -0.02, 0), Color("#f6f1e4")),
		PetShape.box(Vector3(0.025, 0.12, 0.025), Vector3(0, 0.14, 0), Color("#3b2c20"))])
	node.material_override = JeepBody._paint()
	add_child(node)
	var line := MeshInstance3D.new()
	line.mesh = ImmediateMesh.new()
	var thread := StandardMaterial3D.new()
	thread.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	thread.albedo_color = THREAD
	line.material_override = thread
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)
	node.global_position = _tip(peer, at)
	_floats[peer] = {"node": node, "line": line, "at": at, "from": node.global_position, "age": 0.0, "bite": 0.0}


func _on_bite(peer: int) -> void:
	if _floats.has(peer):
		_floats[peer].bite = Fishing.open_for()
		_splash(_floats[peer].at, -4.0)


func _on_reeled(peer: int, item: String) -> void:
	if not _floats.has(peer):
		return
	var at: Vector3 = _floats[peer].at
	_drop(peer)
	_splash(at, -8.0)
	if item != "":
		var s := Sprite3D.new()
		s.texture = ItemIcons.icon_for(item, sync.building.registry)
		s.pixel_size = 0.011
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		add_child(s)
		s.global_position = at
		_flying.append({"node": s, "from": at, "peer": peer, "age": 0.0})


func _splash(at: Vector3, loud: float) -> void:
	BlockEffects.sound(self, at, splash(), loud)
	BlockEffects.burst(self, at, Color(0.8, 0.92, 1.0), 10, 1.6, 0.03, 0.05)


func _drop(peer: int) -> void:
	if _floats.has(peer):
		(_floats[peer].node as Node).queue_free()
		(_floats[peer].line as Node).queue_free()
		_floats.erase(peer)


## Where the end of `peer`'s rod is.
func _tip(peer: int, near: Vector3) -> Vector3:
	var h: HandView = hand.call() if peer == sync.local_peer and hand.is_valid() else null
	if h != null and h.is_visible_in_tree():
		return h.tool.global_transform * HeldTool.ROD_TIP
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	var b: Variant = all.get(peer)
	if not is_instance_valid(b):
		return near
	for c in (b as Node).get_children():
		if c is PlayerBody and (c as PlayerBody).figure.held_tool() != null:
			return (c as PlayerBody).figure.held_tool().global_transform * HeldTool.ROD_TIP
	return (b as Node3D).global_position + Vector3(0, 1.8, 0)


func _process(delta: float) -> void:
	for peer: int in _floats.keys():
		if not sync.lines.has(peer):
			_drop(peer)
			continue
		var f: Dictionary = _floats[peer]
		f.age += delta
		f.bite = maxf(float(f.bite) - delta, 0.0)
		var to: Vector3 = f.at
		var node: MeshInstance3D = f.node
		var tip := _tip(peer, to)
		if f.age < FLY:
			var u: float = f.age / FLY
			node.global_position = (f.from as Vector3).lerp(to, u) + Vector3(0, sin(u * PI) * 1.4, 0)
			if f.age + delta >= FLY:
				_splash(to, -12.0)
		else:
			var y := sin(f.age * 2.1) * 0.02
			if f.bite > 0.0:
				y -= DIP * (0.55 + 0.45 * sin(f.age * 13.0))
			node.global_position = to + Vector3(0, y, 0)
			node.rotation = Vector3(sin(f.age * 1.7) * 0.12, 0, cos(f.age * 1.3) * 0.12)
		_draw(f.line, tip, node.global_position + Vector3(0, 0.18, 0), 0.0 if f.bite > 0.0 else 0.12)
	for i in range(_flying.size() - 1, -1, -1):
		var c := _flying[i]
		c.age += delta
		var u: float = c.age / 0.7
		if u >= 1.0:
			(c.node as Node).queue_free()
			_flying.remove_at(i)
			continue
		var all: Dictionary = bodies.call() if bodies.is_valid() else {}
		var b: Variant = all.get(c.peer)
		var goal: Vector3 = (b as Node3D).global_position + Vector3(0, 1.1, 0) if is_instance_valid(b) else c.from
		(c.node as Node3D).global_position = (c.from as Vector3).lerp(goal, u) + Vector3(0, sin(u * PI) * 1.8, 0)


## The thread from `a` to `b`, sagging by `sag` of its length.
func _draw(line: MeshInstance3D, a: Vector3, b: Vector3, sag: float) -> void:
	var m := line.mesh as ImmediateMesh
	m.clear_surfaces()
	m.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var low := a.distance_to(b) * sag
	for i in 13:
		var u := i / 12.0
		m.surface_add_vertex(a.lerp(b, u) - Vector3(0, sin(u * PI) * low * (0.6 + 0.4 * u), 0))
	m.surface_end()


## A soft splash: noise that swells and dies away. Made in code: nothing to license.
static func splash() -> AudioStreamWAV:
	if _plop != null:
		return _plop
	var n := int(BlockSfx.MIX_RATE * 0.55)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var low := 0.0
	for i in n:
		var t := float(i) / n
		low = lerpf(low, rng.randf_range(-1.0, 1.0), lerpf(0.32, 0.07, t))
		data.encode_s16(i * 2, int(clampf(low * smoothstep(0.0, 0.12, t) * pow(1.0 - t, 2.0) * 1.6, -1.0, 1.0) * 32767.0))
	_plop = AudioStreamWAV.new()
	_plop.format = AudioStreamWAV.FORMAT_16_BITS
	_plop.mix_rate = BlockSfx.MIX_RATE
	_plop.data = data
	return _plop
