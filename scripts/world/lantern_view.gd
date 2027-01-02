class_name LanternView
extends Node3D
## S7-10: the Lantern Walk as you see it (LanternSync knows how it stands): the light on each village's square, the one
## that is being carried and how much of it is left, and the star over the first meadow. Only looks.

const BRASS := Color("#d9a441")
const DARK := Color("#6b4a22")
const FLAME := Color("#ffdf8a")
const RANGE := 11.0
const ENERGY := 2.2
## The star hangs this high over the ground, and is drawn no further off than this.
const STAR_HEIGHT := 170.0
const STAR_FURTHEST := 240.0
const STAR_SIZE := 70.0
const CELLS := 12

var sync: LanternSync
## Callable() -> float: how dark it is, 0 (day) to 1.
var night: Callable

var _lamps: Dictionary = {}  # village id -> Node3D
var _carried: Node3D
var _star: MeshInstance3D
var _left: Label
var _spin := 0.0
var _star_y := NAN

static var _frame_mesh: ArrayMesh
static var _flame_mesh: ArrayMesh


func setup(p_sync: LanternSync, p_night: Callable) -> void:
	sync = p_sync
	night = p_night
	_star = MeshInstance3D.new()
	_star.name = "Star"
	var q := QuadMesh.new()
	q.size = Vector2.ONE * STAR_SIZE
	_star.mesh = q
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/world/lantern_star.gdshader")
	_star.material_override = m
	_star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_star.visible = false
	add_child(_star)
	var layer := CanvasLayer.new()
	layer.layer = HeartsBar.HEARTS_LAYER
	_left = Label.new()
	_left.name = "Left"
	_left.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_left.grow_horizontal = Control.GROW_DIRECTION_END
	_left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_left.offset_left = -384.0  # over the hotbar's left end (the hearts are at its right)
	_left.offset_right = -384.0
	_left.offset_top = -HeartsBar.BOTTOM
	_left.offset_bottom = _left.offset_top
	_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left.add_theme_font_size_override("font_size", 18)
	_left.add_theme_color_override("font_color", FLAME)
	_left.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_left.add_theme_constant_override("outline_size", 4)
	_left.visible = false
	layer.add_child(_left)
	add_child(layer)


## "Village light ■■■■■■□□□□□□"
static func text_for(light: float) -> String:
	var n := clampi(ceili(light * CELLS), 0, CELLS)
	return Strings.t("lantern.left", {"bar": "■".repeat(n) + "□".repeat(CELLS - n)})


static func make_lamp() -> Node3D:
	if _frame_mesh == null:
		var b: Array = [PetShape.box(Vector3(0.34, 0.06, 0.34), Vector3(0, 0.03, 0), DARK), PetShape.box(Vector3(0.36, 0.06, 0.36), Vector3(0, 0.46, 0), BRASS),
			PetShape.box(Vector3(0.22, 0.08, 0.22), Vector3(0, 0.53, 0), BRASS), PetShape.box(Vector3(0.04, 0.12, 0.04), Vector3(-0.08, 0.62, 0), DARK),
			PetShape.box(Vector3(0.04, 0.12, 0.04), Vector3(0.08, 0.62, 0), DARK), PetShape.box(Vector3(0.2, 0.04, 0.04), Vector3(0, 0.69, 0), DARK)]
		for x: float in [-0.14, 0.14]:
			for z: float in [-0.14, 0.14]:
				b.append(PetShape.box(Vector3(0.04, 0.4, 0.04), Vector3(x, 0.24, z), BRASS))
		_frame_mesh = PetShape.mesh(b)
		_flame_mesh = PetShape.mesh([PetShape.box(Vector3(0.14, 0.2, 0.14), Vector3(0, 0.2, 0), FLAME), PetShape.box(Vector3(0.08, 0.1, 0.08), Vector3(0, 0.34, 0), Color.WHITE)])
	var out := Node3D.new()
	out.add_child(JeepBody._mesh(_frame_mesh, JeepBody._paint()))
	var glow := StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo = true
	glow.emission_enabled = true
	glow.emission = FLAME
	glow.emission_energy_multiplier = 2.0
	var flame := JeepBody._mesh(_flame_mesh, glow)
	flame.name = "Flame"
	out.add_child(flame)
	var l := OmniLight3D.new()
	l.name = "Light"
	l.light_color = Color("#ffd48a")
	l.omni_range = RANGE
	l.position.y = 0.35
	l.shadow_enabled = false
	out.add_child(l)
	return out


## How bright `lamp` burns: `share` of a full light, by day hardly seen.
static func burn(lamp: Node3D, share: float, dark: float) -> void:
	var flame: Node3D = lamp.get_node("Flame")
	flame.visible = share > 0.0
	flame.scale = Vector3.ONE * lerpf(0.45, 1.0, share)
	var l: OmniLight3D = lamp.get_node("Light")
	l.visible = share > 0.0 and dark > 0.01
	l.light_energy = ENERGY * dark * lerpf(0.25, 1.0, share)
	l.omni_range = RANGE * lerpf(0.4, 1.0, share)


func _process(delta: float) -> void:
	if sync == null:
		return
	_spin += delta
	var cam := get_viewport().get_camera_3d()
	var dark: float = night.call() if night.is_valid() else 1.0
	_place_lamps(dark)
	_place_carried(cam, dark)
	_place_star(cam, dark)
	_left.visible = sync.on and sync.carrier != 0 and sync.carrier == sync.local_peer
	if _left.visible:
		_left.text = text_for(sync.light)


func _place_lamps(dark: float) -> void:
	var all: Dictionary = sync.awake.call() if sync.on and sync.awake.is_valid() else {}
	for id: String in _lamps.keys():
		if not all.has(id):
			(_lamps[id] as Node).queue_free()
			_lamps.erase(id)
	for id: String in all:
		if not _lamps.has(id):
			_lamps[id] = make_lamp()
			add_child(_lamps[id])
			(_lamps[id] as Node3D).position = sync.stands_at(id)
		(_lamps[id] as Node3D).visible = id != sync.from
		burn(_lamps[id], 1.0, dark)


func _place_carried(cam: Camera3D, dark: float) -> void:
	var body: Node3D = null
	if sync.on and sync.carrier != 0 and sync.bodies.is_valid():
		body = (sync.bodies.call() as Dictionary).get(sync.carrier)
	if body == null or not body.is_inside_tree() or cam == null:
		if _carried != null:
			_carried.visible = false
		return
	if _carried == null:
		_carried = make_lamp()
		add_child(_carried)
	_carried.visible = true
	var swing := Basis(Vector3.BACK, sin(_spin * 2.2) * 0.07)
	var me := body as PlayerController
	if sync.carrier == sync.local_peer and (me == null or me.sees_from_eyes()):
		var at := cam.global_transform * Vector3(-0.72, -0.5, -1.05)
		_carried.global_transform = Transform3D(Basis(Vector3.UP, cam.global_rotation.y) * swing * Basis.from_scale(Vector3.ONE * 0.62), at)
	else:
		_carried.global_transform = Transform3D(Basis(Vector3.UP, body.global_rotation.y) * swing * Basis.from_scale(Vector3.ONE * 0.62),
			body.global_position + Vector3(-0.42, 0.45, -0.3).rotated(Vector3.UP, body.global_rotation.y))
	burn(_carried, sync.light, maxf(dark, 0.15))


func _place_star(cam: Camera3D, dark: float) -> void:
	_star.visible = sync.is_done() and cam != null and cam.global_position.y > Underhaven.FROM + 40  # (not through the rock)
	if not _star.visible:
		return
	var way := star_at() - cam.global_position
	_star.global_position = cam.global_position + way.limit_length(STAR_FURTHEST)
	_star.global_basis = Basis.looking_at(way.normalized(), Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.FORWARD)
	(_star.material_override as ShaderMaterial).set_shader_parameter("strength", lerpf(0.35, 1.0, dark))


func star_at() -> Vector3:
	if is_nan(_star_y):  # (once: the seed takes 10 ms over land that nobody is near, S18-1)
		_star_y = TerrainGenerator.height_at(sync.building.edit_log.world_seed, 0, 0) + STAR_HEIGHT
	return Vector3(0.5, _star_y, 0.5)
