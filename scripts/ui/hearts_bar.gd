class_name HeartsBar
extends CanvasLayer
## S4-15: the local player's hearts, just above the right end of the hotbar, from HealthSync. Hidden in a
## Peaceful world. Losing hearts flashes the screen edges red (in comfort view a soft dark vignette
## instead, no flash); running out fades the screen dark for the daze, then back on waking.

## How many points (half hearts) make a heart.
const PER_HEART := 2
## Size of one heart, in pixels.
const HEART := 22.0
## The hearts sit behind the screens you open (inventory, pets and so on: layer 5); the flash and the daze
## are over everything but the break screen.
const HEARTS_LAYER := 3
## Above the bottom of the screen (the hotbar is below).
const BOTTOM := 104.0
## Seconds the hit flash takes to fade.
const FLASH_SECONDS := 0.6

var health: HealthSync
## Comfort view (S3-18): no red flash, a soft vignette.
var comfort := false

var _draw: Control
var _edge: TextureRect
var _dark: ColorRect
var _message: Label
var _flash := 0.0
var _shown := Hearts.MAX


func setup(p_health: HealthSync) -> void:
	health = p_health
	layer = 6
	comfort = GameSettings.get_bool(GameSettings.COMFORT_VIEW)
	_edge = TextureRect.new()
	_edge.name = "Edge"
	_edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.stretch_mode = TextureRect.STRETCH_SCALE
	_edge.texture = _vignette()
	_edge.modulate = Color(1, 1, 1, 0)
	add_child(_edge)
	_dark = ColorRect.new()
	_dark.name = "Daze"
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.color = Color(0.02, 0.02, 0.05, 0.0)
	add_child(_dark)
	_message = Label.new()
	_message.name = "Message"
	_message.set_anchors_preset(Control.PRESET_CENTER)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.add_theme_font_size_override("font_size", 24)
	_message.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	_message.modulate = Color(1, 1, 1, 0)
	add_child(_message)
	_draw = Control.new()
	_draw.name = "Hearts"
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_draw_hearts)
	var under := CanvasLayer.new()
	under.name = "Under"
	under.layer = HEARTS_LAYER
	add_child(under)
	under.add_child(_draw)
	health.hearts_changed.connect(_on_hearts)
	health.fainted.connect(_on_fainted)
	health.woke.connect(func(_at: Variant) -> void: _on_woke())
	_shown = health.points


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		_edge.modulate.a = _flash / FLASH_SECONDS * (0.45 if comfort else 0.7)
	var want := 0.85 if health != null and health.dazed else 0.0
	_dark.color.a = move_toward(_dark.color.a, want, delta * 0.6)
	if _message.modulate.a > 0.0 and want == 0.0 and _dark.color.a < 0.4:
		_message.modulate.a = maxf(_message.modulate.a - delta, 0.0)
	_draw.visible = health != null and not health.peaceful
	_draw.queue_redraw()


func _on_hearts(points: int, _cause: String) -> void:
	if points < _shown:
		_flash = FLASH_SECONDS
		_edge.self_modulate = Color(0.05, 0.02, 0.08) if comfort else Color(0.85, 0.1, 0.08)
	_shown = points


func _on_fainted() -> void:
	_message.text = Strings.t("health.faint")
	_message.modulate.a = 1.0


func _on_woke() -> void:
	_message.text = Strings.t("health.woke")
	_message.modulate.a = 1.0


## Where the heart at `index` sits (its middle), for a screen `size`.
static func heart_center(index: int, size: Vector2) -> Vector2:
	var count := Hearts.MAX / PER_HEART
	return Vector2(size.x * 0.5 + 384.0 - (count - index) * (HEART + 4.0) + 2.0 + HEART * 0.5, size.y - BOTTOM)  # over the hotbar's right end


## How full the heart at `index` is with `points`: 0, 0.5 or 1.
static func fill_of(index: int, points: int) -> float:
	return clampf(float(points - index * PER_HEART) / PER_HEART, 0.0, 1.0)


func _draw_hearts() -> void:
	if health == null or health.peaceful:
		return
	var size := _draw.get_viewport_rect().size
	for i in Hearts.MAX / PER_HEART:
		var c := heart_center(i, size)
		var outline := _shape(c, HEART * 0.5 + 2.0, false)
		_draw.draw_colored_polygon(outline, Color(0.08, 0.05, 0.06, 0.75))
		_draw.draw_colored_polygon(_shape(c, HEART * 0.5, false), Color(0.3, 0.22, 0.24, 0.85))
		var f := fill_of(i, _shown)
		if f > 0.0:
			_draw.draw_colored_polygon(_shape(c, HEART * 0.5, f < 1.0), Color(0.88, 0.2, 0.24))
			_draw.draw_circle(c + Vector2(-HEART * 0.2, -HEART * 0.18), HEART * 0.09, Color(1, 0.75, 0.75, 0.8))


## A heart of half-width `r` around `c`; `left_only` for a half heart.
static func _shape(c: Vector2, r: float, left_only: bool) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps := 28
	var from := PI if left_only else 0.0
	for s in steps + 1:
		var t := from + (TAU - from) * float(s) / steps
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		pts.append(c + Vector2(x, -y - 2.5) * (r / 16.0))
	return pts


## A white edge that fades to clear in the middle; tinted when shown.
static func _vignette() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 1))
	g.add_point(0.55, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.05, 1.05)
	t.width = 256
	t.height = 256
	return t
