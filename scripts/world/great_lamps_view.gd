class_name GreatLampsView
extends Node3D
## S28-4: what stands round the lampholds of Underhaven to light their great lamps again (GreatLamps, LampTrials): six crystals a spark jumps between, three wheels, a
## bowl of fire; the flame somebody carries; and right click. Only looks.

const SEEN := 90.0
const BRIGHT := Color(0.72, 0.95, 1.0)

var sync: GreatLamps
var me: Callable
var bodies: Callable
var swing: Callable
## Callable() -> bool: a fight is on. Optional.
var quiet: Callable

var _hold: Dictionary = {}
var _things: Array[Node3D] = []
var _looks: Array[StandardMaterial3D] = []
var _spark: Node3D
var _flames: Dictionary = {}  # peer -> Node3D
var _since := 9.0
var _time := 0.0
var _heard := -1
var _hint := Label.new()
var _layer := CanvasLayer.new()


func setup(p_sync: GreatLamps) -> void:
	sync = p_sync
	if not DeepLands.exists():
		set_process(false)
		set_process_input(false)
		return
	_layer.layer = 4
	add_child(_layer)
	HeartView._words_look(_hint)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_layer.add_child(_hint)
	_hint.visible = false
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)
	_spark = _flame(BRIGHT, 9.0)
	_spark.visible = false
	var beam := MeshInstance3D.new()  # (seen over the walls)
	var c := CylinderMesh.new()
	c.top_radius = 0.02
	c.bottom_radius = 0.16
	c.height = 16.0
	beam.mesh = c
	var mat := DuneView._bright(BRIGHT, 1.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.45
	beam.material_override = mat
	beam.position.y = 8.4
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spark.add_child(beam)
	add_child(_spark)
	sync.was_lit.connect(func(_h: Dictionary) -> void: _since = 9.0)


static func _flame(color: Color, reach: float) -> Node3D:
	var n := Node3D.new()
	var f := MeshInstance3D.new()
	f.mesh = SoftShape.mesh([SoftShape.shape(Vector3(0.34, 0.62, 0.34), Vector3(0, 0.25, 0), Color.WHITE, Vector3.ZERO, SoftShape.BALL, 0.25, 1.0)])
	f.material_override = DuneView._bright(color, 2.4)
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(f)
	var l := DeepPlacesView._omni(color, reach, 1.7)
	l.position.y = 0.4
	n.add_child(l)
	return n


func _process(delta: float) -> void:
	_time += delta
	_since += delta
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null:
		return
	if _since > 0.6:
		_since = 0.0
		var h := sync.hold_at(p.global_position, SEEN) if p.global_position.y < Underhaven.FROM else {}
		if h.get("id") != _hold.get("id"):
			_hold = h
			_build()
	_show_flames()
	if _hold.is_empty():
		_hint.visible = false
		_spark.visible = false
		return
	_move(delta)
	var i := aimed()
	_hint.visible = i >= -1
	if i >= -1:
		_hint.text = Strings.t("ui.lamps.hint_%s" % ("lamp" if i == -1 else str(_hold.kind)))


func _build() -> void:
	for n in _things:
		n.queue_free()
	_things.clear()
	_looks.clear()
	if _hold.is_empty():
		return
	for at in LampTrials.spots(sync.world_seed, _hold):
		var n := Node3D.new()
		n.position = at
		add_child(n)
		_things.append(n)
		match _hold.kind as String:
			"crystal":
				var glass := StandardMaterial3D.new()
				glass.albedo_color = Color(0.55, 0.78, 0.95)
				glass.emission_enabled = true
				glass.emission = BRIGHT
				glass.emission_energy_multiplier = 0.15
				glass.roughness = 0.15
				_looks.append(glass)
				for k in 4:
					var m := MeshInstance3D.new()
					m.mesh = CrystalBody.shard(2.3 if k == 0 else 1.1, 0.42 if k == 0 else 0.26, 0.5)
					m.material_override = glass
					var a := TAU * k / 3.0
					m.position = Vector3(0, 1.1, 0) if k == 0 else Vector3(cos(a) * 0.4, 0.42, sin(a) * 0.4)
					m.rotation = Vector3.ZERO if k == 0 else Vector3(sin(a) * 0.45, 0, -cos(a) * 0.45)
					n.add_child(m)
				n.add_child(BorerBody._cloth([SoftShape.shape(Vector3(1.3, 0.4, 1.3), Vector3(0, 0.05, 0), Color("#4b4f63"), Vector3.ZERO, SoftShape.BALL)]))
			"ember":
				var c := Vector3(_hold.center.x + 0.5, at.y, _hold.center.y + 0.5)
				n.rotation.y = atan2(at.x - c.x, at.z - c.z)
				n.add_child(BorerBody._metal([SoftShape.shape(Vector3(0.5, 1.2, 0.5), Vector3(0, 0.6, 0), BorerBody.DARK_IRON, Vector3.ZERO, SoftShape.DISC), SoftShape.shape(Vector3(0.9, 0.22, 0.9), Vector3(0, 0.1, 0), BorerBody.IRON, Vector3.ZERO, SoftShape.DISC), SoftShape.shape(Vector3(0.36, 0.36, 0.5), Vector3(0, 1.3, 0.05), BorerBody.BRASS)]))
				var w := Node3D.new()
				w.name = "Wheel"
				w.position = Vector3(0, 1.3, 0.36)
				n.add_child(w)
				var parts: Array = []
				for k in 12:
					var a := TAU * k / 12.0
					parts.append(SoftShape.shape(Vector3(0.34, 0.12, 0.12), Vector3(cos(a) * 0.52, sin(a) * 0.52, 0), Color("#a8402c"), Vector3(0, 0, a + PI / 2.0), SoftShape.PILL))
					if k % 3 == 0:
						parts.append(SoftShape.shape(Vector3(0.52, 0.08, 0.08), Vector3(cos(a) * 0.26, sin(a) * 0.26, 0), Color("#a8402c"), Vector3(0, 0, a), SoftShape.PILL))
				w.add_child(BorerBody._metal(parts))
				var f := _flame(BorerBody.FIRE, 7.0)
				f.name = "Fire"
				f.position = Vector3(0, 1.75, -0.05)
				f.scale = Vector3.ONE * 1.5
				n.add_child(f)
			_:
				n.add_child(BorerBody._metal([SoftShape.shape(Vector3(1.3, 0.5, 1.3), Vector3(0, 1.0, 0), BorerBody.BRASS, Vector3.ZERO, SoftShape.BALL, 1.0, 0.5), SoftShape.shape(Vector3(0.3, 0.9, 0.3), Vector3(0, 0.45, 0), BorerBody.DARK_IRON, Vector3.ZERO, SoftShape.PILL), SoftShape.shape(Vector3(1.0, 0.16, 1.0), Vector3(0, 0.08, 0), BorerBody.DARK_IRON, Vector3.ZERO, SoftShape.DISC)]))
				var f := _flame(BorerBody.LAMPLIGHT, 17.0)
				f.name = "Fire"
				f.position = Vector3(0, 1.2, 0)
				f.scale = Vector3.ONE * 2.0
				n.add_child(f)
		n.add_child(GiltView._box(Vector3(0.8, 1.6, 0.8), Vector3(0, 0.8, 0)))


func _move(delta: float) -> void:
	var done := sync.lit.has(_hold.id)
	match _hold.kind as String:
		"crystal":
			var at := int(sync.spark.at) if sync.spark.get("hold") == _hold.id else -1 if done else 0
			for k in _looks.size():
				var glow := 1.1 if done else 2.6 if k == at else 0.12
				_looks[k].emission_energy_multiplier = lerpf(_looks[k].emission_energy_multiplier, glow, 1.0 - exp(-delta * 9.0))
			_spark.visible = at >= 0
			if at >= 0 and at < _things.size():
				var to := _things[at].position + Vector3(0, 2.5 + 0.12 * sin(_time * 7.0), 0)
				_spark.position = _spark.position.lerp(to, 1.0 - exp(-delta * 11.0)) if _spark.position.distance_to(to) < 40.0 else to
				var left := float(sync.spark.get("left", 9.0))
				_spark.scale = Vector3.ONE * (1.0 if left > 1.2 else 0.65 + 0.35 * absf(sin(_time * 14.0)))
				if at != _heard:
					BlockEffects.sound(self, to, StoneSong.ring(at % 5), 2.0)
			_heard = at
		"ember":
			_spark.visible = false
			var open: Array = sync.wheels.get(_hold.id, [0.0, 0.0, 0.0])
			for k in _things.size():
				var left := 1.0 if done else clampf(float(open[k]) / LampTrials.OPEN_FOR, 0.0, 1.0)
				_things[k].get_node("Wheel").rotation.z = lerp_angle(_things[k].get_node("Wheel").rotation.z, left * TAU * 0.9, 1.0 - exp(-delta * 6.0))
				var f := _things[k].get_node("Fire") as Node3D
				f.visible = left > 0.0
				f.scale = Vector3.ONE * (0.6 + 1.1 * left) * (1.0 + 0.1 * sin(_time * 12.0 + k))
		_:
			_spark.visible = false
			(_things[0].get_node("Fire") as Node3D).scale = Vector3(1, 1.0 + 0.12 * sin(_time * 8.0), 1) * 2.0


## A flame goes before whoever carries one.
func _show_flames() -> void:
	var all: Dictionary = bodies.call() if bodies.is_valid() else {}
	for peer: int in _flames.keys():
		if not sync.flames.has(peer) or not is_instance_valid(all.get(peer)):
			(_flames[peer] as Node3D).queue_free()
			_flames.erase(peer)
	for peer: int in sync.flames:
		if not is_instance_valid(all.get(peer)):
			continue
		if not _flames.has(peer):
			_flames[peer] = _flame(BorerBody.LAMPLIGHT, 13.0)
			add_child(_flames[peer])
		var b := all[peer] as Node3D
		var n: Node3D = _flames[peer]
		n.global_position = b.global_position + b.global_basis * Vector3(-0.55, 1.1, -0.9)
		n.scale = Vector3.ONE * (0.45 + 0.55 * clampf(float(sync.flames[peer]) / LampTrials.BURNS_FOR, 0.0, 1.0)) * (1.0 + 0.07 * sin(_time * 11.0))


# --- The mouse ------------------------------------------------------------------------------------

## What the player here looks at: crystal, wheel or bowl i, -1 for the lamp, -2 for nothing.
func aimed() -> int:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or p.riding or _hold.is_empty() or sync.lit.has(_hold.id) or quiet.is_valid() and bool(quiet.call()):
		return -2
	var eye := p.head.global_position
	var look := -p.head.global_basis.z
	for i in _things.size():
		if _things[i].position.distance_to(p.global_position) < LampTrials.REACH and (_things[i].position + Vector3(0, 1.3, 0) - eye).normalized().dot(look) > 0.75:
			return i
	var lamp := Vector3(_hold.lamp) + Vector3.ONE * 0.5
	return -1 if lamp.distance_to(eye) < LampTrials.REACH and (lamp - eye).normalized().dot(look) > 0.85 else -2


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		return
	var i := aimed()
	if i < -1:
		return
	sync.request(_hold.id, i)
	if swing.is_valid():
		swing.call()
	if i >= 0:
		BlockEffects.sound(self, _things[i].position + Vector3(0, 1.3, 0), CombatSfx.pick("parry") if _hold.kind != "ember" else CombatSfx.pick("step"), 0.0)
	get_viewport().set_input_as_handled()
