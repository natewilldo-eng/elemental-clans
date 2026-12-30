class_name StormTowersView
extends Node3D
## S23-3: the wind towers of the Storm Isles as you see and hear them (StormSync): their great sails, still or turning; the rods that glow; the
## sails that lie about; the wheels, the brake, the gusts; the ground that glows before lightning strikes; and right click. Only looks, and asking.

const DRAWN := 300.0
const WOOD := Color("#8a6238")
const CLOTH := Color("#e9dfc6")
const IRON := Color("#5b5d66")
const GLOW := Color(0.62, 0.85, 1.0)
const LONG := 9.5

var sync: StormSync
var me: Callable
var swing: Callable
## Callable() -> float: the clock everybody shares, in seconds.
var seconds: Callable
## Callable(near): flash and thunder.
var strike: Callable

var _hubs: Array[Node3D] = []
var _arms: Array = []  # for each tower its four sails
var _pace: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _glows: Array[MeshInstance3D] = []
var _lying: Array[Node3D] = []
var _wheels: Array[Node3D] = []
var _brake: Node3D
var _lever: Node3D
var _streaks: CPUParticles3D
var _marks: Array = []  # [ring, seconds left, bolt, where]
var _things: Dictionary = {}  # StormTowers.thing: where each is
var _time := 0.0
var _blew := false
var _layer := CanvasLayer.new()
var _hint := Label.new()


func setup(p_sync: StormSync) -> void:
	sync = p_sync
	if not StormIsles.exists():
		set_process(false)
		set_process_input(false)
		return
	_layer.layer = 4
	add_child(_layer)
	HeartView._words_look(_hint)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_layer.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_top = 105
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.visible = false
	for what: String in ["sail_0", "sail_1", "sail_2", "sail_3", "wheel_0", "wheel_1", "wheel_2", "brake", "engine"]:
		_things[what] = StormTowers.thing(sync.world_seed, what)
	_build()
	sync.changed.connect(_show)
	sync.marked.connect(_mark)
	sync.woke.connect(_on_woke)
	_show()
	for k in 4:
		_pace[k] = 1.0 if sync.turning.has(k + 1) else 0.0


# --- What it is made of -----------------------------------------------------------------------------

static func _part(boxes: Array) -> MeshInstance3D:
	return JeepBody._mesh(PetShape.mesh(boxes), JeepBody._paint(), true)


## One sail, from the hub up: a spar, a lattice and cloth on one side of it.
static func make_sail() -> MeshInstance3D:
	var parts: Array = [PetShape.box(Vector3(0.34, LONG, 0.34), Vector3(0, LONG / 2.0, 0), WOOD)]
	for i in 6:
		parts.append(PetShape.box(Vector3(2.0, 0.14, 0.14), Vector3(0.95, 2.4 + 1.35 * i, 0), WOOD))
	parts.append(PetShape.box(Vector3(0.14, 6.9, 0.14), Vector3(1.9, 5.8, 0), WOOD))
	parts.append(PetShape.box(Vector3(1.62, 6.7, 0.06), Vector3(1.02, 5.8, 0.1), CLOTH))
	return _part(parts)


func _build() -> void:
	var s := sync.world_seed
	for i in StormTowers.TOWERS:
		var hub := Node3D.new()
		hub.position = StormTowers.hub(s, i)
		var face := StormIsles.facing(StormIsles.isles(s)[i])
		hub.rotation.y = atan2(face.x, face.y)
		add_child(hub)
		var turns := Node3D.new()
		turns.rotation.z = 0.35 * i
		hub.add_child(turns)
		turns.add_child(_part([PetShape.box(Vector3(1.1, 1.1, 0.9), Vector3.ZERO, WOOD), PetShape.box(Vector3(0.6, 0.6, 0.5), Vector3(0, 0, 0.6), IRON)]))
		var arms: Array[Node3D] = []
		for k in 4:
			var a := make_sail()
			a.rotation.z = TAU * k / 4.0
			turns.add_child(a)
			arms.append(a)
		_hubs.append(turns)
		_arms.append(arms)
	for at in StormTowers.rods(s):
		var ball := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.62
		mesh.height = 1.24
		mesh.radial_segments = 12
		mesh.rings = 6
		ball.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = GLOW
		ball.material_override = mat
		ball.position = at
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ball)
		_glows.append(ball)
	for at in StormTowers.sails(s):
		var roll := _part([PetShape.box(Vector3(3.4, 0.5, 0.6), Vector3(0, 0.28, 0), CLOTH), PetShape.box(Vector3(4.0, 0.2, 0.2), Vector3(0, 0.62, 0), WOOD),
			PetShape.box(Vector3(0.12, 0.58, 0.68), Vector3(-1.0, 0.28, 0), IRON), PetShape.box(Vector3(0.12, 0.58, 0.68), Vector3(1.0, 0.28, 0), IRON),
			PetShape.box(Vector3(1.5, 0.06, 1.7), Vector3(0.5, 0.05, 0.9), CLOTH)])
		roll.position = at
		roll.rotation.y = at.x * 1.7
		add_child(roll)
		_lying.append(roll)
	var way := StormTowers.wind_way(s)
	for at in StormTowers.wheels(s):
		var post := _part([PetShape.box(Vector3(0.5, 1.3, 0.5), Vector3(0, 0.65, 0), IRON), PetShape.box(Vector3(0.9, 0.18, 0.9), Vector3(0, 0.09, 0), IRON)])
		post.position = at
		post.rotation.y = atan2(way.x, way.z)
		add_child(post)
		var spokes: Array = [PetShape.box(Vector3(0.3, 0.3, 0.3), Vector3.ZERO, IRON)]
		for k in 4:
			var a := PI * k / 4.0
			spokes.append(PetShape.box(Vector3(0.1, 1.9, 0.1), Vector3.ZERO, WOOD, Vector3(0, 0, a)) if k < 2 else PetShape.box(Vector3(0.1, 1.9, 0.1), Vector3(0, 0, 0.05), WOOD, Vector3(0, 0, a)))
		for k in 12:
			var a := TAU * k / 12.0
			spokes.append(PetShape.box(Vector3(0.5, 0.14, 0.16), Vector3(-sin(a) * 0.85, cos(a) * 0.85, 0), WOOD, Vector3(0, 0, a)))
		var wheel := _part(spokes)
		wheel.position = Vector3(0, 1.35, 0.4)
		post.add_child(wheel)
		_wheels.append(wheel)
	var stand := _part([PetShape.box(Vector3(0.8, 0.5, 0.8), Vector3(0, 0.25, 0), IRON)])
	stand.position = StormTowers.brake(s)
	add_child(stand)
	_brake = _part([PetShape.box(Vector3(0.16, 1.7, 0.16), Vector3(0, 0.85, 0), WOOD), PetShape.box(Vector3(0.3, 0.3, 0.3), Vector3(0, 1.7, 0), Color("#a8432f"))])
	_brake.position.y = 0.4
	stand.add_child(_brake)
	var engine := Node3D.new()  # (S23-4)
	engine.position = StormTowers.engine(s)
	add_child(engine)
	engine.add_child(_part([PetShape.box(Vector3(1.3, 0.9, 0.9), Vector3(0, 0.45, 0), Color("#4b4c57")), PetShape.box(Vector3(1.4, 0.12, 1.0), Vector3(0, 0.92, 0), Color("#b98a42")), PetShape.box(Vector3(0.24, 0.9, 0.24), Vector3(-0.45, 1.35, 0.2), Color("#a35a3a")),
		PetShape.box(Vector3(0.24, 1.2, 0.24), Vector3(0.45, 1.5, 0.2), Color("#a35a3a")), PetShape.box(Vector3(0.5, 0.5, 0.1), Vector3(0, 0.5, -0.46), Color("#e9e2cf"))]))
	_lever = _part([PetShape.box(Vector3(0.14, 1.3, 0.14), Vector3(0, 0.65, 0), Color("#b98a42")), PetShape.box(Vector3(0.28, 0.28, 0.28), Vector3(0, 1.35, 0), Color("#a8432f"))])
	_lever.position = Vector3(0, 0.9, -0.1)
	engine.add_child(_lever)
	_streaks = CPUParticles3D.new()
	var thin := BoxMesh.new()
	thin.size = Vector3(0.05, 0.05, 2.6)
	_streaks.mesh = thin
	var pale := StandardMaterial3D.new()
	pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pale.albedo_color = Color(0.92, 0.97, 1.0, 0.5)
	_streaks.material_override = pale
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streaks.amount = 110
	_streaks.lifetime = 1.5
	_streaks.local_coords = true
	_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_streaks.emission_box_extents = Vector3(22, 3.0, 6)
	_streaks.direction = Vector3(0, 0, 1)
	_streaks.spread = 1.0
	_streaks.gravity = Vector3.ZERO
	_streaks.initial_velocity_min = 30.0
	_streaks.initial_velocity_max = 40.0
	_streaks.emitting = false
	var mid: Dictionary = StormIsles.isles(s)[StormTowers.BELLOWS]
	_streaks.position = Vector3(mid.at.x + 0.5, float(mid.level) + 3.5, mid.at.y + 0.5) - way * 32.0
	_streaks.rotation.y = atan2(way.x, way.z)
	add_child(_streaks)


func _show() -> void:
	for i in _glows.size():
		_glows[i].visible = sync.rods.has(i) or sync.turning.has(StormTowers.ANVIL)
	for i in _lying.size():
		var back := sync.sails.has(i) or sync.turning.has(StormTowers.ORCHARD)
		if back and _lying[i].visible and visible and is_inside_tree():
			_fly_back(_lying[i].duplicate(), _arms[StormTowers.ORCHARD - 1][i])
			_lying[i].visible = false
			continue
		_lying[i].visible = not back
		(_arms[StormTowers.ORCHARD - 1][i] as Node3D).visible = back


## A sail goes home through the air, and is there.
func _fly_back(roll: Node3D, arm: Node3D) -> void:
	add_child(roll)
	var from := roll.position
	var to := StormTowers.hub(sync.world_seed, StormTowers.ORCHARD)
	BlockEffects.sound(self, from, CombatSfx.pick("swing"), 4.0).pitch_scale = 0.6
	var tween := roll.create_tween()
	tween.tween_method(func(u: float) -> void:
		roll.position = from.lerp(to, u) + Vector3(0, 9.0 * sin(PI * u), 0)
		roll.rotation = Vector3(u * TAU, roll.rotation.y, 0), 0.0, 1.0, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		arm.visible = true
		BlockEffects.burst(self, to, CLOTH, 24, 5.0, 0.12, 0.6, true)
		roll.queue_free())


# --- What moves -------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	var p: PlayerController = me.call() if me.is_valid() else null
	var near := p != null and Vector2(p.global_position.x, p.global_position.z).distance_to(StormIsles.center(sync.world_seed)) < DRAWN
	visible = near
	if not near:
		_hint.visible = false
		_streaks.emitting = false
		return
	for k in 4:
		_pace[k] = move_toward(_pace[k], 1.0 if sync.turning.has(k + 1) else 0.0, delta * 0.2)
		_hubs[k].rotation.z -= delta * _pace[k] * 0.9
		if _pace[k] <= 0.0:
			_hubs[k].rotation.z += sin(_time * 0.7 + k) * 0.02 * delta  # (they creak in the storm)
	for i in _glows.size():
		_glows[i].scale = Vector3.ONE * (1.0 + 0.1 * sin(_time * 6.0 + i))
	for i in _wheels.size():
		_wheels[i].rotation.z += delta * (6.0 if sync.turning.has(StormTowers.BELLOWS) else 7.0 * smoothstep(0.0, 8.0, sync.wheels[i]))
	_lever.rotation.x = lerpf(_lever.rotation.x, 0.8 if StormIsles.calm_on.has(StormIsles.EYE) else -0.6, 1.0 - exp(-delta * 4.0))
	_brake.rotation.x = lerpf(_brake.rotation.x, 0.9 if sync.turning.has(StormTowers.WRECK) else -0.5 + 0.08 * sin(_time * 11.0) * (0.0 if sync.combat.waves.is_empty() else 1.0), 1.0 - exp(-delta * 4.0))
	_gusts(p)
	_strikes(delta, p)
	var what := aimed()
	_hint.visible = what != "" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if what != "":
		_hint.text = Strings.t("storm.hint.%s" % what.get_slice("_", 0))


func _gusts(p: PlayerController) -> void:
	var on: bool = seconds.is_valid() and not sync.turning.has(StormTowers.BELLOWS) and StormTowers.isle_of(sync.world_seed, p.global_position) == StormTowers.BELLOWS
	# (a moment early: one sees it coming)
	var blows := on and StormTowers.gust(float(seconds.call()) + 0.45) > 0.1
	_streaks.emitting = blows
	if blows and not _blew:
		BlockEffects.sound(self, p.global_position - StormTowers.wind_way(sync.world_seed) * 6.0, CombatSfx.pick("strong"), 2.0).pitch_scale = 0.45
	_blew = blows


## The ground at `at` begins to glow.
func _mark(at: Vector3) -> void:
	if not visible:
		return
	var ring := CrystalBody.ring(StormTowers.STRIKES)
	(ring.material_override as StandardMaterial3D).albedo_color = Color(GLOW, 0.0)
	ring.position = at + Vector3(0, 0.15, 0)
	add_child(ring)
	_marks.append([ring, StormTowers.GLOWS, null, at])
	BlockEffects.sound(self, at, CombatSfx.pick("warn"), -2.0)


func _strikes(delta: float, p: PlayerController) -> void:
	for m: Array in _marks.duplicate():
		m[1] -= delta
		if m[2] == null:
			var u := 1.0 - clampf(float(m[1]) / StormTowers.GLOWS, 0.0, 1.0)
			((m[0] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = smoothstep(0.0, 0.2, u) * (0.8 + 0.2 * sin(u * u * 60.0))
			if m[1] > 0.0:
				continue
			m[1] = 0.28
			m[2] = _bolt(_drawn_to(m[3]))
			BlockEffects.burst(self, (m[3] as Vector3) + Vector3(0, 0.3, 0), GLOW, 40, 8.0, 0.08, 0.9, true)
			if strike.is_valid():
				strike.call(clampf(1.0 - p.global_position.distance_to(m[3]) / 60.0, 0.2, 1.0))
		elif m[1] <= 0.0:
			(m[0] as Node3D).queue_free()
			(m[2] as Node3D).queue_free()
			_marks.erase(m)


## The top of the rod that takes a strike at `at`, or `at` itself.
func _drawn_to(at: Vector3) -> Vector3:
	for rod in StormTowers.rods(sync.world_seed):
		if Vector2(rod.x - at.x, rod.z - at.z).length() < StormTowers.DRAWS:
			return rod
	return at


func _bolt(to: Vector3) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := to
	for i in 9:
		var q := p + Vector3(randf_range(-1.6, 1.6), randf_range(3.0, 5.0), randf_range(-1.6, 1.6))
		for side: Vector3 in [Vector3(0.12, 0, 0), Vector3(0, 0, 0.12)]:
			for v: Vector3 in [p - side, p + side, q + side, p - side, q + side, q - side]:
				st.add_vertex(v)
		p = q
	var out := MeshInstance3D.new()
	out.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.95, 0.97, 1.0)
	out.material_override = mat
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(out)
	return out


func _on_woke(i: int) -> void:
	_show()
	if visible:
		var at := StormTowers.hub(sync.world_seed, i)
		BlockEffects.burst(self, at, CLOTH, 120, 12.0, 0.12, 1.0, true)
		BlockEffects.sound(self, at, CombatSfx.pick("parry"), 8.0)


# --- The mouse --------------------------------------------------------------------------------------

## The thing in reach that the player here looks at, or "".
func aimed() -> String:
	var p: PlayerController = me.call() if me.is_valid() else null
	if p == null or p.riding:
		return ""
	var isle := StormIsles.EYE if StormIsles.on_eye(sync.world_seed, p.global_position) else StormTowers.isle_of(sync.world_seed, p.global_position)
	var all: Array[String] = []
	match isle:
		StormTowers.ORCHARD:
			all.assign(["sail_0", "sail_1", "sail_2", "sail_3"])
		StormTowers.BELLOWS:
			all.assign(["wheel_0", "wheel_1", "wheel_2"])
		StormTowers.WRECK:
			all.assign(["brake"])
		StormIsles.EYE:
			all.assign(["engine"])
	var best := ""
	var most := 0.8
	for what in all:
		if not sync.in_use(what):
			continue
		var at: Vector3 = _things[what]
		var to := at + Vector3(0, 0.4 if isle == StormTowers.ORCHARD else 1.2, 0) - p.head.global_position
		if at.distance_to(p.global_position) <= StormSync.REACH and to.normalized().dot(-p.head.global_basis.z) > most:
			most = to.normalized().dot(-p.head.global_basis.z)
			best = what
	return best


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		return
	var what := aimed()
	if what == "":
		return
	sync.request_use(what)
	if swing.is_valid():
		swing.call()
	get_viewport().set_input_as_handled()
