extends "res://tests/base_test.gd"
## S6-1: the progress booklet and levels (Booklet, BookletSync, BookletPanel).

const ANN := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const BO := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"


## A host with Ann (1) and Bo (7), who know what `known` says ({peer: {set: keys}}).
func _sync(known: Dictionary = {}, sent: Array = []) -> BookletSync:
	var s := BookletSync.new()
	s.players_info = func() -> Dictionary: return {1: {"id": ANN}, 7: {"id": BO}}
	s.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	s.look = func(peer: int, _pid: String) -> Dictionary: return known.get(peer, {})
	host.add_child(s)
	s.setup(1)
	s.set_process(false)
	return s


func test_levels_take_a_little_more_each_time() -> void:
	assert_eq(Booklet.xp_for(1), 0)
	assert_eq(Booklet.xp_for(2), 60)
	assert_eq(Booklet.xp_for(3), 140)
	assert_eq([Booklet.level_at(0), Booklet.level_at(59), Booklet.level_at(60), Booklet.level_at(139), Booklet.level_at(140)], [1, 1, 2, 2, 3])
	assert_eq(Booklet.level_at(1 << 40), int(Booklet.data().levels.max), "it ends somewhere")
	assert_eq(Booklet.title(1), Strings.t("booklet.title.1"))
	assert_eq(Booklet.title(4), Strings.t("booklet.title.2"))


func test_everything_counts_once_and_nothing_is_lost() -> void:
	var r := Booklet.empty()
	assert_eq(Booklet.xp(r), 0)
	assert_true(Booklet.add(r, "verses", "psalm_23_1_4"))
	var one := Booklet.xp(r)
	assert_true(one > 0)
	assert_false(Booklet.add(r, "verses", "psalm_23_1_4"), "once")
	assert_false(Booklet.add(r, "verses", ""))
	assert_false(Booklet.add(r, "verses", 3))
	assert_eq(Booklet.xp(r), one)
	assert_eq(Booklet.badges(r), ["by_heart"] as Array[String])


func test_the_data_is_sound() -> void:
	var d := Booklet.data()
	for fact in Booklet.SETS + Booklet.COUNTS:
		assert_true(d.xp.has(fact), fact)
		assert_true(Strings.has("booklet.how." + fact) or fact == "mends", fact)
	for b: Dictionary in d.badges:
		assert_true(Strings.has("booklet.badge." + str(b.id)), b.id)
		assert_true(b.fact in Booklet.SETS or b.fact in Booklet.COUNTS, b.id)
	for i in (d.titles as Array).size():
		assert_true(Strings.has("booklet.title.%d" % (i + 1)))
	for fact: String in d.pages:
		for kind: String in d.pages[fact]:
			assert_true(Strings.has("booklet.hint." + kind), kind)
	assert_eq((d.pages.friends as Array).size(), Array(DirAccess.get_files_at("res://data/pets")).filter(func(f: String) -> bool: return f.ends_with(".json")).size(),
		"every kind of creature has its line")
	for k: String in d.pages.friends:
		assert_true(Strings.has("pet.species." + k), k)
	for k: String in d.pages.mends:
		assert_true(Strings.has("booklet.mend." + k), k)
	for b: Dictionary in d.badges:
		if d.pages.has(b.fact):
			assert_true(int(b.at) <= (d.pages[b.fact] as Array).size(), "%s can be reached" % b.id)
	# Every kind of place this world has is on its page.
	for l: Dictionary in Landmarks.all(12345):
		assert_true((d.pages.kinds as Array).has(l.name_key), l.name_key)


func test_the_host_writes_down_what_is_known() -> void:
	var known := {1: {"places": ["watchtower"], "friends": ["cat"]}, 7: {"places": ["grove"]}}
	var sent: Array = []
	var s := _sync(known, sent)
	s.check()
	assert_eq(s.records[ANN].sets.places, ["watchtower"])
	assert_eq(s.records[BO].sets.places, ["grove"])
	assert_eq(s.mine.sets.friends, ["cat"], "the host's own")
	assert_eq(sent, [], "a guest is told once their world is ready")
	s.handle_request(7)
	assert_eq(sent.size(), 1)
	assert_eq(sent[0].slice(0, 2), [7, &"booklet_now"])
	sent.clear()
	s.check()
	assert_eq(sent, [], "nothing new")
	known[1] = {}  # the cat was given away
	s.count(7, "dug", 3)
	s.check()
	assert_eq(s.records[ANN].sets.friends, ["cat"], "what is written stays")
	assert_eq(s.records[BO].counts.dug, 3)
	assert_eq(sent, [[7, &"booklet_counts", [s.records[BO].counts]]], "only the numbers")
	s.free()


func test_a_guest_keeps_up() -> void:
	var g := BookletSync.new()
	host.add_child(g)
	g.setup(0)
	var levels: Array = []
	var won: Array = []
	g.level_reached.connect(func(l: int) -> void: levels.append(l))
	g.badges_won.connect(func(ids: Array[String]) -> void: won.append_array(ids))
	var r := Booklet.empty()
	Booklet.add(r, "friends", "cat")
	g.receive(r)
	assert_eq([levels, won], [[], []], "nothing is announced on joining")
	g.booklet_counts({"dug": 300, "placed": "x", "wisps": -4})
	assert_eq(g.mine.sets.friends, ["cat"])
	assert_eq([g.mine.counts.dug, g.mine.counts.placed, g.mine.counts.wisps], [300, 0, 0])
	assert_eq(won, ["digger"])
	assert_eq(levels.size(), 1)
	for bad: Variant in [null, 3, {"sets": 1, "counts": []}, {"sets": {"places": [1, null, "ok", "ok", "x".repeat(500)]}}]:
		g.booklet_now(bad)
	assert_eq(g.mine.sets.places, ["ok"])
	g.free()


func test_it_is_saved() -> void:
	var s := _sync({1: {"verses": ["a"]}})
	s.count(7, "placed", 12)
	s.check()
	var saved: Variant = JSON.parse_string(JSON.stringify(s.to_save()))
	var again := _sync()
	again.load_saved(saved)
	assert_eq(again.to_save(), s.to_save())
	again.load_saved({"nobody": {}, BO: 4, ANN: {"counts": {"dug": 2.0}}})
	assert_eq(again.records.keys().size(), 2)
	assert_eq(again.records[ANN].counts.dug, 2)
	again.load_saved(null)
	assert_eq(again.records, {})
	assert_eq(WorldSave.migrate({"format_version": 20}).envelope.booklets, {})
	s.free()
	again.free()


func test_blocks_are_counted_for_whoever_did_it() -> void:
	var reg := ItemRegistry.load_file()
	var inv := Inventory.new(reg)
	inv.add("planks", 2)
	var c := BuildingController.new()
	c.setup(12345, reg, inv)
	var seen: Array = []
	c.player_edited.connect(func(p: int, _old: int, new: int) -> void: seen.append([p, new]))
	var at := Vector3i(0, TerrainGenerator.height_at(12345, 0, 0) + 5, 0)
	c.request_edit(at, reg.block_id("planks"))
	c.request_edit(at, reg.block_id("planks"))  # taken already
	c.request_edit(at, TerrainGenerator.AIR)
	c.world_edit(at, reg.block_id("planks"))
	assert_eq(seen, [[1, reg.block_id("planks")], [1, TerrainGenerator.AIR]])
	c.free()


func test_the_booklet_opens_on_every_page() -> void:
	var s := _sync({1: {"kinds": ["structure.library"], "places": ["library"], "made": ["planks"]}})
	var reg := ItemRegistry.load_file()
	var p := BookletPanel.new()
	p.setup(s, reg, Crafter.load_file(reg))
	host.add_child(p)
	s.check()
	p.set_open(true)
	var grid: GridContainer = p.find_child("Grid", true, false)
	for page in BookletPanel.PAGES:
		p.show_page(page)
		assert_true(grid.get_child_count() > 0 or page == "mended", page)
	p.show_page("places")
	var texts: Array = grid.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	assert_true(texts.has("Ruined library"))
	assert_eq(grid.get_child_count(), 1, "nothing about the rest")
	assert_false(texts.has(Strings.t("booklet.unknown")))
	p.show_page("mended")
	assert_eq(grid.get_child_count(), 0)
	p.show_page("badges")
	for l: Label in grid.find_children("*", "Label", true, false):
		assert_false(l.text.contains("13"), "how many kinds of place there are is not told")
	p.set_open(false)
	assert_false(p.is_open())
	p.free()
	s.free()


func test_how_to() -> void:
	var s := _sync({1: {}})
	var reg := ItemRegistry.load_file()
	var p := BookletPanel.new()
	p.setup(s, reg, Crafter.load_file(reg))
	host.add_child(p)
	p.set_open(true)
	p.show_page(BookletPanel.HOWTO)
	assert_true(BookletPanel.howto().size() >= 20)
	for i in BookletPanel.howto().size():
		var e: Dictionary = BookletPanel.howto()[i]
		assert_true(str(e.q).ends_with("?") and str(e.a).length() > 20 and str(e.a).length() < 240, e.q)
		for item: String in e.get("items", []):
			assert_true(reg.has_item(item), "%s: %s" % [e.q, item])
		(p.find_child("Question%d" % i, true, false) as Button).pressed.emit()
		var texts: Array = p.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		assert_true(texts.has(str(e.a)), "the answer opens")
	p.set_open(false)
	p.free()
	s.free()


func test_a_newcomer_starts_at_the_beginning() -> void:
	var there := {"mended": ["library", "watchtower"], "puzzles": ["a", "b", "c"], "folk": ["smith"], "places": []}
	var known := {1: there}
	var s := _sync(known)
	s.check()
	assert_true(Booklet.level(s.records[ANN]) > 3, "whoever was there has it all")
	known[7] = there.duplicate(true)
	for i in 3:
		s.check()
	assert_eq(s.records[BO].sets.mended, ["library", "watchtower"], "the newcomer sees it in their booklet")
	assert_eq(Booklet.level(s.records[BO]), 1, "but starts at level 1")
	assert_eq(Booklet.badges(s.records[BO]), [] as Array[String])
	(known[7].folk as Array).append("baker")  # found out a few seconds after the world opened
	s.check()
	assert_eq(Booklet.xp(s.records[BO]), 0)
	for i in BookletSync.LOOKS_FOR_BEFORE:
		s.check()
	(known[7].mended as Array).append("lighthouse")
	s.check()
	assert_eq(Booklet.xp(s.records[BO]), int(Booklet.data().xp.mended) + int(Booklet.data().badge_xp), "what comes later counts")
	var again := _sync(known)
	again.load_saved(JSON.parse_string(JSON.stringify(s.to_save())))
	again.check()
	assert_eq(Booklet.xp(again.records[BO]), Booklet.xp(s.records[BO]), "and it stays so when the world is opened again")
	assert_eq(Booklet.xp(again.records[ANN]), Booklet.xp(s.records[ANN]))
	s.free()
	again.free()
