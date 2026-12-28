extends "res://tests/base_test.gd"
## S5-19: accessories: real ones only, won only from tasks, each once, kept across worlds, worn for all to see.

const FILE := "user://test_accessories.json"
const ANN := "aaaaaaaaaaaaaaaa"
const BO := "bbbbbbbbbbbbbbbb"


func test_every_accessory_is_whole_and_is_not_an_item() -> void:
	var raw: Array = JsonUtil.read_file(Accessories.PATH).accessories
	assert_eq(Accessories.all().size(), raw.size(), "every one in the file is usable, no id twice")
	assert_true(raw.size() >= 12)
	var reg := ItemRegistry.load_file()
	for a: Dictionary in raw:
		assert_eq((Accessories.all()[a.id].boxes as Array).size(), (a.boxes as Array).size(), "%s: every box" % a.id)
		assert_true(Accessories.name_of(a.id) != "wear." + str(a.id), "%s has a name" % a.id)
		assert_false(reg.has_item(a.id), "%s cannot be found, crafted or traded" % a.id)
	for slot in Accessories.SLOTS:
		assert_true(Accessories.all().values().any(func(a: Dictionary) -> bool: return a.slot == slot), slot)
	assert_eq(Accessories.read({"accessories": [5, {"id": "x"}, {"id": "y", "slot": "head", "boxes": [["head", 1]]}]}), {})
	assert_eq(Accessories.clean(["straw_hat", "crown_of_all", 4, "straw_hat"]), ["straw_hat"] as Array[String])
	assert_eq(Accessories.clean_worn(["straw_hat", "red_scarf", "cat_ears"]), ["cat_ears", "red_scarf"] as Array[String], "one in each place")


func test_what_is_won_is_kept_and_survives_a_broken_file() -> void:
	_remove()
	var s := AccessoryStore.open(FILE)
	assert_false(s.give(ANN, "moon_boots") or s.give("", "straw_hat"))
	assert_true(s.give(ANN, "straw_hat"))
	assert_false(s.give(ANN, "straw_hat"), "only once")
	assert_true(s.give(ANN, "cat_ears"))
	assert_eq(s.worn(ANN), ["straw_hat"] as Array[String], "put on at once, but never in place of another")
	assert_false(s.wear(BO, "straw_hat", true) or s.wear(ANN, "red_scarf", true), "only what is theirs")
	assert_true(s.wear(ANN, "cat_ears", true))
	assert_eq(s.worn(ANN), ["cat_ears"] as Array[String], "a hat in place of a hat")
	var again := AccessoryStore.open(FILE)
	assert_eq([again.owned(ANN), again.worn(ANN)], [["straw_hat", "cat_ears"], ["cat_ears"]])
	assert_eq(again.missing(ANN).size(), Accessories.prizes().size() - 2)
	_write(FILE, "{ broken")
	again = AccessoryStore.open(FILE)
	assert_eq(again.owned(ANN), ["straw_hat", "cat_ears"] as Array[String], "from the copy before")
	again.give(BO, "bow_tie")
	assert_eq(AccessoryStore.open(FILE).owned(BO), ["bow_tie"] as Array[String])
	assert_true(JsonUtil.read_file(FILE + ".bak") is Dictionary, "a broken file never replaces the good copy")
	_remove()


func test_a_newer_games_file_is_not_damaged() -> void:
	_remove()
	_write(FILE, JSON.stringify({"format_version": 1, "players": {ANN: {"owned": ["straw_hat", "moon_boots"], "worn": ["straw_hat", "red_scarf"]}}}))
	var s := AccessoryStore.open(FILE)
	assert_eq([s.owned(ANN), s.worn(ANN)], [["straw_hat"], ["straw_hat"]])
	s.wear(ANN, "straw_hat", false)
	assert_true((JsonUtil.read_file(FILE).players[ANN].owned as Array).has("moon_boots"), "kept for the game that knows it")
	var newer := JSON.stringify({"format_version": 99, "players": {ANN: {"owned": ["straw_hat"], "worn": []}}})
	_write(FILE, newer)
	AccessoryStore.open(FILE).give(ANN, "bow_tie")
	assert_eq(FileAccess.get_file_as_string(FILE), newer)
	_remove()


func test_tasks_give_each_accessory_once_then_items() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(1, reg, Inventory.new(reg))
	host.add_child(c)
	c.inventories[7] = Inventory.new(reg)
	var r := RewardSync.new()
	host.add_child(r)
	r.player_id_for = func(_peer: int) -> String: return ANN
	r.attach(c, 1)
	r.rng.seed = 3
	assert_eq(r.prizes.filter(func(p: Dictionary) -> bool: return p.item == RewardSync.ACCESSORY).size(), 1)
	r.prizes = [{"item": RewardSync.ACCESSORY, "count": 1, "weight": 1000.0}, {"item": "lantern", "count": 1, "weight": 0.001}]
	assert_eq([r.give_prize(7), r.last_prize.item], ["", "lantern"], "no list to keep it in: an item")
	r.accessories = AccessoryStore.new()
	var won: Array = []
	r.accessory_won.connect(func(peer: int) -> void: won.append([peer, r.last_prize.item]))
	for i in Accessories.prizes().size():
		assert_eq(r.give_prize(7), "")
	assert_eq(r.accessories.missing(ANN).size(), 0, "all of them, none twice")
	assert_eq(won.size(), Accessories.prizes().size())
	assert_true(won.all(func(w: Array) -> bool: return w[0] == 7 and Accessories.all().has(str(w[1]).trim_prefix(Accessories.PRIZE_PREFIX))))
	assert_eq([r.give_prize(7), r.last_prize.item, won.size()], ["", "lantern", Accessories.prizes().size()])
	r.free()
	c.free()


func test_the_host_decides_and_tells_everyone() -> void:
	var h := AccessorySync.new()
	var g := AccessorySync.new()
	host.add_child(h)
	host.add_child(g)
	var shown: Array = []
	h.player_id_for = func(peer: int) -> String: return {1: BO, 7: ANN}.get(peer, "")
	h.show_everyone = func(peer: int) -> void: shown.append(peer)
	h.transport = func(peer: int, method: StringName, args: Array) -> void:
		assert_eq(peer, 7)
		g.callv(method, args)
	var asked: Array = []
	g.transport = func(_peer: int, method: StringName, args: Array) -> void: asked.append([method, args])
	var store := AccessoryStore.new()
	store.give(ANN, "straw_hat")
	store.give(ANN, "red_scarf")
	h.attach(store, 1)
	g.attach(null, 0)
	assert_eq(asked, [[&"req_accessories", []]])
	h.tell(7)
	assert_eq([g.mine, g.worn], [["straw_hat", "red_scarf"], ["straw_hat", "red_scarf"]])
	g.request_wear("straw_hat", false)
	assert_eq(asked[-1], [&"req_wear", ["straw_hat", false]])
	shown.clear()
	assert_true(h.handle_wear(7, "straw_hat", false))
	assert_eq([g.worn, shown], [["red_scarf"], [7]])
	for bad: Array in [[7, "bow_tie", true], [7, 5, true], [7, "red_scarf", "yes"], [9, "straw_hat", true], [1, "straw_hat", true]]:
		assert_false(h.handle_wear(bad[0], bad[1], bad[2]), str(bad))
	assert_eq(shown, [7])
	h.free()
	g.free()


func test_what_is_worn_is_seen_on_the_player() -> void:
	var mm := host.get_node("/root/MultiplayerManager")
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	p.name = "987654"
	host.add_child(p)
	var figure := (p.get_node("Body") as PlayerBody).figure
	mm.take_people({987654: ["Ann", [1, 2, 3, 4, 5]]})
	var plain := figure.find_children("*", "MeshInstance3D", true, false).size()
	mm.take_people({987654: ["Ann", [1, 2, 3, 4, 5], ["straw_hat", "backpack", "nonsense", 4]]})
	# (S8-17: one mesh for all that is on the head, one for the body.)
	assert_eq(figure.find_children("*", "MeshInstance3D", true, false).size(), plain + 2)
	var seen := PackedColorArray()
	for m: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if m.mesh is ArrayMesh:
			seen.append_array(m.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR])
	for b: Dictionary in Accessories.boxes_of("straw_hat") + Accessories.boxes_of("backpack"):
		var there := false
		for c in seen:
			there = there or absf(c.r - b.color.r) + absf(c.g - b.color.g) + absf(c.b - b.color.b) < 0.02
		assert_true(there, "every part of it: %s" % b.color)
	mm.take_people({987654: ["Ann", [1, 2, 3, 4, 5], "odd"]})
	assert_eq(figure.find_children("*", "MeshInstance3D", true, false).size(), plain, "taken off again")
	p.free()
	mm.people.clear()


func test_the_wardrobe_lists_what_was_won() -> void:
	var sync := AccessorySync.new()
	host.add_child(sync)
	sync.player_id_for = func(_peer: int) -> String: return ANN
	var store := AccessoryStore.new()
	sync.attach(store, 1)
	var panel := WardrobePanel.new()
	panel.setup(sync)
	host.add_child(panel)
	var mouse := Input.mouse_mode
	panel.set_open(true)
	assert_eq(panel.find_children("*", "CheckBox", true, false).size(), 0)
	store.give(ANN, "goggles")
	sync.tell(1)
	var box := panel.find_child("Goggles", true, false) as CheckBox
	assert_true(box != null and box.button_pressed)
	sync.request_wear("goggles", false)
	assert_false((panel.find_child("Goggles", true, false) as CheckBox).button_pressed)
	panel.set_open(false)
	Input.mouse_mode = mouse
	panel.free()
	sync.free()


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _remove() -> void:
	for end: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE + end))


func test_a_parent_chooses_the_prize() -> void:
	var reg := ItemRegistry.load_file()
	var all := RewardSync.choices(reg)
	assert_eq([all[0].size(), all[1].size()], [Accessories.prizes().size(), JeepPaints.all().size()])
	assert_true(all[2].size() > 5)
	for list: Array in all:
		for c: Array in list:
			assert_eq(RewardSync.prize_name(c[0], reg), c[1])
			assert_true(c[1] != "" and BreakTime.clean_prize(c[0]) == c[0], str(c))
	assert_eq(RewardSync.prize_name("dragon", reg), "")
	var b := BuildingController.new()
	b.setup(1, reg, Inventory.new(reg))
	host.add_child(b)
	b.inventories[7] = Inventory.new(reg)
	var r := RewardSync.new()
	host.add_child(r)
	r.attach(b, 1)
	r.player_id_for = func(peer: int) -> String: return "guest-%d" % peer
	r.accessories = AccessoryStore.new()
	r.accessories.path = "user://test_choice.cfg"
	var hat: String = Accessories.prizes()[0]
	assert_eq([r.give_prize(7, "wear:" + hat), r.last_prize.item], ["", "wear:" + hat])
	assert_true(r.accessories.owned("guest-7").has(hat))
	assert_eq(r.give_prize(7, "wear:" + hat), "", "they have it: a surprise")
	assert_true(r.last_prize.item != "wear:" + hat)
	var paint: String = JeepPaints.all().keys()[0]
	r.accessories._players["guest-7"].paints = [] as Array[String]
	assert_eq([r.give_prize(7, "paint:" + paint), r.accessories.paints("guest-7")], ["", [paint] as Array[String]])
	var before: int = b.inventories[7].count("skystone")
	assert_eq([r.give_prize(7, "skystone"), b.inventories[7].count("skystone") - before], ["", 8])
	var not_won: Dictionary = Accessories.all()
	for a: String in not_won:
		if not a in Accessories.prizes():
			assert_eq(r._give_chosen(7, "guest-7", "wear:" + a), "none", "%s is not to be had like this" % a)
	assert_eq(r._give_chosen(7, "guest-7", "iron_pickaxe"), "none")
	# Each task has its own, and a surprise in between stays one.
	var t := BreakTime.new()
	t.tasks = BreakTime.clean_tasks([{"text": "Dishes", "prize": "wear:" + hat}, {"text": "Walk"}, {"text": "Read", "prize": "skystone"}, {"text": "Odd", "prize": 5}])
	assert_eq(t.tasks.map(func(k: Dictionary) -> String: return k.prize), ["wear:" + hat, "", "skystone", ""])
	for i in 3:
		t.task_waiting = true
		t.finish_task()
	var u := BreakTime.new()
	u.take_progress(bytes_to_var(var_to_bytes(t.progress())))
	var got: Array = []
	while u.rewards_waiting > 0:
		got.append(u.next_prize())
		u.reward_given()
	assert_eq(got, ["wear:" + hat, "", "skystone"])
	u.take_progress({"rewards_waiting": 2})
	assert_eq(u.next_prize(), "", "from before prizes could be chosen")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_choice.cfg"))
	r.free()
	b.free()
