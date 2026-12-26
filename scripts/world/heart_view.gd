class_name HeartView
extends Node3D
## S13-1, S13-2: how the last scene (HeartSync, Snuffer) looks and sounds to whoever is in it: the hall, the lamps, everybody's own small light, the
## Snuffer and his shades, the dark, the answers and the dawn. All of it is made here and none of it is blocks: the hall is there only while the player here is in it.

const R := 11.0
const HIGH := 8.0
const SIDES := 20
## The page on his table, and the candle beside it.
const PAGE_AT := Vector3(1.9, 0.95, -18.6)
const CANDLE_AT := Vector3(2.35, 0.95, -18.9)
const FLAME := Color(1.0, 0.72, 0.36)
const COLD := Color(0.5, 0.6, 0.85)
## How dark the dark is with the "softer dark" setting.
const SOFT := 0.84
## The lanterns on the shelves of his den: rows, and how many in each.
const SHELF := Vector2i(3, 7)

var sync: HeartSync
var species: Dictionary = {}
## Callable(peer) -> Node3D's feet or null; Callable() -> bool: "softer dark".
var bodies: Callable
var soft_dark: Callable
var music: MusicPlayer
var place_sounds: PlaceSounds
var wind: WindSound
var weather: WeatherView
var wildlife: WildlifeView

var _hall: Node3D
var _lamps: Array[Dictionary] = []  # {flame: MeshInstance3D, light: OmniLight3D}
var _great: Dictionary
var _night: Dictionary
var _stair: OmniLight3D
var _beams: Array[MeshInstance3D] = []
var _held: Dictionary = {}  # peer -> {flame, light}
var _man: SnufferBody
var _shades: ShadowView
var _shade_bodies: Array[Node3D] = []
var _had_shades := false
var _wreck: Node3D
var _act := ""
var _slammed := false
var _ring: MeshInstance3D
var _fast := 0.0
var _step_in := 0.0
var _reels := 0
var _outs := 0
var _flash: Dictionary = {}  # peer -> 1..0: a light raised just now
var _lights_were: Dictionary = {}
var _his := Label.new()
var _his_left := 0.0
var _friend_in := 0.0
var _stolen: StandardMaterial3D
var _friends: Array[PetBody] = []
var _friends_of: Array = []
var _layer := CanvasLayer.new()
var _dark := ColorRect.new()
var _words := Label.new()
var _words_left := 0.0
var _dot := ColorRect.new()
var _phase := ""
var _heard := 0
var _out: Array[bool] = [false, false, false, false]
var _said: Dictionary = {}
var _muted := false
var _tune := AudioStreamPlayer.new()
var _notes: Dictionary = {}  # how many -> stream (made on a worker thread)
var _task := -1

static var _stone_mat: Dictionary = {}
static var _iron: AudioStreamWAV


func setup(p_sync: HeartSync) -> void:
	sync = p_sync
	process_priority = 10  # after SilenceView, which says how loud the world is
	sync.opened.connect(_on_opened)
	_layer.layer = 9  # over everything but the console and the break screen
	add_child(_layer)
	_dark.color = Color(0, 0, 0, 0)
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_dark)
	_words.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_words.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_words.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_words.offset_bottom = -190
	_words_look(_words)
	_layer.add_child(_words)
	_words_look(_his)
	_his.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_his.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_his.offset_top = 96
	_his.add_theme_color_override("font_color", Color(0.86, 0.36, 0.32))
	_layer.add_child(_his)
	_dot.color = Color(1, 1, 1, 0.45)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_dot)
	_dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_dot.size = Vector2(4, 4)
	_dot.position -= Vector2(2, 2)
	add_child(_tune)
	_layer.visible = false
	_shades = ShadowView.new()  # (only for how they look)
	_shades.setup(null, func() -> Camera3D: return get_viewport().get_camera_3d())
	add_child(_shades)
	_shades.set_process(false)


static func _words_look(l: Label) -> void:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", HavenLook.heading())
	l.add_theme_font_size_override("font_size", 25)
	l.add_theme_color_override("font_color", Color(1.0, 0.93, 0.8))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 7)


func _exit_tree() -> void:
	_mute(false)
	_end_task()


func _end_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _on_opened(is_open: bool) -> void:
	_mute(false)
	_layer.visible = is_open
	_dark.color.a = 0.0
	_words.text = ""
	_his.text = ""
	_act = ""
	_reels = 0
	_had_shades = false
	_flash.clear()
	_lights_were = {}
	_tune.stop()
	for b in _friends:
		b.queue_free()
	_friends.clear()
	_friends_of = []
	_held.clear()
	if _hall != null:
		_hall.queue_free()
		_hall = null
	if not is_open:
		return
	_phase = ""
	_heard = 0
	_out = [false, false, false, false]
	_said = {}
	build(sync.hall)
	if _task < 0 and _notes.is_empty():
		var out := _notes
		_task = WorkerThreadPool.add_task(func() -> void:
			var made := {}
			for i in MusicMaker.VALLEY.size():
				made[i] = answer_note(i)
			out.merge(made), false, "the answers")


## Answer `i`: one note of the valley's tune, with its low one.
static func answer_note(i: int) -> AudioStreamWAV:
	var n: Array = MusicMaker.VALLEY[i % MusicMaker.VALLEY.size()]
	return MusicMaker.play([[0.02, int(n[1]) - 12, 2.4, 0.3], [0.03, n[1], 3.0, 0.6]], 7 + i)


# --- The hall -------------------------------------------------------------------------------------

func build(at: Vector3) -> void:
	_hall = Node3D.new()
	_hall.name = "Hall"
	add_child(_hall)
	_hall.global_position = at
	var stone := _stone(BlockTextures.Tile.CITY_STONE, 0.62)
	var carved := _stone(BlockTextures.Tile.CARVED_STONE, 0.75)
	_box(Vector3(30, 1, 50), Vector3(0, -0.5, 0), stone)
	_box(Vector3(26, 1, 26), Vector3(0, HIGH + 0.5, 0), stone)
	var wide := 2.0 * (R + 0.5) * tan(PI / SIDES) + 0.02
	for i in SIDES:
		var a := TAU * i / SIDES
		var door := i == 0 or i == 10
		var tall := HIGH - 3.6 if door else HIGH
		_box(Vector3(wide, tall, 1.0), Vector3(sin(a) * (R + 0.5), HIGH - tall * 0.5, cos(a) * (R + 0.5)), stone, a)
		if i % 5 == 2:
			_pillar(Vector3(sin(a + PI / SIDES) * (R - 0.7), 0, cos(a + PI / SIDES) * (R - 0.7)), carved)
	# The stair, which goes up into the dark; its door is the way back.
	for side: float in [-1.0, 1.0]:
		_box(Vector3(1, 9, 12), Vector3(side * 2.3, 4.5, R + 5.6), stone)
		_box(Vector3(1, 5, 4.4), Vector3(side * 2.3, 2.5, -R - 2.2), stone)
		_box(Vector3(1, 5, 8), Vector3(side * 4.4, 2.5, -R - 7.4), stone)
		_box(Vector3(2.4, 5, 1), Vector3(side * 3.0, 2.5, -R - 3.9), stone)
	for s in 7:
		_box(Vector3(3.7, 0.5 * (s + 1), 0.75), Vector3(0, 0.25 * (s + 1), R + 2.6 + s * 0.75), stone)
	_box(Vector3(3.7, 9, 1), Vector3(0, 4.5, R + 8.4), stone)
	_box(Vector3(5.6, 1, 10), Vector3(0, 9.0, R + 5.0), stone)
	# His den: a table, and shelf upon shelf of lanterns that were somebody's.
	_box(Vector3(9.8, 5, 1), Vector3(0, 2.5, -R - 11.0), stone)
	_box(Vector3(9.8, 1, 12), Vector3(0, 4.3, -R - 6.0), stone)
	_box(Vector3(1.7, 0.1, 1.0), Vector3(PAGE_AT.x, 0.85, PAGE_AT.z), _wood())
	for x: float in [-0.7, 0.7]:
		_box(Vector3(0.1, 0.8, 0.8), Vector3(PAGE_AT.x + x, 0.4, PAGE_AT.z), _wood())
	_box(Vector3(0.26, 0.012, 0.34), PAGE_AT + Vector3(0, -0.04, 0), _plain(Color(0.88, 0.82, 0.66)), 0.25)
	_box(Vector3(0.06, 0.12, 0.06), CANDLE_AT + Vector3(0, 0.0, 0), _plain(Color(0.9, 0.86, 0.74)))
	_stolen = StandardMaterial3D.new()
	_stolen.albedo_color = Color(0.16, 0.18, 0.2)
	_stolen.emission_enabled = true
	_stolen.emission = Color(1.0, 0.66, 0.28)
	_stolen.emission_energy_multiplier = 0.0
	var iron_mat := _plain(SnufferBody.IRON.darkened(0.3))
	for row in SHELF.x:
		_box(Vector3(0.55, 0.06, 6.2), Vector3(-3.55, 0.7 + row * 0.95, -R - 7.3), _wood())
		for i in SHELF.y:
			var spot := Vector3(-3.55 + 0.06 * ((i * 7 + row) % 3 - 1), 0.73 + row * 0.95, -R - 4.7 - i * 0.86)
			_round(0.12, 0.13, 0.05, spot, iron_mat, false)
			_round(0.085, 0.085, 0.22, spot + Vector3(0, 0.05, 0), _stolen, false)
			_round(0.03, 0.13, 0.1, spot + Vector3(0, 0.27, 0), iron_mat, false)
	_dais(carved)
	_lamps.clear()
	_beams.clear()
	for i in 4:
		_stand(Snuffer.LAMPS[i])
		_lamps.append(_light(Snuffer.LAMPS[i] + Vector3(0, 1.42, 0), 1.0, 10.0))
		_beams.append(_beam(Snuffer.LAMPS[i] + Vector3(0, 1.5, 0), Vector3(0, 2.5, 0)))
	_great = _light(Vector3(0, 2.2, 0), 4.2, 26.0)
	_night = _light(CANDLE_AT + Vector3(0, 0.06, 0), 0.35, 11.0)
	_stair = OmniLight3D.new()
	_stair.light_color = Color(1.0, 0.85, 0.6)
	_stair.omni_range = 26.0
	_stair.omni_attenuation = 0.7
	_stair.light_energy = 0.0
	_hall.add_child(_stair)
	_stair.position = Vector3(0, 3.0, R + 1.6)
	var faint := OmniLight3D.new()  # so that nobody is quite lost
	faint.light_color = COLD
	faint.light_energy = 0.35
	faint.omni_range = 24.0
	faint.omni_attenuation = 0.6
	_hall.add_child(faint)
	faint.position = Vector3(0, 6.5, 0)
	_make_man()


func _box(size: Vector3, at: Vector3, mat: Material, turn := 0.0) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	shape.shape = b
	body.add_child(shape)
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(m)
	_hall.add_child(body)
	body.position = at
	body.rotation.y = turn


func _round(top: float, bottom: float, high: float, at: Vector3, mat: Material, solid := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = high
	mesh.radial_segments = 24
	mesh.rings = 1
	mesh.material = mat
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hall.add_child(m)
	m.position = at + Vector3(0, high * 0.5, 0)
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var c := CylinderShape3D.new()
		c.radius = maxf(top, bottom)
		c.height = high
		shape.shape = c
		body.add_child(shape)
		_hall.add_child(body)
		body.position = m.position
	return m


func _pillar(at: Vector3, mat: Material) -> void:
	_round(0.75, 0.8, 0.5, at, mat)
	_round(0.5, 0.55, HIGH - 1.0, at + Vector3(0, 0.5, 0), mat)
	_round(0.8, 0.6, 0.5, at + Vector3(0, HIGH - 0.5, 0), mat)


func _stand(at: Vector3) -> void:
	var brass := _metal()
	_round(0.3, 0.36, 0.12, at, brass)
	_round(0.07, 0.09, 1.1, at + Vector3(0, 0.12, 0), brass)
	_round(0.34, 0.12, 0.2, at + Vector3(0, 1.2, 0), brass, false)


func _dais(mat: Material) -> void:
	var brass := _metal()
	_round(2.5, 2.6, 0.3, Vector3.ZERO, mat)
	_round(1.7, 1.8, 0.3, Vector3(0, 0.3, 0), mat)
	_round(0.35, 0.6, 0.9, Vector3(0, 0.6, 0), brass)
	_round(1.35, 0.4, 0.65, Vector3(0, 1.5, 0), brass)
	_round(1.42, 1.38, 0.1, Vector3(0, 2.12, 0), brass, false)


## A flame of `size` at `at`, out to begin with.
func _light(at: Vector3, size: float, far: float) -> Dictionary:
	var flame := MeshInstance3D.new()
	flame.mesh = _flame_mesh(size)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hall.add_child(flame)
	flame.position = at
	var light := OmniLight3D.new()
	light.light_color = FLAME
	light.omni_range = far
	light.light_energy = 0.0
	_hall.add_child(light)
	light.position = at + Vector3(0, 0.35 * size, 0)
	flame.scale = Vector3.ONE * 0.001
	return {"flame": flame, "light": light, "now": 0.0, "size": size}


## Two soft drops, one in the other.
static func _flame_mesh(size: float) -> Mesh:
	var st := SurfaceTool.new()
	var out := ArrayMesh.new()
	for k in 2:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var wide := (0.13 if k == 0 else 0.075) * size
		var high := (0.5 if k == 0 else 0.3) * size
		for ring in 7:
			for i in 10:
				var quad: Array[Vector3] = []
				for c: Vector2 in [Vector2(ring, i), Vector2(ring + 1, i), Vector2(ring + 1, i + 1), Vector2(ring, i), Vector2(ring + 1, i + 1), Vector2(ring, i + 1)]:
					var u := c.x / 7.0
					var r := wide * sin(PI * pow(u, 0.6))
					quad.append(Vector3(cos(TAU * c.y / 10.0) * r, u * high, sin(TAU * c.y / 10.0) * r))
				for v in quad:
					st.add_vertex(v)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.62, 0.2, 0.75) if k == 0 else Color(1.0, 0.95, 0.75)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.render_priority = 4  # (over the glow behind them)
		if k == 0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		st.set_material(mat)
		out = st.commit(out)
	return out


## A thread of light from a lamp to the great one: as strong as the four have joined.
func _beam(from: Vector3, to: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = 0.05
	mesh.height = from.distance_to(to)
	mesh.radial_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.75, 0.4, 0.0)
	mesh.material = mat
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hall.add_child(m)
	m.position = (from + to) * 0.5
	m.basis = Basis(Quaternion(Vector3.UP, (to - from).normalized()))
	return m


static func _stone(tile: int, shade: float) -> StandardMaterial3D:
	if not _stone_mat.has(tile):
		var img := BlockTextures.make_tile(tile, 0)
		img.generate_mipmaps()
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = ImageTexture.create_from_image(img)
		mat.albedo_color = Color(shade, shade, shade * 1.03)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		mat.uv1_triplanar = true
		mat.uv1_triplanar_sharpness = 20.0
		mat.roughness = 1.0
		_stone_mat[tile] = mat
	return _stone_mat[tile]


static func _plain(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.95
	return mat


static func _wood() -> StandardMaterial3D:
	return _plain(Color(0.36, 0.25, 0.16))


static func _metal() -> StandardMaterial3D:
	var mat := _plain(Color(0.62, 0.45, 0.2))
	mat.roughness = 0.5
	mat.metallic = 0.3
	return mat


# --- The Snuffer ----------------------------------------------------------------------------------

func _make_man() -> void:
	_man = SnufferBody.new()
	_man.name = "Snuffer"
	_hall.add_child(_man)
	_man.position = sync.fight.pos
	_man.rotation.y = PI
	_shade_bodies.clear()
	for i in Snuffer.SHADES:
		var s := _shades.make_body()
		s.visible = false
		_hall.add_child(s)
		_shade_bodies.append(s)
	_wreck = null
	_ring = dark_ring()
	_hall.add_child(_ring)


## The ring of dark that runs out over the floor when he strikes it: one block in radius (scale it).
static func dark_ring() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.93
	t.outer_radius = 1.0
	t.rings = 48
	t.ring_segments = 8
	m.mesh = t
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.55, 0.3, 0.95)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	return m


## Whom he looks at when he is not at a lamp: the nearest player.
func _nearest(at: Vector3) -> Vector3:
	var best := Vector3.INF
	var all: Dictionary = bodies.call()
	for peer in sync.inside:
		if is_instance_valid(all.get(peer)):
			var p := (all[peer] as Node3D).global_position - (sync.hall as Vector3)
			if not best.is_finite() or p.distance_to(at) < best.distance_to(at):
				best = p
	return best


func _move_man(delta: float) -> void:
	var h := sync.fight
	var before := _man.position
	_man.visible = not h.phase in ["black", "rest"] and not (h.phase == "dawn" and h.pos.z < Snuffer.GONE.z + 0.4)
	_man.position = _man.position.lerp(h.pos, 1.0 - exp(-delta * 12.0)) if _man.position.distance_to(h.pos) < 6.0 else h.pos
	var moved := _man.position - before
	moved.y = 0.0
	_fast = lerpf(_fast, moved.length() / maxf(delta, 0.001), 1.0 - exp(-delta * 8.0))
	var going := _fast > 0.5
	var look := _nearest(_man.position) - _man.position
	if h.act in ["raise", "press"] and h.target >= 0:
		look = Snuffer.LAMPS[h.target] - _man.position
	elif h.act != "reel" and h.act != "swing" and going:
		look = moved
	if look.is_finite() and Vector2(look.x, look.z).length() > 0.001:
		_man.rotation.y = lerp_angle(_man.rotation.y, atan2(-look.x, -look.z), 1.0 - exp(-delta * 9.0))
	var act := h.act
	var t := h.act_t
	if h.phase == "gather":
		act = "strike"
		t = clampf(h.since / Snuffer.GATHER, 0.0, 1.0)
	_man.show_act(act, t, going and act != "reel", h.braced() or h.phase in ["answers", "hands"] and h.answered() * 2 > h.answers or h.phase == "dawn")
	_man.light_lanterns(smoothstep(Snuffer.BREAKS, Snuffer.BREAKS + 2.5, h.since) if h.phase == "dawn" else 0.0)
	_step_in = maxf(_step_in - delta * _fast, 0.0)  # his pole rings on the floor as he walks
	if going and act == "walk" and _step_in <= 0.0 and h.phase == "four":
		_step_in = 2.4
		_sound(iron(), h.pos, -13.0, 0.8)
	if act == "run" and _wreck == null:
		_wreck = Node3D.new()  # (his pole stays where it broke)
		_hall.add_child(_wreck)
		_man.leave_pole(_wreck)
	_shades._time += delta
	for i in _shade_bodies.size():
		var s := _shade_bodies[i]
		var there := h.shades[i] != Snuffer.NO_SHADE
		var to := h.shades[i] + Vector3(0, 1.15, 0)
		if there and not s.visible:
			s.position = to
		elif not there and s.visible:
			_shades._motes(s.global_position)
		s.visible = there
		if there:
			s.position = s.position.lerp(to, 1.0 - exp(-delta * 8.0))
			_shades._animate(s, 1.0, i)


## Something has just begun: what is heard of it, and what he says to it.
func _watch_man() -> void:
	var h := sync.fight
	if h.act != _act:
		match h.act:
			"swing":
				_sound(BreezeView.gust(), h.pos + Vector3(0, 1.5, 0), 2.0, 1.5)
				_once("heart.say.swing")
			"press":
				_sound(iron(), h.pos + Vector3(0, 1.5, 0), -5.0, 1.5)
				_once("heart.say.press")
			"reel":
				_sound(iron(), h.pos + Vector3(0, 1.0, 0), -2.0, 1.15)
				taunt(["heart.he.light", "heart.he.light2"][_reels % 2], 2.6)
				_reels += 1
			"charge":
				_sound(iron(), h.pos + Vector3(0, 1.5, 0), 0.0, 1.3)
				taunt(["heart.he.charge", "heart.he.charge2"][_reels % 2], 2.0)
				_once("heart.say.charge")
			"slam":
				_sound(BreezeView.gust(), h.pos + Vector3(0, 1.5, 0), 3.0, 0.8)
				_once("heart.say.slam")
			"raise":
				_once("heart.say.raise")
			"broken":
				_sound(iron(), h.pos + Vector3(0, 1.5, 0), 6.0, 0.62)
				_sound(iron(), h.pos + Vector3(0, 0.5, 0), 2.0, 1.4)
			"run":
				taunt("heart.he.run", 5.0)
		_act = h.act
	if h.act == "slam" and h.act_t >= Snuffer.SLAM_FALLS and not _slammed:
		_sound(iron(), h.pos, 7.0, 0.55)
	_slammed = h.act == "slam" and h.act_t >= Snuffer.SLAM_FALLS
	_ring.visible = _slammed
	if _slammed:
		var far := maxf(Snuffer.wave(h.act_t), 0.3)
		_ring.position = h.pos + Vector3(0, 0.16, 0)
		_ring.scale = Vector3(far, 1.0, far)
	var some := h.shades.any(func(s: Vector3) -> bool: return s != Snuffer.NO_SHADE)
	if some and not _had_shades:
		taunt("heart.he.shades", 4.0)
		_once("heart.say.shades")
	_had_shades = some
	for peer: int in h.lights:  # somebody has raised their light
		if float(_lights_were.get(peer, 0.0)) - float(h.lights[peer]) > 0.33 and h.phase == "four":
			_flash[peer] = 1.0
			_sound(BreezeView.gust(), Vector3.INF, -9.0, 1.9)
	_lights_were = h.lights.duplicate()


## What he says: over everybody's own words, in his own colour.
func taunt(key: String, seconds: float) -> void:
	_his.text = Strings.t("heart.he", {"line": Strings.t(key)})
	_his_left = seconds


## Iron on stone, made in code.
static func iron() -> AudioStreamWAV:
	if _iron == null:
		var raw := PackedFloat32Array()
		var rate := PlaceSounds.MIX_RATE
		raw.resize(int(1.3 * rate))
		var parts: Array[Vector3] = [Vector3(212, 0.5, 4.5), Vector3(587, 0.32, 6.0), Vector3(1130, 0.22, 9.0), Vector3(1873, 0.13, 13.0), Vector3(2790, 0.07, 18.0)]
		for i in raw.size():
			var at := float(i) / rate
			var v := 0.0
			for p in parts:
				v += sin(TAU * p.x * at) * p.y * exp(-at * p.z)
			raw[i] = v * minf(at * 900.0, 1.0)
		_iron = PlaceSounds._loop(raw, raw.size(), 0)
		_iron.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return _iron


# --- Each frame -----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _hall == null or not sync.here() or sync.fight == null:
		return
	var h := sync.fight
	if music != null:
		music.silenced = true
	if place_sounds != null:
		place_sounds.quiet = 0.0
	if wind != null:
		wind.quiet = 0.0
	if weather != null:
		weather.quiet = 0.0
	if wildlife != null:
		wildlife.visible = false
	if not sync.is_host:
		h.since += delta  # (between two messages)
	if h.phase != _phase:
		_begin(h.phase)
	_burn(delta)
	_carry(delta)
	_move_man(delta)
	_watch_man()
	_walk_friends()
	_darken(delta)
	_tell(delta)


## A part of the scene begins.
func _begin(phase: String) -> void:
	_phase = phase
	match phase:
		"four":
			say("heart.say.four", {}, 6.0)
			taunt("heart.he.four", 5.0)
		"gather":
			_words_left = minf(_words_left, 0.5)
			taunt("heart.he.gather", Snuffer.GATHER)
			_sound(BreezeView.gust(), Vector3(0, 3, 0), 4.0, 0.45)
		"black":
			_mute(true)
			_words.text = ""
			_words_left = 0.0
			_his_left = 0.0
		"friend":
			_mute(false)
			taunt("heart.he.nobody", 3.6)
			_friend_in = 3.2
		"answers":
			_mute(false)
			_heard = 0
		"hands":
			taunt("heart.he.hands", 5.0)
			say("heart.say.hands" if sync.inside.size() > 1 else "heart.say.hand_alone", {}, 12.0)
		"dawn":
			_tune.stream = load("res://data/music/valley_tune_4.res")
			_tune.volume_db = linear_to_db(maxf((music.volume if music != null else 0.5) * 0.9, 0.0001))
			_tune.play()
			_his_left = 0.0
			say("heart.say.dawn", {}, 6.0)
		"rest":
			say("heart.say.rest", {}, 10.0)


func _speak_friend() -> void:
	var f := _my_friend()
	_sound(small_sound(), Vector3.INF, -4.0, 1.0)
	if not f.is_empty():
		say("heart.say.friend", {"name": f[2] if f[2] != "" else Strings.t(species[f[0]].name_key)}, 4.2)
	else:
		say("heart.say.hand" if sync.inside.size() > 1 else "heart.say.alone", {}, 4.2)


## Shows a line for `seconds` (also for those who play without sound).
func say(key: String, args: Dictionary, seconds: float) -> void:
	_words.text = Strings.t(key, args)
	_words_left = seconds


func _tell(delta: float) -> void:
	var h := sync.fight
	_words_left -= delta
	_words.modulate.a = clampf(_words_left * 2.0, 0.0, 1.0)
	_his_left -= delta
	_his.modulate.a = clampf(_his_left * 2.0, 0.0, 1.0)
	if _friend_in > 0.0:
		_friend_in -= delta
		if _friend_in <= 0.0 and h.phase == "friend":
			_speak_friend()
	if h.phase == "answers":
		if h.answered() * 2 > h.answers and not _said.has("doubt"):
			_said["doubt"] = true
			taunt("heart.he.doubt", 4.0)
		elif h.answered() >= h.answers and not _said.has("stop"):
			_said["stop"] = true
			taunt("heart.he.stop", 3.0)
		while _heard < mini(h.answered(), sync.names.size()):
			say("heart.say.answer", {"name": str(sync.names[_heard]).left(1).to_upper() + str(sync.names[_heard]).substr(1)}, h.answer_gap() + 1.2)
			if _notes.has(_heard % MusicMaker.VALLEY.size()):
				_sound(_notes[_heard % MusicMaker.VALLEY.size()], Vector3.INF, lerpf(-12.0, 0.0, float(_heard) / maxf(sync.names.size() - 1, 1.0)), 1.0)
			_heard += 1
	if h.page and not _said.has("page"):
		_said["page"] = true
		say("heart.say.page", {}, 22.0)
	if h.phase != "four":
		return
	for i in 4:
		var out := h.flames[i] <= 0.0
		if out and not _out[i] and h.since > 1.0 and _said.has("lit%d" % i):
			_sound(BreezeView.gust(), Snuffer.LAMPS[i] + Vector3(0, 1.5, 0), -8.0, 0.8)
			_sound(iron(), Snuffer.LAMPS[i] + Vector3(0, 1.5, 0), -4.0, 0.9)
			if _his_left <= 0.0:
				taunt("heart.he.out%d" % (_outs % 4), 3.4)
			_outs += 1
			_once("heart.say.out")
		if not out:
			_said["lit%d" % i] = true
		_out[i] = out
	if h.all_burn():
		_once("heart.say.join")
	if float(h.lights.get(sync.local_peer, 1.0)) < 0.3:
		_once("heart.say.low" if sync.inside.size() > 1 else "heart.say.low_alone")


func _once(key: String) -> void:
	if not _said.has(key) and _words_left < 1.0:
		_said[key] = true
		say(key, {}, 6.0)


## The lamps, the threads between them, the great one and the light on the stair.
func _burn(delta: float) -> void:
	var h := sync.fight
	var time := Time.get_ticks_msec() * 0.001
	for i in 4:
		_flicker(_lamps[i], h.flames[i], 1.7, time + i * 2.3, delta)
		var mat := (_beams[i].mesh as CylinderMesh).material as StandardMaterial3D
		mat.albedo_color.a = h.joined * 0.55 * minf(h.flames[i] * 2.0, 1.0) * (0.85 + 0.15 * sin(time * 3.0 + i)) if h.phase == "four" else 0.0
	var great := 0.0
	if h.phase == "four":
		great = h.joined * 0.12
	elif h.phase == "hands":
		great = 0.05 + 0.2 * h.hands.size() / maxf(sync.inside.size(), 1.0)
	elif h.phase in ["dawn", "rest"]:
		great = 1.0
	_flicker(_great, great, 4.5, time * 0.8, delta * (0.4 if h.phase == "dawn" else 1.0))
	var over := smoothstep(Snuffer.RUNS, Snuffer.DAWN, h.since) if h.phase == "dawn" else 1.0 if h.phase == "rest" else 0.0
	_flicker(_night, maxf(0.35, over), 1.8, time + 9.0, delta)
	_stolen.emission_energy_multiplier = over * 2.4  # what he took burns again
	_stolen.albedo_color = Color(0.16, 0.18, 0.2).lerp(Color(1.0, 0.75, 0.4), over)
	var up := float(h.answered()) / maxf(h.answers, 1.0)
	_stair.light_energy = move_toward(_stair.light_energy, up * 5.0 * (0.4 if h.phase in ["dawn", "rest"] else 1.0), delta * 1.5)


static func _flicker(l: Dictionary, to: float, energy: float, time: float, delta: float) -> void:
	l.now = move_toward(l.now, to, delta * 1.8)
	var v := float(l.now) * (0.93 + 0.07 * sin(time * 9.0) * sin(time * 5.3))
	(l.light as OmniLight3D).light_energy = v * energy
	(l.light as OmniLight3D).visible = v > 0.01
	(l.flame as Node3D).visible = v > 0.01
	(l.flame as Node3D).scale = Vector3(0.6 + 0.4 * v, maxf(v, 0.05), 0.6 + 0.4 * v)


## Everybody's own small light, a little in front of them.
func _carry(delta: float) -> void:
	var all: Dictionary = bodies.call()
	for peer in _held.keys():
		if not sync.inside.has(peer) or not is_instance_valid(all.get(peer)):
			(_held[peer].flame as Node).queue_free()
			(_held[peer].light as Node).queue_free()
			_held.erase(peer)
	for peer in sync.inside:
		if not is_instance_valid(all.get(peer)):
			continue
		if not _held.has(peer):
			_held[peer] = _light(Vector3.ZERO, 0.32, 7.5)
			var cup := _round(0.075, 0.03, 0.05, Vector3(0, -0.05, 0), _metal(), false)
			cup.reparent(_held[peer].flame, false)
			_held[peer]["cup"] = cup
		var b: Node3D = all[peer]
		var at := b.global_position + b.global_basis * Vector3(0.3, 1.12, -0.5)
		var p := b as PlayerController
		if peer == sync.local_peer and p != null and p.sees_from_eyes():  # (held up where they can see it)
			at = p.head.global_transform * Vector3(0.34, -0.36, -0.72)
		(_held[peer].flame as Node3D).global_position = at
		(_held[peer].light as Node3D).global_position = at + Vector3(0, 0.3, 0)
		_flash[peer] = move_toward(float(_flash.get(peer, 0.0)), 0.0, delta * 1.6)
		_flicker(_held[peer], float(sync.fight.lights.get(peer, 1.0)), 1.0 + 9.0 * float(_flash[peer]), Time.get_ticks_msec() * 0.001 + peer % 7, delta)


## The creature of the player here, or whoever's is there: [species, coat, name, peer], or [].
func _my_friend() -> Array:
	for f: Array in sync.friends:
		if f[3] == sync.local_peer:
			return f
	return sync.friends[0] if not sync.friends.is_empty() and species.has(sync.friends[0][0]) else []


func _walk_friends() -> void:
	if _friends_of != sync.friends:
		for b in _friends:
			b.queue_free()
		_friends.clear()
		_friends_of = sync.friends.duplicate(true)
		for f: Array in _friends_of:
			var b := PetBody.new()
			b.setup(false, null, species.get(f[0]), f[1])
			add_child(b)
			b.global_position = sync.hall + HeartSync.ENTRANCE
			_friends.append(b)
	var h := sync.fight
	var all: Dictionary = bodies.call()
	for i in _friends.size():
		var peer: int = _friends_of[i][3]
		_friends[i].visible = sync.inside.has(peer)
		var owner_body: Variant = all.get(peer)
		if not sync.inside.has(peer) or not is_instance_valid(owner_body):
			continue
		var b: Node3D = owner_body
		var to := b.global_position + b.global_basis * (Vector3(0.7, 0, -1.3) if h.phase in ["black", "friend", "answers"] else Vector3(1.2, 0, 1.0))
		if h.phase == "four" and h.friend_at >= 0 and sync.inside.size() == 1:
			to = (sync.hall as Vector3) + Snuffer.LAMPS[h.friend_at] * 1.16
		to.y = sync.hall.y
		var at := _friends[i].global_position
		var way := to - at
		if way.length() > 0.35:
			var next := at.move_toward(to, get_process_delta_time() * (2.0 + way.length()))
			_friends[i].show_pose(next, atan2(-way.x, -way.z), "walk", 2.5)
			_friends[i].global_position = next
		else:
			_friends[i].show_pose(at, _friends[i].rotation.y, "sit", 0.0)


func _darken(delta: float) -> void:
	var h := sync.fight
	var most := SOFT if soft_dark.is_valid() and soft_dark.call() else 1.0
	var to := 0.0
	var quick := 1.2
	match h.phase:
		"gather":
			to = most if h.since > Snuffer.GATHER - 0.9 else 0.25 * h.since / Snuffer.GATHER
			quick = 2.6
		"black":
			to = most
			quick = 8.0
		"friend":
			to = most * 0.93
			quick = 0.12
		"answers":
			to = most * lerpf(0.88, 0.12, float(h.answered()) / maxf(h.answers, 1.0))
			quick = 0.35
	_dot.visible = h.phase in ["four", "hands", "rest"]
	_dark.color.a = move_toward(_dark.color.a, to, delta * quick)
	var glow := h.phase in ["friend", "answers"]
	for i in _friends.size():
		if glow and _friends[i]._glow_left < 0.5:
			_friends[i].spirit_glow()


## Right click (or left): the light in the hand is raised against him, or his shades.
func _input(event: InputEvent) -> void:
	if _hall != null and sync.here() and sync.fight != null and sync.fight.phase == "four" and event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if float(sync.fight.lights.get(sync.local_peer, 1.0)) < Snuffer.FLARE_COSTS:
			say("heart.say.faint", {}, 1.8)
		else:
			sync.request_use(Snuffer.FLARE)
		get_viewport().set_input_as_handled()


func _mute(on: bool) -> void:
	if on != _muted:
		_muted = on
		AudioServer.set_bus_mute(0, on)


## `at`: in the hall, or INF: where the listener is.
func _sound(stream: AudioStream, at: Vector3, loud: float, pitch: float) -> void:
	if at.is_finite():
		BlockEffects.sound(self, sync.hall + at, stream, loud).pitch_scale = pitch
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = loud
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## The first sound after the dark: something small and warm, close by, that breathes out.
static func small_sound() -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	raw.resize(int(1.2 * PlaceSounds.MIX_RATE))
	PlaceSounds._whistle(raw, 0.05, 0.22, 310.0, 420.0, 0.5)
	PlaceSounds._whistle(raw, 0.34, 0.5, 400.0, 250.0, 0.6)
	var s := PlaceSounds._loop(raw, raw.size(), 0)
	s.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return s
