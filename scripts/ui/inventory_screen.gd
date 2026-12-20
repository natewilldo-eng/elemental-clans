class_name InventoryScreen
extends CanvasLayer
## Press Tab or I to open or close this player's whole inventory: the backpack (slots
## HOTBAR_SIZE..35) above the hotbar row (slots 0..8). Click a slot to pick it up, then click another
## to put it there (onto an empty slot, onto the same item, or swapping); or drag one onto another.
## Every move is asked of the host (EditSync.request_move); the screen redraws when the inventory
## the host sends back changes. Esc closes it too.

const COLUMNS := 9

## Emitted with (from, to) when the player moves a slot. The world sends it on to the host.
signal move_requested(from: int, to: int)

var _inventory: Inventory
var _registry: ItemRegistry
var _root: Control
var _slots: Array[SlotView] = []
## The slot picked up by a click, or -1.
var held := -1


## Call once before adding to the tree. `inventory` is this player's (a client's local copy).
func setup(inventory: Inventory, registry: ItemRegistry) -> void:
	_inventory = inventory
	_registry = registry


func _ready() -> void:
	layer = 5
	add_to_group(&"ui_panel")
	_root = ColorRect.new()
	(_root as ColorRect).color = Color(0, 0, 0, 0.35)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # clicks beside the panel don't grab the mouse
	_root.visible = false
	add_child(_root)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var title := Label.new()
	title.text = Strings.t("ui.inventory.title")
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	var backpack := GridContainer.new()
	backpack.columns = COLUMNS
	backpack.add_theme_constant_override("h_separation", 6)
	backpack.add_theme_constant_override("v_separation", 6)
	column.add_child(backpack)
	var hotbar_title := Label.new()
	hotbar_title.text = Strings.t("ui.inventory.hotbar")
	column.add_child(hotbar_title)
	var hotbar := HBoxContainer.new()
	hotbar.add_theme_constant_override("separation", 6)
	column.add_child(hotbar)
	var hint := Label.new()
	hint.text = Strings.t("ui.inventory.hint")
	hint.modulate = Color(1, 1, 1, 0.6)
	column.add_child(hint)

	for i in _inventory.slot_count():
		var s := SlotView.new(i)
		s.clicked.connect(click)
		s.dropped.connect(func(from: int, to: int) -> void:
			held = -1
			move_requested.emit(from, to))
		_slots.append(s)
		(hotbar if i < Inventory.HOTBAR_SIZE else backpack).add_child(s)

	_inventory.changed.connect(refresh)


## True while the screen is open.
func is_open() -> bool:
	return _root.visible


## Opens or closes the screen. Open: closes any other panel and frees the mouse.
func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	_root.visible = open
	held = -1
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	refresh()


## A click on slot `index`: picks it up, or puts the held slot there (a second click on the held
## slot puts it back down).
func click(index: int) -> void:
	if held < 0:
		if not _inventory.slot(index).is_empty():
			held = index
	elif held == index:
		held = -1
	else:
		var from := held
		held = -1
		move_requested.emit(from, index)
	refresh()


## Redraws every slot.
func refresh() -> void:
	if not is_open():
		return
	if held >= 0 and _inventory.slot(held).is_empty():
		held = -1  # it moved away meanwhile
	for i in _slots.size():
		_slots[i].show_slot(_inventory.slot(i), _registry, str(i + 1) if i < Inventory.HOTBAR_SIZE else "")
		_slots[i].set_mark("held" if i == held else "")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var toggle: bool = event.physical_keycode == KEY_TAB or event.physical_keycode == KEY_I
	if toggle or (is_open() and event.keycode == KEY_ESCAPE):
		set_open(not is_open() if toggle else false)
		get_viewport().set_input_as_handled()
