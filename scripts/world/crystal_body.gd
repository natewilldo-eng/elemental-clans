class_name CrystalBody
extends Node3D
## S22-2: how a crystal creature looks: loose shards of dark crystal that hold together round one glowing eye. Shards it has lost show how
## it is doing. It draws itself together before it strikes and its eye turns from violet to white gold: that is the warning.

const DARK := Color(0.17, 0.09, 0.3)
const EDGE := Color(0.52, 0.3, 0.82)
const EYE := Color(0.72, 0.36, 1.0)
const WARNS := Color(1.0, 0.82, 0.45)
const LINE := Color(1.0, 0.62, 0.32)

var kind := CrystalFight.SHARDLING
var _shards: Array[MeshInstance3D] = []
var _rest: Array[Transform3D] = []
var _eye: MeshInstance3D
var _eye_mat: StandardMaterial3D
var _line: MeshInstance3D
var _line_mat: StandardMaterial3D
var _lance: Node3D
var _time := randf() * 9.0
var _flash := 0.0
var _seen: Dictionary = {}

static var _meshes: Dictionary = {}
static var _mat: StandardMaterial3D


static func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.18
		_mat.metallic_specular = 0.9
		_mat.emission_enabled = true
		_mat.emission = Color(0.16, 0.07, 0.3)
		_mat.emission_energy_multiplier = 0.7
	return _mat


## A six-sided crystal, flat faces, `tall` and `wide`, broadest at `at` of its height; along +Y from its foot.
static func shard(tall: float, wide: float, at: float, light := false) -> ArrayMesh:
	var key := "%.2f %.2f %.2f %s" % [tall, wide, at, light]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := Color(0.95, 0.72, 0.34) if light else DARK
	var high := Color(1.0, 0.95, 0.74) if light else EDGE
	for i in 6:
		var a := Vector3(cos(TAU * i / 6.0) * wide * 0.5, tall * at, sin(TAU * i / 6.0) * wide * 0.5)
		var b := Vector3(cos(TAU * (i + 1) / 6.0) * wide * 0.5, tall * at, sin(TAU * (i + 1) / 6.0) * wide * 0.5)
		var tone := 0.12 * (i % 3) - 0.1
		for tri: Array in [[a, Vector3(0, tall, 0), b, high], [b, Vector3.ZERO, a, low]]:
			var n := ((tri[2] as Vector3) - (tri[0] as Vector3)).cross((tri[1] as Vector3) - (tri[0] as Vector3)).normalized()
			for k in 3:
				st.set_normal(n)
				st.set_color((low.lerp(high, 0.35) if k != 1 else tri[3] as Color).lightened(maxf(tone, 0.0)).darkened(maxf(-tone, 0.0)))
				st.add_vertex(tri[k])
	_meshes[key] = st.commit()
	return _meshes[key]


func build(p_kind: String) -> void:
	kind = p_kind
	if kind == CrystalFight.LANCER:
		_add(shard(1.15, 0.5, 0.62), Vector3(0, 0.75, 0.05), Vector3.ZERO)
		_add(shard(0.62, 0.36, 0.5), Vector3(0, 1.95, 0), Vector3(-0.1, 0, 0))
		for side: float in [-1.0, 1.0]:
			_add(shard(0.75, 0.34, 0.6), Vector3(side * 0.3, 1.5, 0), Vector3(0, 0, -side * 0.75))
			_add(shard(0.95, 0.42, 0.55), Vector3(side * 0.17, 0.85, -0.32), Vector3(-0.12, 0, -side * 0.12))  # plates before it
			_add(shard(0.75, 0.24, 0.7), Vector3(side * 0.2, 0.12, 0.05), Vector3(0, 0, -side * 0.1))
			_add(shard(0.5, 0.22, 0.4), Vector3(side * 0.12, 2.2, 0.08), Vector3(0.4, 0, -side * 0.5))
		_lance = Node3D.new()
		_lance.position = Vector3(0.52, 1.25, -0.1)
		add_child(_lance)
		var l := _piece(shard(2.7, 0.2, 0.2))
		l.position.y = -0.7
		_lance.add_child(l)
	else:
		_add(shard(0.62, 0.42, 0.5), Vector3(0, 0.36, 0), Vector3.ZERO)
		for i in 7:
			var a := TAU * i / 7.0
			_add(shard(0.62 + 0.14 * (i % 3), 0.2, 0.35), Vector3(cos(a) * 0.2, 0.62, sin(a) * 0.2), Vector3(sin(a), 0, -cos(a)) * (1.1 + 0.25 * (i % 2)))
	_eye = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.11 if kind == CrystalFight.LANCER else 0.13
	ball.height = ball.radius * 1.5
	ball.radial_segments = 10
	ball.rings = 6
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = EYE
	_eye.mesh = ball
	_eye.material_override = _eye_mat
	_eye.position = Vector3(0, 2.25, -0.19) if kind == CrystalFight.LANCER else Vector3(0, 0.7, -0.27)
	_eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_eye)
	if kind == CrystalFight.LANCER:
		_line = MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(1.5, CrystalFight.num(kind, "go_fast") * CrystalFight.num(kind, "go_seconds"))
		q.center_offset = Vector3(0, 0.12, -q.size.y / 2.0)
		_line.mesh = q
		_line_mat = StandardMaterial3D.new()
		_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_line_mat.albedo_color = Color(LINE, 0.0)
		_line_mat.albedo_texture = _edges()
		_line.material_override = _line_mat
		_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_line)


## Two bright edges with a faint glow between them: the way a lancer will charge.
static func _edges() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.05, 0.11, 0.89, 0.95, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color.WHITE, Color(1, 1, 1, 0.2), Color(1, 1, 1, 0.2), Color.WHITE, Color(1, 1, 1, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 128
	t.height = 2
	return t


func _piece(m: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _material()
	return mi


func _add(m: Mesh, at: Vector3, turn: Vector3) -> void:
	var mi := _piece(m)
	mi.transform = Transform3D(Basis.from_euler(turn), at)
	add_child(mi)
	_shards.append(mi)
	_rest.append(mi.transform)


## It has been struck.
func struck() -> void:
	_flash = 1.0


## One frame of it, as `s` (CrystalFight.read_state) says. Its place is smoothed: the host tells it twelve times a second.
func show_state(s: Dictionary, delta: float, first: bool) -> void:
	_time += delta
	_flash = maxf(_flash - delta * 5.0, 0.0)
	var fresh: bool = _seen.get("t") != s.t or _seen.get("act") != s.act
	_seen["at"] = float(s.t) if fresh else float(_seen.at) + delta
	_seen["t"] = s.t
	_seen["act"] = s.act
	var t: float = _seen.at
	var act: String = s.act
	position = s.pos if first else position.lerp(s.pos, 1.0 - exp(-delta * (22.0 if act == "go" else 12.0)))
	rotation.y = lerp_angle(rotation.y, float(s.yaw) + PI, 1.0 if first else 1.0 - exp(-delta * 12.0))
	var up := 1.0
	if act == "rise":
		up = smoothstep(0.0, 1.0, t / CrystalFight.RISE)
	elif act == "sink":
		up = 1.0 - smoothstep(0.0, 1.0, t / CrystalFight.SINK)
	scale = Vector3.ONE * maxf(up, 0.02) * (1.0 + _flash * 0.12)
	var lancer := kind == CrystalFight.LANCER
	var aim := clampf(t / maxf(CrystalFight.num(kind, "aim"), 0.1), 0.0, 1.0) if act == "aim" else 0.0
	_eye_mat.albedo_color = EYE.lerp(WARNS, 1.0 if act == "go" else aim) if act != "reel" else EYE.darkened(0.6)
	_eye.scale = Vector3.ONE * (1.0 + aim * 0.7)
	var keep := maxi(ceili(_shards.size() * (0.35 + 0.65 * float(s.whole))), 2)
	for i in _shards.size():
		var to := _rest[i]
		var wave := sin(_time * 2.4 + i * 1.7)
		if act in ["stalk", "rise", "sink"]:
			to.origin.y += wave * 0.045
			if not lancer and i > 0:
				to = Transform3D(Basis(Vector3.UP, _time * 1.6), Vector3.ZERO) * to
		elif act == "aim":  # (drawn together, trembling)
			to.origin = to.origin * Vector3(1.0 - aim * 0.25, 1.0 - aim * (0.08 if lancer else 0.3), 1.0) + Vector3(0, 0, aim * 0.16) + Vector3(sin(_time * 60.0 + i) * 0.02 * aim, 0, 0)
		elif act == "go":  # (stretched out along its way)
			to.origin = to.origin * Vector3(0.75, 0.9, 1.3) + Vector3(0, 0.0 if lancer else 0.35, 0.0)
			to.basis = Basis(Vector3.RIGHT, -0.5 if lancer else -1.0) * to.basis
		elif act == "reel":
			to.origin = to.origin * Vector3(1.35, 0.72, 1.35) + Vector3(0, wave * 0.05, -0.1)
			to.basis = Basis(Vector3.RIGHT, -0.45) * to.basis
		_shards[i].transform = _shards[i].transform.interpolate_with(to, 1.0 - exp(-delta * 16.0)).orthonormalized()
		_shards[i].visible = i < keep
	if _lance != null:
		var lean := -PI * 0.5 if act == "go" else lerpf(-0.2, -PI * 0.5, smoothstep(0.0, 0.5, aim)) if act == "aim" else -2.3 if act == "reel" else -0.2 + sin(_time * 1.5) * 0.06
		_lance.rotation.x = lerpf(_lance.rotation.x, lean, 1.0 - exp(-delta * 14.0))
	if _line != null:
		var show := aim if act == "aim" else 0.0
		_line_mat.albedo_color.a = show * (0.62 + (0.3 * sin(_time * 30.0) if aim > CrystalFight.LOCKED else 0.0))
		_line.visible = show > 0.02
