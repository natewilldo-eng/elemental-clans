class_name GrowthPanel
extends CanvasLayer
## S9-5: the board in a village's square: what the village would like to build next, what has been brought for it, and
## buttons to give some of what is still missing (VillageSync). E or Esc closes.

var _villages: VillageSync
var _registry: ItemRegistry
var _pack: Inventory
var _root: ColorRect
var _title: Label
var _steps: HBoxContainer
var _wish: Label
var _about: Label
var _list: VBoxContainer
var _told: Label
var _id := ""


func setup(villages: VillageSync, registry: ItemRegistry, pack: Inventory) -> void:
	_villages = villages
	_registry = registry
	_pack = pack
	villages.growth_changed.connect(func(id: String) -> void:
		if id == _id:
			refresh())
	villages.brought.connect(_on_brought)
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
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	_title = _text(column, "", 24, HavenLook.TITLE)
	_steps = HBoxContainer.new()
	_steps.add_theme_constant_override("separation", 14)
	column.add_child(_steps)
	_wish = _text(column, "", 20, HavenLook.INK)
	_about = _text(column, "", 16, HavenLook.INK)
	for l: Label in [_wish, _about]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(620, 0)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	column.add_child(_list)
	_told = _text(column, " ", 16, HavenLook.WARN)
	_text(column, Strings.t("ui.growth.hint"), 14, HavenLook.FAINT)


func _text(parent: Control, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func is_open() -> bool:
	return _root.visible


## Opens it for village `id`.
func open_for(id: String) -> void:
	if _villages.growth(id).is_empty() or not _villages.awake.has(id):
		return
	_id = id
	_told.text = " "
	set_open(true)
	refresh()


## Shows the board as it stands.
func refresh() -> void:
	if _root == null or not is_open():
		return
	var g := _villages.growth(_id)
	var all := VillageGrowth.steps()
	_title.text = Strings.t("ui.growth.title", {"village": _villages.name_of(_id)})
	for box: Control in [_steps, _list]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	for i in all.size():
		var mark := "✓ " if i < g.n else ""
		_text(_steps, mark + Strings.t("growth.%s.name" % all[i].id), 14, HavenLook.INK if i < g.n else (HavenLook.TITLE if i == g.n else HavenLook.FAINT))
	if g.n >= all.size():
		_wish.text = Strings.t("ui.growth.all_done")
		_about.text = ""
		return
	var what := Strings.t("growth.%s.name" % all[g.n].id)
	if g.site >= 0:
		_wish.text = Strings.t("ui.growth.building", {"what": what})
		_about.text = ""
		return
	if not g.open:
		_wish.text = Strings.t("ui.growth.resting")
		_about.text = ""
		return
	_wish.text = Strings.t("ui.growth.wish", {"what": what})
	_about.text = Strings.t("growth.%s.about" % all[g.n].id) + " " + Strings.t("ui.growth.intro")
	var needs := VillageGrowth.needs(g.n)
	for item: String in needs:
		_list.add_child(_row(item, int(g.given.get(item, 0)), needs[item]))


func _row(item: String, given: int, need: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var slot := PanelContainer.new()
	slot.add_theme_stylebox_override("panel", HavenLook.slot(""))
	row.add_child(slot)
	var picture := TextureRect.new()
	picture.texture = ItemIcons.icon_for(item, _registry)
	picture.custom_minimum_size = Vector2(40, 40)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	slot.add_child(picture)
	var words := VBoxContainer.new()
	words.custom_minimum_size = Vector2(180, 0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	_text(words, _registry.display_name(item), 18, HavenLook.INK)
	var have := _pack.count(item)
	_text(words, Strings.t("ui.growth.there") if given >= need else Strings.t("ui.growth.have", {"count": have}), 13, HavenLook.FAINT)
	var bar := ProgressBar.new()
	bar.max_value = need
	bar.value = given
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(150, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var count := _text(row, Strings.t("ui.growth.count", {"given": given, "need": need}), 16, HavenLook.INK)
	count.custom_minimum_size = Vector2(80, 0)
	var most := mini(have, need - given)
	for all: bool in [false, true]:
		var n := maxi(most, 1) if all else 1
		var give := Button.new()
		give.text = Strings.t("ui.growth.all", {"count": most}) if all and most > 1 else Strings.t("ui.growth.one")
		give.visible = most > 1 or not all
		give.custom_minimum_size = Vector2(90, 0)
		give.focus_mode = Control.FOCUS_NONE
		give.disabled = most < 1
		give.pressed.connect(func() -> void: _villages.request_bring(_id, item, n))
		row.add_child(give)
	return row


func _on_brought(why: String) -> void:
	if is_open():
		_told.text = Strings.t(VillageSync.REFUSED[why] if why != "" else "growth.thanks")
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
			and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_E):
		set_open(false)
		get_viewport().set_input_as_handled()
