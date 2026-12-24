class_name MemoryPanel
extends CanvasLayer
## The memory stone's panel. First the whole phrase to read; then "I'm ready" hides the words to
## remember and offers word buttons to fill the blanks in order. S5-41: once a verse is a little known there is no
## reading first (but it is one click away). The host checks the answer (MemorySync). Right: the flowers bloom.
## Wrong: the right words stay and the others can be tried again.
## Close (or Esc) any time; nothing is lost.

const ERROR_KEYS := {
	"too_far": "ui.memory.error.too_far",
	"too_fast": "ui.memory.error.too_fast",
	"unknown": "ui.memory.error.unknown",
	"no_player": "ui.memory.error.unknown",
	"malformed": "ui.memory.error.unknown",
}
const BLANK := "_____"
## Word buttons are for this many gaps at a time.
const AT_ONCE := 8

var _sync: MemorySync
var _key := ""
var _challenge: MemoryChallenge
## How far this verse is (MemoryDrill), or -1 when nothing is kept.
var _step := 0
var _parts: Array[Dictionary] = []
var _answers: Array[String] = []
## The gaps to fill now, in order, and the words that are right already: place -> word.
var _open: Array[int] = []
var _kept: Dictionary = {}
## They looked at the words again in a step that does without.
var _helped := false
var _far: Label
## "You won a paint": here, because a message behind this window is gone by the time it closes.
var _prize: Label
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
	HavenLook.dress(panel, 24)
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", HavenLook.TITLE)
	column.add_child(_title)
	_far = Label.new()
	_far.name = "HowFar"
	_far.add_theme_font_size_override("font_size", 15)
	_far.add_theme_color_override("font_color", HavenLook.FAINT)
	column.add_child(_far)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(600, 0)
	_text.add_theme_font_size_override("font_size", 20)
	_text.add_theme_color_override("font_color", HavenLook.INK)
	column.add_child(_text)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(600, 0)
	_hint.add_theme_color_override("font_color", HavenLook.FAINT)
	column.add_child(_hint)
	_prize = Label.new()
	_prize.name = "Prize"
	_prize.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prize.custom_minimum_size = Vector2(600, 0)
	_prize.add_theme_font_size_override("font_size", 19)
	_prize.add_theme_color_override("font_color", HavenLook.TITLE)
	_prize.visible = false
	column.add_child(_prize)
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
	_sync.paint_won.connect(show_paint)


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
	var asked := _sync.my_round(key)
	_challenge = asked.challenge
	_step = asked.step
	_parts = _challenge.parts_at(_step)
	_answers = MemoryChallenge.answers_in(_parts)
	_helped = false
	_prize.visible = false
	_title.text = _challenge.title()
	_show_far(_step)
	if _step < MemoryDrill.READ_FIRST:
		show_study()
	else:
		start_recall()
	set_open(true)


## The whole phrase, to read.
func show_study() -> void:
	picked.clear()
	_waiting = false
	_helped = _step >= MemoryDrill.READ_FIRST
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
	_hint.text = Strings.t("ui.memory.pick_hint" if _step < MemoryDrill.STEPS - 1 else "ui.memory.by_heart_hint")
	_kept.clear()
	_open.assign(range(_answers.size()))
	_ready_button.visible = false
	_again_button.visible = _step >= MemoryDrill.READ_FIRST
	_undo_button.visible = true
	_offer_words()
	_refresh_text()


## Word buttons for the next few gaps.
func _offer_words() -> void:
	_clear_words()
	var from := picked.size() - picked.size() % AT_ONCE
	# (A last group of one or two joins the one before it.)
	var to := _open.size() if _open.size() - from <= AT_ONCE + 2 else from + AT_ONCE
	for w in _challenge.choices_for(_open.slice(from, to), _answers, hash(_key) + Time.get_ticks_msec()):
		var b := Button.new()
		b.text = w
		b.pressed.connect(pick.bind(w))
		_words.add_child(b)


## Fills the next blank with `word`; the last blank sends the answer to the host.
func pick(word: String) -> void:
	if _waiting or picked.size() >= _open.size():
		return
	picked.append(word)
	_refresh_text()
	if picked.size() == _open.size():
		_waiting = true
		_hint.text = Strings.t("ui.memory.checking")
		_sync.request_answer(_key, range(_answers.size()).map(_word_at), _helped)
	elif picked.size() % AT_ONCE == 0 and _open.size() - picked.size() > 2:
		_offer_words()


## Takes back the last word picked.
func undo() -> void:
	if not _waiting and not picked.is_empty():
		picked.pop_back()
		if picked.size() % AT_ONCE == AT_ONCE - 1:
			_offer_words()  # (back among the ones before)
		_refresh_text()


## The phrase with picked words filled in and the rest as blanks.
func recall_text() -> String:
	var s := ""
	var i := 0
	for p in _parts:
		if p.blank:
			var w := _word_at(i)
			s += w if w != "" else BLANK
			i += 1
		else:
			s += p.text
	return s


## The word in gap `i` so far, or "".
func _word_at(i: int) -> String:
	if _kept.has(i):
		return _kept[i]
	var at := _open.find(i)
	return picked[at] if at >= 0 and at < picked.size() else ""


## How well this verse is known, in words.
func _show_far(step: int) -> void:
	_far.visible = step >= 0
	_far.text = far_text(step)


## "Step 2 of 5", or that it is known.
static func far_text(step: int) -> String:
	return Strings.t("ui.memory.known") if step >= MemoryDrill.STEPS else Strings.t("ui.memory.step", {"step": step + 1, "of": MemoryDrill.STEPS})


func _refresh_text() -> void:
	_text.text = recall_text()


func _on_answer(key: String, error: String, correct: bool, charm: String = "") -> void:
	if key != _key or not _waiting:
		return
	_waiting = false
	if error != "":
		_hint.text = Strings.t(ERROR_KEYS.get(error, "ui.memory.error.unknown"))
		picked.clear()
		_offer_words()
		_refresh_text()
		return
	if not correct and (_sync.last_answer.get("wrong", []) as Array).is_empty():
		open_stone(_key)  # (the host asks something else of them by now)
		return
	if not correct:
		_try_the_rest(_sync.last_answer.get("wrong", []))
		return
	_hint.text = Strings.t("ui.memory.success")
	if correct and charm != "":
		_hint.text = Strings.t("ui.memory.charm", {"charm": charm_name(charm)})
		var tip := "item.tip." + charm
		if Strings.has(tip):
			_hint.text += "\n" + Strings.t(tip)
	var step := int(_sync.last_answer.get("step", -1))
	if step >= MemoryDrill.STEPS:
		_hint.text += "\n" + Strings.t("ui.memory.mastered") + "\n" + Strings.t("ui.verses.count", {"count": _sync.my_verses().size(), "total": MemoryChallenge.all().size()})
	elif step >= 0:
		var held := step == MemoryDrill.STEPS - 1 and _step == step and _sync.my_learning().any(func(e: Dictionary) -> bool: return e.id == _challenge.id and not e.charm)
		var next_key := "ui.memory.bag_full" if held else "ui.memory.next_step" if _sync.last_answer.get("moved", false) else "ui.memory.same_step"
		_hint.text += "\n" + Strings.t(next_key)
	_show_far(step)
	_undo_button.visible = false
	_again_button.visible = false
	_clear_words()
	_text.text = _challenge.full_text()


## This player won the paints `ids` for the jeep: says so here if the window is open. (If not, World does.)
func show_paint(ids: Array[String]) -> void:
	if not is_open():
		return
	_prize.text = paint_text(ids)
	_prize.visible = true
	var chime := AudioStreamPlayer.new()
	chime.stream = BlockSfx.chime()
	chime.finished.connect(chime.queue_free)
	add_child(chime)
	chime.play()


static func paint_text(ids: Array[String]) -> String:
	return Strings.t("memory.paint", {"item": ", ".join(ids.map(JeepPaints.name_of))})


## Keeps the words that were right and opens the gaps `wrong` again.
func _try_the_rest(wrong: Array) -> void:
	var words := range(_answers.size()).map(_word_at)
	picked.clear()
	_kept.clear()
	_open.clear()
	for i in _answers.size():
		if wrong.has(i):
			_open.append(i)
		else:
			_kept[i] = words[i]
	_hint.text = Strings.t("ui.memory.not_quite")
	_again_button.visible = true
	_undo_button.visible = true
	_offer_words()
	_refresh_text()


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
