class_name SlotView
extends PanelContainer
## One inventory slot on screen: the item's picture (ItemIcons) and count, with its name as a tooltip
## (an item without a picture shows its name instead).
## Click it, or drag it onto another SlotView; the owner (InventoryScreen) decides what that means.

## Left click on this slot.
signal clicked(index: int)
## S7-21: right click on this slot; `half`: with Shift.
signal right_clicked(index: int, half: bool)
## A slot was dragged from `from` and dropped on this one (`to`).
signal dropped(from: int, to: int)

const SIZE := Vector2(80, 76)
const ICON_SIZE := Vector2(44, 44)

## The inventory slot this shows.
var index := 0
## Whether this slot may be dragged and dropped on (the HUD hotbar may not).
var interactive := true
## The item's picture; hidden while the slot is empty.
var icon: TextureRect
var _label: Label
var _item := ""
## How much of its uses the tool here has left (S6-2: a bar under it), or -1 for no bar.
var left := -1.0
var enchanted := false


func _init(p_index: int = 0, p_interactive: bool = true, p_size: Vector2 = SIZE) -> void:
	index = p_index
	interactive = p_interactive
	custom_minimum_size = p_size
	set_mark("")
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	icon = TextureRect.new()
	icon.custom_minimum_size = ICON_SIZE * minf(p_size.y / SIZE.y, 1.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.visible = false
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(icon)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(p_size.x - 8, 0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", HavenLook.CREAM)
	stack.add_child(_label)


## Shows `slot` ({} or {item, count}). `key`: a number key to show in the corner, or "" for none.
func show_slot(slot: Dictionary, registry: ItemRegistry, key: String = "") -> void:
	_item = str(slot.get("item", ""))
	var tex := ItemIcons.icon_for(_item, registry)
	icon.texture = tex
	icon.visible = tex != null
	_label.text = text_for(slot, registry, key, tex != null)
	tooltip_text = registry.display_name(_item) if _item != "" else ""
	var uses := registry.uses(_item)
	left = 1.0 - float(slot.get("wear", 0)) / uses if uses > 0 and slot.has("wear") else -1.0
	if uses > 0 and slot.get("ench", {}).has("everlasting"):
		tooltip_text += "\n" + Strings.t("tool.never")
	elif uses > 0:
		tooltip_text += "\n" + tool_line(slot, registry)
	enchanted = slot.has("ench")
	if enchanted:
		tooltip_text += "\n" + Enchantments.line(slot.ench)
	queue_redraw()
	if Meals.can_eat(_item):
		tooltip_text += "\n" + Meals.line(_item)
		if Meals.seconds(_item, "warm") > 0.0:
			tooltip_text += "\n" + Strings.t("meal.warm_means")
	var tip := "item.tip." + _item
	if Strings.has(tip):  # what it does, for things that do not show it by themselves
		tooltip_text += "\n" + Strings.t(tip)


## "120 of 320 uses left", or that it is worn out.
static func tool_line(slot: Dictionary, registry: ItemRegistry) -> String:
	if slot.get("ench", {}).has("everlasting"):
		return Strings.t("tool.never")
	var uses := registry.uses(str(slot.item))
	var now := uses - int(slot.get("wear", 0))
	return Strings.t("tool.uses", {"left": now, "uses": uses}) if now > 0 else Strings.t("tool.worn_out_short")


func _draw() -> void:
	if enchanted:  # a little star in the corner
		var c := Vector2(size.x - 11, 11)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(2, -2), c + Vector2(7, 0), c + Vector2(2, 2),
			c + Vector2(0, 7), c + Vector2(-2, 2), c + Vector2(-7, 0), c + Vector2(-2, -2)]), Color(0.78, 0.68, 1.0))
	if left < 0.0:
		return
	var bar := Rect2(8, size.y - 5, size.x - 16, 3)
	draw_rect(bar, Color(0, 0, 0, 0.7))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * left, 3)), Color(0.85, 0.2, 0.12).lerp(Color(0.4, 0.85, 0.3), left))


## What a slot's label says: "[key]  count" under a picture, "[key]  name\ncount" without one, or
## just the key when empty.
static func text_for(slot: Dictionary, registry: ItemRegistry, key: String = "", has_icon: bool = false) -> String:
	var prefix := key + "  " if key != "" else ""
	if slot.is_empty():
		return key
	if has_icon:
		return "%s%d" % [prefix, int(slot["count"])]
	return "%s%s\n%d" % [prefix, registry.display_name(str(slot.item)), int(slot["count"])]


## Highlight: "selected" (hotbar choice), "held" (picked up in the inventory screen) or "".
func set_mark(mark: String) -> void:
	add_theme_stylebox_override("panel", HavenLook.slot(mark))


func _gui_input(event: InputEvent) -> void:
	if interactive and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(index)
		accept_event()
	elif interactive and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		right_clicked.emit(index, event.shift_pressed)
		accept_event()


## "3 of 40": that only `amount` of the `count` here are picked up.
func show_some(amount: int, count: int) -> void:
	_label.text = Strings.t("ui.inventory.some", {"n": amount, "count": count})


## S7-21: what a right click on slot `index` does while `amount` (0: all) of slot `held` (-1: nothing) are picked up: picks up one
## (or `half`), one more of the same, or puts one down. `here`, `from`: what is in the two slots. Returns [held, amount, how many go to `index`].
static func right_click(held: int, amount: int, index: int, here: Dictionary, from: Dictionary, half: bool, registry: ItemRegistry) -> Array:
	var count := int(here.get("count", 0))
	if held < 0:
		return [-1, 0, 0] if count == 0 else [index, ceili(count / 2.0) if half else 1, 0]
	if held == index:
		return [held, 0 if amount == 0 or amount + 1 >= count else amount + 1, 0]
	if not takes(here, from, registry):
		return [held, amount, 0]
	if amount == 1 or int(from.count) == 1:
		return [-1, 0, 1]
	return [held, maxi(amount - 1, 0), 1]


## True if some of `from` can go where `here` is without swapping.
static func takes(here: Dictionary, from: Dictionary, registry: ItemRegistry) -> bool:
	return not from.is_empty() and (here.is_empty() or (here.item == from.item and int(here.count) < registry.max_stack(here.item)))


func _get_drag_data(_at: Vector2) -> Variant:
	if not interactive or _item == "":
		return null
	if icon.texture != null:
		var pic := TextureRect.new()
		pic.texture = icon.texture
		pic.size = ICON_SIZE
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		set_drag_preview(pic)
	else:
		var preview := Label.new()
		preview.text = _label.text
		set_drag_preview(preview)
	return {"slot_from": index}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return interactive and data is Dictionary and (data as Dictionary).has("slot_from")


func _drop_data(_at: Vector2, data: Variant) -> void:
	dropped.emit(int(data.slot_from), index)
