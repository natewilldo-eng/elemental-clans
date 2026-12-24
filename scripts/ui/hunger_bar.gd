class_name HungerBar
extends CanvasLayer
## S7-20: how much the local player has left in their stomach (HungerSync): five loaves over the hearts. Hidden in a Peaceful
## world. The last ones stir a little when they run low (not in comfort view).

const LOAF := 22.0
const CRUST := Color(0.8, 0.52, 0.24)

var hunger: HungerSync
var comfort := false
var _draw: Control
var _time := 0.0


func setup(p_hunger: HungerSync) -> void:
	hunger = p_hunger
	layer = HeartsBar.HEARTS_LAYER
	comfort = GameSettings.get_bool(GameSettings.COMFORT_VIEW)
	_draw = Control.new()
	_draw.name = "Loaves"
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_draw_loaves)
	add_child(_draw)
	hunger.changed.connect(_draw.queue_redraw)


func _process(delta: float) -> void:
	_draw.visible = hunger.health != null and not hunger.health.peaceful
	if _draw.visible and hunger.halves <= Hunger.LOW and not comfort:
		_time += delta
		_draw.queue_redraw()


## Where the loaf at `index` sits (its middle): right over the heart at `index`.
static func loaf_center(index: int, size: Vector2) -> Vector2:
	return HeartsBar.heart_center(index, size) - Vector2(0, HeartsBar.HEART + 5.0)


func _draw_loaves() -> void:
	var size := _draw.get_viewport_rect().size
	for i in Hunger.HALVES / 2:
		var c := loaf_center(i, size)
		if hunger.halves <= Hunger.LOW and not comfort:
			c.y += sin(_time * 5.0 + i * 1.3) * 1.2
		_draw.draw_colored_polygon(_shape(c, LOAF * 0.5 + 2.0, 1.0), Color(0.08, 0.05, 0.06, 0.75))
		_draw.draw_colored_polygon(_shape(c, LOAF * 0.5, 1.0), Color(0.28, 0.23, 0.2, 0.85))
		var f := HeartsBar.fill_of(i, hunger.halves)
		if f <= 0.0:
			continue
		_draw.draw_colored_polygon(_shape(c, LOAF * 0.5, f), CRUST)
		for cut: float in [-0.5, 0.0, 0.5]:  # the cuts across the top
			if cut < 0.0 or f == 1.0:
				var at := c + Vector2(cut * LOAF * 0.62, -LOAF * 0.12)
				_draw.draw_line(at + Vector2(1.6, -2.6), at + Vector2(-1.6, 2.6), Color(0.98, 0.84, 0.58), 2.0)


## A loaf of half-width `r` around `c`: a flat bottom and a round top; `part` 0.5 for its left half.
static func _shape(c: Vector2, r: float, part: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var right := -r + 2.0 * r * part
	var steps := 24
	for s in steps + 1:
		var x := minf(-r + 2.0 * r * s / steps, right)
		var t := clampf(1.0 - pow(absf(x) / r, 3.0), 0.0, 1.0)
		pts.append(c + Vector2(x, r * 0.3 - r * 0.95 * sqrt(t)))
		if x >= right:
			break
	pts.append(c + Vector2(minf(right, r * 0.92), r * 0.62))
	pts.append(c + Vector2(-r * 0.92, r * 0.62))
	return pts
