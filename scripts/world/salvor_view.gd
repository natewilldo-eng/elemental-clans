class_name SalvorView
extends Node3D
## S24-3: the Salvor over Bellhaven, besides his crab (SalvorBody, drawn by CombatView): his ship on the water over the city and the chains down
## from it, the whirlpool, the furnace's draught, the chain hook, and what he calls out. Only looks.

const HEARD := 150.0
const COMES := 7.0
const LINKS := 420
const FOAM := 130
const WARN := Color(1.0, 0.5, 0.25)

var sync: SalvorSync
var me: Callable

var _ship: Node3D
var _here := 0.0
var _chains: MultiMeshInstance3D
var _funnels: Array[MeshInstance3D] = []
var _foam: MultiMeshInstance3D
var _strong := 0.0
var _whirl_at := Vector3.ZERO
var _spin := 1.0
var _line: MeshInstance3D
var _line_mat := StandardMaterial3D.new()
var _aimed := Vector3.INF
var _aimed_left := 0.0
var _thrown := Vector3.INF
var _thrown_left := 0.0
var _flees: Node3D
var _flees_t := 0.0
var _time := 0.0
var _roar := 0.0
var _layer := CanvasLayer.new()
var _his := Label.new()
var _his_left := 0.0


func setup(p_sync: SalvorSync) -> void:
	sync = p_sync
	if not Bellhaven.exists():
		set_process(false)
		return
	_layer.layer = 4
	add_child(_layer)
	HeartView._words_look(_his)
	_his.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_layer.add_child(_his)
	_his.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_his.offset_top = 215  # (below what the banner says)
	_his.visible = false
	sync.told.connect(_says)
	sync.combat.happened.connect(_on_events)
	_build()


func _build() -> void:
	_ship = Node3D.new()
	_ship.visible = false
	add_child(_ship)
	var wood := Color("#3d2f28")
	var hull: Array = [SalvorBody._s(Vector3(7.5, 4.2, 26.0), Vector3(0, 0.2, 0), wood, Vector3.ZERO, Vector2(0.75, 0.55), 1.0, 0.55), SalvorBody._s(Vector3(0.6, 1.2, 24.0), Vector3(0, -2.2, 0), SalvorBody.IRON),
		SalvorBody._s(Vector3(8.0, 0.5, 27.0), Vector3(0, 1.9, 0), SalvorBody.RUST, Vector3.ZERO, Vector2(0.75, 0.55)), SalvorBody._s(Vector3(5.0, 3.2, 6.0), Vector3(0, 3.6, 7.5), wood.lightened(0.12)),
		SalvorBody._s(Vector3(1.5, 5.0, 1.5), Vector3(0, 5.6, 2.5), SalvorBody.IRON, Vector3.ZERO, SoftShape.DISC), SalvorBody._s(Vector3(0.7, 9.0, 0.7), Vector3(0, 6.0, -6.0), wood.lightened(0.2), Vector3(0.5, 0, 0)),
		SalvorBody._s(Vector3(0.9, 2.0, 0.9), Vector3(0, -2.2, 12.4), SalvorBody.BRASS, Vector3(PI / 2, 0, 0) * 0.0, SoftShape.BALL)]
	_ship.add_child(SalvorBody._part(hull))
	for side: float in [-1.0, 1.0]:  # (its lamps shine down)
		var lamp := DeepPlacesView._glow(Color(1.0, 0.62, 0.3), 0.5)
		lamp.position = Vector3(side * 3.2, -1.4, -4.0)
		_ship.add_child(lamp)
	_chains = MultiMeshInstance3D.new()
	var link := TorusMesh.new()
	link.inner_radius = 0.13
	link.outer_radius = 0.24
	link.rings = 8
	link.ring_segments = 5
	_chains.multimesh = MultiMesh.new()
	_chains.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_chains.multimesh.mesh = link
	_chains.multimesh.instance_count = LINKS
	_chains.multimesh.visible_instance_count = 0
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("#6d7480")
	iron.metallic = 0.4
	iron.roughness = 0.5
	_chains.material_override = iron
	_chains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chains.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	add_child(_chains)
	for k in 2:
		var f := MeshInstance3D.new()
		f.mesh = funnel(4.0 + 3.5 * k, 13.0 + 5.0 * k)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/world/whirlpool.gdshader")
		mat.set_shader_parameter("bands", 5.0 - 2.0 * k)
		f.material_override = mat
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.visible = false
		add_child(f)
		_funnels.append(f)
	_foam = MultiMeshInstance3D.new()
	var ball := QuadMesh.new()
	ball.size = Vector2(0.35, 0.35)
	_foam.multimesh = MultiMesh.new()
	_foam.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_foam.multimesh.mesh = ball
	_foam.multimesh.instance_count = FOAM
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	white.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	white.billboard_keep_scale = true
	white.albedo_color = Color(0.9, 1.0, 1.0, 0.8)
	white.albedo_texture = DeepPlacesView._bubble()
	_foam.material_override = white
	_foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_foam.custom_aabb = AABB(Vector3.ONE * -30.0, Vector3.ONE * 60.0)
	_foam.visible = false
	add_child(_foam)
	_line = MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.1, 0.1, 1.0)
	_line.mesh = bar
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line_mat.albedo_color = WARN
	_line.material_override = _line_mat
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line.visible = false
	add_child(_line)


## An upright funnel round the origin, `low` wide at its foot and `high` at its top.
static func funnel(low: float, high: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROUND := 36
	const UP := 10
	for k in UP:
		for i in ROUND:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]:
				var u := float(i + c.x) / ROUND
				var v := float(k + c.y) / UP
				var wide := lerpf(low, high, pow(v, 1.6))
				st.set_uv(Vector2(u, v))
				st.add_vertex(Vector3(cos(u * TAU) * wide, v * Salvor.WHIRL_HIGH, sin(u * TAU) * wide))
	return st.commit()


## Where his ship lies: over the edge of the dome, towards the harbour.
func berth() -> Vector3:
	var way := DeepPlaces.way(DeepPlaces.HARBOUR)
	var c := Bellhaven.center(sync.world_seed)
	return Vector3(c.x + way.x * 26.0, TerrainGenerator.SEA_LEVEL + 0.6, c.y + way.y * 26.0)


func _process(delta: float) -> void:
	_time += delta
	_his_left -= delta
	_his.visible = _his_left > 0.0
	_his.modulate.a = clampf(_his_left * 2.0, 0.0, 1.0)
	_flee(delta)
	var on := sync.is_on()
	_here = move_toward(_here, 1.0 if on else 0.0, delta / COMES)
	_ship.visible = _here > 0.0
	if _ship.visible:
		var way := DeepPlaces.way(DeepPlaces.HARBOUR)
		var out := Vector3(way.x, 0, way.y)
		_ship.position = berth() + out * 90.0 * pow(1.0 - _here, 2.0) + Vector3(0, 0.25 * sin(_time * 0.8), 0)
		_ship.rotation = Vector3(0.02 * sin(_time * 0.7), atan2(out.x, out.z), 0.04 * sin(_time * 0.9))
	_show_chains()
	_show_whirl(delta)
	_show_hook(delta)


func _hang(m: MultiMesh, n: int, from: Vector3, to: Vector3) -> int:
	var long := from.distance_to(to)
	var way := (to - from) / maxf(long, 0.01)
	var side := way.cross(Vector3.RIGHT if absf(way.x) < 0.8 else Vector3.UP).normalized()
	var other := way.cross(side)
	var links := mini(ceili(long / 0.42), LINKS - n)
	for i in links:
		var flat := i % 2 == 0  # (every other one stands on edge)
		var b := Basis(way * 1.3, side if flat else other, (other if flat else side) * (1.0 if flat else -1.0))
		m.set_instance_transform(n + i, Transform3D(b, from + way * long * (i + 0.5) / links))
	return n + links


func _show_chains() -> void:
	var n := 0
	var m := _chains.multimesh
	for id: int in sync.combat.shown:
		var f: Dictionary = sync.combat.shown[id]
		if f.kind == Salvor.CLAMP:
			var top := _ship.position + _ship.basis * Vector3(float(id % 5) - 2.0, -1.8, float(id % 3) * 4.0 - 4.0)
			n = _hang(m, n, (f.pos as Vector3) + Vector3(0, 1.8, 0), top)
	if _thrown_left > 0.0 and _thrown.is_finite():
		var from := _claw()
		if from.is_finite():
			n = _hang(m, n, from, from.lerp(_thrown, clampf(_thrown_left / 0.25, 0.0, 1.0)))
	m.visible_instance_count = n
	_chains.visible = n > 0


func _claw() -> Vector3:
	for b in _crabs():
		return b.claw()
	return Vector3.INF


func _crabs() -> Array[SalvorBody]:
	var out: Array[SalvorBody] = []
	for n in get_tree().get_nodes_in_group("salvor_crab"):
		if n is SalvorBody:
			out.append(n)
	return out


func _show_whirl(delta: float) -> void:
	var to := 0.0
	for id: int in sync.combat.shown:
		var f: Dictionary = sync.combat.shown[id]
		if f.kind == Salvor.KIND and f.act == "whirl":
			to = 1.0
			_whirl_at = f.pos
			_spin = 1.0 if id % 2 == 0 else -1.0
	if to > 0.0 and _strong <= 0.0:
		_roar = 0.0
	_strong = move_toward(_strong, to, delta * (0.9 if to > 0.0 else 1.6))
	var shown := _strong > 0.0
	_foam.visible = shown
	for f in _funnels:
		f.visible = shown
	if not shown:
		return
	_roar -= delta
	if _roar <= 0.0:
		_roar = 0.7
		BlockEffects.sound(self, _whirl_at + Vector3(0, 3, 0), CombatSfx.pick("strong"), 7.0 * _strong).pitch_scale = 0.32
	for f in _funnels:
		f.position = _whirl_at + Vector3(0, 0.2, 0)
		(f.material_override as ShaderMaterial).set_shader_parameter("strength", _strong)
		(f.material_override as ShaderMaterial).set_shader_parameter("spin", _spin)
	_foam.position = _whirl_at
	for i in FOAM:
		var seed_1 := fposmod(i * 0.618, 1.0)
		var up := fposmod(seed_1 + _time * (0.12 + 0.1 * fposmod(i * 0.37, 1.0)), 1.0)
		var wide := lerpf(3.0, 15.0, pow(up, 1.4)) * (0.75 + 0.5 * fposmod(i * 0.271, 1.0))
		var a := i * 2.4 - _spin * _time * 26.0 / maxf(wide, 4.0)  # (the same way round as the water)
		var size := (0.6 + 1.6 * fposmod(i * 0.77, 1.0)) * _strong
		_foam.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(size, 0.01)), Vector3(cos(a) * wide, 0.4 + up * 20.0, sin(a) * wide)))


func _show_hook(delta: float) -> void:
	_aimed_left -= delta
	_thrown_left -= delta
	var from := _claw() if _aimed_left > 0.0 else Vector3.INF
	_line.visible = from.is_finite() and _aimed.is_finite()
	if not _line.visible:
		return
	var to := from + (_aimed - from).normalized() * maxf(from.distance_to(_aimed), 1.0)
	_line.position = (from + to) * 0.5
	var way := (to - from).normalized()
	_line.basis = Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT) * Basis.from_scale(Vector3(1, 1, from.distance_to(to)))
	_line_mat.albedo_color = Color(WARN, 0.5 + 0.4 * sin(_time * 30.0))


func _on_events(events: Array) -> void:
	for e: Array in events:
		var at: Vector3 = e[2]
		match str(e[0]):
			"reach":
				_aimed = at
				_aimed_left = 0.7
				for b in _crabs():
					b.aims_at(at)
			"hooked", "hook_miss":
				_aimed_left = 0.0
				_thrown = at
				_thrown_left = 0.45


# --- What he says -------------------------------------------------------------------------------------

func _says(what: String) -> void:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or p.global_position.distance_to(sync.combat.heart_of(CombatSync.SALVAGE)) > HEARD:
		return
	_his.text = Strings.t("salvor.he.%s" % what)
	_his_left = 6.0
	if what == "beaten":
		_run_off()


## In the end: up he goes in his glass dome, kicking, on a rope to his ship, which leaves in a hurry.
func _run_off() -> void:
	if _flees != null:
		_flees.queue_free()
	_flees = SalvorBody.make_man()
	add_child(_flees)
	var from := DeepPlaces.spot(sync.world_seed, DeepPlaces.HARBOUR)
	for f: Dictionary in sync.combat.shown.values():
		if f.kind == Salvor.KIND:
			from = f.pos
	_flees.position = from + Vector3(0, 3, 0)
	_flees_t = 0.0


func _flee(delta: float) -> void:
	if _flees == null:
		return
	_flees_t += delta
	_flees.position += ((berth() - _flees.position).normalized() * 3.0 + Vector3.UP * 4.0) * delta
	_flees.rotation = Vector3(0.3 * sin(_flees_t * 6.0), _flees_t * 0.8, 0.35 * sin(_flees_t * 5.0))
	if int(_flees_t * 8.0) != int((_flees_t - delta) * 8.0):
		BlockEffects.burst(self, _flees.position, Color(0.9, 1.0, 1.0), 4, 2.0, 0.1, 0.9, true)
	if _flees_t > 14.0 or _flees.position.y > TerrainGenerator.SEA_LEVEL - 1.0:
		_flees.queue_free()
		_flees = null
