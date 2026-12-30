class_name WindChimes
extends Node3D
## S23-4: the wind chimes that players hang up (BlockLibrary.WIND_CHIMES), heard by whoever is near: a few soft notes of one scale now and
## then, and more of them when it rains. Every peer does this on its own.

const HEARD := 18.0
const NOTES: Array[float] = [523.25, 587.33, 659.25, 783.99, 880.0, 1046.5]
const AGAIN := Vector2(2.5, 8.0)

var building: BuildingController
## Callable() -> float: 0 calm, 1 in a downpour.
var wind: Callable
var cells: Dictionary = {}

var _left := 2.0
static var _notes: Array[AudioStreamWAV] = []


func setup(p_building: BuildingController, p_wind := Callable()) -> void:
	building = p_building
	wind = p_wind
	for key: Variant in building.edit_log.chunk_keys():
		var edits: Dictionary = building.edit_log.chunk_edits(key)
		for pos: Vector3i in edits:
			if int(edits[pos]) == BlockLibrary.WIND_CHIMES:
				cells[pos] = true
	building.block_changed.connect(func(cell: Vector3i, _old: int, new: int) -> void:
		if new == BlockLibrary.WIND_CHIMES:
			cells[cell] = true
		else:
			cells.erase(cell))


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0 or cells.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var blows: float = clampf(wind.call(), 0.0, 1.0) if wind.is_valid() else 0.0
	_left = randf_range(AGAIN.x, AGAIN.y) * (1.0 - 0.6 * blows)
	var best: Variant = nearest(cam.global_position)
	if best == null:
		return
	for i in randi_range(2, 4):
		var note := randi() % NOTES.size()
		get_tree().create_timer(i * randf_range(0.12, 0.35)).timeout.connect(func() -> void:
			var p := BlockEffects.sound(self, Vector3(best as Vector3i) + Vector3(0.5, 0.5, 0.5), tone(note), -14.0 + 4.0 * blows)
			if p != null:
				p.max_distance = HEARD * 1.5)


## The chimes nearest to `at` that can be heard there, or null.
func nearest(at: Vector3) -> Variant:
	var best: Variant = null
	var least := HEARD
	for c: Vector3i in cells:
		var d := (Vector3(c) + Vector3(0.5, 0.5, 0.5)).distance_to(at)
		if d < least:
			least = d
			best = c
	return best


## A soft bell: its tone, one a little over two octaves up that is soon gone, and a breath of a beat between two close ones.
static func tone(i: int) -> AudioStreamWAV:
	if _notes.is_empty():
		_notes.resize(NOTES.size())
	if _notes[i] == null:
		var rate := 22050
		var n := rate * 2
		var data := PackedByteArray()
		data.resize(n * 2)
		for k in n:
			var t := float(k) / rate
			var v := sin(TAU * NOTES[i] * t) * exp(-t * 2.2) * 0.5 + sin(TAU * NOTES[i] * 1.003 * t) * exp(-t * 2.4) * 0.25 + sin(TAU * NOTES[i] * 2.76 * t) * exp(-t * 7.0) * 0.18
			data.encode_s16(k * 2, int(clampf(v * minf(t * 300.0, 1.0) * minf((2.0 - t) * 10.0, 1.0), -1.0, 1.0) * 22000.0))
		var out := AudioStreamWAV.new()
		out.format = AudioStreamWAV.FORMAT_16_BITS
		out.mix_rate = rate
		out.data = data
		_notes[i] = out
	return _notes[i]
