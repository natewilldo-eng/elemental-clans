extends "res://tests/base_test.gd"
## S6-3: enchanting tools with the points that levels bring (Enchantments, EnchantSync).

const SEED := 12345
const ANN := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const BO := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"


## A host (1, Ann) and a guest (7, Bo) at a workbench, each with a wooden pickaxe in slot 0 and `points` to spend.
func _setup(points: int = 10, workbench: bool = true) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	c.digging = Digging.load_file(reg)
	host.add_child(c)
	c.inventories[7] = Inventory.new(reg)
	var y := TerrainGenerator.height_at(SEED, 0, 0) + 1
	if workbench:
		c.world_edit(Vector3i(1, y, 0), BlockLibrary.WORKBENCH)
	var body := Node3D.new()
	host.add_child(body)
	body.global_position = Vector3(0, y, 0)
	var b := BookletSync.new()
	b.players_info = func() -> Dictionary: return {1: {"id": ANN}, 7: {"id": BO}}
	var sent: Array = []
	b.transport = func(peer: int, m: StringName, args: Array) -> void: sent.append([peer, m, args])
	host.add_child(b)
	b.setup(1)
	b.set_process(false)
	for peer: int in [1, 7]:
		(c.inventories[peer] as Inventory).add("wood_pickaxe", 1)
		var n := 0
		while b.points_of(peer) < points and n < 1000:
			b.note(peer, "places", "p%d" % n)
			n += 1
	var e := EnchantSync.new()
	e.transport = b.transport
	e.player_for = func(_p: int) -> Node3D: return body
	e.luck = func() -> float: return 1.0
	host.add_child(e)
	e.setup(c, b, SEED, 1)
	e.set_process(false)
	return {"e": e, "b": b, "c": c, "body": body, "sent": sent}


func _free(w: Dictionary) -> void:
	for k: String in ["e", "b", "c", "body"]:
		w[k].free()


func test_the_data_is_sound() -> void:
	for id: String in Enchantments.all():
		assert_true(Strings.has("enchant.name." + id) and Strings.has("enchant.does." + id), id)
		assert_true(Enchantments.max_rank(id) >= 1 and Enchantments.max_rank(id) < Enchantments.ROMAN.size())
	for id: String in ["swift", "lasting", "mending", "glowing", "everlasting"]:
		assert_true(Enchantments.all().has(id), id)
	assert_false(Enchantments.choices().has("everlasting"), "only ever a gift")
	assert_eq(Enchantments.name_of("swift", 2), "Swift II")
	assert_eq(Enchantments.name_of("glowing", 1), "Glowing")
	assert_eq(Enchantments.clean({"swift": 99, "lasting": 0, "odd": 3, "mending": "x"}), {"swift": 3})
	assert_eq(Enchantments.clean(7), {})


func test_enchanting_takes_points_and_adds_ranks() -> void:
	var w := _setup(4)
	var e: EnchantSync = w.e
	var inv: Inventory = w.c.inventories[7]
	var had: int = w.b.points_of(7)
	assert_eq(e.handle_enchant(7, 0, "swift"), {"item": "wood_pickaxe", "rank": 1, "error": "", "gift": false})
	assert_eq(e.handle_enchant(7, 0, "swift").rank, 2)
	assert_eq(inv.enchantments(0), {"swift": 2})
	assert_eq(w.b.records[BO].counts.spent, 3)
	assert_true(w.b.points_of(7) <= had - 3 + 1, "(enchanting itself is worth a little)")
	w.b.records[BO].counts.spent = 1000
	assert_eq(e.handle_enchant(7, 0, "swift").error, "no_points")
	assert_eq(inv.enchantments(0), {"swift": 2})
	assert_eq(w.c.inventories[1].enchantments(0), {}, "nobody else's")
	_free(w)


func test_what_the_host_refuses() -> void:
	var w := _setup(10)
	var e: EnchantSync = w.e
	(w.c.inventories[7] as Inventory).add("dirt", 1)
	assert_eq(e.handle_enchant(7, 0, "everlasting").error, "full", "it cannot be asked for")
	assert_eq(e.handle_enchant(7, 0, "nonsense").error, "full")
	assert_eq(e.handle_enchant(7, 1, "swift").error, "no_tool")
	assert_eq(e.handle_enchant(7, 99, "swift").error, "no_tool")
	assert_eq(e.handle_enchant(7, "0", "swift").error, "malformed")
	assert_eq(e.handle_enchant(7, 0, null).error, "malformed")
	assert_eq(e.handle_enchant(9, 0, "swift").error, "no_player")
	assert_eq(e.handle_enchant(7, 0, "glowing").error, "")
	assert_eq(e.handle_enchant(7, 0, "glowing").error, "full")
	_free(w)
	w = _setup(5, false)
	assert_eq(w.e.handle_enchant(1, 0, "swift").error, "missing_station")
	var g: Dictionary = Glades.glades(SEED)[0]
	w.body.global_position = Vector3(g.center.x, TerrainGenerator.height_at(SEED, g.center.x, g.center.y) + 1, g.center.y)
	assert_eq(w.e.handle_enchant(1, 0, "swift").error, "", "an enchanted grove will do")
	_free(w)


func test_the_rare_gift() -> void:
	assert_true(Enchantments.gift_chance(0, false) < 0.05, "rare")
	assert_near(Enchantments.gift_chance(4, true), Enchantments.gift_chance(4, false) * 2.0)
	assert_eq(Enchantments.gift_chance(500, false), 1.0, "it comes in the end")
	var w := _setup(10)
	var inv: Inventory = w.c.inventories[1]
	for i in 3:
		inv.wear(0)
	w.e.handle_enchant(1, 0, "swift")
	assert_eq(w.b.without_gift(1), 1)
	w.e.luck = func() -> float: return 0.0
	assert_true(w.e.handle_enchant(1, 0, "lasting").gift)
	assert_eq(w.b.without_gift(1), 0)
	assert_eq(inv.uses_left(0), 150, "whole again")
	for i in 500:
		inv.wear(0)
	assert_eq(inv.uses_left(0), 150, "for good")
	assert_false(w.e.handle_enchant(1, 0, "swift").gift, "once a tool")
	_free(w)


func test_what_they_do() -> void:
	var w := _setup()
	var inv: Inventory = w.c.inventories[1]
	var d: Digging = w.c.digging
	var plain := d.slot_seconds(TerrainGenerator.STONE, inv, 0)
	inv.enchant(0, "swift")
	assert_near(d.slot_seconds(TerrainGenerator.STONE, inv, 0), plain / 1.25)
	assert_near(d.best_seconds(TerrainGenerator.STONE, inv), plain / 1.25)
	assert_near(d.slot_seconds(TerrainGenerator.DIRT, inv, 0), d.seconds_for(TerrainGenerator.DIRT, ""), 0.0001, "only its own blocks")
	inv.enchant(0, "lasting")
	for i in 100:
		inv.wear(0, i / 100.0)
	assert_eq(inv.uses_left(0), 100, "half as fast")
	assert_false(CharmSync.glows(inv))
	inv.enchant(0, "glowing")
	assert_true(CharmSync.glows(inv))
	w.e.mend_all()
	assert_eq(inv.uses_left(0), 100)
	inv.enchant(0, "mending")
	w.e.mend_all()
	assert_eq(inv.uses_left(0), 101)
	for i in 60:
		w.e.mend_all()
	assert_eq(inv.uses_left(0), 150)
	# It is saved, and goes along into a chest.
	var back := Inventory.from_dict(JSON.parse_string(JSON.stringify(inv.to_dict())), inv.registry)
	assert_eq(back.enchantments(0), {"swift": 1, "lasting": 1, "mending": 1, "glowing": 1})
	var chest := Inventory.new(inv.registry, 2)
	assert_true(inv.send_to(0, chest))
	assert_eq(chest.enchantments(0).size(), 4)
	_free(w)


func test_the_pack_offers_them() -> void:
	var w := _setup(3)
	var inv: Inventory = w.c.inventories[1]
	var s := CraftSync.new()
	host.add_child(s)
	s.attach(w.c, Crafter.load_file(inv.registry), 1)
	var screen := InventoryScreen.new()
	screen.setup(inv, inv.registry, s, w.body)
	screen.enchant = w.e
	screen.points = func() -> int: return w.b.points_of(1)
	host.add_child(screen)
	screen.set_open(true)
	assert_true(screen._book_scroll.visible and not screen._spells.visible)
	screen.click(0)
	assert_true(screen._spells.visible and not screen._book_scroll.visible)
	assert_false((screen._spell_rows.swift as Button).disabled)
	(screen._spell_rows.swift as Button).pressed.emit()
	assert_eq(inv.enchantments(0), {"swift": 1})
	assert_true((screen._spell_rows.swift as Button).text.begins_with("Swift II"))
	assert_true(screen._slots[0].enchanted)
	screen.click(0)
	assert_true(screen._book_scroll.visible, "the recipes are back")
	screen.free()
	s.free()
	_free(w)
