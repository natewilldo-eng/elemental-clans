class_name GoalCard
extends CanvasLayer
## S11-1: a small card at the right with what is left to do where the player stands (PlaceGoals), each thing ticked off as it is
## done. It comes at an unfinished place and goes when they walk on.

const CHECK_SECONDS := 0.5
const TICK := "\u2713 "
const DOT := "\u2022 "
const TOP := 56.0
const WIDTH := 250.0

## Callable() -> Dictionary: PlaceGoals.at for the player here.
var goals: Callable

var _card: PanelContainer
var _title: Label
var _lines: VBoxContainer
var _since := CHECK_SECONDS
var _shown: Dictionary = {}


func _ready() -> void:
	layer = 3
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	var style := HavenLook.box(Color(HavenLook.PAPER, 0.92), 10)
	style.border_color = HavenLook.LEATHER
	style.border_width_right = 5
	_card.add_theme_stylebox_override("panel", style)
	add_child(_card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(column)
	_title = _label(18, HavenLook.TITLE)
	_title.add_theme_font_override("font", HavenLook.heading())
	column.add_child(_title)
	_lines = VBoxContainer.new()
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.add_theme_constant_override("separation", 1)
	column.add_child(_lines)


func _process(delta: float) -> void:
	_since += delta
	if _since >= CHECK_SECONDS and goals.is_valid():
		_since = 0.0
		show_goals(goals.call())


## Puts `g` (PlaceGoals.at) on the card; {} takes the card away.
func show_goals(g: Dictionary) -> void:
	if g.hash() == _shown.hash():
		return
	_shown = g
	_card.visible = not g.is_empty()
	if g.is_empty():
		return
	_title.text = g.title
	for old in _lines.get_children():
		_lines.remove_child(old)
		old.queue_free()
	for line: Dictionary in g.lines:
		var l := _label(15, HavenLook.FAINT if line.done else HavenLook.INK)
		l.text = (TICK if line.done else DOT) + str(line.text)
		_lines.add_child(l)
	_card.reset_size()
	_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_card.offset_right = -16.0
	_card.offset_left = -16.0 - _card.get_combined_minimum_size().x
	_card.offset_top = TOP
	_card.offset_bottom = TOP + _card.get_combined_minimum_size().y


func is_showing() -> bool:
	return _card.visible


func words() -> PackedStringArray:
	var out := PackedStringArray()
	for l: Label in _lines.get_children():
		out.append(l.text)
	return out


static func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.custom_minimum_size.x = WIDTH
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
