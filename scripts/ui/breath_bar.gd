class_name BreathBar
extends CanvasLayer
## S12-2: bubbles over the loaves while the player here holds their breath (BreathWatch); gone again soon after coming up.

const BUBBLE := 6.5

var watch: BreathWatch
var _draw: Control
var _seen := 0.0


func setup(p_watch: BreathWatch) -> void:
	watch = p_watch
	layer = HeartsBar.HEARTS_LAYER
	_draw = Control.new()
	_draw.name = "Bubbles"
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_draw_bubbles)
	add_child(_draw)


func is_shown() -> bool:
	return watch.mine() < 1.0


func _process(delta: float) -> void:
	_seen = move_toward(_seen, 1.0 if is_shown() else 0.0, delta * 4.0)
	_draw.visible = _seen > 0.0
	if _draw.visible:
		_draw.queue_redraw()


## Where bubble `index` sits (its middle): over the loaves and what is left of a meal.
static func bubble_center(index: int, size: Vector2) -> Vector2:
	var first := HungerBar.loaf_center(0, size)
	var last := HungerBar.loaf_center(Hunger.HALVES / 2 - 1, size)
	return Vector2(lerpf(first.x - 4.0, last.x + 4.0, float(index) / (Breath.BUBBLES - 1)), first.y - HeartsBar.HEART - 22.0)


func _draw_bubbles() -> void:
	var size := _draw.get_viewport_rect().size
	var full := Breath.bubbles(watch.mine())
	var low := watch.mine() < Breath.LOW
	for i in Breath.BUBBLES:
		var c := bubble_center(i, size)
		_draw.draw_circle(c, BUBBLE + 1.5, Color(0.03, 0.08, 0.12, 0.55 * _seen))
		if i >= full:
			continue
		var color := Color(1.0, 0.62, 0.5) if low else Color(0.62, 0.88, 1.0)
		_draw.draw_circle(c, BUBBLE, Color(color, 0.85 * _seen))
		_draw.draw_circle(c - Vector2(2, 2), BUBBLE * 0.32, Color(1, 1, 1, 0.9 * _seen))
