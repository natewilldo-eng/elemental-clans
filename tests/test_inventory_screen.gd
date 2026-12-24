extends "res://tests/base_test.gd"

## The inventory screen: a real hotbar (the first 9 slots), slot moves the host checks, and
## right-click on a workbench opening crafting.


func _inv(items: Dictionary = {}) -> Inventory:
	var inv := Inventory.new(ItemRegistry.load_file())
	for item in items:
		inv.add(item, items[item])
	return inv


func test_new_items_land_in_the_hotbar_while_it_has_room() -> void:
	var inv := _inv()
	for item in ["dirt", "stone", "log", "planks", "glass", "leaves", "sapling", "workbench", "stick"]:
		inv.add(item, 1)
	for i in Inventory.HOTBAR_SIZE:
		assert_false(inv.slot(i).is_empty(), "hotbar slot %d filled" % (i + 1))
	inv.add("lantern", 1)
	assert_eq(inv.slot(Inventory.HOTBAR_SIZE).get("item"), "lantern", "a full hotbar: the backpack next")
	inv.add("dirt", 3)
	assert_eq(inv.slot(0), {"item": "dirt", "count": 4}, "more of an item joins its stack")


func test_moves_into_empty_slots_swap_and_stack() -> void:
	var inv := _inv({"dirt": 10, "stone": 5})  # dirt in slot 0, stone in slot 1
	var changes := [0]
	inv.changed.connect(func() -> void: changes[0] += 1)
	assert_true(inv.move(0, 20))
	assert_eq([inv.slot(0), inv.slot(20)], [{}, {"item": "dirt", "count": 10}], "into an empty slot")
	assert_true(inv.move(1, 20))
	assert_eq([inv.slot(1), inv.slot(20)], [{"item": "dirt", "count": 10}, {"item": "stone", "count": 5}], "swapped")
	inv.add("stone", 3)  # joins the stone stack in slot 20
	assert_eq(changes[0], 3)
	var max_dirt := inv.registry.max_stack("dirt")
	inv._slots[2] = {"item": "dirt", "count": max_dirt - 4}
	assert_true(inv.move(1, 2))
	assert_eq([inv.slot(1), inv.slot(2)], [{"item": "dirt", "count": 6}, {"item": "dirt", "count": max_dirt}],
		"stacked as far as it goes, the rest stays behind")
	assert_false(inv.move(1, 2), "onto a full stack: nothing")
	assert_false(inv.move(5, 6), "an empty slot does not move")
	assert_false(inv.move(1, 1))
	assert_false(inv.move(-1, 3))
	assert_false(inv.move(1, Inventory.SLOT_COUNT))
	assert_eq(inv.count("dirt"), 10 + max_dirt - 4, "nothing made or lost")


func _host_sync() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(12345, reg, Inventory.new(reg))
	host.add_child(c)
	var guest := Inventory.new(reg)
	guest.add("planks", 3)
	c.inventories[2] = guest
	var s := EditSync.new()
	host.add_child(s)
	s.building = c
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[2] = {"name": "Guest"}
	return {"c": c, "s": s, "guest": guest, "mm": mm, "sent": sent}


func test_host_checks_slot_moves() -> void:
	var h := _host_sync()
	var s: EditSync = h.s
	assert_false(s.handle_move(9, 0, 5), "not a player in this world")
	assert_false(s.handle_move(2, "0", 5), "malformed")
	assert_false(s.handle_move(2, 0, 99), "no such slot")
	assert_false(s.handle_move(2, 7, 8), "nothing there")
	assert_true(s.handle_move(2, 0, 30))
	assert_eq(h.guest.slot(30), {"item": "planks", "count": 3}, "the guest's own inventory")
	assert_true(h.c.inventory.slot(30).is_empty(), "the host's untouched")
	h.mm.players.erase(2)
	s.free()
	h.c.free()


func test_screen_click_picks_up_then_puts_down() -> void:
	var inv := _inv({"dirt": 2})
	var screen := InventoryScreen.new()
	screen.setup(inv, inv.registry)
	host.add_child(screen)
	var asked: Array = []
	screen.move_requested.connect(func(a: int, b: int, _n: int) -> void: asked.append([a, b]))
	screen.click(5)
	assert_eq(screen.held, -1, "an empty slot is not picked up")
	screen.click(0)
	assert_eq(screen.held, 0)
	screen.click(0)
	assert_eq(screen.held, -1, "clicked again: put back")
	screen.click(0)
	screen.click(12)
	assert_eq(asked, [[0, 12]], "asks to move it")
	assert_eq(screen.held, -1)
	screen.free()
	assert_eq(SlotView.text_for({}, inv.registry, "3"), "3")
	assert_eq(SlotView.text_for({"item": "dirt", "count": 2}, inv.registry, "1"), "1  %s\n2" % inv.registry.display_name("dirt"))
	assert_eq(SlotView.text_for({"item": "dirt", "count": 2}, inv.registry, "1", true), "1  2", "under a picture: key and count")


func test_part_of_a_stack_moves() -> void:
	var inv := _inv({"dirt": 40, "stone": 5})
	assert_true(inv.move(0, 20, 1))
	assert_eq([inv.slot(0).count, inv.slot(20).count], [39, 1])
	assert_true(inv.move(0, 20, 9))
	assert_eq([inv.slot(0).count, inv.slot(20).count], [30, 10])
	assert_false(inv.move(0, 1, 3), "a part never swaps")
	assert_false(inv.move(0, 0, 3) or inv.move(0, 21, -1) or inv.move(25, 21, 1) or inv.move(0, 99, 1))
	assert_true(inv.move(0, 1, 30), "all of it does")
	assert_eq([inv.slot(0).item, inv.slot(1).count], ["stone", 30])
	inv.add("dirt", 100)
	var full := range(36).filter(func(i: int) -> bool: return inv.slot(i).get("count") == 64)
	assert_false(inv.move(20, full[0], 1) and full[0] != 20, "a full stack takes no more")
	var chest := Inventory.new(inv.registry, 27)
	var had := inv.count("dirt")
	assert_true(inv.move_to(1, chest, 3, 2))
	assert_eq([chest.slot(3), inv.count("dirt")], [{"item": "dirt", "count": 2}, had - 2])
	assert_false(inv.move_to(0, chest, 3, 1), "another thing lies there")
	assert_false(inv.move_to(1, chest, 3, -5) or inv.move_to(1, chest, 27, 1))
	assert_true(chest.move_to(3, inv, 1, 1))
	assert_eq(chest.slot(3).count, 1)
	var h := _host_sync()
	assert_false(h.s.handle_move(2, 0, 5, "1") or h.s.handle_move(2, 0, 5, -1), "malformed")
	assert_true(h.s.handle_move(2, 0, 5, 1))
	assert_eq([h.guest.slot(0).count, h.guest.slot(5).count], [2, 1])
	h.mm.players.erase(2)
	h.s.free()
	h.c.free()


func test_right_click_picks_up_one_and_puts_one_down() -> void:
	var inv := _inv({"dirt": 9, "stone": 5})
	var screen := InventoryScreen.new()
	screen.setup(inv, inv.registry)
	host.add_child(screen)
	screen.move_requested.connect(func(a: int, b: int, n: int) -> void: inv.move(a, b, n))
	screen.set_open(true)
	screen.right_click(5)
	assert_eq(screen.held, -1, "nothing there")
	screen.right_click(0)
	assert_eq([screen.held, screen.held_amount], [0, 1])
	assert_eq(screen._slots[0]._label.text, "1 of 9")
	screen.right_click(0)
	screen.right_click(0)
	assert_eq(screen.held_amount, 3)
	screen.click(1)
	assert_eq([screen.held, inv.slot(1).item], [0, "stone"], "no swapping with a part: still held")
	screen.right_click(10)
	assert_eq([screen.held, screen.held_amount, inv.slot(10).count, inv.slot(0).count], [0, 2, 1, 8])
	screen.click(10)
	assert_eq([screen.held, inv.slot(10).count, inv.slot(0).count], [-1, 3, 6])
	screen.right_click(0, true)
	assert_eq(screen.held_amount, 3, "half")
	screen.click(0)
	assert_eq(screen.held, -1, "put back")
	screen.click(1)
	for i in 5:
		screen.right_click(20 + i)
	assert_eq([screen.held, inv.count("stone"), inv.slot(24).count, inv.slot(1)], [-1, 5, 1, {}], "dealt out one by one")
	screen.set_open(false)
	screen.free()


func test_hotbar_places_what_is_in_the_selected_slot() -> void:
	var inv := _inv({"stick": 2, "lantern": 1})  # slot 0: stick, slot 1: lantern
	var b := BlockInteractor.new()
	b.inventory = inv
	assert_eq(b.selected_item(), "stick")
	b.select(1)
	assert_eq(b.selected_item(), "lantern")
	b.select(42)
	assert_eq(b.selected, Inventory.HOTBAR_SIZE - 1, "only hotbar slots")
	assert_eq(b.selected_item(), "")
	b.free()


func test_the_recipe_book_lists_ready_recipes_first_with_what_the_rest_still_need() -> void:
	var inv := _inv({"planks": 5, "log": 1})
	var crafter := Crafter.load_file(inv.registry)
	crafter.season = Christmas.NAME  # (when there is the most to make)
	var entries := InventoryScreen.book_entries(crafter, inv, [])
	assert_eq(entries.size(), crafter.recipe_ids().size(), "every recipe")
	var seen_waiting := false
	for e: Dictionary in entries:
		if not e.ready:
			seen_waiting = true
		assert_false(e.ready and seen_waiting, "ready ones all come first")
	var by_id := {}
	for e: Dictionary in entries:
		by_id[e.id] = e
	assert_true(by_id.workbench.ready)
	assert_false(by_id.bed.ready, "a bed needs a workbench and leaves")
	assert_eq(by_id.bed.missing, {"planks": 1, "leaves": 4})
	assert_true(InventoryScreen.row_text(crafter, by_id.bed).contains(Strings.t("ui.craft.workbench_tag")))
	assert_true(InventoryScreen.row_text(crafter, by_id.bed).contains("still needs 1 Planks, 4 Leaves"), InventoryScreen.row_text(crafter, by_id.bed))
	inv.add("leaves", 4)
	inv.add("planks", 1)
	var at_bench: Dictionary = InventoryScreen.book_entries(crafter, inv, []).filter(func(e: Dictionary) -> bool: return e.id == "bed")[0]
	assert_eq(at_bench.error, "missing_station")
	assert_eq(InventoryScreen.row_text(crafter, at_bench).get_slice("\n", 1), Strings.t("ui.craft.needs_workbench"), "has it all: just needs a workbench")
	assert_true(InventoryScreen.book_entries(crafter, inv, ["workbench"]).filter(func(e: Dictionary) -> bool: return e.id == "bed")[0].ready)
	assert_eq(crafter.missing_items(inv, "bed"), {})


func test_every_recipe_is_in_a_category() -> void:
	var crafter := Crafter.load_file(ItemRegistry.load_file())
	var used := {}
	for id: String in crafter.recipe_ids():
		var c: String = crafter.recipes[id].category
		assert_true(c in InventoryScreen.CATEGORIES.slice(2), "%s: '%s'" % [id, c])
		used[c] = true
		if c == "christmas":
			assert_eq(crafter.recipes[id].season, Christmas.NAME, id)
	assert_eq(used.size(), InventoryScreen.CATEGORIES.size() - 2, "none is empty")
	for c in InventoryScreen.CATEGORIES:
		assert_true(Strings.t("ui.craft.cat.%s" % c) != "ui.craft.cat.%s" % c, c)


func test_searching_the_recipe_book() -> void:
	var inv := _inv({"planks": 5, "log": 1})
	var crafter := Crafter.load_file(inv.registry)
	crafter.season = Christmas.NAME
	var all := InventoryScreen.book_entries(crafter, inv, [])
	var ids := func(category: String, text: String) -> Array:
		return InventoryScreen.filtered(crafter, all, category, text).map(func(e: Dictionary) -> String: return e.id)
	assert_eq(ids.call("all", "").size(), all.size())
	assert_eq(ids.call("all", "  ").size(), all.size())
	var beds: Array = ids.call("all", "BED")
	for id in ["bed", "cat_bed", "pet_bed"]:
		assert_true(id in beds, id)
	assert_eq(ids.call("tools", "axe stone")[0], "stone_axe", "words in any order")
	assert_false("bed" in ids.call("tools", ""))
	assert_true(ids.call("ready", "").all(func(id: String) -> bool: return crafter.can_craft(inv, id, []) == ""))
	assert_true("workbench" in ids.call("ready", ""))
	var planks: Array = ids.call("all", "planks")
	assert_true(planks.find("planks_from_pine") < planks.find("chest"), "what is called that first, then what is made of it")
	assert_eq(ids.call("all", "zzz"), [])


func test_typing_in_the_search_box() -> void:
	var inv := _inv({"planks": 5})
	var craft := CraftSync.new()
	craft.crafter = Crafter.load_file(inv.registry)
	host.add_child(craft)
	var screen := InventoryScreen.new()
	screen.setup(inv, inv.registry, craft)
	host.add_child(screen)
	var mode := Input.mouse_mode
	var press := func(key: int, letter: int = 0) -> void:
		var ev := InputEventKey.new()
		ev.keycode = key as Key
		ev.physical_keycode = key as Key
		ev.unicode = letter
		ev.pressed = true
		host.get_viewport().push_input(ev)
	screen.set_open(true)
	assert_false((screen._category_buttons.christmas as Button).visible, "not in this season")
	screen.show_category("food")
	assert_true(screen.book_rows.clover_tea.visible and not screen.book_rows.chest.visible)
	screen.search.grab_focus()
	for l in "chest":
		press.call(l.to_upper().unicode_at(0), l.unicode_at(0))
	await host.get_tree().process_frame  # (the box tells of its new text a moment later)
	assert_eq([screen.is_open(), screen.search.text, screen.category], [true, "chest", "all"], "C and E are letters here")
	assert_true(screen.book_rows.chest.visible and not screen.book_rows.clover_tea.visible)
	press.call(KEY_ENTER)
	assert_eq([screen.chosen, screen.search.has_focus()], ["chest", false], "Enter picks it")
	screen.search.grab_focus()
	press.call(KEY_ESCAPE)
	assert_eq([screen.is_open(), screen.search.text, screen.search.has_focus()], [true, "", false], "Esc: out of the search first")
	screen.search.grab_focus()
	press.call(KEY_TAB)
	assert_false(screen.is_open(), "Tab closes it from there too")
	assert_true(host.get_viewport().gui_get_focus_owner() == null)
	screen.set_open(true)
	screen.search.text = "zzz"
	screen._on_search("zzz")
	assert_true(screen._nothing.visible)
	screen.set_open(false)
	screen.free()
	craft.free()
	Input.mouse_mode = mode


func test_e_opens_the_inventory_only_with_nothing_to_interact_with() -> void:
	var inv := _inv()
	var screen := InventoryScreen.new()
	screen.setup(inv, inv.registry)
	host.add_child(screen)
	var prompt_script := load("res://scripts/ui/interact_prompt.gd")
	assert_true(prompt_script.new().has_signal("nothing_in_view"), "the prompt tells the world when E has no target")
	var mode := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for key in [KEY_E, KEY_TAB, KEY_I]:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		ev.pressed = true
		if key != KEY_E:
			screen._input(ev)  # Tab and I open it themselves
		else:
			screen.set_open(true)  # (the world opens it when the prompt says nothing is in view)
		assert_true(screen.is_open(), "key %d opens it" % key)
		screen._input(ev)
		assert_false(screen.is_open(), "and the same key closes it")
	screen.free()
	Input.mouse_mode = mode


func test_focus_never_leaves_the_player_stuck() -> void:
	# A control with keyboard focus takes the keys (Tab moved focus instead of closing the screen) and
	# makes the player count as typing (no moving) until the screen was closed and opened again.
	var inv := _inv({"planks": 5})
	var craft := CraftSync.new()
	craft.crafter = Crafter.load_file(inv.registry)
	host.add_child(craft)
	var screen := InventoryScreen.new()
	screen.setup(inv, inv.registry, craft)
	host.add_child(screen)
	var mode := Input.mouse_mode
	var buttons := screen.find_children("*", "BaseButton", true, false)
	assert_true(buttons.size() > 3, "the craft button and recipe rows")
	for b: BaseButton in buttons:
		assert_eq(b.focus_mode, Control.FOCUS_NONE, "%s works by mouse only" % b.name)
	var other := Button.new()  # some other control that can hold focus
	host.add_child(other)
	other.grab_focus()
	screen.set_open(true)
	assert_true(host.get_viewport().gui_get_focus_owner() == null, "opening clears focus")
	other.grab_focus()  # focus drifts somewhere while it is open
	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.keycode = KEY_TAB
	tab.pressed = true
	host.get_viewport().push_input(tab)
	assert_false(screen.is_open(), "Tab still closes it")
	assert_true(host.get_viewport().gui_get_focus_owner() == null, "and closing clears focus")
	# Typing in a text box: its letters are not taken.
	var text := LineEdit.new()
	host.add_child(text)
	screen.set_open(true)
	text.grab_focus()
	var e := InputEventKey.new()
	e.physical_keycode = KEY_E
	e.keycode = KEY_E
	e.pressed = true
	screen._input(e)
	assert_true(screen.is_open(), "E typed in a text box does not close it")
	screen.set_open(false)
	for n in [text, other, screen, craft]:
		n.free()
	Input.mouse_mode = mode
