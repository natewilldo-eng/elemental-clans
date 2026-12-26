class_name HavenLook
extends RefCounted
## S7-17: how Haven's windows look, all in one place: parchment with a leather edge, ink, leather buttons, and dark leather
## slots with gold round the chosen one. The first-steps card and the booklet had it first.
##
##   HavenLook.dress(panel, 16)          a window: everything inside it takes the paper look
##   control.theme = HavenLook.night()   the same on a dark background (the main menu, the break screen)

const INK := Color(0.25, 0.18, 0.11)
const TITLE := Color(0.55, 0.33, 0.07)
const FAINT := Color(0.25, 0.18, 0.11, 0.65)
const WARN := Color(0.66, 0.2, 0.08)
const PAPER := Color(0.93, 0.87, 0.73)
const PAGE := Color(0.98, 0.94, 0.84)
const TAN := Color(0.83, 0.74, 0.56)
const LEATHER := Color(0.45, 0.29, 0.17)
const DARK := Color(0.17, 0.12, 0.08)
const CREAM := Color(0.98, 0.93, 0.8)
const GOLD := Color(0.98, 0.78, 0.33)

## Words at least this big are a title.
const HEADING_FROM := 20

static var _heading: Font
static var _paper: Theme
static var _night: Theme
static var _slots: Dictionary = {}


## A flat box: `edge` pixels of `border` round `color`.
static func box(color: Color, margin: int, radius := 5, border := Color.TRANSPARENT, edge := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(edge)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


## Makes `panel` a window of paper, with `margin` pixels round what is in it.
static func dress(panel: Control, margin: int) -> void:
	var s := box(PAPER, margin, 8, LEATHER, 4)
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 8
	panel.theme = paper()
	panel.add_theme_stylebox_override("panel", s)
	if not panel.has_meta(&"headed"):  # (some are dressed again)
		panel.set_meta(&"headed", true)
		panel.visibility_changed.connect(_head.bind(panel))
		panel.ready.connect(_head.bind(panel))


## S11-7: the face of titles and announcements: a book face that the computer has (Windows and Mac each bring one of these);
## without any, the plain one.
static func heading() -> Font:
	if _heading == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Palatino Linotype", "Palatino", "Book Antiqua", "Georgia"])
		f.font_weight = 700
		f.fallbacks = [ThemeDB.fallback_font]
		_heading = f
	return _heading


## Gives the big words in `panel` that face.
static func _head(panel: Control) -> void:
	for l: Label in panel.find_children("*", "Label", true, false):
		if l.get_theme_font_size("font_size") >= HEADING_FROM and not l.has_theme_font_override("font"):
			l.add_theme_font_override("font", heading())


static func paper() -> Theme:
	if _paper == null:
		_paper = _make(INK)
	return _paper


static func night() -> Theme:
	if _night == null:
		_night = _make(CREAM)
	return _night


## A small dark label over the world, with `margin` pixels round it.
static func chip(label: Label) -> void:
	var s := box(Color(DARK, 0.78), 4, 5, Color(LEATHER, 0.9), 1)
	s.content_margin_left = 9
	s.content_margin_right = 9
	label.add_theme_stylebox_override("normal", s)
	label.add_theme_color_override("font_color", CREAM)


## The box of an inventory slot: "selected", "held" or "".
static func slot(mark: String) -> StyleBoxFlat:
	if not _slots.has(mark):
		var s := box(Color(DARK, 0.8), 3, 6, Color(LEATHER, 0.95), 2)
		if mark == "selected":
			s = box(Color(0.36, 0.24, 0.13, 0.92), 3, 6, GOLD, 3)
		elif mark == "held":
			s = box(Color(0.2, 0.27, 0.3, 0.92), 3, 6, Color(0.6, 0.9, 1.0), 3)
		_slots[mark] = s
	return _slots[mark]


## Everything that stands in a window, with `text` for plain words.
static func _make(text: Color) -> Theme:
	var t := Theme.new()
	t.set_color("font_color", "Label", text)
	t.set_color("default_color", "RichTextLabel", text)
	t.set_stylebox("panel", "PanelContainer", box(PAPER, 10, 8, LEATHER, 3))
	for kind: String in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", kind, _button(TAN, LEATHER))
		t.set_stylebox("hover", kind, _button(PAGE, LEATHER))
		t.set_stylebox("pressed", kind, _button(LEATHER, DARK))
		t.set_stylebox("hover_pressed", kind, _button(LEATHER.lightened(0.1), DARK))
		t.set_stylebox("disabled", kind, _button(Color(TAN, 0.35), Color(LEATHER, 0.3)))
		t.set_stylebox("focus", kind, _ring())
		for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
			t.set_color(state, kind, INK)
		for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(state, kind, CREAM)
		t.set_color("font_disabled_color", kind, Color(text, 0.45))
	for state: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(state, "CheckBox", text)
	t.set_color("font_disabled_color", "CheckBox", Color(text, 0.45))
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(state, "CheckBox", box(Color.TRANSPARENT, 4))
	t.set_stylebox("focus", "CheckBox", _ring())
	t.set_icon("checked", "CheckBox", _tick(true))
	t.set_icon("unchecked", "CheckBox", _tick(false))
	for kind: String in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", kind, box(PAGE, 6, 4, LEATHER, 1))
		t.set_stylebox("focus", kind, box(Color.TRANSPARENT, 6, 4, Color(0.8, 0.52, 0.12), 2))
		t.set_stylebox("read_only", kind, box(Color(PAGE, 0.5), 6, 4, Color(LEATHER, 0.4), 1))
		t.set_color("font_color", kind, INK)
		t.set_color("font_uneditable_color", kind, FAINT)
		t.set_color("font_readonly_color", kind, FAINT)
		t.set_color("font_placeholder_color", kind, Color(INK, 0.5))
		t.set_color("caret_color", kind, INK)
		t.set_color("clear_button_color", kind, INK)
		t.set_color("font_selected_color", kind, INK)
		t.set_color("selection_color", kind, Color(GOLD, 0.6))
	t.set_stylebox("background", "ProgressBar", box(Color(0.74, 0.65, 0.48), 0, 4))
	t.set_stylebox("fill", "ProgressBar", box(Color(0.72, 0.47, 0.1), 0, 4))
	t.set_color("font_color", "ProgressBar", INK)
	t.set_stylebox("slider", "HSlider", box(Color(0.66, 0.54, 0.37), 3, 3))
	t.set_stylebox("grabber_area", "HSlider", box(Color(0.72, 0.47, 0.1), 3, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(Color(0.8, 0.55, 0.15), 3, 3))
	for kind: String in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, box(Color(LEATHER, 0.15), 4, 4))
		t.set_stylebox("grabber", kind, box(Color(LEATHER, 0.6), 4, 4))
		t.set_stylebox("grabber_highlight", kind, box(LEATHER, 4, 4))
		t.set_stylebox("grabber_pressed", kind, box(LEATHER, 4, 4))
	t.set_stylebox("panel", "PopupMenu", box(PAPER, 6, 4, LEATHER, 2))
	t.set_stylebox("hover", "PopupMenu", box(TAN, 2, 3))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_color("font_disabled_color", "PopupMenu", Color(INK, 0.45))
	t.set_stylebox("panel", "TooltipPanel", box(DARK, 8, 5, LEATHER, 2))
	t.set_color("font_color", "TooltipLabel", CREAM)
	return t


static func _button(color: Color, edge: Color) -> StyleBoxFlat:
	var s := box(color, 5, 5, edge, 1)
	s.border_width_bottom = 3
	s.content_margin_left = 10
	s.content_margin_right = 10
	return s


## Round whatever the keyboard is on.
static func _ring() -> StyleBoxFlat:
	var s := box(Color.TRANSPARENT, 0, 5, Color(0.8, 0.52, 0.12), 2)
	s.draw_center = false
	return s


## A tick box, drawn here so that it shows on paper as well as on a dark background.
static func _tick(on: bool) -> ImageTexture:
	var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	img.fill(LEATHER)
	img.fill_rect(Rect2i(2, 2, 14, 14), PAGE)
	if on:
		for i in 4:
			img.fill_rect(Rect2i(4 + i, 8 + i, 2, 3), INK)
		for i in 6:
			img.fill_rect(Rect2i(8 + i, 10 - i, 2, 3), INK)
	return ImageTexture.create_from_image(img)
