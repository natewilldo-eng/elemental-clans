extends "res://tests/base_test.gd"
## S5-21: how players look: choosing colours, keeping them, and everyone seeing them.

const MM := preload("res://scripts/autoload/multiplayer_manager.gd")
const ALICE := "aaaaaaaaaaaaaaaa"
const FILE := "user://test_look.cfg"


func test_a_look_from_anywhere_is_always_a_real_one() -> void:
	var own := PlayerLook.for_id(ALICE)
	assert_eq(own, PlayerLook.for_id(ALICE), "the same every time")
	for bad: Variant in [null, "x", 4, [], [1, 2], [0, 0, 0, 0, 0, 0], {"skin": 1}]:
		assert_eq(PlayerLook.clean(bad, ALICE), own, str(bad))
	assert_eq(PlayerLook.clean([1, 2, 3, 4, 5], ALICE), [1, 2, 3, 4, 5] as Array[int])
	assert_eq(PlayerLook.clean([1, -1, 9999, "2", 2.5], ALICE), [1, own[1], own[2], own[3], own[4]] as Array[int], "each odd part falls back")
	for id: String in ["a1", "b2", "c3", "d4"]:
		assert_eq(PlayerLook.colors(PlayerLook.for_id(id)).size(), PlayerLook.PARTS.size())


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
	assert_eq(mm.people[5].look.size(), 5, "someone odd still has a look")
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
		if ((m.mesh as BoxMesh).material as StandardMaterial3D).albedo_color.is_equal_approx(c):
			return true
	return false
