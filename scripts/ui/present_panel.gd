class_name PresentPanel
extends CanvasLayer
## S6-10: wrapping a present (ChristmasSync): what is in it, putting in what you hold, who it is for and a few words.

var _christmas: ChristmasSync
var _registry: ItemRegistry
var _pack: Inventory
## Callable() -> int: the slot of what the player holds.
var _held: Callable
var _root: ColorRect
var _inside: Label
var _put: Button
var _back: Button
var _wrap: Button
var _for: OptionButton
var _words: LineEdit
var _cell := Vector3i.ZERO


func setup(christmas: ChristmasSync, registry: ItemRegistry, pack: Inventory, held: Callable) -> void:
	_christmas = christmas
	_registry = registry
	_pack = pack
	_held = held
	christmas.wrapping.connect(show_present)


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
	_label(column, Strings.t("ui.present.title")).add_theme_font_size_override("font_size", 24)
	_inside = _label(column, "")
	_inside.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inside.custom_minimum_size = Vector2(520, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	_put = _button(row, "", func() -> void: _christmas.request_put(_cell, _held.call()))
	_back = _button(row, Strings.t("ui.present.back"), func() -> void: _christmas.request_back(_cell))
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 12)
	column.add_child(who)
	_label(who, Strings.t("ui.present.for"))
	_for = OptionButton.new()
	who.add_child(_for)
	_words = LineEdit.new()
	_words.max_length = ChristmasSync.MAX_WORDS
	_words.placeholder_text = Strings.t("ui.present.words")
	column.add_child(_words)
	_wrap = _button(column, Strings.t("ui.present.wrap"), save)
	var hint := _label(column, Strings.t("ui.present.hint"))
	hint.modulate = Color(1, 1, 1, 0.6)


func _label(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(pressed)
	parent.add_child(b)
	return b


func is_open() -> bool:
	return _root.visible


## The host says how the present at `cell` stands: opens the panel, or brings it up to date.
func show_present(cell: Vector3i, info: Dictionary) -> void:
	var fresh := not is_open() or cell != _cell
	_cell = cell
	var items: Array = info.items
	_inside.text = Strings.t("ui.present.empty") if items.is_empty() else Strings.t("ui.present.inside", {"items": ", ".join(items.map(func(e: Array) -> String:
		return "%d %s" % [int(e[1]), _registry.display_name(str(e[0]))]))})
	_back.disabled = items.is_empty()
	_wrap.disabled = items.is_empty()
	if fresh:  # (what is being typed stays)
		_words.text = str(info.words)
		_for.clear()
		_for.add_item(Strings.t("ui.present.anybody"))
		for n: Variant in info.names:
			_for.add_item(str(n))
			if str(n) == str(info.to):
				_for.select(_for.item_count - 1)
		set_open(true)
	_look_at_hand()


func _look_at_hand() -> void:
	var s: Dictionary = _pack.slot(_held.call())
	_put.disabled = s.is_empty()
	_put.text = Strings.t("ui.present.hold_first") if s.is_empty() else Strings.t("ui.present.put", {"count": int(s.count), "item": _registry.display_name(str(s.item))})


func _process(_delta: float) -> void:
	if is_open():
		_look_at_hand()


func save() -> void:
	_christmas.request_label(_cell, _for.get_item_text(_for.selected) if _for.selected > 0 else "", _words.text)
	set_open(false)


func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	else:
		_words.release_focus()
	_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if not is_open() or not event is InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_ESCAPE:
		set_open(false)
		get_viewport().set_input_as_handled()
