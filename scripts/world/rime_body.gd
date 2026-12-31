class_name RimeBody
extends CrystalBody
## S25-3: the Rimewarden as you see her (Rimewarden): a tall old woman in a long blue coat with a collar of white fur, a crown of ice that has grown on her
## and a staff with a dead lantern; and the giant of ice she puts on for the last of it, with her inside its chest. Only looks. What is coming can be seen:
## eyes and lantern go from pale blue to gold, the staff or the arms are raised.

const COAT := Color("#2b4468")
const FUR := Color("#e8edf2")
const SKIN := Color("#d3b8a8")
const HAIR := Color("#dfe4ea")
const LEATHER := Color("#4a3a34")
const SNOW := FrostBody.SNOW
const ICE := FrostBody.ICE
const DEEP := FrostBody.DEEP_ICE
const LOOK := FrostBody.LOOK

var _body := Node3D.new()
var _staff := Node3D.new()
var _lamp: MeshInstance3D
var _lamp_light: OmniLight3D
var _core_man: Node3D
var _legs: Array[Node3D] = []
var _arms: Array = []  # [upper, lower, fist] for each side
var _breath: CPUParticles3D
var _heard_step := 0.0

static var _splinter: StandardMaterial3D


static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, kind := SoftShape.BALL, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, kind, top, bottom)


static func _part(shapes: Array, ice := false) -> MeshInstance3D:
	return FrostBody._part(shapes, ice)


## What the giant hurls: ice, pale and shining.
static func splinter() -> StandardMaterial3D:
	if _splinter == null:
		_splinter = StandardMaterial3D.new()
		_splinter.albedo_color = Color(0.66, 0.88, 1.0)
		_splinter.roughness = 0.12
		_splinter.emission_enabled = true
		_splinter.emission = Color(0.12, 0.28, 0.4)
	return _splinter


## The giant is of old ice, paler than what lives in the crevasses.
static func _old(shapes: Array) -> MeshInstance3D:
	for s: Dictionary in shapes:
		s.color = (s.color as Color).lerp(Color(0.72, 0.8, 0.88), 0.38)
	return _part(shapes, true)


## The Rimewarden from the feet up, looking along -Z, without her staff.
static func make_her() -> Node3D:
	var shapes: Array = [
		_s(Vector3(0.2, 0.26, 0.36), Vector3(-0.12, 0.12, -0.04), LEATHER, Vector3.ZERO, SoftShape.CUSHION), _s(Vector3(0.2, 0.26, 0.36), Vector3(0.12, 0.12, -0.04), LEATHER, Vector3.ZERO, SoftShape.CUSHION),
		_s(Vector3(0.66, 0.92, 0.56), Vector3(0, 0.6, 0.03), COAT.darkened(0.12), Vector3.ZERO, Vector2(0.55, 0.85), 0.66, 1.0),  # the skirt of her coat
		_s(Vector3(0.7, 0.13, 0.6), Vector3(0, 0.19, 0.03), FUR, Vector3.ZERO, SoftShape.PILL),
		_s(Vector3(0.5, 0.66, 0.34), Vector3(0, 1.2, 0), COAT, Vector3.ZERO, Vector2(0.65, 0.8), 1.0, 0.85),
		_s(Vector3(0.1, 1.05, 0.05), Vector3(0, 0.93, -0.2), FUR, Vector3(-0.09, 0, 0), SoftShape.PILL),
		_s(Vector3(0.52, 0.08, 0.37), Vector3(0, 0.97, 0), LEATHER, Vector3.ZERO, Vector2(0.5, 0.8)), _s(Vector3(0.12, 0.1, 0.05), Vector3(0, 0.97, -0.2), Color("#b9c2cc")),
		_s(Vector3(0.68, 0.24, 0.46), Vector3(0, 1.5, 0.01), FUR, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.3, 0.2, 0.2), Vector3(-0.22, 1.48, -0.1), FUR.darkened(0.04)), _s(Vector3(0.3, 0.2, 0.2), Vector3(0.22, 1.48, -0.1), FUR.darkened(0.04)),
		_s(Vector3(0.31, 0.4, 0.33), Vector3(0, 1.76, 0), SKIN, Vector3.ZERO, Vector2(0.86, 0.92), 1.0, 0.8), _s(Vector3(0.06, 0.11, 0.09), Vector3(0, 1.74, -0.175), SKIN.darkened(0.06)),
		_s(Vector3(0.13, 0.025, 0.03), Vector3(0, 1.645, -0.155), Color("#8d5f5c"), Vector3.ZERO, SoftShape.PILL),
		_s(Vector3(0.37, 0.24, 0.36), Vector3(0, 1.9, 0.045), HAIR), _s(Vector3(0.36, 0.38, 0.2), Vector3(0, 1.78, 0.13), HAIR.darkened(0.05)),
		_s(Vector3(0.09, 0.34, 0.12), Vector3(-0.165, 1.76, -0.03), HAIR, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.09, 0.34, 0.12), Vector3(0.165, 1.76, -0.03), HAIR, Vector3.ZERO, SoftShape.PILL)]
	for i in 6:  # her plait, down her back
		shapes.append(_s(Vector3(0.14 - 0.012 * i, 0.17, 0.13 - 0.01 * i), Vector3(0.02 * (1 if i % 2 == 0 else -1), 1.62 - i * 0.13, 0.27 - 0.008 * i), HAIR.darkened(0.03 * (i % 2)), Vector3(0, 0, 0.3 if i % 2 == 0 else -0.3)))
	for side: float in [-1.0, 1.0]:
		shapes.append(_s(Vector3(0.075, 0.035, 0.03), Vector3(side * 0.075, 1.775, -0.155), Color("#f3f6f8"), Vector3.ZERO, SoftShape.PILL))
		shapes.append(_s(Vector3(0.036, 0.04, 0.03), Vector3(side * 0.075, 1.775, -0.165), Color("#3f79a8")))
		shapes.append(_s(Vector3(0.11, 0.028, 0.04), Vector3(side * 0.08, 1.825, -0.16), HAIR.darkened(0.12), Vector3(0, 0, side * 0.32), SoftShape.PILL))  # (she frowns)
	var out := Node3D.new()
	out.add_child(FrostView._part(shapes))
	var crown: Array = []
	for i in 9:
		var a := (i - 4) * 0.36
		crown.append(_s(Vector3(0.06, 0.3 - 0.035 * absf(i - 4), 0.06), Vector3(sin(a) * 0.19, 1.99 + 0.02 * (4 - absf(i - 4)), 0.02 - cos(a) * 0.17), ICE.lightened(0.35), Vector3(-cos(a) * 0.3, 0, -sin(a) * 0.35), SoftShape.BLOCK, 0.12, 1.0))
	out.add_child(_part(crown, true))
	return out


## An arm in her sleeve: its shoulder at the origin, along -Y.
static func _sleeve() -> MeshInstance3D:
	return FrostView._part([_s(Vector3(0.18, 0.44, 0.2), Vector3(0, -0.18, 0), COAT.lightened(0.05), Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.17, 0.38, 0.18), Vector3(0, -0.44, -0.05), COAT, Vector3(0.25, 0, 0), SoftShape.PILL),
		_s(Vector3(0.21, 0.1, 0.21), Vector3(0, -0.6, -0.09), FUR, Vector3(0.25, 0, 0), SoftShape.PILL), _s(Vector3(0.13, 0.15, 0.14), Vector3(0, -0.7, -0.12), LEATHER)])


func build(p_kind: String) -> void:
	super(p_kind)
	for s in _shards:
		s.queue_free()
	_shards.clear()
	_rest.clear()
	_eye.visible = false
	_eye_mat.albedo_color = LOOK
	add_child(_body)
	if kind == Rimewarden.GIANT:
		_build_giant()
	else:
		_build_her()


func _build_her() -> void:
	_body.add_child(make_her())
	for side: float in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.32, 1.42, 0)
		_body.add_child(arm)
		arm.add_child(_sleeve())
		_legs.append(arm)  # (her arms, in this case)
	_staff.position = Vector3(0, -0.7, -0.12)
	_legs[1].add_child(_staff)
	_staff.add_child(_part([_s(Vector3(0.07, 2.1, 0.07), Vector3(0, 0.25, 0), ICE.lightened(0.15), Vector3.ZERO, SoftShape.BLOCK), _s(Vector3(0.06, 0.06, 0.34), Vector3(0, 1.28, -0.14), DEEP, Vector3.ZERO, SoftShape.BLOCK),
		_s(Vector3(0.05, 0.4, 0.05), Vector3(0, 1.42, 0), ICE.lightened(0.4), Vector3(0.2, 0, 0), SoftShape.BLOCK, 0.1, 1.0), _s(Vector3(0.05, 0.28, 0.05), Vector3(0, 1.36, 0.06), ICE.lightened(0.3), Vector3(0.7, 0, 0), SoftShape.BLOCK, 0.1, 1.0)], true))
	_staff.add_child(FrostView._part([_s(Vector3(0.18, 0.05, 0.18), Vector3(0, 1.18, -0.28), Color("#454b55"), Vector3.ZERO, SoftShape.DISC), _s(Vector3(0.18, 0.05, 0.18), Vector3(0, 0.93, -0.28), Color("#454b55"), Vector3.ZERO, SoftShape.DISC),
		_s(Vector3(0.02, 0.24, 0.02), Vector3(0.07, 1.05, -0.28), Color("#454b55")), _s(Vector3(0.02, 0.24, 0.02), Vector3(-0.07, 1.05, -0.28), Color("#454b55"))], 0.3))
	_lamp = MeshInstance3D.new()
	_lamp.mesh = _eye.mesh
	_lamp.material_override = _eye_mat
	_lamp.scale = Vector3.ONE * 0.5
	_lamp.position = Vector3(0, 1.05, -0.28)
	_staff.add_child(_lamp)
	_lamp_light = DeepPlacesView._omni(LOOK, 6.0, 0.9)
	_lamp_light.position = Vector3(0, 1.05, -0.4)
	_staff.add_child(_lamp_light)


func _build_giant() -> void:
	# Its middle is its hip, 3.3 up.
	_body.position.y = 3.3
	var ice: Array = [_s(Vector3(3.0, 1.3, 2.2), Vector3(0, 0.1, 0), DEEP.lightened(0.12), Vector3.ZERO, SoftShape.CUSHION), _s(Vector3(2.5, 1.5, 1.9), Vector3(0, 1.0, 0.1), DEEP.lightened(0.2), Vector3.ZERO, SoftShape.CUSHION),
		_s(Vector3(4.6, 1.7, 2.5), Vector3(0, 3.35, 0.3), DEEP.lightened(0.14), Vector3.ZERO, SoftShape.BLOCK, 0.85, 1.0), _s(Vector3(1.4, 2.2, 1.2), Vector3(-1.45, 2.4, -0.55), ICE.darkened(0.15), Vector3(0, 0, 0.16), SoftShape.BLOCK, 1.0, 0.7), _s(Vector3(1.4, 2.2, 1.2), Vector3(1.45, 2.4, -0.55), ICE.darkened(0.15), Vector3(0, 0, -0.16), SoftShape.BLOCK, 1.0, 0.7),
		_s(Vector3(3.4, 2.5, 1.3), Vector3(0, 2.4, 0.9), DEEP, Vector3.ZERO, SoftShape.BLOCK),
		_s(Vector3(1.5, 1.5, 1.5), Vector3(0, 4.85, -0.25), ICE.darkened(0.05), Vector3.ZERO, SoftShape.BLOCK, 0.85, 1.0), _s(Vector3(1.3, 0.5, 0.9), Vector3(0, 4.25, -0.65), DEEP.lightened(0.1), Vector3(0.15, 0, 0), SoftShape.BLOCK, 1.0, 0.8), _s(Vector3(1.6, 0.3, 0.5), Vector3(0, 5.2, -0.9), DEEP.lightened(0.25), Vector3(0.2, 0, 0), SoftShape.BLOCK)]
	for i in 7:  # a crown of its own
		var a := (i - 3) * 0.5
		ice.append(_s(Vector3(0.34, 1.5 - 0.22 * absf(i - 3), 0.34), Vector3(sin(a) * 0.75, 5.9 - 0.12 * absf(i - 3), 0.0 - cos(a) * 0.45), ICE.lightened(0.25), Vector3(-cos(a) * 0.2, 0, -sin(a) * 0.4), SoftShape.BLOCK, 0.1, 1.0))
	for i in 6:  # splinters over its shoulders and back
		var side := -1.0 if i % 2 == 0 else 1.0
		ice.append(_s(Vector3(0.5, 1.9 - 0.2 * i, 0.5), Vector3(side * (1.9 - 0.3 * (i / 2)), 4.4, 0.6 + 0.35 * (i / 2)), ICE.lightened(0.1 * (i % 3)), Vector3(0.5 + 0.1 * i, 0, -side * 0.45), SoftShape.BLOCK, 0.12, 1.0))
	_body.add_child(_old(ice))
	_body.add_child(_part([_s(Vector3(4.7, 0.55, 2.4), Vector3(0, 4.15, 0.4), SNOW, Vector3.ZERO, SoftShape.CUSHION), _s(Vector3(1.4, 0.35, 1.3), Vector3(0, 5.55, -0.1), SNOW), _s(Vector3(2.9, 0.4, 2.2), Vector3(0, 0.75, 0.05), SNOW, Vector3.ZERO, SoftShape.CUSHION)]))
	_core_man = make_her()
	_core_man.position = Vector3(0, 1.25, -0.75)
	_core_man.scale = Vector3.ONE * 1.05
	_body.add_child(_core_man)
	var pane := MeshInstance3D.new()  # (she stands behind clear ice)
	pane.mesh = SoftShape.mesh([_s(Vector3(1.7, 2.5, 1.0), Vector3(0, 2.35, -0.95), Color(0.7, 0.9, 1.0), Vector3.ZERO, SoftShape.CUSHION)])
	pane.material_override = FrostView._clear_ice(0.22)
	_body.add_child(pane)
	for side: float in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		e.mesh = _eye.mesh
		e.material_override = _eye_mat
		e.position = Vector3(side * 0.36, 4.88, -0.98)
		e.scale = Vector3(1.7, 1.1, 0.8)
		e.rotation.z = side * 0.35
		_body.add_child(e)
	_lamp_light = DeepPlacesView._omni(LOOK, 14.0, 1.4)
	_lamp_light.position = Vector3(0, 2.6, -2.4)
	_body.add_child(_lamp_light)
	for side: float in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.95, 3.3, 0)
		add_child(leg)
		leg.add_child(_old([_s(Vector3(1.25, 1.9, 1.35), Vector3(0, -0.85, 0), DEEP.lightened(0.16), Vector3.ZERO, SoftShape.BLOCK), _s(Vector3(1.45, 1.7, 1.5), Vector3(side * 0.08, -2.35, 0), ICE.darkened(0.2), Vector3.ZERO, SoftShape.BLOCK, 0.85, 1.0), _s(Vector3(1.6, 0.6, 2.0), Vector3(side * 0.08, -3.05, -0.25), DEEP.lightened(0.05), Vector3.ZERO, SoftShape.BLOCK)]))
		leg.add_child(_part([_s(Vector3(1.4, 0.3, 1.4), Vector3(side * 0.05, -1.55, 0), SNOW, Vector3.ZERO, SoftShape.CUSHION)]))
		_legs.append(leg)
		var upper := _old([_s(Vector3(1.05, 1.0, 1.05), Vector3.ZERO, DEEP.lightened(0.16), Vector3.ZERO, SoftShape.BLOCK, 0.9, 1.05)])
		var lower := _old([_s(Vector3(1.25, 1.0, 1.25), Vector3.ZERO, ICE.darkened(0.16), Vector3.ZERO, SoftShape.BLOCK, 1.15, 0.8)])
		var fist := Node3D.new()
		var knuckles: Array = [_s(Vector3(1.9, 1.7, 1.9), Vector3.ZERO, ICE.darkened(0.05), Vector3.ZERO, SoftShape.BLOCK)]
		for k in 4:
			knuckles.append(_s(Vector3(0.42, 0.9, 0.5), Vector3((k - 1.5) * 0.46, -0.6, -0.85), ICE.lightened(0.15), Vector3(0.3, 0, 0), SoftShape.BLOCK, 1.0, 0.7))
		fist.add_child(_old(knuckles))
		for n: Node3D in [upper, lower, fist]:
			n.top_level = true
			add_child(n)
		_arms.append([upper, lower, fist])
	_breath = CPUParticles3D.new()
	_breath.amount = 130
	_breath.lifetime = 0.9
	_breath.local_coords = false
	_breath.direction = Vector3(0, -0.28, -1)
	_breath.spread = rad_to_deg(Rimewarden.BREATH_WIDE) * 0.8
	_breath.gravity = Vector3.ZERO
	_breath.initial_velocity_min = 14.0
	_breath.initial_velocity_max = 21.0
	_breath.scale_amount_min = 0.7
	_breath.scale_amount_max = 2.4
	var puff := QuadMesh.new()
	puff.size = Vector2(0.9, 0.9)
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	white.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	white.albedo_color = Color(0.86, 0.95, 1.0, 0.34)
	white.albedo_texture = RimeView.puff()
	puff.material = white
	_breath.mesh = puff
	_breath.position = Vector3(0, 4.4, -1.1)
	_breath.emitting = false
	_body.add_child(_breath)


func show_state(s: Dictionary, delta: float, first: bool) -> void:
	super(s, delta, first)
	var act: String = s.act
	var t: float = _seen.at
	if act == "hop":  # (it goes in a bow: no smoothing it away)
		position = position.lerp(s.pos, 1.0 - exp(-delta * 25.0))
	var ease := 1.0 - exp(-delta * 11.0)
	var warns := 0.0
	match act:
		"aim":
			warns = clampf(t / 0.8, 0.0, 1.0)
		"go":
			warns = 1.0
		"lance", "nova", "slam", "sweep", "hurl":
			warns = clampf(t / 0.7, 0.0, 1.0)
		"breath":
			warns = clampf(t / Rimewarden.BREATH_AT, 0.0, 1.0)
		"surge":
			warns = 1.0
	var tone := LOOK.lerp(WARNS, warns) if not act in ["reel", "rest"] else LOOK.darkened(0.65)
	_eye_mat.albedo_color = tone
	_lamp_light.light_color = tone
	if kind == Rimewarden.GIANT:
		_show_giant(s, act, t, ease, delta, first)
	else:
		_show_her(act, t, ease)


func _show_her(act: String, t: float, ease: float) -> void:
	var lean := 0.0
	var left := Vector3(0.1 * sin(_time * 1.6), 0, -0.12)
	var right := Vector3(0.55, 0, 0.1)  # (rests on her staff)
	var up := 0.0
	match act:
		"aim":
			lean = 0.3
			right = Vector3(-0.7, 0, 0.3)
			left = Vector3(-0.5, 0, -0.4)
		"go":
			lean = -0.45
			right = Vector3(1.5, 0, 0.1)
			left = Vector3(-0.9, 0, -0.5)
		"hop":
			lean = -0.2
			left = Vector3(0.4, 0, -1.4)
			right = Vector3(0.4, 0, 1.4)
		"lance":
			lean = 0.18 if t < Rimewarden.LANCE_LOCK else -0.2
			right = Vector3(-0.9, 0, 0.4) if t < Rimewarden.LANCE_LOCK else Vector3(1.65, 0, 0)
			left = Vector3(1.4, 0, -0.1)
		"nova":
			right = Vector3(2.7, 0, 0.1)
			left = Vector3(2.5, 0, -0.3)
			up = 0.12
		"surge":
			right = Vector3(2.9, 0, 0.2 + 0.1 * sin(_time * 5.0))
			left = Vector3(2.8, 0, -0.35)
		"rest":
			lean = -0.22
			right = Vector3(0.9, 0, 0.0)
		"reel":  # (on one knee, holding on to her staff)
			lean = -0.5
			up = -0.4
			right = Vector3(1.5, 0, 0.0)
			left = Vector3(0.7, 0, 0.2)
	_body.rotation.x = lerpf(_body.rotation.x, lean, ease)
	_body.position.y = lerpf(_body.position.y, up + 0.015 * sin(_time * 1.8), ease)
	_legs[0].rotation = _legs[0].rotation.lerp(left, ease)
	_legs[1].rotation = _legs[1].rotation.lerp(right, ease)
	# The staff stands upright however she holds it, but points where she throws.
	_staff.rotation.x = lerpf(_staff.rotation.x, -_legs[1].rotation.x - _body.rotation.x - (1.35 if act == "go" or act == "lance" and t >= Rimewarden.LANCE_LOCK else 0.0), ease)


func _show_giant(s: Dictionary, act: String, t: float, ease: float, delta: float, first: bool) -> void:
	var down := smoothstep(0.0, 0.6, t) if act == "reel" else 0.0
	var walk := act == "stalk"
	var hip := lerpf(3.3 + (0.12 * absf(sin(_time * 2.6)) if walk else 0.0), 1.3, down)
	_body.position = _body.position.lerp(Vector3(0, hip, 0.6 * down), 1.0 if first else ease)
	var lean := -1.25 * down
	match act:
		"slam":
			lean = 0.28 if t < Rimewarden.SLAM - 0.2 else -0.5
		"breath":
			lean = 0.22 if t < Rimewarden.BREATH_AT else -0.22
		"hurl":
			lean = 0.25 if t < 0.65 else -0.3
		"stalk":
			lean = -0.06 + 0.03 * sin(_time * 2.6)
	_body.rotation.x = lerpf(_body.rotation.x, lean, ease)
	_body.rotation.z = lerpf(_body.rotation.z, 0.06 * sin(_time * 2.6) if walk else 0.0, ease)
	_core_man.rotation.y = 0.15 * sin(_time * 1.3)
	for i in 2:
		_legs[i].position.y = lerpf(_legs[i].position.y, lerpf(3.3, 1.5, down), ease)
		_legs[i].rotation.x = lerpf(_legs[i].rotation.x, 0.42 * sin(_time * 2.6 + i * PI) if walk else 1.1 * down, ease)
	if walk and int(_time * 2.6 / PI) != int(_heard_step):
		_heard_step = _time * 2.6 / PI
		BlockEffects.sound(self, global_position, CombatSfx.pick("boom"), -7.0).pitch_scale = 0.55
	_breath.emitting = act == "breath" and t > Rimewarden.BREATH_AT and t < Rimewarden.BREATH - 0.3
	var frame := global_transform
	for i in 2:
		# (the rules' hand 0 is at -X of a giant that looks along +Z: on this body, which looks along -Z, that is +X)
		var side := 1.0 if i == 0 else -1.0
		var size := scale.x
		var hand := position + (Rimewarden.hand(Vector3.ZERO, float(s.yaw), act, t, i)) * size
		hand = get_parent().global_transform * hand if get_parent() is Node3D else hand
		var shoulder := _body.global_transform * Vector3(side * 2.35, 3.5, 0.2)
		var fist: Node3D = _arms[i][2]
		var at := hand if first else fist.global_position.lerp(hand, 1.0 - exp(-delta * 22.0))
		var bend := (shoulder + at) * 0.5 + frame.basis * Vector3(side * 1.1, 0.3, 0.9)
		_limb(_arms[i][0], shoulder, bend, size)
		_limb(_arms[i][1], bend, at, size)
		fist.global_transform = Transform3D(Basis(frame.basis.get_rotation_quaternion()).scaled(Vector3.ONE * size), at)


## Stretches `n` (one block high, its middle at the origin) from `a` to `b`.
static func _limb(n: Node3D, a: Vector3, b: Vector3, size: float) -> void:
	var way := b - a
	var long := maxf(way.length(), 0.05)
	var q := Quaternion(Vector3.UP, way / long) if way.y / long > -0.999 else Quaternion(Vector3.RIGHT, PI)
	n.global_transform = Transform3D(Basis(q) * Basis.from_scale(Vector3(size, long * 1.12, size)), (a + b) * 0.5)
