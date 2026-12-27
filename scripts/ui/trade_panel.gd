class_name TradePanel
extends CanvasLayer
## S8-1: swapping with somebody of a village (TradeSync): what they want, what they give for it, and how often today. R, E or
## Esc closes.

var _trades: TradeSync
var _registry: ItemRegistry
var _pack: Inventory
var _root: ColorRect
var _title: Label
var _list: VBoxContainer
var _told: Label
var _key := ""


func setup(trades: TradeSync, registry: ItemRegistry, pack: Inventory) -> void:
	_trades = trades
	_registry = registry
	_pack = pack
	trades.changed.connect(refresh)
	trades.answered.connect(_on_answered)
	pack.changed.connect(refresh)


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
	HavenLook.dress(panel, 22)
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	_title = _text(column, "", 24, HavenLook.TITLE)
	_text(column, Strings.t("ui.trade.intro"), 16, HavenLook.INK)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	column.add_child(_list)
	_told = _text(column, "", 16, HavenLook.WARN)
	_text(column, Strings.t("ui.trade.hint"), 14, HavenLook.FAINT)


func _text(parent: Control, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func is_open() -> bool:
	return _root.visible


## Opens it for resident `key`, if they have anything to swap.
func open_for(key: String) -> void:
	if _trades.offers_of(key).is_empty() or _trades.closed(key):
		return
	_key = key
	_told.text = " "
	var npc: Dictionary = _trades.villages.npcs.residents[key].npc
	_title.text = Strings.t("ui.trade.title", {"name": npc.display_name, "role": npc.role})
	set_open(true)
	refresh()


## Shows the offers as they stand.
func refresh() -> void:
	if _root == null or not is_open():
		return
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var offers := _trades.offers_of(_key)
	for i in offers.size():
		_list.add_child(_row(offers[i], i))


func _row(o: Dictionary, i: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var have := _pack.count(o.want)
	_thing(row, o.want, o.want_count, Strings.t("ui.trade.have", {"count": have}))
	_text(row, Strings.t("ui.trade.for"), 16, HavenLook.FAINT)
	_thing(row, o.give, o.give_count, Meals.line(o.give) if Meals.can_eat(o.give) else "")
	var swap := Button.new()
	swap.text = Strings.t("ui.trade.swap" if o.left > 0 else "ui.trade.tomorrow", {"left": o.left})
	swap.custom_minimum_size = Vector2(170, 0)
	swap.focus_mode = Control.FOCUS_NONE
	swap.disabled = o.left <= 0 or have < o.want_count
	swap.pressed.connect(func() -> void: _trades.request_swap(_key, i))
	row.add_child(swap)
	return row


## Picture, count and name of a thing, with a small line under it.
func _thing(row: Control, item: String, count: int, under: String) -> void:
	var slot := PanelContainer.new()
	slot.add_theme_stylebox_override("panel", HavenLook.slot(""))
	row.add_child(slot)
	var picture := TextureRect.new()
	picture.texture = ItemIcons.icon_for(item, _registry)
	picture.custom_minimum_size = Vector2(44, 44)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	slot.add_child(picture)
	var words := VBoxContainer.new()
	words.custom_minimum_size = Vector2(190, 0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	_text(words, Strings.t("village.items", {"count": count, "item": _registry.display_name(item)}), 18, HavenLook.INK)
	if under != "":
		var small := _text(words, under, 13, HavenLook.FAINT)
		small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _on_answered(why: String) -> void:
	if is_open():
		_told.text = Strings.t(TradeSync.REFUSED[why] if why != "" else "trade.done")
		_told.add_theme_color_override("font_color", HavenLook.WARN if why != "" else HavenLook.TITLE)


func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if is_open() and event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ESCAPE or event.physical_keycode in [KEY_E, KEY_R]):
		set_open(false)
		get_viewport().set_input_as_handled()
