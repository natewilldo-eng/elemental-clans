class_name GledeView
extends Node3D
## S28-4: the Lampeater's hall (GledeSync) besides himself (GledeBody, drawn by CombatView): the cloth over his false sun, the six lamps on the standing stones, the sun
## that hangs over the middle in the dark, his hook as it flies, what he says, how he goes; and right click. Only looks.

const HEARD := 90.0
const SEEN := 110.0
const CLOTH := Color("#5b4a5e")

var sync: GledeSync
var me: Callable
var swing: Callable
## Callable(text): something is said to the player here.
var tell: Callable

var _mid := Vector3.ZERO
var _heap := Node3D.new()
var _heap_light: OmniLight3D
var _flames: Array[MeshInstance3D] = []
var _lights: Array[OmniLight3D] = []
var _sun := Node3D.new()
var _sun_mat: StandardMaterial3D
var _sun_light: OmniLight3D
var _sun_high := 0.0
var _flash := 0.0
var _line := MeshInstance3D.new()
var _line_mat := StandardMaterial3D.new()
var _chain := MeshInstance3D.new()
var _stands: GledeBody
var _leaves_t := -1.0
var _wenna: PersonFigure
var _says_next := 0
var _last_at := Vector3.INF
var _time := 0.0
var _layer := CanvasLayer.new()
var _his := Label.new()
var _his_left := 0.0
var _hint := Label.new()
var _white := ColorRect.new()


func setup(p_sync: GledeSync) -> void:
	sync = p_sync
	if not sync.exists():
		set_process(false)
		set_process_input(false)
		return
	_mid = GledeSync.middle(sync.world_seed)
	_layer.layer = 4
	add_child(_layer)
	_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_white.color = Color(1.0, 0.93, 0.75, 0.0)
	_layer.add_child(_white)
	for l: Label in [_his, _hint]:
		HeartView._words_look(l)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_layer.add_child(l)
		l.visible = false
	_his.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_his.offset_top = 215
	_his.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_his.custom_minimum_size.x = 640
	_his.offset_left = -320
	_his.offset_right = 320
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)
	_build_heap()
	_build_lamps()
	_build_sun()
	_wenna = PersonFigure.new()
	_wenna.build({"figure": "woman", "style": "bun", "outfit": "coat", "skin": Color("#c48f6d"), "hair": Color("#d8d5cf"), "eyes": Color("#4b6a7a"), "tunic": Color("#8a5a2e"), "trousers": Color("#45506a"), "boots": Color("#4a3322")})
	_wenna.position = _mid + Vector3(3.6, 0, 3.0)
	_wenna.visible = false
	add_child(_wenna)
	sync.told.connect(_says)
	sync.lamp_changed.connect(_on_lamp)


static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, kind, top, bottom)


## What stands in the middle: a great round thing under a cloth, with light at its hem; empty lamps lie all about it.
func _build_heap() -> void:
	_heap.position = _mid
	add_child(_heap)
	var folds: Array = [_s(Vector3(3.7, 3.5, 3.7), Vector3(0, 1.45, 0), CLOTH), _s(Vector3(4.4, 1.5, 4.4), Vector3(0, 0.35, 0), CLOTH.darkened(0.08), Vector3.ZERO, SoftShape.BALL, 0.9, 1.0)]
	for k in 12:
		var a := TAU * k / 12.0
		folds.append(_s(Vector3(0.62, 2.6, 0.5), Vector3(cos(a) * 1.72, 0.85, sin(a) * 1.72), CLOTH.lightened(0.05 * (k % 2)), Vector3(sin(a) * 0.28, -a, -cos(a) * 0.28), SoftShape.PILL, 0.5, 1.0))
	for k in 18:  # (rope round it)
		var a := TAU * k / 18.0
		folds.append(_s(Vector3(0.8, 0.12, 0.12), Vector3(cos(a) * 1.88, 1.5, sin(a) * 1.88), Color("#b79a68"), Vector3(0, -a + PI / 2.0, 0.05), SoftShape.PILL))
	_heap.add_child(BorerBody._cloth(folds))
	var rim := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 2.1
	ring.outer_radius = 2.22
	rim.mesh = ring
	rim.material_override = DuneView._bright(GledeBody.GLOW, 1.6)
	rim.position.y = 0.06
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heap.add_child(rim)
	var old: Array = []
	for k in 15:
		var a := k * 2.4
		var r := 3.0 + 0.9 * fmod(k * 0.618, 1.0) * 1.6
		var at := Vector3(cos(a) * r, 0.17, sin(a) * r)
		var turn := Vector3(0, a, PI / 2.0 if k % 3 > 0 else 0.0)
		old.append(_s(Vector3(0.34, 0.1, 0.34), at - Vector3(0, 0.12, 0) if k % 3 == 0 else at + Vector3(0.18, 0, 0), BorerBody.DARK_IRON, turn, SoftShape.BLOCK))
		old.append(_s(Vector3(0.26, 0.34, 0.26), at + (Vector3(0, 0.1, 0) if k % 3 == 0 else Vector3.ZERO), Color("#59616c"), turn, SoftShape.BALL))
		old.append(_s(Vector3(0.3, 0.12, 0.3), at + (Vector3(0, 0.32, 0) if k % 3 == 0 else Vector3(-0.2, 0, 0)), BorerBody.BRASS.darkened(0.3), turn, SoftShape.BLOCK, 0.6, 1.0))
	_heap.add_child(BorerBody._metal(old))
	_heap_light = DeepPlacesView._omni(GledeBody.GLOW, 13.0, 1.4)
	_heap_light.position.y = 0.9
	_heap.add_child(_heap_light)
	_heap.add_child(GiltView._box(Vector3(2.8, 3.0, 2.8), Vector3(0, 1.5, 0)))


func _build_lamps() -> void:
	for at in sync.stones:
		var n := Node3D.new()
		n.position = at + Vector3(0, DeepHolds.STONE_TALL, 0)
		add_child(n)
		var frame: Array = [_s(Vector3(0.9, 0.16, 0.9), Vector3(0, 0.08, 0), BorerBody.DARK_IRON, Vector3.ZERO, SoftShape.BLOCK), _s(Vector3(0.96, 0.3, 0.96), Vector3(0, 1.32, 0), BorerBody.BRASS, Vector3.ZERO, SoftShape.BLOCK, 0.35, 1.0), _s(Vector3.ONE * 0.2, Vector3(0, 1.52, 0), BorerBody.BRASS)]
		for k in 4:
			var a := TAU * (k + 0.5) / 4.0
			frame.append(_s(Vector3(0.08, 1.1, 0.08), Vector3(cos(a) * 0.5, 0.65, sin(a) * 0.5), BorerBody.BRASS, Vector3.ZERO, SoftShape.PILL))
		n.add_child(BorerBody._metal(frame))
		var flame := MeshInstance3D.new()
		flame.mesh = SoftShape.mesh([_s(Vector3(0.58, 0.95, 0.58), Vector3(0, 0.62, 0), Color.WHITE, Vector3.ZERO, SoftShape.BALL, 0.45, 1.0)])
		flame.material_override = DuneView._bright(BorerBody.LAMPLIGHT, 2.2)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(flame)
		_flames.append(flame)
		var light := DeepPlacesView._omni(BorerBody.LAMPLIGHT, 13.0, 0.0)
		light.position.y = 1.0
		n.add_child(light)
		_lights.append(light)


func _build_sun() -> void:
	_sun.visible = false
	add_child(_sun)
	_sun_mat = GledeBody.make_sun(_sun)
	_sun_light = DeepPlacesView._omni(GledeBody.GLOW, 46.0, 1.0)
	_sun_light.shadow_enabled = true  # (so that one sees where the stones shelter)
	_sun_light.omni_attenuation = 0.6
	_sun.add_child(_sun_light)
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var strip := BoxMesh.new()
	strip.size = Vector3(Lampeater.LINE * 2.0, 0.04, 1.0)
	_line.mesh = strip
	_line.material_override = _line_mat
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	var links: Array = []
	for k in 20:
		links.append(_s(Vector3(0.16, 0.05, 0.05), Vector3(0, 0, -0.025 - 0.05 * k), BorerBody.STEEL, Vector3(0, 0, PI / 2.0 * (k % 2)), SoftShape.PILL))
	_chain.mesh = SoftShape.mesh(links)
	var steel := StandardMaterial3D.new()
	steel.vertex_color_use_as_albedo = true
	steel.emission_enabled = true
	steel.emission = Color(0.5, 0.45, 0.35)
	_chain.material_override = steel
	add_child(_chain)


# --- What moves -----------------------------------------------------------------------------------

func _him() -> Dictionary:
	if sync.is_on():
		for s: Dictionary in sync.combat.shown.values():
			if s.kind in Lampeater.KINDS:
				return s
	return {}


func _process(delta: float) -> void:
	_time += delta
	_his_left -= delta
	_his.visible = _his_left > 0.0
	_his.modulate.a = clampf(_his_left * 2.0, 0.0, 1.0)
	_flash = maxf(_flash - delta * 1.6, 0.0)
	_white.color.a = 0.55 * _flash * _flash
	_white.visible = _flash > 0.0
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_to(_mid) < SEEN
	visible = near
	if not near:
		_hint.visible = false
		return
	var on := sync.is_on()
	var him := _him()
	if not him.is_empty() and him.kind == Lampeater.KIND:
		_last_at = him.pos
	_heap.visible = not on
	(_heap.get_child(_heap.get_child_count() - 1).get_child(0) as CollisionShape3D).disabled = on
	_heap_light.light_energy = 1.3 + 0.35 * sin(_time * 2.1)
	for i in _flames.size():
		var lit := sync.burn[i] if on and i < sync.burn.size() else sync.beaten and not on
		var size := move_toward(_flames[i].scale.y, 1.0 if lit else 0.001, delta * 4.0)
		_flames[i].scale = Vector3(size, size * (1.0 + 0.08 * sin(_time * 9.0 + i * 2.0)), size) if size > 0.01 else Vector3.ONE * 0.001
		_lights[i].light_energy = 2.0 * size
		_lights[i].visible = size > 0.02
	_wenna.visible = sync.beaten and not on and _leaves_t < 0.0
	if _wenna.visible and me.is_valid() and me.call() != null:
		var to := (me.call() as Node3D).global_position - _wenna.global_position
		_wenna.rotation.y = lerp_angle(_wenna.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-delta * 3.0))
	_show_sun(delta, him)
	_show_hook(him)
	_show_standing(delta, on)
	for b in sync.combat.get_tree().get_nodes_in_group("glede"):
		(b as GledeBody).full = 1.0 - sync.burn.count(true) / 6.0
	var what := aimed()
	_hint.visible = what != ""
	if what != "":
		_hint.text = Strings.t("glede.hint.%s" % what.get_slice(":", 0))


func _show_sun(delta: float, him: Dictionary) -> void:
	var dark: bool = not him.is_empty() and him.kind == Lampeater.KIND and int(sync.combat.waves.wave) == 2
	_sun.visible = dark
	if not dark:
		_sun_high = 0.0
		return
	var down: bool = him.act == "reel"
	_sun_high = move_toward(_sun_high, Lampeater.BALL if down else Lampeater.HANGS, delta * (16.0 if down else 4.0))
	var gather := clampf(float(him.t) / Lampeater.GATHERS, 0.0, 1.0) if him.act == "gather" else 0.0
	var out := CrystalFight._flat((him.pos as Vector3) - _mid)
	_sun.position = _mid + Vector3(0, _sun_high, 0) + (Vector3(2.8, 0, 0) if down and out.length() < 2.0 else Vector3.ZERO) + Vector3(sin(_time * 47.0), cos(_time * 41.0), 0) * 0.14 * gather
	_sun.rotation = Vector3(0.3, _time * (0.5 + 7.0 * gather), 0)
	_sun.scale = Vector3.ONE * (1.0 + 0.4 * gather * gather)
	var bright := 0.35 + 0.1 * sin(_time * 19.0) if down else 0.9 + 3.2 * gather + 6.0 * _flash
	_sun_mat.albedo_color = Color(0.75, 0.3, 0.12) if down else GledeBody.HOT.lerp(Color.WHITE, gather)
	_sun_mat.emission = _sun_mat.albedo_color
	_sun_mat.emission_energy_multiplier = bright
	(_sun.get_node("Halo") as Node3D).scale = Vector3.ONE * (0.4 if down else 1.0 + 1.6 * gather + _flash)
	_sun_light.light_energy = bright * (0.9 if down else 1.7)


## The line he will throw along, and the chain.
func _show_hook(him: Dictionary) -> void:
	var aims: bool = not him.is_empty() and him.act == "reach"
	var flies: bool = not him.is_empty() and him.act == "throw"
	_line.visible = aims
	_chain.visible = flies
	if not aims and not flies:
		return
	var way := Vector3(sin(float(him.yaw)), 0, cos(float(him.yaw)))
	var from: Vector3 = him.pos
	var look := Basis.looking_at(way)
	var far := Lampeater.THROWS
	for at in sync.stones:  # (a stone stops it)
		var off := CrystalFight._flat(at - from)
		var along := off.dot(way)
		if along > 0.5 and (off - way * along).length() < 1.1:
			far = minf(far, along - 0.9)
	if aims:
		var aim := clampf(float(him.t) / CrystalFight.num(Lampeater.KIND, "reach"), 0.0, 1.0)
		_line_mat.albedo_color = Color(1.0, 0.45, 0.12, 0.12 + 0.3 * aim + (0.15 * sin(_time * 34.0) if aim > CrystalFight.LOCKED else 0.0))
		_line.transform = Transform3D(look * Basis.from_scale(Vector3(1, 1, far)), from + way * far * 0.5 + Vector3(0, 0.16, 0))
	else:
		var t := float(him.t)
		var out := far * (clampf(t / 0.14, 0.0, 1.0) if t < 0.2 else clampf((0.55 - t) / 0.35, 0.02, 1.0))
		_chain.transform = Transform3D(look * Basis.from_scale(Vector3(1.6, 1.6, maxf(out, 0.1))), from + Vector3(0, 1.5, 0) + way * 0.8)


## While his sun rolls about he stands by the wall; and in the end he runs.
func _show_standing(delta: float, on: bool) -> void:
	var looks := on and int(sync.combat.waves.wave) == 1
	if not looks and _leaves_t < 0.0:
		if _stands != null:
			_stands.queue_free()
			_stands = null
		return
	var hold := DeepHolds.great(sync.world_seed)
	if _stands == null:
		_stands = GledeBody.new()
		_stands.build(Lampeater.KIND)
		add_child(_stands)
		_stands.position = _mid + Vector3.FORWARD * (DeepHolds.SUN_HALL - 2.0) if looks or not _last_at.is_finite() else _last_at
	if looks:
		var h := _him()
		var way := CrystalFight._flat((h.pos as Vector3) - _stands.position) if not h.is_empty() else Vector3.BACK
		_stands.show_state({"act": "gather" if not h.is_empty() and h.act in ["aim", "go"] else "reel" if not h.is_empty() and h.act == "reel" else "stalk", "t": 0.5, "pos": _stands.position, "yaw": atan2(way.x, way.z), "whole": 1.0}, delta, false)
		return
	_leaves_t += delta
	var gate := Vector3(1, 0, 0).rotated(Vector3.UP, -PI / 2.0 * int(hold.turn))
	var to := _stands.position + (gate * 7.5 * delta if _leaves_t > 2.0 else Vector3.ZERO)
	_stands.show_state({"act": "stalk" if _leaves_t > 2.0 else "reel", "t": _leaves_t, "pos": to, "yaw": atan2(gate.x, gate.z), "whole": 1.0}, delta, false)
	if _leaves_t > 2.0:
		_stands.position = Vector3(to.x, _mid.y, to.z)
	if CrystalFight._flat(_stands.position - _mid).length() > DeepHolds.SUN_HALL - 1.0:
		_leaves_t = -1.0
		BlockEffects.burst(self, _stands.position + Vector3(0, 1.5, 0), StormBody.CLOUD, 60, 5.0, 0.2, 0.9)


func _on_lamp(i: int, burns: bool) -> void:
	if not visible or i < 0 or i >= sync.stones.size():
		return
	var at := sync.stones[i] + Vector3(0, DeepHolds.STONE_TALL + 0.6, 0)
	BlockEffects.burst(self, at, BorerBody.LAMPLIGHT if burns else StormBody.CLOUD, 40, 5.0, 0.1, 0.8, burns)
	BlockEffects.sound(self, at, StoneSong.ring(i % 5) if burns else CombatSfx.pick("gulp"), 3.0)


## The false sun bursts out (CombatView hears it).
func flash(sheltered: bool) -> void:
	_flash = 0.45 if sheltered else 1.0


func _says(what: String) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or cam.global_position.distance_to(_mid) > HEARD:
		return
	_his.text = Strings.t("glede.he.%s" % what)
	_his_left = 7.0
	if what in ["beaten", "peace"]:
		_leaves_t = 0.0


# --- The mouse ------------------------------------------------------------------------------------

## What a right click would do for the player here: "call", "again", "light:<i>" or "".
func aimed() -> String:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or p.riding or p.global_position.distance_to(_mid) > 30.0:
		return ""
	var eye := p.head.global_position
	var look := -p.head.global_basis.z
	if sync.is_on():
		var best := -1
		var least := Lampeater.RELIGHT
		for i in sync.burn.size():
			var off := CrystalFight._flat(sync.stones[i] - p.global_position)
			if not sync.burn[i] and off.length() < least and (off.length() < 1.6 or CrystalFight._flat(look).normalized().dot(off.normalized()) > 0.45):
				least = off.length()
				best = i
		return "light:%d" % best if best >= 0 else ""
	if _wenna.visible and _wenna.position.distance_to(p.global_position) < 3.6 and (_wenna.position + Vector3(0, 1.3, 0) - eye).normalized().dot(look) > 0.8:
		return "talk"
	var what := sync.use_now()
	return what if what != "" and p.global_position.distance_to(_mid) < GledeSync.REACH and (_mid + Vector3(0, 1.4, 0) - eye).normalized().dot(look) > 0.6 else ""


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		return
	var what := aimed()
	if what == "":
		return
	if what == "talk":
		if tell.is_valid():
			tell.call(Strings.t("glede.wenna.%d" % _says_next))
		_wenna.speak("warm", 4.0)
		_says_next = (_says_next + 1) % 5
		get_viewport().set_input_as_handled()
		return
	sync.request_use(what.get_slice(":", 1).to_int() if what.begins_with("light") else -1)
	if swing.is_valid():
		swing.call()
	get_viewport().set_input_as_handled()
