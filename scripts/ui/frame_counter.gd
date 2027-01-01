class_name FrameCounter
extends CanvasLayer
## S4-0: how fast the game runs. F3 shows or hides a small counter in the top right corner:
## where you are (block coordinates, the way you face, the biome), frames
## per second (now, and the slowest of the last few seconds), the frame time, draw calls, objects
## drawn (mostly terrain chunks; Voxel Tools does not count loaded chunks) and terrain still being built. The /fps debug command returns the same numbers as
## text, with averages over the last SAMPLE_SECONDS (for docs/PERFORMANCE.md). Works on host and guest;
## it only reads numbers and changes nothing in the game.

## How many seconds of frames the averages and "slowest" cover.
const SAMPLE_SECONDS := 5.0
## How often the on-screen text is refreshed.
const REFRESH_SECONDS := 0.25

## Frame lengths in seconds, newest last, covering about SAMPLE_SECONDS.
var frame_times: Array[float] = []
const BIOME_KEYS := {"meadow": "biome.meadow", "grove": "biome.grove", "highlands": "biome.highlands",
	"coast": "biome.coast", "ruinwood": "biome.ruinwood", "lightspire": "biome.lightspire", "hoarfell": "biome.hoarfell", "sandhallow": "biome.sandhallow"}
## Callable() -> Dictionary {pos: Vector3, forward: Vector3, seed: int}, or {} with no player yet.
var where: Callable
var _label: Label
var _refresh_left := 0.0


## Adds one frame of `delta` seconds and drops frames older than SAMPLE_SECONDS.
func add_frame(delta: float) -> void:
	if delta <= 0.0:
		return
	frame_times.append(delta)
	var total := 0.0
	for t in frame_times:
		total += t
	while frame_times.size() > 1 and total - frame_times[0] >= SAMPLE_SECONDS:
		total -= frame_times[0]
		frame_times.remove_at(0)


## Average frames per second over the sample, the slowest frame as frames per second ("low"), and
## the slowest frame in milliseconds. Zeros with no frames.
static func summarize(times: Array[float]) -> Dictionary:
	if times.is_empty():
		return {"avg_fps": 0.0, "low_fps": 0.0, "worst_ms": 0.0}
	var total := 0.0
	var worst := 0.0
	for t in times:
		total += t
		worst = maxf(worst, t)
	return {"avg_fps": times.size() / total, "low_fps": 1.0 / worst, "worst_ms": worst * 1000.0}


## The numbers the game can read right now: fps (Godot's own count), draw calls and objects drawn in
## the last frame, and terrain tasks waiting (Voxel Tools).
static func live_stats() -> Dictionary:
	var engine: Dictionary = VoxelEngine.get_stats()
	var tasks: Dictionary = engine.get("tasks", {})
	var waiting := 0
	for k in ["streaming", "generation", "meshing"]:
		waiting += int(tasks.get(k, 0))
	return {
		"fps": Engine.get_frames_per_second(),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"waiting": waiting,
	}


## One line of text from `live` (live_stats) and `sample` (summarize).
static func line(live: Dictionary, sample: Dictionary) -> String:
	return Strings.t("debug.fps", {
		"fps": int(round(float(live.get("fps", 0.0)))),
		"avg": int(round(float(sample.get("avg_fps", 0.0)))),
		"low": int(round(float(sample.get("low_fps", 0.0)))),
		"worst": snappedf(float(sample.get("worst_ms", 0.0)), 0.1),
		"seconds": int(SAMPLE_SECONDS),
		"draws": int(live.get("draw_calls", 0)),
		"objects": int(live.get("objects", 0)),
		"waiting": int(live.get("waiting", 0)),
	})


## Where the player is, as three lines: the block their feet are in, the way they face, the biome.
static func place_text(at: Dictionary) -> String:
	if at.is_empty():
		return ""
	var b := Vector3i((at.pos as Vector3).floor())
	return Strings.t("debug.where", {"x": b.x, "y": b.y, "z": b.z,
		"direction": Strings.t(CompassMath.direction_key(at.forward)),
		"biome": Strings.t(BIOME_KEYS[TerrainGenerator.biome_at(at.seed, b.x, b.z)])})


## The /fps debug command: the current line.
func report() -> String:
	return line(live_stats(), summarize(frame_times))


## Whether the counter is on screen.
func showing() -> bool:
	return _label != null and _label.visible


## Shows or hides the counter (F3).
func toggle() -> void:
	_label.visible = not _label.visible
	_refresh_left = 0.0


func _ready() -> void:
	layer = 11
	_label = Label.new()
	_label.name = "FrameCounterText"
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_label.offset_left = -12
	_label.offset_right = -12
	_label.offset_top = 12
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_label.visible = false
	add_child(_label)


func _process(delta: float) -> void:
	add_frame(delta)
	if not _label.visible:
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_SECONDS
		var here := place_text(where.call() if where.is_valid() else {})
		_label.text = (here + "\n\n" if here != "" else "") + report().replace(", ", "\n")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		toggle()
		get_viewport().set_input_as_handled()
