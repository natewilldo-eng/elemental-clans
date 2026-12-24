class_name VillageChoir
extends Node3D
## S8-5: the villagers' song when the Lantern Walk is done (LanternSync.song knows who sings and since when): on every peer the
## people of that village walk from wherever they are to the light on their square, sing, and go back to their day.

## Where they stand, and what they look at, from the middle of the square (cells; people walk on the ones named in _way()).
static var SPOTS: Array[Vector2] = [Vector2(1.4, 6.8), Vector2(2.9, 7.1), Vector2(0, 6), Vector2(4.3, 7), Vector2(-1, 5)]
const LOOK_AT := Vector2(2.4, 3.2)
## Heard this far (blocks).
const HEARD := 48.0
## Who comes to the village this late (seconds) finds them singing already.
const LATE := 3.0

var sync: LanternSync
var npcs: NpcSync
## Callable() -> float: how loud this player has music (0..1).
var volume: Callable

var _id := ""
var _since := 0
var _origin := Vector3.ZERO
var _singers: Dictionary = {}  # NpcSync key -> the way they came, from the square
var _sound: AudioStreamPlayer3D
var _notes: CPUParticles3D


func setup(p_sync: LanternSync, p_npcs: NpcSync) -> void:
	sync = p_sync
	npcs = p_npcs


## True while the song is to be heard where the camera is.
func heard_here() -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return _id != "" and cam != null and cam.global_position.distance_to(_origin) < HEARD


func _process(_delta: float) -> void:
	if sync == null:
		return
	if _id != "" and (sync.song != _id or absi(sync.song_from - _since) > 2000):
		_end()
	if sync.song == "":
		return
	var all: Dictionary = sync.awake.call() if sync.awake.is_valid() else {}
	if not all.has(sync.song):
		return
	if _id == "":
		_id = sync.song
		_since = sync.song_from
		_origin = Vector3(all[_id].origin) + Vector3(0.5, 1.0, 0.5)
		_make_sound()
	_call(str(all[_id].get("home", "")))
	_keep_singing()


## Calls those who live here and have not been called (people move in one by one as a player comes near).
func _call(home: String) -> void:
	for i in SPOTS.size():
		var key := "%s:person%d" % [home, i]
		if _singers.has(key) or not npcs.residents.has(key):
			continue
		var way := way_to(npcs.residents[key].route, npcs.where(key).pos, _origin, SPOTS[i])
		_singers[key] = way
		npcs.call_to(key, way, _at(LOOK_AT), sync.song_seconds() > LanternWalk.num("gather", 10.0) + LATE)


func _keep_singing() -> void:
	var at := sync.song_seconds() - LanternWalk.num("gather", 10.0)
	var length := LanternWalk.num("song_seconds", 60.0)
	var now := at >= 0.0 and at < length - 5.0
	for key: String in _singers:
		if npcs.residents.has(key):
			(npcs.residents[key].body as NpcBody).singing = now and npcs.has_come(key)
	_notes.emitting = now
	var loud: float = volume.call() if volume.is_valid() else 0.0
	_sound.volume_db = linear_to_db(maxf(loud * 2.2, 0.0001))
	if at >= 0.0 and at < length - 0.5 and not _sound.playing and _sound.stream != null and _sound.is_inside_tree():
		_sound.play(at)


func _end() -> void:
	for key: String in _singers:
		if npcs.residents.has(key):
			(npcs.residents[key].body as NpcBody).singing = false
			npcs.send_back(key, way_home(npcs.residents[key].route, npcs.where(key).pos, npcs._by_day(key).pos, _origin))
	_singers.clear()
	_id = ""
	_sound.queue_free()
	_sound = null


func _at(cell: Vector2) -> Vector3:
	return _origin + Vector3(cell.x, 0, cell.y)


func _make_sound() -> void:
	_sound = AudioStreamPlayer3D.new()
	_sound.unit_size = 9.0
	_sound.max_distance = HEARD
	_sound.attenuation_filter_cutoff_hz = 20500.0
	_sound.stream = load(MusicPlayer.DIR + str(LanternWalk.data().get("song", "")) + ".res") as AudioStream
	add_child(_sound)
	_sound.global_position = _at(Vector2(1.6, 6.4)) + Vector3(0, 1.5, 0)
	_notes = TapeSync.make_notes(Color("#ffdf8a"))
	_notes.amount = 7
	_notes.lifetime = 3.2
	_notes.position = Vector3(0, 0.6, 0)
	_notes.emission_box_extents = Vector3(2.6, 0.1, 0.5)
	_sound.add_child(_notes)


# --- The ways they go (pure) ------------------------------------------------------------------------

## The way from `pos`, somewhere on `route`, to `spot` on the square round `origin`: along the route as far as the square, then
## round the well, the stable and the stall.
static func way_to(route: NpcRoute, pos: Vector3, origin: Vector3, spot: Vector2) -> Array[Vector3]:
	var out := _to_square(route, pos, origin)
	var from: Vector3 = pos if out.is_empty() else out.back()
	for c in _across(Vector2(from.x - origin.x, from.z - origin.z)):
		out.append(origin + Vector3(c.x, 0, c.y))
	out.append(origin + Vector3(spot.x, 0, spot.y))
	return out


## The way back from `pos` on the square to `home`, a place on `route`.
static func way_home(route: NpcRoute, _pos: Vector3, home: Vector3, origin: Vector3) -> Array[Vector3]:
	var out := _to_square(route, home, origin)
	var from: Vector3 = home if out.is_empty() else out.back()
	for c in _across(Vector2(from.x - origin.x, from.z - origin.z)):
		out.append(origin + Vector3(c.x, 0, c.y))
	out.reverse()
	out.append(home)
	return out


static func _on_square(p: Vector3, origin: Vector3) -> bool:
	return maxf(absf(p.x - origin.x), absf(p.z - origin.z)) < Villages.RING + 0.1


## The corners of `route` from `pos` on it to the nearest one on the square. Empty: `pos` is there, or on no leg.
static func _to_square(route: NpcRoute, pos: Vector3, origin: Vector3) -> Array[Vector3]:
	var best: Array[Vector3] = []
	if _on_square(pos, origin):
		return best
	var least := INF
	for leg in route.legs:
		var path: Array[Vector3] = leg.path
		for i in range(1, path.size()):
			if Geometry3D.get_closest_point_to_segment(pos, path[i - 1], path[i]).distance_to(pos) > 0.05:
				continue
			for back: bool in [true, false]:
				var way: Array[Vector3] = []
				var far := 0.0
				var k := i - 1 if back else i
				var at := pos
				while k >= 0 and k < path.size():
					way.append(path[k])
					far += at.distance_to(path[k])
					at = path[k]
					if _on_square(at, origin):
						if far < least:
							least = far
							best = way
						break
					k += -1 if back else 1
	return best


## The cells to go by from cell `c` of the square to those on its south side.
static func _across(c: Vector2) -> Array[Vector2]:
	if c.y > 3.5:
		return []
	if c.x > 3.0:
		if c.x < 7.5:
			return [Vector2(8, 0), Vector2(8, 7.4)]
		return [Vector2(8, 7.4)]
	if c.x < -3.0 and c.y > -3.0:
		return [Vector2(-3, 0), Vector2(-2, 2)]
	return [Vector2(-2, -6 if c.y < -5.0 else -4), Vector2(-2, 3)]
