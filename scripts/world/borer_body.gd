class_name BorerBody
extends CrystalBody
## S27-3: how Madam Gilt's digging machine looks (Borer): a barrel of brass and iron on tracks, with a drill of six steel jaws that open like a flower over the furnace in
## it, and herself at the wheel; its three lamps; her powder kegs. Under the sand only a great ridge of it is seen. Only looks.

const IRON := Color("#474b55")
const DARK_IRON := Color("#2f323a")
const BRASS := Color("#c2913f")
const GOLD := Color("#f2c14e")
const PLUM := Color("#7a2f52")
const WINE := Color("#5a2140")
const STEEL := Color("#aab2bd")
const WOOD := Color("#7a5232")
const FIRE := Color(1.0, 0.5, 0.15)
const LAMPLIGHT := Color(1.0, 0.86, 0.5)
const JAWS := 6
## How long the whole of it is from its middle to where the jaws hang, and how deep it stands in the great hole.
const NOSE := 2.5
const SUNK := -0.9

## Which stage of the fight it is (0 to 2); CombatView says.
var stage := 0
## As the host said last: where it is and how it is turned (for its lamps).
var said_at := Vector3.ZERO
var said_yaw := 0.0

var _hull := Node3D.new()
var _drill := Node3D.new()
var _jaws: Array[Node3D] = []
var _tracks: Array[MeshInstance3D] = []
var _gears: Array[Node3D] = []
var _ring: Node3D
var _her: Node3D
var _furnace: MeshInstance3D
var _furnace_mat: StandardMaterial3D
var _fire: OmniLight3D
var _smoke: CPUParticles3D
var _dust: CPUParticles3D
var _mound: Node3D
var _keg: Node3D
var _glass: MeshInstance3D
var _glass_mat: StandardMaterial3D
var _which := -1
var _up := 1.0
var _was := Vector3.INF
var _turns := 0.0


static func _s(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, shape := SoftShape.BLOCK, top := 1.0, bottom := 1.0) -> Dictionary:
	return SoftShape.shape(size, at, color, turn, shape, top, bottom)


static func _metal(shapes: Array) -> MeshInstance3D:
	return FrostView._part(shapes, 0.45, 0.45)


static func _cloth(shapes: Array) -> MeshInstance3D:
	return FrostView._part(shapes, 0.0, 0.85)


## Madam Gilt from the feet up, looking along -Z: a long plum coat with gold braid, a tall hat with digger's goggles on it, rings on every finger, and a smile.
static func make_her() -> Node3D:
	var skin := Color("#dba98a")
	var hair := Color("#a8452a")
	var b := SoftShape.BALL
	var shapes: Array = [
		_s(Vector3(0.2, 0.3, 0.36), Vector3(-0.12, 0.15, -0.03), DARK_IRON, Vector3.ZERO, SoftShape.CUSHION), _s(Vector3(0.2, 0.3, 0.36), Vector3(0.12, 0.15, -0.03), DARK_IRON, Vector3.ZERO, SoftShape.CUSHION),
		_s(Vector3(0.74, 0.86, 0.62), Vector3(0, 0.63, 0.04), WINE, Vector3.ZERO, Vector2(0.55, 0.85), 0.62, 1.0), _s(Vector3(0.77, 0.07, 0.65), Vector3(0, 0.24, 0.04), GOLD, Vector3.ZERO, SoftShape.PILL),
		_s(Vector3(0.52, 0.62, 0.38), Vector3(0, 1.22, 0), PLUM, Vector3.ZERO, Vector2(0.65, 0.8), 1.0, 0.8), _s(Vector3(0.5, 0.1, 0.4), Vector3(0, 0.98, 0), DARK_IRON, Vector3.ZERO, Vector2(0.5, 0.8)), _s(Vector3(0.14, 0.12, 0.05), Vector3(0, 0.98, -0.21), GOLD),
		_s(Vector3(0.62, 0.2, 0.44), Vector3(0, 1.49, 0), PLUM.lightened(0.1), Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.28, 0.24, 0.14), Vector3(0, 1.46, -0.17), Color("#f4ead2"), Vector3.ZERO, b), _s(Vector3(0.09, 0.09, 0.05), Vector3(0, 1.5, -0.25), GOLD, Vector3.ZERO, b),
		_s(Vector3(0.33, 0.4, 0.34), Vector3(0, 1.76, 0), skin, Vector3.ZERO, Vector2(0.86, 0.92), 1.0, 0.82), _s(Vector3(0.07, 0.08, 0.09), Vector3(0, 1.75, -0.18), skin.darkened(0.08), Vector3.ZERO, b),
		SoftShape.curve(0.17, 0.035, 0.035, 0.05, Vector3(0, 1.645, -0.17), Color("#b03a48")),
		_s(Vector3(0.46, 0.42, 0.34), Vector3(0, 1.76, 0.1), hair, Vector3.ZERO, b), _s(Vector3(0.2, 0.34, 0.24), Vector3(-0.2, 1.62, 0.07), hair.darkened(0.08), Vector3.ZERO, b), _s(Vector3(0.2, 0.34, 0.24), Vector3(0.2, 1.62, 0.07), hair.darkened(0.08), Vector3.ZERO, b),
		_s(Vector3(0.06, 0.3, 0.1), Vector3(-0.17, 1.84, -0.1), Color("#efe6da"), Vector3(0, 0, 0.25), SoftShape.PILL),  # (a white lock)
		_s(Vector3(0.66, 0.05, 0.62), Vector3(0, 1.95, 0.02), WINE, Vector3.ZERO, SoftShape.DISC), _s(Vector3(0.4, 0.42, 0.4), Vector3(0, 2.15, 0.03), WINE, Vector3(-0.06, 0, 0), SoftShape.DISC, 1.12, 1.0), _s(Vector3(0.43, 0.09, 0.43), Vector3(0, 2.01, 0.025), GOLD, Vector3.ZERO, SoftShape.DISC)]
	for side: float in [-1.0, 1.0]:
		shapes.append(_s(Vector3(0.07, 0.05, 0.03), Vector3(side * 0.08, 1.79, -0.16), Color("#f6f3ec"), Vector3.ZERO, b))
		shapes.append(_s(Vector3(0.036, 0.042, 0.03), Vector3(side * 0.08, 1.79, -0.172), Color("#3c7a4e"), Vector3.ZERO, b))
		shapes.append(_s(Vector3(0.1, 0.026, 0.04), Vector3(side * 0.085, 1.845 + side * 0.012, -0.165), hair.darkened(0.25), Vector3(0, 0, side * 0.22), SoftShape.PILL))
		shapes.append(_s(Vector3(0.05, 0.1, 0.05), Vector3(side * 0.185, 1.66, -0.05), GOLD, Vector3.ZERO, b))
		shapes.append(_s(Vector3(0.17, 0.17, 0.09), Vector3(side * 0.1, 2.1, -0.19), BRASS, Vector3.ZERO, b))  # (the goggles)
		shapes.append(_s(Vector3(0.12, 0.12, 0.06), Vector3(side * 0.1, 2.1, -0.225), Color("#7fd8d0"), Vector3.ZERO, b))
		shapes.append(_s(Vector3(0.19, 0.46, 0.21), Vector3(side * 0.34, 1.27, -0.07), PLUM, Vector3(0.45, 0, side * 0.22), SoftShape.PILL))
		shapes.append(_s(Vector3(0.16, 0.4, 0.17), Vector3(side * 0.34, 1.1, -0.29), PLUM.lightened(0.05), Vector3(1.35, 0, side * -0.1), SoftShape.PILL))
		shapes.append(_s(Vector3(0.18, 0.18, 0.09), Vector3(side * 0.33, 1.13, -0.46), GOLD, Vector3.ZERO, SoftShape.PILL))
		shapes.append(_s(Vector3(0.14, 0.13, 0.15), Vector3(side * 0.32, 1.13, -0.54), skin, Vector3.ZERO, b))
	var out := Node3D.new()
	out.add_child(_cloth(shapes))
	return out


static var _rubble: StandardMaterial3D


## What comes down when it shakes the Sink: old stone.
static func rubble() -> StandardMaterial3D:
	if _rubble == null:
		_rubble = StandardMaterial3D.new()
		_rubble.albedo_color = Color("#9a744a")
		_rubble.roughness = 1.0
	return _rubble


## A candlestick of gold with three arms.
static func candlestick() -> MeshInstance3D:
	var shapes: Array = [_s(Vector3(0.22, 0.05, 0.22), Vector3(0, 0.02, 0), GOLD, Vector3.ZERO, SoftShape.DISC), _s(Vector3(0.05, 0.6, 0.05), Vector3(0, 0.32, 0), GOLD, Vector3.ZERO, SoftShape.PILL), _s(Vector3(0.1, 0.08, 0.1), Vector3(0, 0.26, 0), GOLD.darkened(0.1), Vector3.ZERO, SoftShape.BALL)]
	for k in 3:
		var x := (k - 1) * 0.16
		shapes.append(_s(Vector3(0.04, 0.18, 0.04), Vector3(x, 0.56, 0), GOLD, Vector3.ZERO, SoftShape.PILL))
		shapes.append(_s(Vector3(0.05, 0.13, 0.05), Vector3(x, 0.7, 0), Color("#f7efdd"), Vector3.ZERO, SoftShape.PILL))
	shapes.append(_s(Vector3(0.36, 0.04, 0.04), Vector3(0, 0.48, 0), GOLD, Vector3.ZERO, SoftShape.PILL))
	return _metal(shapes)


func build(p_kind: String) -> void:
	super(p_kind)
	for s in _shards:
		s.queue_free()
	_shards.clear()
	_rest.clear()
	_eye.visible = false
	match kind:
		Borer.POWDER:
			_build_keg()
		Borer.LAMP:
			_build_lamp()
		_:
			_build_machine()


func _build_keg() -> void:
	_keg = Node3D.new()
	add_child(_keg)
	var shapes: Array = [_s(Vector3(0.78, 0.95, 0.78), Vector3(0, 0.48, 0), WOOD, Vector3.ZERO, Vector2(0.35, 0.95))]
	for y: float in [0.16, 0.8]:
		shapes.append(_s(Vector3(0.82, 0.09, 0.82), Vector3(0, y, 0), BRASS, Vector3.ZERO, SoftShape.DISC))
	shapes.append(_s(Vector3(0.84, 0.3, 0.84), Vector3(0, 0.48, 0), PLUM.lightened(0.08), Vector3.ZERO, SoftShape.DISC))
	shapes.append(_s(Vector3(0.07, 0.3, 0.07), Vector3(0.04, 1.06, 0), Color("#d8c7a0"), Vector3(0, 0, -0.3), SoftShape.PILL))
	_keg.add_child(_cloth(shapes))
	_eye.visible = true
	_eye.reparent(_keg, false)
	_eye.position = Vector3(0.09, 1.22, 0)
	_fire = DeepPlacesView._omni(FIRE, 5.0, 0.8)
	_fire.position.y = 1.4
	_keg.add_child(_fire)


func _build_lamp() -> void:
	add_child(_metal([_s(Vector3(0.95, 0.95, 0.3), Vector3(0, 0, 0.2), BRASS, Vector3.ZERO, SoftShape.BALL), _s(Vector3(0.3, 0.5, 0.3), Vector3(0, -0.5, 0.15), IRON, Vector3.ZERO, SoftShape.PILL), _s(Vector3(1.02, 0.1, 0.5), Vector3(0, 0.44, -0.05), BRASS.darkened(0.15), Vector3(0.1, 0, 0), SoftShape.PILL)]))
	_glass = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.4
	ball.height = 0.8
	ball.radial_segments = 20
	ball.rings = 10
	_glass.mesh = ball
	_glass_mat = DuneView._bright(LAMPLIGHT, 2.2)
	_glass.material_override = _glass_mat
	_glass.position.z = -0.02
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glass)
	var l := DeepPlacesView._omni(LAMPLIGHT, 10.0, 1.4)
	l.position.z = -0.9
	add_child(l)


func _build_machine() -> void:
	add_child(_hull)
	var b := SoftShape.BALL
	# the barrel, its bands and rivets
	var shapes: Array = [_s(Vector3(2.9, 2.5, 4.4), Vector3(0, 1.75, 0.35), BRASS, Vector3.ZERO, Vector2(0.9, 0.35)), _s(Vector3(2.4, 2.1, 0.9), Vector3(0, 1.75, 2.6), BRASS.darkened(0.15), Vector3.ZERO, b)]
	for z: float in [-1.7, -0.3, 1.1, 2.3]:
		shapes.append(_s(Vector3(3.02, 2.62, 0.2), Vector3(0, 1.75, z), IRON, Vector3.ZERO, Vector2(0.9, 0.5)))
		for k in 7:
			var a := PI * (k + 0.5) / 7.0
			shapes.append(_s(Vector3(0.12, 0.12, 0.12), Vector3(cos(a) * 1.5, 1.75 + sin(a) * 1.3, z), GOLD, Vector3.ZERO, b))
	shapes.append(_s(Vector3(2.5, 2.5, 0.5), Vector3(0, 1.75, -2.1), DARK_IRON, Vector3.ZERO, Vector2(0.95, 0.5)))  # (what the jaws hang on)
	# the chimneys, the seat and the loot behind her
	for side: float in [-1.0, 1.0]:
		shapes.append(_s(Vector3(0.36, 1.5, 0.36), Vector3(side * 0.95, 3.3, 1.9), IRON, Vector3(0.14, 0, 0), SoftShape.DISC))
		shapes.append(_s(Vector3(0.5, 0.22, 0.5), Vector3(side * 0.95, 4.0, 2.0), GOLD, Vector3(0.14, 0, 0), SoftShape.DISC))
		shapes.append(_s(Vector3(0.12, 0.7, 1.5), Vector3(side * 0.72, 3.2, 0.5), WINE))
	shapes.append(_s(Vector3(1.5, 0.2, 1.6), Vector3(0, 2.95, 0.5), WINE.darkened(0.2)))
	shapes.append(_s(Vector3(1.4, 1.1, 0.16), Vector3(0, 3.5, 1.25), WINE, Vector3(0.1, 0, 0), SoftShape.CUSHION))
	shapes.append(_s(Vector3(1.6, 0.55, 0.9), Vector3(0, 3.15, 2.0), WOOD))
	for k in 9:
		shapes.append(_s(Vector3(0.28, 0.24, 0.28), Vector3(-0.6 + 0.15 * k, 3.45 + 0.08 * (k % 3), 1.85 + 0.12 * (k % 4)), GOLD.darkened(0.06 * (k % 3)), Vector3(k, k * 0.7, 0), b))
	_hull.add_child(_metal(shapes))
	for side: float in [-1.0, 1.0]:  # the tracks, and a gear over each
		var band := MeshInstance3D.new()
		band.mesh = SoftShape.mesh([_s(Vector3(0.72, 1.35, 4.9), Vector3(side * 1.62, 0.72, 0.3), DARK_IRON, Vector3.ZERO, Vector2(0.15, 0.55))])
		band.material_override = HeldTool._material()
		_hull.add_child(band)
		var feet: Array = []
		for k in 22:  # (the treads stand still, and the dust does the rest)
			var at := _round_track(k / 22.0)
			feet.append(_s(Vector3(0.84, 0.16, 0.26), Vector3(side * 1.62, 0.72 + at.y, 0.3 + at.x), IRON, Vector3(at.z, 0, 0)))
		for z: float in [-1.4, 0.3, 2.0]:
			feet.append(_s(Vector3(0.1, 0.8, 0.8), Vector3(side * 2.0, 0.7, z), BRASS, Vector3.ZERO, b))
		var treads := _metal(feet)
		_hull.add_child(treads)
		_tracks.append(treads)
		var gear := Node3D.new()
		gear.position = Vector3(side * 1.56, 2.1, 0.5)
		_hull.add_child(gear)
		var teeth: Array = [_s(Vector3(0.14, 1.05, 1.05), Vector3.ZERO, GOLD.darkened(0.15), Vector3.ZERO, b), _s(Vector3(0.24, 0.34, 0.34), Vector3.ZERO, IRON, Vector3.ZERO, b)]
		for k in 10:
			var a := TAU * k / 10.0
			teeth.append(_s(Vector3(0.14, 0.24, 0.22), Vector3(0, sin(a) * 0.58, cos(a) * 0.58), GOLD.darkened(0.15), Vector3(-a + PI / 2.0, 0, 0)))
		gear.add_child(_metal(teeth))
		_gears.append(gear)
	_her = make_her()
	_her.position = Vector3(0, 2.75, 0.45)
	_hull.add_child(_her)
	_hull.add_child(_metal([_s(Vector3(0.9, 0.9, 0.09), Vector3(0, 3.95, -0.28), IRON, Vector3(-0.35, 0, 0), b), _s(Vector3(0.1, 0.9, 0.1), Vector3(0, 3.35, -0.35), IRON, Vector3(-0.2, 0, 0), SoftShape.PILL)]))
	# the drill: six jaws, shut to a point
	_drill.position = Vector3(0, 1.75, -NOSE + 0.2)
	_hull.add_child(_drill)
	for k in JAWS:
		var turn := Node3D.new()
		turn.rotation.z = TAU * k / JAWS
		_drill.add_child(turn)
		var jaw := Node3D.new()
		jaw.position = Vector3(0, 1.12, 0)
		turn.add_child(jaw)
		var steel: Array = [_s(Vector3(1.24, 0.24, 1.3), Vector3(0, -0.2, -0.55), STEEL, Vector3(-0.34, 0, 0), SoftShape.BLOCK), _s(Vector3(0.8, 0.24, 1.25), Vector3(0, -0.67, -1.6), STEEL.lightened(0.08), Vector3(-0.44, 0, 0), SoftShape.BLOCK, 0.9, 0.9),
			_s(Vector3(0.36, 0.22, 0.9), Vector3(0, -1.06, -2.45), STEEL.lightened(0.2), Vector3(-0.42, 0, 0), SoftShape.BLOCK), _s(Vector3(1.3, 0.34, 0.34), Vector3(0, 0, 0), IRON, Vector3.ZERO, SoftShape.PILL)]
		for z in 4:  # (ridges, each a little further round: a screw)
			steel.append(_s(Vector3(1.15 - 0.22 * z, 0.14, 0.16), Vector3(0, 0.0 - 0.24 * z, -0.3 - 0.58 * z), GOLD.darkened(0.2), Vector3(-0.34, 0.4, 0), SoftShape.PILL))
		for side: float in [-1.0, 1.0]:  # (teeth within)
			for z in 3:
				steel.append(_s(Vector3(0.16, 0.34, 0.2), Vector3(side * (0.42 - 0.12 * z), -0.42 - 0.3 * z, -0.6 - 0.66 * z), Color("#e9edf2"), Vector3.ZERO, b, 1.0, 0.4))
		jaw.add_child(_metal(steel))
		_jaws.append(jaw)
	_furnace = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.85
	ball.height = 1.7
	_furnace.mesh = ball
	_furnace_mat = DuneView._bright(FIRE, 2.0)
	_furnace.material_override = _furnace_mat
	_furnace.scale.z = 0.5
	_furnace.position.z = -0.1
	_furnace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drill.add_child(_furnace)
	_fire = DeepPlacesView._omni(FIRE, 13.0, 0.0)
	_fire.position.z = -1.5
	_drill.add_child(_fire)
	_smoke = _puffs(Color(0.35, 0.32, 0.34, 0.5), 30, 1.6)
	_smoke.position = Vector3(0, 4.3, 2.0)
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_smoke.emission_box_extents = Vector3(1.0, 0.05, 0.1)
	_hull.add_child(_smoke)
	_dust = _puffs(Color(0.92, 0.8, 0.57, 0.6), 70, 1.1)
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(2.0, 0.2, 1.4)
	_dust.initial_velocity_max = 4.0
	_dust.gravity = Vector3(0, -2.0, 0)
	_dust.position = Vector3(0, 0.5, 1.6)
	add_child(_dust)
	# the great gear round the jaws, when it stands on its tail in the sand
	_ring = Node3D.new()
	_ring.visible = false
	add_child(_ring)
	var wheel: Array = []
	for k in 24:
		var a := TAU * k / 24.0
		wheel.append(_s(Vector3(0.8, 0.5, 0.6), Vector3(cos(a) * 2.75, 0.25, sin(a) * 2.75), BRASS, Vector3(0, -a + PI / 2.0, 0)))
		if k % 2 == 0:
			wheel.append(_s(Vector3(0.5, 0.42, 0.75), Vector3(cos(a) * 3.3, 0.25, sin(a) * 3.3), GOLD.darkened(0.12), Vector3(0, -a + PI / 2.0, 0), SoftShape.BLOCK, 0.8, 1.0))
		if k % 4 == 0:
			wheel.append(_s(Vector3(0.24, 0.2, 0.24), Vector3(cos(a) * 2.75, 0.52, sin(a) * 2.75), IRON, Vector3.ZERO, b))
	_ring.add_child(_metal(wheel))
	# under the sand
	_mound = Node3D.new()
	_mound.visible = false
	add_child(_mound)
	var sand := SandBody.SAND
	var heap: Array = [_s(Vector3(3.6, 1.7, 3.8), Vector3(0, 0, -0.2), sand, Vector3.ZERO, b), _s(Vector3(3.0, 1.15, 3.4), Vector3(0.15, 0, 2.1), sand.darkened(0.05), Vector3.ZERO, b), _s(Vector3(2.1, 0.75, 3.2), Vector3(-0.15, 0, 4.3), sand.darkened(0.03), Vector3.ZERO, b)]
	for k in 9:
		var a := TAU * k / 9.0
		heap.append(_s(Vector3(0.9, 0.8, 0.9), Vector3(cos(a) * 1.5, 0.2, sin(a) * 1.5 - 0.3), sand.lightened(0.03 * (k % 3)), Vector3(0, a, 0), b))
	_mound.add_child(_cloth(heap))


## Where on the loop of a track `t` (0 to 1) is: x along, y up, z the turn.
static func _round_track(t: float) -> Vector3:
	const LONG := 3.6
	const R := 0.66
	var all := 2.0 * LONG + TAU * R
	var d := fposmod(t, 1.0) * all
	if d < LONG:
		return Vector3(d - LONG / 2.0, R, 0)
	d -= LONG
	if d < PI * R:
		return Vector3(LONG / 2.0 + sin(d / R) * R, cos(d / R) * R, d / R)
	d -= PI * R
	if d < LONG:
		return Vector3(LONG / 2.0 - d, -R, 0)
	d -= LONG
	return Vector3(-LONG / 2.0 - sin(d / R) * R, -cos(d / R) * R, d / R)


static func _puffs(color: Color, many: int, big: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = many
	p.lifetime = 1.4
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 35.0
	p.gravity = Vector3(0, 0.6, 0)
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.2
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.7
	var q := QuadMesh.new()
	q.size = Vector2.ONE * big
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = color
	mat.albedo_texture = RimeView.puff()
	q.material = mat
	p.mesh = q
	p.emitting = false
	return p


# --- How it moves -------------------------------------------------------------------------------

func show_state(s: Dictionary, delta: float, first: bool) -> void:
	super(s, delta, first)
	said_at = s.pos
	said_yaw = s.yaw
	var act: String = s.act
	var t: float = _seen.at
	match kind:
		Borer.POWDER:
			var near := act == "aim"
			_eye_mat.albedo_color = Color(1.0, 0.95, 0.7) if near and fmod(t, 0.16) < 0.08 else Color(1.0, 0.45, 0.15)
			_eye.scale = Vector3.ONE * (1.4 if near else 0.7)
			_fire.light_energy = 2.6 if near else 0.7 + 0.4 * sin(_time * 9.0)
			var fast := 0.0 if _was == Vector3.INF or delta <= 0.0 else (_was - position).length() / delta
			_turns += minf(fast, 16.0) * delta * 0.9
			_keg.rotation = Vector3(0.0, 0.0, 0.0) if fast < 0.5 else Vector3(fmod(_turns, TAU), 0, 0.2)
			_keg.scale = Vector3.ONE * (1.0 + (0.16 * absf(sin(t * 26.0)) if near else 0.0))
			_was = position
		Borer.LAMP:
			_show_lamp(float(s.whole))
		_:
			_show_machine(act, t, delta, first)


## A lamp goes with the machine.
func _show_lamp(whole: float) -> void:
	_glass_mat.emission_energy_multiplier = (0.7 + 1.6 * whole) * (1.0 if whole > 0.4 else 0.75 + 0.25 * sin(_time * 31.0))
	for n in get_parent().get_children():
		if n is BorerBody and (n as BorerBody).kind == Borer.KIND:
			var m := n as BorerBody
			if _which < 0:
				var off := (said_at - m.said_at).rotated(Vector3.UP, -(m.said_yaw + PI))
				var least := INF
				for i in Borer.LAMPS:
					var d := (Borer._lamp_at[i] * Vector3(1, 1, -1)).distance_to(off)
					if d < least:
						least = d
						_which = i
			transform = Transform3D(m.global_basis.orthonormalized(), m.to_global(Borer._lamp_at[_which] * Vector3(1, 1, -1))) if m.is_inside_tree() else transform
			return


func _show_machine(act: String, t: float, delta: float, first: bool) -> void:
	scale = Vector3.ONE * (1.0 + _flash * 0.04)
	var fast := 0.0 if _was == Vector3.INF or delta <= 0.0 else Vector2(_was.x - position.x, _was.z - position.z).length() / delta
	_was = position
	var below := stage == 1 and act in ["tunnel", "aim", "stalk", "rise"]
	var hole := stage == 2
	var aim := clampf(t / (CrystalFight.num(kind, "burst") if stage == 1 else CrystalFight.num(kind, "aim")), 0.0, 1.0) if act == "aim" else 0.0
	_up = 1.0 if first and not below else 0.0 if first else move_toward(_up, 0.0 if below or act == "sink" else 1.0, delta * (6.0 if act == "go" else 1.3))
	_hull.visible = _up > 0.03
	_mound.visible = below and _up < 0.9
	_mound.scale = Vector3.ONE * (1.0 + 0.35 * aim)
	_mound.position = Vector3(0, -0.15 + 0.4 * aim, 0) + (Vector3(sin(_time * 51.0), 0, sin(_time * 43.0)) * 0.1 if act == "aim" else Vector3(0, 0.06 * sin(_time * 9.0), 0))
	# how it stands
	var pitch := 0.0
	var high := 0.0
	var roll := 0.0
	if hole:  # (on its tail, jaws up)
		pitch = PI / 2.0
		high = SUNK
		if act == "reel":
			roll = 0.07 * sin(_time * 27.0)
	elif stage == 1:
		if act == "go":
			pitch = 1.25
			high = 2.6 * sin(clampf(t / 0.6, 0.0, 1.0) * PI * 0.75)
		elif act == "reel":
			pitch = 0.35
			roll = 0.5
		elif act == "rest":
			pitch = 0.5
			high = 0.2
		else:
			pitch = -0.5
	else:
		pitch = -0.1 * aim if act == "aim" else 0.04 * sin(_time * 7.0) * clampf(fast / 6.0, 0.0, 1.0)
		if act == "aim":
			_hull.position.x = 0.07 * sin(_time * 60.0) * aim
	var ease := 1.0 if first else 1.0 - exp(-delta * (11.0 if act == "go" else 4.5))
	_hull.rotation = Vector3(lerp_angle(_hull.rotation.x, pitch, ease), 0, lerpf(_hull.rotation.z, roll, ease))
	_hull.position.y = lerpf(_hull.position.y, high - (1.0 - _up) * 4.6, 1.0 if first else 1.0 - exp(-delta * 12.0))
	_hull.position.z = lerpf(_hull.position.z, 1.75 if hole else 0.0, ease)
	# what turns
	var drills := 16.0 if act in ["go", "surge"] else 9.0 if act == "aim" else 0.0 if act == "reel" else 3.5 if hole else 5.0
	_drill.rotation.z = fmod(_drill.rotation.z + drills * delta, TAU)
	for g in _gears:
		g.rotation.x += (0.0 if act == "reel" else drills * 0.4) * delta
	_ring.visible = hole and act != "sink"
	_ring.position.y = 1.05
	_ring.scale = Vector3.ONE * clampf(_up, 0.05, 1.0)
	_ring.rotation.y = fmod(_ring.rotation.y + drills * 0.22 * delta, TAU)
	_drill.scale = _drill.scale.lerp(Vector3.ONE * (1.7 if hole else 1.0), ease)
	var open := 0.0
	if act == "reel":
		open = 0.95
	elif hole:
		open = 1.05 if act == "surge" else 0.72 + 0.12 * sin(_time * 5.0) if act in ["swallow", "hurl"] else 0.3
	elif act == "aim" and stage == 0:
		open = 0.15 * aim
	for j in _jaws:
		j.rotation.x = lerpf(j.rotation.x, open, 1.0 if first else 1.0 - exp(-delta * 7.0))
	_furnace_mat.albedo_color = FIRE if act != "reel" else Color(1.0, 0.85, 0.45)
	_furnace_mat.emission = _furnace_mat.albedo_color
	_furnace_mat.emission_energy_multiplier = (3.4 if act == "reel" else 2.0) * (0.85 + 0.15 * sin(_time * 19.0))
	_fire.light_energy = lerpf(_fire.light_energy, 2.6 * clampf(open * 1.5, 0.0, 1.0), ease)
	_smoke.emitting = _up > 0.5 and not below
	_dust.emitting = below or fast > 3.0 or act == "surge"
	_dust.position = Vector3(0, 0.5, 0.0 if below or hole else 1.9)
	# herself: she leans, and shakes her fist while it lies there
	_her.rotation = Vector3(-0.1 * aim + (0.12 * sin(_time * 14.0) if act == "reel" else 0.03 * sin(_time * 3.0)), 0.2 * sin(_time * (9.0 if act == "reel" else 1.1)), 0.05 * sin(_time * 2.3))
