class_name GledeBody
extends CrystalBody
## S28-4: how Corvin Glede, the Lampeater, looks (Lampeater): a big man in a miner's long coat and an iron cap, with a furnace of glass and brass on his back that shines
## brighter the more he has drunk, and a pole with an iron hook; and his false sun, a great ball of hot glass in iron bands. Only looks.

const COAT := Color("#3d3530")
const LEATHER := Color("#6b4428")
const IRON := Color("#3a3d46")
const BRASS := Color("#b98736")
const SKIN := Color("#c99577")
const BEARD := Color("#8d3f1f")
const GLOW := Color(1.0, 0.62, 0.2)
const HOT := Color(1.0, 0.72, 0.3)
const BIG := 1.45

var _man := Node3D.new()
var _top := Node3D.new()
var _head := Node3D.new()
var _arm_r := Node3D.new()
var _arm_l := Node3D.new()
var _leg_r := Node3D.new()
var _leg_l := Node3D.new()
var _belly: StandardMaterial3D
var _lamp: OmniLight3D
var _ball := Node3D.new()
var _hot: StandardMaterial3D
var _sparks: CPUParticles3D
var _was := Vector3.INF
var _steps := 0.0
## How much light he has drunk, 0 to 1 (GledeView says).
var full := 0.0


static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, shape := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, shape, top, bottom)


func build(p_kind: String) -> void:
	super(p_kind)
	for s in _shards:
		s.queue_free()
	_shards.clear()
	_rest.clear()
	_eye.visible = false
	if kind == Lampeater.SUN:
		_hot = make_sun(_ball)
		add_child(_ball)
		_lamp = DeepPlacesView._omni(GLOW, 20.0, 2.6)
		_lamp.position.y = Lampeater.BALL
		add_child(_lamp)
		_sparks = BorerBody._puffs(Color(1.0, 0.66, 0.25, 0.85), 40, 0.3)
		_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_sparks.emission_sphere_radius = 1.6
		_sparks.position.y = Lampeater.BALL
		add_child(_sparks)
	else:
		_build_man()


## The false sun, its middle at the origin of `to`. Returns what shines of it.
static func make_sun(to: Node3D) -> StandardMaterial3D:
	var ball := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = Lampeater.BALL * 0.93
	m.height = m.radius * 2.0
	ball.mesh = m
	var hot := DuneView._bright(HOT, 2.0)
	ball.material_override = hot
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(ball)
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * Lampeater.BALL * 6.5
	halo.mesh = quad
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.billboard_keep_scale = true
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.62), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0.05), Color(1, 1, 1, 0)])
	var soft := GradientTexture2D.new()
	soft.gradient = g
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	glow.albedo_texture = soft
	glow.albedo_color = Color(GLOW, 0.8)
	halo.material_override = glow
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(halo)
	var iron: Array = []
	for k in 3:  # (bands of short pieces, each round another way)
		var turn := Basis.from_euler(Vector3(0, TAU * k / 3.0, 0)) * Basis(Vector3.RIGHT, 0.95 if k > 0 else PI / 2.0)
		for i in 18:
			var b := turn * Basis(Vector3.UP, TAU * i / 18.0)
			iron.append(_s(Vector3(0.75, 0.34, 0.2), b * Vector3(0, 0, Lampeater.BALL * 0.95), IRON.lightened(0.05 * (i % 2)), b.get_euler(), SoftShape.BLOCK))
			if i % 3 == 0:
				iron.append(_s(Vector3.ONE * 0.22, b * Vector3(0, 0, Lampeater.BALL * 1.0), BRASS))
	var cage := BorerBody._metal(iron)
	cage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(cage)
	return hot


func _build_man() -> void:
	_man.scale = Vector3.ONE * BIG
	add_child(_man)
	for leg: Array in [[_leg_l, -0.15], [_leg_r, 0.15]]:
		var n: Node3D = leg[0]
		n.position = Vector3(leg[1], 0.82, 0)
		_man.add_child(n)
		n.add_child(BorerBody._cloth([_s(Vector3(0.24, 0.6, 0.26), Vector3(0, -0.3, 0), COAT.darkened(0.25), Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.25, 0.4, 0.27), Vector3(0, -0.6, 0), LEATHER.darkened(0.2), Vector3.ZERO, SoftShape.PILL),
			_s(Vector3(0.24, 0.17, 0.42), Vector3(0, -0.74, -0.07), LEATHER.darkened(0.3), Vector3.ZERO, SoftShape.CUSHION)]))
	_top.position.y = 0.8
	_man.add_child(_top)
	var coat: Array = [
		_s(Vector3(0.86, 0.72, 0.66), Vector3(0, -0.02, 0.02), COAT, Vector3.ZERO, Vector2(0.5, 0.85), 0.74, 1.0),
		_s(Vector3(0.72, 0.74, 0.5), Vector3(0, 0.5, 0), COAT.lightened(0.03), Vector3.ZERO, Vector2(0.65, 0.8), 1.0, 0.86),
		_s(Vector3(0.86, 0.26, 0.5), Vector3(0, 0.78, 0.01), LEATHER, Vector3.ZERO, SoftShape.PILL),
		_s(Vector3(0.66, 0.11, 0.54), Vector3(0, 0.2, 0), LEATHER.darkened(0.25), Vector3.ZERO, Vector2(0.5, 0.8)), _s(Vector3(0.16, 0.15, 0.06), Vector3(0, 0.2, -0.28), BRASS, Vector3.ZERO, SoftShape.BLOCK),
		_s(Vector3(0.3, 0.72, 0.05), Vector3(0, -0.02, -0.3), LEATHER.darkened(0.1), Vector3(0.1, 0, 0), SoftShape.BLOCK, 1.0, 1.2)]
	for side: float in [-1.0, 1.0]:  # straps, and little empty lamps at the belt
		coat.append(_s(Vector3(0.09, 0.66, 0.05), Vector3(side * 0.22, 0.53, -0.24), LEATHER.darkened(0.3), Vector3(0, 0, side * 0.08), SoftShape.PILL))
		coat.append(_s(Vector3(0.11, 0.16, 0.11), Vector3(side * 0.36, 0.06, -0.14), BRASS.darkened(0.25), Vector3.ZERO, SoftShape.BLOCK, 0.7, 1.0))
	_top.add_child(BorerBody._cloth(coat))
	# the furnace on his back
	var back: Array = [_s(Vector3(0.66, 0.1, 0.5), Vector3(0, 0.12, 0.46), IRON, Vector3.ZERO, SoftShape.DISC), _s(Vector3(0.66, 0.14, 0.5), Vector3(0, 0.98, 0.46), IRON, Vector3.ZERO, SoftShape.DISC),
		_s(Vector3(0.34, 0.2, 0.3), Vector3(0, 1.1, 0.46), BRASS, Vector3.ZERO, SoftShape.BALL), _s(Vector3(0.12, 0.5, 0.12), Vector3(0.14, 1.32, 0.5), IRON, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.18, 0.08, 0.18), Vector3(0.14, 1.56, 0.5), BRASS, Vector3.ZERO, SoftShape.DISC)]
	for k in 8:
		var a := TAU * k / 8.0
		back.append(_s(Vector3(0.06, 0.86, 0.06), Vector3(cos(a) * 0.3, 0.55, 0.46 + sin(a) * 0.23), BRASS, Vector3.ZERO, SoftShape.PILL))
	_top.add_child(BorerBody._metal(back))
	var glass := MeshInstance3D.new()
	glass.mesh = SoftShape.mesh([_s(Vector3(0.54, 0.8, 0.4), Vector3(0, 0.55, 0.46), Color.WHITE)])
	_belly = DuneView._bright(GLOW, 1.5)
	glass.material_override = _belly
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_top.add_child(glass)
	_lamp = DeepPlacesView._omni(GLOW, 11.0, 1.2)
	_lamp.position = Vector3(0, 0.9, 0.9)
	_top.add_child(_lamp)
	# his head: an iron cap with a dead lamp on it, deep brows, a great red beard
	_head.position = Vector3(0, 1.0, -0.02)
	_top.add_child(_head)
	var face: Array = [_s(Vector3(0.38, 0.42, 0.38), Vector3(0, 0.12, 0), SKIN, Vector3.ZERO, Vector2(0.86, 0.92), 1.0, 0.9), _s(Vector3(0.1, 0.11, 0.12), Vector3(0, 0.1, -0.2), SKIN.darkened(0.08)),
		_s(Vector3(0.42, 0.4, 0.28), Vector3(0, -0.1, -0.1), BEARD, Vector3(0.15, 0, 0), SoftShape.BALL, 1.0, 0.6), _s(Vector3(0.3, 0.42, 0.16), Vector3(0, -0.28, -0.17), BEARD.lightened(0.05), Vector3(0.2, 0, 0), SoftShape.BALL, 1.0, 0.35),
		_s(Vector3(0.26, 0.07, 0.1), Vector3(0, 0.02, -0.21), BEARD.lightened(0.1), Vector3.ZERO, SoftShape.PILL)]
	for side: float in [-1.0, 1.0]:
		face.append(_s(Vector3(0.15, 0.055, 0.07), Vector3(side * 0.09, 0.21, -0.185), BEARD.darkened(0.2), Vector3(0, 0, side * 0.35), SoftShape.PILL))
		face.append(_s(Vector3(0.07, 0.06, 0.04), Vector3(side * 0.085, 0.155, -0.18), Color("#f3ead8")))
		face.append(_s(Vector3(0.035, 0.045, 0.03), Vector3(side * 0.08, 0.15, -0.197), Color("#20140c")))
		face.append(_s(Vector3(0.07, 0.12, 0.09), Vector3(side * 0.2, 0.1, 0), SKIN.darkened(0.05)))
	_head.add_child(BorerBody._cloth(face))
	_head.add_child(BorerBody._metal([_s(Vector3(0.48, 0.28, 0.5), Vector3(0, 0.32, 0.02), IRON, Vector3.ZERO, Vector2(0.7, 0.9), 0.8, 1.0), _s(Vector3(0.62, 0.05, 0.64), Vector3(0, 0.23, 0), IRON.lightened(0.08), Vector3.ZERO, SoftShape.DISC), _s(Vector3(0.07, 0.07, 0.42), Vector3(0, 0.46, 0.02), BRASS, Vector3.ZERO, SoftShape.PILL),
		_s(Vector3(0.17, 0.17, 0.1), Vector3(0, 0.34, -0.26), BRASS), _s(Vector3(0.11, 0.11, 0.06), Vector3(0, 0.34, -0.31), Color("#4f5b66"))]))
	# his arms; the right one holds the pole
	for arm: Array in [[_arm_l, -1.0], [_arm_r, 1.0]]:
		var n: Node3D = arm[0]
		var side: float = arm[1]
		n.position = Vector3(side * 0.43, 0.76, 0)
		_top.add_child(n)
		n.add_child(BorerBody._cloth([_s(Vector3(0.25, 0.46, 0.27), Vector3(0, -0.18, 0), COAT.lightened(0.04), Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.22, 0.44, 0.24), Vector3(0, -0.5, -0.03), COAT, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.25, 0.13, 0.27), Vector3(0, -0.62, -0.03), LEATHER, Vector3.ZERO, SoftShape.DISC),
			_s(Vector3(0.2, 0.2, 0.2), Vector3(0, -0.76, -0.04), LEATHER.lightened(0.06))]))
	_arm_r.add_child(make_hook())


## The pole with its hook, held at the origin of the hand.
static func make_hook() -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(0, -0.76, -0.04)
	n.add_child(BorerBody._cloth([_s(Vector3(0.07, 0.07, 3.1), Vector3(0, 0, -0.55), BorerBody.WOOD, Vector3.ZERO, SoftShape.PILL)]))
	var iron: Array = [_s(Vector3(0.12, 0.12, 0.36), Vector3(0, 0, -2.1), IRON, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.13, 0.13, 0.13), Vector3(0, 0, 1.0), IRON)]
	for k in 9:
		var a := -PI / 2.0 + PI * 1.25 * k / 8.0
		iron.append(_s(Vector3(0.09 - 0.005 * k, 0.09 - 0.005 * k, 0.22), Vector3(0, 0.28 + sin(a) * 0.28, -2.28 - cos(a) * 0.28), IRON.lightened(0.15), Vector3(a - PI / 2.0, 0, 0), SoftShape.PILL))
	n.add_child(BorerBody._metal(iron))
	return n


func show_state(s: Dictionary, delta: float, first: bool) -> void:
	super(s, delta, first)
	var act: String = s.act
	var t: float = _seen.at
	var fast := 0.0 if _was == Vector3.INF or delta <= 0.0 else Vector2(_was.x - position.x, _was.z - position.z).length() / delta
	_was = position
	if kind == Lampeater.SUN:
		_show_sun(act, t, fast, float(s.whole), delta)
	else:
		_show_man(act, t, fast, delta, first)


func _show_sun(act: String, t: float, fast: float, whole: float, delta: float) -> void:
	var aim := clampf(t / CrystalFight.num(kind, "aim"), 0.0, 1.0) if act == "aim" else 0.0
	_steps += fast * delta / Lampeater.BALL + (18.0 * aim * delta if act == "aim" else 0.0)
	_ball.basis = Basis(Vector3.RIGHT, -_steps) * Basis(Vector3.FORWARD, 0.25)
	_ball.position = Vector3(0, Lampeater.BALL * (0.86 if act == "reel" else 1.0), 0) + (Vector3(sin(_time * 53.0), absf(sin(_time * 39.0)), 0) * 0.08 * maxf(aim, 0.5 if act == "reel" else 0.0))
	var bright := 0.65 + 0.2 * sin(_time * 21.0) if act == "reel" else 1.5 + 0.9 * aim + 0.15 * sin(_time * 7.0)
	_hot.albedo_color = HOT.lerp(Color(0.85, 0.24, 0.08), 1.0 - whole if act != "reel" else 0.75).lerp(Color.WHITE, _flash * 0.5)
	_hot.emission = _hot.albedo_color
	_hot.emission_energy_multiplier = bright
	(_ball.get_node("Halo") as Node3D).scale = Vector3.ONE * (0.55 + 0.35 * bright)
	_lamp.light_energy = bright * 1.5
	_sparks.emitting = act in ["go", "reel"]


func _show_man(act: String, t: float, fast: float, delta: float, first: bool) -> void:
	_steps += fast * delta * 1.5
	var go := clampf(fast / 3.5, 0.0, 1.0)
	_leg_l.rotation.x = sin(_steps) * 0.6 * go
	_leg_r.rotation.x = -sin(_steps) * 0.6 * go
	_man.position.y = 0.07 * absf(sin(_steps)) * go
	# how he holds himself: lean, twist, right arm (x, z), left arm
	var lean := -0.06
	var twist := 0.0
	var right := Vector3(0.75 + 0.12 * sin(_steps) * go, 0, 0.1)
	var left := Vector3(-sin(_steps) * 0.5 * go + 0.05, 0, -0.12)
	var look := 0.06 * sin(_time * 1.3)
	match act:
		"aim":
			var a := clampf(t / CrystalFight.num(kind, "aim"), 0.0, 1.0)
			twist = -1.25 * a
			lean = -0.12 * a
			right = Vector3(1.35, -0.5 * a, 0.5 * a)
			left = Vector3(0.9, 0, -0.3)
		"go":
			twist = lerpf(-1.25, 1.7, smoothstep(0.0, 0.3, t))
			lean = -0.22
			right = Vector3(1.5, 0.3, 0.3)
		"reach":
			var a := clampf(t / CrystalFight.num(kind, "reach"), 0.0, 1.0)
			right = Vector3(lerpf(1.2, 3.0, a), 0, 0.2)
			left = Vector3(1.4, 0, -0.1)
			lean = 0.22 * a
			twist = -0.4 * a
		"throw":
			right = Vector3(lerpf(3.0, 1.5, smoothstep(0.0, 0.12, t)), 0, 0)
			lean = -0.35
			left = Vector3(-0.5, 0, -0.5)
		"drink":  # (both arms up to the lamp, his head back)
			right = Vector3(2.35 + 0.05 * sin(_time * 8.0), 0, 0.1)
			left = Vector3(2.2, 0, -0.35)
			lean = 0.16
			look = -0.45
		"reel":
			lean = -0.5 + 0.06 * sin(_time * 9.0)
			twist = 0.12 * sin(_time * 5.0)
			right = Vector3(0.45, 0, 0.5)
			left = Vector3(2.3, 0, 0.35)  # (an arm before his eyes)
			look = 0.35
		"gather", "flash":
			right = Vector3(2.8, 0, 0.45)
			left = Vector3(2.8, 0, -0.45)
			lean = 0.14
			look = -0.35
	var ease := 1.0 if first else 1.0 - exp(-delta * (22.0 if act in ["go", "throw"] else 8.0))
	_top.rotation = Vector3(lerpf(_top.rotation.x, lean, ease), lerpf(_top.rotation.y, twist, ease), 0)
	_arm_r.rotation = _arm_r.rotation.lerp(right, ease)
	_arm_l.rotation = _arm_l.rotation.lerp(left, ease)
	_head.rotation.x = lerpf(_head.rotation.x, -look, ease)
	var bright := (0.7 + 2.2 * full + (1.2 * absf(sin(_time * 6.0)) if act == "drink" else 0.0)) * (0.3 + 0.25 * sin(_time * 30.0) if act == "reel" else 1.0)
	_belly.emission_energy_multiplier = maxf(bright, 0.1)
	_belly.albedo_color = GLOW.lerp(Color.WHITE, _flash * 0.6)
	_lamp.light_energy = maxf(bright, 0.2)
