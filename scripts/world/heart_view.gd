class_name HeartView
extends Node3D
## S13-1: how the last scene (HeartSync, Hush) looks and sounds to whoever is in it: the hall, the lamps, everybody's own small light, the
## Hush, the dark, the answers and the dawn. All of it is made here and none of it is blocks: the hall is there only while the player here is in it.

const R := 11.0
const HIGH := 8.0
const SIDES := 20
const NIGHT_LAMP := Vector3(1.9, 0.8, -19.2)
const FLAME := Color(1.0, 0.72, 0.36)
const COLD := Color(0.5, 0.6, 0.85)
## How dark the dark is with the "softer dark" setting.
const SOFT := 0.84
const HUSH_TALL := 5.6
## Mist round its hem.
const WISPS := 9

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
var _hush: Node3D
var _skins: Array[ShaderMaterial] = []
var _wisps: Array[MeshInstance3D] = []
var _bow := Vector2.ZERO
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
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.add_theme_font_override("font", HavenLook.heading())
	_words.add_theme_font_size_override("font_size", 25)
	_words.add_theme_color_override("font_color", Color(1.0, 0.93, 0.8))
	_words.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_words.add_theme_constant_override("outline_size", 7)
	_layer.add_child(_words)
	_dot.color = Color(1, 1, 1, 0.45)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_dot)
	_dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_dot.size = Vector2(4, 4)
	_dot.position -= Vector2(2, 2)
	add_child(_tune)
	_layer.visible = false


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
	# The quiet room.
	_box(Vector3(9.8, 5, 1), Vector3(0, 2.5, -R - 11.0), stone)
	_box(Vector3(9.8, 1, 12), Vector3(0, 4.3, -R - 6.0), stone)
	_box(Vector3(0.9, 0.45, 4.2), Vector3(-3.3, 0.22, -R - 7.4), _wood())
	_box(Vector3(0.7, 0.75, 0.7), Vector3(NIGHT_LAMP.x, 0.37, NIGHT_LAMP.z), _wood())
	_box(Vector3(3.4, 0.06, 4.4), Vector3(0, 0.03, Hush.BED.z), _plain(Color(0.36, 0.27, 0.42)))
	_dais(carved)
	_lamps.clear()
	_beams.clear()
	for i in 4:
		_stand(Hush.LAMPS[i])
		_lamps.append(_light(Hush.LAMPS[i] + Vector3(0, 1.42, 0), 1.0, 10.0))
		_beams.append(_beam(Hush.LAMPS[i] + Vector3(0, 1.5, 0), Vector3(0, 2.5, 0)))
	_great = _light(Vector3(0, 2.2, 0), 4.2, 26.0)
	_night = _light(NIGHT_LAMP, 0.7, 7.0)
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
	_make_hush()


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
		mat.render_priority = 4  # (seen through the Hush)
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


# --- The Hush -------------------------------------------------------------------------------------

func _make_hush() -> void:
	_hush = Node3D.new()
	_hush.name = "Hush"
	_hall.add_child(_hush)
	_skins.clear()
	_wisps.clear()
	for k in 3:
		var m := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.height = HUSH_TALL
		mesh.radial_segments = 40
		mesh.rings = 26
		mesh.cap_top = false
		mesh.cap_bottom = false
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/world/hush.gdshader")
		mat.set_shader_parameter("tall", HUSH_TALL * [1.0, 0.95, 0.88][k])
		mat.set_shader_parameter("thick", [1.0, 0.78, 0.52][k])
		mat.set_shader_parameter("color", [Color(0.5, 0.55, 0.66), Color(0.36, 0.4, 0.5), Color(0.2, 0.22, 0.3)][k])
		mat.render_priority = 2 - k
		mesh.material = mat
		m.mesh = mesh
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.custom_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 8, 10))
		_hush.add_child(m)
		_skins.append(mat)
	for k in WISPS:
		var q := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(3.0, 1.5)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		mat.albedo_texture = MistBanks._soft()
		mat.albedo_color = Color(0.45, 0.5, 0.6, 0.2)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		quad.material = mat
		q.mesh = quad
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hush.add_child(q)
		_wisps.append(q)
	_hush.position = sync.hush.pos


## How big it is: it draws itself up when it gathers, and grows small in the light.
static func size_of(h: Hush) -> float:
	match h.phase:
		"gather":
			return lerpf(1.0, 1.4, smoothstep(0.0, Hush.GATHER * 0.8, h.since))
		"dawn":
			return lerpf(1.0, 0.36, smoothstep(0.0, 6.0, h.since))
		"rest":
			return 0.36
	return 1.0


func _move_hush(delta: float) -> void:
	var h := sync.hush
	_hush.visible = not h.phase in ["black", "friend", "answers"]
	_hush.position = _hush.position.lerp(h.pos, 1.0 - exp(-delta * 7.0)) if _hush.position.distance_to(h.pos) < 6.0 else h.pos
	var size := size_of(h)
	var want := Vector2.ZERO
	if h.leaning:
		var to := Hush.LAMPS[h.target] - h.pos
		want = Vector2(to.x, to.z).normalized() * 1.25
	elif h.phase == "gather":
		want = Vector2.ZERO
	elif h.phase == "rest":
		want = Vector2(0.0, 1.6)  # (lying down, as far as it can)
	else:
		var to := (Hush.beside(h.target) if h.target >= 0 else h.pos) - _hush.position
		want = Vector2(to.x, to.z).limit_length(0.2) - Vector2(_hush.position.x, _hush.position.z).normalized() * 0.4
	_bow = _bow.lerp(want, 1.0 - exp(-delta * 1.6))
	var time := Time.get_ticks_msec() * 0.001
	_hush.scale = Vector3(size, size * (0.55 if h.phase == "rest" else 1.0) * (1.0 + 0.015 * sin(time * 0.9)), size)
	for mat in _skins:
		mat.set_shader_parameter("lean", _bow)
		mat.set_shader_parameter("fade", 0.75 if h.phase in ["dawn", "rest"] else 1.0)
	for k in _wisps.size():
		var a := TAU * k / WISPS + time * 0.12
		_wisps[k].position = Vector3(cos(a), 0.0, sin(a)) * (1.7 + 0.4 * sin(time * 0.5 + k)) + Vector3(0, 0.45, 0)


# --- Each frame -----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _hall == null or not sync.here() or sync.hush == null:
		return
	var h := sync.hush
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
	_move_hush(delta)
	_walk_friends()
	_darken(delta)
	_tell(delta)


## A part of the scene begins.
func _begin(phase: String) -> void:
	_phase = phase
	match phase:
		"four":
			say("heart.say.four", {}, 9.0)
		"gather":
			say("heart.say.gather", {}, 4.0)
			_sound(BreezeView.gust(), Vector3(0, 3, 0), 4.0, 0.45)
		"black":
			_mute(true)
			_words.text = ""
			_words_left = 0.0
		"friend":
			_mute(false)
			var f := _my_friend()
			_sound(small_sound(), Vector3.INF, -4.0, 1.0)
			if not f.is_empty():
				say("heart.say.friend", {"name": f[2] if f[2] != "" else Strings.t(species[f[0]].name_key)}, 4.6)
			else:
				say("heart.say.hand" if sync.inside.size() > 1 else "heart.say.alone", {}, 4.6)
		"answers":
			_mute(false)
			_heard = 0
		"hands":
			say("heart.say.hands" if sync.inside.size() > 1 else "heart.say.hand_alone", {}, 12.0)
		"dawn":
			_tune.stream = load("res://data/music/valley_tune_4.res")
			_tune.volume_db = linear_to_db(maxf((music.volume if music != null else 0.5) * 0.9, 0.0001))
			_tune.play()
			say("heart.say.dawn", {}, 6.0)
		"rest":
			say("heart.say.rest", {}, 10.0)


## Shows a line for `seconds` (also for those who play without sound).
func say(key: String, args: Dictionary, seconds: float) -> void:
	_words.text = Strings.t(key, args)
	_words_left = seconds


func _tell(delta: float) -> void:
	var h := sync.hush
	_words_left -= delta
	_words.modulate.a = clampf(_words_left * 2.0, 0.0, 1.0)
	if h.phase == "answers":
		while _heard < mini(h.answered(), sync.names.size()):
			say("heart.say.answer", {"name": str(sync.names[_heard]).left(1).to_upper() + str(sync.names[_heard]).substr(1)}, h.answer_gap() + 1.2)
			if _notes.has(_heard % MusicMaker.VALLEY.size()):
				_sound(_notes[_heard % MusicMaker.VALLEY.size()], Vector3.INF, lerpf(-12.0, 0.0, float(_heard) / maxf(sync.names.size() - 1, 1.0)), 1.0)
			_heard += 1
	if h.night_light and not _said.has("night"):
		_said["night"] = true
		say("heart.say.night", {}, 12.0)
	if h.phase != "four":
		return
	for i in 4:
		var out := h.flames[i] <= 0.0
		if out and not _out[i] and h.since > 1.0 and _said.has("lit%d" % i):
			_sound(BreezeView.gust(), Hush.LAMPS[i] + Vector3(0, 1.5, 0), -8.0, 0.8)
			_once("heart.say.out")
		if not out:
			_said["lit%d" % i] = true
		_out[i] = out
	if h.leaning:
		_once("heart.say.leans")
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
	var h := sync.hush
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
	_flicker(_night, 1.0 if h.night_light else 0.0, 1.2, time + 9.0, delta)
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
		_flicker(_held[peer], float(sync.hush.lights.get(peer, 1.0)), 1.0, Time.get_ticks_msec() * 0.001 + peer % 7, delta)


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
	var h := sync.hush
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
			to = (sync.hall as Vector3) + Hush.LAMPS[h.friend_at] * 1.16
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
	var h := sync.hush
	var most := SOFT if soft_dark.is_valid() and soft_dark.call() else 1.0
	var to := 0.0
	var quick := 1.2
	match h.phase:
		"gather":
			to = most if h.since > Hush.GATHER - 0.9 else 0.25 * h.since / Hush.GATHER
			quick = 2.6
		"black":
			to = most
			quick = 8.0
		"friend":
			to = most * 0.9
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
