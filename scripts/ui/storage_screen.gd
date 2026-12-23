class_name StorageScreen
extends CanvasLayer
## S5-27: looking in a chest (StorageSync): its slots above, your pack and hotbar below. Click a slot, then click where
## it goes, or drag it; Shift and a click sends the whole stack to the other side. Every move is asked of the
## host, and shows once it says what is in the chest and the pack now. E, Tab, I or Esc closes.

const COLUMNS := 9
const SLOT_SIZE := Vector2(62, 58)

var storage: StorageSync
## The slot picked up by a click (numbered as in StorageSync), or -1.
var held := -1
## The slots shown, by their number: the pack's, then the chest's.
var slots: Array[SlotView] = []

var _pack: Inventory
var _registry: ItemRegistry
var _root: ColorRect


func setup(p_storage: StorageSync, pack: Inventory, registry: ItemRegistry) -> void:
	storage = p_storage
	_pack = pack
	_registry = registry


func _ready() -> void:
	layer = 5
	add_to_group(&"ui_panel")
	_root = ColorRect.new()
	_root.color = Color(0, 0, 0, 0.35)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.17, 0.13, 0.96)
	style.border_color = Color(0.55, 0.42, 0.26)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)

	var chest := _grid(column, "ui.storage.title")
	var pack := _grid(column, "ui.inventory.title")
	var scroll := ScrollContainer.new()  # (with a pack on there may be more rows than fit)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(COLUMNS * (SLOT_SIZE.x + 5) + 10, 3 * (SLOT_SIZE.y + 5))
	column.add_child(scroll)
	pack.reparent(scroll)
	var hotbar := _grid(column, "ui.inventory.hotbar")
	for i in StorageSync.CHEST_FROM + StorageSync.SLOTS:
		var s := SlotView.new(i, true, SLOT_SIZE)
		s.clicked.connect(func(index: int) -> void: click(index, Input.is_key_pressed(KEY_SHIFT)))
		s.dropped.connect(func(from: int, to: int) -> void:
			held = -1
			storage.request_move(from, to))
		slots.append(s)
		(hotbar if i < Inventory.HOTBAR_SIZE else (pack if i < StorageSync.CHEST_FROM else chest)).add_child(s)
	var hint := Label.new()
	hint.text = Strings.t("ui.storage.hint")
	hint.modulate = Color(1, 1, 1, 0.6)
	column.add_child(hint)

	_pack.changed.connect(refresh)
	storage.contents_changed.connect(func() -> void:
		if not is_open():
			set_open(true)
		refresh())
	storage.shut.connect(func(_why: String) -> void: set_open(false))


func _grid(into: Control, title: String) -> GridContainer:
	var l := Label.new()
	l.text = Strings.t(title)
	l.add_theme_color_override("font_color", Color(0.95, 0.86, 0.66))
	into.add_child(l)
	var g := GridContainer.new()
	g.columns = COLUMNS
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	into.add_child(g)
	return g


func is_open() -> bool:
	return _root.visible


func set_open(open: bool) -> void:
	if open == is_open():
		return
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	_root.visible = open
	held = -1
	if is_inside_tree():
		get_viewport().gui_release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if not open:
		storage.close()
	refresh()


## A click on slot `index`: with Shift the stack goes to the other side; else it is picked up, or what is held is put there.
func click(index: int, shift: bool = false) -> void:
	if shift:
		held = -1
		storage.request_send(index)
	elif held < 0:
		if not slot(index).is_empty():
			held = index
	elif held == index:
		held = -1
	else:
		var from := held
		held = -1
		storage.request_move(from, index)
	refresh()


## What is in slot number `index`: {} or {item, count}.
func slot(index: int) -> Dictionary:
	return _pack.slot(index) if index < StorageSync.CHEST_FROM else storage.contents.slot(index - StorageSync.CHEST_FROM)


func refresh() -> void:
	if not is_open():
		return
	if held >= 0 and slot(held).is_empty():
		held = -1  # (someone else took it)
	for i in slots.size():
		slots[i].visible = i < _pack.slot_count() or i >= StorageSync.CHEST_FROM
		slots[i].show_slot(slot(i), _registry, str(i + 1) if i < Inventory.HOTBAR_SIZE else "")
		slots[i].set_mark("held" if i == held else "")


## Heard before the inventory screen, which would open with the same keys (this one is added after it).
func _input(event: InputEvent) -> void:
	if not is_open() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode in [KEY_E, KEY_TAB, KEY_I] or event.keycode == KEY_ESCAPE:
		set_open(false)
		get_viewport().set_input_as_handled()
