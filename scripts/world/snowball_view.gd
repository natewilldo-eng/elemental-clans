class_name SnowballView
extends Node3D
## S18-2: snowballs in the air as each peer sees them, how they burst, and the snow in the face of whoever is hit. Only looks.

const WHITE := Color(0.95, 0.97, 1.0)
const IN_THE_FACE := 1.8

var sync: SnowSync
## Callable(peer) -> String: a player's name.
var name_of: Callable
var _flying: Dictionary = {}  # id -> {node, from, speed, age}
var _face: Control
var _face_left := 0.0
var _blobs: Array[Vector3] = []  # where on the screen (0..1), and how big
static var _ball: Mesh


func setup(p_sync: SnowSync) -> void:
	sync = p_sync
	sync.thrown.connect(_on_thrown)
	sync.burst.connect(_on_burst)
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	_face = Control.new()
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.visible = false
	_face.draw.connect(_draw_face)
	layer.add_child(_face)


func _on_thrown(id: int, _by: int, from: Vector3, speed: Vector3) -> void:
	if _ball == null:
		_ball = SoftShape.mesh([SoftShape.shape(Vector3.ONE * 0.2, Vector3.ZERO, WHITE)])
	var m := MeshInstance3D.new()
	m.mesh = _ball
	m.material_override = PetAnimator._material()
	add_child(m)
	m.global_position = from
	_flying[id] = {"node": m, "from": from, "speed": speed, "age": 0.0}


func _on_burst(id: int, at: Vector3, who: int, by: int) -> void:
	if _flying.has(id):
		(_flying[id].node as Node).queue_free()
		_flying.erase(id)
	BlockEffects.burst(self, at, WHITE, 14, 2.4, 0.03, 0.07)
	BlockEffects.sound(self, at, BlockSfx.pick("break", TerrainGenerator.SNOW), -4.0)
	if who == sync.local_peer and who != 0:
		_face_left = IN_THE_FACE
		_blobs.clear()
		for i in 9:
			_blobs.append(Vector3(randf_range(0.08, 0.92), randf_range(0.05, 0.8), randf_range(0.03, 0.09)))
		_face.visible = true
		if by != 0 and name_of.is_valid():
			sync.told.emit(Strings.t("snow.hit_by", {"name": name_of.call(by)}))
	elif by == sync.local_peer and who != 0 and name_of.is_valid():
		sync.told.emit(Strings.t("snow.you_hit", {"name": name_of.call(who)}))


func _process(delta: float) -> void:
	for id: int in _flying.keys():
		var f: Dictionary = _flying[id]
		f.age = float(f.age) + delta
		(f.node as Node3D).global_position = Snowballs.at_time(f.from, f.speed, f.age)
		if f.age > Snowballs.LIFE + 1.0:  # (the host has gone quiet)
			(f.node as Node).queue_free()
			_flying.erase(id)
	if _face_left > 0.0:
		_face_left -= delta
		_face.visible = _face_left > 0.0
		_face.queue_redraw()


## Splashes of snow that slide down and melt.
func _draw_face() -> void:
	var gone := 1.0 - _face_left / IN_THE_FACE
	var size := _face.size
	for b in _blobs:
		var at := Vector2(b.x * size.x, (b.y + gone * gone * 0.12) * size.y)
		var r := b.z * size.y * (1.0 - gone * 0.4)
		var c := Color(WHITE, 0.75 * (1.0 - gone))
		for part: Array in [[1.0, 0.45], [0.72, 1.0]]:  # a thin edge, and thick in the middle
			var points := PackedVector2Array()
			for k in 36:
				var a := TAU * k / 36.0
				var far := 1.0 + 0.16 * sin(a * 3.0 + b.x * 40.0) + 0.13 * sin(a * 7.0 + b.y * 50.0) + 0.09 * sin(a * 11.0 + b.x * 90.0)
				points.append(at + Vector2(cos(a), sin(a) * (1.0 + gone * 0.5)) * r * far * float(part[0]))
			_face.draw_colored_polygon(points, Color(c, c.a * float(part[1])))
