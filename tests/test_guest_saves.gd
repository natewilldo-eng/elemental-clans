extends "res://tests/base_test.gd"

## S3-1: guests keep their inventory (by player ID) when they leave and come back, and after Continue;
## the time of day is saved; every item has a picture.

const SEED := 12345
const ID_A := "guest-aaaa-0001"
const ID_B := "guest-bbbb-0002"

var mm: Node
var sent: Array = []


func _host_sync(guest_inventories: Dictionary = {}) -> EditSync:
	mm = host.get_node("/root/MultiplayerManager")
	var s := EditSync.new()
	host.add_child(s)
	s.new_inventory = func() -> Inventory:
		var inv := Inventory.new(ItemRegistry.load_file())
		inv.add("stick", 3)  # the "starter kit"
		return inv
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	var c := BuildingController.new()
	c.setup(SEED, ItemRegistry.load_file(), Inventory.new(ItemRegistry.load_file()))
	s.load_guest_inventories(guest_inventories)
	s.attach(c, 1)
	return s


func _join(s: EditSync, peer: int, p_id: String, p_name: String = "Guest") -> Inventory:
	mm.players[peer] = {"name": p_name, "id": p_id}
	s.add_player(peer)
	return s.building.inventories[peer]


func _leave(s: EditSync, peer: int) -> void:
	mm.players.erase(peer)
	s.remove_player(peer)


func _free(s: EditSync) -> void:
	for peer in [2, 3, 4, 5]:
		mm.players.erase(peer)
	s.building.free()
	s.free()
	sent.clear()


func test_returning_guest_gets_their_inventory_back() -> void:
	var s := _host_sync()
	var inv := _join(s, 2, ID_A)
	assert_eq(inv.count("stick"), 3, "a newcomer gets the starter kit")
	inv.add("catnip", 5)
	_leave(s, 2)
	assert_false(s.building.inventories.has(2), "no longer in the game")
	sent.clear()
	inv.add("stick", 1)
	assert_eq(sent, [], "nothing is sent to a guest who is away")
	var back := _join(s, 3, ID_A)  # a new peer id this time
	assert_true(back == inv, "the same inventory")
	assert_eq(back.count("catnip"), 5)
	assert_true(sent.any(func(m: Array) -> bool: return m[0] == 3 and m[1] == &"inventory_sync"), "and it is sent to them")
	sent.clear()
	back.add("catnip", 1)
	assert_true(sent.any(func(m: Array) -> bool: return m[0] == 3 and m[1] == &"inventory_sync"), "changes reach them at their new peer id")
	var other := _join(s, 4, ID_B)
	assert_eq(other.count("catnip"), 0, "another player has their own")
	_free(s)


func test_guest_inventories_survive_save_and_continue() -> void:
	var s := _host_sync()
	_join(s, 2, ID_A).add("lantern", 2)
	_join(s, 3, ID_B).add("glass", 7)
	_leave(s, 3)  # left before the save: still kept
	var env := WorldSaver.make_envelope(s.building.edit_log, null, {}, [], {"guest_inventories": s.guest_inventories_to_save()})
	_free(s)
	var r := WorldSave.migrate(JSON.parse_string(JSON.stringify(env)))
	assert_true(r.ok)
	var kept := WorldSaver.guest_inventories_from(r.envelope, ItemRegistry.load_file())
	assert_eq(kept.size(), 2)
	var s2 := _host_sync(kept)
	assert_eq(_join(s2, 5, ID_B).count("glass"), 7, "after Continue")
	assert_eq(_join(s2, 2, ID_A).count("lantern"), 2)
	_free(s2)


func test_bad_guest_inventory_data_is_skipped() -> void:
	var reg := ItemRegistry.load_file()
	var env := {"guest_inventories": {"bad id": {"slots": []}, ID_A: "junk", ID_B: {"slots": [{"item": "stick", "count": 2}]}}}
	var kept := WorldSaver.guest_inventories_from(env, reg)
	assert_eq(kept.keys(), [ID_B])
	assert_eq((kept[ID_B] as Inventory).count("stick"), 2)
	assert_eq(WorldSaver.guest_inventories_from({"guest_inventories": "x"}, reg), {})
	var many := {}
	for i in WorldSaver.MAX_GUEST_INVENTORIES + 10:
		many["guest-%08d" % i] = {"slots": []}
	assert_eq(WorldSaver.guest_inventories_from({"guest_inventories": many}, reg).size(), WorldSaver.MAX_GUEST_INVENTORIES)


func test_format_4_saves_migrate() -> void:
	var old := {"format_version": 4, "terrain_version": TerrainGenerator.VERSION, "world": {}, "pets": [],
		"structures": {"opened_chests": []}}
	var r := WorldSave.migrate(old)
	assert_true(r.ok)
	assert_eq(r.envelope.format_version, WorldSave.FORMAT_VERSION)
	assert_eq(r.envelope.guest_inventories, {})
	assert_eq(WorldSaver.hour_from(r.envelope), -1.0, "no time saved: the usual start hour")
	assert_eq(WorldSaver.saplings_from(r.envelope), [])


func test_time_of_day_is_saved() -> void:
	var env := WorldSaver.make_envelope(WorldEditLog.new(SEED), null, {}, [], {"time": {"hour": 19.25}})
	var back: Dictionary = JSON.parse_string(JSON.stringify(env))
	assert_near(WorldSaver.hour_from(back), 19.25, 0.0001)
	assert_near(WorldSaver.hour_from({"time": {"hour": 25}}), 1.0, 0.0001, "folded into one day")
	for junk in [{}, {"time": 5}, {"time": {"hour": "noon"}}, {"time": {"hour": INF}}, {"time": {"hour": NAN}}]:
		assert_eq(WorldSaver.hour_from(junk), -1.0, "ignored: %s" % str(junk))


# --- Item pictures ------------------------------------------------------------------------------

func _opaque_pixels(img: Image) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				n += 1
	return n


func test_every_item_has_a_picture() -> void:
	var reg := ItemRegistry.load_file()
	var seen := {}
	for item: String in reg.item_ids():
		var tex := ItemIcons.icon_for(item, reg)
		assert_true(tex != null, "%s has a picture" % item)
		if tex == null:
			continue
		var img := tex.get_image()
		assert_eq(img.get_size(), Vector2i(ItemIcons.SIZE, ItemIcons.SIZE))
		var filled := _opaque_pixels(img)
		assert_true(filled > 80, "%s's picture is not empty (%d pixels)" % [item, filled])
		var key := img.get_data().hex_encode().sha256_text()
		assert_false(seen.has(key), "%s looks different from %s" % [item, seen.get(key, "")])
		seen[key] = item
	assert_true(ItemIcons.icon_for("planks", reg) == ItemIcons.icon_for("planks", reg), "drawn once, then cached")
	assert_eq(ItemIcons.icon_for("no_such_item", reg), null)
	assert_eq(ItemIcons.icon_for("", reg), null)


func test_selected_item_name_shows_above_the_hotbar() -> void:
	var reg := ItemRegistry.load_file()
	assert_eq(Hotbar.selected_name({"item": "dawn_lens", "count": 1}, reg), reg.display_name("dawn_lens"))
	assert_eq(Hotbar.selected_name({}, reg), "")
