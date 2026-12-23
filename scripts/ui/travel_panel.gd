class_name TravelPanel
extends CanvasLayer
## S5-35: T: who else is here, with "Go to" and "Bring here" for each (T or Esc closes it). And the question at the
## top of the screen when somebody asks you: Y for yes, N for no.

var _sync: TravelSync
## Callable() -> Array of [peer, name]: everyone else in the world.
var _others: Callable
var _root: ColorRect
var _list: VBoxContainer
var _question: PanelContainer
var _question_text: Label
var _shown: Array = []


func setup(sync: TravelSync, others: Callable) -> void:
	_sync = sync
	_others = others


func _ready() -> void:
	layer = 5
	add_to_group(&"ui_panel")
	_root = ColorRect.new()
	_root.color = Color(0, 0, 0, 0.35)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	var panel := _box(24)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(480, 0)
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	column.add_child(_label(Strings.t("ui.travel.title"), 24))
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.add_theme_constant_override("separation", 8)
	column.add_child(_list)
	column.add_child(_label(Strings.t("ui.travel.hint_host" if _sync.is_host else "ui.travel.hint"), 14))
	_question = _box(14)
	_question.name = "Question"
	_question.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_question.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_question.offset_top = 90
	_question.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_question.visible = false
	add_child(_question)
	_question_text = _label("", 20)
	_question_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_question.add_child(_question_text)
	_sync.question.connect(_on_question)


func is_open() -> bool:
	return _root.visible


func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	_shown = [null]  # (not what anyone's list can be: made anew)
	refresh()


func _process(_delta: float) -> void:
	refresh()


## Shows who is here now. (Only made anew when that changes, so a click never misses.)
func refresh() -> void:
	if not is_open():
		return
	var all: Array = _others.call()
	if all == _shown and _list.get_child_count() > 0:
		return
	_shown = all.duplicate(true)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if all.is_empty():
		_list.add_child(_label(Strings.t("ui.travel.nobody"), 17))
	for e: Array in all:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var l := _label(str(e[1]), 18)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		for kind in TravelSync.KINDS:
			var b := Button.new()
			b.name = kind
			var key := "ui.travel." + kind
			b.text = Strings.t(key)
			b.pressed.connect(func() -> void:
				set_open(false)
				_sync.request(int(e[0]), kind))
			row.add_child(b)
		_list.add_child(row)


func _on_question(from: int, who: String, kind: String) -> void:
	_question.visible = from != 0
	if from != 0:
		var key := "ui.travel.ask_" + kind
		_question_text.text = Strings.t(key, {"name": who})


func _unhandled_input(event: InputEvent) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if not (event is InputEventKey and event.pressed and not event.echo) or focus is LineEdit or focus is TextEdit:
		return
	if _question.visible and event.keycode in [KEY_Y, KEY_N]:
		_sync.reply(event.keycode == KEY_Y)
	elif event.keycode == KEY_T:
		set_open(not is_open())
	elif is_open() and event.keycode == KEY_ESCAPE:
		set_open(false)
	else:
		return
	get_viewport().set_input_as_handled()


static func _box(margin: int) -> PanelContainer:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.17, 0.22, 0.27, 0.96)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(margin)
	p.add_theme_stylebox_override("panel", style)
	return p


static func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	return l
