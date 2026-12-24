extends "res://tests/base_test.gd"
## S5-38: paint for the jeep: won once each by finishing tasks, kept by player, painted on by whoever has it.

const T := preload("res://scripts/systems/building/terrain_generator.gd")
const SEED := 12345
const ANN := "0123456789abcdef0123456789abcdef"


func test_every_paint_has_a_colour_and_a_name() -> void:
	var raw: Array = JsonUtil.read_file(JeepPaints.PATH).paints
	assert_eq(JeepPaints.all().size(), raw.size(), "every one in the file is usable, no id twice")
	for id: String in ["", "nonsense"] + JeepPaints.all().keys():
		assert_eq(JeepPaints.clean(id) != "", JeepPaints.all().has(id), id)
	for id: String in [""] + JeepPaints.all().keys():
		assert_true(JeepPaints.name_of(id) != "paint." + id, id)
	assert_eq(JeepPaints.read({"paints": [{"id": "a", "color": "no"}, {"id": 3, "color": "#fff"}, 5, {"id": "", "color": "#fff"}]}), {})
	assert_eq(JeepPaints.clean_list(["sky", "sky", 4, "odd"]), ["sky"] as Array[String])


func test_paints_are_kept_by_player() -> void:
	var s := AccessoryStore.new()
	s.path = "user://test_paints.json"
	assert_true(s.read({"format_version": 1, "players": {ANN: {"owned": ["straw_hat"], "worn": []}}}), "a file from before there was paint")
	assert_eq([s.paints(ANN).size(), s.owned(ANN)], [0, ["straw_hat"]])
	assert_true(s.give_paint(ANN, "sky"))
	assert_false(s.give_paint(ANN, "sky") or s.give_paint(ANN, "odd") or s.give_paint("", "teal"))
	s._unknown_paints[ANN] = ["from_later"]
	s.save()
	var again := AccessoryStore.open(s.path)
	assert_eq([again.paints(ANN), again.owned(ANN)], [["sky"], ["straw_hat"]])
	assert_eq(again._unknown_paints[ANN], ["from_later"], "what a newer game added is kept")
	assert_eq(again.missing_paints(ANN).size(), JeepPaints.all().size() - 1)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(s.path))


func test_tasks_give_each_paint_once_then_items() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(1, reg, Inventory.new(reg))
	host.add_child(c)
	c.inventories[7] = Inventory.new(reg)
	var r := RewardSync.new()
	host.add_child(r)
	r.player_id_for = func(_peer: int) -> String: return ANN
	r.attach(c, 1)
	assert_eq(r.prizes.filter(func(p: Dictionary) -> bool: return p.item == RewardSync.PAINT).size(), 1, "in the real list of prizes")
	r.prizes = [{"item": RewardSync.PAINT, "count": 1, "weight": 1000.0}, {"item": "lantern", "count": 1, "weight": 0.001}]
	r.rng.seed = 3
	r.accessories = AccessoryStore.new()
	var won := {}
	r.accessory_won.connect(func(_peer: int) -> void: won[r.last_prize.item] = true)
	for i in JeepPaints.all().size():
		assert_eq(r.give_prize(7), "")
	assert_eq([won.size(), r.accessories.missing_paints(ANN).size()], [JeepPaints.all().size(), 0], "all of them, none twice")
	assert_eq([r.give_prize(7), r.last_prize.item], ["", "lantern"])
	r.free()
	c.free()


## A host's jeep on flat ground with player 7 beside it, who has won "sky".
func _world(sent: Array) -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	c.edit_log.terrain_getter = func(at: Vector3i) -> int: return T.GRASS if at.y < 10 else T.AIR
	host.add_child(c)
	var b := Node3D.new()
	host.add_child(b)
	b.global_position = Vector3(2.8, 10, 0.5)
	var j := JeepSync.new()
	j.setup(c, SEED, 1, {"pos": [0.5, 10, 0.5], "yaw": 0.0})
	j.player_for = func(peer: int) -> Node3D: return b if peer == 7 else null
	j.has_paint = func(peer: int, id: String) -> bool: return peer == 7 and id == "sky"
	j.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(j)
	j.set_process(false)
	j.set_physics_process(false)
	return {"j": j, "c": c, "b": b}


func test_only_who_won_it_paints_a_mended_jeep_they_are_beside() -> void:
	var sent: Array = []
	var w := _world(sent)
	var j: JeepSync = w.j
	assert_false(j.handle_paint(7, "sky"), "not while it is a wreck")
	j.parts = j.rules.parts.duplicate()
	for bad: Array in [[7, "poppy"], [7, "odd"], [7, 5], [7, null], [7, ""], [1, "sky"], [9, "sky"]]:
		assert_false(j.handle_paint(bad[0], bad[1]), str(bad))
	(w.b as Node3D).global_position.x = 30.0
	assert_false(j.handle_paint(7, "sky"), "too far away")
	(w.b as Node3D).global_position.x = 2.8
	sent.clear()
	assert_true(j.handle_paint(7, "sky"))
	assert_eq(sent.filter(func(m: Array) -> bool: return m[1] == &"jeep_state" and m[2][5] == "sky").size(), 1, "everyone hears of it")
	assert_eq(j._body._shown_paint, "sky", "and it is drawn so")
	assert_eq(j.to_save().paint, "sky")
	var again := JeepSync.new()
	again.setup(w.c, SEED, 1, j.to_save())
	assert_eq(again.paint, "sky", "and it is saved")
	var odd: Dictionary = j.to_save()
	odd.paint = 12
	assert_true(again.load_saved(odd))
	assert_eq(again.paint, "")
	odd.erase("paint")
	assert_true(again.load_saved(odd), "a jeep from before there was paint")
	var g := JeepSync.new()
	g.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	g.setup(w.c, SEED, 0)
	g.callv("receive_state", j._state())
	assert_eq(g.paint, "sky", "a guest sees it")
	assert_true(j.handle_paint(7, ""), "its own green again")
	for n: Node in [again, g, j, w.b, w.c]:
		n.free()


func test_stones_solved_win_paints() -> void:
	assert_eq(JeepPaints.verse_steps()[0], 10, "the first at ten")
	assert_eq([9, 10, 19, 20, 100, 500].map(JeepPaints.won_by_verses), [0, 1, 1, 2, 10, 10])
	var all := MemoryChallenge.all().map(func(c: MemoryChallenge) -> String: return c.id)
	assert_true(JeepPaints.verse_steps()[-1] <= all.size(), "every one can be reached")
	var s := MemorySync.new()
	var sent: Array = []
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	s.player_id_for = func(_peer: int) -> String: return ANN
	host.add_child(s)
	var told: Array = []
	s.paints_given.connect(func(peer: int) -> void: told.append(peer))
	s.load_saved({ANN: {"known": all.slice(0, 20), "learning": [{"id": all[30], "step": 3, "charm": true}, {"id": all[31], "step": 2, "charm": true}]}})
	assert_eq(s.solved[ANN], 25, "an older world: what was known, and the steps since")
	s.give_paints(7)
	assert_eq(sent, [], "nowhere to keep them: none given")
	s.accessories = AccessoryStore.new()
	s.give_paints(7)
	assert_eq([told, sent.size(), sent[0][1]], [[7], 1, &"memory_paint"], "for what was remembered before, all at once")
	assert_eq([sent[0][2][0], s.accessories.paints(ANN).size()], [Array(s.accessories.paints(ANN)), 2])
	s.give_paints(7)
	assert_eq([told, sent.size()], [[7], 1], "never twice for the same verses")
	var again := AccessoryStore.new()
	assert_true(again.read({"format_version": 2, "players": {ANN: {"owned": [], "worn": [], "paints": ["sky"], "verse_paints": 2}}}))
	assert_eq(again.give_for_verses(ANN, 2, RandomNumberGenerator.new()), [] as Array[String], "nor after a restart")
	s.solved[ANN] = 100
	s.give_paints(7)
	assert_eq(s.accessories.missing_paints(ANN).size(), 0)
	var got: Array = []
	s.paint_won.connect(func(ids: Array[String]) -> void: got.append(ids))
	s.memory_paint(["teal", "odd", 4])
	s.memory_paint("odd")
	assert_eq(got, [["teal"] as Array[String]])
	s.free()


func test_a_wreck_beside_it_does_not_get_in_the_way() -> void:
	var f := JeepFleet.new()
	for i in 3:
		var j := JeepSync.new()
		j.rules = JeepRules.load_file()
		j.known = true
		j.shown.pos = Vector3(1.0 + i, 0, 0)
		if i > 0:
			j.parts = j.rules.parts.duplicate()
		f.jeeps.append(j)
	assert_eq(f.paintable(Vector3.ZERO), f.jeeps[1], "the nearest mended one")
	assert_eq(f.paintable(Vector3(50, 0, 0)), null)
	for j in f.jeeps:
		j.free()
	f.free()


## Where the jeeps wait, the wardens' chest is not under one of them.
func test_no_jeep_waits_on_the_wardens_chest() -> void:
	for sd: int in [SEED, 1, 777]:
		var taken: Array[Vector3] = []
		var m := JeepMotion.new(JeepRules.load_file(), func(p: Vector3i) -> int: return T.block_at(sd, p.x, p.y, p.z))
		for i in JeepFleet.COUNT:
			var spot := JeepRules.home(sd, m, i, taken)
			taken.append(spot.pos)
			for h: Dictionary in Ruins.hearts_near(sd, Vector2(spot.pos.x, spot.pos.z), 30.0):
				var p := Ruins.heart_placement(sd, h)
				for chest: Dictionary in p.structure.markers_of("chest"):
					assert_true(Vector3(p.to_world(chest.pos)).distance_to(spot.pos) > 2.2, "%s of %s, seed %d" % [chest.id, h.id, sd])


func test_the_model_wears_it() -> void:
	var r := JeepRules.load_file()
	var b := JeepBody.new()
	host.add_child(b)
	b.show_mended(r, r.parts, "")
	var before := b._frame
	b.show_mended(r, r.parts, "poppy")
	assert_true(b._frame != before, "built anew")
	var poppy: Color = JeepPaints.all().poppy
	assert_true(JeepBody._car(r, r.parts, true, poppy) != JeepBody._car(r, r.parts, true, JeepBody.GREEN))
	assert_eq(b.wheels.size(), 4)
	b.free()


func test_the_wardrobe_offers_the_paints_beside_a_jeep() -> void:
	var sync := AccessorySync.new()
	host.add_child(sync)
	sync.player_id_for = func(_peer: int) -> String: return ANN
	var store := AccessoryStore.new()
	store.give_paint(ANN, "sky")
	sync.attach(store, 1)
	assert_eq(sync.paints, ["sky"] as Array[String])
	var w := _world([])
	var j: JeepSync = w.j
	j.parts = j.rules.parts.duplicate()
	var beside := {"jeep": null}
	var asked: Array = []
	var panel := WardrobePanel.new()
	panel.setup(sync)
	panel.jeep_beside = func() -> JeepSync: return beside.jeep
	host.add_child(panel)
	var mouse := Input.mouse_mode
	panel.set_open(true)
	assert_true((panel.find_child("PaintSky", true, false) as Button).disabled, "no jeep here")
	beside.jeep = j
	panel._process(0.1)
	var b := panel.find_child("PaintSky", true, false) as Button
	assert_false(b.disabled)
	j.is_host = false
	j.transport = func(_p: int, m: StringName, a: Array) -> void: asked.append([m, a])
	b.pressed.emit()
	await host.get_tree().process_frame
	assert_eq(asked, [[&"req_jeep_paint", ["sky"]]])
	panel.set_open(false)
	Input.mouse_mode = mouse
	for n: Node in [panel, sync, j, w.b, w.c]:
		n.free()


func test_ten_stones_solved_are_a_paint() -> void:
	var h := MemorySync.new()
	h.transport = func(_p: int, _m: StringName, _a: Array) -> void: pass
	h.player_id_for = func(_peer: int) -> String: return ANN
	h.accessories = AccessoryStore.new()
	host.add_child(h)
	for i in 10:
		assert_eq(h.accessories.paints(ANN).size(), 0, "after %d" % i)
		h.learning[ANN] = MemoryDrill.round_at(h.learning.get(ANN, []), h.remembered.get(ANN, []), "john_1_5").learning
		(h.learning[ANN] as Array)[0].charm = true
		h._practised(7, ANN, true, {})
	assert_eq(h.accessories.paints(ANN).size(), 1)
	h.free()


func test_the_verse_window_says_that_a_paint_was_won() -> void:
	var s := MemorySync.new()
	var panel := MemoryPanel.new()
	panel.setup(s)
	host.add_child(panel)
	var mode := Input.mouse_mode
	s.memory_paint(["teal"])
	assert_false(panel._prize.visible, "shut: the world says it instead")
	panel.set_open(true)
	s.memory_paint(["teal"])
	assert_true(panel._prize.visible)
	assert_true(panel._prize.text.contains(JeepPaints.name_of("teal")), panel._prize.text)
	panel.set_open(false)
	Input.mouse_mode = mode
	panel.free()
	s.free()
