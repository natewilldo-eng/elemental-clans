class_name BreezeView
extends Node3D
## S12-1: the breeze that knows the way (Breeze), as the player here sees and hears it: leaves that swirl past and drift over the
## land towards the next dark lamp, a few pale threads of wind, and a soft gust that goes with them. Close to the lamp they circle it
## and settle. A few pale gold ones at first, all that has any colour there, and more of them, greener and brighter, with every lamp that burns.

const SPEED := 6.5
## The leaves come from this far behind the player, spread over this many blocks of the way.
const BEHIND := 6.0
const SPREAD := 13.0
## Seconds the leaves circle at the end, if that is the lamp, and take to fade.
const CIRCLE := 4.5
const FADE := 1.6
const MOST := 38
## S12-6: outside the valley it comes this many times as seldom to those who take no notice; how near a place they have heard of has to be, and
## a trail's next post, and how long it waits for each.
const LEFT_ALONE := 32.0
const RUMOR_NEAR := 200.0
const RUMOR_WAIT := 60.0
const TRAIL_NEAR := 260.0
const TRAIL_WAIT := 240.0
const THREADS := 3
const THREAD_LONG := 9.0
const THREAD_PARTS := 14
const LOUD_DB := -9.0
const PALE := Color(0.9, 0.74, 0.42)
static var COLORS := PackedColorArray([Color(0.62, 0.8, 0.32), Color(0.95, 0.76, 0.28), Color(0.93, 0.55, 0.25), Color(0.5, 0.72, 0.4)])

var story: StorySync
var block_at: Callable
## Callable() -> Vector3: the feet of the player here; and Callable() -> bool: their hands are free.
var me: Callable
var idle: Callable
## Callable() -> bool: the player here is underground. Optional.
var under: Callable
## Callable() -> float: how light it is (0..1). Optional.
var light: Callable
## Callable(at: Vector3) -> Dictionary: outside the valley, {at: Vector3, wait: float (seconds)} of what it could lead to, or {}. Optional.
var elsewhere: Callable
## The player's own setting.
var on := true

var breeze := Breeze.new()
## The one that blows now: its way so far, where it leads, and how far the first leaf has come (blocks).
var way := PackedVector3Array()
var blowing := false
var arrives := false
var far := 0.0

var _goal := Vector3.ZERO
var _whole := false
var _ended := 0.0
var _count := 0
var _color := 0.0
var _mm := MultiMesh.new()
var _threads := ImmediateMesh.new()
var _thread_mat: StandardMaterial3D
var _gust := AudioStreamPlayer3D.new()
var _teach := false
var _other: Dictionary = {}
var _look_again := 0

static var _sound: AudioStreamWAV


func setup(p_story: StorySync, p_block_at: Callable) -> void:
	story = p_story
	block_at = p_block_at
	on = GameSettings.get_bool(GameSettings.GUIDING_BREEZE)
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = _leaf()
	_mm.instance_count = MOST
	_mm.visible_instance_count = 0
	var leaves := MultiMeshInstance3D.new()
	leaves.multimesh = _mm
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leaves.custom_aabb = AABB(Vector3.ONE * -1.0e5, Vector3.ONE * 2.0e5)
	add_child(leaves)
	_thread_mat = _material()
	var threads := MeshInstance3D.new()
	threads.mesh = _threads
	threads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	threads.custom_aabb = leaves.custom_aabb
	add_child(threads)
	_gust.stream = gust()
	_gust.volume_db = LOUD_DB
	_gust.unit_size = 14.0
	add_child(_gust)


## Seen through the mist (no fog on it), and a little brighter than what is round it.
static func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	return mat


## One leaf, folded a little along its middle.
static func _leaf() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0, 0, 0.17)
	var stalk := Vector3(0, 0, -0.17)
	for side: float in [-1.0, 1.0]:
		var a := Vector3(0.085 * side, 0.03, 0.05)
		var b := Vector3(0.075 * side, 0.03, -0.07)
		for v: Vector3 in [stalk, b, a, stalk, a, tip]:
			st.set_color(Color.WHITE if side > 0.0 else Color(0.82, 0.82, 0.82))
			st.add_vertex(v)
	var mesh := st.commit()
	mesh.surface_set_material(0, _material())
	return mesh


## Where the breeze would lead the player here now, or null.
func goal() -> Variant:
	if not on or story == null or not me.is_valid() or (under.is_valid() and under.call()):
		return null
	var at: Vector3 = me.call()
	var there: Variant = story.goal() if not story.valley.is_empty() and SilentValley.inside(Vector2(at.x, at.z), story.valley.center) >= 0.2 else null
	breeze.calls = there != null
	breeze.wait = Breeze.STRAY_AFTER
	breeze.longest = Breeze.STRAY_MOST
	if there != null or not elsewhere.is_valid():
		return there
	if Time.get_ticks_msec() >= _look_again:  # (once a second)
		_look_again = Time.get_ticks_msec() + 1000
		_other = elsewhere.call(at)
	if _other.is_empty():
		return null
	breeze.wait = _other.wait
	breeze.longest = _other.wait * LEFT_ALONE
	return _other.at


## S12-6: what it could lead a player at `at` to: the nearest of the places they have heard of (`rumors`: id -> Vector2), if near, else the
## nearest of `posts` (Vector3: where the trails go on). `ground`: Callable(x, z) -> how high it is there.
static func pick(at: Vector3, rumors: Dictionary, posts: Array, ground: Callable) -> Dictionary:
	var here := Vector2(at.x, at.z)
	var best := {}
	var near := RUMOR_NEAR
	for id: String in rumors:
		var to: Vector2 = rumors[id]
		if here.distance_to(to) < near:
			near = here.distance_to(to)
			best = {"at": to, "wait": RUMOR_WAIT}
	if not best.is_empty():
		best.at = Vector3(best.at.x, float(ground.call(floori(best.at.x), floori(best.at.y))) + 1.5, best.at.y)
		return best
	near = TRAIL_NEAR
	for post: Vector3 in posts:
		if here.distance_to(Vector2(post.x, post.z)) < near:
			near = here.distance_to(Vector2(post.x, post.z))
			best = {"at": post, "wait": TRAIL_WAIT}
	return best


func _process(delta: float) -> void:
	if me.is_valid() and not blowing:
		var to: Variant = goal()
		var why := breeze.tick(delta, me.call(), to, idle.call() if idle.is_valid() else true)
		if why != "":
			blow(me.call(), to)
			_teach = why == Breeze.STRAY and breeze.calls and not GameSettings.get_bool(GameSettings.BREEZE_TOLD)
	if blowing:
		_go(delta)


## Sends it off from `from` (a player's feet) towards `to`.
func blow(from: Vector3, to: Vector3) -> void:
	_goal = to
	way = PackedVector3Array([from])
	_whole = false
	arrives = false
	far = 0.0
	_ended = 0.0
	blowing = true
	var s := Breeze.strength(story.lit.size(), StorySync.LAMPS.size() + story.standing_sites().size())
	if not breeze.calls:
		s = Vector2(26.0, 1.0)  # (nothing is grey out there)
	_count = int(s.x)
	_color = s.y
	_find_way()
	_gust.position = Breeze.along(way, 0.0)
	if is_inside_tree():
		_gust.play()


## One more piece of the way each frame, always well ahead of the leaves.
func _find_way() -> void:
	if _whole:
		return
	var last := way[way.size() - 1]
	if Vector2(last.x - _goal.x, last.z - _goal.z).length() < 0.1:
		arrives = true
		_whole = true
	elif (way.size() - 1) * Breeze.STEP >= Breeze.LEADS:
		_whole = true
	else:
		way.append(Breeze.next_point(last, _goal, block_at))


func _go(delta: float) -> void:
	_find_way()
	far += SPEED * delta
	var length := (way.size() - 1) * Breeze.STEP
	if _whole and far > length + SPREAD:
		_ended += delta
	var over := _ended > (CIRCLE if arrives else 0.0) + FADE
	_gust.position = Breeze.along(way, far - SPREAD * 0.5)
	_place(length)
	_draw_threads(length)
	if over:
		blowing = false
		_mm.visible_instance_count = 0
		_threads.clear_surfaces()
		if _teach:
			_teach = false
			GameSettings.set_value(GameSettings.BREEZE_TOLD, true)
			story.whispered.emit(Strings.t("breeze.told"))


func _bright() -> float:
	return lerpf(0.45, 1.0, clampf(light.call() if light.is_valid() else 1.0, 0.0, 1.0))


func _place(length: float) -> void:
	var t := far / SPEED
	var bright := _bright()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for i in _count:
		var r := fposmod(i * 0.618034, 1.0)
		var r2 := fposmod(i * 0.754878, 1.0)
		var s := far - BEHIND - r * (SPREAD - BEHIND)
		var r3 := fposmod(sin(i * 91.7 + 3.1) * 437.5, 1.0)  # (of its own: neighbours on the way must not turn alike)
		var turn := t * (1.8 + r2 * 1.8) + r3 * TAU
		var p := Breeze.along(way, clampf(s, -BEHIND, length))
		var seen := smoothstep(-BEHIND, -BEHIND + 2.5, s)
		var past := s - length
		if past > 0.0 and arrives and _whole:
			# round the lamp, wider at first, and down
			var round_it := past / SPEED
			var wide := lerpf(2.6, 1.2, clampf(round_it / CIRCLE, 0.0, 1.0)) * (0.7 + 0.5 * r2)
			var to := Vector3(cos(turn * 0.9) * wide, 0.4 - 0.6 * clampf(round_it / CIRCLE, 0.0, 1.0) + sin(turn) * 0.2 + r * 0.6, sin(turn * 0.9) * wide)
			p += to * smoothstep(0.0, 0.8, round_it)
			p += _sway(turn, r, r2) * (1.0 - smoothstep(0.0, 0.8, round_it))
			seen *= 1.0 - smoothstep(CIRCLE, CIRCLE + FADE, _ended)
		else:
			p += _sway(turn, r, r2)
			if _whole and not arrives:
				seen *= 1.0 - smoothstep(length - 7.0, length, s)
		var tumble := Basis.from_euler(Vector3(turn * 1.3, turn * 0.8 + r3 * 23.0, sin(turn) * 0.9 + r2 * 4.0))
		_mm.set_instance_transform(i, Transform3D(tumble.scaled(Vector3.ONE * (0.9 + 0.8 * r2)), p))
		var c := PALE.lerp(COLORS[i % COLORS.size()], clampf(_color * 1.2, 0.0, 1.0)) * bright
		if cam != null:
			seen *= smoothstep(0.8, 2.6, cam.global_position.distance_to(p))
		c.a = seen
		_mm.set_instance_color(i, c)
	_mm.visible_instance_count = _count


static func _sway(turn: float, r: float, r2: float) -> Vector3:
	return Vector3(cos(turn) * (0.5 + 1.1 * r2), sin(turn * 0.8 + r) * 0.5 + r * 0.9 - 0.2, sin(turn) * (0.5 + 1.1 * r2))


func _draw_threads(length: float) -> void:
	_threads.clear_surfaces()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var bright := _bright()
	for k in THREADS:
		var head := far - k * 4.5
		var tail := head - THREAD_LONG
		if head < -BEHIND + 1.0 or tail > length:
			continue
		_threads.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _thread_mat)
		for j in THREAD_PARTS + 1:
			var u := float(j) / THREAD_PARTS
			var s := lerpf(tail, head, u)
			var p := _thread_at(s, k, length)
			var ahead := _thread_at(s + 0.3, k, length) - p
			var near := cam.global_position.distance_to(p)
			var wide := ahead.cross(cam.global_position - p).normalized() * clampf(near * 0.0035, 0.008, 0.045) * sin(PI * u)
			var c := Color(0.92, 0.95, 0.96) * bright
			c.a = 0.45 * smoothstep(1.5, 5.0, near) * sin(PI * u) * smoothstep(-BEHIND, -BEHIND + 2.0, s) * (1.0 - smoothstep(length - 6.0, length, s))
			_threads.surface_set_color(c)
			_threads.surface_add_vertex(p + wide)
			_threads.surface_set_color(c)
			_threads.surface_add_vertex(p - wide)
		_threads.surface_end()


func _thread_at(s: float, k: int, length: float) -> Vector3:
	return Breeze.along(way, minf(s, length)) + Vector3(sin(s * 0.45 + k * 2.1) * (0.6 + 0.35 * k), sin(s * 0.6 + k * 1.3) * 0.35 + 0.3 * k, cos(s * 0.4 + k * 1.7) * (0.6 + 0.35 * k))


## A soft gust: air that swells and sinks away, with a few dry leaves in it.
static func gust() -> AudioStreamWAV:
	if _sound != null:
		return _sound
	var rng := RandomNumberGenerator.new()
	rng.seed = 1212
	var n := int(5.5 * PlaceSounds.MIX_RATE)
	var raw := PackedFloat32Array()
	raw.resize(n)
	var low := 0.0
	var lower := 0.0
	var tick := 0.0
	for i in n:
		var u := float(i) / n
		var swell := pow(sin(PI * pow(u, 0.7)), 2.0)
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.05 + 0.09 * swell)
		lower = lerpf(lower, low, 0.4)
		if rng.randf() < 0.0012 * swell:
			tick = rng.randf_range(0.3, 1.0)
		tick *= 0.994
		raw[i] = lower * swell * 1.5 + (noise - low) * tick * swell * 0.05
	_sound = PlaceSounds._loop(raw, n, 0)
	_sound.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return _sound
