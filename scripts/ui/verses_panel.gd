class_name VersesPanel
extends CanvasLayer
## S5-23: press V to see the verses you have remembered at the memory stones (V or Esc closes it): how many of
## them all, the ones you are learning (S5-41) and how far each is, each one in full to read again, and the references still out there. The host keeps the list
## (MemorySync.remembered) and tells each player their own.

var _sync: MemorySync
var _root: ColorRect
var _count: Label
var _bar: ProgressBar
var _list: VBoxContainer


func setup(sync: MemorySync) -> void:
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
	style.bg_color = Color(0.36, 0.37, 0.35)  # weathered stone, like the stones' own panel
	style.set_corner_radius_all(6)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var title := _label(Strings.t("ui.verses.title"), 24, Color(0.92, 0.88, 0.75))
	column.add_child(title)
	_count = _label("", 18, Color(1.0, 0.94, 0.7))
	_count.name = "Count"
	column.add_child(_count)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 10)
	column.add_child(_bar)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	column.add_child(_label(Strings.t("ui.verses.hint"), 14, Color(1, 1, 1, 0.6)))
	_sync.progress_changed.connect(refresh)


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


## Shows the list as it is now.
func refresh() -> void:
	if not is_open():
		return
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var mine := _sync.my_verses()
	var all := MemoryChallenge.all()
	_count.text = Strings.t("ui.verses.count", {"count": mine.size(), "total": all.size()})
	_bar.max_value = all.size()
	_bar.value = mine.size()
	for n in JeepPaints.verse_steps():
		if n > _sync.my_solved():
			_list.add_child(_label(Strings.t("ui.verses.paint", {"count": n, "done": _sync.my_solved()}), 14, Color(1, 1, 1, 0.75)))
			break
	var set_now := _sync.my_learning()
	if not set_now.is_empty():
		_list.add_child(_label(Strings.t("ui.verses.learning"), 17, Color(0.92, 0.88, 0.75)))
		for e: Dictionary in set_now:
			var c := MemoryChallenge.find(e.id)
			_list.add_child(_label("%s   (%s)" % [c.reference, MemoryPanel.far_text(e.step)], 16, Color(1.0, 0.94, 0.7)))
			_list.add_child(_label(c.full_text(), 15, Color(0.95, 0.95, 0.9, 0.85)))
	if not mine.is_empty():
		_list.add_child(_label(Strings.t("ui.verses.known"), 17, Color(0.92, 0.88, 0.75)))
	var left := PackedStringArray()
	for c: MemoryChallenge in all:
		if not mine.has(c.id):
			if not set_now.any(func(e: Dictionary) -> bool: return e.id == c.id):
				left.append(c.reference)
			continue
		_list.add_child(_label(c.reference, 17, Color(1.0, 0.94, 0.7)))
		_list.add_child(_label(c.full_text(), 16, Color(0.95, 0.95, 0.9)))
	if not left.is_empty():
		_list.add_child(_label(Strings.t("ui.verses.left"), 17, Color(0.92, 0.88, 0.75)))
		_list.add_child(_label("  ·  ".join(left), 14, Color(1, 1, 1, 0.6)))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event.physical_keycode == KEY_V or (is_open() and event.keycode == KEY_ESCAPE):
		set_open(not is_open() if event.physical_keycode == KEY_V else false)
		get_viewport().set_input_as_handled()


static func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l
