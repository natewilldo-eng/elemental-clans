class_name SignPanel
extends CanvasLayer
## S6-8: writing on a sign (SignSync): one line, Enter or the button puts it up, Esc leaves it as it was.

var _signs: SignSync
var _root: ColorRect
var _edit: LineEdit
var _cell := Vector3i.ZERO


func setup(signs: SignSync) -> void:
	_signs = signs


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
	var title := Label.new()
	title.text = Strings.t("ui.sign.title")
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	_edit = LineEdit.new()
	_edit.max_length = SignSync.MAX_LENGTH
	_edit.custom_minimum_size = Vector2(520, 0)
	_edit.text_submitted.connect(func(_t: String) -> void: save())
	column.add_child(_edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var button := Button.new()
	button.text = Strings.t("ui.sign.save")
	button.pressed.connect(save)
	row.add_child(button)
	var hint := Label.new()
	hint.text = Strings.t("ui.sign.hint")
	hint.modulate = Color(1, 1, 1, 0.6)
	row.add_child(hint)


func is_open() -> bool:
	return _root.visible


## Opens it for the sign at `cell`, with what stands there now.
func write_on(cell: Vector3i) -> void:
	_cell = cell
	set_open(true)
	_edit.text = _signs.words.get(cell, "")
	_edit.caret_column = _edit.text.length()
	_edit.grab_focus.call_deferred()


func save() -> void:
	_signs.request_write(_cell, _edit.text)
	set_open(false)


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
