extends "res://tests/base_test.gd"
## S6-13: packs to wear: the room they give, that nothing is ever lost with them, and how others see them.

var _reg := ItemRegistry.load_file()


func _items(inv: Inventory) -> Dictionary:
	var out := {}
	for i in inv.slot_count():
		var s := inv.slot(i)
		if not s.is_empty():
			out[s.item] = int(out.get(s.item, 0)) + int(s.count)
	if inv.bag != "":
		out[inv.bag] = int(out.get(inv.bag, 0)) + 1
	return out


func test_a_pack_gives_room_while_it_is_worn() -> void:
	var inv := Inventory.new(_reg)
	inv.add("stone", 5)
	inv.add("travel_pack", 1)
	assert_false(inv.put_on(0), "a stone is no pack")
	assert_false(inv.take_off(), "nothing on")
	assert_true(inv.put_on(1))
	assert_eq([inv.bag, inv.slot_count(), inv.count("travel_pack")], ["travel_pack", Inventory.SLOT_COUNT + 9, 0])
	inv.add("big_travel_pack", 1)
	assert_true(inv.put_on(1), "the bigger one over it")
	assert_eq([inv.bag, inv.slot_count(), inv.slot(1).item], ["big_travel_pack", Inventory.SLOT_COUNT + 18, "travel_pack"], "the small one comes back")
	assert_eq(_reg.room("big_travel_pack"), Inventory.MAX_ROOM)
	assert_true(inv.take_off())
	assert_eq([inv.bag, inv.slot_count()], ["", Inventory.SLOT_COUNT])
	assert_eq(_items(inv), {"stone": 5, "travel_pack": 1, "big_travel_pack": 1})


func test_nothing_is_lost_when_it_comes_off() -> void:
	var inv := Inventory.new(_reg)
	inv.add("big_travel_pack", 1)
	inv.put_on(0)
	inv.add("dirt", 64 * Inventory.SLOT_COUNT)
	inv.add("wood_pickaxe", 1)
	inv.wear(Inventory.SLOT_COUNT)
	var had := _items(inv)
	assert_false(inv.take_off(), "no room for what is in it")
	assert_eq([_items(inv), inv.slot_count()], [had, 54], "and nothing has changed")
	inv.remove("dirt", 64)
	assert_false(inv.take_off(), "room for the pickaxe, not for the pack")
	inv.remove("dirt", 64)
	had = _items(inv)
	assert_true(inv.take_off())
	assert_eq(_items(inv), had)
	assert_true(range(36).any(func(i: int) -> bool: return inv.slot(i).get("wear") == 1), "the pickaxe as worn as it was")
	# A smaller one over a bigger one, with too much in it.
	var full := Inventory.new(_reg)
	full.add("big_travel_pack", 1)
	full.put_on(0)
	full.add("travel_pack", 1)
	full.add("dirt", 64 * 53)
	had = _items(full)
	assert_false(full.put_on(0))
	assert_eq(_items(full), had)


func test_it_is_kept_and_sent() -> void:
	var inv := Inventory.new(_reg)
	inv.add("travel_pack", 1)
	inv.put_on(0)
	inv.add("dirt", 64 * 40)
	var json: Variant = JSON.parse_string(JSON.stringify(inv.to_dict()))
	var back := Inventory.from_dict(json, _reg)
	assert_eq([back.bag, back.slot_count(), back.count("dirt")], ["travel_pack", 45, 64 * 40])
	assert_eq(back.duplicate_inventory().slot_count(), 45)
	var view := Inventory.new(_reg)
	view.replace_with(back)
	assert_eq([view.bag, view.slot_count()], ["travel_pack", 45])
	assert_false(view.take_off())
	view.remove("dirt", 64 * 10)
	assert_true(view.take_off())
	assert_eq(view.slot_count(), 36)
	json.bag = "stone"
	assert_eq([Inventory.from_dict(json, _reg).bag, Inventory.from_dict(json, _reg).slot_count()], ["", 36], "nonsense is no pack")


func test_a_guest_asks_the_host_and_everyone_sees_it() -> void:
	var c := BuildingController.new()
	c.setup(1, _reg, Inventory.new(_reg))
	host.add_child(c)
	var s := EditSync.new()
	s.is_host = true
	s.building = c
	host.add_child(s)
	var told: Array = []
	s.bag_changed.connect(func(peer: int) -> void: told.append(peer))
	c.inventory.add("travel_pack", 1)
	s.request_bag(3)
	assert_eq(told, [], "nothing in that slot")
	s.request_bag(0)
	assert_eq([told, c.inventory.bag], [[1], "travel_pack"])
	s.request_bag(-1)
	assert_eq([told, c.inventory.bag], [[1, 1], ""])
	assert_false(s.handle_bag(1, "0"))
	assert_false(s.handle_bag(99, 0), "nobody it knows")
	s.free()
	c.free()
	# On the back, under what was won.
	assert_eq(Accessories.with_pack([] as Array[String], "travel_pack"), ["pack:travel_pack"])
	assert_eq(Accessories.with_pack(["star_cape"] as Array[String], "travel_pack"), ["star_cape"])
	assert_eq(Accessories.with_pack(["straw_hat"] as Array[String], "stone"), ["straw_hat"])
	for item: String in _reg.item_ids():
		assert_eq(_reg.room(item) > 0, not Accessories.boxes_of(Accessories.PACK_PREFIX + item).is_empty(), item)
	assert_true(Accessories.boxes_of("star_cape").size() > 1)
	assert_eq(Accessories.boxes_of("backpack"), Accessories.all()["backpack"].boxes, "the dress-up one is another")


func test_the_window_has_a_place_for_it() -> void:
	var inv := Inventory.new(_reg)
	inv.add("stone", 5)
	inv.add("travel_pack", 1)
	var screen := InventoryScreen.new()
	screen.setup(inv, _reg)
	host.add_child(screen)
	screen.bag_requested.connect(func(slot: int) -> void: assert_true(inv.take_off() if slot < 0 else inv.put_on(slot)))
	screen.set_open(true)
	var shown := func() -> int: return screen._slots.filter(func(v: SlotView) -> bool: return v.visible).size()
	assert_eq(shown.call(), 36)
	screen.click(0)
	screen.click(InventoryScreen.BACK)
	assert_eq(inv.bag, "", "a stone does not go on a back")
	assert_true(screen._back_note.text.contains(Strings.t("ui.inventory.back_not")))
	screen.click(1)
	screen.click(InventoryScreen.BACK)
	assert_eq([inv.bag, shown.call()], ["travel_pack", 45])
	inv.add("dirt", 64 * 44)
	screen.click(InventoryScreen.BACK)
	assert_eq(inv.bag, "travel_pack")
	assert_true(screen._back_note.text.contains(Strings.t("ui.inventory.back_full")))
	inv.remove("dirt", 64 * 20)
	screen.click(InventoryScreen.BACK)
	assert_eq([inv.bag, shown.call()], ["", 36])
	screen.set_open(false)
	screen.free()
	assert_true(ItemIcons.image_for("travel_pack", _reg).get_used_rect().size.x > 20)
	assert_true(ItemIcons.image_for("big_travel_pack", _reg).get_used_rect().size.x > 20)
