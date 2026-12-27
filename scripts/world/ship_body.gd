class_name ShipBody
extends Node3D
## S14-2: the Mist Captain's ship as you see it: made of fog, so that it grows thinner as the light burns it away; its lanterns, the bank of
## fog it sails on, and the captain on the forecastle, who is no ghost at all: a big old seaman in a long coat. The bow points to -Z, the
## origin is its middle. And his crew, hands of mist (hand()). Only looks.

const HULL := Color(0.4, 0.5, 0.58)
const DECK := Color(0.55, 0.64, 0.7)
const SAIL := Color(0.74, 0.83, 0.88)
const ROPE := Color(0.3, 0.38, 0.45)
const LAMPS := Color(0.45, 1.0, 0.75)
const MIST := Color(0.5, 0.66, 0.78)
const LOOK := {"skin": Color(0.78, 0.58, 0.46), "hair": Color(0.72, 0.73, 0.74), "tunic": Color(0.12, 0.17, 0.27), "trousers": Color(0.2, 0.2, 0.24),
	"boots": Color(0.1, 0.09, 0.09), "eyes": Color(0.35, 0.55, 0.62), "figure": "man", "style": "short", "outfit": "jacket", "beard": "full"}
const GOLD := Color(0.85, 0.68, 0.3)
const BANK := 26

var captain := PersonFigure.new()
var _wood: StandardMaterial3D
var _cloth: StandardMaterial3D
var _ship := Node3D.new()
var _sails: Array[Node3D] = []
var _bank: Array[MeshInstance3D] = []
var _lights: Array[OmniLight3D] = []
var _smoke: CPUParticles3D
var _time := 0.0
var _seen := 0.0


func _init() -> void:
	_wood = _fog_material(0.9)
	_cloth = _fog_material(0.75)
	_cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_child(_ship)
	_ship.scale = Vector3.ONE * 1.25
	_ship.add_child(_with(_wood, _hull()))
	var at: Array[float] = [-4.6, 0.4, 5.0]
	var high: Array[float] = [10.0, 12.0, 8.5]
	for i in 3:
		var mast := Node3D.new()
		mast.position = Vector3(0, 0.6, at[i])
		_ship.add_child(mast)
		mast.add_child(_with(_wood, [SoftShape.shape(Vector3(0.36, high[i], 0.36), Vector3(0, high[i] / 2.0, 0), ROPE, Vector3.ZERO, SoftShape.PILL, 0.6, 1.0)]))
		var sails: Array = []
		for k in 2:
			var wide: float = [6.4, 7.4, 5.2][i] * (1.0 - 0.24 * k)
			var y: float = high[i] * [0.36, 0.71][k]
			var tall: float = high[i] * 0.31
			sails.append(SoftShape.shape(Vector3(wide + 0.8, 0.2, 0.2), Vector3(0, y + tall * 0.52, 0), ROPE, Vector3.ZERO, SoftShape.PILL))
			sails.append(SoftShape.shape(Vector3(wide, tall, 0.3), Vector3(0, y + tall * 0.02, -0.25), SAIL, Vector3.ZERO, SoftShape.BLOCK, 0.88, 1.0))
			for s: float in [-0.25, 0.25]:
				sails.append(SoftShape.shape(Vector3(0.07, tall * 0.96, 0.32), Vector3(s * wide, y, -0.26), SAIL.darkened(0.16), Vector3.ZERO, SoftShape.BLOCK))
			for t in 5:  # its torn lower edge
				var long := tall * (0.28 + 0.2 * sin(t * 2.7 + i + k))
				sails.append(SoftShape.shape(Vector3(wide * 0.17, long, 0.16), Vector3((t - 2) * wide * 0.195, y - tall * 0.48, -0.25), SAIL.darkened(0.06), Vector3.ZERO, SoftShape.BLOCK, 1.0, 0.35))
		var cloth := _with(_cloth, sails)
		mast.add_child(cloth)
		_sails.append(cloth)
	_ship.add_child(_with(_wood, [SoftShape.shape(Vector3(0.26, 5.2, 0.26), Vector3(0, 2.6, -9.8), ROPE, Vector3(-1.15, 0, 0), SoftShape.PILL, 0.5, 1.0)]))  # the bowsprit
	for spot: Vector3 in [Vector3(0, 3.7, 8.4), Vector3(1.9, 2.4, -6.6), Vector3(-1.9, 2.4, -6.6)]:
		var glow := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.24
		ball.height = 0.56
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = LAMPS
		ball.material = m
		glow.mesh = ball
		glow.position = spot
		_ship.add_child(glow)
		var l := OmniLight3D.new()
		l.light_color = LAMPS
		l.omni_range = 6.0
		l.position = spot + Vector3(0, 0.3, 0)
		_ship.add_child(l)
		_lights.append(l)
	captain.build(LOOK)
	captain.add_child(PersonFigure._part(_coat()))
	captain._head.add_child(PersonFigure._part(_hat()))
	captain.scale = Vector3.ONE * 1.75
	captain.position = Vector3(0, 1.75, -5.7)
	_ship.add_child(captain)
	var warm := OmniLight3D.new()  # (he carries no light he would admit to; but one must see him)
	warm.light_color = Color(1.0, 0.86, 0.68)
	warm.light_energy = 1.3
	warm.omni_range = 4.0
	warm.position = Vector3(0.3, 1.5, -1.3)
	captain.add_child(warm)
	var soft := MistBanks._soft()
	for i in BANK:
		var q := MeshInstance3D.new()
		var quad := QuadMesh.new()
		var a := TAU * i / BANK
		quad.size = Vector2.ONE * (8.0 + 3.0 * sin(i * 5.1))
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_texture = soft
		m.albedo_color = Color(0.5, 0.6, 0.7, 0.3)
		quad.material = m
		q.mesh = quad
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.set_meta("at", Vector3(sin(a) * (4.0 + 3.0 * absf(sin(i * 1.7))), -3.4 + 0.9 * sin(i * 2.3), cos(a) * 11.0))
		add_child(q)
		_bank.append(q)
	_smoke = _burning(soft)
	_ship.add_child(_smoke)


static func _fog_material(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	m.albedo_color = Color(1, 1, 1, alpha)
	m.emission_enabled = true
	m.emission = Color(0.36, 0.5, 0.6)
	m.emission_energy_multiplier = 0.4
	m.rim_enabled = true
	m.rim = 0.6
	return m


static func _with(m: Material, shapes: Array) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = SoftShape.mesh(shapes)
	out.material_override = m
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


static func _hull() -> Array:
	var out: Array = [
		SoftShape.shape(Vector3(5.2, 4.6, 19.0), Vector3(0, -1.2, 0), HULL, Vector3.ZERO, Vector2(0.75, 0.8), 1.0, 0.45),
		SoftShape.shape(Vector3(4.6, 0.4, 16.0), Vector3(0, 0.95, 0), DECK, Vector3.ZERO, SoftShape.BLOCK),
		SoftShape.shape(Vector3(4.5, 1.5, 4.6), Vector3(0, 1.35, 6.9), HULL.lightened(0.06), Vector3.ZERO, SoftShape.BLOCK),
		SoftShape.shape(Vector3(3.6, 1.2, 3.6), Vector3(0, 1.1, -6.0), HULL.lightened(0.06), Vector3.ZERO, SoftShape.BLOCK, 1.0, 0.9),
		SoftShape.shape(Vector3(0.5, 3.0, 1.2), Vector3(0, -1.4, 9.4), ROPE, Vector3.ZERO, SoftShape.BLOCK)]
	for side: float in [-1.0, 1.0]:
		out.append(SoftShape.shape(Vector3(0.22, 0.26, 17.0), Vector3(side * 2.45, 1.2, 0), GOLD.darkened(0.35), Vector3.ZERO, SoftShape.PILL))
		for i in 5:
			out.append(SoftShape.shape(Vector3(0.2, 0.7, 0.8), Vector3(side * 2.5, -0.2, -5.0 + i * 2.5), ROPE.darkened(0.3), Vector3.ZERO, SoftShape.BLOCK))
	for x: float in [-1.3, 0.0, 1.3]:
		out.append(SoftShape.shape(Vector3(0.8, 0.8, 0.2), Vector3(x, 1.5, 9.2), LAMPS.darkened(0.15), Vector3.ZERO, SoftShape.BLOCK))
	return out


## His long coat with its two rows of buttons, over the figure's jacket.
static func _coat() -> Array:
	var blue: Color = LOOK.tunic
	var out: Array = [
		SoftShape.shape(Vector3(0.66, 0.66, 0.48), Vector3(0, 0.7, 0.02), blue, Vector3.ZERO, Vector2(0.45, 0.85), 0.68, 1.0),
		SoftShape.shape(Vector3(0.52, 0.56, 0.34), Vector3(0, 1.16, 0.0), blue, Vector3.ZERO, Vector2(0.6, 0.8), 1.0, 0.9),
		SoftShape.shape(Vector3(0.52, 0.07, 0.37), Vector3(0, 0.95, 0), Color(0.24, 0.15, 0.09), Vector3.ZERO, Vector2(0.5, 0.8)),
		SoftShape.shape(Vector3(0.1, 0.08, 0.03), Vector3(0, 0.95, -0.19), GOLD, Vector3.ZERO, SoftShape.BLOCK),
		SoftShape.shape(Vector3(0.4, 0.14, 0.33), Vector3(0, 1.41, 0.02), blue.lightened(0.1), Vector3.ZERO, SoftShape.PILL)]
	for side: float in [-1.0, 1.0]:
		out.append(SoftShape.shape(Vector3(0.2, 0.05, 0.22), Vector3(side * 0.25, 1.4, 0), GOLD, Vector3(0, 0, side * -0.2), SoftShape.DISC))
		for y: float in [1.06, 1.17, 1.28]:
			out.append(SoftShape.shape(Vector3.ONE * 0.035, Vector3(side * 0.09, y, -0.172), GOLD))
	return out


static func _hat() -> Array:
	var blue := Color(0.09, 0.12, 0.2)
	return [SoftShape.shape(Vector3(0.44, 0.13, 0.44), Vector3(0, 0.18, 0.01), blue, Vector3.ZERO, Vector2(0.7, 1.0)),
		SoftShape.shape(Vector3(0.56, 0.12, 0.52), Vector3(0, 0.25, 0.01), blue.lightened(0.05), Vector3.ZERO, Vector2(0.6, 1.0)),
		SoftShape.shape(Vector3(0.45, 0.04, 0.45), Vector3(0, 0.165, 0.01), GOLD, Vector3.ZERO, SoftShape.DISC),
		SoftShape.shape(Vector3(0.36, 0.03, 0.2), Vector3(0, 0.12, -0.21), blue.darkened(0.4), Vector3(0.2, 0, 0), SoftShape.DISC),
		SoftShape.shape(Vector3(0.09, 0.09, 0.03), Vector3(0, 0.23, -0.225), GOLD.lightened(0.15), Vector3(0, 0, PI / 4.0), SoftShape.BLOCK)]


## Fog that streams off where the light burns it.
static func _burning(soft: Texture2D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 60
	p.lifetime = 1.6
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(2.0, 4.5, 8.0)
	p.position = Vector3(0, 3.0, 0)
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, 1.5, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.93, 0.75, 0.55))
	fade.set_color(1, Color(0.9, 0.95, 1.0, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 1.6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft
	q.material = m
	p.mesh = q
	return p


## How it is with him: MistShip's act and how long it has gone on, how much of the ship is left, and whether the light is on it.
func show_act(act: String, t: float, hull: float, lit: bool, delta: float) -> void:
	_time += delta
	var want := 1.0
	if act == "hide":
		want = 0.0
	elif act == "wreck":
		want = clampf(1.0 - t / 6.0, 0.0, 1.0)
	elif act == "away":
		want = clampf(1.0 - t / 7.0, 0.0, 1.0)
	_seen = move_toward(_seen, want, delta * 1.1)
	_ship.visible = _seen > 0.01
	var thick := _seen * (0.4 + 0.6 * hull)
	_wood.albedo_color.a = 0.95 * thick
	_cloth.albedo_color.a = 0.85 * thick
	var hot := 0.75 + 0.3 * sin(_time * 21.0) if lit else 0.3
	for m: StandardMaterial3D in [_wood, _cloth]:
		m.emission_energy_multiplier = lerpf(m.emission_energy_multiplier, hot, 1.0 - exp(-delta * 9.0))
		m.emission = m.emission.lerp(Color(0.85, 0.68, 0.42) if lit else Color(0.36, 0.5, 0.6), 1.0 - exp(-delta * 9.0))
	_smoke.emitting = lit or act == "wreck" and t < 4.0
	captain.visible = _seen > 0.35
	captain.arms_up = lit or act == "wreck"
	_ship.position.y = sin(_time * 0.9) * 0.5 - (t * t * 0.22 if act == "wreck" else 0.0)
	_ship.rotation = Vector3(sin(_time * 0.7) * 0.04 + (t * 0.07 if act == "wreck" else 0.0), 0, sin(_time * 0.8) * 0.06 + (t * 0.05 if act == "wreck" else 0.0))
	for i in _sails.size():
		_sails[i].scale = Vector3(1, 1, 1.0 + 0.2 * sin(_time * 1.7 + i))
	for i in _lights.size():
		_lights[i].light_energy = 0.55 * _seen
	for i in _bank.size():
		var at: Vector3 = _bank[i].get_meta("at")
		_bank[i].position = at + Vector3(sin(_time * 0.4 + i) * 1.2, sin(_time * 0.6 + i * 2.0) * 0.4, cos(_time * 0.3 + i * 1.3) * 1.2)
		((_bank[i].mesh as QuadMesh).material as StandardMaterial3D).albedo_color.a = 0.34 * (0.35 + 0.65 * _seen if act in ["sail", "hide"] else _seen)


## A hand of mist, about a block high: the palm towards -Z, fingers up, a wisp of an arm behind it.
static func hand() -> Node3D:
	var root := Node3D.new()
	var m := _fog_material(0.9)
	m.emission_energy_multiplier = 0.12
	var shapes: Array = [SoftShape.shape(Vector3(0.5, 0.52, 0.2), Vector3(0, 0, 0), MIST, Vector3.ZERO, SoftShape.CUSHION, 1.0, 0.75),
		SoftShape.shape(Vector3(0.13, 0.42, 0.14), Vector3(0.31, 0.08, -0.04), MIST, Vector3(-0.3, 0, -0.75), SoftShape.PILL, 0.7, 1.0),
		SoftShape.shape(Vector3(0.26, 0.8, 0.2), Vector3(0, -0.55, 0.1), MIST.darkened(0.12), Vector3(0.25, 0, 0), SoftShape.PILL, 1.0, 0.2)]
	for i in 4:
		shapes.append(SoftShape.shape(Vector3(0.115, [0.42, 0.52, 0.5, 0.38][i], 0.13), Vector3(-0.19 + i * 0.125, [0.4, 0.46, 0.45, 0.37][i], -0.05), MIST.lightened(0.1), Vector3(-0.35, 0, 0.16 - i * 0.1), SoftShape.PILL, 0.7, 1.0))
	root.add_child(_with(m, shapes))
	root.add_child(puff(1.9, Color(0.5, 0.62, 0.74, 0.35)))
	return root


static func puff(size: float, color: Color) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = MistBanks._soft()
	m.albedo_color = color
	quad.material = m
	q.mesh = quad
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return q


## A ball of fog in flight.
static func ball() -> Node3D:
	var root := Node3D.new()
	for i in 4:
		var p := puff([2.6, 1.7, 1.5, 1.3][i], [Color(0.45, 0.58, 0.72, 0.5), Color(0.75, 0.86, 0.95, 0.85), Color(0.6, 0.75, 0.88, 0.8), Color(0.9, 0.96, 1.0, 0.85)][i])
		p.position = Vector3(0, 0, 0) if i == 0 else Vector3(sin(i * 2.1), cos(i * 2.1), 0) * 0.28
		root.add_child(p)
	return root
