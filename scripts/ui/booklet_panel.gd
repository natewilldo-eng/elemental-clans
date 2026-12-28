class_name BookletPanel
extends CanvasLayer
## S6-1: press B for your booklet (B or Esc closes it): your level, and pages for the places you have found, the
## creatures you have befriended, what has been mended, the things you have made, and badges. Places and mended things
## not found yet are not even hinted at (nor how many there are): they stay a surprise, also when new ones are added to
## the game. The host keeps it (BookletSync).

## S12-5: answers to what players ask most (data/howto.json).
const HOWTO := "howto"
const HOWTO_PATH := "res://data/howto.json"
const PAGES: Array[String] = ["places", "creatures", "mended", "made", "badges", HOWTO]
## A page more, once somebody has begun a trail (S6-4).
const TRAILS := "trails"
## And one for the towns, once there is one (S18-7).
const TOWN := "town"
const INK := Color(0.25, 0.18, 0.11)
const FAINT := Color(0.25, 0.18, 0.11, 0.5)
const GOLD := Color(0.72, 0.47, 0.1)
const PAPER := Color(0.93, 0.87, 0.73)
const CARD := Vector2(300, 58)

var page := "places"
## The scavenger trails. Unset: no page for them.
var trails: TrailSync
## The towns players have made of old cities. Unset: no page for them.
var towns: TownSync

var _asked := -1  # the question that is open
static var _howto: Array = []

var _sync: BookletSync
var _registry: ItemRegistry
var _crafter: Crafter
var _root: ColorRect
var _level: Label
var _bar: ProgressBar
var _next: Label
var _tabs: Dictionary = {}
var _intro: Label
var _grid: GridContainer
var _scroll: ScrollContainer


func setup(sync: BookletSync, registry: ItemRegistry, crafter: Crafter) -> void:
	_sync = sync
	_registry = registry
	_crafter = crafter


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
	var style := _flat(PAPER, 6, 22)
	style.border_color = Color(0.45, 0.29, 0.17)  # a leather cover
	style.set_border_width_all(7)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	_level = VersesPanel._label("", 25, INK)
	column.add_child(_level)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 12)
	_bar.add_theme_stylebox_override("background", _flat(Color(0.78, 0.7, 0.54), 5, 0))
	_bar.add_theme_stylebox_override("fill", _flat(GOLD, 5, 0))
	column.add_child(_bar)
	_next = VersesPanel._label("", 15, INK)
	column.add_child(_next)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	column.add_child(tabs)
	for p: String in PAGES + [TRAILS, TOWN]:
		var b := Button.new()
		b.text = _named("booklet.page.", p)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(84, 34)
		b.pressed.connect(show_page.bind(p))
		tabs.add_child(b)
		_tabs[p] = b
	_intro = VersesPanel._label("", 16, INK)
	column.add_child(_intro)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(626, 330)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_scroll.add_child(_grid)
	column.add_child(VersesPanel._label(Strings.t("booklet.hint"), 14, FAINT))
	_sync.changed.connect(refresh)
	if trails != null:
		trails.changed.connect(refresh)
	if towns != null:
		towns.changed.connect(refresh)


func is_open() -> bool:
	return _root.visible


## Opens or closes the booklet (closing any other panel, and freeing the mouse while open).
func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	refresh()


func show_page(p: String) -> void:
	page = p
	_scroll.scroll_vertical = 0
	refresh()


## Shows the booklet as it is now.
func refresh() -> void:
	if not is_open():
		return
	var mine := _sync.mine
	var points := Booklet.xp(mine)
	var level := Booklet.level_at(points)
	_level.text = Strings.t("booklet.level", {"level": level, "title": Booklet.title(level)})
	var top := level >= int(Booklet.data().levels.max)
	_bar.min_value = 0
	_bar.max_value = maxi(Booklet.xp_for(level + 1) - Booklet.xp_for(level), 1)
	_bar.value = _bar.max_value if top else float(points - Booklet.xp_for(level))
	_next.text = Strings.t("booklet.top") if top else Strings.t("booklet.next", {"left": Booklet.xp_for(level + 1) - points, "level": level + 1})
	_next.text += "   " + Strings.t("booklet.points", {"points": Booklet.points(mine)})
	(_tabs[TRAILS] as Button).visible = trails != null and not trails.states.is_empty()
	(_tabs[TOWN] as Button).visible = towns != null and not towns.towns.is_empty()
	for p: String in _tabs:
		var b: Button = _tabs[p]
		var on := p == page
		for state: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, _flat(Color(0.45, 0.29, 0.17) if on else Color(0.82, 0.74, 0.57), 5, 4))
		for c: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(c, PAPER if on else INK)
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_grid.columns = 8 if page == "made" else 1 if page in [TRAILS, HOWTO, TOWN] else 2
	match page:
		HOWTO:
			_intro.text = Strings.t("booklet.howto")
			for i in howto().size():
				_grid.add_child(_question(i))
		TOWN:
			_intro.text = Strings.t("booklet.town")
			for id: String in (towns.towns if towns != null else {}):
				_town(towns.page(id))
		TRAILS:
			_intro.text = Strings.t("booklet.trails", {"count": Booklet.amount(mine, "trails")})
			for t in trails.begun():
				var card := _card(t.name, Strings.t("booklet.trail_done") if t.done else str(t.clue), true)
				card.custom_minimum_size.x = CARD.x * 2 + 8
				_grid.add_child(card)
		"places":
			_intro.text = Strings.t("booklet.places", {"count": Booklet.amount(mine, "places")})
			_entries("kinds", func(k: String) -> String: return Strings.t(k))
		"creatures":
			_intro.text = Strings.t("booklet.creatures")
			_entries("friends", func(k: String) -> String: return _named("pet.species.", k), true)
		"mended":
			_intro.text = Strings.t("booklet.mended", {"count": Booklet.amount(mine, "mended"), "folk": Booklet.amount(mine, "folk")})
			_entries("mends", func(k: String) -> String: return _named("booklet.mend.", k))
		"made":
			var all := makeable(_crafter)
			var made: Array = (mine.sets.made as Array).filter(func(item: String) -> bool: return item in all)
			_intro.text = Strings.t("booklet.made", {"count": made.size(), "total": all.size(),
				"placed": Booklet.amount(mine, "placed"), "dug": Booklet.amount(mine, "dug")})
			for item in all:
				_grid.add_child(_picture(item, made.has(item)))
		"badges":
			var won := Booklet.badges(mine)
			_intro.text = Strings.t("booklet.badges", {"count": won.size(), "total": (Booklet.data().badges as Array).filter(func(b: Dictionary) -> bool: return won.has(b.id) or not b.get("secret", false)).size()})
			for b: Dictionary in Booklet.data().badges:
				if b.get("secret", false) and not won.has(b.id):
					continue  # (it would give away that there is something to find)
				var how := _named("booklet.how.", str(b.fact), {"count": int(b.at)})
				if not won.has(b.id) and b.fact != "kinds":  # (how many kinds there are is not told)
					how += "  (%d/%d)" % [Booklet.earned(mine, b.fact), int(b.at)]
				_grid.add_child(_card(badge_name(b.id), how, won.has(b.id)))


## The cards of a page that lists the kinds of `fact`: found ones by name; the others as a hint, or not at all.
func _entries(fact: String, name_of: Callable, others: bool = false) -> void:
	for kind: String in Booklet.data().pages[fact]:
		var have: bool = (_sync.mine.sets[fact] as Array).has(kind)
		if not have and not others:
			continue
		var title: String = name_of.call(kind) if have else Strings.t("booklet.unknown")
		_grid.add_child(_card(title.left(1).to_upper() + title.substr(1), Strings.t("booklet.is_mended") if have and fact == "mends" else _named("booklet.hint.", kind), have))


## A town: its name, who lives there, and what it has.
func _town(t: Dictionary) -> void:
	_grid.add_child(VersesPanel._label(t.title, 22, GOLD.darkened(0.25)))
	var cards := GridContainer.new()
	cards.columns = 2
	cards.add_theme_constant_override("h_separation", 8)
	cards.add_theme_constant_override("v_separation", 8)
	_grid.add_child(cards)
	for p: Array in t.people:
		cards.add_child(_card(p[0], p[1], true))
	for h: Array in t.has:
		cards.add_child(_card(h[0], h[1], h[2]))


## The questions and answers: [{q, a, items}].
static func howto() -> Array:
	if _howto.is_empty():
		var d: Variant = JsonUtil.read_file(HOWTO_PATH)
		if d is Dictionary and d.get("entries") is Array:
			_howto = d.entries
	return _howto


## A question to click, with its answer under it once it has been.
func _question(i: int) -> Control:
	var open := i == _asked
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = CARD.x * 2 + 8
	column.add_theme_constant_override("separation", 0)
	var b := Button.new()
	b.name = "Question%d" % i
	b.text = str(howto()[i].q)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	for state: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, _flat(Color(0.98, 0.94, 0.83) if open or state != "normal" else Color(0.88, 0.81, 0.65), 5, 7))
	for c: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, GOLD.darkened(0.25) if open else INK)
	b.pressed.connect(func() -> void:
		_asked = -1 if _asked == i else i
		refresh())
	column.add_child(b)
	if open:
		var answer := PanelContainer.new()
		answer.add_theme_stylebox_override("panel", _flat(Color(0.98, 0.94, 0.83), 5, 10))
		answer.add_child(VersesPanel._label(str(howto()[i].a), 16, INK))
		column.add_child(answer)
	return column


## Every item that can be crafted at any time of the year, once each, in the order of the recipes.
static func makeable(crafter: Crafter) -> Array[String]:
	var out: Array[String] = []
	for id: String in crafter.recipe_ids():
		for item: String in crafter.recipes[id].outputs:
			if crafter.recipes[id].season == "" and not out.has(item):
				out.append(item)
	return out


static func badge_name(id: String) -> String:
	return _named("booklet.badge.", id)


func _card(title: String, text: String, have: bool) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD
	var style := _flat(Color(0.98, 0.94, 0.83) if have else Color(0, 0, 0, 0), 5, 8)
	style.border_color = GOLD if have else Color(INK, 0.2)
	style.set_border_width_all(2 if have else 1)
	card.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	card.add_child(column)
	column.add_child(VersesPanel._label(title, 17, GOLD.darkened(0.15) if have else FAINT))
	column.add_child(VersesPanel._label(text, 13, INK if have else FAINT))
	return card


func _picture(item: String, have: bool) -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _flat(Color(0.98, 0.94, 0.83) if have else Color(0, 0, 0, 0.05), 5, 9))
	frame.tooltip_text = _registry.display_name(item) if have else Strings.t("booklet.unknown")
	var pic := TextureRect.new()
	pic.texture = ItemIcons.icon_for(item, _registry)
	pic.custom_minimum_size = Vector2(52, 52)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.modulate = Color.WHITE if have else Color(0.2, 0.14, 0.08, 0.22)  # only its outline
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	return frame


static func _flat(color: Color, radius: int, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event.physical_keycode == KEY_B or (is_open() and event.keycode == KEY_ESCAPE):
		set_open(not is_open() if event.physical_keycode == KEY_B else false)
		get_viewport().set_input_as_handled()


## The text for `id` among those that start with `prefix`.
static func _named(prefix: String, id: String, params: Dictionary = {}) -> String:
	return Strings.t(prefix + id, params)
