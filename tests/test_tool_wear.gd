extends "res://tests/base_test.gd"
## S6-2: pickaxes, axes and shovels wear out with use, are never lost, and are mended at a workbench.

const SEED := 12345
const PICK := "wood_pickaxe"


func _inv(items: Dictionary) -> Inventory:
	var inv := Inventory.new(ItemRegistry.load_file())
	for item: String in items:
		inv.add(item, items[item])
	return inv


## A host at a workbench (or not) with `inv`: {c, s, body}.
func _bench(inv: Inventory, workbench: bool = true) -> Dictionary:
	var c := BuildingController.new()
	c.setup(SEED, inv.registry, inv)
	c.digging = Digging.load_file(inv.registry)
	host.add_child(c)
	var y := TerrainGenerator.height_at(SEED, 0, 0) + 1
	if workbench:
		c.world_edit(Vector3i(1, y, 0), BlockLibrary.WORKBENCH)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(0, y, 0)
	var s := CraftSync.new()
	host.add_child(s)
	s.attach(c, Crafter.load_file(inv.registry), 1)
	s.player_for = func(_id: int) -> Node3D: return body
	return {"c": c, "s": s, "body": body}


func _free(w: Dictionary) -> void:
	for k: String in w:
		w[k].free()


func test_every_digging_tool_wears_and_can_be_mended() -> void:
	var reg := ItemRegistry.load_file()
	for item: String in reg.item_ids():
		if reg.dig_kind(item) != "" and item != PalmFan.ITEM:  # (a leaf fan goes four times a second: it never wears)
			assert_true(reg.uses(item) >= 75, item)
			assert_false(reg.mend_cost(item).is_empty(), item)
			for i: String in reg.mend_cost(item):
				assert_true(reg.has_item(i), i)
		else:
			assert_eq(reg.uses(item), 0, item)


func test_only_the_right_block_wears_the_tool_in_hand() -> void:
	var inv := _inv({PICK: 1, "stone_pickaxe": 1})
	var w := _bench(inv, false)
	var c: BuildingController = w.c
	var now := [0]
	c.clock = func() -> int: return now[0]
	var top := Vector3i(20, TerrainGenerator.height_at(SEED, 20, 0) + 1, 0)
	for i in 5:
		c.world_edit(top + Vector3i(0, i, 0), TerrainGenerator.STONE)
	c.world_edit(top + Vector3i(0, 5, 0), TerrainGenerator.LEAVES)
	assert_true(c.request_edit(top + Vector3i(0, 5, 0), TerrainGenerator.AIR, null, 0).ok)
	assert_eq(inv.uses_left(0), 75, "leaves do not wear a pickaxe")
	now[0] = 5000
	assert_true(c.request_edit(top + Vector3i(0, 4, 0), TerrainGenerator.AIR, null, 0).ok)
	assert_eq([inv.uses_left(0), inv.uses_left(1)], [74, 200], "only the one in hand")
	now[0] = 5500
	assert_eq(c.request_edit(top + Vector3i(0, 3, 0), TerrainGenerator.AIR, null, 0).error, "too_soon", "as fast as the one in hand")
	assert_eq(inv.uses_left(0), 74, "a refused break costs nothing")
	assert_true(c.request_edit(top + Vector3i(0, 3, 0), TerrainGenerator.AIR, null, 1).ok, "the stone one is quicker")
	inv._slots[0].wear = 74
	now[0] = 9000
	assert_true(c.request_edit(top + Vector3i(0, 2, 0), TerrainGenerator.AIR, null, 0).ok)
	assert_eq(inv.uses_left(0), 0)
	assert_eq(inv.slot(0).item, PICK, "worn out, but still there")
	assert_eq(inv.working_item(0), "")
	now[0] = 10000
	assert_eq(c.request_edit(top + Vector3i(0, 1, 0), TerrainGenerator.AIR, null, 0).error, "too_soon", "no better than a bare hand")
	now[0] = 12000
	assert_true(c.request_edit(top + Vector3i(0, 1, 0), TerrainGenerator.AIR, null, 0).ok, "but it still digs")
	assert_eq(inv.uses_left(0), 0)
	_free(w)


func test_mending_at_a_workbench() -> void:
	var inv := _inv({PICK: 1, "planks": 3, "stick": 1})
	var w := _bench(inv)
	var s: CraftSync = w.s
	assert_eq(s.handle_mend(1, 0).error, "not_worn")
	inv.wear(0)
	assert_eq(s.handle_mend(1, 0), {"item": PICK, "error": ""})
	assert_eq([inv.uses_left(0), inv.count("planks")], [75, 1])
	assert_eq(inv.slot(0), {"item": PICK, "count": 1})
	inv.wear(0)
	assert_eq(s.handle_mend(1, 0).error, "missing_items")
	assert_eq([inv.uses_left(0), inv.count("planks")], [74, 1], "nothing taken")
	for bad: Variant in [1, 2, 9, -1, 400, "0", null]:
		assert_true(s.handle_mend(1, bad).error in ["no_tool", "malformed"], str(bad))
	assert_eq(s.handle_mend(7, 0).error, "not_joined")
	_free(w)
	inv.add("planks", 9)
	w = _bench(inv, false)
	assert_eq(w.s.handle_mend(1, 0).error, "missing_station")
	_free(w)


func test_wear_goes_with_the_tool() -> void:
	var inv := _inv({PICK: 2})
	inv.wear(0)
	assert_true(inv.move(0, 1), "a worn and a new one change places")
	assert_eq([inv.uses_left(0), inv.uses_left(1)], [75, 74])
	assert_false(inv.move(5, 0))
	var chest := Inventory.new(inv.registry, 3)
	assert_true(inv.send_to(1, chest))
	assert_eq(chest.uses_left(0), 74)
	assert_true(inv.slot(1).is_empty())
	assert_true(chest.move_to(0, inv, 0), "changing places between a chest and a pack")
	assert_eq([chest.uses_left(0), inv.uses_left(0)], [75, 74])
	chest.add("dirt", 128)
	assert_false(inv.send_to(0, chest), "no room")
	assert_eq(inv.uses_left(0), 74)
	# Saved and sent.
	var back := Inventory.from_dict(JSON.parse_string(JSON.stringify(inv.to_dict())), inv.registry)
	assert_eq(back.uses_left(0), 74)
	var odd := Inventory.from_dict({"slots": [{"item": PICK, "count": 1, "wear": 9999}, {"item": "dirt", "count": 2, "wear": 5},
		{"item": PICK, "count": 1, "wear": "x"}, {"item": PICK, "count": 1, "wear": -4}]}, inv.registry)
	assert_eq([odd.uses_left(0), odd.uses_left(1), odd.uses_left(2), odd.uses_left(3)], [0, -1, 75, 75])
	assert_eq(odd.slot(1), {"item": "dirt", "count": 2})


func test_the_pack_shows_wear_and_mends() -> void:
	var inv := _inv({PICK: 1, "planks": 5})
	for i in 30:
		inv.wear(0)
	var w := _bench(inv)
	var screen := InventoryScreen.new()
	screen.setup(inv, inv.registry, w.s, w.body)
	host.add_child(screen)
	screen.set_open(true)
	assert_near(screen._slots[0].left, 0.6)
	assert_near(screen._slots[1].left, -1.0)
	screen.click(0)
	assert_true(screen.holds_tool())
	assert_eq(screen._craft_button.text, Strings.t("tool.mend"))
	assert_false(screen._craft_button.disabled)
	screen.craft_chosen()
	assert_eq([inv.uses_left(0), inv.count("planks")], [75, 3])
	assert_true(screen._craft_button.disabled, "nothing to mend now")
	screen.click(0)
	assert_eq(screen._craft_button.text, Strings.t("ui.craft.button"))
	screen.free()
	_free(w)


func test_older_worlds_keep_their_tools_as_worn_as_they_were() -> void:
	var reg := ItemRegistry.load_file()
	var slots := [{"item": "stone_pickaxe", "count": 1, "wear": 250}, {"item": PICK, "count": 1, "wear": 150}, {"item": PICK, "count": 1, "wear": 149}]
	var inv := Inventory.from_dict({"format_version": 3, "slots": slots}, reg)
	assert_eq([inv.uses_left(0), inv.uses_left(1), inv.uses_left(2)], [75, 0, 1])
	assert_eq(Inventory.from_dict(inv.to_dict(), reg).uses_left(0), 75, "only once")
