class_name AirfieldView
extends Node3D
## S20-3: Larkfield as you see and hear it (AirfieldSync): the golden grass that turns green again job by job, the kites and their wires, the
## winches, the flags, the drums and the brakes; and the mouse at them: right click, held for a winch or a brake. Only looks, and asking.

## The whole of it is drawn this near.
const DRAWN := 260.0
const HOLDS := 0.15
## What a flag looks like: [cloth, mark, which mark].
static var FLAGS: Array[Array] = [
	[Color("#c8372d"), Color("#f4eee0"), "square"], [Color("#2f5fa8"), Color("#f4eee0"), "cross"], [Color("#e3b23c"), Color("#2b2622"), "half"],
	[Color("#f1ece0"), Color("#c8372d"), "stripe"], [Color("#3f8a4c"), Color("#f1ece0"), "stripes"], [Color("#6a4596"), Color("#f0cf6a"), "corner"],
]
const KITE := Color("#24232b")
const KITE_MARK := Color("#7d2230")
const GOLD := Color(0.8, 0.62, 0.25)

var sync: AirfieldSync
## Callable() -> PlayerController of this peer, or null; Callable(): the player's arm swings.
var me: Callable
var swing: Callable
var far_land: FarLand

var _built := false
var _root := Node3D.new()
var _wheels: Array[Node3D] = []
var _drums: Array[Node3D] = []
var _signs: Array[MeshInstance3D] = []
var _shown: Array[int] = [-1, -1, -1, -1]
var _flags: Array[Node3D] = []
var _levers: Array[Node3D] = []
var _pins: Array[Node3D] = []
var _kites: Array[Node3D] = []
var _wires: Array[MeshInstance3D] = []
var _loose: Array[float] = [0.0, 0.0, 0.0]  # how far each kite has drifted off (seconds)
var _lamps: StandardMaterial3D
var _gold := 1.0
var _sent: Array = []
var _time := 0.0
var _holding := ""
var _hold_in := 0.0
var _heard := {"wound": [0.0, 0.0], "blows": [0, 0, 0], "drums": [0, 0, 0, 0]}
var _layer := CanvasLayer.new()
var _hint := Label.new()
var _voices: Array[AudioStreamPlayer3D] = []
static var _click: AudioStreamWAV


func setup(p_sync: AirfieldSync) -> void:
	sync = p_sync
	_layer.layer = 4
	add_child(_layer)
	HeartView._words_look(_hint)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_layer.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.visible = false
	add_child(_root)
	_gold = gold_left()


## How much of the gold is left: 1 to 0.
func gold_left() -> float:
	return 0.0 if sync.won else 1.0 - 0.27 * sync.jobs.size()


func _process(delta: float) -> void:
	_time += delta
	if sync == null or sync.field.is_empty():
		return
	if not _built:
		_built = true
		_gold = gold_left()
		for n in Airfield.ANCHORS:
			_loose[n] = 60.0 if sync.freed.has(n) else 0.0
		_build()
	_gold = move_toward(_gold, gold_left(), delta * 0.09)
	_color_land()
	var p: PlayerController = me.call() if me.is_valid() else null
	var c: Vector2 = sync.field.center
	_root.visible = p != null and Vector2(p.global_position.x, p.global_position.z).distance_to(c) < DRAWN
	if not _root.visible:
		_hint.visible = false
		_holding = ""
		return
	_move(delta)
	_hold(delta)
	_say_hint()


# --- What it is made of -------------------------------------------------------------------------------

static func flag(kind: int, size: Vector2) -> ArrayMesh:
	var f: Array = FLAGS[posmod(kind, FLAGS.size())]
	var cloth: Color = f[0]
	var mark: Color = f[1]
	var w := size.x
	var h := size.y
	var parts: Array = [PetShape.box(Vector3(w, h, 0.05), Vector3.ZERO, cloth)]
	match str(f[2]):
		"square":
			parts.append(PetShape.box(Vector3(w * 0.34, h * 0.44, 0.09), Vector3.ZERO, mark))
		"cross":
			parts.append(PetShape.box(Vector3(w, h * 0.2, 0.08), Vector3.ZERO, mark))
			parts.append(PetShape.box(Vector3(w * 0.14, h, 0.08), Vector3.ZERO, mark))
		"half":
			parts.append(PetShape.box(Vector3(w * 0.5, h, 0.08), Vector3(w * 0.25, 0, 0), mark))
		"stripe":
			parts.append(PetShape.box(Vector3(w, h * 0.34, 0.08), Vector3.ZERO, mark))
		"stripes":
			for x: float in [-0.3, 0.0, 0.3]:
				parts.append(PetShape.box(Vector3(w * 0.13, h, 0.08), Vector3(w * x, 0, 0), mark))
		"corner":
			parts.append(PetShape.box(Vector3(w * 0.5, h * 0.5, 0.08), Vector3(-w * 0.25, h * 0.25, 0), mark))
	return PetShape.mesh(parts)


static func _part(boxes: Array) -> MeshInstance3D:
	return JeepBody._mesh(PetShape.mesh(boxes), JeepBody._paint(), true)


static func _rod(radius: float, color: Color) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = 1.0
	c.radial_segments = 8
	c.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	var out := MeshInstance3D.new()
	out.mesh = c
	out.material_override = m
	return out


func _put(n: Node3D, at: Vector3, yaw := 0.0) -> Node3D:
	_root.add_child(n)
	n.position = at
	n.rotation.y = yaw
	return n


func _build() -> void:
	var f := sync.field
	var wood := Color("#7a5535")
	var iron := Color("#4a4b52")
	var front := sync._front()
	var out_yaw := atan2(front.x, front.z)
	for side: String in ["winch_left", "winch_right"]:
		var at: Vector3 = sync.device(side)
		_put(_part([PetShape.box(Vector3(0.16, 1.1, 0.5), Vector3(-0.42, -0.45, 0), wood), PetShape.box(Vector3(0.16, 1.1, 0.5), Vector3(0.42, -0.45, 0), wood),
			PetShape.box(Vector3(0.8, 0.12, 0.12), Vector3(0, 0, 0), iron)]), at, out_yaw)
		var wheel := _part([PetShape.box(Vector3(0.5, 0.42, 0.42), Vector3.ZERO, Color("#b59a6a")), PetShape.box(Vector3(0.1, 1.1, 0.12), Vector3(0.56, 0, 0), wood), PetShape.box(Vector3(0.1, 0.12, 1.1), Vector3(0.56, 0, 0), wood),
			PetShape.box(Vector3(0.3, 0.1, 0.1), Vector3(0.72, 0.5, 0), iron)])
		_wheels.append(_put(wheel, at, out_yaw))
	# The drums in the hut look at whoever comes in.
	var hut := Airfield.out(Vector2i.ZERO, sync.turn, 0, -1)
	var hut_yaw := atan2(float(hut.x), float(hut.y))
	for n in Airfield.DRUMS:
		var at: Vector3 = sync.device("drum_%d" % n)
		_put(_part([PetShape.box(Vector3(0.12, 1.5, 0.12), Vector3(-0.55, -0.15, 0), wood), PetShape.box(Vector3(0.12, 1.5, 0.12), Vector3(0.55, -0.15, 0), wood), PetShape.box(Vector3(1.2, 0.1, 0.1), Vector3.ZERO, iron)]), at, hut_yaw)
		var drum := _put(_part([PetShape.box(Vector3(0.95, 0.72, 0.5), Vector3.ZERO, Color("#cbb68b"))]), at, hut_yaw)
		var sign_at := MeshInstance3D.new()
		sign_at.material_override = JeepBody._paint()
		sign_at.position = Vector3(0, 0, 0.29)
		drum.add_child(sign_at)
		_drums.append(drum)
		_signs.append(sign_at)
	var signs := Airfield.flags(sync.world_seed)
	var mast := Airfield.spot(f, "mast", "flags")
	var to_tower := Airfield.spot(f, "tower", "top") - mast
	for n in Airfield.DRUMS:  # (the first at the top, as the drums go from left to right)
		var pole := _put(Node3D.new(), mast + Vector3(0, 8.6 - n * 2.6, 0), atan2(to_tower.x, to_tower.z))
		var paint := JeepBody._paint()
		paint.disable_fog = true  # (their colours are what matters, read from the tower across the field)
		var cloth := JeepBody._mesh(flag(signs[n], Vector2(4.2, 2.3)), paint, true)
		cloth.position = Vector3(2.3, 0, 0.1)
		pole.add_child(cloth)
		_flags.append(pole)
	for n in Airfield.ANCHORS:
		var brake: Vector3 = sync.device("brake_%d" % n)
		_put(_part([PetShape.box(Vector3(0.6, 0.6, 0.6), Vector3(0, -0.4, 0), iron)]), brake)
		_levers.append(_put(_part([PetShape.box(Vector3(0.12, 1.1, 0.12), Vector3(0, 0.45, 0), wood), PetShape.box(Vector3(0.22, 0.22, 0.22), Vector3(0, 1.0, 0), KITE_MARK)]), brake + Vector3(0, -0.2, 0)))
		var pin: Vector3 = sync.device("pin_%d" % n)
		_put(_part([PetShape.box(Vector3(0.8, 0.5, 0.8), Vector3(0, -0.45, 0), iron)]), pin)
		_pins.append(_put(_part([PetShape.box(Vector3(0.24, 1.0, 0.24), Vector3(0, 0.1, 0), Color("#a9a9b4")), PetShape.box(Vector3(0.5, 0.14, 0.5), Vector3(0, 0.6, 0), Color("#a9a9b4"))]), pin))
		_kites.append(_put(_part(_kite()), kite_home(n)))
		_wires.append(_put(_rod(0.05, KITE), Vector3.ZERO) as MeshInstance3D)
	_lamps = JeepBody._paint()
	_lamps.emission = Color(1.0, 0.72, 0.35)
	for m in (f.pieces.strip as StructurePlacer.Placement).structure.markers:
		if m.type == "strip_lamp":
			var at := Vector3((f.pieces.strip as StructurePlacer.Placement).to_world(m.pos)) + Vector3(0.5, 0, 0.5)
			_put(JeepBody._mesh(PetShape.mesh([PetShape.box(Vector3(0.12, 0.5, 0.12), Vector3(0, 0.25, 0), iron), PetShape.box(Vector3(0.3, 0.3, 0.3), Vector3(0, 0.6, 0), Color("#e8d6a8"))]), _lamps), at)


## A box kite, as wide as a house.
static func _kite() -> Array:
	var out: Array = []
	for z: float in [-2.6, 2.6]:
		out.append(PetShape.box(Vector3(6.0, 0.12, 2.0), Vector3(0, 1.4, z), KITE))
		out.append(PetShape.box(Vector3(6.0, 0.12, 2.0), Vector3(0, -1.4, z), KITE))
		for x: float in [-3.0, 3.0]:
			out.append(PetShape.box(Vector3(0.12, 2.8, 2.0), Vector3(x, 0, z), KITE_MARK))
	for x: float in [-3.0, 3.0]:
		for y: float in [-1.4, 1.4]:
			out.append(PetShape.box(Vector3(0.16, 0.16, 7.4), Vector3(x, y, 0), Color("#5c4631")))
	return out


## Where kite `n` hangs: over the strip.
func kite_home(n: int) -> Vector3:
	var along: int = [-4, -30, 26][n]
	var c := Airfield.out(sync.at, sync.turn, along, -1)
	return Vector3(c.x + 0.5, float(sync.field.y) + Airfield.KITES + n * 1.5, c.y + 0.5)


# --- How it moves -------------------------------------------------------------------------------------

func _move(delta: float) -> void:
	for i in _wheels.size():
		_wheels[i].rotation.x = -(1.0 if sync.jobs.has("door") else sync.wound[i]) * TAU * 3.0
		var was: float = _heard.wound[i]
		if absf(sync.wound[i] - was) >= 0.045:
			_heard.wound[i] = sync.wound[i]
			_sound(sync.device(AirfieldSync.DEVICES[i]), 1.0 if sync.wound[i] > was else 0.6, -8.0)
	for n in _drums.size():
		var kind: int = Airfield.flags(sync.world_seed)[n] if sync.jobs.has("mast") else sync.drums[n]
		if _shown[n] != kind:
			if _shown[n] >= 0:
				_sound(sync.device("drum_%d" % n), 0.8, -4.0)
				_drums[n].rotation.x = 0.7
			_shown[n] = kind
			_signs[n].mesh = flag(kind, Vector2(0.8, 0.52))
		_drums[n].rotation.x = move_toward(_drums[n].rotation.x, 0.0, delta * 3.0)
	for n in _flags.size():
		(_flags[n].get_child(0) as Node3D).rotation = Vector3(0, sin(_time * 2.1 + n) * 0.14, sin(_time * 2.7 + n * 1.7) * 0.05)
	for n in _kites.size():
		var gone := sync.freed.has(n)
		var held: bool = sync.held.has("brake_%d" % n) or sync.brakes[n] > 0.0
		_levers[n].rotation.z = lerp_angle(_levers[n].rotation.z, 0.9 if held or gone else -0.5, minf(1.0, delta * 8.0))
		if int(_heard.blows[n]) != sync.blows[n]:
			_heard.blows[n] = sync.blows[n]
			_sound(sync.device("pin_%d" % n), 1.5, 0.0)
		var deep := 1.0 if gone else float(sync.blows[n]) / Airfield.BLOWS
		_pins[n].position.y = (sync.device("pin_%d" % n) as Vector3).y - deep * 0.55
		_kites[n].visible = _loose[n] < 14.0
		_wires[n].visible = _loose[n] < 1.4
		if gone:
			_loose[n] = minf(_loose[n] + delta, 60.0)
		var home := kite_home(n)
		var sway := Vector3(sin(_time * 0.5 + n * 2.0) * 1.6, sin(_time * 0.8 + n) * 0.7, cos(_time * 0.43 + n) * 1.3)
		var off := _loose[n]
		_kites[n].position = home + sway + Vector3(off * off * 0.9, off * 2.2 - off * off * 0.12, off * 3.0)
		_kites[n].rotation = Vector3(0.32 + sin(_time * 0.7 + n) * 0.08 + off * 0.35, 0.4 * n + sin(_time * 0.3) * 0.15 + off * 0.5, sin(_time * 0.6 + n) * 0.1 + off * 0.2)
		if _wires[n].visible:
			_stretch(_wires[n], sync.device("pin_%d" % n), _kites[n].position + Vector3(0, -1.4, 0))
	var lit := sync.is_ready()
	_lamps.emission_enabled = lit
	_lamps.emission_energy_multiplier = 1.6


static func _stretch(rod: Node3D, a: Vector3, b: Vector3) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	rod.transform = Transform3D(Basis(side, up * a.distance_to(b), side.cross(up)), (a + b) * 0.5)


## The gold goes from the middle of the field outward in all of its grass at once (block shader, far land).
func _color_land() -> void:
	var c: Vector2 = sync.field.center
	var now := [BlockLibrary.last_materials.size(), snappedf(_gold, 0.01)]
	if now == _sent:
		return
	_sent = now
	var to := Vector4(c.x, c.y, Airfield.RADIUS, now[1])
	for m in BlockLibrary.last_materials:
		m.set_shader_parameter("golden", to)
	if far_land != null:
		far_land._mat.set_shader_parameter("golden", to)


# --- The mouse ----------------------------------------------------------------------------------------

## The device in reach that the player here looks at, or "".
func aimed() -> String:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or sync.field.is_empty() or sync.planes != null and sync.planes.is_riding(p.get_multiplayer_authority()):
		return ""
	var eye := p.head.global_position
	var way := -p.head.global_basis.z
	var best := ""
	var most := 0.78
	for what in AirfieldSync.DEVICES:
		if not sync.in_use(what):
			continue
		var to: Vector3 = sync.device(what) - eye
		if to.length() <= AirfieldSync.REACH and to.normalized().dot(way) > most:
			most = to.normalized().dot(way)
			best = what
	return best


func _hold(delta: float) -> void:
	if _holding == "":
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or aimed() != _holding:
		_holding = ""
		return
	_hold_in -= delta
	if _hold_in <= 0.0:
		_hold_in = HOLDS
		sync.hold(_holding)


func _say_hint() -> void:
	var what := aimed()
	var key := ""
	if what.begins_with("winch"):
		key = "airfield.hint.winch_held" if _holding == what else "airfield.hint.winch"
	elif what.begins_with("drum"):
		key = "airfield.hint.drum"
	elif what.begins_with("brake"):
		key = "airfield.hint.brake_held" if _holding == what else "airfield.hint.brake"
	elif what.begins_with("pin"):
		key = "airfield.hint.pin" if sync.brakes[int(what.right(1))] > 0.0 else "airfield.hint.pin_tight"
	_hint.visible = key != "" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if key != "":
		_hint.text = Strings.t(key)


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) or not _built or not _root.visible:
		return
	var what := aimed()
	if what == "":
		return
	if what.begins_with("winch") or what.begins_with("brake"):
		if event.button_index != MOUSE_BUTTON_RIGHT:
			return
		_holding = what
		_hold_in = 0.0
	else:
		sync.use(what)
		if swing.is_valid():
			swing.call()
	get_viewport().set_input_as_handled()


## S20-6: a handful of letters flutters down round `at`.
func letters_at(at: Vector3) -> void:
	var paper := BlockEffects.burst(self, at, Color("#fbf5e6"), 46, 3.5, 0.24, 5.0)
	paper.gravity = Vector3(0, -2.6, 0)
	paper.lifetime = 5.0
	paper.explosiveness = 0.5
	_sound(at, 0.7, -2.0)


# --- Sound --------------------------------------------------------------------------------------------

func _sound(at: Vector3, pitch: float, loud: float) -> void:
	if _click == null:
		_click = _make_click()
	if _voices.is_empty():
		for i in 4:
			var v := AudioStreamPlayer3D.new()
			v.stream = _click
			v.max_distance = 40.0
			v.unit_size = 5.0
			add_child(v)
			_voices.append(v)
	var voice: AudioStreamPlayer3D = _voices.pop_front()
	_voices.append(voice)
	voice.position = at
	voice.pitch_scale = pitch * randf_range(0.95, 1.05)
	voice.volume_db = loud
	voice.play()


## A short wooden clack.
static func _make_click() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	var n := int(rate * 0.12)
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var low := 0.0
	for i in n:
		var t := float(i) / rate
		low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.3)
		data.encode_s16(i * 2, int(clampf((low * 0.8 * exp(-t * 90.0) + sin(TAU * 410.0 * t) * 0.35 * exp(-t * 45.0)), -1.0, 1.0) * 24000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = rate
	out.data = data
	return out
