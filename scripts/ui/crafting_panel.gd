class_name CraftingPanel
extends CanvasLayer
## Press C (or right-click a workbench) to open the crafting panel; C or Esc closes it. It lists
## every recipe in data/recipes.json with what it needs, and a Craft button for each. Buttons are
## greyed when this player cannot craft that recipe right now, judged from the local copy of the
## inventory; the host still checks every craft (CraftSync). Workbench recipes need a workbench
## block nearby.

const REFRESH_SECONDS := 0.5
## Message for each CraftSync / Crafter error code.
const ERROR_KEYS := {
	"missing_items": "craft.error.missing_items",
	"missing_station": "craft.error.missing_station",
	"no_space": "craft.error.no_space",
	"unknown_recipe": "craft.error.unknown_recipe",
	"bad_amount": "craft.error.bad_amount",
	"too_fast": "craft.error.too_fast",
	"no_player": "craft.error.no_player",
	"malformed": "craft.error.malformed",
}

var _sync: CraftSync
var _inventory: Inventory
var _body: Node3D
var _root: Control
var _rows: VBoxContainer
var _station_label: Label
var _message: Label
var _buttons: Dictionary = {}  # recipe id -> Button
var _refresh_left := 0.0


## Call once before adding to the tree. `inventory` is this player's inventory (a client's local
## copy); `body` is the local player, for the workbench check.
func setup(sync: CraftSync, inventory: Inventory, body: Node3D) -> void:
	_sync = sync
	_inventory = inventory
	_body = body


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
	title.text = Strings.t("ui.craft.title")
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	_station_label = Label.new()
	column.add_child(_station_label)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	column.add_child(_rows)
	_message = Label.new()
	_message.custom_minimum_size = Vector2(0, 24)
	column.add_child(_message)
	var hint := Label.new()
	hint.text = Strings.t("ui.craft.close_hint")
	hint.modulate = Color(1, 1, 1, 0.6)
	column.add_child(hint)

	var ids: Array = _sync.crafter.recipe_ids()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var sa: String = _sync.crafter.recipes[a].station
		var sb: String = _sync.crafter.recipes[b].station
		return a < b if sa == sb else sa == "hand")  # hand recipes first
	for id: String in ids:
		_rows.add_child(_make_row(id))

	var open_hint := Label.new()
	open_hint.text = Strings.t("ui.craft.open_hint")
	open_hint.modulate = Color(1, 1, 1, 0.7)
	open_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	open_hint.position += Vector2(16, -100)  # above the hotbar
	add_child(open_hint)

	_inventory.changed.connect(refresh)
	_sync.craft_finished.connect(_on_craft_finished)


## True while the panel is open.
func is_open() -> bool:
	return _root.visible


## Opens or closes the panel. Open: closes any other panel and frees the mouse so the buttons can
## be clicked.
func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	_root.visible = open
	_message.text = ""
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		refresh()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Re-greys the buttons and the workbench line from the inventory and the player's position.
func refresh() -> void:
	if not is_open():
		return
	var stations := CraftSync.stations_near(_sync.building, _body.global_position) if _body != null else []
	_station_label.text = Strings.t("ui.craft.at_workbench" if stations.has("workbench") else "ui.craft.no_workbench")
	for id: String in _buttons:
		var b: Button = _buttons[id]
		var why := _sync.crafter.can_craft(_inventory, id, stations)
		b.disabled = why != ""
		b.tooltip_text = "" if why == "" else _error_text(why)


func _process(delta: float) -> void:
	if not is_open():
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_SECONDS
		refresh()  # the player may have walked to or away from a workbench


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_C or (is_open() and event.keycode == KEY_ESCAPE):
		set_open(not is_open() if event.physical_keycode == KEY_C else false)
		get_viewport().set_input_as_handled()


func _make_row(id: String) -> Control:
	var r: Dictionary = _sync.crafter.recipes[id]
	var reg := _sync.crafter.registry
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var out := Label.new()
	out.custom_minimum_size = Vector2(170, 0)
	out.text = ", ".join(r.outputs.keys().map(func(item: String) -> String:
		return "%d %s" % [int(r.outputs[item]), reg.display_name(item)]))
	row.add_child(out)
	var needs := Label.new()
	needs.custom_minimum_size = Vector2(240, 0)
	needs.text = Strings.t("ui.craft.needs", {"items": ", ".join(r.inputs.keys().map(func(item: String) -> String:
		return "%d %s" % [int(r.inputs[item]), reg.display_name(item)]))})
	if r.station == "workbench":
		needs.text += "  " + Strings.t("ui.craft.workbench_tag")
	row.add_child(needs)
	var button := Button.new()
	button.text = Strings.t("ui.craft.button")
	button.pressed.connect(func() -> void: _sync.request_craft(id))
	row.add_child(button)
	_buttons[id] = button
	return row


func _on_craft_finished(recipe_id: String, error: String) -> void:
	var r: Dictionary = _sync.crafter.recipes.get(recipe_id, {})
	if error == "" and not r.is_empty():
		var made := ", ".join(r.outputs.keys().map(func(item: String) -> String:
			return "%d %s" % [int(r.outputs[item]), _sync.crafter.registry.display_name(item)]))
		_message.text = Strings.t("ui.craft.made", {"items": made})
	else:
		_message.text = _error_text(error)
	refresh()


static func _error_text(code: String) -> String:
	return Strings.t(ERROR_KEYS.get(code, "craft.error.malformed"))
