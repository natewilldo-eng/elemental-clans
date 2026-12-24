class_name InventoryScreen
extends CanvasLayer
## One screen for your things (S3-12). Left: your pack (slots HOTBAR_SIZE..35) above the hotbar row
## (slots 0..8). Right: a small crafting area and the recipe book.
##
## Opening it: E when you are not looking at anything to talk to or read (InteractPrompt), Tab or I;
## C opens it on the recipe book; right-clicking a workbench opens it too. E, Tab, I, C or Esc closes.
##
## Pack: click a slot to pick it up, then click another to put it there (onto an empty slot, onto the
## same item, or swapping); or drag one onto another. Every move is asked of the host
## (EditSync.request_move); the screen redraws when the inventory the host sends back changes.
##
## Recipe book: every recipe, the ones you can make now first; the rest are greyed with what they
## still need. Workbench recipes are marked, and can be made while a workbench is near. Click one to
## put it in the crafting area, then Craft: crafting goes through the host (CraftSync) as always.
## S7-8: a search box (names, and what things are made of) and a button for each category narrow it down.

const COLUMNS := 9
const SLOT_SIZE := Vector2(62, 58)
const REFRESH_SECONDS := 0.5
## Message for each CraftSync / Crafter error code.
const ERROR_KEYS := {
	"missing_items": "craft.error.missing_items",
	"missing_station": "craft.error.missing_station",
	"out_of_season": "craft.error.out_of_season",
	"no_space": "craft.error.no_space",
	"unknown_recipe": "craft.error.unknown_recipe",
	"bad_amount": "craft.error.bad_amount",
	"too_fast": "craft.error.too_fast",
	"no_player": "craft.error.no_player",
	"malformed": "craft.error.malformed",
	"not_worn": "tool.error.not_worn",
	"no_tool": "craft.error.malformed",
	"no_points": "enchant.error.no_points",
	"full": "enchant.error.full",
}
## What the recipe book can show: everything, what can be made now, and the "category" of data/recipes.json.
const CATEGORIES: Array[String] = ["all", "ready", "materials", "building", "home", "tools", "food", "pets", "christmas"]
const DIM := Color(1, 1, 1, 0.45)

## Emitted when the player moves a slot, or only `amount` of it (0: all). The world sends it on to the host.
signal move_requested(from: int, to: int, amount: int)
## S6-13: put on the pack in `slot`, or (-1) take off the one that is worn.
signal bag_requested(slot: int)

## The number of the slot on your back.
const BACK := -2

var _inventory: Inventory
var _registry: ItemRegistry
var _craft: CraftSync
var _body: Node3D
var _root: Control
var _slots: Array[SlotView] = []
var back_slot: SlotView
var _back_note: Label
var _shown_bag := "?"
## The slot picked up by a click, or -1.
var held := -1
## S7-21: how many of it are picked up (0: all).
var held_amount := 0
## The recipe in the crafting area, or "".
var chosen := ""
## Recipe ID -> its row (Button) in the recipe book.
var book_rows: Dictionary = {}
## S7-8: the one of CATEGORIES the recipe book shows.
var category := "all"
var search: LineEdit
var _searched := ""  # what it said before the last letter
var _category_row: HFlowContainer
var _category_buttons: Dictionary = {}  # category -> Button
var _nothing: Label
var _book: VBoxContainer
var _book_title: Label
## S6-3: enchanting: the list that stands in the place of the recipe book while a tool is picked up. Unset: none.
var enchant: EnchantSync
## Callable() -> int: the points this player has for it.
var points: Callable
var _spells: VBoxContainer
var _spell_rows: Dictionary = {}  # id -> Button
var _book_scroll: ScrollContainer
var _station_label: Label
var _area_inputs: HBoxContainer
var _area_output: SlotView
var _area_title: Label
var _craft_button: Button
var _message: Label
var _refresh_left := 0.0
var _open_hint: Label


## Call once before adding to the tree. `inventory` is this player's (a client's local copy).
## `craft` and `body` (the local player, for the workbench check) are optional: without them the
## screen shows only the pack.
func setup(inventory: Inventory, registry: ItemRegistry, craft: CraftSync = null, body: Node3D = null) -> void:
	_inventory = inventory
	_registry = registry
	_craft = craft
	_body = body


## The recipe book's order for `inv` with `stations` near: [{id, ready: bool, error: String,
## missing: {item: count}}], the ones that can be made now first, then by name.
static func book_entries(crafter: Crafter, inv: Inventory, stations: Array) -> Array:
	var out: Array = []
	for id: String in crafter.recipe_ids():
		if not crafter.in_season(id):
			continue
		var error := crafter.can_craft(inv, id, stations)
		out.append({"id": id, "ready": error == "", "error": error, "missing": crafter.missing_items(inv, id)})
	var names := {}
	for e: Dictionary in out:
		names[e.id] = crafter.registry.display_name(str((crafter.recipes[e.id].outputs as Dictionary).keys()[0]))  # (without the "4" of "4 Stick")
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.ready != b.ready:
			return a.ready
		return names[a.id] < names[b.id] if names[a.id] != names[b.id] else str(a.id) < str(b.id))
	return out


## S7-8: those of `entries` (book_entries) in `p_category` that `text` finds, in the same order, but first those whose
## name has every word of it, then those with the words somewhere inside ("stone" in "Skystone"), then what is made of such a thing.
static func filtered(crafter: Crafter, entries: Array, p_category: String, text: String) -> Array:
	var words := text.to_lower().split(" ", false)
	var named: Array = []
	var inside: Array = []
	var made_of: Array = []
	for e: Dictionary in entries:
		var r: Dictionary = crafter.recipes[e.id]
		if p_category == "ready" and not e.ready or not p_category in ["all", "ready"] and r.category != p_category:
			continue
		var called := _recipe_name(crafter, e.id).to_lower()
		var parts := " ".join((r.inputs as Dictionary).keys().map(func(i: String) -> String: return crafter.registry.display_name(i))).to_lower()
		if _has_all(" " + called, words, " "):
			named.append(e)
		elif _has_all(called, words):
			inside.append(e)
		elif _has_all(called + " " + parts, words):
			made_of.append(e)
	return named + inside + made_of


static func _has_all(text: String, words: PackedStringArray, before := "") -> bool:
	for w in words:
		if not text.contains(before + w):
			return false
	return true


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
	HavenLook.dress(panel, 16)
	_root.add_child(panel)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 22)
	panel.add_child(sides)

	# The pack.
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	sides.add_child(column)
	column.add_child(_make_back())
	var backpack := GridContainer.new()
	backpack.columns = COLUMNS
	backpack.add_theme_constant_override("h_separation", 5)
	backpack.add_theme_constant_override("v_separation", 5)
	column.add_child(backpack)
	var hotbar_title := Label.new()
	hotbar_title.text = Strings.t("ui.inventory.hotbar")
	column.add_child(hotbar_title)
	var hotbar := HBoxContainer.new()
	hotbar.add_theme_constant_override("separation", 5)
	column.add_child(hotbar)
	var hint := Label.new()
	hint.text = Strings.t("ui.inventory.hint")
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(COLUMNS * (SLOT_SIZE.x + 5), 0)
	column.add_child(hint)
	for i in Inventory.SLOT_COUNT + Inventory.MAX_ROOM:
		var s := SlotView.new(i, true, SLOT_SIZE)
		s.clicked.connect(click)
		s.right_clicked.connect(right_click)
		s.dropped.connect(func(from: int, to: int) -> void:
			held = -1
			_move(from, to))
		_slots.append(s)
		(hotbar if i < Inventory.HOTBAR_SIZE else backpack).add_child(s)
	_inventory.changed.connect(refresh)

	if _craft != null:
		sides.add_child(_make_crafting())
		_craft.craft_finished.connect(_on_craft_finished)
		_craft.mend_finished.connect(_on_mend_finished)

	var open_hint := Label.new()
	_open_hint = open_hint
	open_hint.text = Strings.t("ui.craft.open_hint")
	HavenLook.chip(open_hint)
	open_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	open_hint.position += Vector2(16, -128)  # above the hotbar and the name of what is held
	add_child(open_hint)


## S6-13: what is on your back: a slot of its own, beside the title.
func _make_back() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var title := _title("ui.inventory.title")
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	back_slot = SlotView.new(BACK, true, SLOT_SIZE)
	back_slot.clicked.connect(click)
	back_slot.dropped.connect(func(from: int, to: int) -> void:
		held = -1
		_move(from, to))
	row.add_child(back_slot)
	_back_note = Label.new()
	_back_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(_back_note)
	return row


## Asks for a move between two slots, one of which may be the back.
func _move(from: int, to: int, amount: int = 0) -> void:
	if from != BACK and to != BACK:
		move_requested.emit(from, to, amount)
		return
	if from == to:
		return
	var why := why_not_bag(_inventory, from if to == BACK else -1)
	if why == "":
		bag_requested.emit(from if to == BACK else -1)
	_say_back(why)


## Why the pack in `slot` cannot be put on (or, -1, the worn one taken off): "" or a key of data/strings.json.
static func why_not_bag(inv: Inventory, slot: int) -> String:
	if slot >= 0 and inv.registry.room(str(inv.slot(slot).get("item", ""))) == 0:
		return "ui.inventory.back_not"
	var tried := inv.duplicate_inventory()
	return "" if (tried.take_off() if slot < 0 else tried.put_on(slot)) else "ui.inventory.back_full"


## The words beside the slot on your back: what is wrong (`why`), or what it is for.
func _say_back(why: String = "") -> void:
	var worn := _inventory.bag != ""
	_back_note.text = Strings.t("ui.inventory.back") + ": " + (Strings.t(why) if why != "" else
		_registry.display_name(_inventory.bag) + ". " + Strings.t("ui.inventory.back_worn") if worn else Strings.t("ui.inventory.back_empty"))
	_back_note.add_theme_color_override("font_color", HavenLook.WARN if why != "" else HavenLook.FAINT)


## The right side: the crafting area above the recipe book.
func _make_crafting() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size = Vector2(380, 0)
	column.add_child(_title("ui.craft.title"))
	var area := PanelContainer.new()
	area.add_theme_stylebox_override("panel", HavenLook.box(HavenLook.TAN, 10, 6, HavenLook.LEATHER, 1))  # a little worktable
	column.add_child(area)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	area.add_child(inner)
	_area_title = Label.new()
	inner.add_child(_area_title)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	inner.add_child(line)
	_area_inputs = HBoxContainer.new()
	_area_inputs.add_theme_constant_override("separation", 4)
	line.add_child(_area_inputs)
	var arrow := Label.new()
	arrow.text = "  \u2192  "
	arrow.add_theme_font_size_override("font_size", 22)
	line.add_child(arrow)
	_area_output = SlotView.new(-1, false, SLOT_SIZE)
	line.add_child(_area_output)
	_craft_button = Button.new()
	_craft_button.text = Strings.t("ui.craft.button")
	_craft_button.pressed.connect(craft_chosen)
	_craft_button.focus_mode = Control.FOCUS_NONE  # clicks only: see _input
	inner.add_child(_craft_button)
	_station_label = Label.new()
	_station_label.modulate = Color(1, 1, 1, 0.8)
	column.add_child(_station_label)
	_message = Label.new()
	_message.custom_minimum_size = Vector2(0, 22)
	column.add_child(_message)
	var book_line := HBoxContainer.new()
	book_line.add_theme_constant_override("separation", 12)
	column.add_child(book_line)
	_book_title = _title("ui.craft.book")
	book_line.add_child(_book_title)
	search = LineEdit.new()
	search.placeholder_text = Strings.t("ui.craft.search")
	search.max_length = 30
	search.clear_button_enabled = true
	search.focus_mode = Control.FOCUS_CLICK
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(_on_search)
	search.text_submitted.connect(func(_t: String) -> void: _pick_first())
	book_line.add_child(search)
	_category_row = HFlowContainer.new()
	_category_row.add_theme_constant_override("h_separation", 4)
	_category_row.add_theme_constant_override("v_separation", 4)
	column.add_child(_category_row)
	for c in CATEGORIES:
		var b := Button.new()
		b.text = Strings.t("ui.craft.cat.%s" % c)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(show_category.bind(c))
		_category_buttons[c] = b
		_category_row.add_child(b)
	_book_scroll = ScrollContainer.new()
	_book_scroll.custom_minimum_size = Vector2(380, 230)
	_book_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_book_scroll.focus_mode = Control.FOCUS_NONE
	column.add_child(_book_scroll)
	_book = VBoxContainer.new()
	_book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_book.add_theme_constant_override("separation", 3)
	_book_scroll.add_child(_book)
	_nothing = Label.new()
	_nothing.text = Strings.t("ui.craft.nothing")
	_nothing.modulate = Color(1, 1, 1, 0.6)
	_book.add_child(_nothing)
	_spells = VBoxContainer.new()
	_spells.custom_minimum_size = _book_scroll.custom_minimum_size
	_spells.add_theme_constant_override("separation", 3)
	_spells.visible = false
	column.add_child(_spells)
	if enchant != null:
		for id in Enchantments.choices():
			var spell := Button.new()
			spell.alignment = HORIZONTAL_ALIGNMENT_LEFT
			spell.focus_mode = Control.FOCUS_NONE
			spell.pressed.connect(func() -> void: enchant.request(held, id))
			_spells.add_child(spell)
			_spell_rows[id] = spell
		enchant.enchant_finished.connect(_on_enchant_finished)
	for id: String in _craft.crafter.recipe_ids():
		var row := Button.new()
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.expand_icon = false
		row.add_theme_constant_override("icon_max_width", 28)
		row.icon = ItemIcons.icon_for(_main_output(id), _registry)
		row.pressed.connect(choose.bind(id))
		row.focus_mode = Control.FOCUS_NONE
		book_rows[id] = row
		_book.add_child(row)
	return column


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
	_shown_bag = "?"
	held = -1
	if _open_hint != null:
		_open_hint.visible = not open  # the key hint is for the game view, not over this screen
	if _message != null:
		_message.text = ""
	if search != null:
		search.text = ""
		_searched = ""
	# Nothing keeps keyboard focus: a focused control would take the keys (and the player counts it as
	# typing, so they could not move) until the screen was closed and opened again.
	if is_inside_tree():
		get_viewport().gui_release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	refresh()


## Opens the screen on the recipe book (C, or a workbench), scrolled to the top.
func open_crafting() -> void:
	set_open(true)
	if _book_scroll != null:
		_book_scroll.scroll_vertical = 0


## A click on slot `index`: picks it up, or puts the held slot there (a second click on the held
## slot puts it back down).
func click(index: int) -> void:
	if held < 0 and index == BACK:
		if _inventory.bag != "":
			_move(BACK, 0)
	elif held < 0:
		if not _inventory.slot(index).is_empty():
			held = index
			held_amount = 0
	elif held == index:
		held = -1
	elif index == BACK or held_amount == 0 or held_amount >= int(_inventory.slot(held).count) or SlotView.takes(_inventory.slot(index), _inventory.slot(held), _registry):
		var from := held
		held = -1
		_move(from, index, held_amount)
	refresh()


## S7-21: a right click on slot `index` (SlotView.right_click).
func right_click(index: int, half: bool = false) -> void:
	var from := held
	var r := SlotView.right_click(held, held_amount, index, _inventory.slot(index), _inventory.slot(held), half, _registry)
	held = r[0]
	held_amount = r[1]
	if int(r[2]) > 0:
		_move(from, index, r[2])
	refresh()


## S7-8: the recipe book shows `c`, one of CATEGORIES (and what is in the search box, if anything).
func show_category(c: String) -> void:
	category = c
	_leave_search()
	_book_scroll.scroll_vertical = 0
	refresh()


## Someone begins to type: everything is searched, whatever was shown before; a category pressed after that narrows it.
func _on_search(text: String) -> void:
	if _searched == "":
		category = "all"
	_searched = text
	_book_scroll.scroll_vertical = 0
	refresh()


## Enter in the search box: the first thing found goes in the crafting area.
func _pick_first() -> void:
	var found := filtered(_craft.crafter, book_entries(_craft.crafter, _inventory, stations()), category, search.text)
	_leave_search()
	if not found.is_empty():
		choose(found[0].id)


## The keys do what they always do again.
func _leave_search() -> void:
	if search != null and search.has_focus():
		search.release_focus()


## Puts recipe `id` in the crafting area.
func choose(id: String) -> void:
	_leave_search()
	chosen = id
	if _message != null:
		_message.text = ""
	refresh()


## Asks the host to craft the recipe in the crafting area.
func craft_chosen() -> void:
	if _craft != null and holds_tool():
		_craft.request_mend(held)
	elif _craft != null and chosen != "":
		_craft.request_craft(chosen)


## True while a tool that wears is picked up: the crafting area then shows it and what mending it takes (S6-2).
func holds_tool() -> bool:
	return held >= 0 and _inventory.uses_left(held) >= 0


## The stations near the local player ("workbench"...).
func stations() -> Array:
	return CraftSync.stations_near(_craft.building, _body.global_position) if _craft != null and _body != null else []


## Redraws every slot, the crafting area and the recipe book.
func refresh() -> void:
	if not is_open():
		return
	if held >= 0 and _inventory.slot(held).is_empty():
		held = -1  # it moved away meanwhile
	back_slot.show_slot({"item": _inventory.bag, "count": 1} if _inventory.bag != "" else {}, _registry)
	back_slot.set_mark("")
	if _shown_bag != _inventory.bag:
		_shown_bag = _inventory.bag
		_say_back()
	for i in _slots.size():
		_slots[i].visible = i < _inventory.slot_count()
		_slots[i].show_slot(_inventory.slot(i), _registry, str(i + 1) if i < Inventory.HOTBAR_SIZE else "")
		_slots[i].set_mark("held" if i == held else "")
		if i == held and held_amount > 0:
			_slots[i].show_some(mini(held_amount, int(_inventory.slot(i).count)), int(_inventory.slot(i).count))
	if _craft != null:
		_refresh_crafting()


func _refresh_crafting() -> void:
	var near := stations()
	_station_label.text = station_line(near)
	var entries := book_entries(_craft.crafter, _inventory, near)
	for c: String in _category_buttons:
		var b: Button = _category_buttons[c]
		b.visible = c in ["all", "ready"] or entries.any(func(e: Dictionary) -> bool: return _craft.crafter.recipes[e.id].category == c)
		if c == category and not b.visible:
			category = "all"  # (its season is over)
	for c: String in _category_buttons:
		(_category_buttons[c] as Button).set_pressed_no_signal(c == category)
	entries = filtered(_craft.crafter, entries, category, search.text)
	for id: String in book_rows:
		(book_rows[id] as Button).visible = entries.any(func(e: Dictionary) -> bool: return e.id == id)
	_nothing.visible = entries.is_empty()
	for i in entries.size():
		var e: Dictionary = entries[i]
		var row: Button = book_rows[e.id]
		_book.move_child(row, i)
		row.text = row_text(_craft.crafter, e)
		row.modulate = Color.WHITE if e.ready else DIM
		row.button_pressed = false
		row.add_theme_color_override("font_color", HavenLook.TITLE if e.id == chosen else HavenLook.INK)
	# The crafting area.
	for c in _area_inputs.get_children():
		_area_inputs.remove_child(c)
		c.queue_free()
	var spells := holds_tool() and enchant != null
	_book_scroll.visible = not spells
	_category_row.visible = not spells
	search.visible = not spells
	_spells.visible = spells
	_book_title.text = Strings.t("enchant.title", {"points": points.call()}) if spells else Strings.t("ui.craft.book")
	_craft_button.text = Strings.t("tool.mend" if holds_tool() else "ui.craft.button")
	if holds_tool():
		_show_tool(near)
		return
	if chosen == "":
		_area_title.text = Strings.t("ui.craft.pick")
		_area_output.show_slot({}, _registry)
		_craft_button.disabled = true
		return
	var r: Dictionary = _craft.crafter.recipes[chosen]
	_area_title.text = _recipe_name(_craft.crafter, chosen) + \
		station_tag(r.station)
	for item: String in r.inputs:
		var s := SlotView.new(-1, false, SLOT_SIZE)
		s.show_slot({"item": item, "count": int(r.inputs[item])}, _registry)
		s.modulate = Color.WHITE if _inventory.count(item) >= int(r.inputs[item]) else Color(1, 0.6, 0.55, 0.8)
		_area_inputs.add_child(s)
	var out := _main_output(chosen)
	_area_output.show_slot({"item": out, "count": int(r.outputs[out])}, _registry)
	var why := _craft.crafter.can_craft(_inventory, chosen, near)
	_craft_button.disabled = why != ""
	_craft_button.tooltip_text = "" if why == "" else (Strings.t(NEEDS_STATION.get(r.station, "ui.craft.needs_workbench")) if why == "missing_station" else _error_text(why))


## The crafting area while a tool is picked up: what mending it takes, and the tool as good as new.
func _show_tool(near: Array) -> void:
	var tool := _inventory.slot(held)
	_area_title.text = _registry.display_name(tool.item) + ": " + SlotView.tool_line(tool, _registry)
	var why := CraftSync.why_not_mend(_inventory, held, near)
	var cost := _registry.mend_cost(tool.item)
	for item: String in cost:
		var s := SlotView.new(-1, false, SLOT_SIZE)
		s.show_slot({"item": item, "count": int(cost[item])}, _registry)
		s.modulate = Color.WHITE if _inventory.count(item) >= int(cost[item]) else Color(1, 0.6, 0.55, 0.8)
		_area_inputs.add_child(s)
	_area_output.show_slot({"item": tool.item, "count": 1}, _registry)
	_craft_button.disabled = why != ""
	_craft_button.tooltip_text = "" if why == "" else _error_text(why)
	var have := _inventory.enchantments(held)
	if not have.is_empty():
		_area_title.text += "\n" + Enchantments.line(have)
	for id: String in _spell_rows:
		var row: Button = _spell_rows[id]
		var price := Enchantments.next_cost(have, id)
		var not_now := EnchantSync.why_not(_inventory, held, id, points.call(), near.has("workbench") or Glades.inside(enchant.world_seed, _body.global_position))
		row.text = (Strings.t("enchant.row", {"name": Enchantments.name_of(id, int(have.get(id, 0)) + 1), "cost": price}) if price > 0 \
			else Strings.t("enchant.row_full", {"name": Enchantments.name_of(id, int(have.get(id, 0)))})) + "\n" + Enchantments.what_it_does(id)
		row.disabled = not_now != ""
		row.tooltip_text = "" if not_now == "" else _error_text(not_now)


## Strings for each crafting station (S4-5: the kiln).
const STATION_TAGS := {"workbench": "ui.craft.workbench_tag", "kiln": "ui.craft.kiln_tag", "hearth": "ui.craft.hearth_tag"}
const NEEDS_STATION := {"workbench": "ui.craft.needs_workbench", "kiln": "ui.craft.needs_kiln", "hearth": "ui.craft.needs_hearth"}


## The line saying which stations are near ("workbench", "kiln"; S4-5; "hearth"; S7-5).
static func station_line(near: Array) -> String:
	if near.has("hearth"):
		var others: Array = near.filter(func(s: String) -> bool: return s != "hearth")
		return Strings.t("ui.craft.at_hearth") if others.is_empty() else station_line(others) + " " + Strings.t("ui.craft.hearth_too")
	if near.has("workbench") and near.has("kiln"):
		return Strings.t("ui.craft.at_both")
	if near.has("kiln"):
		return Strings.t("ui.craft.at_kiln")
	return Strings.t("ui.craft.at_workbench" if near.has("workbench") else "ui.craft.no_workbench")


## "  (at a workbench)" or "  (at a kiln)" after a recipe's name; "" for one made by hand.
static func station_tag(station: String) -> String:
	return "" if station == "hand" else "  " + Strings.t(STATION_TAGS.get(station, "ui.craft.workbench_tag"))


## A recipe book line: its name (and "at a workbench"), then what it takes, or what is still missing.
static func row_text(crafter: Crafter, e: Dictionary) -> String:
	var r: Dictionary = crafter.recipes[e.id]
	var reg := crafter.registry
	var head := _recipe_name(crafter, e.id)
	head += station_tag(r.station)
	var list := func(items: Dictionary) -> String:
		return ", ".join(items.keys().map(func(item: String) -> String:
			return "%d %s" % [int(items[item]), reg.display_name(item)]))
	if e.ready or (e.missing as Dictionary).is_empty():
		var line := Strings.t("ui.craft.needs", {"items": list.call(r.inputs)})
		if e.error == "missing_station":
			line = Strings.t(NEEDS_STATION.get(r.station, "ui.craft.needs_workbench"))
		elif e.error == "no_space":
			line = Strings.t("craft.error.no_space")
		if Meals.is_food((r.outputs as Dictionary).keys()[0]):
			head += "\n" + Meals.line((r.outputs as Dictionary).keys()[0])
		return head + "\n" + line
	return head + "\n" + Strings.t("ui.craft.still_needs", {"items": list.call(e.missing)})


func _process(delta: float) -> void:
	if not is_open() or _craft == null:
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_SECONDS
		_refresh_crafting()  # the player may have walked to or away from a workbench


## Keys are heard here before any control can take them (Tab would otherwise move focus around
## instead of closing the screen), except while someone is typing in a text box.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if search != null and search.has_focus():
		if event.keycode == KEY_ESCAPE:  # (first out of the search, then out of the screen)
			search.text = ""
			_searched = ""
			_leave_search()
			refresh()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode != KEY_TAB:
			return
	elif _typing_in_text():
		return
	var key: int = event.physical_keycode
	var toggle := key == KEY_TAB or key == KEY_I or (key == KEY_E and is_open())
	if key == KEY_C and _craft != null:
		if is_open():
			set_open(false)
		else:
			open_crafting()
		get_viewport().set_input_as_handled()
	elif toggle or (is_open() and event.keycode == KEY_ESCAPE):
		set_open(not is_open() if toggle else false)
		get_viewport().set_input_as_handled()


func _on_craft_finished(recipe_id: String, error: String) -> void:
	var r: Dictionary = _craft.crafter.recipes.get(recipe_id, {})
	if _message == null:
		return
	if error == "" and not r.is_empty():
		var made := ", ".join(r.outputs.keys().map(func(item: String) -> String:
			return "%d %s" % [int(r.outputs[item]), _registry.display_name(item)]))
		_message.text = Strings.t("ui.craft.made", {"items": made})
	else:
		_message.text = _error_text(error)
	refresh()


func _on_enchant_finished(item: String, id: String, rank: int, error: String, gift: bool) -> void:
	if _message != null:
		var params := {"tool": _registry.display_name(item), "name": Enchantments.name_of(id, rank)}
		_message.text = _error_text(error) if error != "" else Strings.t("enchant.gift" if gift else "enchant.done", params)
	refresh()


func _on_mend_finished(item: String, error: String) -> void:
	if _message != null:
		_message.text = Strings.t("tool.mended", {"tool": _registry.display_name(item)}) if error == "" else _error_text(error)
	refresh()


func _main_output(id: String) -> String:
	return str((_craft.crafter.recipes[id].outputs as Dictionary).keys()[0])


static func _recipe_name(crafter: Crafter, id: String) -> String:
	var outs: Dictionary = crafter.recipes[id].outputs
	var item: String = outs.keys()[0]
	var n := int(outs[item])
	return crafter.registry.display_name(item) if n == 1 else "%d %s" % [n, crafter.registry.display_name(item)]


static func _error_text(code: String) -> String:
	return Strings.t(ERROR_KEYS.get(code, "craft.error.malformed"))


func _title(key: String) -> Label:
	var l := Label.new()
	l.text = Strings.t(key)
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", HavenLook.TITLE)
	return l


## True while a text box (chat, a name) has the keyboard.
func _typing_in_text() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused is LineEdit or focused is TextEdit
