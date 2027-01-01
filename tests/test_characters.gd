extends "res://tests/base_test.gd"
## S5-21: how players look: choosing colours, keeping them, and everyone seeing them.

const MM := preload("res://scripts/autoload/multiplayer_manager.gd")
const ALICE := "aaaaaaaaaaaaaaaa"
const FILE := "user://test_look.cfg"


func test_a_look_from_anywhere_is_always_a_real_one() -> void:
	var own := PlayerLook.for_id(ALICE)
	assert_eq(own, PlayerLook.for_id(ALICE), "the same every time")
	for bad: Variant in [null, "x", 4, [], [1, 2], [0, 0, 0, 0, 0, 0, 0], {"skin": 1}]:
		assert_eq(PlayerLook.clean(bad, ALICE), own, str(bad))
	assert_eq(PlayerLook.clean([1, 2, 3, 4, 5, 1, 1, 7, 4], ALICE), [1, 2, 3, 4, 5, 1, 1, 7, 4, 0] as Array[int], "saved before beards: none")
	for id: String in PlayerLook.READY:
		var ready := PlayerLook.ready_made(id)
		assert_eq(PlayerLook.clean(ready, ALICE), ready, id)
		assert_true(Strings.has("ui.look.ready." + id), id)
	assert_eq(PlayerLook.colors(PlayerLook.turned_into(PlayerLook.ready_made("snowman"), 1)).beard, "none")
	assert_eq(PlayerLook.clean([1, 2, 3, 4, 5], ALICE).slice(0, 5), [1, 2, 3, 4, 5] as Array[int], "one saved before S5-40 keeps its colours")
	assert_eq(PlayerLook.clean([1, 2, 3, 4, 5], ALICE).slice(5), own.slice(5))
	assert_eq(PlayerLook.clean([1, -1, 9999, "2", 2.5, 99, 9, -1, null], ALICE), ([1] as Array[int]) + own.slice(1), "each odd part falls back")
	for id: String in ["a1", "b2", "c3", "d4"]:
		assert_eq(PlayerLook.colors(PlayerLook.for_id(id)).size(), PlayerLook.PARTS.size())
		var one := PlayerLook.colors(PlayerLook.for_id(id))
		assert_true((PlayerLook.SUITS[one.figure].style as Array).has(PlayerLook.for_id(id)[7]), "a newcomer's hair suits")


func test_choosing_is_saved_at_once() -> void:
	var before := GameSettings.path
	GameSettings.path = FILE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	assert_eq(PlayerLook.saved(), PlayerLook.for_id(GameSettings.local_player_id()), "a look before choosing one")
	var panel := CharacterPanel.new()
	host.add_child(panel)
	var button := panel.find_child("Hair", true, false).get_child(3) as Button
	button.pressed.emit()
	panel.choose(2, 5)
	assert_eq([PlayerLook.saved()[1], PlayerLook.saved()[2]], [3, 5])
	# Boy or girl: the hair and clothes follow, but anything can be chosen after that.
	var figure := PlayerLook.PARTS.find("figure")
	for girl: int in [1, 0, 1]:
		panel.choose(figure, girl)
		var now := PlayerLook.colors(PlayerLook.saved())
		assert_eq(now.figure, ["boy", "girl"][girl])
		assert_true((PlayerLook.SUITS[now.figure].style as Array).has(PlayerLook.saved()[7]) and (PlayerLook.SUITS[now.figure].outfit as Array).has(PlayerLook.saved()[8]))
	assert_eq([PlayerLook.saved()[1], PlayerLook.saved()[2]], [3, 5], "the colours stay")
	var after := panel.find_child("Style", true, false).get_node("After") as Button
	var seen := {}
	for i in PlayerLook.options("style"):
		after.pressed.emit()
		seen[PlayerLook.saved()[7]] = true
		assert_eq(panel._figure.look.style, PlayerLook.CHOICES.style[PlayerLook.saved()[7]])
	assert_eq(seen.size(), PlayerLook.options("style"), "all round, back to the first")
	for part: String in PlayerLook.CHOICES:
		for choice: String in PlayerLook.CHOICES[part]:
			var key := "ui.look.%s.%s" % [part, choice]
			assert_true(Strings.has(key), key)
	var closed: Array = []
	panel.closed.connect(func() -> void: closed.append(true))
	(panel.find_child("Done", true, false) as Button).pressed.emit()
	assert_eq(closed.size(), 1)
	panel.free()
	var again := CharacterPanel.new()
	assert_eq(again.look[1], 3, "still there next time")
	again.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	GameSettings.path = before


func test_everyone_is_dressed_as_the_host_says() -> void:
	var mm := host.get_node("/root/MultiplayerManager")
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	p.name = "987654"
	host.add_child(p)
	mm.take_people({987654: ["Ann", [1, 2, 3, 4, 5]], 5: ["Bo", "nonsense"], "x": ["No", []], 6: "no"})
	assert_eq(mm.people.keys(), [987654, 5])
	assert_eq(mm.people[5].look.size(), PlayerLook.PARTS.size(), "someone odd still has a look")
	var body := p.get_node("Body") as PlayerBody
	assert_eq(body._tag.text, "Ann")
	assert_true(_has_color(body.figure, PlayerLook.COLORS.tunic[3]) and _has_color(body.figure, PlayerLook.COLORS.boots[5]))
	mm.take_people({987654: ["Ann", [1, 2, 6, 4, 5]]})
	assert_true(_has_color(body.figure, PlayerLook.COLORS.tunic[6]))
	assert_false(_has_color(body.figure, PlayerLook.COLORS.tunic[3]), "dressed anew, not twice")
	p.free()
	mm.people.clear()


func test_the_body_walks_sits_and_glides() -> void:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	p.name = "987654"
	host.add_child(p)
	var body := p.get_node("Body") as PlayerBody
	body._process(0.05)
	assert_false(body.figure.walking)
	for i in 12:
		p.position.x += 0.25
		body._process(0.05)
	assert_true(body.figure.walking)
	for i in 30:
		body._process(0.05)
	assert_false(body.figure.walking, "stands still again")
	p.seated = true
	body._process(0.05)
	assert_true(body.figure.sitting)
	p.seated = false
	p.gliding = true
	body._process(0.05)
	assert_true(body.figure.arms_up and not body.figure.sitting)
	p.free()


func _has_color(n: Node, c: Color) -> bool:
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if m.mesh is ArrayMesh:
			for v: Color in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
				if absf(v.r - c.r) + absf(v.g - c.g) + absf(v.b - c.b) < 0.02:
					return true
	return false


## S5-40: every figure, hair style and outfit can be built, with and without a hat, and stays within its size.
func test_every_choice_makes_a_whole_person() -> void:
	var f := PersonFigure.new()
	host.add_child(f)
	var different := {}
	for figure: String in PlayerLook.CHOICES.figure:
		for style: String in PlayerLook.CHOICES.style:
			for outfit: String in PlayerLook.CHOICES.outfit:
				var look := PlayerLook.colors(PlayerLook.for_id(ALICE))
				look.merge({"figure": figure, "style": style, "outfit": outfit}, true)
				f.build(look)
				var count := 0
				for m: MeshInstance3D in f.find_children("*", "MeshInstance3D", true, false):
					if m is SoftShadow:
						continue  # (a spot on the ground)
					count += (m.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
					var box := m.global_transform * m.get_aabb()
					assert_true(box.position.y >= -0.01 and box.end.y <= 2.02 and absf(box.position.x) < 0.45 and absf(box.position.z) < 0.45, "%s %s %s" % [figure, style, outfit])
				different[[figure, style, outfit, count]] = true
				assert_eq([f._legs.size(), f._arms.size(), f._skirt != null], [2, 2, outfit == "dress"])
	assert_eq(different.size(), 4 * 10 * 8)
	var beards := {}
	for beard: String in PlayerLook.CHOICES.beard:
		beards[PersonFigure._beard(beard, Color(0.2, 0.1, 0.1), Color.WHITE)] = true
	assert_eq(beards.size(), 5, "each its own")
	var bun := PlayerLook.colors(PlayerLook.for_id(ALICE))
	bun.merge({"figure": "girl", "style": "bun", "outfit": "dress"}, true)
	f.build(bun)
	var tall := (f._head.get_child(0) as MeshInstance3D).get_aabb().end.y
	f.build(bun, ["straw_hat"] as Array[String])
	assert_true((f._head.get_child(0) as MeshInstance3D).get_aabb().end.y < tall - 0.05, "under a hat the bun is tucked away")
	f.sitting = true
	f._process(0.1)
	f.sitting = false
	f._to_blink = 0.05
	f._process(0.01)
	assert_true(f._eyes.scale.y < 0.5, "a blink")
	f._process(0.1)
	f._process(0.01)
	assert_eq(f._eyes.scale.y, 1.0)
	f.free()


## S8-17: knees and elbows bend, and the eyes look about without ever leaving the face.
func test_a_person_bends_and_looks_about() -> void:
	var f := PersonFigure.new()
	host.add_child(f)
	f.build(PlayerLook.colors(PlayerLook.for_id(ALICE)))
	assert_eq([f._knees.size(), f._elbows.size()], [2, 2])
	f.walking = true
	var bent := 0.0
	for i in 60:
		f._process(0.05)
		assert_true(f._knees[0].rotation.x <= 0.0 and f._elbows[0].rotation.x >= 0.0, "never the wrong way")
		bent = minf(bent, f._knees[0].rotation.x)
		assert_true(absf(f._irises.position.x) < 0.02 and absf(f._irises.position.y) < 0.02)
	assert_true(bent < -0.4)
	f.walking = false
	f.sitting = true
	f._process(0.05)
	var shin := f._knees[0].global_transform.basis.y
	assert_true(shin.y > 0.95, "sitting, the lower legs hang down")
	f.free()


## Hats come down over a round head; ears on a band go over the top of it.
func test_what_is_worn_fits_a_round_head() -> void:
	var hat := Accessories.boxes_of("straw_hat")
	var fits := PersonFigure._fitted(hat, "head")
	for i in hat.size():
		assert_true(fits[i].at.y < hat[i].at.y - 0.03 and fits[i].size.x > hat[i].size.x)
	assert_true(PersonFigure._fitted(Accessories.boxes_of("round_glasses"), "face")[0].at.y < Accessories.boxes_of("round_glasses")[0].at.y)
	assert_eq(PersonFigure._fitted(Accessories.boxes_of("red_scarf"), "neck"), Accessories.boxes_of("red_scarf"))
	for id: String in ["cat_ears", "antlers"]:
		assert_true(Accessories.boxes_of(id).any(func(b: Dictionary) -> bool: return PersonFigure._is_band(b)), id)


func test_the_people_of_the_world_look_like_their_names() -> void:
	var d := VillagePeople.data()
	for n: String in (d.women as Array) + (d.men as Array):
		assert_true((d.given as Array).has(n), n)
		assert_false((d.women as Array).has(n) and (d.men as Array).has(n), n)
	var c := Vector2i(12, 40)
	var beards := 0
	var grown := 0
	for i in 60:
		var a := VillagePeople.with_figure({"skin": Color.WHITE}, "Cora", 12345, c, i * 10)
		assert_true(a.figure in ["girl", "woman"] and a.beard in [false, "none"] and a.skin == Color.WHITE)
		assert_true(a.tall >= 0.9 and a.tall <= 1.07)
		grown += int(a.figure == "woman")
		assert_true(PlayerLook.CHOICES.style.has(a.style) and PlayerLook.CHOICES.outfit.has(a.outfit) and a.eyes is Color)
		var b := VillagePeople.with_figure({}, "Bram", 12345, c, i * 10)
		assert_true(b.figure in ["boy", "man"])
		assert_true(b.outfit != "dress")
		beards += int(b.beard is String and b.beard != "none" or b.beard is bool and b.beard)
	assert_true(beards in range(12, 45), str(beards))
	assert_true(grown in range(30, 55), "%d of 60 are grown up" % grown)
	for k in 20:
		assert_true(VillagePeople.with_figure({}, "Rowan", 1, c, k).figure in ["boy", "man"], "Rowan is a man")
	assert_eq(VillagePeople.with_figure({}, "Rowan", 1, c, 4), VillagePeople.with_figure({}, "Rowan", 1, c, 4), "the same on every PC")


func test_becoming_somebody_else_can_be_undone() -> void:
	var was := GameSettings.path
	GameSettings.path = "user://test_undo_look.cfg"
	var mine: Array[int] = [5, 7, 4, 3, 2, 3, 1, 6, 2, 0]
	PlayerLook.save(mine)
	var panel := CharacterPanel.new()
	host.add_child(panel)
	assert_true(panel._undo.disabled, "nothing to undo yet")
	(panel.find_child("ReadyFluffy", true, false) as Button).pressed.emit()
	assert_eq(PlayerLook.saved(), PlayerLook.ready_made("fluffy"))
	panel.choose(0, 3)
	panel.undo()
	panel.undo()
	assert_eq([PlayerLook.saved(), panel._undo.disabled], [mine, true], "all of it is back")
	for id: String in PlayerLook.READY:
		assert_true(Strings.t("ui.look.ready." + id) != Strings.t("ui.look.outfit." + ("hoodie" if id == "snowman" else id)), "not named like clothes")
	panel.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.path = was
