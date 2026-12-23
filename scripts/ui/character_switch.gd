class_name CharacterSwitch
extends CanvasLayer
## S6-11 (CharacterSync): on a guest, the window to choose who you are when you have played here on another computer; on
## the host, the question at the top of the screen: Y for yes, N for no (or the buttons, where the mouse is free).

var _sync: CharacterSync
## Callable() -> bool: another question is on the screen, so this one waits. Optional.
var busy: Callable
var _root: ColorRect
var _list: VBoxContainer
var _question: PanelContainer
var _text: Label
var _asked := false


func setup(sync: CharacterSync) -> void:
	_sync = sync


func _ready() -> void:
	layer = 7
	add_to_group(&"ui_panel")
	_root = ColorRect.new()
	_root.color = Color(0, 0, 0, 0.35)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	var panel := TravelPanel._box(24)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(520, 0)
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	column.add_child(TravelPanel._label(Strings.t("ui.character.title"), 24))
	column.add_child(TravelPanel._label(Strings.t("ui.character.how"), 15))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	column.add_child(_list)
	_question = TravelPanel._box(14)
	_question.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_question.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_question.offset_top = 90
	_question.visible = false
	add_child(_question)
	var row := VBoxContainer.new()
	_question.add_child(row)
	_text = TravelPanel._label("", 20)
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(_text)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	row.add_child(buttons)
	_button(buttons, Strings.t("ui.character.yes"), func() -> void: _sync.reply(true))
	_button(buttons, Strings.t("ui.character.no"), func() -> void: _sync.reply(false))
	_sync.names_came.connect(_show_names)
	_sync.question.connect(func(who: String, p_name: String) -> void:
		_asked = p_name != ""
		_text.text = Strings.t("ui.character.ask", {"who": who, "name": p_name}))


func _button(parent: Control, text: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(pressed)
	parent.add_child(b)
	return b


func is_open() -> bool:
	return _root.visible


func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
		_show_names([])
		_sync.request_names()
	_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _show_names(names: Array) -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if names.is_empty():
		_list.add_child(TravelPanel._label(Strings.t("ui.character.nobody"), 17))
	for i in names.size():
		_button(_list, Strings.t("ui.character.am", {"name": names[i]}), func() -> void:
			set_open(false)
			_sync.request_become(i))
	var own := CharacterSync.before()
	if not own.is_empty():
		_button(_list, Strings.t("ui.character.back", {"name": str(own.get("name", ""))}), func() -> void:
			_sync.switched.emit(CharacterSync.go_back()))


func _process(_delta: float) -> void:
	_question.visible = _asked and not (busy.is_valid() and busy.call())


func _unhandled_input(event: InputEvent) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if not (event is InputEventKey and event.pressed and not event.echo) or focus is LineEdit or focus is TextEdit:
		return
	if _question.visible and event.keycode in [KEY_Y, KEY_N]:
		_sync.reply(event.keycode == KEY_Y)
	elif is_open() and event.keycode == KEY_ESCAPE:
		set_open(false)
	else:
		return
	get_viewport().set_input_as_handled()
