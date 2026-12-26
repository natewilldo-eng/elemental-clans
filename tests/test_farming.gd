extends "res://tests/base_test.gd"
## S9-4: fields: hoeing, sowing, water, growing, picking by hand and with a sickle; and that crops lead somewhere.

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const HOE := 0
const CAN := 1
const SICKLE := 2


## Flat land: grass at y 10 on dirt; a pool at z < -10, its water level with the ground.
func _make() -> Dictionary:
	var registry := ItemRegistry.load_file()
	var inv := Inventory.new(registry)
	for item: String in ["hoe", "watering_can", "sickle"]:
		inv.add(item, 1)
	var c := BuildingController.new()
	c.setup(12345, registry, inv)
	c.edit_log.terrain_getter = func(p: Vector3i) -> int:
		if p.y > 10:
			return T.AIR
		if p.z < -10:
			return T.WATER
		return T.GRASS if p.y == 10 else T.DIRT
	c.inventories[1] = inv
	var g := PlantGrower.new()
	g.top_of = func(_x: int, _z: int) -> int: return 10
	g.setup(c)
	return {"c": c, "g": g, "inv": inv}


func _free(w: Dictionary) -> void:
	w.g.free()
	w.c.free()


func _wait(g: PlantGrower, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		g.look_at_fields()
		g.look(PlantGrower.LOOKS_PER_FRAME)
		g.advance(PlantGrower.STEP_SECONDS)
		t += PlantGrower.STEP_SECONDS


func test_stages_and_names() -> void:
	var reg := ItemRegistry.load_file()
	for first: int in Farming.CROPS:
		assert_true(reg.item_for_block(first) != "", "seeds for %s" % Farming.CROPS[first])
		assert_true(reg.has_item(Farming.CROPS[first]))
		for s in Farming.STAGES:
			var id := first + s
			assert_eq([Farming.seed_of(id), Farming.stage(id), Farming.is_ripe(id), Farming.gives(id)], [first, s, s == 3, Farming.CROPS[first]])
			assert_true(id in BlockLibrary.PLANTS and BlockLibrary.COLORS.has(id))
			assert_eq(BlockLibrary.item_block(id), first)
			assert_eq(BlockLibrary.usable(id), s == 3)
	for id: int in [Farming.FARMLAND, Farming.FARMLAND_WET, T.CLOUDBELL, T.AIR]:
		assert_false(Farming.is_crop(id))
		assert_eq(Farming.gives(id), "")
	assert_eq([Farming.how_many(0.0), Farming.how_many(1.0)], [Farming.LEAST, Farming.MOST])
	assert_eq(BlockLibrary.LAST_ID, Farming.BEANS + 3)


func test_a_hoe_makes_a_field_and_only_fields_take_seeds() -> void:
	var w := _make()
	var c: BuildingController = w.c
	var inv: Inventory = w.inv
	var at := Vector3i(0, 10, 0)
	inv.add("wheat_seeds", 3)
	assert_eq(c.host_edit(1, at + Vector3i.UP, Farming.WHEAT, null, inv).error, "needs_farmland", "not on grass")
	c.world_edit(at + Vector3i.UP, T.TALL_GRASS)
	assert_true(c.host_work(1, at, null, inv, HOE).ok)
	assert_eq(c.block_at(at), Farming.FARMLAND)
	assert_eq(c.block_at(at + Vector3i.UP), T.AIR, "weeds go")
	assert_eq(inv.count("tall_grass"), 1)
	assert_eq(int(inv.slot(HOE).wear), 1)
	assert_eq(c.host_work(1, at, null, inv, HOE).error, "no_use", "once is enough")
	assert_eq(c.host_work(1, at + Vector3i(1, 0, 0), null, inv, SICKLE).error, "no_use")
	assert_true(c.host_edit(1, at + Vector3i.UP, Farming.WHEAT, null, inv).ok)
	assert_eq(inv.count("wheat_seeds"), 2)
	inv.add("sapling", 1)
	c.host_work(1, at + Vector3i(2, 0, 0), null, inv, HOE)
	assert_false(c.host_edit(1, at + Vector3i(2, 1, 0), BlockLibrary.SAPLING, null, inv).ok, "a field is for crops")
	# Digging the soil away: the plant's seed comes back, and the soil is dirt.
	assert_true(c.host_edit(1, at, T.AIR, null, inv).ok)
	assert_eq(c.block_at(at + Vector3i.UP), T.AIR)
	assert_eq([inv.count("wheat_seeds"), inv.count("dirt")], [3, 1])
	_free(w)


func test_crops_wait_on_dry_soil_and_grow_on_wet() -> void:
	var w := _make()
	var c: BuildingController = w.c
	var g: PlantGrower = w.g
	var inv: Inventory = w.inv
	var at := Vector3i(0, 10, 0)
	c.world_edit(at, Farming.FARMLAND)
	c.world_edit(at + Vector3i.UP, Farming.CARROTS)
	_wait(g, 500)
	assert_eq(c.block_at(at + Vector3i.UP), Farming.CARROTS, "dry: it waits")
	assert_true(c.host_work(1, at + Vector3i.UP, null, inv, CAN).ok, "aiming at the plant waters its soil")
	assert_eq(c.block_at(at), Farming.FARMLAND_WET)
	_wait(g, 230)
	assert_true(Farming.stage(c.block_at(at + Vector3i.UP)) >= 1, "it grows")
	_wait(g, 400)
	assert_eq(c.block_at(at), Farming.FARMLAND, "dry again after a while")
	assert_true(Farming.is_crop(c.block_at(at + Vector3i.UP)), "nothing withers")
	for i in 5:
		assert_true(c.host_work(1, at, null, inv, CAN).ok, "also while it is still wet")
		_wait(g, 200)
	assert_true(Farming.is_ripe(c.block_at(at + Vector3i.UP)))
	assert_eq(c.host_work(1, at + Vector3i(5, 0, 0), null, inv, CAN).error, "no_use", "grass needs none")
	assert_eq(c.host_work(1, at, Vector3(60, 11, 0), inv, CAN).ok, false, "out of reach")
	_free(w)


func test_a_can_wets_what_is_around_and_starts_the_drying_again() -> void:
	var w := _make()
	var c: BuildingController = w.c
	var g: PlantGrower = w.g
	for x in range(-2, 3):
		for z in range(-2, 3):
			c.world_edit(Vector3i(x, 10, z), Farming.FARMLAND)
	assert_true(c.host_work(1, Vector3i(0, 10, 0), null, w.inv, CAN).ok)
	var wet := func() -> int: return g.fields.keys().filter(func(p: Vector3i) -> bool: return c.block_at(p) == Farming.FARMLAND_WET).size()
	assert_eq([g.fields.size(), wet.call()], [25, 9])
	for i in 4:
		_wait(g, PlantGrower.DRY_SECONDS - 20)
		assert_eq(wet.call(), 9, "watered in time")
		c.host_work(1, Vector3i(0, 10, 0), null, w.inv, CAN)
	_wait(g, PlantGrower.DRY_SECONDS * 2 + 20)
	assert_eq(wet.call(), 0)
	_free(w)


func test_water_near_and_rain_keep_a_field_wet() -> void:
	var w := _make()
	var c: BuildingController = w.c
	var g: PlantGrower = w.g
	var near := Vector3i(0, 10, -10 + Farming.WATER_NEAR - 1)
	var far := near + Vector3i(0, 0, 1)
	var under_a_roof := far + Vector3i(0, 0, 3)
	for at: Vector3i in [near, far, under_a_roof]:
		c.world_edit(at, Farming.FARMLAND)
	c.world_edit(under_a_roof + Vector3i(0, 4, 0), BlockLibrary.PLANKS)
	_wait(g, 30)
	assert_eq([c.block_at(near), c.block_at(far)], [Farming.FARMLAND_WET, Farming.FARMLAND])
	_wait(g, 700)
	assert_eq(c.block_at(near), Farming.FARMLAND_WET, "for good")
	var rain := [true]
	g.raining = func() -> bool: return rain[0]
	_wait(g, 40)
	assert_eq([c.block_at(far), c.block_at(under_a_roof)], [Farming.FARMLAND_WET, Farming.FARMLAND])
	rain[0] = false
	_wait(g, 600)
	assert_eq(c.block_at(far), Farming.FARMLAND)
	# Water brought to it later is noticed; and a loaded world goes on.
	c.world_edit(far + Vector3i(2, 0, 0), BlockLibrary.FLOWING_WATER)
	_wait(g, 40)
	assert_eq(c.block_at(far), Farming.FARMLAND_WET)
	c.world_edit(far + Vector3i.UP, Farming.BEANS)
	var again := PlantGrower.new()
	again.top_of = g.top_of
	again.setup(c)
	assert_eq(again.fields.size(), 3)
	_wait(again, 700)
	assert_true(Farming.is_ripe(c.block_at(far + Vector3i.UP)))
	again.free()
	_free(w)


func test_picking_gives_crops_and_the_plant_grows_again() -> void:
	var w := _make()
	var c: BuildingController = w.c
	var inv: Inventory = w.inv
	var picked := []
	c.harvested.connect(func(who: int, item: String, count: int) -> void: picked.append([who, item, count]))
	var at := Vector3i(0, 11, 0)
	c.world_edit(at + Vector3i.DOWN, Farming.FARMLAND_WET)
	c.world_edit(at, Farming.WHEAT + 2)
	assert_false(c.host_toggle(1, at, null).ok, "not ripe yet")
	c.world_edit(at, Farming.WHEAT + 3)
	assert_false(c.host_toggle(1, at, Vector3(50, 11, 0)).ok, "out of reach")
	assert_true(c.host_toggle(1, at, null).ok)
	var got := inv.count("wheat")
	assert_true(got >= Farming.LEAST and got <= Farming.MOST)
	assert_eq(c.block_at(at), Farming.WHEAT, "sown again by itself")
	assert_eq(picked, [[1, "wheat", got]])
	c.world_edit(at, Farming.WHEAT + 3)
	var seeds := inv.count("wheat_seeds")
	assert_true(c.host_edit(1, at, T.AIR, null, inv).ok, "dug up instead")
	assert_eq(inv.count("wheat_seeds"), seeds + 1)
	assert_true(inv.count("wheat") >= got + Farming.LEAST)
	# A full pack: nothing is lost.
	c.world_edit(at, Farming.BEANS + 3)
	while inv.can_add("stone", 1):
		inv.add("stone", 1)
	assert_eq(c.host_toggle(1, at, null).error, "no_space")
	assert_true(Farming.is_ripe(c.block_at(at)))
	_free(w)


func test_a_sickle_picks_all_around() -> void:
	var w := _make()
	var c: BuildingController = w.c
	var inv: Inventory = w.inv
	for x in range(-3, 4):
		for z in range(-3, 4):
			c.world_edit(Vector3i(x, 10, z), Farming.FARMLAND_WET)
			c.world_edit(Vector3i(x, 11, z), Farming.CARROTS + 3 if x != 1 else Farming.CARROTS + 1)
	var who := []
	c.harvested.connect(func(peer: int, _item: String, _count: int) -> void: who.append(peer))
	assert_true(c.workable(Farming.CARROTS + 3, "sickle") and not c.workable(Farming.CARROTS + 1, "sickle"))
	assert_true(c.host_work(1, Vector3i(0, 11, 0), null, inv, SICKLE).ok)
	assert_eq(who.size(), 20)
	assert_true(who.all(func(p: int) -> bool: return p == 1), "all theirs")
	assert_true(inv.count("carrots") >= 20 * Farming.LEAST)
	assert_eq(c.block_at(Vector3i(2, 11, 2)), Farming.CARROTS)
	assert_eq(c.block_at(Vector3i(1, 11, 0)), Farming.CARROTS + 1, "what is not ripe stays")
	assert_eq(c.block_at(Vector3i(3, 11, 0)), Farming.CARROTS + 3, "no further")
	assert_eq(int(inv.slot(SICKLE).wear), 1)
	_free(w)


func test_seeds_can_be_found_and_crops_are_wanted() -> void:
	var reg := ItemRegistry.load_file()
	var from := {"tall_grass": "wheat_seeds", "bush": "carrot_seeds", "fern": "bean_seeds"}
	for item: String in from:
		assert_eq(reg.bonus_drop(item).item, from[item])
	var crafter := Crafter.load_file(reg)
	for crop: String in Farming.CROPS.values():
		assert_true(crafter.recipes.values().any(func(r: Dictionary) -> bool: return r.inputs.has(crop)), "%s is cooked with" % crop)
	for dish: String in ["farm_bread", "carrot_soup", "bean_stew", "honey_cake"]:
		assert_true(Meals.is_food(dish) and Meals.fill(dish) > 0.0)
	assert_true(Meals.can_eat("carrots") and PetCare.is_food("carrots"))
	assert_eq(SnowCover.kind_of(Farming.FARMLAND_WET), SnowCover.WATER, "fields are kept clear of snow")
	for seeds: String in ["wheat_seeds", "carrot_seeds", "bean_seeds", "wheat", "carrots", "beans", "hoe", "watering_can"]:
		assert_true(ItemIcons.image_for(seeds, reg) != null)
	for tool: String in ["hoe", "watering_can"]:
		assert_true(HeldTool.boxes(tool, reg.dig_kind(tool)).size() > 5)
