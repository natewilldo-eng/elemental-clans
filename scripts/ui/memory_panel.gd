class_name MemoryPanel
extends CanvasLayer
## The memory stone's panel. First the whole phrase to read; then "I'm ready" hides the words to
## remember and offers word buttons to fill the blanks in order. The host checks the answer
## (MemorySync). Right: the flowers bloom. Wrong: "not quite", and reading again is one click.
## Close (or Esc) any time; nothing is lost.

const ERROR_KEYS := {
	"too_far": "ui.memory.error.too_far",
	"too_fast": "ui.memory.error.too_fast",
	"unknown": "ui.memory.error.unknown",
	"no_player": "ui.memory.error.unknown",
	"malformed": "ui.memory.error.unknown",
}
const BLANK := "_____"

var _sync: MemorySync
var _key := ""
var _challenge: MemoryChallenge
## Words picked so far, in order.
var picked: Array[String] = []
var _waiting := false
var _root: Control
var _title: Label
var _text: Label
var _hint: Label
var _words: HFlowContainer
var _ready_button: Button
var _undo_button: Button
var _again_button: Button


## Call once before adding to the tree.
func setup(sync: MemorySync) -> void:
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
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.36, 0.37, 0.35)  # weathered stone
	style.set_corner_radius_all(6)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", Color(0.92, 0.88, 0.75))
	column.add_child(_title)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(480, 0)
	_text.add_theme_font_size_override("font_size", 20)
	_text.add_theme_color_override("font_color", Color(1.0, 0.94, 0.7))
	column.add_child(_text)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(480, 0)
	_hint.add_theme_color_override("font_color", Color(0.85, 0.85, 0.8, 0.85))
	column.add_child(_hint)
	_words = HFlowContainer.new()
	_words.add_theme_constant_override("h_separation", 8)
	_words.add_theme_constant_override("v_separation", 8)
	column.add_child(_words)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	_ready_button = _button(buttons, "ui.memory.ready", start_recall)
	_undo_button = _button(buttons, "ui.memory.undo", undo)
	_again_button = _button(buttons, "ui.memory.again", show_study)
	_button(buttons, "ui.memory.close", func() -> void: set_open(false))
	_sync.stone_opened.connect(open_stone)
	_sync.answer_finished.connect(_on_answer)


## True while the panel is open.
func is_open() -> bool:
	return _root.visible


## Opens or closes the panel (closing frees nothing and costs nothing).
func set_open(open: bool) -> void:
	if open:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p != self and p.is_open():
				p.set_open(false)
	_root.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


## Opens stone `key` at the reading step.
func open_stone(key: String) -> void:
	_key = key
	_challenge = _sync.spots[key].challenge
	_title.text = _challenge.title()
	show_study()
	set_open(true)


## The whole phrase, to read.
func show_study() -> void:
	picked.clear()
	_waiting = false
	_text.text = _challenge.full_text()
	_hint.text = Strings.t("ui.memory.study_hint")
	_clear_words()
	_ready_button.visible = true
	_undo_button.visible = false
	_again_button.visible = false


## Hides the words to remember and shows the word buttons.
func start_recall() -> void:
	picked.clear()
	_waiting = false
	_hint.text = Strings.t("ui.memory.pick_hint")
	_ready_button.visible = false
	_again_button.visible = false
	_undo_button.visible = true
	_clear_words()
	for w in _challenge.choices(hash(_key) + Time.get_ticks_msec()):
		var b := Button.new()
		b.text = w
		b.pressed.connect(pick.bind(w))
		_words.add_child(b)
	_refresh_text()


## Fills the next blank with `word`; the last blank sends the answer to the host.
func pick(word: String) -> void:
	if _waiting or picked.size() >= _challenge.answers().size():
		return
	picked.append(word)
	_refresh_text()
	if picked.size() == _challenge.answers().size():
		_waiting = true
		_hint.text = Strings.t("ui.memory.checking")
		_sync.request_answer(_key, picked.duplicate())


## Takes back the last word picked.
func undo() -> void:
	if not _waiting and not picked.is_empty():
		picked.pop_back()
		_refresh_text()


## The phrase with picked words filled in and the rest as blanks.
func recall_text() -> String:
	var s := ""
	var i := 0
	for p in _challenge.parts():
		if p.blank:
			s += picked[i] if i < picked.size() else BLANK
			i += 1
		else:
			s += p.text
	return s


func _refresh_text() -> void:
	_text.text = recall_text()


func _on_answer(key: String, error: String, correct: bool, charm: String = "") -> void:
	if key != _key or not _waiting:
		return
	_waiting = false
	if error != "":
		_hint.text = Strings.t(ERROR_KEYS.get(error, "ui.memory.error.unknown"))
		picked.clear()
		_refresh_text()
		return
	_hint.text = Strings.t("ui.memory.success" if correct else "ui.memory.not_quite")
	if correct and charm != "":
		_hint.text = Strings.t("ui.memory.charm", {"charm": charm_name(charm)})
		var tip := "item.tip." + charm
		if Strings.has(tip):
			_hint.text += "\n" + Strings.t(tip)
	if correct:
		# How far along they are; or, with no room for the keepsake, that it waits for them.
		var known := _sync.my_verses()
		_hint.text += "\n" + (Strings.t("ui.verses.count", {"count": known.size(), "total": MemoryChallenge.all().size()})
			if known.has(_challenge.id) else Strings.t("ui.memory.bag_full"))
	_undo_button.visible = false
	_again_button.visible = not correct
	_clear_words()
	if correct:
		_text.text = _challenge.full_text()


## The name of charm item `item`, as players see it.
static func charm_name(item: String) -> String:
	var reg := ItemRegistry.load_file()
	return reg.display_name(item) if reg.has_item(item) else item


func _clear_words() -> void:
	for c in _words.get_children():
		_words.remove_child(c)
		c.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if is_open() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_open(false)
		get_viewport().set_input_as_handled()


func _button(parent: Node, key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = Strings.t(key)
	b.pressed.connect(action)
	parent.add_child(b)
	return b
