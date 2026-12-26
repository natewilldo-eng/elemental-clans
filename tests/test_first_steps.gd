extends "res://tests/base_test.gd"
## S6-14: a new player's first steps, and the tabs that lead from each panel to the others.

const PATH := "user://test_first_steps.cfg"

var _reg := ItemRegistry.load_file()


func _own_settings() -> void:
	GameSettings.path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	GameSettings.path = "user://settings.cfg"


func test_every_step_can_be_done_and_has_words() -> void:
	var pack := Inventory.new(_reg)
	var crafter := Crafter.load_file(_reg)
	for step: Dictionary in FirstSteps.steps():
		assert_true(Strings.has(step.words), step.id)
		assert_false(FirstSteps.is_done(step, Booklet.empty(), 0.0, pack, {}), "not before it is: " + step.id)
		if step.has("fact"):
			assert_true(step.fact in Booklet.SETS + Booklet.COUNTS, step.id)
		for item: String in step.get("any", []):
			assert_true(crafter.recipe_ids().any(func(r: String) -> bool: return crafter.recipes[r].outputs.has(item)), "can be made: " + item)
	pack.add("birch_log", 1)
	pack.add("berries", 1)
	var r := Booklet.empty()
	Booklet.add(r, "made", "planks")
	Booklet.add(r, "made", "torch")
	Booklet.add(r, "made", "workbench")
	Booklet.add(r, "made", "stone_axe")
	Booklet.add(r, "made", "bed")
	Booklet.add(r, "friends", "cat")
	r.counts.placed = 1
	for step: Dictionary in FirstSteps.steps():
		assert_true(FirstSteps.is_done(step, r, 50.0, pack, {"InventoryScreen": true, "BookletPanel": true}), step.id)
	assert_eq([FirstSteps.start(Booklet.empty()), FirstSteps.start(r)], [0, FirstSteps.DONE], "who has played before is left alone")


func test_the_card_goes_from_step_to_step_and_can_be_put_away() -> void:
	_own_settings()
	var pack := Inventory.new(_reg)
	var b := BookletSync.new()
	b.is_host = false
	b.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	host.add_child(b)
	var card := FirstStepsCard.new()
	card.setup(b, pack, null)
	host.add_child(card)
	card.check()
	assert_eq([card.step, card.is_showing()], [FirstSteps.UNDECIDED, false], "not before the booklet is here")
	b.receive(Booklet.empty())
	card.check()
	assert_eq([card.step, card.is_showing()], [0, true])
	card.check()
	assert_eq(card.step, 0, "nothing done yet")
	card._walked = 20.0
	card.check()
	assert_true(card._title.text.begins_with(FirstStepsCard.DONE_MARK), "ticked off first")
	card.check()
	assert_eq([card.step, card._text.text], [1, Strings.t("first.wood")])
	card.set_shown(false)
	assert_false(card.is_showing())
	card.free()
	# It goes on where it was.
	card = FirstStepsCard.new()
	card.setup(b, pack, null)
	host.add_child(card)
	assert_eq([card.step, card.is_showing()], [1, true])
	card._go_to(FirstSteps.steps().size() - 1)
	card._opened["BookletPanel"] = true
	card.check()
	card.check()
	assert_eq([card.step, card._text.text], [FirstSteps.DONE, Strings.t("first.done")])
	card._process(0.1)
	assert_true(card.is_showing(), "the last words stay a while")
	card._process(FirstStepsCard.LAST_SECONDS)
	assert_false(card.is_showing())
	card.set_shown(false)
	card.set_shown(true)
	assert_eq([card.step, card.is_showing()], [0, true], "turned on again: from the beginning")
	card.free()
	# Somebody who has played before.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var r := Booklet.empty()
	Booklet.add(r, "friends", "cat")
	b.receive(r)
	card = FirstStepsCard.new()
	card.setup(b, pack, null)
	host.add_child(card)
	card.check()
	card._process(0.1)
	assert_eq([card.step, card.is_showing()], [FirstSteps.DONE, false])
	card.free()
	b.free()
	_cleanup()


func test_tabs_lead_from_panel_to_panel() -> void:
	var inv := InventoryScreen.new()
	inv.name = "InventoryScreen"
	inv.setup(Inventory.new(_reg), _reg)
	host.add_child(inv)
	var settings := SettingsWindow.new()
	settings.name = "SettingsWindow"
	host.add_child(settings)
	var tabs := PanelTabs.new()
	tabs.add_panel(inv)
	tabs.add_panel(settings)
	host.add_child(tabs)
	tabs.refresh()
	assert_false(tabs._row.visible, "only over an open panel")
	inv.set_open(true)
	tabs.refresh()
	assert_true(tabs._row.visible)
	(tabs.buttons.SettingsWindow as Button).pressed.emit()
	assert_eq([inv.is_open(), settings.is_open()], [false, true])
	assert_eq([tabs.buttons.SettingsWindow.button_pressed, tabs.buttons.InventoryScreen.button_pressed], [true, false])
	(tabs.buttons.SettingsWindow as Button).pressed.emit()
	assert_true(settings.is_open(), "the tab you are on does nothing")
	tabs.choose("Recipes")
	assert_eq([inv.is_open(), settings.is_open()], [true, false])
	tabs.choose("PetsPanel")
	assert_true(inv.is_open(), "a panel that is not there")
	inv.set_open(false)
	tabs.refresh()
	assert_false(tabs._row.visible)
	for t: Array in PanelTabs.TABS:
		assert_true(Strings.has(t[2]), t[2])
	for n: Node in [tabs, settings, inv]:
		n.free()
