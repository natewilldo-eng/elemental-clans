class_name PlayerTimes
extends VBoxContainer
## The list of who is in a world this PC hosts, with the time each has left and, after the PIN, what a parent can
## do for them now: end a break, approve a task or give more time. Shown in the parent settings (ParentPanel) and
## on the screen of a parent who hosts without playing (HostScreen).

## A parent pressed one of the buttons.
signal acted

var sync: ParentSync
## The clock of the player on this PC, or null if nobody plays on it.
var own: BreakTime
## False: only the list, no buttons.
var can_act := true

var _since := 0.0


func _ready() -> void:
	refresh()


func _process(delta: float) -> void:
	_since += delta
	if _since >= 1.0:
		_since = 0.0
		refresh()


## Everyone in the world: [[name, clock], ...].
func everyone() -> Array:
	var all: Array = []
	if own != null:
		all.append([Strings.t("ui.parent.you"), own])
	for peer: int in sync.clocks:
		all.append([sync.name_of(peer), sync.clocks[peer]])
	return all


## Shows the list as it is now. (Rows whose buttons stay the same are kept, so a click never misses.)
func refresh() -> void:
	var all := everyone()
	while get_child_count() > all.size():
		var last := get_child(-1)
		remove_child(last)
		last.queue_free()
	for i in all.size():
		var clock: BreakTime = all[i][1]
		var kind: Array = [clock.phase() if clock.enabled else "off", can_act]
		var row: HBoxContainer
		if i < get_child_count():
			row = get_child(i)
			if row.get_meta(&"clock") != clock or row.get_meta(&"kind") != kind:
				for c in row.get_children():
					row.remove_child(c)
					c.queue_free()
		else:
			row = HBoxContainer.new()
			add_child(row)
		if row.get_child_count() == 0:
			row.set_meta(&"clock", clock)
			row.set_meta(&"kind", kind)
			var l := Label.new()
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			row.add_child(l)
			if can_act:
				match kind[0]:
					"break":
						_button(row, clock, "ui.parent.p_end", clock.parent_end_break)
					"task":
						_button(row, clock, "ui.parent.p_approve", clock.finish_task)
					"play":
						_button(row, clock, "ui.parent.p_more", clock.give_minutes.bind(10))
		(row.get_child(0) as Label).text = "%s: %s" % [all[i][0], describe(clock)]


## What `clock` stands at, in words.
static func describe(clock: BreakTime) -> String:
	if not clock.enabled:
		return Strings.t("ui.parent.p_off")
	match clock.phase():
		"break":
			return Strings.t("ui.parent.p_break", {"left": ceili(clock.break_left() / 60.0)})
		"task":
			return Strings.t("ui.parent.p_task", {"task": clock.task})
	return Strings.t("ui.parent.p_play", {"left": ceili(clock.play_left() / 60.0)})


func _button(row: Control, clock: BreakTime, key: String, what: Callable) -> void:
	var b := Button.new()
	b.text = Strings.t(key)
	b.pressed.connect(func() -> void:
		what.call()
		clock.save()
		sync.refresh()
		refresh()
		acted.emit())
	row.add_child(b)
