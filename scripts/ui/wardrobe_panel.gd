class_name WardrobePanel
extends CanvasLayer
## S5-19: press O for what you wear (O or Esc closes it): your character, and every accessory you have won by
## finishing tasks to put on or take off. The ones still to win are only counted, so each is a surprise.
## S5-38: the colours won for the jeep are here too: standing beside a mended one, a click paints it.

## Callable() -> JeepSync: the mended jeep this player stands beside, or null.
var jeep_beside: Callable

var _sync: AccessorySync
var _root: ColorRect
var _shown_jeep: Array = []  # [the jeep beside us or null, its paint] as shown
var _count: Label
var _list: VBoxContainer
var _figure := PersonFigure.new()


func setup(sync: AccessorySync) -> void:
	_sync = sync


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
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.17, 0.23)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	column.add_child(VersesPanel._label(Strings.t("ui.wear.title"), 24, Color.WHITE))
	_count = VersesPanel._label("", 16, Color(1.0, 0.94, 0.7))
	_count.name = "Count"
	column.add_child(_count)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	column.add_child(row)
	row.add_child(CharacterPanel.make_stage(_figure))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(330, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	column.add_child(VersesPanel._label(Strings.t("ui.wear.hint"), 14, Color(1, 1, 1, 0.6)))
	_sync.changed.connect(refresh)


func is_open() -> bool:
	return _root.visible


## Opens or closes the panel (closing any other, and freeing the mouse while open).
func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	refresh()


## Shows what is owned and worn now.
func refresh() -> void:
	if not is_open():
		return
	_figure.build(PlayerLook.colors(PlayerLook.saved()), _sync.worn)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_count.text = Strings.t("ui.wear.count", {"count": _sync.mine.size(), "total": Accessories.all().size()})
	if _sync.mine.is_empty():
		_list.add_child(VersesPanel._label(Strings.t("ui.wear.none"), 16, Color(0.9, 0.9, 0.9)))
	for slot in Accessories.SLOTS:
		var titled := false
		for id in _sync.mine:
			if Accessories.all()[id].slot != slot:
				continue
			if not titled:
				titled = true
				_list.add_child(VersesPanel._label(Strings.t("ui.wear.slot.%s" % slot), 14, Color(1, 1, 1, 0.6)))
			var b := CheckBox.new()
			b.name = id.to_pascal_case()
			b.text = Accessories.name_of(id)
			b.focus_mode = Control.FOCUS_NONE
			b.button_pressed = _sync.worn.has(id)
			b.toggled.connect(func(on: bool) -> void: _sync.request_wear(id, on), CONNECT_DEFERRED)
			_list.add_child(b)

	_shown_jeep = _jeep_now()
	if not _sync.paints.is_empty():
		_show_paints()


## The colours for the jeep: its own green, and those won.
func _show_paints() -> void:
	var jeep: JeepSync = _shown_jeep[0]
	_list.add_child(VersesPanel._label(Strings.t("ui.paint.title"), 14, Color(1, 1, 1, 0.6)))
	var row := HFlowContainer.new()
	row.name = "Paints"
	_list.add_child(row)
	for id: String in [""] + Array(_sync.paints):
		var b := Button.new()
		b.name = "Paint" + id.to_pascal_case()
		b.custom_minimum_size = Vector2(34, 34)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = JeepPaints.name_of(id)
		b.disabled = jeep == null
		var look := CharacterPanel._swatch(JeepPaints.color_of(id, JeepBody.GREEN), jeep != null and jeep.paint == id)
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(state, look)
		b.pressed.connect(func() -> void: jeep.request_paint(id), CONNECT_DEFERRED)
		row.add_child(b)
	var hint := VersesPanel._label(Strings.t("ui.paint.far" if jeep == null else "ui.paint.near"), 14, Color(1.0, 0.94, 0.7))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(hint)


func _jeep_now() -> Array:
	var jeep: JeepSync = jeep_beside.call() if jeep_beside.is_valid() else null
	return [jeep, jeep.paint if jeep != null else ""]


func _process(delta: float) -> void:
	if is_open():
		if _jeep_now() != _shown_jeep:
			refresh()
		_figure.rotation.y = fposmod(_figure.rotation.y + delta * 0.7, TAU)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event.physical_keycode == KEY_O or (is_open() and event.keycode == KEY_ESCAPE):
		set_open(not is_open() if event.physical_keycode == KEY_O else false)
		get_viewport().set_input_as_handled()
