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
var _choices: Array[Array] = []
var _players: PlayerTimes
var _settings: Dictionary = {}  # the controls that hold on, limit and break


func _ready() -> void:
	if timer == null:
		timer = BreakTime.load_saved(GameSettings.local_player_id())
	HavenLook.dress(self, 4)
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
		_players = PlayerTimes.new()
		_players.sync = sync
		_players.own = timer if sync.host_plays else null
		_box.add_child(_players)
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
		list.append({"text": (c.text as LineEdit).text, "minutes": BreakTime.TASK_CHOICES[(c.minutes as OptionButton).selected], "codes": c.codes, "for": c.for,
			"prize": (c.prize as OptionButton).get_item_metadata((c.prize as OptionButton).selected)})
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
## {text: LineEdit, minutes: OptionButton, codes: Array of hashes, typed: LineEdit, for: Array of player IDs, who: MenuButton, prize: OptionButton}.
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
	var who := MenuButton.new()
	who.flat = false
	who.clip_text = true
	who.custom_minimum_size = Vector2(150, 0)
	below.add_child(who)
	below.move_child(who, 0)
	row.add_child(below)
	var prize := _prize_button(str(t.get("prize", "")))
	below.add_child(prize)
	below.move_child(prize, 1)
	var c := {"prize": prize, "text": text, "minutes": minutes, "codes": (t.get("codes", []) as Array).duplicate(), "typed": typed, "for": (t.get("for", []) as Array).duplicate(), "who": who}
	row.set_meta(&"task", c)
	_tasks.add_child(row)
	_choose_people(c)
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
	prize.item_selected.connect(keep)
	remove.pressed.connect(func() -> void:
		_tasks.remove_child(row)
		row.queue_free()
		keep())
	return c


## S18-8: the prize a task gives: a surprise, or one chosen from everything there is.
func _prize_button(now: String) -> OptionButton:
	if _choices.is_empty():
		_choices = RewardSync.choices(ItemRegistry.load_file())
	var b := OptionButton.new()
	b.name = "Prize"
	b.clip_text = true
	b.fit_to_longest_item = false
	b.custom_minimum_size = Vector2(150, 0)
	b.tooltip_text = Strings.t("ui.parent.prize_tip")
	b.add_item(Strings.t("ui.parent.prize_surprise"))
	b.set_item_metadata(0, "")
	for i in _choices.size():
		b.add_separator(Strings.t(["ui.parent.prize_wear", "ui.parent.prize_paint", "ui.parent.prize_items"][i]))
		for c: Array in _choices[i]:
			b.add_item(c[1])
			b.set_item_metadata(b.item_count - 1, c[0])
			if c[0] == now:
				b.selected = b.item_count - 1
	b.get_popup().max_size.y = 420
	b.get_popup().add_theme_color_override("font_separator_color", HavenLook.INK)
	return b


## Who a task can be for: [[player ID, name], ...], this PC's own player first; also those in `chosen` nobody knows a name of.
func people(chosen: Array = []) -> Array:
	var out: Array = []
	if timer.player != "" and (sync == null or sync.host_plays):
		out.append([timer.player, Strings.t("ui.parent.you")])
	var ids := timer.people.keys().filter(func(id: String) -> bool: return id != timer.player)
	ids.sort_custom(func(a: String, b: String) -> bool: return str(timer.people[a]).naturalnocasecmp_to(timer.people[b]) < 0)
	for id: String in ids:
		out.append([id, timer.people[id]])
	for id: String in chosen:
		if not out.any(func(p: Array) -> bool: return p[0] == id):
			out.append([id, Strings.t("ui.parent.someone")])
	return out


## The button that says who a task is for (`c`: a row's controls): everyone, or those ticked.
func _choose_people(c: Dictionary) -> void:
	var button: MenuButton = c.who
	var menu := button.get_popup()
	menu.hide_on_checkable_item_selection = false
	var all: Array = []
	var fill := func() -> void:  # (afresh each time: somebody may have joined)
		all.assign(people(c.for))
		menu.clear()
		menu.add_check_item(Strings.t("ui.parent.for_everyone"))
		for p: Array in all:
			menu.add_check_item(p[1])
	var show_chosen := func() -> void:
		menu.set_item_checked(0, (c.for as Array).is_empty())
		var names: PackedStringArray = []
		for i in all.size():
			var on: bool = (c.for as Array).has(all[i][0])
			menu.set_item_checked(i + 1, on)
			if on:
				names.append(all[i][1])
		button.text = Strings.t("ui.parent.for_all") if names.is_empty() else Strings.t("ui.parent.for_some", {"names": ", ".join(names)})
		button.tooltip_text = button.text
	fill.call()
	show_chosen.call()
	button.about_to_popup.connect(func() -> void:
		fill.call()
		show_chosen.call())
	menu.index_pressed.connect(func(i: int) -> void:
		var chosen: Array = c.for
		if i == 0:
			chosen.clear()
		elif chosen.has(all[i - 1][0]):
			chosen.erase(all[i - 1][0])
		else:
			chosen.append(all[i - 1][0])
		show_chosen.call()
		keep())


func _footer() -> void:
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_color_override("font_color", HavenLook.WARN)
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
