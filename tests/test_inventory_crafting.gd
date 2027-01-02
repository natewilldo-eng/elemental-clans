extends "res://tests/base_test.gd"

var _reg: ItemRegistry = ItemRegistry.load_file()
var _crafter: Crafter = Crafter.load_file(_reg)


func _inv(slots: int = Inventory.SLOT_COUNT) -> Inventory:
	return Inventory.new(_reg, slots)


# --- data files ---------------------------------------------------------------------------

func test_item_and_recipe_data_is_sound() -> void:
	assert_true(_reg.item_ids().size() >= 10)
	assert_true(_crafter.recipe_ids().size() >= 5)
	var problems := _crafter.validate()
	assert_eq(problems.size(), 0, str(problems))


func test_block_ids_are_unique_and_valid() -> void:
	var seen := {}
	for id in _reg.item_ids():
		var b := _reg.block_id(id)
		if b == -1:
			continue
		assert_true(b > 0 and b <= WorldEditLog.MAX_BLOCK_ID, "%s has bad block id %d" % [id, b])
		assert_false(seen.has(b), "block id %d used twice (%s, %s)" % [b, id, seen.get(b)])
		seen[b] = id
	assert_eq(_reg.item_for_block(4), "planks")
	assert_eq(_reg.item_for_block(9999), "")


func test_every_recipe_output_is_reachable() -> void:
	# Order-independent: an item is obtainable if it is a raw material, or some recipe makes it from
	# obtainable inputs. Catches dead-end content (e.g. a recipe whose input nothing produces).
	# Raw materials: what the terrain grows or holds (wildflowers grow in the meadow; birch, pine,
	# moss and the elderwood of the Ancient Grove come with terrain v4).
	var obtainable := {"log": true, "stone": true, "sand": true, "leaves": true, "dirt": true, "wildflower": true,
		"birch_log": true, "coral_gold": true, "pine_log": true, "elder_log": true, "moss": true, "fern": true, "glowcap": true, "driftwood": true, "fallen_log": true,
		"sea_stone": true, "city_stone": true, "vines": true, "bush": true, "berries": true,
		"tall_grass": true, "clover": true, "skystone": true, "coal": true, "iron_ore": true, "moonsilver_ore": true, "sunstone": true, "light_thread": true, "ring_crystal": true, "rose_crystal": true, "shroom_stem": true, "deep_stone": true, "cloudbell": true, "spirestone": true, "storm_glass": true, "frost_stone": true, "palm_log": true, "palm_leaves": true, "sun_tile": true, "water_bucket": true, "cactus_fruit": true, "sea_glass": true,  "light_shard": true, "light_crystal": true,
		"reeds": true, "beach_grass": true, "snow": true, "sapling": true, "wheat_seeds": true, "carrot_seeds": true, "bean_seeds": true, "wheat": true, "carrots": true, "beans": true, "honey": true, "pine_sapling": true, "pine_needles": true}  # (honey: villages; clover: a bonus from grass blocks; skystone: the Highlands)
	var changed := true
	while changed:
		changed = false
		if obtainable.has(Fishing.ROD):  # S8-9: what bites, once one can make a rod
			for item: String in Fishing.things():
				if not obtainable.has(item):
					obtainable[item] = true
					changed = true
		for id in _crafter.recipe_ids():
			var r: Dictionary = _crafter.recipes[id]
			var ok := true
			for item in r["inputs"]:
				if not obtainable.has(item):
					ok = false
			if ok:
				for item in r["outputs"]:
					if not obtainable.has(item):
						obtainable[item] = true
						changed = true
	for id in _crafter.recipe_ids():
		for item in _crafter.recipes[id]["inputs"]:
			assert_true(obtainable.has(item), "recipe %s needs %s, which nothing can produce" % [id, item])
		for item in _crafter.recipes[id]["outputs"]:
			assert_true(obtainable.has(item), "%s is not craftable from raw materials" % item)


func test_a_real_play_through_crafts_a_lantern() -> void:
	var inv := _inv(40)
	inv.add("log", 3)
	inv.add("sand", 4)
	assert_true(_crafter.craft(inv, "planks_from_log", [], 3)["ok"]) # 12 planks
	assert_true(_crafter.craft(inv, "workbench")["ok"])               # 4 planks -> workbench
	assert_true(_crafter.craft(inv, "sticks")["ok"])                  # 2 planks -> 4 sticks
	assert_true(_crafter.craft(inv, "glass", ["kiln"])["ok"])         # 4 sand -> 4 glass (at a kiln, S4-5)
	assert_true(_crafter.craft(inv, "lantern", ["workbench"])["ok"])  # 4 glass + 1 stick
	assert_eq(inv.count("lantern"), 1)
	assert_eq(inv.count("stick"), 3)
	assert_eq(inv.count("planks"), 6)


# --- inventory ---------------------------------------------------------------------------

func test_add_stacks_and_overflows() -> void:
	var inv := _inv(2)
	assert_eq(inv.add("dirt", 100), 0)
	assert_eq(inv.count("dirt"), 100)
	assert_eq(inv.slot(0)["count"], 64)
	assert_eq(inv.slot(1)["count"], 36)
	assert_eq(inv.add("dirt", 40), 12, "capacity is 128, so only 28 more fit and 12 are left over")
	assert_eq(inv.count("dirt"), 128)


func test_add_fills_existing_stack_before_new_slot() -> void:
	var inv := _inv(3)
	inv.add("stone", 10)
	inv.add("dirt", 1)
	inv.add("stone", 5)
	assert_eq(inv.slot(0)["count"], 15)
	assert_eq(inv.slot(1)["item"], "dirt")


func test_unknown_items_and_bad_amounts() -> void:
	var inv := _inv()
	assert_eq(inv.add("unobtainium", 5), 5, "unknown item: nothing added, all left over")
	assert_eq(inv.add("dirt", 0), 0)
	assert_eq(inv.add("dirt", -5), 0)
	assert_eq(inv.count("dirt"), 0)
	assert_false(inv.can_add("unobtainium", 1))


func test_remove_is_all_or_nothing() -> void:
	var inv := _inv()
	inv.add("planks", 10)
	assert_false(inv.remove("planks", 11))
	assert_eq(inv.count("planks"), 10, "failed remove must not change anything")
	assert_true(inv.remove("planks", 10))
	assert_eq(inv.count("planks"), 0)
	assert_true(inv.slot(0).is_empty(), "emptied slot is cleared")


func test_remove_spans_stacks_from_the_end() -> void:
	var inv := _inv(3)
	inv.add("dirt", 100) # slot 0: 64, slot 1: 36
	assert_true(inv.remove("dirt", 40)) # takes all 36 from slot 1, then 4 from slot 0
	assert_true(inv.slot(1).is_empty(), "later slot emptied first")
	assert_eq(inv.slot(0)["count"], 60)
	assert_eq(inv.count("dirt"), 60)


func test_can_add_matches_add() -> void:
	var inv := _inv(2)
	inv.add("dirt", 120)
	assert_true(inv.can_add("dirt", 8))
	assert_false(inv.can_add("dirt", 9))
	assert_true(inv.can_add("stone", 0))


func test_round_trip_and_hostile_dicts() -> void:
	var inv := _inv()
	inv.add("lantern", 20)
	inv.add("dirt", 70)
	var j: Variant = JsonUtil.parse(JSON.stringify(inv.to_dict()))
	var copy := Inventory.from_dict(j, _reg)
	assert_eq(copy.count("lantern"), 20)
	assert_eq(copy.count("dirt"), 70)

	var hostile := {"slots": [
		{"item": "dirt", "count": 99999}, {"item": "nope", "count": 5}, {"item": "stone", "count": -3},
		"junk", {"item": "glass", "count": "7"}, {"count": 4}, null,
	]}
	var h := Inventory.from_dict(hostile, _reg)
	assert_eq(h.count("dirt"), 64, "count clamped to max stack")
	assert_eq(h.count("stone"), 0)
	assert_eq(h.count("glass"), 7, "numeric strings are accepted")
	assert_eq(Inventory.from_dict({"slots": "not an array"}, _reg).count("dirt"), 0)
	assert_eq(Inventory.from_dict({}, _reg).slot_count(), Inventory.SLOT_COUNT)


func test_changed_signal() -> void:
	var inv := _inv()
	var n := [0]
	inv.changed.connect(func(): n[0] += 1)
	inv.add("dirt", 5)
	inv.add("unobtainium", 5)
	inv.remove("dirt", 99)
	inv.remove("dirt", 5)
	assert_eq(n[0], 2, "only real changes emit")


# --- crafting -----------------------------------------------------------------------------

func test_hand_crafting_chain() -> void:
	var inv := _inv()
	inv.add("log", 2)
	var r := _crafter.craft(inv, "planks_from_log")
	assert_true(r["ok"], str(r))
	assert_eq(inv.count("log"), 1)
	assert_eq(inv.count("planks"), 4)
	assert_true(_crafter.craft(inv, "workbench")["ok"])
	assert_eq(inv.count("workbench"), 1)
	assert_eq(inv.count("planks"), 0)


func test_station_requirement() -> void:
	var inv := _inv()
	inv.add("sand", 4)
	assert_eq(_crafter.craft(inv, "glass")["error"], "missing_station")
	assert_eq(inv.count("sand"), 4, "failed craft consumes nothing")
	assert_eq(_crafter.craft(inv, "glass", ["workbench"])["error"], "missing_station", "glass needs a kiln (S4-5)")
	assert_true(_crafter.craft(inv, "glass", ["kiln"])["ok"])
	assert_eq(inv.count("glass"), 4)


func test_missing_items_and_unknown_recipe() -> void:
	var inv := _inv()
	inv.add("planks", 3)
	assert_eq(_crafter.craft(inv, "workbench")["error"], "missing_items")
	assert_eq(_crafter.craft(inv, "nonexistent")["error"], "unknown_recipe")
	assert_eq(_crafter.craft(inv, "sticks", [], 0)["error"], "bad_amount")
	assert_eq(_crafter.craft(inv, "sticks", [], 1000)["error"], "bad_amount")
	assert_eq(inv.count("planks"), 3)


func test_craft_multiple_times() -> void:
	var inv := _inv()
	inv.add("log", 5)
	assert_true(_crafter.craft(inv, "planks_from_log", [], 5)["ok"])
	assert_eq(inv.count("planks"), 20)
	assert_eq(inv.count("log"), 0)


func test_craft_output_needs_room_but_freed_input_slots_count() -> void:
	# One slot, holding the only input: crafting frees it, so the output fits.
	var one := _inv(1)
	one.add("log", 1)
	assert_true(_crafter.craft(one, "planks_from_log")["ok"])
	assert_eq(one.count("planks"), 4)
	# Two slots (8 planks, 1 dirt): the workbench recipe leaves 4 planks behind, so slot 0 stays
	# occupied, slot 1 holds dirt, and the output has nowhere to go.
	var stuck := _inv(2)
	stuck.add("planks", 8)
	stuck.add("dirt", 1)
	var r := _crafter.craft(stuck, "workbench")
	assert_false(r["ok"])
	assert_eq(r["error"], "no_space")
	assert_eq(stuck.count("planks"), 8, "no_space must not consume inputs")
	assert_eq(stuck.count("dirt"), 1)


func test_craftable_recipes_listing() -> void:
	var inv := _inv()
	assert_eq(_crafter.craftable_recipes(inv), [])
	inv.add("log", 1)
	assert_eq(_crafter.craftable_recipes(inv), ["planks_from_log"])
