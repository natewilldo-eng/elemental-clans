class_name WaystonePanel
extends CanvasLayer
## S7-13: a waystone's window (WaystoneSync): its name, tying your compass to it, and every stone your compass is tied
## to, so that one far away can be let go of here. Enter keeps the name, Esc closes.

var _stones: WaystoneSync
var _root: ColorRect
var _edit: LineEdit
var _tie: Button
var _list: VBoxContainer
var _cell := Vector3i.ZERO


func setup(stones: WaystoneSync) -> void:
	_stones = stones
	_stones.changed.connect(refresh)


func _ready() -> void:
	layer = 5
	add_to_group(&"ui_panel")
	_root = ColorRect.new()
	_root.color = Color(0, 0, 0, 0.35)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	HavenLook.dress(panel, 6)
	_root.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	column.add_child(_text("ui.waystone.title", 24))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	_edit = LineEdit.new()
	_edit.max_length = WaystoneSync.MAX_LENGTH
	_edit.placeholder_text = Strings.t("ui.waystone.name")
	_edit.custom_minimum_size = Vector2(360, 0)
	_edit.text_submitted.connect(func(_t: String) -> void: save_name())
	row.add_child(_edit)
	var keep := Button.new()
	keep.text = Strings.t("ui.waystone.save")
	keep.pressed.connect(save_name)
	row.add_child(keep)
	_tie = Button.new()
	_tie.pressed.connect(func() -> void: _stones.request_tie(_cell, not _stones.mine.has(_cell)))
	column.add_child(_tie)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	column.add_child(_list)
	var hint := _text("ui.waystone.hint", 14)
	hint.modulate = Color(1, 1, 1, 0.6)
	column.add_child(hint)


func _text(key: String, size: int) -> Label:
	var l := Label.new()
	l.text = Strings.t(key)
	l.add_theme_font_size_override("font_size", size)
	return l


func is_open() -> bool:
	return _root.visible


## Opens it for the waystone at `cell`.
func open_at(cell: Vector3i) -> void:
	_cell = cell
	set_open(true)
	_edit.text = _stones.names.get(cell, "")
	_edit.caret_column = _edit.text.length()
	_edit.grab_focus.call_deferred()
	refresh()


func save_name() -> void:
	_stones.request_name(_cell, _edit.text)


## Shows what the compass is tied to now. (The name being typed is left alone.)
func refresh() -> void:
	if _root == null or not is_open():
		return
	_tie.text = Strings.t("ui.waystone.untie" if _stones.mine.has(_cell) else "ui.waystone.tie")
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var others := _stones.mine.filter(func(c: Vector3i) -> bool: return c != _cell)
	if others.is_empty():
		return
	_list.add_child(_text("ui.waystone.others", 16))
	for cell: Vector3i in others:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var called := Label.new()
		called.text = Strings.t("compass.waystone_far", {"name": _stones.title_of(cell),
			"distance": roundi(Vector2(cell.x - _cell.x, cell.z - _cell.z).length())})
		called.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(called)
		var off := Button.new()
		off.text = Strings.t("ui.waystone.let_go")
		off.pressed.connect(func() -> void: _stones.request_tie(cell, false))
		row.add_child(off)
		_list.add_child(row)


func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	else:
		_edit.release_focus()
	_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if is_open() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_open(false)
		get_viewport().set_input_as_handled()
