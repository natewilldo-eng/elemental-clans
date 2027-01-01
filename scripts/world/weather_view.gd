class_name WeatherView
extends Node3D
## S5-10: the weather around the camera (Weather says when and where): rain that stops at roofs, leaves
## and water, with little splashes and its sound; snow instead on the highest ground; pale fog banks
## drifting over the low ground. It sets DayNight.rain_amount and fog_amount for the sky and fog.
## Only looks and sound, worked out on each peer.

## Rain falls in a square of this many columns around the camera, each one block wide.
const SIDE := 28
const MOST_DROPS := 3
## How far above and below the camera a drop is shown.
const ABOVE := 13.0
const BELOW := 14.0
## Columns looked at again in one frame: new ones first, then the rest in turn (a new roof, say).
const NEW_COLUMNS := 16
const OLD_COLUMNS := 3
## No longer than this for the new ones in a frame (microseconds).
const NEW_USEC := 1500
## Seconds for the weather to change fully when it jumps (sleeping, /time, /weather).
const FOLLOW := 5.0
## Fog banks: spacing of the puffs, how far they are drawn, most at once.
const STEP := 7.0
const RADIUS := 60.0
const MOST_PUFFS := 220
## Puffs whose ground is measured in one frame.
const PUFF_LOOKS := 3
const PUFF := Vector2(15.0, 5.0)
const MIX_RATE := 22050
const LOOP_SECONDS := 5.0
const VOLUME := 0.4

var world_seed := 0
var day_night: DayNight
## Callable() -> Camera3D or null.
var camera: Callable
## Callable(cell: Vector3i) -> int: the block there now.
var block_at: Callable
## Callable() -> Array of RIDs rain falls through (players).
var ignore: Callable
var _skip: Array[RID] = []
var _skip_of := -1
## Drops in each column, 1 to MOST_DROPS (GraphicsQuality).
var drops := 2
## S6-10: every shower is snow, everywhere.
var snows := false:
	set(on):
		if on != snows:
			snows = on
			_columns.fill(Vector2i(1 << 28, 0))  # (every column anew: rain or snow)
			_done_at = Vector3i(1 << 28, 0, 0)
var falling := 0.0
var rain := 0.0
var fog := 0.0

var _rain_mm: MultiMesh
var _splash_mm: MultiMesh
var _puffs: MultiMesh
var _puff_node: MultiMeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _nodes: Array[MultiMeshInstance3D] = []
var _columns: Array[Vector2i] = []  # which world column each slot holds now
var _floors := PackedFloat32Array()  # where rain lands in it (NAN: not looked at yet)
var _checked_from := PackedFloat32Array()  # the camera height it was worked out for
var _tops := PackedFloat32Array()  # where its drops start (below where they land: none are shown)
var _heights := PackedFloat32Array()  # the generator's ground in it (NAN: not asked for; slow to work out)
var _next := 0
var _done_at := Vector3i(1 << 28, 0, 0)  # the corner and height for which every column is worked out
var _grounds: Dictionary = {}  # puff cell -> the height of the ground under it
var _waiting: Array[Vector2i] = []  # puff cells to measure (again: they drift)
var _moved := Vector2.ZERO
var _puffs_round := 0
var _since := 1.0
var _bank := 0.0
var _sound: AudioStreamPlayer
## S10-1: 0..1: how much of it is heard (the silent valley).
var quiet := 1.0
var _loud := 0.0

static var _stream: AudioStreamWAV


func setup(p_seed: int, p_day_night: DayNight) -> void:
	world_seed = p_seed
	day_night = p_day_night
	var streak := QuadMesh.new()
	streak.size = Vector2(0.018, 0.62)
	_rain_mm = _add_drops("Rain", streak, SIDE * SIDE * MOST_DROPS, false)
	var ring := PlaneMesh.new()
	ring.size = Vector2.ONE
	_splash_mm = _add_drops("Splashes", ring, SIDE * SIDE, true)
	_columns.resize(SIDE * SIDE)
	_columns.fill(Vector2i(1 << 28, 0))
	_floors.resize(SIDE * SIDE)
	_floors.fill(NAN)
	_checked_from.resize(SIDE * SIDE)
	_tops.resize(SIDE * SIDE)
	_heights.resize(SIDE * SIDE)
	_puffs = MultiMesh.new()
	_puffs.transform_format = MultiMesh.TRANSFORM_3D
	_puffs.use_colors = true
	var quad := QuadMesh.new()
	quad.size = PUFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = MistBanks._soft()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 2.5
	mat.disable_receive_shadows = true
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 2.0
	mat.distance_fade_max_distance = 12.0
	quad.material = mat
	_puffs.mesh = quad
	_puffs.instance_count = MOST_PUFFS
	_puffs.visible_instance_count = 0
	_puff_node = MultiMeshInstance3D.new()
	_puff_node.name = "FogBanks"
	_puff_node.multimesh = _puffs
	_puff_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_puff_node)
	_sound = AudioStreamPlayer.new()
	_sound.name = "RainSound"
	_sound.stream = make_stream()
	add_child(_sound)


func _add_drops(called: String, mesh: Mesh, count: int, splash: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_custom_data(i, Color(0, 1, 0, 0))  # (lands above where it starts: not shown)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/world/rain.gdshader")
	mat.set_shader_parameter("splash", splash)
	var node := MultiMeshInstance3D.new()
	node.name = called
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	mat.render_priority = 1  # over the water
	add_child(node)
	_mats.append(mat)
	_nodes.append(node)
	return mm


func _process(delta: float) -> void:
	var cam: Camera3D = camera.call() if camera.is_valid() else null
	if cam == null or day_night == null:
		return
	var at := cam.global_position
	rain = move_toward(rain, day_night.weather_amount(Weather.RAIN), delta / FOLLOW)
	fog = move_toward(fog, day_night.weather_amount(Weather.FOG), delta / FOLLOW)
	day_night.rain_amount = rain
	falling = move_toward(falling, rain, delta / FOLLOW)
	_place_fog(at, delta)
	for i in _nodes.size():
		_nodes[i].visible = falling > 0.0
	if falling > 0.0:
		var light := clampf(DayClock.daylight(day_night.clock.sample(day_night.clock.hour).ambient), 0.18, 1.0)
		for m in _mats:
			m.set_shader_parameter("amount", falling)
			m.set_shader_parameter("light", light)
		_rain_mm.visible_instance_count = SIDE * SIDE * clampi(drops, 1, MOST_DROPS)
		for mm: MultiMesh in [_rain_mm, _splash_mm]:
			mm.custom_aabb = AABB(at - Vector3(SIDE, 40, SIDE), Vector3(SIDE * 2, 80, SIDE * 2))
		look_up(at, NEW_COLUMNS, OLD_COLUMNS, NEW_USEC)
	_play(at, delta)


## The slot that holds world column `c` (they wrap round, so moving a block only changes one row).
static func slot_of(c: Vector2i) -> int:
	return posmod(c.y, SIDE) * SIDE + posmod(c.x, SIDE)


## Works out where the rain lands in up to `fresh` columns that just came into reach (first
## come, first served; for about `usec` microseconds, 0: as long as it takes) and looks again at `again` of the others.
func look_up(at: Vector3, fresh: int, again: int, usec := 0) -> void:
	var start := Time.get_ticks_usec()
	var corner := Vector2i(floori(at.x) - SIDE / 2, floori(at.z) - SIDE / 2)
	var here := Vector3i(corner.x, floori(at.y / 3.0), corner.y)
	var done := 0
	for dz in (SIDE if here != _done_at else 0):
		for dx in SIDE:
			var c := corner + Vector2i(dx, dz)
			var s := slot_of(c)
			if _columns[s] == c and absf(_checked_from[s] - at.y) < 6.0:
				continue
			if done >= fresh:
				if _columns[s] != c and absi(_columns[s].x - c.x) < SIDE * 3 and absi(_columns[s].y - c.y) < SIDE * 3:
					_hide(s)  # (drops further off than that are not seen from here)
				continue
			_put(s, c, at)
			done += 1
			if usec > 0 and Time.get_ticks_usec() - start >= usec:
				done = fresh
	if done < fresh:
		_done_at = here
	for i in again:
		_next = (_next + 1) % (SIDE * SIDE)
		_put(_next, _columns[_next], at)


func _hide(s: int) -> void:
	if is_nan(_floors[s]):
		return
	_floors[s] = NAN
	for d in MOST_DROPS:
		_rain_mm.set_instance_custom_data(d * SIDE * SIDE + s, Color(0, 1, 0, 0))
	_splash_mm.set_instance_custom_data(s, Color(0, 1, 0, 0))


func _put(s: int, c: Vector2i, at: Vector3) -> void:
	if absi(c.x) > 1 << 24:
		return
	var same := _columns[s] == c and not is_nan(_floors[s])
	if _columns[s] != c:
		_heights[s] = NAN
	_columns[s] = c
	_checked_from[s] = at.y
	var lands := lands_at(c, at.y, _heights[s], s)
	var from := maxf(at.y, minf(lands, at.y + ABOVE - 2.0)) + ABOVE
	var ground := maxf(lands, at.y - BELOW)
	if lands > at.y + ABOVE:
		from = ground - 1.0  # it all lands far overhead (a cave, a high cliff)
	if Sandhallow.near(world_seed, Vector3(c.x, 0, c.y)):
		from = ground - 1.0  # (S27-1: it never rains there)
	if same and _floors[s] == lands and _tops[s] == from:
		return
	_floors[s] = lands
	_tops[s] = from
	var snow := 1.0 if snows or lands >= Weather.SNOW_HEIGHT or Hoarfell.near(world_seed, Vector3(c.x, 0, c.y)) else 0.0
	for d in MOST_DROPS:
		var i := d * SIDE * SIDE + s
		var r := hash(Vector3i(c.x, c.y, d))
		var off := Vector2(float(r & 1023), float((r >> 10) & 1023)) / 1023.0
		var phase := float((r >> 20) & 1023) / 1023.0
		var where := Transform3D(Basis.IDENTITY, Vector3(c.x + off.x, 0, c.y + off.y))
		var data := Color(phase, ground, from, snow)
		_rain_mm.set_instance_transform(i, where)
		_rain_mm.set_instance_custom_data(i, data)
		if d == 0:
			_splash_mm.set_instance_transform(s, where)
			_splash_mm.set_instance_custom_data(s, data if ground == lands else Color(0, 1, 0, 0))


## The height rain lands at in column `c`: the top of whatever is highest there (roofs, leaves and water
## too), for someone at height `y`. `ground`: the generator's ground there, asked for only if the land is not there
## yet (NAN: unknown; kept for slot `slot` then).
func lands_at(c: Vector2i, y: float, ground := NAN, slot := -1) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(c.x + 0.5, y + 60.0, c.y + 0.5), Vector3(c.x + 0.5, y - 60.0, c.y + 0.5), 1)
	if ignore.is_valid():
		if _skip_of != Engine.get_process_frames():  # (once a frame, not for every column)
			_skip_of = Engine.get_process_frames()
			_skip.assign(ignore.call())
		query.exclude = _skip
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.has("position") and is_nan(ground):
		ground = TerrainGenerator.height_at(world_seed, c.x, c.y)
		if slot >= 0:
			_heights[slot] = ground
	var lands: float = (hit.position as Vector3).y if hit.has("position") else ground + 1.0
	# Water is not solid: up to its surface.
	if block_at.is_valid():
		var cell := Vector3i(c.x, floori(lands + 0.05), c.y)
		for i in 24:
			if not BlockLibrary.is_water(int(block_at.call(cell))):
				break
			cell.y += 1
			lands = cell.y - 0.1
	return lands


## True if there is something between the camera and the rain.
func sheltered(at: Vector3) -> bool:
	var c := Vector2i(floori(at.x), floori(at.z))
	var s := slot_of(c)
	return _columns[s] == c and _floors[s] > at.y


func _place_fog(at: Vector3, delta: float) -> void:
	var clock := day_night.clock
	var moved := Weather.drift(clock.hour, clock.day_length_seconds)
	var target := 0.0
	if fog > 0.0:
		target = fog * Weather.bank_at(world_seed, at.x, at.z, moved) * Weather.low(at.y)
	_bank = move_toward(_bank, target, delta * 0.5)
	day_night.fog_amount = _bank
	_puff_node.position = Vector3(moved.x, 0, moved.y)  # they drift with the wind between looks
	_moved = moved
	for i in mini(PUFF_LOOKS, _waiting.size()):
		_measure(_waiting.pop_back())
	_since += delta
	if _since < 0.5:
		return
	_since = 0.0
	place_puffs(at, moved)


static func _puff_at(cell: Vector2i) -> Vector2:
	var j := hash(cell)
	return (Vector2(cell) + Vector2(float(j & 255), float((j >> 8) & 255)) / 255.0) * STEP


func _measure(cell: Vector2i) -> void:
	var p := _puff_at(cell) + _moved
	_grounds[cell] = float(maxi(TerrainGenerator.height_at(world_seed, floori(p.x), floori(p.y)), TerrainGenerator.SEA_LEVEL))


## Lays the puffs of the banks around `at` (those whose ground is known; the others are asked for).
## Returns how many.
func place_puffs(at: Vector3, moved: Vector2) -> int:
	var n := 0
	_waiting.clear()
	if fog <= 0.0:
		_grounds.clear()
	else:
		var asked: Array[Vector2i] = []
		var light := clampf(DayClock.daylight(day_night.clock.sample(day_night.clock.hour).ambient) * 1.05, 0.14, 1.0)
		var cells := int(RADIUS / STEP)
		var mid := Vector2i(floori((at.x - moved.x) / STEP), floori((at.z - moved.y) / STEP))
		for iz in range(-cells, cells + 1):
			for ix in range(-cells, cells + 1):
				if n >= MOST_PUFFS:
					break
				var cell := mid + Vector2i(ix, iz)
				var p := _puff_at(cell)  # (where it would be with no wind)
				var x := p.x
				var z := p.y
				var off := Vector2(x + moved.x - at.x, z + moved.y - at.z).length()
				if off > RADIUS:
					continue
				var thick := Weather.bank_at(world_seed, x + moved.x, z + moved.y, moved) * fog
				if thick < 0.1:
					continue
				if not _grounds.has(cell):
					asked.append(cell)
					continue
				if (_puffs_round + cell.x + cell.y) % 12 == 0:
					_waiting.append(cell)  # it has drifted a few blocks since
				var ground: float = _grounds[cell]
				var a := thick * Weather.low(ground) * 0.3 * (1.0 - smoothstep(RADIUS * 0.6, RADIUS, off))
				if a < 0.01:
					continue
				_puffs.set_instance_transform(n, Transform3D(Basis.IDENTITY, Vector3(x, ground + 1.0 + PUFF.y * 0.3, z)))
				_puffs.set_instance_color(n, Color(0.9 * light, 0.92 * light, 0.95 * light, a))
				n += 1
		_waiting.append_array(asked)  # (taken from the end: new ones first)
	_puffs_round += 1
	_puffs.visible_instance_count = n
	return n


func _play(at: Vector3, delta: float) -> void:
	var target := 0.0
	if rain > 0.0 and at.y < Weather.SNOW_HEIGHT and not snows and not Hoarfell.near(world_seed, at) and not Sandhallow.near(world_seed, at):
		target = rain * (0.35 if sheltered(at) else 1.0)
	_loud = move_toward(_loud, target * quiet, delta * 0.7)
	if _loud <= 0.001:
		if _sound.playing:
			_sound.stop()
		return
	if not _sound.playing:
		_sound.play()
	_sound.volume_db = linear_to_db(_loud * VOLUME)


## Soft rain: a hush of filtered noise with small patters in it, looped without a seam. Made in code.
static func make_stream() -> AudioStreamWAV:
	if _stream != null:
		return _stream
	var rng := RandomNumberGenerator.new()
	rng.seed = 510
	var n := int(LOOP_SECONDS * MIX_RATE)
	var fade := MIX_RATE / 2
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var low_pass := 0.0
	var deep := 0.0
	var tap := 0.0
	var tone := 0.0
	var pitch := 0.3
	for i in n + fade:
		var white := rng.randf_range(-1.0, 1.0)
		low_pass = lerpf(white, low_pass, 0.72)
		deep = lerpf(white, deep, 0.985)
		if rng.randf() < 0.0035:  # a drop on a leaf
			tap = rng.randf_range(0.1, 0.4)
			pitch = rng.randf_range(0.18, 0.5)
		tap *= 0.985
		tone += pitch
		raw[i] = (low_pass - deep) * 0.42 + deep * 1.1 + sin(tone) * tap * 0.35
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := raw[i]
		if i < fade:
			s = lerpf(raw[n + i], raw[i], float(i) / fade)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	_stream = AudioStreamWAV.new()
	_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_stream.mix_rate = MIX_RATE
	_stream.data = data
	_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_stream.loop_end = n
	return _stream
