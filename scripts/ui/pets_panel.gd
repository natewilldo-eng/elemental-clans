class_name PetsPanel
extends CanvasLayer
## Press P to open your Pets panel (P or Esc closes it). It lists the pets you look after (at most
## PetSync.MAX_OWNED) with their name, species and state, and lets you tell each one to follow, stay
## or live at home (S23-1: at most PetSync.MAX_ACTIVE come along), rename it, give it to another player, or release it (asked twice). It also opens by itself to name a pet you just
## tamed, and to show a pet another player offers you. Every command goes to the host
## (PetSync.request_command), which checks it.

const REFRESH_SECONDS := 0.5

var _sync: PetSync
## S6-5: how each pet is looked after (null: not shown).
var care: PetCareSync
var _root: Control
var _rows: VBoxContainer
var _scroll: ScrollContainer
var _count: Label
var _name_box: HBoxContainer
var _name_label: Label
var _name_edit: LineEdit
var _give_box: VBoxContainer
var _release_box: VBoxContainer
var _offer_box: HBoxContainer
var _offer_label: Label
var _naming_id := ""
var _offer_id := ""
var _refresh_left := 0.0
var _shown := ""  # what the rows show now, so they are only rebuilt when something changed


func setup(sync: PetSync) -> void:
	_sync = sync


func _ready() -> void:
	layer = 5
	add_to_group(&"ui_panel")
	_root = ColorRect.new()
	(_root as ColorRect).color = Color(0, 0, 0, 0.35)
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
	column.custom_minimum_size = Vector2(640, 0)
	margin.add_child(column)

	var head := HBoxContainer.new()
	column.add_child(head)
	var title := Label.new()
	title.text = Strings.t("ui.pets.title")
	title.add_theme_font_size_override("font_size", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_count = Label.new()
	head.add_child(_count)

	_offer_box = HBoxContainer.new()
	_offer_box.add_theme_constant_override("separation", 10)
	_offer_box.visible = false
	column.add_child(_offer_box)
	_offer_label = Label.new()
	_offer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_offer_label.custom_minimum_size = Vector2(300, 0)
	_offer_box.add_child(_offer_label)
	_offer_box.add_child(_button("ui.pets.accept", func() -> void: _answer_offer(true)))
	_offer_box.add_child(_button("ui.pets.decline", func() -> void: _answer_offer(false)))

	_name_box = HBoxContainer.new()
	_name_box.add_theme_constant_override("separation", 10)
	_name_box.visible = false
	column.add_child(_name_box)
	_name_label = Label.new()
	_name_box.add_child(_name_label)
	_name_edit = LineEdit.new()
	_name_edit.max_length = PetNames.MAX_LENGTH
	_name_edit.custom_minimum_size = Vector2(200, 0)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _save_name())
	_name_box.add_child(_name_edit)
	_name_box.add_child(_button("ui.pets.save_name", _save_name))

	_give_box = VBoxContainer.new()
	_give_box.visible = false
	column.add_child(_give_box)
	_release_box = VBoxContainer.new()
	_release_box.visible = false
	column.add_child(_release_box)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	_rows.minimum_size_changed.connect(_fit)
	_scroll.add_child(_rows)
	var hint := Label.new()
	hint.text = Strings.t("ui.pets.hint")
	hint.modulate = Color(1, 1, 1, 0.6)
	column.add_child(hint)

	_sync.name_wanted.connect(open_naming)
	_sync.offer_received.connect(show_offer)


## As tall as the pets need, up to what the window has room for.
func _fit() -> void:
	_scroll.custom_minimum_size.y = minf(_rows.get_combined_minimum_size().y, maxf(_root.size.y - 260.0, 160.0))


func is_open() -> bool:
	return _root.visible


## Opens or closes the panel (closing any other panel, and freeing the mouse while open).
func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	_root.visible = open
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_shown = ""
		refresh()
	else:
		_name_box.visible = false
		_give_box.visible = false
		_release_box.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Opens the panel asking for pet `id`'s name (after taming it, or Rename).
func open_naming(id: String) -> void:
	var p: PetSync.Pet = _sync.pet(id)
	if p == null:
		return
	set_open(true)
	_naming_id = id
	_give_box.visible = false
	_release_box.visible = false
	_name_label.text = Strings.t("ui.pets.name_prompt")
	_name_edit.text = p.pet_name
	_name_box.visible = true
	_name_edit.grab_focus()
	_name_edit.select_all()


## Shows another player's offer of pet `id`.
func show_offer(id: String, from_name: String) -> void:
	var p: PetSync.Pet = _sync.pet(id)
	if p == null:
		return
	set_open(true)
	_offer_id = id
	_offer_label.text = Strings.t("ui.pets.offer", {"player": from_name, "name": p.pet_name,
		"species": Strings.t(p.species.name_key)})
	_offer_box.visible = true


## The pets the local player looks after, as the rows show them.
func my_pets() -> Array:
	return _sync.pets.values().filter(func(p: PetSync.Pet) -> bool: return _sync.is_mine(p))


## Rebuilds the rows if anything about your pets changed.
func refresh() -> void:
	if not is_open():
		return
	var mine := my_pets()
	var key := ";".join(mine.map(func(p: PetSync.Pet) -> String:
		return "%s|%s|%s|%s|%s" % [p.id, p.pet_name, p.state, p.sitting, care.shown.get(p.id, []) if care != null else []]))
	_count.text = Strings.t("ui.pets.count", {"count": mine.size(), "max": PetSync.MAX_OWNED})
	var along := mine.filter(func(p: PetSync.Pet) -> bool: return p.state != "home")
	var at_home := mine.filter(func(p: PetSync.Pet) -> bool: return p.state == "home")
	if key == _shown:
		return
	_shown = key
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	if mine.is_empty():
		var none := Label.new()
		none.text = Strings.t("ui.pets.none")
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.custom_minimum_size = Vector2(520, 0)
		_rows.add_child(none)
	else:
		_rows.add_child(_part(Strings.t("ui.pets.along", {"count": along.size(), "max": PetSync.MAX_ACTIVE})))
	for p: PetSync.Pet in along + at_home:
		if not at_home.is_empty() and p == at_home[0]:
			_rows.add_child(_part(Strings.t("ui.pets.at_home", {"count": at_home.size()})))
		_rows.add_child(_make_row(p))
		if care != null and care.shown.has(p.id):
			_rows.add_child(_make_care(p, care.shown[p.id]))
		var able := "pet.can.%s" % p.species.id
		if Strings.has(able) and p.state != "home":  # S11-5: what it can do
			var what := Label.new()
			what.text = Strings.t(able)
			what.modulate = Color(1, 1, 1, 0.75)
			_rows.add_child(what)


func _part(words: String) -> Label:
	var l := Label.new()
	l.text = words
	l.modulate = Color(1.0, 0.86, 0.6)
	l.add_theme_font_size_override("font_size", 18)
	return l


## The words for a pet's state on its row.
static func state_text(state: String, sitting: bool) -> String:
	if state == "following" and sitting:
		return Strings.t("ui.pets.state.sitting")
	var key := "ui.pets.state." + state
	return Strings.t(key) if Strings.has(key) else state


func _make_row(p: PetSync.Pet) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.custom_minimum_size = Vector2(230, 0)
	label.text = Strings.t("ui.pets.row", {"name": p.pet_name, "species": Strings.t(p.species.name_key),
		"state": state_text(p.state, p.sitting)})
	row.add_child(label)
	var id := p.id
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if p.state == "home":
		row.add_child(_button("ui.pets.take", func() -> void: _sync.request_command(id, "follow")))
	else:
		row.add_child(_button("ui.pets.follow", func() -> void: _sync.request_command(id, "follow")))
		row.add_child(_button("ui.pets.stay", func() -> void: _sync.request_command(id, "stay")))
		row.add_child(_button("ui.pets.home", func() -> void: _sync.request_command(id, "home")))
	row.add_child(_button("ui.pets.rename", func() -> void: open_naming(id)))
	row.add_child(_button("ui.pets.give", func() -> void: _open_give(id)))
	row.add_child(_button("ui.pets.release", func() -> void: open_release(id)))
	return row


## S6-5: under a pet's row: how it is (three bars), how close you are, and what it wears, to take off.
func _make_care(p: PetSync.Pet, shown: Array) -> Control:
	var line := HBoxContainer.new()
	line.name = "Care_" + p.id
	line.add_theme_constant_override("separation", 8)
	for i in 3:
		var label := Label.new()
		label.text = Strings.t(["ui.pets.food", "ui.pets.company", "ui.pets.coat"][i])
		label.modulate = Color(1, 1, 1, 0.8)
		line.add_child(label)
		var bar := ProgressBar.new()
		bar.max_value = 5
		bar.value = int(shown[i])
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(56, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.45, 0.72, 0.4) if int(shown[i]) > 2 else Color(0.92, 0.66, 0.3)
		fill.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("fill", fill)
		line.add_child(bar)
	var bond := Label.new()
	bond.text = _bond_name(int(shown[4]))
	bond.modulate = Color(1.0, 0.86, 0.6)
	line.add_child(bond)
	var id := p.id
	for i in 2:
		if shown[5 + i] == "":
			continue
		var slot: String = PetCare.SLOTS[i]
		var off := _button("ui.pets.take_off", func() -> void: care.request(id, "undress", slot))
		off.text = Strings.t("ui.pets.take_off", {"item": care.building.registry.display_name(shown[5 + i])})
		line.add_child(off)
	return line


static func _bond_name(level: int) -> String:
	var key := "ui.pets.bond.%d" % level
	return Strings.t(key)


## Asks whether to really release pet `id`, saying where it will be.
func open_release(id: String) -> void:
	var p: PetSync.Pet = _sync.pet(id)
	if p == null:
		return
	_name_box.visible = false
	_give_box.visible = false
	for c in _release_box.get_children():
		c.free()
	var label := Label.new()
	# (Pets won over in the wild keep their spot's key as their ID, on every peer.)
	label.text = Strings.t("ui.pets.release_ask" if WildSpawner.is_valid_key(id) else "ui.pets.release_ask_meadow", {"name": p.pet_name})
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(520, 0)
	_release_box.add_child(label)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	_release_box.add_child(line)
	var keep := _button("ui.pets.release_no", func() -> void: _release_box.visible = false)
	keep.text = Strings.t("ui.pets.release_no", {"name": p.pet_name})
	line.add_child(keep)
	line.add_child(_button("ui.pets.release_yes", func() -> void:
		_sync.request_command(id, "release")
		_release_box.visible = false))
	_release_box.visible = true


func _open_give(id: String) -> void:
	var p: PetSync.Pet = _sync.pet(id)
	if p == null:
		return
	_name_box.visible = false
	_release_box.visible = false
	for c in _give_box.get_children():
		c.queue_free()
	var label := Label.new()
	_give_box.add_child(label)
	var others := _sync.other_players()
	label.text = Strings.t("ui.pets.give_to", {"name": p.pet_name}) if not others.is_empty() else Strings.t("ui.pets.nobody")
	var line := HBoxContainer.new()
	_give_box.add_child(line)
	for e: Array in others:
		var peer: int = e[0]
		var b := Button.new()
		b.text = e[1]
		b.pressed.connect(func() -> void:
			_sync.request_command(id, "give", str(peer))
			_give_box.visible = false)
		line.add_child(b)
	_give_box.visible = true


func _save_name() -> void:
	if _naming_id != "":
		_sync.request_command(_naming_id, "rename", _name_edit.text)
	_name_box.visible = false
	_naming_id = ""
	_shown = ""


func _answer_offer(yes: bool) -> void:
	if _offer_id != "":
		_sync.request_command(_offer_id, "accept" if yes else "decline")
	_offer_box.visible = false
	_offer_id = ""


func _button(key: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = Strings.t(key)
	b.pressed.connect(on_press)
	return b


func _process(delta: float) -> void:
	if not is_open():
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_SECONDS
		refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if _name_edit.has_focus():
		return  # typing a name: P is a letter
	if event.physical_keycode == KEY_P or (is_open() and event.keycode == KEY_ESCAPE):
		set_open(not is_open() if event.physical_keycode == KEY_P else false)
		get_viewport().set_input_as_handled()
