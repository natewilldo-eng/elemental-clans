class_name StormKitesView
extends Node3D
## S23-4: the Stormwright over the Eye as you see and hear him (WrightSync.fight): his storm kite, the iron kites that turn red before they dive,
## the flares, what he calls out, and how he gets away in the end; and right click, which fires a flare (from a plane, or looking up).

const HIS_COLOUR := Color(0.66, 0.86, 1.0)
const HEARD := 260.0
const IRON := Color("#565864")
const CLOTH := Color("#3b4257")
const RED := Color(1.0, 0.28, 0.16)

var sync: WrightSync
var me: Callable
var swing: Callable
## Callable() -> bool: the player here is busy with something else (a panel, sleeping).
var kept: Callable

var _his_kite: Node3D
var _irons: Array[Node3D] = []
var _eyes: Array[StandardMaterial3D] = []
var _ways: Array[MeshInstance3D] = []
var _flares: Array[Node3D] = []
var _hum: AudioStreamPlayer3D
var _layer := CanvasLayer.new()
var _his := Label.new()
var _hint := Label.new()
var _his_left := 0.0
var _hint_left := 0.0
var _were: Array[int] = [0, 0, 0, 0, 0]
var _said := 0
var _modes: Array[String] = []
var _time := 0.0
var _flees: Node3D
var _flees_t := 0.0


func setup(p_sync: WrightSync) -> void:
	sync = p_sync
	_layer.layer = 4
	add_child(_layer)
	for l: Label in [_his, _hint]:
		HeartView._words_look(l)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_layer.add_child(l)
		l.visible = false
	_his.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_his.offset_top = 216
	_his.add_theme_color_override("font_color", HIS_COLOUR)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)
	sync.told.connect(says)


func _process(delta: float) -> void:
	_time += delta
	_his_left -= delta
	_his.visible = _his_left > 0.0
	_flee(delta)
	var f := sync.fight
	if f == null:
		_put_away()
		return
	if _his_kite == null:
		_make(f)
	_move(f, delta)
	_watch(f)
	_hint_left -= delta
	_hint.visible = _hint_left > 0.0 and can_be_there() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _hint.visible:
		_hint.text = Strings.t("storm.hint.fire")


# --- What they are made of --------------------------------------------------------------------------

static func _part(parts: Array) -> MeshInstance3D:
	var out := JeepBody._mesh(PetShape.mesh(parts), JeepBody._paint(), true)
	out.visibility_range_end = 0.0  # (seen from far off)
	return out


## His own: a wide dark kite with yellow bolts sewn on it and a long tail; he hangs under it.
static func make_kite() -> Node3D:
	var out := Node3D.new()
	var parts: Array = [PetShape.box(Vector3(0.14, 0.14, 4.6), Vector3(0, 2.3, 0.2), Color("#7a5a35"))]
	for i in 7:  # (its cloth, in steps from the middle out)
		var x := 0.62 * i
		var deep := 4.0 - 0.5 * i
		for side: float in ([1.0] if i == 0 else [-1.0, 1.0]):
			parts.append(PetShape.box(Vector3(0.64, 0.07, deep), Vector3(side * x, 2.25 + 0.05 * i, 0.12 * i), CLOTH.lightened(0.05 * (i % 2))))
	for side: float in [-1.0, 1.0]:
		parts.append(PetShape.box(Vector3(0.35, 0.09, 1.3), Vector3(side * 1.55, 2.33, -0.4), Color("#f2c84b")))
		parts.append(PetShape.box(Vector3(0.35, 0.09, 1.3), Vector3(side * 1.9, 2.36, 0.5), Color("#f2c84b")))
		parts.append(PetShape.box(Vector3(0.07, 1.1, 0.07), Vector3(side * 0.42, 1.75, 0), Color("#b98a42")))
	for i in 5:
		parts.append(PetShape.box(Vector3(0.5 - 0.05 * i, 0.06, 0.35), Vector3(0.15 * sin(i * 2.0), 2.2, 2.9 + 0.75 * i), Color("#a8432f") if i % 2 == 0 else Color("#d8c9a4")))
	parts.append(PetShape.box(Vector3(1.1, 0.07, 0.07), Vector3(0, 1.2, -0.3), Color("#b98a42")))
	out.add_child(_part(parts))
	var man := GaleBody.make_man()
	man.position.y = -0.55
	out.add_child(man)
	out.scale = Vector3.ONE * 1.25
	return out


## An iron one: a dart of plates with a lamp in its nose. Its nose is -Z.
static func make_iron(eye: StandardMaterial3D) -> Node3D:
	var out := Node3D.new()
	if _iron_mesh == null:
		_iron_mesh = PetShape.mesh(_iron_parts())
	var body := JeepBody._mesh(_iron_mesh, JeepBody._paint(), true)
	body.visibility_range_end = 0.0
	out.add_child(body)
	var lamp := BaronView._ball(Vector3.ONE * 0.5, Color(0.95, 0.8, 0.45), 2.0)
	lamp.material_override = eye
	lamp.position = Vector3(0, 0, -1.6)
	out.add_child(lamp)
	return out


static var _iron_mesh: Mesh  # (they are all alike)


static func _iron_parts() -> Array:
	var parts: Array = [PetShape.box(Vector3(0.36, 0.36, 3.0), Vector3.ZERO, IRON), PetShape.box(Vector3(0.08, 0.9, 0.9), Vector3(0, 0.5, 1.2), Color("#8f3d2c"))]
	for i in 5:
		for side: float in [-1.0, 1.0]:
			parts.append(PetShape.box(Vector3(0.42, 0.08, 1.9 - 0.32 * i), Vector3(side * (0.36 + 0.4 * i), 0.06 * i, 0.35 + 0.17 * i), IRON.lightened(0.06 * (i % 2 + 1))))
	return parts


func _make(f: StormKites) -> void:
	_his_kite = make_kite()
	add_child(_his_kite)
	_his_kite.position = sync.center() + f.kite
	for i in StormKites.IRONS_MOST:
		var eye := StandardMaterial3D.new()
		eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		eye.albedo_color = Color(0.95, 0.8, 0.45)
		_eyes.append(eye)
		var one := make_iron(eye)
		one.visible = false
		add_child(one)
		_irons.append(one)
		var line := MeshInstance3D.new()  # (where it is going to dive)
		var rod := BoxMesh.new()
		rod.size = Vector3(0.16, 0.16, 1.0)
		line.mesh = rod
		var red := StandardMaterial3D.new()
		red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		red.albedo_color = Color(RED, 0.5)
		line.material_override = red
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		line.visible = false
		add_child(line)
		_ways.append(line)
		_modes.append("")
	for i in SkyBaron.FLARES:
		var fl := BaronView._ball(Vector3.ONE * 0.75, Color(1.0, 0.82, 0.45), 6.0)
		(fl.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fl.visible = false
		add_child(fl)
		_flares.append(fl)
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = JeepBody.hum()
	_hum.pitch_scale = 0.8
	_hum.max_distance = HEARD
	_hum.unit_size = 14.0
	_hum.volume_db = -8.0
	_his_kite.add_child(_hum)
	_hum.play()
	_were = f.counts.duplicate()
	_hint_left = 16.0


func _put_away() -> void:
	_hint.visible = false
	if _his_kite == null:
		return
	for n: Node in [_his_kite] + _irons + _ways + _flares:
		n.queue_free()
	_his_kite = null
	_irons.clear()
	_eyes.clear()
	_ways.clear()
	_modes.clear()
	_flares.clear()


# --- How they move ----------------------------------------------------------------------------------

func _move(f: StormKites, delta: float) -> void:
	var c := sync.center()
	var soft := 1.0 - exp(-delta * 9.0)
	var before := _his_kite.position
	var at := c + f.kite
	_his_kite.position = at if before.distance_to(at) > 25.0 else before.lerp(at, soft)
	var moved := _his_kite.position - before
	if Vector2(moved.x, moved.z).length() > 0.005 and moved.length() < 5.0:
		_his_kite.rotation.y = lerp_angle(_his_kite.rotation.y, atan2(-moved.x, -moved.z), 1.0 - exp(-delta * 3.0))
	_his_kite.rotation.z = _time * 7.0 if f.act == "sink" else sin(_time * (9.0 if f.act == "chase" and f.nerve < 0.4 else 2.0)) * 0.16
	for i in _irons.size():
		var n := _irons[i]
		n.visible = i < f.irons.size()
		_ways[i].visible = false
		if not n.visible:
			_modes[i] = ""
			continue
		var one := f.irons[i]
		var to: Vector3 = c + one.pos
		var dir: Vector3 = one.dir
		var on := n.position + (dir * StormKites.DIVES * delta if one.mode == "dive" else Vector3.ZERO)
		n.position = to if _modes[i] == "" or on.distance_to(to) > 12.0 else on.lerp(to, soft)
		if dir.length() > 0.5 and absf(dir.y) < 0.99:
			n.basis = n.basis.orthonormalized().slerp(Basis.looking_at(dir), soft)
		var hot: bool = one.mode in ["warn", "dive"]
		_eyes[i].albedo_color = _eyes[i].albedo_color.lerp(RED if hot else Color(0.95, 0.8, 0.45), 1.0 - exp(-delta * 14.0))
		if one.mode == "warn":
			n.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.05
			_ways[i].visible = true
			var long := 60.0
			_ways[i].transform = Transform3D(n.basis.orthonormalized() * Basis.from_scale(Vector3(1, 1, long)), n.position - n.basis.orthonormalized().z * (long / 2.0 + 2.0))
		if one.mode != _modes[i]:
			if one.mode == "warn":
				BlockEffects.sound(self, n.position, CombatSfx.pick("charge"), 4.0)
			elif one.mode == "dive":
				BlockEffects.sound(self, n.position, CombatSfx.pick("warn"), 6.0)
			_modes[i] = one.mode
	for i in _flares.size():
		var fl := _flares[i]
		if i >= f.flares.size():
			fl.visible = false
			continue
		var to: Vector3 = c + f.flares[i].pos
		var on: Vector3 = fl.position + f.flares[i].dir * SkyBaron.FLARE_FLIES * delta
		fl.position = to if not fl.visible or on.distance_to(to) > 9.0 else on.lerp(to, 0.25)
		fl.visible = true


func _watch(f: StormKites) -> void:
	var at := sync.center() + f.hit_at
	if f.counts[0] > _were[0]:
		BlockEffects.burst(self, at, Color(1.0, 0.66, 0.25), 26, 7.0, 0.5)
		BlockEffects.sound(self, at, CombatSfx.pick("strike"), 6.0)
	if f.counts[1] > _were[1]:
		BlockEffects.burst(self, at, Color(0.7, 0.72, 0.8), 8, 4.0, 0.2)
		BlockEffects.sound(self, at, CombatSfx.pick("glance"), 4.0)
		if _said % 4 == 0:
			says("shut")
		_said += 1
	if f.counts[2] > _were[2]:
		BlockEffects.burst(self, at, IRON.lightened(0.2), 40, 9.0, 0.3)
		BlockEffects.sound(self, at, CombatSfx.pick("shatter"), 8.0)
	if f.counts[3] > _were[3] and _said % 3 == 0:
		says("got")
	_were = f.counts.duplicate()


## What he calls out, for whoever is there.
func says(what: String) -> void:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or p.global_position.distance_to(sync.center()) > HEARD:
		return
	_his.text = Strings.t("storm.he.%s" % what)
	_his_left = 5.5
	if what == "beaten":
		_run_off()


## In the end: out of the wreck of his machine he goes up on a small red kite, shaking his fist, and is gone.
func _run_off() -> void:
	if _flees != null:
		_flees.queue_free()
	_flees = GaleBody.make_man()
	_flees.add_child(_part([PetShape.box(Vector3(2.4, 0.07, 1.2), Vector3(0, 2.7, 0), Color("#a8432f")), PetShape.box(Vector3(0.07, 1.1, 0.07), Vector3(-0.3, 2.2, 0), Color("#7a5a35")), PetShape.box(Vector3(0.07, 1.1, 0.07), Vector3(0.3, 2.2, 0), Color("#7a5a35"))]))
	add_child(_flees)
	var from := sync.center() + Vector3(9, 1, 9)
	for f: Dictionary in sync.combat.shown.values():
		if f.kind == GaleWalker.KIND:
			from = f.pos
	_flees.position = from + Vector3(0, 1.5, 0)
	_flees_t = 0.0


func _flee(delta: float) -> void:
	if _flees == null:
		return
	_flees_t += delta
	var away := Vector3(StormIsles.way(sync.storm.world_seed).x, 0, StormIsles.way(sync.storm.world_seed).y)
	_flees.position += (Vector3.UP * 5.0 + away * _flees_t * 1.6) * delta
	_flees.rotation = Vector3(0, atan2(-away.x, -away.z), sin(_flees_t * 3.0) * 0.25)
	if _flees_t > 16.0:
		_flees.queue_free()
		_flees = null


# --- The mouse --------------------------------------------------------------------------------------

func can_be_there() -> bool:
	var f := sync.fight
	var p: PlayerController = me.call() if me.is_valid() else null
	return f != null and p != null and f.over == "" and f.act in ["come", "fight", "chase"] and not (kept.is_valid() and kept.call()) and p.global_position.distance_to(sync.center()) < WrightSync.SEEN


## True if right click fires now: from a plane always; on foot only while looking up.
func can_fire() -> bool:
	if not can_be_there():
		return false
	return sync.planes != null and sync.planes.is_riding(sync.local_peer) or (-(me.call() as PlayerController).head.global_basis.z).y > 0.1


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) or not can_fire():
		return
	var p: PlayerController = me.call()
	var dir := -p.head.global_basis.z
	sync.request_fire(p.head.global_position + dir * 1.5, dir)
	BlockEffects.sound(self, p.head.global_position + dir, CombatSfx.pick("loose"), -4.0)
	if swing.is_valid():
		swing.call()
	get_viewport().set_input_as_handled()
