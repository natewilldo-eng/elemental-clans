class_name KingView
extends Node3D
## S14-3: the Hollow King's hall as you see and hear it (KingSync): the crystal in the vault, the four mirrors and their light, him on his
## throne or up and about, his guards, what he says; and the mouse: right click held at a mirror throws its light to where you look (or sets it
## up again), left click swings at a guard. The hall itself is blocks (ThroneHalls).

const HIS_COLOUR := Color(0.86, 0.7, 0.42)
const STEERS := 0.07
const WARM := Color(1.0, 0.84, 0.56)
const CRYSTAL := Vector3(0, 7.2, 0)

var sync: KingSync
var bodies: Callable
## Callable(): the player's arm swings.
var swing: Callable

var _hall: Dictionary = {}
var _root: Node3D
var _body: KingBody
var _mirrors: Array[Dictionary] = []
var _threads: Array[MeshInstance3D] = []
var _beams: Array[MeshInstance3D] = []
var _spots: Array[OmniLight3D] = []
var _guards: Array[Dictionary] = []
var _ring: MeshInstance3D
var _light: OmniLight3D
var _soft: OmniLight3D
var _near: OmniLight3D
var _crystal: StandardMaterial3D
var _layer := CanvasLayer.new()
var _his := Label.new()
var _his_left := 0.0
var _hint := Label.new()
var _act := ""
var _bright: Array[bool] = [true, true, true, true]
var _guards_were: Array[int] = []
var _said := 0
var _steering := false
var _steer_in := 0.0
var _look_in := 0.0
var _hiss_in := 0.0
var _step_in := 0.0
var _time := 0.0


func setup(p_sync: KingSync) -> void:
	sync = p_sync
	_layer.layer = 4
	add_child(_layer)
	for l: Label in [_his, _hint]:
		HeartView._words_look(l)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.visible = false
		_layer.add_child(l)
	_his.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_his.offset_top = 216  # (under the card with the news)
	_his.add_theme_color_override("font_color", HIS_COLOUR)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)


func _me() -> PlayerController:
	return (bodies.call() as Dictionary).get(sync.local_peer) as PlayerController if bodies.is_valid() else null


func _process(delta: float) -> void:
	_time += delta
	_his_left -= delta
	_his.visible = _his_left > 0.0
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.5
		_look_about()
	if _root == null:
		_hint.visible = false
		return
	var f := sync.fight if sync.fight != null and sync.hall.get("id") == _hall.id else null
	_move_him(f, delta)
	var me := _me()
	if me != null:
		_near.global_position = me.head.global_position + Vector3(0, 0.4, 0)
	_shine(f, delta)
	_move_guards(f, delta)
	if f != null:
		_watch(f, delta)
		_steer(delta)
	else:
		_act = ""
		_steering = false
	_say_hint(f)


## Makes the hall somebody comes near, and lets the one go that they have left.
func _look_about() -> void:
	var me := _me()
	var p := sync.hall_near(me.global_position) if me != null else {}
	if not p.is_empty() and not sync.is_open(p):
		p = {}
	if p.get("id") == _hall.get("id"):
		return
	if _root != null:
		_root.queue_free()
		_root = null
		_body = null
	_hall = p
	if not p.is_empty():
		_make()


func _make() -> void:
	_root = Node3D.new()
	add_child(_root)
	_root.global_position = _hall.middle
	_mirrors.clear()
	_threads.clear()
	_beams.clear()
	_spots.clear()
	_guards.clear()
	for i in 4:
		var m := KingBody.mirror()
		_root.add_child(m.root)
		(m.root as Node3D).position = HollowKing.MIRRORS[i]
		_mirrors.append(m)
		_threads.append(_ray(0.05, 0.3))
		_beams.append(_ray(0.2, 0.55))
		var spot := OmniLight3D.new()
		spot.light_color = WARM
		spot.omni_range = 7.0
		spot.light_energy = 0.0
		_root.add_child(spot)
		_spots.append(spot)
	for g in HollowKing.GUARDS:
		var one := KingBody.guard()
		_root.add_child(one.root)
		(one.root as Node3D).position = HollowKing.POSTS[g]
		(one.root as Node3D).rotation.y = atan2(HollowKing.POSTS[g].x, HollowKing.POSTS[g].z)
		_guards.append(one)
	_guards_were.clear()
	for g in HollowKing.GUARDS:
		_guards_were.append(HollowKing.POST)
	_crystal = StandardMaterial3D.new()
	_crystal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var c := MeshInstance3D.new()
	c.mesh = SoftShape.mesh([SoftShape.shape(Vector3(0.75, 1.5, 0.75), Vector3.ZERO, Color.WHITE, Vector3.ZERO, Vector2(1.6, 0.5)),
		SoftShape.shape(Vector3(0.34, 0.8, 0.34), Vector3(0.38, 0.35, 0.1), Color.WHITE, Vector3(0, 0, -0.5), Vector2(1.6, 0.5)),
		SoftShape.shape(Vector3(0.34, 0.8, 0.34), Vector3(-0.36, 0.35, -0.12), Color.WHITE, Vector3(0.2, 0, 0.5), Vector2(1.6, 0.5))])
	c.material_override = _crystal
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.position = CRYSTAL
	_root.add_child(c)
	_light = OmniLight3D.new()
	_light.light_color = WARM
	_light.omni_range = 22.0
	_light.omni_attenuation = 0.7
	_light.position = CRYSTAL + Vector3(0, -1.2, 0)
	_root.add_child(_light)
	_soft = null
	for at: Vector3 in [Vector3(0, 2.6, 2.0), (_hall.foot as Vector3) - (_hall.middle as Vector3) + Vector3(-1.5, 3.0, 0), (_hall.before as Vector3) - (_hall.middle as Vector3) + Vector3(0, 2.2, -4.5)]:
		var soft := OmniLight3D.new()  # (what comes back from the walls, and falls through the door)
		soft.light_color = WARM
		soft.omni_range = 15.0 if _soft == null else 9.0
		soft.light_energy = 0.7
		soft.light_specular = 0.0
		soft.position = at
		_root.add_child(soft)
		if _soft == null:
			_soft = soft
	_near = OmniLight3D.new()  # (so that whoever faces the player here is no black shape against the crystal)
	_near.light_color = WARM
	_near.light_energy = 0.55
	_near.light_specular = 0.0
	_near.omni_range = 10.0
	_near.omni_attenuation = 0.5
	_root.add_child(_near)
	_ring = HeartView.dark_ring()
	(_ring.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.55, 0.2)
	_root.add_child(_ring)


## A thread of light, thicker or thinner, one block long along -Z.
func _ray(thick: float, alpha: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = thick
	mesh.bottom_radius = thick
	mesh.height = 1.0
	mesh.radial_segments = 10
	mesh.rings = 1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(WARM, alpha)
	mesh.material = mat
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	_root.add_child(m)
	return m


static func _stretch(ray: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var along := to - from
	var long := maxf(along.length(), 0.01)
	ray.position = (from + to) * 0.5
	ray.basis = Basis(Quaternion(Vector3.UP, along / long)) * Basis.from_scale(Vector3(1, long, 1)) if absf(along.y / long) < 0.999 else Basis.from_scale(Vector3(1, long, 1))


func _move_him(f: HollowKing, delta: float) -> void:
	var there := f != null or sync.home
	if not there:
		if _body != null:
			_body.let_go()
			_body = null
		return
	if _body != null and f == null and _body._flung >= 0.0:
		_body.let_go()  # (he is back, in whole armour)
		_body = null
	if _body == null:
		_body = KingBody.new()
		_root.add_child(_body)
		_body.position = HollowKing.THRONE if f == null else f.pos
		_body.rotation.y = 0.0
	if f == null:
		_body.position = _seat()
		_body.rotation.y = lerp_angle(_body.rotation.y, 0.0, 1.0 - exp(-delta * 4.0))
		_body.show_act("sit", 0.0, false, 0)
		_body.show_armour(1.0, _time)
		return
	var to := f.pos if f.act != "sit" and not (f.act == "rise" and f.act_t < HollowKing.RISE * 0.45) else _seat()
	var before := _body.position
	_body.position = to if before.distance_to(to) > 5.0 else before.lerp(to, 1.0 - exp(-delta * 13.0))
	if f.act == "rise" and f.act_t > HollowKing.RISE * 0.45:
		_body.position.y = maxf(_body.position.y, 1.0 if _body.position.z > 7.9 else 0.0)
	var fast := (_body.position - before).length() / maxf(delta, 0.001)
	_body.rotation.y = lerp_angle(_body.rotation.y, f.face + PI, 1.0 - exp(-delta * 12.0))
	_body.show_act(f.act, f.act_t, fast > 0.6 and f.act in ["walk", "rise", "flee"], f.lit)
	_body.show_armour(f.armour, _time)
	if f.act == "walk" and fast > 0.6:
		_step_in -= delta * fast
		if _step_in <= 0.0:
			_step_in = 1.9
			_sound(HeartView.iron(), f.pos, -11.0, 0.5)
	_ring.visible = f.wave > 0.0
	_ring.position = Vector3(f.pos.x, 0.18, f.pos.z)
	_ring.scale = Vector3(maxf(f.wave, 0.3), 1.6, maxf(f.wave, 0.3))


static func _seat() -> Vector3:
	return HollowKing.THRONE + Vector3(0, -0.55, 0.05)


func _shine(f: HollowKing, delta: float) -> void:
	var up := 0
	for i in 4:
		var on: bool = f == null or f.bright[i]
		up += int(on)
		var from := HollowKing.mirror(i)
		var aim: Vector3 = f.aims[i] if f != null else -HollowKing.MIRRORS[i].normalized() + Vector3(0, 0.1, 0)
		var dish: Node3D = _mirrors[i].dish
		var want := Basis.looking_at(aim if on else Vector3(HollowKing.MIRRORS[i].x, -14, HollowKing.MIRRORS[i].z).normalized(), Vector3.UP if on else Vector3.BACK)
		if f != null and not on and f.righted[i] > 0.0:
			want = want.slerp(Basis.looking_at(aim, Vector3.UP), f.righted[i])
		dish.basis = dish.basis.orthonormalized().slerp(want, 1.0 - exp(-delta * 16.0))
		(_mirrors[i].glass as StandardMaterial3D).albedo_color = Color(1.0, 0.93, 0.76) if on else Color(0.16, 0.17, 0.2)
		_threads[i].visible = on
		if on:
			_stretch(_threads[i], CRYSTAL, from)
		var throws := f != null and f.throws(i)
		_beams[i].visible = throws
		if throws:
			var way := -dish.basis.z
			var stop := f.stops(i)
			var end := from + way * float(stop[1])
			if int(stop[0]) < 0:  # (as far as the wall, the floor or the vault)
				var far := 26.0
				for a in 3:
					var lo: float = [-11.5, 0.0, -11.5][a]
					var hi: float = [11.5, 8.0, 11.5][a]
					if absf(way[a]) > 0.001:
						far = minf(far, maxf(((hi if way[a] > 0.0 else lo) - from[a]) / way[a], 0.5))
				end = from + way * far
			_stretch(_beams[i], from, end)
			_spots[i].position = end - way * 0.7
		_spots[i].light_energy = move_toward(_spots[i].light_energy, 1.7 if throws else 0.0, delta * 9.0)
	var light := 0.35 + 0.65 * up / 4.0 if f == null or f.over != "dark" else 0.08
	_light.light_energy = lerpf(_light.light_energy, light * 2.6, 1.0 - exp(-delta * 3.0))
	_soft.light_energy = _light.light_energy * 0.5
	_crystal.albedo_color = Color(0.3, 0.28, 0.3).lerp(Color(1.0, 0.94, 0.8), clampf(light, 0.0, 1.0))


func _move_guards(f: HollowKing, delta: float) -> void:
	for g in _guards.size():
		var root: PersonFigure = _guards[g].root
		var what: int = f.guards_at[g] if f != null else HollowKing.POST
		var to: Vector3 = f.guards[g] if f != null else HollowKing.POSTS[g]
		var before := root.position
		root.visible = what != HollowKing.DOWN
		root.position = to if before.distance_to(to) > 4.0 else before.lerp(to, 1.0 - exp(-delta * 12.0))
		var moved := root.position - before
		moved.y = 0.0
		root.walking = what == HollowKing.WALK and moved.length() > 0.4 * delta
		root.pace = 0.9
		root.set_process(what == HollowKing.WALK)  # (stone does not blink)
		if root.walking:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(-moved.x, -moved.z), 1.0 - exp(-delta * 8.0))
		elif what == HollowKing.WALK and _me() != null:
			var look := _at() - root.position
			root.rotation.y = lerp_angle(root.rotation.y, atan2(-look.x, -look.z), 1.0 - exp(-delta * 8.0))
		elif what == HollowKing.POST:
			root.rotation.y = atan2(to.x, to.z)
		(_guards[g].eyes as StandardMaterial3D).albedo_color = Color(1.0, 0.5, 0.15) if what == HollowKing.WALK else Color(0.08, 0.08, 0.09)
		if what == _guards_were[g]:
			continue
		if what == HollowKing.WALK:
			_sound(_grind(), to, -2.0, 1.5)
		elif what == HollowKing.STONE:
			_sound(HeartView.iron(), to, -8.0, 1.7)
			root.set_process(false)
		elif what == HollowKing.DOWN:
			_burst(before + Vector3(0, 1.0, 0))
		_guards_were[g] = what


## Stone on stone, long and low (the same as the gate's).
static func _grind() -> AudioStream:
	return BreezeView.gust()


func _watch(f: HollowKing, delta: float) -> void:
	for i in 4:
		if f.bright[i] != _bright[i]:
			if f.bright[i]:
				_sound(HeartView.iron(), HollowKing.mirror(i), -6.0, 2.2)
			else:
				_sound(HeartView.iron(), HollowKing.MIRRORS[i], 6.0, 0.6)
				_burst(HollowKing.mirror(i))
	_bright = f.bright.duplicate()
	if f.lit > 0:
		_hiss_in -= delta
		if _hiss_in <= 0.0:
			_hiss_in = 0.5
			_sound(HeartView.iron() if f.lit == 1 else BreezeView.gust(), f.middle(), -12.0 if f.lit == 1 else 2.0, 2.6 if f.lit == 1 else 2.0)
	if f.act == _act:
		return
	var first := _act == ""
	_act = f.act
	match f.act:
		"rise":
			if first:
				_taunt("king.he.rise", 4.5)
			_sound(HeartView.iron(), f.pos, 2.0, 0.5)
		"raise":
			_sound(BreezeView.gust(), f.middle(), 1.0, 0.8)
		"stuck":
			_said += 1
			if _said % 2 == 1:
				_taunt(["king.he.stuck", "king.he.mirror"][(_said / 2) % 2], 2.4)
		"reel":
			_sound(HeartView.iron(), f.middle(), 0.0, 1.2)
			_taunt("king.he.reel", 2.2)
		"stamp":
			_sound(HeartView.iron(), f.middle(), 5.0, 0.9)
			_burst(f.middle())
			_taunt("king.he.stamp" if f.armour > 0.5 else "king.he.stamp2", 3.0)
		"fall":
			_sound(HeartView.iron(), f.middle(), 6.0, 0.7)
			_taunt("king.he.fall", 2.6)
		"flee":
			_burst(f.middle())
			_taunt("king.he.flee", 6.0)
		"laugh":
			_taunt("king.he.dark", 5.0)


## Dust and splinters.
func _burst(at: Vector3) -> void:
	var p := ShipBody._burning(MistBanks._soft())
	p.amount = 20
	p.lifetime = 0.8
	p.one_shot = true
	p.explosiveness = 0.95
	p.emission_box_extents = Vector3.ONE * 0.5
	p.scale_amount_min = 0.3
	p.scale_amount_max = 0.8
	p.position = at
	_root.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	_sound(BreezeView.gust(), at, 0.0, 0.7)


func _sound(stream: AudioStream, at: Vector3, loud: float, pitch: float) -> void:
	BlockEffects.sound(self, (_hall.middle as Vector3) + at, stream, loud).pitch_scale = pitch


func _taunt(key: String, seconds: float) -> void:
	var me := _me()
	if me != null and me.global_position.distance_to(_hall.middle) < 26.0:
		_his.text = Strings.t("thief.he", {"line": Strings.t(key)})
		_his_left = seconds


# --- The mouse ------------------------------------------------------------------------------------

func _at() -> Vector3:
	return _me().global_position - (_hall.middle as Vector3)


## The player here is in the hall while the fight goes on.
func in_it() -> bool:
	var me := _me()
	return me != null and _root != null and sync.in_fight(me.global_position)


## The mirror they have in reach, or -1.
func mirror() -> int:
	return HollowKing.mirror_at(_at()) if in_it() else -1


func reached() -> int:
	return sync.fight.aimed_at(_at(), -_me().head.global_basis.z) if in_it() else -1


## Where the mirror in reach has to throw its light to meet what they look at.
func aim() -> Vector3:
	var me := _me()
	var eye := me.head.global_position - (_hall.middle as Vector3)
	var way := -me.head.global_basis.z
	var f := sync.fight
	var far := 9.0
	for at: Vector3 in [f.middle()] + f.guards.map(func(g: Vector3) -> Vector3: return g + Vector3(0, 1.1, 0)):
		var on := (at - eye).dot(way)
		if on > 0.5 and (at - eye - way * on).length() < 1.4:
			far = on
			break
	return (eye + way * far - HollowKing.mirror(mirror())).normalized()


func _steer(delta: float) -> void:
	if _steering and (not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not in_it()):
		_steering = false
	_steer_in -= delta
	if _steering and _steer_in <= 0.0 and mirror() >= 0:
		_steer_in = STEERS
		sync.request_steer(aim())


func _say_hint(f: HollowKing) -> void:
	var key := ""
	if f != null and in_it() and f.over == "":
		var i := mirror()
		var g := reached()
		if g >= 0:
			key = "king.hint.stone" if f.guards_at[g] == HollowKing.STONE else "king.hint.guard"
		elif i >= 0 and not f.bright[i]:
			key = "king.hint.right"
		elif not f.bright.has(true):
			key = "king.hint.dark"
		elif f.act == "stamp":
			key = "king.hint.jump"
		elif f.act == "stuck":
			key = "king.hint.now"
		elif i >= 0 and f.keepers[i] == 0:
			key = "king.hint.steer"
		elif i >= 0 and f.target == i and f.act in ["walk", "raise"] and f.pos.distance_to(HollowKing.MIRRORS[i]) < 4.5:
			key = "king.hint.away"
		elif i >= 0 and f.lit == 1:
			key = "king.hint.shield"
	_hint.visible = key != ""
	if key != "":
		_hint.text = Strings.t(key)


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) or not in_it():
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		_steering = true
		_steer_in = 0.0
	else:
		var g := reached()
		if g >= 0:
			sync.request_swat(g)
		if swing.is_valid():
			swing.call()
	get_viewport().set_input_as_handled()  # (nobody digs up his hall in the heat of it)
