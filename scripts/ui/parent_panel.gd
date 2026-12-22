class_name ParentPanel
extends PanelContainer
## Parent settings (S3-15), opened from the main menu. The first time, a parent chooses a PIN; after
## that the PIN opens the settings: break time on or off, how long play lasts before a break, how
## long the break is, and a list of real-world tasks, each with the play time it earns and unlock codes.
## Every change is kept at once: there is no Save to forget. Kept on this computer only (BreakTime,
## user://parent.cfg). S5-18: the settings hold for everyone in a world this PC hosts; opened there (F4, with
## `sync` set) it also lists who is playing, to approve a task, end a break or give more time.

signal closed

var timer: BreakTime
## Set in a world this PC hosts, before adding to the tree (with `timer`, the one its break screen uses).
var sync: ParentSync
var _pin := ""  # the PIN that opened the settings, until the panel closes
var _box: VBoxContainer
var _note: Label
var _tasks: VBoxContainer
var _players: VBoxContainer
var _since := 0.0
var _settings: Dictionary = {}  # the controls that hold on, limit and break


func _ready() -> void:
	if timer == null:
		timer = BreakTime.load_saved()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.18, 0.24)
	style.border_color = Color(0.45, 0.52, 0.66)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	add_theme_stylebox_override("panel", style)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(560, 0)
	_box.add_theme_constant_override("separation", 8)
	margin.add_child(_box)
	_show_start()


## The first view: choose a PIN, or enter it.
func _show_start() -> void:
	_clear()
	_heading("ui.parent.title")
	if not timer.has_pin():
		_text("ui.parent.choose_pin")
		var a := _pin_field("ui.parent.new_pin")
		var b := _pin_field("ui.parent.repeat_pin")
		_buttons({"ui.parent.save_pin": func() -> void:
			if a.text != b.text:
				_note.text = Strings.t("ui.parent.pins_differ")
				return
			var error: String = timer.set_pin(a.text)
			if error != "":
				_note.text = Strings.t("ui.parent.pin_digits")
				return
			timer.save()
			_pin = a.text
			_show_settings()})
	else:
		_text("ui.parent.enter_pin")
		var field := _pin_field("ui.break.pin")
		var open := func() -> void:
			if timer.locked_for() > 0:
				_note.text = Strings.t("ui.break.locked", {"seconds": timer.locked_for()})
			elif timer.check_pin(field.text):
				_pin = field.text
				_show_settings()
			else:
				field.text = ""
				_note.text = Strings.t("ui.break.wrong_pin")
		field.text_submitted.connect(func(_t: String) -> void: open.call())
		_buttons({"ui.parent.open": open})
	_footer()


## The settings themselves (after the PIN).
func _show_settings() -> void:
	_clear()
	_heading("ui.parent.title")
	# Two columns, to fit a small window: the times and who is playing, and the tasks.
	var whole := _box
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	whole.add_child(columns)
	var left := _column(columns, 390)
	var right := _column(columns, 560)
	_box = left
	var on := CheckBox.new()
	on.text = Strings.t("ui.parent.enabled")
	on.button_pressed = timer.enabled
	_box.add_child(on)
	var limit := _choice("ui.parent.limit", BreakTime.LIMIT_CHOICES, timer.limit_minutes)
	var brk := _choice("ui.parent.break", BreakTime.BREAK_CHOICES, timer.break_minutes)
	_settings = {"on": on, "limit": limit, "break": brk}
	_box = right
	_text("ui.parent.tasks")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 260)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(scroll)
	_tasks = VBoxContainer.new()
	_tasks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tasks.add_theme_constant_override("separation", 10)
	scroll.add_child(_tasks)
	for t: Dictionary in timer.tasks:
		add_task_row(t)
	if timer.tasks.is_empty():
		add_task_row({})
	_buttons({"ui.parent.add_task": func() -> void:
		if _tasks.get_child_count() < BreakTime.MAX_TASKS:
			add_task_row({}).text.grab_focus()})
	_box = left
	if sync != null:
		_text("ui.parent.now_playing")
		_players = VBoxContainer.new()
		_box.add_child(_players)
		_list_players()
	var status := Label.new()
	status.modulate = Color(1, 1, 1, 0.7)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = Strings.t("ui.parent.status", {"minutes": int(timer.played / 60.0), "approved": timer.tasks_approved})
	_box.add_child(status)
	on.toggled.connect(keep)
	limit.item_selected.connect(keep)
	brk.item_selected.connect(keep)
	_text("ui.parent.everyone")
	_box = whole
	_footer()
	_note.text = Strings.t("ui.parent.now_on" if timer.enabled else "ui.parent.now_off")


func _column(parent: Node, width: float) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.custom_minimum_size = Vector2(width, 0)
	c.add_theme_constant_override("separation", 8)
	parent.add_child(c)
	return c


## Keeps everything as it is set now.
func keep(_changed: Variant = null) -> void:
	var list: Array = []
	for row in _tasks.get_children():
		var c: Dictionary = row.get_meta(&"task")
		list.append({"text": (c.text as LineEdit).text, "minutes": BreakTime.TASK_CHOICES[(c.minutes as OptionButton).selected], "codes": c.codes})
	var error: String = timer.configure(_pin, (_settings.on as CheckBox).button_pressed, BreakTime.LIMIT_CHOICES[(_settings.limit as OptionButton).selected],
		BreakTime.BREAK_CHOICES[(_settings.break as OptionButton).selected], list)
	if error != "":
		_note.text = Strings.t("ui.break.wrong_pin")
		return
	timer.save()
	if sync != null:
		sync.refresh()
	_note.text = Strings.t("ui.parent.now_on" if timer.enabled else "ui.parent.now_off")


## A row for one task: its text, the play it earns, its codes. Returns its controls:
## {text: LineEdit, minutes: OptionButton, codes: Array of hashes, typed: LineEdit}.
func add_task_row(t: Dictionary) -> Dictionary:
	var row := VBoxContainer.new()
	var top := HBoxContainer.new()
	var text := LineEdit.new()
	text.max_length = BreakTime.MAX_TASK_LENGTH
	text.placeholder_text = Strings.t("ui.parent.task_example")
	text.text = str(t.get("text", ""))
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(text)
	var earns := Label.new()
	earns.text = Strings.t("ui.parent.earns")
	top.add_child(earns)
	var minutes := OptionButton.new()
	for m: int in BreakTime.TASK_CHOICES:
		minutes.add_item(minutes_text(m) if m > 0 else Strings.t("ui.parent.full_time"))
	minutes.selected = maxi(BreakTime.TASK_CHOICES.find(int(t.get("minutes", 15))), 0)
	top.add_child(minutes)
	var remove := Button.new()
	remove.text = Strings.t("ui.parent.remove")
	top.add_child(remove)
	row.add_child(top)
	var below := HBoxContainer.new()
	var typed := LineEdit.new()
	typed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	below.add_child(typed)
	var add := Button.new()
	add.text = Strings.t("ui.parent.codes_add")
	below.add_child(add)
	var clear := Button.new()
	clear.text = Strings.t("ui.parent.codes_clear")
	below.add_child(clear)
	row.add_child(below)
	var c := {"text": text, "minutes": minutes, "codes": (t.get("codes", []) as Array).duplicate(), "typed": typed}
	row.set_meta(&"task", c)
	_tasks.add_child(row)
	var show_codes := func() -> void:
		var n: int = (c.codes as Array).size()
		typed.placeholder_text = Strings.t("ui.parent.codes_none") if n == 0 else Strings.t("ui.parent.codes_some", {"n": n})
		clear.visible = n > 0
	show_codes.call()
	var add_codes := func(_t: String = "") -> void:
		var found := timer.hash_codes(typed.text).filter(func(h: String) -> bool: return not (c.codes as Array).has(h))
		c.codes = ((c.codes as Array) + found).slice(0, BreakTime.MAX_CODES)
		if not found.is_empty():
			typed.text = ""
		keep()
		show_codes.call()
		_note.text = Strings.t("ui.parent.codes_added", {"n": found.size()}) if not found.is_empty() else Strings.t("ui.parent.codes_short")
	add.pressed.connect(add_codes.bind(""))
	typed.text_submitted.connect(add_codes)
	clear.pressed.connect(func() -> void:
		c.codes = []
		keep()
		show_codes.call())
	text.text_changed.connect(keep)
	minutes.item_selected.connect(keep)
	remove.pressed.connect(func() -> void:
		_tasks.remove_child(row)
		row.queue_free()
		keep())
	return c


func _process(delta: float) -> void:
	if sync == null or _players == null or not is_instance_valid(_players):
		return
	_since += delta
	if _since >= 1.0:
		_since = 0.0
		_list_players()


## Everyone in the world, their time, and what the parent can do for them now.
func _list_players() -> void:
	var all: Array = [[Strings.t("ui.parent.you"), timer]]
	for peer: int in sync.clocks:
		all.append([sync.name_of(peer), sync.clocks[peer]])
	while _players.get_child_count() > all.size():
		var last := _players.get_child(-1)
		_players.remove_child(last)
		last.queue_free()
	for i in all.size():
		var clock: BreakTime = all[i][1]
		var ph := clock.phase()
		var row: HBoxContainer
		if i < _players.get_child_count():
			row = _players.get_child(i)
			if row.get_meta(&"clock") != clock or row.get_meta(&"phase") != ph:
				for c in row.get_children():
					row.remove_child(c)
					c.queue_free()
		else:
			row = HBoxContainer.new()
			_players.add_child(row)
		if row.get_child_count() == 0:
			row.set_meta(&"clock", clock)
			row.set_meta(&"phase", ph)
			var l := Label.new()
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			row.add_child(l)
			var act := func(key: String, what: Callable) -> void:
				var b := Button.new()
				b.text = Strings.t(key)
				b.pressed.connect(func() -> void:
					what.call()
					clock.save()
					sync.refresh()
					_list_players())
				row.add_child(b)
			if clock.enabled and ph == "break":
				act.call("ui.parent.p_end", clock.parent_end_break)
			elif clock.enabled and ph == "task":
				act.call("ui.parent.p_approve", clock.finish_task)
			elif clock.enabled:
				act.call("ui.parent.p_more", clock.give_minutes.bind(10))
		var how := Strings.t("ui.parent.p_off")
		if clock.enabled:
			match ph:
				"break":
					how = Strings.t("ui.parent.p_break", {"left": ceili(clock.break_left() / 60.0)})
				"task":
					how = Strings.t("ui.parent.p_task", {"task": clock.task})
				_:
					how = Strings.t("ui.parent.p_play", {"left": ceili(clock.play_left() / 60.0)})
		(row.get_child(0) as Label).text = "%s: %s" % [all[i][0], how]


func _footer() -> void:
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	_box.add_child(_note)
	var privacy := Label.new()
	privacy.text = Strings.t("ui.parent.privacy")
	privacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	privacy.modulate = Color(1, 1, 1, 0.55)
	_box.add_child(privacy)
	var close := Button.new()
	close.text = Strings.t("ui.parent.close")
	close.pressed.connect(func() -> void:
		_pin = ""
		closed.emit())
	_box.add_child(close)


func _clear() -> void:
	_players = null
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()


func _heading(key: String) -> void:
	var l := Label.new()
	l.text = Strings.t(key)
	l.add_theme_font_size_override("font_size", 24)
	_box.add_child(l)


func _text(key: String) -> void:
	var l := Label.new()
	l.text = Strings.t(key)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(l)


func _pin_field(placeholder_key: String) -> LineEdit:
	var e := LineEdit.new()
	e.secret = true
	e.max_length = BreakTime.MAX_PIN_LENGTH
	e.placeholder_text = Strings.t(placeholder_key)
	_box.add_child(e)
	return e


func _choice(label_key: String, minutes: Array, current: int) -> OptionButton:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = Strings.t(label_key)
	l.custom_minimum_size = Vector2(220, 0)
	row.add_child(l)
	var o := OptionButton.new()
	for m: int in minutes:
		o.add_item(minutes_text(m))
	o.selected = maxi(minutes.find(current), 0)
	row.add_child(o)
	_box.add_child(row)
	return o


func _buttons(actions: Dictionary) -> void:
	for key: String in actions:
		var b := Button.new()
		b.text = Strings.t(key)
		b.pressed.connect(actions[key])
		_box.add_child(b)


## "45 minutes", "1 hour", "1 hour 30 minutes", "2 hours".
static func minutes_text(m: int) -> String:
	if m < 60:
		return Strings.t("ui.parent.minutes", {"n": m})
	var h := m / 60
	var text := Strings.t("ui.parent.hour" if h == 1 else "ui.parent.hours", {"n": h})
	if m % 60 != 0:
		text += " " + Strings.t("ui.parent.minutes", {"n": m % 60})
	return text
