class_name BreakScreen
extends CanvasLayer
## The break screen (S3-15), shown over the world while BreakTime says "break" or "task". It counts
## play time (BreakTime.tick) and keeps it saved; when a break starts it asks the world to save
## (`on_break_started`). Nothing can be done in the world behind it. A parent can end the break early
## with the PIN, and approves the task (if one was set) with the PIN; each approval asks the host for
## the reward (RewardSync) until it arrives. When break time is off this does nothing at all.
## S5-18: for a guest whose host has parent controls on, it shows what the host says (ParentSync) instead
## of this PC's own settings. A task with unlock codes has a box for one.

## Keep the play time saved this often (seconds), so quitting does not reset it.
const SAVE_EVERY := 30.0
## While a reward is waiting (the pack was full), ask again this often.
const REWARD_RETRY := 15.0
const REWARD_ERRORS := {"no_space": "ui.break.reward_full", "too_many": "ui.break.reward_too_many"}

## Emitted when the screen shows or hides (the world holds the player still while it shows).
signal showing_changed(on: bool)
## The Sunrise Lantern reached the pack (the world says so on screen).
signal reward_arrived(item: String, count: int)
## It could not be given yet (the world shows `text`).
signal reward_problem(text: String)

var timer: BreakTime
var rewards: RewardSync
## Optional: the host's controls, for a guest.
var remote: ParentSync
var code_edit: LineEdit
## Callable() run when a break starts (the host saves the world).
var on_break_started: Callable
var phase := "play"
var pin_edit: LineEdit
var _root: Control
var _title: Label
var _body: Label
var _clock: Label
var _button: Button
var _note: Label
var _save_left := SAVE_EVERY
var _reward_left := 0.0
var _asking := false


## Call once before adding to the tree.
func setup(p_timer: BreakTime, p_rewards: RewardSync = null, p_on_break_started: Callable = Callable()) -> void:
	timer = p_timer
	rewards = p_rewards
	on_break_started = p_on_break_started


func _ready() -> void:
	layer = 30  # above every panel
	_root = ColorRect.new()
	(_root as ColorRect).color = Color(0.1, 0.12, 0.2, 0.92)
	_root.theme = HavenLook.night()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(520, 0)
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	_title = _label(box, 34, Color(1.0, 0.86, 0.62))
	_body = _label(box, 18, Color(0.92, 0.92, 0.95))
	_clock = _label(box, 40, Color(1, 1, 1))
	code_edit = LineEdit.new()
	code_edit.max_length = BreakTime.MAX_CODE_LENGTH + 8
	code_edit.placeholder_text = Strings.t("ui.break.code")
	code_edit.custom_minimum_size = Vector2(260, 0)
	code_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_edit.text_submitted.connect(func(_t: String) -> void: press())
	box.add_child(code_edit)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	pin_edit = LineEdit.new()
	pin_edit.secret = true
	pin_edit.max_length = BreakTime.MAX_PIN_LENGTH
	pin_edit.placeholder_text = Strings.t("ui.break.pin")
	pin_edit.custom_minimum_size = Vector2(160, 0)
	pin_edit.text_submitted.connect(func(_t: String) -> void: press())
	row.add_child(pin_edit)
	_button = Button.new()
	_button.pressed.connect(press)
	row.add_child(_button)
	_note = _label(box, 16, Color(1.0, 0.8, 0.55))
	if rewards != null:
		rewards.reward_finished.connect(_on_reward)
	if remote != null:
		remote.state_changed.connect(_follow_host)
		remote.entry_answered.connect(_on_answer)
		remote.prize_given.connect(func(error: String, item: String, count: int) -> void:
			if error == "":
				reward_arrived.emit(item, count)
			elif REWARD_ERRORS.has(error):
				reward_problem.emit(Strings.t(REWARD_ERRORS[error])))
	if timer != null:
		phase = str(remote.state.phase) if governed() else timer.phase()
		_show_phase()


## True while the host's parent controls hold for this player.
func governed() -> bool:
	return remote != null and remote.governs()


func _follow_host() -> void:
	var now: String = str(remote.state.phase) if governed() else timer.phase()
	if now != phase or phase == "task":
		var note := _note.text if now == phase else ""
		phase = now
		_show_phase()
		_note.text = note


func _on_answer(result: String, locked: int) -> void:
	_note.text = "" if result == "" else _wrong_text(locked)


func _wrong_text(locked: int) -> String:
	if locked > 0:
		return Strings.t("ui.break.locked", {"seconds": locked})
	return Strings.t("ui.break.wrong_code" if code_edit.visible else "ui.break.wrong_pin")


func _process(delta: float) -> void:
	if governed():
		if phase == "break":
			_clock.text = clock_text(remote.break_left())
		return
	if timer == null or not timer.enabled and timer.rewards_waiting == 0 and phase == "play":
		return
	var was := phase
	phase = timer.tick(delta)
	if phase != was:
		if phase == "break" and was == "play" and on_break_started.is_valid():
			on_break_started.call()
		timer.save()
		_show_phase()
	elif phase == "break":
		_clock.text = clock_text(timer.break_left())
	_save_left -= delta
	if _save_left <= 0.0:
		_save_left = SAVE_EVERY
		timer.save()
	if phase == "play" and timer.rewards_waiting > 0 and rewards != null and not _asking:
		_reward_left -= delta
		if _reward_left <= 0.0:
			_reward_left = REWARD_RETRY
			_asking = true
			rewards.request_reward(timer.next_prize())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if timer != null:
			timer.save()


## True while the screen is up.
func is_showing() -> bool:
	return _root != null and _root.visible


## The button: a parent's PIN ends the break, or approves the task.
func press() -> void:
	var pin := pin_edit.text
	var code := code_edit.text if code_edit.visible else ""
	pin_edit.text = ""
	code_edit.text = ""
	if governed():
		remote.submit(pin, code)
		return
	if timer.locked_for() > 0:
		_note.text = Strings.t("ui.break.locked", {"seconds": timer.locked_for()})
		return
	if timer.enter(code if pin == "" else pin) != "":
		_note.text = _wrong_text(timer.locked_for())
		return
	if phase == "task":
		_reward_left = 0.0  # ask for it straight away
	timer.save()
	phase = timer.phase()
	_show_phase()


## "12:05" for 725 seconds.
static func clock_text(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]


func _show_phase() -> void:
	var on := phase != "play"
	var changed := on != _root.visible
	_root.visible = on
	_note.text = ""
	match phase:
		"break":
			_title.text = Strings.t("ui.break.title")
			_body.text = Strings.t("ui.break.body")
			_clock.text = clock_text(timer.break_left())
			_clock.visible = true
			_button.text = Strings.t("ui.break.end")
		"task":
			_title.text = Strings.t("ui.break.task_title")
			var t := _task_shown()
			_title.text = Strings.t("ui.break.task_title") if int(t.total) < 2 else Strings.t("ui.break.task_title_of", {"n": t.number, "total": t.total})
			_body.text = Strings.t("ui.break.task_body_code" if t.codes else "ui.break.task_body", {"task": t.task})
			var prize := RewardSync.prize_name(t.prize, ItemRegistry.load_file()) if t.prize != "" else ""
			if int(t.minutes) > 0:
				_body.text += "\n" + Strings.t("ui.break.task_earns" if prize == "" else "ui.break.task_earns_prize", {"time": ParentPanel.minutes_text(t.minutes), "prize": prize})
			elif prize != "":
				_body.text += "\n" + Strings.t("ui.break.task_prize", {"prize": prize})
			_clock.visible = false
			_button.text = Strings.t("ui.break.approve")
	code_edit.visible = phase == "task" and bool(_task_shown().codes)
	if on:
		for p in get_tree().get_nodes_in_group(&"ui_panel"):
			if p.is_open() and not p is ParentWindow:
				p.set_open(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if not _parent_is_here():
			(code_edit if code_edit.visible else pin_edit).grab_focus()
	elif changed and not _parent_is_here():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if changed:
		showing_changed.emit(on)


## The task that is up: {task, number, total, minutes, codes: whether it has unlock codes, prize: the one chosen for it, or ""}.
func _task_shown() -> Dictionary:
	var out := {"task": "", "number": 1, "total": 1, "minutes": 0, "codes": false, "prize": ""}
	if governed():
		out.merge({"task": str(remote.state.get("task", "")), "number": JsonUtil.int_or(remote.state.get("number"), 1), "total": JsonUtil.int_or(remote.state.get("total"), 1),
			"minutes": JsonUtil.int_or(remote.state.get("minutes"), 0), "codes": remote.state.get("codes") is bool and remote.state.codes, "prize": BreakTime.clean_prize(remote.state.get("prize"))}, true)
	elif timer != null and timer.task_next < timer.mine.size():
		var t: Dictionary = timer.mine[timer.task_next]
		out.merge({"task": t.text, "number": timer.task_next + 1, "total": timer.mine.size(), "minutes": t.minutes, "codes": not (t.codes as Array).is_empty(), "prize": str(t.get("prize", ""))}, true)
	return out


## While showing, keys reach only the PIN and code boxes: nothing else in the world can be opened or used.
func _input(event: InputEvent) -> void:
	if not is_showing() or not event is InputEventKey or _parent_is_here():
		return
	if not pin_edit.has_focus() and not code_edit.has_focus():
		pin_edit.grab_focus()
	if event.is_pressed() and (event as InputEventKey).keycode in [KEY_ESCAPE, KEY_TAB]:
		get_viewport().set_input_as_handled()  # no menus, no focus hopping


## True while the parent settings are open over this screen.
func _parent_is_here() -> bool:
	return is_inside_tree() and get_tree().get_nodes_in_group(&"ui_panel").any(func(p: Node) -> bool: return p is ParentWindow and p.is_open())


func _unhandled_input(event: InputEvent) -> void:
	if is_showing() and (event is InputEventKey or event is InputEventMouseButton):
		get_viewport().set_input_as_handled()


func _on_reward(error: String) -> void:
	_asking = false
	if error == "":
		timer.reward_given()
		timer.save()
		_reward_left = 0.0
		reward_arrived.emit(str(rewards.last_prize.get("item", RewardSync.ITEM)), int(rewards.last_prize.get("count", 1)))
	else:
		_reward_left = 600.0 if error == "too_many" else 30.0  # try again later
	if REWARD_ERRORS.has(error):
		reward_problem.emit(Strings.t(REWARD_ERRORS[error]))


func _label(parent: Node, size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l
