class_name ColdBar
extends CanvasLayer
## S25-1: little flames over the loaves while the player here is getting cold (ColdWatch), and frost that creeps in from the edges of the view.

const FLAME := 8.0

var watch: ColdWatch
## Comfort view: no frost over the picture.
var comfort := false
var _draw: Control
var _frost: ColorRect
var _seen := 0.0


func setup(p_watch: ColdWatch) -> void:
	watch = p_watch
	layer = HeartsBar.HEARTS_LAYER
	_frost = ColorRect.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/ui/frost.gdshader")
	_frost.material = mat
	_frost.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frost)
	_draw = Control.new()
	_draw.name = "Flames"
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_draw_flames)
	add_child(_draw)


func is_shown() -> bool:
	return watch.mine() < 0.98


func _process(delta: float) -> void:
	_seen = move_toward(_seen, 1.0 if is_shown() else 0.0, delta * 3.0)
	_draw.visible = _seen > 0.0
	if _draw.visible:
		_draw.queue_redraw()
	var white := smoothstep(0.45, 0.0, watch.mine()) if not comfort else 0.0
	_frost.visible = white > 0.01
	(_frost.material as ShaderMaterial).set_shader_parameter("amount", white)


## Where flame `index` stands (its middle): over the bubbles.
static func flame_center(index: int, size: Vector2) -> Vector2:
	var a := BreathBar.bubble_center(0, size)
	var b := BreathBar.bubble_center(Breath.BUBBLES - 1, size)
	return Vector2(lerpf(a.x, b.x, float(index) / (Cold.FLAMES - 1)), a.y - 22.0)


static func _flame(c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 13:
		var a := PI * i / 12.0
		out.append(c + Vector2(cos(a) * r * 0.72, sin(a) * r * 0.72 + r * 0.25))
	out.append(c + Vector2(-r * 0.5, -r * 0.35))
	out.append(c + Vector2(r * 0.1, -r * 1.15))
	out.append(c + Vector2(r * 0.62, -r * 0.2))
	return out


func _draw_flames() -> void:
	var size := _draw.get_viewport_rect().size
	var full := Cold.flames(watch.mine())
	var low := watch.mine() < Cold.LOW
	for i in Cold.FLAMES:
		var c := flame_center(i, size)
		_draw.draw_colored_polygon(_flame(c, FLAME + 2.0), Color(0.05, 0.07, 0.12, 0.6 * _seen))
		if i >= full:
			_draw.draw_colored_polygon(_flame(c, FLAME * 0.8), Color(0.55, 0.72, 0.85, 0.35 * _seen))
			continue
		var beat := 1.0 + 0.08 * sin(Time.get_ticks_msec() * (0.012 if low else 0.005) + i * 1.7)
		_draw.draw_colored_polygon(_flame(c, FLAME * beat), Color(Color(1.0, 0.45, 0.2) if low else Color(1.0, 0.6, 0.22), 0.95 * _seen))
		_draw.draw_colored_polygon(_flame(c + Vector2(0, 2), FLAME * 0.5 * beat), Color(1.0, 0.92, 0.6, 0.95 * _seen))
