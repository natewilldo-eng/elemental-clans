extends "res://tests/base_test.gd"
## S6-19: handing things to other players (GiveSync, Inventory.hand_to).

const A := 1
const B := 3


func _world() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(12345, reg, Inventory.new(reg))
	host.add_child(c)
	c.inventories[B] = Inventory.new(reg)
	var bodies := {}
	for peer: int in [A, B]:
		var b := Node3D.new()
		host.add_child(b)
		b.global_position = Vector3(40, 60, 40.0 - (2.0 if peer == B else 0.0))
		bodies[peer] = b
	var g := GiveSync.new()
	var w := {"c": c, "g": g, "bodies": bodies, "sent": [], "a": c.inventories[A], "b": c.inventories[B]}
	g.player_for = func(id: int) -> Node3D: return bodies.get(id)
	g.bodies = func() -> Dictionary: return bodies
	g.transport = func(peer: int, method: StringName, args: Array) -> void: w.sent.append([peer, method, args])
	host.add_child(g)
	g.setup(c, 1)
	return w


func _free(w: Dictionary) -> void:
	for b: Node3D in w.bodies.values():
		b.free()
	w.g.free()
	w.c.free()


## Gives with no wait since the last gift.
func _hand(w: Dictionary, from: int, to: Variant, slot: Variant, item: Variant, whole: Variant) -> String:
	w.g._last.clear()
	return w.g.handle_hand(from, to, slot, item, whole)


func test_one_or_the_whole_stack() -> void:
	var w := _world()
	w.a.add("planks", 10)
	assert_eq(_hand(w, A, B, 0, "planks", false), "")
	assert_eq([w.a.count("planks"), w.b.count("planks")], [9, 1])
	assert_eq(w.sent, [[B, &"handed", [A, "planks", 1, false]]])
	assert_eq(_hand(w, A, B, 0, "planks", true), "")
	assert_eq([w.a.count("planks"), w.b.count("planks")], [0, 10])
	assert_true(w.a.slot(0).is_empty())
	_free(w)


func test_a_tool_keeps_its_wear_and_enchantments() -> void:
	var w := _world()
	w.a.add_enchanted("stone_axe", {"swift": 2})
	w.a.wear(0)
	var before: Dictionary = w.a.slot(0)
	assert_eq(_hand(w, A, B, 0, "stone_axe", false), "")
	assert_eq(w.b.slot(0), before)
	assert_eq(w.a.count("stone_axe"), 0)
	_free(w)


func test_what_does_not_fit_stays() -> void:
	var w := _world()
	var cap: int = w.c.registry.max_stack("planks")
	w.b.add("planks", cap * Inventory.SLOT_COUNT - 3)
	w.a.add("planks", 10)
	w.a.add("stone_axe", 1)
	assert_eq(_hand(w, A, B, 0, "planks", true), "")
	assert_eq(w.a.count("planks"), 7)
	assert_eq(w.b.count("planks"), cap * Inventory.SLOT_COUNT)
	assert_eq(_hand(w, A, B, 0, "planks", false), "no_space")
	assert_eq(_hand(w, A, B, 1, "stone_axe", false), "no_space")
	assert_eq([w.a.count("planks"), w.a.count("stone_axe")], [7, 1])
	_free(w)


func test_what_the_host_refuses() -> void:
	var w := _world()
	w.a.add("planks", 5)
	for bad: Array in [[A, 0, "planks", true], ["3", 0, "planks", true], [B, 0.5, "planks", true], [B, 0, 7, true], [B, 0, "planks", 1]]:
		assert_eq(_hand(w, A, bad[0], bad[1], bad[2], bad[3]), "malformed", str(bad))
	assert_eq(_hand(w, A, 99, 0, "planks", true), "no_player")
	assert_eq(_hand(w, A, B, 0, "stone_axe", true), "changed")
	for slot: int in [-1, 5, 9999]:
		assert_eq(_hand(w, A, B, slot, "planks", true), "changed")
	assert_eq(_hand(w, A, B, 5, "", true), "changed")
	assert_eq(_hand(w, A, B, 0, "planks", false), "")
	assert_eq(w.g.handle_hand(A, B, 0, "planks", false), "too_fast")
	w.bodies[B].global_position.x += 30.0
	assert_eq(_hand(w, A, B, 0, "planks", true), "too_far")
	assert_eq([w.a.count("planks"), w.b.count("planks")], [4, 1])
	_free(w)


func test_who_is_looked_at() -> void:
	var w := _world()
	var eye: Vector3 = w.bodies[A].global_position + Vector3(0, 1.6, 0)
	assert_eq(w.g.player_in_view(eye, Vector3.FORWARD), B)
	assert_eq(w.g.player_in_view(eye, Vector3.BACK), 0)
	assert_eq(w.g.player_in_view(eye, Vector3.RIGHT), 0)
	assert_eq(w.g.player_in_view(eye, Vector3.FORWARD, func(_a: Vector3, _b: Vector3) -> bool: return true), 0, "not through a wall")
	w.bodies[B].global_position.z -= 5.0
	assert_eq(w.g.player_in_view(eye, Vector3.FORWARD), 0, "too far")
	_free(w)
